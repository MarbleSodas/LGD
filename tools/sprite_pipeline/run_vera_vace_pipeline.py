#!/usr/bin/env python3
"""End-to-end ComfyUI Wan 2.1 VACE + LGD Art Contract pipeline for Vera 32x64 animations.

Steps:
1. Extract a direction's frames from a Vera master/sheet + a locked identity reference pose.
2. Build a bottom-center anchored 512x512 Wan-VACE control MP4 and identity reference PNG.
3. Queue ``wan_vace_vera_motion_api.json`` on ComfyUI and wait for the generated video.
4. Sample N evenly spaced frames from the middle walk cycle, key out the dark backdrop on
   a shared bounding box, and place into 32x64 cells (48 px chibi standing budget).
5. Post-process via ``tools/art_contract/contract.py`` (Master Palette v2, OKLab zero-dither,
   4-neighbor despeckle, 1 px ink:3 outline) and enforce the <= 16-color character budget.
6. Emit the 32x64 strip, 6x animated GIF preview, 4x comparison board, and validation report.

Run with LGD-SpriteLab's ComfyUI Python (has PyAV, Pillow, NumPy):
    C:\\Users\\eugen\\AI\\LGD-SpriteLab\\ComfyUI\\.venv\\Scripts\\python.exe tools/sprite_pipeline/run_vera_vace_pipeline.py ...
"""

from __future__ import annotations

import argparse
from collections import Counter, deque
import copy
import json
from pathlib import Path
import shutil
import sys
import time
from typing import Any
from urllib.error import URLError
from urllib.request import Request, urlopen

import numpy as np
from PIL import Image, ImageDraw

try:
	import av
except ImportError as exc:
	raise SystemExit(
		"PyAV is required. Run with C:\\Users\\eugen\\AI\\LGD-SpriteLab\\ComfyUI\\.venv\\Scripts\\python.exe"
	) from exc


REPO_ROOT = Path(__file__).resolve().parents[2]
ART_CONTRACT_DIR = REPO_ROOT / "tools" / "art_contract"
if str(ART_CONTRACT_DIR) not in sys.path:
	sys.path.insert(0, str(ART_CONTRACT_DIR))

from contract import load_contract, process_cell  # noqa: E402
from oklab import nearest_oklab_indices, srgb_to_oklab  # noqa: E402
from validate_lgd_art import validate_asset  # noqa: E402


DEFAULT_WORKFLOW = Path(__file__).parent / "workflows" / "wan_vace_vera_motion_api.json"
DEFAULT_CONTRACT = REPO_ROOT / "assets" / "style" / "v0.3" / "contract.json"
DEFAULT_COMFY_ROOT = Path(r"C:\Users\eugen\AI\LGD-SpriteLab\ComfyUI")

DIRECTION_PROMPTS = {
	"down": (
		"A fixed-camera orthographic front-view cozy storybook chibi pixel-art character sprite "
		"of Vera walks smoothly toward the viewer, matching the full-color control video. "
	),
	"left": (
		"A fixed-camera orthographic left-facing side-profile cozy storybook chibi pixel-art "
		"character sprite of Vera walks smoothly toward screen-left, matching the full-color "
		"control video. "
	),
	"right": (
		"A fixed-camera orthographic right-facing side-profile cozy storybook chibi pixel-art "
		"character sprite of Vera walks smoothly toward screen-right (unmirrored, upper-left "
		"warm light preserved on back crown and shoulder), matching the full-color control video. "
	),
	"up": (
		"A fixed-camera orthographic back-view cozy storybook chibi pixel-art character sprite "
		"of Vera walks smoothly away from the viewer (back of dark-plum hair only, no face "
		"visible), matching the full-color control video. "
	),
}

