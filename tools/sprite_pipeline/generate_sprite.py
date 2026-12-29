#!/usr/bin/env python3
"""Queue the pinned SDXL sprite workflow on a local ComfyUI server."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import random
import shutil
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from style_profile import load_profile


DEFAULT_NEGATIVE = (
	"photograph, photorealistic, smooth gradients, anti-aliasing, blur, "
	"text, watermark, signature, perspective distortion, cluttered background"
)


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("prompt")
	parser.add_argument("--negative", default=DEFAULT_NEGATIVE)
	parser.add_argument("--profile", type=Path)
	parser.add_argument("--role", default="world_object")
	parser.add_argument("--no-style", action="store_true")
	parser.add_argument("--checkpoint", default="sd_xl_base_1.0.safetensors")
	parser.add_argument("--workflow", type=Path)
	parser.add_argument("--server", default="http://127.0.0.1:8188")
	parser.add_argument("--seed", type=int)
	parser.add_argument("--steps", type=int, default=28)
	parser.add_argument("--cfg", type=float, default=6.0)
	parser.add_argument("--guide", type=Path)
	parser.add_argument("--reference", type=Path)
	parser.add_argument("--denoise", type=float, default=0.45)
	parser.add_argument(
		"--controlnet",
		default="controlnet-canny-sdxl-1.0.safetensors",
	)
	parser.add_argument("--control-strength", type=float, default=0.65)
	parser.add_argument("--output-dir", type=Path, required=True)
	parser.add_argument("--timeout", type=int, default=300)
	return parser.parse_args()


def request_json(url: str, payload: dict | None = None) -> dict:
	data = None if payload is None else json.dumps(payload).encode("utf-8")
	request = Request(url, data=data, headers={"Content-Type": "application/json"})
	with urlopen(request, timeout=30) as response:
		return json.loads(response.read())


def merge_prompt_fragments(*fragments: str) -> str:
	parts: list[str] = []
	seen: set[str] = set()
	for fragment in fragments:
		for raw_part in fragment.split(","):
			part = raw_part.strip()
			key = part.casefold()
			if part and key not in seen:
				seen.add(key)
				parts.append(part)
	return ", ".join(parts)


def stage_guide(path: Path) -> str:
	lab_root = Path(
		os.environ.get(
			"LGD_SPRITE_LAB",
			str(Path.home() / "AI" / "LGD-SpriteLab"),
		)
	)
	input_dir = lab_root / "ComfyUI" / "input"
	input_dir.mkdir(parents=True, exist_ok=True)
	digest = hashlib.sha256(path.read_bytes()).hexdigest()[:12]
	filename = f"lgd_guide_{digest}{path.suffix.lower()}"
	shutil.copy2(path, input_dir / filename)
	return filename


def main() -> int:
	args = parse_args()
	if args.guide and args.reference:
		raise ValueError("Use either --guide or --reference, not both")
	if not 0.0 <= args.denoise <= 1.0:
		raise ValueError("--denoise must be between 0 and 1")
	workflows_dir = Path(__file__).with_name("workflows")
	workflow_path = args.workflow or (
		workflows_dir / "sdxl_canny_sprite_api.json"
		if args.guide
		else workflows_dir / "sdxl_img2img_sprite_api.json"
		if args.reference
		else workflows_dir / "sdxl_sprite_api.json"
	)
	workflow = json.loads(workflow_path.read_text(encoding="utf-8"))
	profile = None
	profile_path = None
	positive_prompt = args.prompt
	negative_prompt = args.negative
	if not args.no_style:
		profile, profile_path = load_profile(args.profile)
		role_prompts = profile["prompt"]["roles"]
		if args.role not in role_prompts:
			raise ValueError(
				f"Unknown style role {args.role!r}; choose from "
				+ ", ".join(sorted(role_prompts))
			)
		positive_prompt = merge_prompt_fragments(
			args.prompt,
			profile["prompt"]["positive"],
			role_prompts[args.role],
		)
		negative_prompt = merge_prompt_fragments(
			args.negative,
			profile["prompt"]["negative"],
		)
	seed = args.seed if args.seed is not None else random.randrange(2**63)
	workflow["4"]["inputs"]["ckpt_name"] = args.checkpoint
	workflow["6"]["inputs"]["text"] = positive_prompt
	workflow["7"]["inputs"]["text"] = negative_prompt
	workflow["3"]["inputs"]["seed"] = seed
	workflow["3"]["inputs"]["steps"] = args.steps
	workflow["3"]["inputs"]["cfg"] = args.cfg
	if args.guide:
		if not args.guide.is_file():
			raise FileNotFoundError(args.guide)
		workflow["10"]["inputs"]["image"] = stage_guide(args.guide)
		workflow["11"]["inputs"]["control_net_name"] = args.controlnet
		workflow["12"]["inputs"]["strength"] = args.control_strength
	if args.reference:
		if not args.reference.is_file():
			raise FileNotFoundError(args.reference)
		workflow["10"]["inputs"]["image"] = stage_guide(args.reference)
		workflow["3"]["inputs"]["denoise"] = args.denoise

	queued = request_json(f"{args.server}/prompt", {"prompt": workflow})
	prompt_id = queued["prompt_id"]
	deadline = time.monotonic() + args.timeout
	history: dict = {}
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

	args.output_dir.mkdir(parents=True, exist_ok=True)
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
				destination = args.output_dir / image["filename"]
				destination.write_bytes(response.read())
				saved.append(destination)
	if not saved:
		raise RuntimeError(f"Prompt {prompt_id} completed without image outputs")
	manifest = {
		"schema_version": 1,
		"prompt_id": prompt_id,
		"seed": seed,
		"subject_prompt": args.prompt,
		"positive_prompt": positive_prompt,
		"negative_prompt": negative_prompt,
		"style_profile": profile["profile_id"] if profile else None,
		"style_profile_path": str(profile_path) if profile_path else None,
		"role": args.role if profile else None,
		"checkpoint": args.checkpoint,
		"workflow": str(workflow_path.resolve()),
		"steps": args.steps,
		"cfg": args.cfg,
		"guide": str(args.guide.resolve()) if args.guide else None,
		"reference": str(args.reference.resolve()) if args.reference else None,
		"denoise": args.denoise if args.reference else None,
		"controlnet": args.controlnet if args.guide else None,
		"control_strength": args.control_strength if args.guide else None,
		"outputs": [str(path.resolve()) for path in saved],
	}
	manifest_path = args.output_dir / f"generation_{prompt_id}.json"
	manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
	for path in saved:
		print(path.resolve())
	print(manifest_path.resolve())
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
