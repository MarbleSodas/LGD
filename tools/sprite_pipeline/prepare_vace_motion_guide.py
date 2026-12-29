#!/usr/bin/env python3
"""Build a Wan-VACE control video from six anchored animation poses."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

try:
	import av
except ImportError as exc:
	raise SystemExit(
		"PyAV is required. Run this script with ComfyUI's .venv Python."
	) from exc


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(
		description=(
			"Create a 49-frame Wan-VACE motion-control MP4 and identity reference "
			"from six fixed animation poses."
		)
	)
	input_group = parser.add_mutually_exclusive_group(required=True)
	input_group.add_argument(
		"--frames",
		nargs=6,
		type=Path,
		metavar=("F0", "F1", "F2", "F3", "F4", "F5"),
		help="Six ordered fixed-size PNG frames.",
	)
	input_group.add_argument(
		"--review-board",
		type=Path,
		help="Dark-background review board whose selected row contains six poses.",
	)
	parser.add_argument(
		"--row-index",
		type=int,
		default=2,
		help="Zero-based review-board row to extract; Hana left movement is row 2.",
	)
	parser.add_argument("--reference", type=Path, help="Optional separate identity reference image.")
	parser.add_argument("--output-dir", required=True, type=Path)
	parser.add_argument("--comfy-input-dir", type=Path)
	parser.add_argument("--canvas", type=int, default=512)
	parser.add_argument("--length", type=int, default=49)
	parser.add_argument("--model-fps", type=int, default=16)
	parser.add_argument("--pose-fps", type=int, default=8)
	parser.add_argument("--character-height", type=int, default=320)
	parser.add_argument("--margin", type=int, default=48)
	parser.add_argument("--background", default="#1b1c20")
	args = parser.parse_args()
	if args.length < 1 or (args.length - 1) % 4 != 0:
		parser.error("--length must satisfy Wan's 4n+1 rule, such as 49 or 81.")
	if args.canvas % 16 != 0:
		parser.error("--canvas must be divisible by 16.")
	if args.model_fps < 1 or args.pose_fps < 1:
		parser.error("FPS values must be positive.")
	if args.row_index < 0:
		parser.error("--row-index must be non-negative.")
	return args


def sha256(path: Path) -> str:
	digest = hashlib.sha256()
	with path.open("rb") as handle:
		for chunk in iter(lambda: handle.read(1024 * 1024), b""):
			digest.update(chunk)
	return digest.hexdigest()


def detect_review_rows(image: Image.Image) -> list[list[tuple[int, int, int, int]]]:
	array = np.asarray(image.convert("RGB"))
	mask = array.max(axis=2) > 55
	for _ in range(3):
		padded = np.pad(mask, 1)
		mask = np.logical_or.reduce(
			[
				padded[dy : dy + mask.shape[0], dx : dx + mask.shape[1]]
				for dy in range(3)
				for dx in range(3)
			]
		)
	height, width = mask.shape
	seen = np.zeros_like(mask)
	components: list[tuple[int, int, int, int]] = []
	for y, x in zip(*np.where(mask & ~seen), strict=True):
		if seen[y, x]:
			continue
		stack = [(int(y), int(x))]
		seen[y, x] = True
		points: list[tuple[int, int]] = []
		while stack:
			current_y, current_x = stack.pop()
			points.append((current_y, current_x))
			for offset_y, offset_x in ((-1, 0), (1, 0), (0, -1), (0, 1)):
				next_y = current_y + offset_y
				next_x = current_x + offset_x
				if (
					0 <= next_y < height
					and 0 <= next_x < width
					and mask[next_y, next_x]
					and not seen[next_y, next_x]
				):
					seen[next_y, next_x] = True
					stack.append((next_y, next_x))
		if len(points) < 250:
			continue
		y_values = [point[0] for point in points]
		x_values = [point[1] for point in points]
		box = (min(x_values), min(y_values), max(x_values) + 1, max(y_values) + 1)
		if box[2] - box[0] > 15 and box[3] - box[1] > 15:
			components.append(box)

	components.sort(key=lambda box: (box[1] + box[3]) // 2)
	rows: list[dict[str, object]] = []
	for box in components:
		center_y = (box[1] + box[3]) // 2
		row = next((item for item in rows if abs(center_y - int(item["center_y"])) < 70), None)
		if row is None:
			row = {"center_y": center_y, "boxes": []}
			rows.append(row)
		boxes = row["boxes"]
		assert isinstance(boxes, list)
		boxes.append(box)
		row["center_y"] = sum((item[1] + item[3]) // 2 for item in boxes) // len(boxes)

	result: list[list[tuple[int, int, int, int]]] = []
	for row in rows:
		boxes = row["boxes"]
		assert isinstance(boxes, list)
		result.append(sorted(boxes, key=lambda box: (box[0] + box[2]) // 2))
	return result


def extract_review_frames(path: Path, row_index: int) -> list[Image.Image]:
	image = Image.open(path).convert("RGB")
	rows = detect_review_rows(image)
	if row_index >= len(rows):
		raise ValueError(f"Review board has {len(rows)} detected rows; row {row_index} does not exist.")
	boxes = rows[row_index]
	if len(boxes) != 6:
		raise ValueError(f"Selected review row has {len(boxes)} poses; expected exactly 6.")
	array = np.asarray(image)
	frames: list[Image.Image] = []
	for box in boxes:
		x0, y0, x1, y1 = box
		padding = 6
		x0 = max(0, x0 - padding)
		y0 = max(0, y0 - padding)
		x1 = min(image.width, x1 + padding)
		y1 = min(image.height, y1 + padding)
		crop = Image.fromarray(array[y0:y1, x0:x1]).convert("RGBA")
		foreground = (array[y0:y1, x0:x1].max(axis=2) > 45).astype("uint8") * 255
		alpha = Image.fromarray(foreground).filter(ImageFilter.MaxFilter(3))
		crop.putalpha(alpha)
		frames.append(crop)
	return frames


def load_frames(args: argparse.Namespace) -> tuple[list[Image.Image], list[Path]]:
	if args.frames:
		paths = [path.resolve() for path in args.frames]
		frames = [Image.open(path).convert("RGBA") for path in paths]
		return frames, paths
	assert args.review_board is not None
	path = args.review_board.resolve()
	return extract_review_frames(path, args.row_index), [path]


def compose_pose(
	pose: Image.Image,
	canvas_size: int,
	character_height: int,
	margin: int,
	background: str,
) -> Image.Image:
	if pose.height <= 0 or pose.width <= 0:
		raise ValueError("Pose frame has an invalid size.")
	target_height = min(character_height, canvas_size - margin * 2)
	scale = target_height / pose.height
	target_width = max(1, round(pose.width * scale))
	if target_width > canvas_size - margin * 2:
		scale = (canvas_size - margin * 2) / pose.width
		target_width = max(1, round(pose.width * scale))
		target_height = max(1, round(pose.height * scale))
	resized = pose.resize((target_width, target_height), Image.Resampling.NEAREST)
	canvas = Image.new("RGB", (canvas_size, canvas_size), background)
	left = (canvas_size - target_width) // 2
	top = canvas_size - margin - target_height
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
		video_frame = av.VideoFrame.from_ndarray(np.asarray(image.convert("RGB")), format="rgb24")
		for packet in stream.encode(video_frame):
			container.mux(packet)
	for packet in stream.encode():
		container.mux(packet)
	container.close()


def main() -> int:
	args = parse_args()
	pose_frames, source_paths = load_frames(args)
	composed = [
		compose_pose(frame, args.canvas, args.character_height, args.margin, args.background)
		for frame in pose_frames
	]
	args.output_dir.mkdir(parents=True, exist_ok=True)
	reference_source = Image.open(args.reference).convert("RGBA") if args.reference else pose_frames[0]
	reference = compose_pose(
		reference_source,
		args.canvas,
		args.character_height,
		args.margin,
		args.background,
	)
	reference_path = args.output_dir / "lgd_vace_reference.png"
	control_path = args.output_dir / "lgd_vace_control.mp4"
	reference.save(reference_path)

	video_frames: list[Image.Image] = []
	for frame_index in range(args.length):
		pose_index = (frame_index * args.pose_fps // args.model_fps) % len(composed)
		video_frames.append(composed[pose_index])
	write_mp4(video_frames, control_path, args.model_fps)

	manifest = {
		"workflow": "wan2.1-vace-1.3b-sprite-motion-reference",
		"canvas": [args.canvas, args.canvas],
		"frame_count": args.length,
		"model_fps": args.model_fps,
		"pose_fps": args.pose_fps,
		"pose_count": len(composed),
		"loop": True,
		"anchor": "bottom-center",
		"background": args.background,
		"sources": [
			{"path": str(path), "sha256": sha256(path)} for path in source_paths
		],
		"outputs": {
			"reference": reference_path.name,
			"control_video": control_path.name,
		},
	}
	(args.output_dir / "motion_guide_manifest.json").write_text(
		json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
	)

	if args.comfy_input_dir:
		args.comfy_input_dir.mkdir(parents=True, exist_ok=True)
		shutil.copy2(reference_path, args.comfy_input_dir / reference_path.name)
		shutil.copy2(control_path, args.comfy_input_dir / control_path.name)

	print(f"Reference: {reference_path}")
	print(f"Control video: {control_path}")
	print(f"Frames: {args.length} at {args.model_fps} FPS; poses: {len(composed)}")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