VERA_IDENTITY_SUFFIX = (
	"Preserve the reference character's exact 2.3-head chibi proportions, oversized rounded head, "
	"chunky long dark-plum hair with soft waves, calm dark eyes with cream highlight, warm soft "
	"skin, simple cream sleep dress with subtle floral hem, bare rounded feet, warm dark "
	"cocoa-brown exterior outline, constant upper-left warm key light, and locked ground baseline. "
	"Planted foot stays grounded while the opposite bare foot lifts and passes cleanly beneath it "
	"with subtle opposite arm swing, restrained 1-pixel body bob, and soft hair/hem trail. "
	"Flat solid dark #1b1c20 background, zero camera movement, zero background motion."
)


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument(
		"--direction",
		choices=("down", "left", "right", "up"),
		required=True,
		help="Walk direction to generate.",
	)
	parser.add_argument(
		"--source-sheet",
		type=Path,
		required=True,
		help="Source walk master or sprite sheet PNG used to build the motion guide.",
	)
	parser.add_argument("--cols", type=int, required=True, help="Columns in --source-sheet.")
	parser.add_argument("--rows", type=int, required=True, help="Rows in --source-sheet.")
	parser.add_argument("--row-index", type=int, required=True, help="0-based row in --source-sheet.")
	parser.add_argument(
		"--reference-sheet",
		type=Path,
		help="Optional idle master/sheet PNG for the locked identity reference pose.",
	)
	parser.add_argument("--ref-cols", type=int, default=4)
	parser.add_argument("--ref-rows", type=int, default=4)
	parser.add_argument("--ref-row", type=int, default=1)
	parser.add_argument("--ref-col", type=int, default=0)
	parser.add_argument(
		"--output-dir",
		type=Path,
		default=REPO_ROOT / "art_review" / "vera_vace_test",
		help="Directory for guide artifacts, outputs, previews, and reports.",
	)
	parser.add_argument(
		"--compare-sheet",
		type=Path,
		default=REPO_ROOT / "assets" / "characters" / "generated_32x64_v1" / "vera_walk_sheet_32x64.png",
		help="Optional existing 32x64 sheet to show alongside the VACE result in a comparison board.",
	)
	parser.add_argument("--compare-cols", type=int, default=8)
	parser.add_argument("--compare-rows", type=int, default=4)
	parser.add_argument("--compare-row", type=int, default=1)
	parser.add_argument("--server", default="http://127.0.0.1:8189", help="ComfyUI server URL.")
	parser.add_argument("--comfy-root", type=Path, default=DEFAULT_COMFY_ROOT)
	parser.add_argument("--workflow", type=Path, default=DEFAULT_WORKFLOW)
	parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
	parser.add_argument("--output-frames", type=int, default=4, help="Final native frames to extract (4 or 6).")
	parser.add_argument("--canvas", type=int, default=512)
	parser.add_argument("--length", type=int, default=49)
	parser.add_argument("--model-fps", type=int, default=16)
	parser.add_argument("--pose-fps", type=int, default=8)
	parser.add_argument("--character-height", type=int, default=352)
	parser.add_argument("--margin", type=int, default=48)
	parser.add_argument("--background", default="#1b1c20")
	parser.add_argument("--source-bg-tolerance", type=float, default=26.0)
	parser.add_argument("--vace-bg-tolerance", type=float, default=28.0)
	parser.add_argument("--standing-height", type=int, default=48, help="Target character height in 32x64 cell.")
	parser.add_argument("--baseline-y", type=int, default=62, help="Lowest opaque row target inside 32x64 cell (62 for v0.3 contract, 60 for v0.4).")
	parser.add_argument("--seed", type=int, default=7314119)
	parser.add_argument("--steps", type=int, default=20)
	parser.add_argument("--cfg", type=float, default=6.0)
	parser.add_argument("--strength", type=float, default=1.0)
	parser.add_argument("--timeout", type=int, default=600)
	parser.add_argument("--dry-run", action="store_true", help="Prepare guide and workflow JSON only.")
	parser.add_argument("--skip-generate", type=Path, help="Skip ComfyUI and post-process an existing MP4.")
	parser.add_argument(
		"--no-color-match",
		action="store_true",
		help="Disable OKLab foreground color transfer from the identity reference onto VACE frames.",
	)
	return parser.parse_args()


