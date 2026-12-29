#!/usr/bin/env python3
"""Pack ordered native-size PNG frames into an LGD sheet, GIF, and manifest."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

from style_profile import load_profile


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("inputs", nargs="+", type=Path)
	parser.add_argument("--output", type=Path, required=True)
	parser.add_argument("--preset", required=True)
	parser.add_argument("--profile", type=Path)
	parser.add_argument("--name")
	parser.add_argument("--fps", type=float)
	parser.add_argument("--preview", type=Path)
	parser.add_argument("--preview-scale", type=int, default=6)
	parser.add_argument("--manifest", type=Path)
	return parser.parse_args()


def sha256(path: Path) -> str:
	return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
	args = parse_args()
	profile, profile_path = load_profile(args.profile)
	if args.preset not in profile["animation_presets"]:
		raise ValueError(f"Unknown animation preset: {args.preset}")
	preset = profile["animation_presets"][args.preset]
	frame_width, frame_height = preset["frame_size"]
	expected_frames = preset.get("frames")
	if expected_frames is not None and len(args.inputs) != expected_frames:
		raise ValueError(
			f"Preset {args.preset} requires {expected_frames} frames; "
			f"received {len(args.inputs)}"
		)

	frames: list[Image.Image] = []
	for path in args.inputs:
		frame = Image.open(path).convert("RGBA")
		if frame.size != (frame_width, frame_height):
			raise ValueError(
				f"{path} is {frame.width}x{frame.height}; expected "
				f"{frame_width}x{frame_height}. Frames are never resized automatically."
			)
		frames.append(frame)

	sheet = Image.new("RGBA", (frame_width * len(frames), frame_height))
	for index, frame in enumerate(frames):
		sheet.alpha_composite(frame, (index * frame_width, 0))
	args.output.parent.mkdir(parents=True, exist_ok=True)
	sheet.save(args.output, format="PNG", optimize=True)

	fps = args.fps or float(preset["fps"])
	if fps <= 0:
		raise ValueError("FPS must be positive")
	if args.preview:
		args.preview.parent.mkdir(parents=True, exist_ok=True)
		preview_frames = [
			frame.resize(
				(frame_width * args.preview_scale, frame_height * args.preview_scale),
				Image.Resampling.NEAREST,
			)
			for frame in frames
		]
		gif_options = {
			"format": "GIF",
			"save_all": True,
			"append_images": preview_frames[1:],
			"duration": round(1000 / fps),
			"disposal": 2,
		}
		if preset["loop"]:
			gif_options["loop"] = 0
		preview_frames[0].save(args.preview, **gif_options)

	manifest_path = args.manifest or args.output.with_suffix(".animation.json")
	manifest = {
		"schema_version": 1,
		"name": args.name or args.preset,
		"style_profile": profile["profile_id"],
		"style_profile_path": str(profile_path),
		"preset": args.preset,
		"frame_size": [frame_width, frame_height],
		"frame_count": len(frames),
		"fps": fps,
		"loop": bool(preset["loop"]),
		"godot": {
			"hframes": len(frames),
			"vframes": 1,
			"animation_speed": fps,
			"loop": bool(preset["loop"]),
		},
		"sheet": {"path": str(args.output.resolve()), "sha256": sha256(args.output)},
		"frames": [
			{"index": index, "path": str(path.resolve()), "sha256": sha256(path)}
			for index, path in enumerate(args.inputs)
		],
	}
	manifest_path.parent.mkdir(parents=True, exist_ok=True)
	manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
	print(args.output.resolve())
	print(manifest_path.resolve())
	if args.preview:
		print(args.preview.resolve())
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
