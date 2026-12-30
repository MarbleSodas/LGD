#!/usr/bin/env python3
"""Queue fine-tuned SD 3.5 Medium + LoRA ComfyUI workflows for LGD assets.

Supports txt2img, img2img (reference restyling), and seamless ground tile modes,
with exact integer canvas sizing matched to assets/style/v0.3/contract.json,
clean LoRA bypass when unused, --dry-run JSON emission, and optional
deterministic post-processing + validation via tools/art_contract/.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import random
import shutil
import subprocess
import sys
import time
from typing import Any
from urllib.parse import urlencode
from urllib.request import Request, urlopen


REPO_ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS_DIR = Path(__file__).with_name("workflows")
DEFAULT_CONTRACT = REPO_ROOT / "assets" / "style" / "v0.3" / "contract.json"
DEFAULT_COMFY_INPUT = Path(r"C:\ai-studio\ComfyUI_windows_portable\ComfyUI\input")
DEFAULT_CHECKPOINT = "sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors"
DEFAULT_STYLE_LORA = "lgd_pastel_style_sd35m.safetensors"

DEFAULT_NEGATIVE_BASE = (
	"photorealistic photograph, 3D CGI render, soft airbrush gradients, painterly brushstrokes, "
	"anti-aliased blurry edges, dithering, halftone dots, noisy surface texture, heavy dark shadows, "
	"oversaturated neon colors, harsh pure black outlines, cluttered background, cast shadow on floor, "
	"text, logo, watermark, frame border"
)

ROLE_PRESETS: dict[str, dict[str, Any]] = {
	"building": {
		"size": (1280, 1024),
		"asset_class": "building",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "cozy storybook building exterior, front view, centered, solid white background",
		"t5_suffix": "front orthographic view, rounded cozy proportions, tidy storybook details, muted flat color planes, centered with clean white margin, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"plant": {
		"size": (1024, 1024),
		"asset_class": "plant_32",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "small plant sprite, front view, centered, solid white background",
		"t5_suffix": "front view, compact rounded silhouette, simple readable leaf and petal shapes, centered with clean padding, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"tree": {
		"size": (768, 1024),
		"asset_class": "tree_64x96",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "storybook tree sprite, front view, rounded cloud canopy, solid white background",
		"t5_suffix": "front view, rounded puffy cloud canopy divided into crisp soft light and shade bands over a simple flared wooden trunk, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"item": {
		"size": (1024, 1024),
		"asset_class": "item_icon",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "single game item icon, centered, clean silhouette, solid white background",
		"t5_suffix": "single centered inventory icon with clear chunky silhouette, minimal focal details, clean padding on all sides, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"prop": {
		"size": (1024, 1024),
		"asset_class": "prop_32",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "single cozy world prop, front view, centered, solid white background",
		"t5_suffix": "front three-quarter view of a single tidy world prop, compact readable silhouette, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"prop_wide": {
		"size": (1024, 512),
		"asset_class": "prop_64x32",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "wide low world prop, front view, centered, solid white background",
		"t5_suffix": "front view of a wide low terrain prop filling the horizontal frame cleanly, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"character": {
		"size": (512, 1024),
		"asset_class": "character_vera",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "full-body chibi character, oversized head, stubby limbs, solid white background",
		"t5_suffix": "full-body orthographic sprite with chibi proportions, oversized rounded head, big low-set eyes, compact torso, short stubby limbs, simplified mitten hands, isolated on a plain solid white background",
		"extra_negative": "realistic anatomy, 7-head proportions, long legs, tiny head, thin limbs, detailed fingers, wispy hair strands",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"portrait": {
		"size": (1024, 1024),
		"asset_class": "portrait_64",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "front-facing chibi bust portrait, centered, calm expression, solid white background",
		"t5_suffix": "front-facing dialogue bust portrait, head and shoulders centered cleanly with rounded shapes, expressive calm dark eyes with single light glint, isolated on a plain solid white background",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
	"ground_tile": {
		"size": (1024, 1024),
		"asset_class": "ground_tile",
		"workflow": "sd35m_pastel_lora_tile_api.json",
		"clip_tags": "seamless top-down ground surface, orthographic, uniform daylight",
		"t5_suffix": "seamless top-down orthographic ground tile, evenly distributed subtle surface details, flat uniform daylight, no centered focal object, no border, no vignette",
		"extra_negative": "perspective view, tilted camera, horizon line, centered focal object, dark vignette, border frame, cast shadow",
		"slg_scale": 1.5,
		"cfg": 4.2,
	},
	"ui_panel": {
		"size": (1024, 1024),
		"asset_class": "ui_panel_48",
		"workflow": "sd35m_pastel_lora_txt2img_api.json",
		"clip_tags": "empty orthographic parchment ui panel, wooden frame, solid white background",
		"t5_suffix": "flat orthographic front view of an empty storybook parchment UI panel with tidy rounded warm wood trim, quiet flat cream center, zero text, isolated on a plain solid white background",
		"extra_negative": "text, letters, numbers, drop shadow, glossy metal, sci-fi bevel",
		"slg_scale": 2.5,
		"cfg": 4.5,
	},
}


def request_json(url: str, payload: dict[str, Any] | None = None) -> dict[str, Any]:
	data = None if payload is None else json.dumps(payload).encode("utf-8")
	request = Request(url, data=data, headers={"Content-Type": "application/json"})
	with urlopen(request, timeout=30) as response:
		return json.loads(response.read())


def stage_reference(reference_path: Path, input_dir: Path) -> str:
	input_dir.mkdir(parents=True, exist_ok=True)
	digest = hashlib.sha256(reference_path.read_bytes()).hexdigest()[:12]
	filename = f"lgd_sd35_ref_{digest}{reference_path.suffix.lower()}"
	shutil.copy2(reference_path, input_dir / filename)
	return filename


def build_prompt_payload(
	subject: str,
	role: str,
	trigger: str = "lgd_pastel_style",
	extra_negative: str = "",
) -> tuple[str, str, str, str]:
	preset = ROLE_PRESETS[role]
	subject_clean = subject.strip().rstrip(",.")
	prefix = f"{trigger}, " if trigger else ""
	clip_l = f"{prefix}{subject_clean}, {preset['clip_tags']}"
	clip_g = f"{prefix}{subject_clean}, {preset['clip_tags']}"
	t5xxl = f"{prefix}{subject_clean}, {preset['t5_suffix']}"

	neg_parts = [DEFAULT_NEGATIVE_BASE]
	if preset.get("extra_negative"):
		neg_parts.append(str(preset["extra_negative"]))
	if extra_negative.strip():
		neg_parts.append(extra_negative.strip())
	negative = ", ".join(neg_parts)
	return clip_l, clip_g, t5xxl, negative


def resolve_workflow(args: argparse.Namespace, seed: int) -> tuple[dict[str, Any], Path, dict[str, Any]]:
	preset = ROLE_PRESETS[args.role]
	if args.reference is not None:
		wf_name = "sd35m_pastel_lora_img2img_api.json"
	else:
		wf_name = preset["workflow"]
	workflow_path = args.workflow or (WORKFLOWS_DIR / wf_name)
	workflow: dict[str, Any] = json.loads(workflow_path.read_text(encoding="utf-8"))

	width = args.width or int(preset["size"][0])
	height = args.height or int(preset["size"][1])
	cfg = args.cfg if args.cfg is not None else float(preset["cfg"])
	slg_scale = args.slg_scale if args.slg_scale is not None else float(preset["slg_scale"])
	clip_l, clip_g, t5xxl, negative = build_prompt_payload(
		args.prompt,
		args.role,
		trigger=args.trigger,
		extra_negative=args.negative,
	)

	workflow["1"]["inputs"]["ckpt_name"] = args.checkpoint

	# Wire LoRA nodes cleanly — bypass unused loaders so ComfyUI never opens missing files.
	model_source: list[Any] = ["1", 0]
	use_style_lora = bool(args.style_lora) and args.style_lora.lower() != "none" and args.style_strength != 0.0
	if use_style_lora:
		workflow["2"]["inputs"]["model"] = model_source
		workflow["2"]["inputs"]["lora_name"] = args.style_lora
		workflow["2"]["inputs"]["strength_model"] = args.style_strength
		model_source = ["2", 0]
	else:
		workflow.pop("2", None)

	use_extra_lora = bool(args.extra_lora) and args.extra_lora.lower() != "none" and args.extra_strength != 0.0
	if use_extra_lora:
		workflow["3"]["inputs"]["model"] = model_source
		workflow["3"]["inputs"]["lora_name"] = args.extra_lora
		workflow["3"]["inputs"]["strength_model"] = args.extra_strength
		model_source = ["3", 0]
	else:
		workflow.pop("3", None)

	workflow["4"]["inputs"]["model"] = model_source
	workflow["4"]["inputs"]["shift"] = args.shift
	workflow["5"]["inputs"]["scale"] = slg_scale

	workflow["6"]["inputs"]["clip_l"] = clip_l
	workflow["6"]["inputs"]["clip_g"] = clip_g
	workflow["6"]["inputs"]["t5xxl"] = t5xxl
	workflow["7"]["inputs"]["clip_l"] = negative
	workflow["7"]["inputs"]["clip_g"] = negative
	workflow["7"]["inputs"]["t5xxl"] = negative

	if args.reference is not None:
		if not args.reference.is_file():
			raise FileNotFoundError(f"Reference image not found: {args.reference}")
		ref_name = (
			args.reference.name
			if args.dry_run
			else stage_reference(args.reference, args.comfy_input_dir)
		)
		workflow["12"]["inputs"]["image"] = ref_name
		workflow["13"]["inputs"]["width"] = width
		workflow["13"]["inputs"]["height"] = height
		workflow["13"]["inputs"]["upscale_method"] = args.ref_resample
		workflow["9"]["inputs"]["denoise"] = args.denoise
	else:
		workflow["8"]["inputs"]["width"] = width
		workflow["8"]["inputs"]["height"] = height
		workflow["9"]["inputs"]["denoise"] = 1.0

	workflow["9"]["inputs"]["seed"] = seed
	workflow["9"]["inputs"]["steps"] = args.steps
	workflow["9"]["inputs"]["cfg"] = cfg
	workflow["11"]["inputs"]["filename_prefix"] = f"LGD/sd35_{args.role}"

	meta = {
		"role": args.role,
		"asset_class": args.asset_class or preset["asset_class"],
		"width": width,
		"height": height,
		"cfg": cfg,
		"steps": args.steps,
		"shift": args.shift,
		"slg_scale": slg_scale,
		"seed": seed,
		"checkpoint": args.checkpoint,
		"style_lora": args.style_lora if use_style_lora else None,
		"style_strength": args.style_strength if use_style_lora else 0.0,
		"extra_lora": args.extra_lora if use_extra_lora else None,
		"extra_strength": args.extra_strength if use_extra_lora else 0.0,
		"reference": str(args.reference.resolve()) if args.reference else None,
		"denoise": args.denoise if args.reference else 1.0,
		"clip_l": clip_l,
		"clip_g": clip_g,
		"t5xxl": t5xxl,
		"negative": negative,
		"workflow_template": str(workflow_path.resolve()),
	}
	return workflow, workflow_path, meta


def run_postprocess(raw_png: Path, out_dir: Path, asset_class: str, contract_path: Path) -> dict[str, Any]:
	stem = raw_png.stem
	contract_py = REPO_ROOT / "tools" / "art_contract" / "contract.py"
	validate_py = REPO_ROOT / "tools" / "art_contract" / "validate_lgd_art.py"
	native_png = out_dir / f"{stem}_{asset_class}.png"
	preview_png = out_dir / f"{stem}_{asset_class}_preview4x.png"
	night_png = out_dir / f"{stem}_{asset_class}_nightbands.png"
	contract_manifest = out_dir / f"{stem}_{asset_class}.contract.json"

	cmd = [
		sys.executable,
		str(contract_py),
		"process",
		str(raw_png),
		str(native_png),
		"--contract",
		str(contract_path),
		"--asset-class",
		asset_class,
		"--manifest",
		str(contract_manifest),
		"--preview",
		str(preview_png),
		"--nightbands",
		str(night_png),
	]
	if asset_class != "ground_tile":
		cmd.extend(["--background-tolerance", "10"])

	subprocess.run(cmd, check=True)
	val_proc = subprocess.run(
		[
			sys.executable,
			str(validate_py),
			str(native_png),
			"--contract",
			str(contract_path),
			"--asset-class",
			asset_class,
		],
		check=False,
		capture_output=True,
		text=True,
	)
	return {
		"native_png": str(native_png.resolve()),
		"preview_png": str(preview_png.resolve()),
		"nightbands_png": str(night_png.resolve()),
		"contract_manifest": str(contract_manifest.resolve()),
		"validation_exit_code": val_proc.returncode,
		"validation_stdout": val_proc.stdout.strip(),
	}


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("prompt", help="Subject description (trigger & flat-pastel framing are added automatically)")
	parser.add_argument("--role", choices=sorted(ROLE_PRESETS), default="building")
	parser.add_argument("--asset-class", default=None, help="Override contract.json asset class")
	parser.add_argument("--trigger", default="lgd_pastel_style")
	parser.add_argument("--negative", default="")
	parser.add_argument("--checkpoint", default=DEFAULT_CHECKPOINT)
	parser.add_argument("--style-lora", default=DEFAULT_STYLE_LORA)
	parser.add_argument("--style-strength", type=float, default=0.85)
	parser.add_argument("--extra-lora", default=None)
	parser.add_argument("--extra-strength", type=float, default=0.0)
	parser.add_argument("--reference", type=Path, default=None)
	parser.add_argument("--ref-resample", default="lanczos", choices=["nearest-exact", "bilinear", "area", "bicubic", "lanczos"])
	parser.add_argument("--denoise", type=float, default=0.50)
	parser.add_argument("--width", type=int, default=None)
	parser.add_argument("--height", type=int, default=None)
	parser.add_argument("--steps", type=int, default=32)
	parser.add_argument("--cfg", type=float, default=None)
	parser.add_argument("--shift", type=float, default=3.0)
	parser.add_argument("--slg-scale", type=float, default=None)
	parser.add_argument("--seed", type=int, default=None)
	parser.add_argument("--workflow", type=Path, default=None)
	parser.add_argument("--server", default="http://127.0.0.1:8188")
	parser.add_argument("--comfy-input-dir", type=Path, default=DEFAULT_COMFY_INPUT)
	parser.add_argument("--output-dir", type=Path, required=True)
	parser.add_argument("--contract", type=Path, default=DEFAULT_CONTRACT)
	parser.add_argument("--postprocess", action="store_true")
	parser.add_argument("--timeout", type=int, default=300)
	parser.add_argument("--dry-run", action="store_true")
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	if not 0.0 <= args.denoise <= 1.0:
		raise ValueError("--denoise must be between 0 and 1")
	seed = args.seed if args.seed is not None else random.randrange(2**31)
	workflow, _wf_path, meta = resolve_workflow(args, seed=seed)

	args.output_dir.mkdir(parents=True, exist_ok=True)
	if args.dry_run:
		wf_out = args.output_dir / f"workflow_{args.role}_{seed}.json"
		manifest_out = args.output_dir / f"manifest_{args.role}_{seed}.json"
		wf_out.write_text(json.dumps(workflow, indent=2) + "\n", encoding="utf-8")
		manifest_out.write_text(
			json.dumps({**meta, "dry_run": True, "workflow_out": str(wf_out.resolve())}, indent=2) + "\n",
			encoding="utf-8",
		)
		print(wf_out.resolve())
		print(manifest_out.resolve())
		return 0

	queued = request_json(f"{args.server}/prompt", {"prompt": workflow})
	prompt_id = queued["prompt_id"]
	deadline = time.monotonic() + args.timeout
	history: dict[str, Any] = {}
	while time.monotonic() < deadline:
		history = request_json(f"{args.server}/history/{prompt_id}")
		if prompt_id in history:
			break
		time.sleep(1)
	else:
		raise TimeoutError(f"ComfyUI did not finish prompt {prompt_id} in {args.timeout}s")

	prompt_history = history[prompt_id]
	status = prompt_history.get("status", {})
	if status.get("status_str") == "error":
		error_message = "unknown execution error"
		for message_type, details in status.get("messages", []):
			if message_type == "execution_error":
				error_message = details.get("exception_message", error_message).strip()
				break
		raise RuntimeError(f"ComfyUI prompt {prompt_id} failed: {error_message}")

	saved: list[Path] = []
	for node in prompt_history.get("outputs", {}).values():
		for image in node.get("images", []):
			query = urlencode(
				{
					"filename": image["filename"],
					"subfolder": image.get("subfolder", ""),
					"type": image.get("type", "output"),
				}
			)
			with urlopen(f"{args.server}/view?{query}", timeout=30) as response:
				dest = args.output_dir / image["filename"]
				dest.write_bytes(response.read())
				saved.append(dest)
	if not saved:
		raise RuntimeError(f"Prompt {prompt_id} finished without image outputs")

	post_results = []
	if args.postprocess:
		for raw_png in saved:
			post_results.append(
				run_postprocess(raw_png, args.output_dir, meta["asset_class"], args.contract)
			)

	manifest = {
		**meta,
		"prompt_id": prompt_id,
		"outputs": [str(p.resolve()) for p in saved],
		"postprocess": post_results,
	}
	manifest_path = args.output_dir / f"generation_{prompt_id}.json"
	manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
	for p in saved:
		print(p.resolve())
	print(manifest_path.resolve())
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