def strip_border_background(image: Image.Image, tolerance: float) -> Image.Image:
	"""Edge-connected flood-fill background removal from the 4 border edges."""
	rgba = image.convert("RGBA")
	arr = np.asarray(rgba, dtype=np.uint8).copy()
	h, w, _ = arr.shape
	if (arr[:, :, 3] == 0).any():
		# Already has transparency; keep existing alpha.
		return rgba

	corners = np.array(
		[
			arr[0, 0, :3],
			arr[0, w - 1, :3],
			arr[h - 1, 0, :3],
			arr[h - 1, w - 1, :3],
		],
		dtype=np.float32,
	)
	bg = np.median(corners, axis=0)
	rgb = arr[:, :, :3].astype(np.float32)
	dist = np.sqrt(np.sum((rgb - bg) ** 2, axis=2))
	is_bg_candidate = dist <= tolerance

	visited = np.zeros((h, w), dtype=bool)
	queue: deque[tuple[int, int]] = deque()
	for x in range(w):
		for y in (0, h - 1):
			if is_bg_candidate[y, x] and not visited[y, x]:
				visited[y, x] = True
				queue.append((y, x))
	for y in range(h):
		for x in (0, w - 1):
			if is_bg_candidate[y, x] and not visited[y, x]:
				visited[y, x] = True
				queue.append((y, x))

	while queue:
		cy, cx = queue.popleft()
		for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
			if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_candidate[ny, nx]:
				visited[ny, nx] = True
				queue.append((ny, nx))

	arr[visited, 3] = 0
	return Image.fromarray(arr, mode="RGBA")


def slice_sheet_row(
	sheet_path: Path,
	cols: int,
	rows: int,
	row_index: int,
	bg_tolerance: float,
) -> list[Image.Image]:
	sheet = Image.open(sheet_path).convert("RGBA")
	cell_w = sheet.width / cols
	cell_h = sheet.height / rows
	frames: list[Image.Image] = []
	for col in range(cols):
		x0 = round(col * cell_w)
		y0 = round(row_index * cell_h)
		x1 = round((col + 1) * cell_w)
		y1 = round((row_index + 1) * cell_h)
		cell = sheet.crop((x0, y0, x1, y1))
		frames.append(strip_border_background(cell, bg_tolerance))
	return frames


def shared_bbox(frames: list[Image.Image]) -> tuple[int, int, int, int]:
	boxes = [f.getbbox() for f in frames]
	valid = [b for b in boxes if b is not None]
	if not valid:
		raise ValueError("All frames are empty after background removal.")
	return (
		min(b[0] for b in valid),
		min(b[1] for b in valid),
		max(b[2] for b in valid),
		max(b[3] for b in valid),
	)


def compose_vace_frame(
	pose: Image.Image,
	bbox: tuple[int, int, int, int],
	canvas_size: int,
	character_height: int,
	margin: int,
	background: str,
) -> Image.Image:
	cropped = pose.crop(bbox)
	scale = min(
		min(character_height, canvas_size - margin * 2) / cropped.height,
		(canvas_size - margin * 2) / cropped.width,
	)
	tw = max(1, round(cropped.width * scale))
	th = max(1, round(cropped.height * scale))
	resized = cropped.resize((tw, th), Image.Resampling.NEAREST)
	canvas = Image.new("RGB", (canvas_size, canvas_size), background)
	left = (canvas_size - tw) // 2
	top = canvas_size - margin - th
	canvas.paste(resized.convert("RGB"), (left, top), resized.getchannel("A"))
	return canvas


def write_mp4(frames: list[Image.Image], path: Path, fps: int) -> None:
	container = av.open(str(path), mode="w")
	stream = container.add_stream("libx264", rate=fps)
	stream.width = frames[0].width
	stream.height = frames[0].height
	stream.pix_fmt = "yuv420p"
	stream.options = {"crf": "12", "preset": "slow"}
	for image in frames:
		vf = av.VideoFrame.from_ndarray(np.asarray(image.convert("RGB")), format="rgb24")
		for packet in stream.encode(vf):
			container.mux(packet)
	for packet in stream.encode():
		container.mux(packet)
	container.close()


def read_mp4_frames(path: Path) -> list[Image.Image]:
	container = av.open(str(path))
	frames = [frame.to_image().convert("RGB") for frame in container.decode(video=0)]
	container.close()
	return frames


def http_json(url: str, payload: dict[str, Any] | None = None, timeout: int = 30) -> Any:
	data = json.dumps(payload).encode("utf-8") if payload is not None else None
	headers = {"Content-Type": "application/json"} if data is not None else {}
	req = Request(url, data=data, headers=headers)
	with urlopen(req, timeout=timeout) as resp:
		return json.loads(resp.read().decode("utf-8"))


