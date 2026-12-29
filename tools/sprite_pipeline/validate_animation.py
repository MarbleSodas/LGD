#!/usr/bin/env python3
"""Validate an LGD sprite sheet's grid, palette, alpha, anchors, and frames."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops

from style_profile import load_hex_palette, load_profile, resolve_palette


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("input", type=Path)
	parser.add_argument("--preset", required=True)
	parser.add_argument("--profile", type=Path)
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	profile, profile_path = load_profile(args.profile)
	if args.preset not in profile["animation_presets"]:
		raise ValueError(f"Unknown animation preset: {args.preset}")
	preset = profile["animation_presets"][args.preset]
	role = profile["roles"][preset["role"]]
	frame_width, frame_height = preset["frame_size"]
	expected_frames = preset.get("frames")
	allowed_colors = load_hex_palette(
		resolve_palette(profile, profile_path, role.get("palette_file"))
	)
	sheet = Image.open(args.input).convert("RGBA")
	issues: list[str] = []
	warnings: list[str] = []

	if sheet.width % frame_width or sheet.height % frame_height:
		issues.append(
			f"sheet {sheet.width}x{sheet.height} is not divisible by "
			f"{frame_width}x{frame_height} frames"
		)
	frames_across = sheet.width // frame_width
	frames_down = sheet.height // frame_height
	frame_count = frames_across * frames_down
	if expected_frames is not None and frame_count != expected_frames:
		issues.append(f"expected {expected_frames} frames, found {frame_count}")

	frames: list[Image.Image] = []
	metrics: list[dict] = []
	for index in range(frame_count):
		x = (index % frames_across) * frame_width
		y = (index // frames_across) * frame_height
		frame = sheet.crop((x, y, x + frame_width, y + frame_height))
		frames.append(frame)
		colors = frame.getcolors(frame_width * frame_height) or []
		alpha_values = sorted({color[3] for _count, color in colors})
		opaque_colors = {color[:3] for _count, color in colors if color[3] > 0}
		unknown_colors = sorted(opaque_colors - allowed_colors)
		bbox = frame.getchannel("A").getbbox()
		if bbox is None:
			issues.append(f"frame {index} is empty")
			center_x = None
			foot_y = None
		else:
			center_x = (bbox[0] + bbox[2] - 1) / 2
			foot_y = bbox[3] - 1
		if any(value not in (0, 255) for value in alpha_values):
			issues.append(f"frame {index} contains partial alpha: {alpha_values}")
		if role["require_transparency"] and 0 not in alpha_values:
			issues.append(f"frame {index} requires transparent pixels")
		if len(opaque_colors) > role["max_colors_per_frame"]:
			issues.append(
				f"frame {index} has {len(opaque_colors)} opaque colors; "
				f"limit is {role['max_colors_per_frame']}"
			)
		if unknown_colors:
			issues.append(
				f"frame {index} uses colors outside the master palette: "
				+ ", ".join("#%02X%02X%02X" % color for color in unknown_colors)
			)
		metrics.append(
			{
				"index": index,
				"bbox": list(bbox) if bbox else None,
				"anchor_center_x": center_x,
				"anchor_foot_y": foot_y,
				"opaque_colors": len(opaque_colors),
			}
		)

	centers = [metric["anchor_center_x"] for metric in metrics if metric["anchor_center_x"] is not None]
	feet = [metric["anchor_foot_y"] for metric in metrics if metric["anchor_foot_y"] is not None]
	if centers and max(centers) - min(centers) > preset["anchor_tolerance_x"]:
		issues.append(
			f"bottom-center anchor drift is {max(centers) - min(centers):g}px; "
			f"limit is {preset['anchor_tolerance_x']}px"
		)
	if feet and max(feet) - min(feet) > preset["anchor_tolerance_y"]:
		issues.append(
			f"foot baseline drift is {max(feet) - min(feet):g}px; "
			f"limit is {preset['anchor_tolerance_y']}px"
		)
	for index in range(1, len(frames)):
		if ImageChops.difference(frames[index - 1], frames[index]).getbbox() is None:
			warnings.append(f"frames {index - 1} and {index} are identical")

	report = {
		"path": str(args.input.resolve()),
		"sha256": hashlib.sha256(args.input.read_bytes()).hexdigest(),
		"profile": profile["profile_id"],
		"preset": args.preset,
		"sheet_size": [sheet.width, sheet.height],
		"frame_size": [frame_width, frame_height],
		"frame_count": frame_count,
		"valid": not issues,
		"issues": issues,
		"warnings": warnings,
		"frames": metrics,
	}
	print(json.dumps(report, indent=2))
	return 0 if not issues else 1


if __name__ == "__main__":
	raise SystemExit(main())