def wait_for_comfy(server: str, timeout: int = 90) -> None:
	deadline = time.time() + timeout
	while time.time() < deadline:
		try:
			http_json(f"{server}/system_stats", timeout=3)
			return
		except (URLError, TimeoutError, OSError):
			time.sleep(2)
	raise RuntimeError(f"ComfyUI server at {server} did not respond within {timeout}s.")


def queue_and_wait(server: str, workflow: dict[str, Any], timeout: int) -> dict[str, Any]:
	resp = http_json(f"{server}/prompt", {"prompt": workflow}, timeout=30)
	prompt_id = resp["prompt_id"]
	print(f"Queued ComfyUI prompt: {prompt_id}")
	deadline = time.time() + timeout
	while time.time() < deadline:
		history = http_json(f"{server}/history/{prompt_id}", timeout=15)
		if prompt_id in history:
			entry = history[prompt_id]
			status = entry.get("status", {})
			if status.get("status_str") == "error":
				raise RuntimeError(f"ComfyUI execution failed: {json.dumps(status, indent=2)}")
			if entry.get("outputs"):
				return entry
		time.sleep(3)
	raise TimeoutError(f"ComfyUI prompt {prompt_id} timed out after {timeout}s.")


def find_saved_video(history_entry: dict[str, Any], comfy_output_dir: Path) -> Path:
	outputs = history_entry.get("outputs", {})
	for node_out in outputs.values():
		for key in ("images", "videos", "gifs"):
			for item in node_out.get(key, []):
				filename = item.get("filename", "")
				if filename.lower().endswith((".mp4", ".webm", ".mkv")):
					subfolder = item.get("subfolder", "")
					return comfy_output_dir / subfolder / filename
	raise FileNotFoundError(f"No video output found in ComfyUI history: {json.dumps(outputs, indent=2)}")


def oklab_to_srgb(lab: np.ndarray) -> np.ndarray:
	"""Convert OKLab array (..., 3) back to uint8 sRGB (..., 3)."""
	L = lab[..., 0]
	a = lab[..., 1]
	b = lab[..., 2]
	l_ = L + 0.3963377774 * a + 0.2158037573 * b
	m_ = L - 0.1055613458 * a - 0.0638541728 * b
	s_ = L - 0.0894841775 * a - 1.2914855480 * b
	l = l_ * l_ * l_
	m = m_ * m_ * m_
	s = s_ * s_ * s_
	r_lin = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
	g_lin = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
	b_lin = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
	lin = np.clip(np.stack([r_lin, g_lin, b_lin], axis=-1), 0.0, 1.0)
	srgb = np.where(lin <= 0.0031308, 12.92 * lin, 1.055 * np.power(lin, 1.0 / 2.4) - 0.055)
	return np.clip(np.round(srgb * 255.0), 0, 255).astype(np.uint8)


def match_foreground_oklab(frame: Image.Image, reference: Image.Image) -> Image.Image:
	"""Reinhard OKLab color transfer on opaque foreground pixels to correct Wan VACE color drift."""
	f_arr = np.asarray(frame.convert("RGBA"), dtype=np.uint8).copy()
	r_arr = np.asarray(reference.convert("RGBA"), dtype=np.uint8)
	f_mask = f_arr[:, :, 3] > 0
	r_mask = r_arr[:, :, 3] > 0
	if not f_mask.any() or not r_mask.any():
		return frame

	f_lab = srgb_to_oklab(f_arr[f_mask, :3])
	r_lab = srgb_to_oklab(r_arr[r_mask, :3])
	f_mean, f_std = f_lab.mean(axis=0), np.maximum(f_lab.std(axis=0), 1e-4)
	r_mean, r_std = r_lab.mean(axis=0), np.maximum(r_lab.std(axis=0), 1e-4)
	matched_lab = (f_lab - f_mean) * (r_std / f_std) + r_mean
	f_arr[f_mask, :3] = oklab_to_srgb(matched_lab)
	return Image.fromarray(f_arr, mode="RGBA")


def enforce_color_budget(
	images: list[Image.Image],
	max_colors: int,
	keep_hex: str | None = None,
) -> tuple[list[Image.Image], list[str]]:
	"""Cap total distinct opaque RGB colors across a sheet to <= max_colors in OKLab."""
	counts: Counter[tuple[int, int, int]] = Counter()
	for img in images:
		arr = np.asarray(img.convert("RGBA"))
		opaque = arr[arr[:, :, 3] == 255, :3]
		for rgb in map(tuple, opaque.tolist()):
			counts[rgb] += 1

	if len(counts) <= max_colors:
		hexes = sorted(f"#{r:02X}{g:02X}{b:02X}" for r, g, b in counts)
		return images, hexes

	pinned: list[tuple[int, int, int]] = []
	if keep_hex:
		h = keep_hex.lstrip("#")
		rgb = (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))
		if rgb in counts:
			pinned.append(rgb)

	ranked = [rgb for rgb, _ in counts.most_common() if rgb not in pinned]
	kept = pinned + ranked[: max(1, max_colors - len(pinned))]
	kept_arr = np.array(kept, dtype=np.uint8)

	remapped_images: list[Image.Image] = []
	for img in images:
		arr = np.asarray(img.convert("RGBA"), dtype=np.uint8).copy()
		mask = arr[:, :, 3] == 255
		if mask.any():
			idx = nearest_oklab_indices(arr[mask, :3], kept_arr)
			arr[mask, :3] = kept_arr[idx]
		remapped_images.append(Image.fromarray(arr, mode="RGBA"))

	hexes = sorted(f"#{r:02X}{g:02X}{b:02X}" for r, g, b in kept)
	return remapped_images, hexes


def fit_to_32x64_cell(
	frame: Image.Image,
	bbox: tuple[int, int, int, int],
	standing_height: int,
	baseline_y: int,
) -> Image.Image:
	"""Place a cropped frame onto a 32x64 cell using a shared bounding box."""
	cropped = frame.crop(bbox)
	max_w = 28  # leave >= 2 px margin on each side for 1 px outline + clean cell border
	scale = min(standing_height / cropped.height, max_w / cropped.width)
	tw = max(1, round(cropped.width * scale))
	th = max(1, round(cropped.height * scale))
	# Premultiplied area-average downscale preserves clean silhouette edges
	resized = cropped.resize((tw, th), Image.Resampling.BOX)
	cell = Image.new("RGBA", (32, 64), (0, 0, 0, 0))
	left = (32 - tw) // 2
	top = max(1, baseline_y - th)
	cell.paste(resized, (left, top), resized)
	return cell


def build_comparison_board(
	vace_frames: list[Image.Image],
	compare_frames: list[Image.Image] | None,
	scale: int = 4,
) -> Image.Image:
	rows = 2 if compare_frames else 1
	cols = max(len(vace_frames), len(compare_frames) if compare_frames else 0)
	pad = 12
	label_h = 22
	cell_w = 32 * scale
	cell_h = 64 * scale
	width = pad + cols * (cell_w + pad)
	height = pad + rows * (label_h + cell_h + pad)
	board = Image.new("RGB", (width, height), (32, 34, 40))
	draw = ImageDraw.Draw(board)

	def draw_row(row_idx: int, title: str, frames: list[Image.Image]) -> None:
		y0 = pad + row_idx * (label_h + cell_h + pad)
		draw.text((pad, y0 + 4), title, fill=(240, 236, 224))
		for i, frame in enumerate(frames):
			x0 = pad + i * (cell_w + pad)
			y1 = y0 + label_h
			# Subtle checker backdrop
			draw.rectangle([x0, y1, x0 + cell_w - 1, y1 + cell_h - 1], fill=(54, 58, 66))
			up = frame.resize((cell_w, cell_h), Image.Resampling.NEAREST)
			board.paste(up.convert("RGB"), (x0, y1), up.getchannel("A"))

	draw_row(0, f"ComfyUI Wan VACE + art_contract ({len(vace_frames)}f, <=16 colors, despeckled)", vace_frames)
	if compare_frames:
		draw_row(1, f"Current vera_walk_sheet_32x64 ({len(compare_frames)}f, Nano Banana)", compare_frames)
	return board


def main() -> int:
	args = parse_args()
	args.output_dir.mkdir(parents=True, exist_ok=True)
	tag = f"vera_walk_{args.direction}"

	# 1. Extract motion-guide poses and identity reference
	guide_poses = slice_sheet_row(
		args.source_sheet,
		args.cols,
		args.rows,
		args.row_index,
		args.source_bg_tolerance,
	)
	if args.reference_sheet:
		ref_row = slice_sheet_row(
			args.reference_sheet,
			args.ref_cols,
			args.ref_rows,
			args.ref_row,
			args.source_bg_tolerance,
		)
		ref_pose = ref_row[args.ref_col]
	else:
		ref_pose = guide_poses[0]

	guide_bbox = shared_bbox(guide_poses)
	composed_poses = [
		compose_vace_frame(p, guide_bbox, args.canvas, args.character_height, args.margin, args.background)
		for p in guide_poses
	]
	ref_bbox = ref_pose.getbbox()
	assert ref_bbox is not None
	reference_img = compose_vace_frame(
		ref_pose, ref_bbox, args.canvas, args.character_height, args.margin, args.background
	)

	ref_name = f"{tag}_vace_reference.png"
	ctrl_name = f"{tag}_vace_control.mp4"
	ref_path = args.output_dir / ref_name
	ctrl_path = args.output_dir / ctrl_name
	reference_img.save(ref_path)

	video_frames = [
		composed_poses[(i * args.pose_fps // args.model_fps) % len(composed_poses)]
		for i in range(args.length)
	]
	write_mp4(video_frames, ctrl_path, args.model_fps)
	print(f"Prepared guide: {ctrl_path} ({args.length}f @ {args.model_fps}fps from {len(guide_poses)} poses)")

	# 2. Build workflow JSON
	workflow = copy.deepcopy(json.loads(args.workflow.read_text(encoding="utf-8")))
	workflow["4"]["inputs"]["text"] = DIRECTION_PROMPTS[args.direction] + VERA_IDENTITY_SUFFIX
	workflow["7"]["inputs"]["image"] = ref_name
	workflow["8"]["inputs"]["file"] = ctrl_name
	workflow["11"]["inputs"]["width"] = args.canvas
	workflow["11"]["inputs"]["height"] = args.canvas
	workflow["11"]["inputs"]["length"] = args.length
	workflow["11"]["inputs"]["strength"] = args.strength
	workflow["12"]["inputs"]["seed"] = args.seed
	workflow["12"]["inputs"]["steps"] = args.steps
	workflow["12"]["inputs"]["cfg"] = args.cfg
	workflow["15"]["inputs"]["fps"] = args.model_fps
	workflow["16"]["inputs"]["filename_prefix"] = f"video/{tag}_vace"

	workflow_out = args.output_dir / f"{tag}_workflow.json"
	workflow_out.write_text(json.dumps(workflow, indent=2) + "\n", encoding="utf-8")

	if args.dry_run:
		print(f"Dry run complete. Workflow saved to {workflow_out}")
		return 0

	# 3. Run ComfyUI Wan VACE (or use existing MP4)
	if args.skip_generate:
		raw_video_path = args.skip_generate
	else:
		comfy_input = args.comfy_root / "input"
		comfy_output = args.comfy_root / "output"
		comfy_input.mkdir(parents=True, exist_ok=True)
		shutil.copy2(ref_path, comfy_input / ref_name)
		shutil.copy2(ctrl_path, comfy_input / ctrl_name)
		wait_for_comfy(args.server)
		history = queue_and_wait(args.server, workflow, args.timeout)
		saved_video = find_saved_video(history, comfy_output)
		raw_video_path = args.output_dir / f"{tag}_vace_raw.mp4"
		shutil.copy2(saved_video, raw_video_path)
		print(f"Saved VACE video: {raw_video_path}")

	# 4. Sample one clean cycle from the middle of the 49-frame output
	all_gen = read_mp4_frames(raw_video_path)
	frames_per_cycle = max(1, round(len(guide_poses) * args.model_fps / args.pose_fps))
	cycle_start = min(frames_per_cycle, max(0, len(all_gen) - frames_per_cycle))
	sample_indices = [
		min(len(all_gen) - 1, cycle_start + round(i * frames_per_cycle / args.output_frames))
		for i in range(args.output_frames)
	]
	raw_samples = [all_gen[idx] for idx in sample_indices]

	# Save raw contact sheet for inspection
	raw_sheet = Image.new("RGB", (args.canvas * len(raw_samples), args.canvas))
	for i, img in enumerate(raw_samples):
		raw_sheet.paste(img, (i * args.canvas, 0))
	raw_sheet_path = args.output_dir / f"{tag}_vace_raw_samples.png"
	raw_sheet.save(raw_sheet_path)

	# 5. Strip dark backdrop on shared bbox -> OKLab color match -> 32x64 -> art_contract
	cutouts = [strip_border_background(img, args.vace_bg_tolerance) for img in raw_samples]
	if not args.no_color_match:
		cutouts = [match_foreground_oklab(img, ref_pose) for img in cutouts]
	gen_bbox = shared_bbox(cutouts)
	fitted = [
		fit_to_32x64_cell(img, gen_bbox, args.standing_height, args.baseline_y)
		for img in cutouts
	]

	contract = load_contract(args.contract)
	asset = contract.asset_classes["character_vera"]
	processed_frames: list[Image.Image] = []
	for cell in fitted:
		# Note: fitted is already 32x64; process_cell quantizes to character_vera ramps in OKLab,
		# runs 4-neighbor despeckle, and applies the 1 px ink:3 exterior outline.
		proc, _ = process_cell(
			cell,
			asset,
			contract,
			resample="nearest",
			background_tolerance=0,
			despeckle=True,
			outline=True,
		)
		processed_frames.append(proc)

	# Enforce <= 16-color character budget across the strip
	max_colors = asset.max_colors or 16
	processed_frames, palette_hexes = enforce_color_budget(
		processed_frames,
		max_colors=max_colors,
		keep_hex=asset.outline_color_hex,
	)

	# Save strip, individual frames, and 6x GIF preview
	strip = Image.new("RGBA", (32 * len(processed_frames), 64), (0, 0, 0, 0))
	frame_paths: list[Path] = []
	frames_dir = args.output_dir / f"{tag}_frames"
	frames_dir.mkdir(parents=True, exist_ok=True)
	for i, frame in enumerate(processed_frames):
		strip.paste(frame, (i * 32, 0))
		fp = frames_dir / f"frame_{i:02d}.png"
		frame.save(fp, format="PNG")
		frame_paths.append(fp)

	strip_path = args.output_dir / f"{tag}_vace_32x64.png"
	strip.save(strip_path, format="PNG")

	gif_path = args.output_dir / f"{tag}_vace_preview6x.gif"
	gif_frames = [f.resize((32 * 6, 64 * 6), Image.Resampling.NEAREST) for f in processed_frames]
	gif_frames[0].save(
		gif_path,
		format="GIF",
		save_all=True,
		append_images=gif_frames[1:],
		duration=125,
		loop=0,
		disposal=2,
	)

	# Side-by-side comparison board vs current vera_walk_sheet_32x64.png
	compare_frames: list[Image.Image] | None = None
	if args.compare_sheet and args.compare_sheet.exists():
		compare_frames = slice_sheet_row(
			args.compare_sheet,
			args.compare_cols,
			args.compare_rows,
			args.compare_row,
			0.0,
		)
	board = build_comparison_board(processed_frames, compare_frames, scale=4)
	board_path = args.output_dir / f"{tag}_vace_vs_current.png"
	board.save(board_path, format="PNG")

	# Validate each individual 32x64 frame against character_vera contract
	validations = [
		validate_asset(fp, contract, "character_vera", require_provenance=False)
		for fp in frame_paths
	]
	report = {
		"direction": args.direction,
		"source_sheet": str(args.source_sheet),
		"reference_sheet": str(args.reference_sheet) if args.reference_sheet else None,
		"sample_indices": sample_indices,
		"color_count": len(palette_hexes),
		"colors": palette_hexes,
		"strip": str(strip_path),
		"gif": str(gif_path),
		"comparison_board": str(board_path),
		"raw_samples": str(raw_sheet_path),
		"frame_validations": [
			{
				"frame": fp.name,
				"valid": v["valid"],
				"issues": v["issues"],
				"warnings": v["warnings"],
				"orphans": v["checks"]["orphans"]["count"],
				"colors": v["checks"]["color_budget"]["count"],
			}
			for fp, v in zip(frame_paths, validations, strict=True)
		],
	}
	report_path = args.output_dir / f"{tag}_report.json"
	report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

	print(f"Strip:      {strip_path}")
	print(f"Comparison: {board_path}")
	print(f"GIF:        {gif_path}")
	print(f"Report:     {report_path}")
	print(f"Colors:     {len(palette_hexes)} / {max_colors}")
	for item in report["frame_validations"]:
		print(
			f"  {item['frame']}: valid={item['valid']} colors={item['colors']} "
			f"orphans={item['orphans']} issues={item['issues']}"
		)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
