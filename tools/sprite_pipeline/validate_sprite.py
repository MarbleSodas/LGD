#!/usr/bin/env python3
"""Validate production constraints for a pixel-art PNG."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image

from style_profile import load_hex_palette, load_profile, resolve_palette


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("input", type=Path)
	parser.add_argument("--width", type=int)
	parser.add_argument("--height", type=int)
	parser.add_argument("--max-colors", type=int)
	parser.add_argument("--require-transparency", action="store_true")
	parser.add_argument("--profile", type=Path)
	parser.add_argument("--role")
	parser.add_argument("--allow-off-palette", action="store_true")
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	profile = None
	profile_path = None
	role = None
	if args.role:
		profile, profile_path = load_profile(args.profile)
		if args.role not in profile["roles"]:
			raise ValueError(
				f"Unknown style role {args.role!r}; choose from "
				+ ", ".join(sorted(profile["roles"]))
			)
		role = profile["roles"][args.role]
	expected_width = args.width or (role["frame_size"][0] if role else None)
	expected_height = args.height or (role["frame_size"][1] if role else None)
	max_colors = args.max_colors or (role["max_colors_per_frame"] if role else 32)
	if expected_width is None or expected_height is None:
		raise ValueError("Pass --width and --height, or select a --role")
	image = Image.open(args.input).convert("RGBA")
	colors = image.getcolors(maxcolors=image.width * image.height) or []
	opaque_colors = {color[:3] for _count, color in colors if color[3] > 0}
	alpha_values = {color[3] for _count, color in colors}
	issues: list[str] = []

	if image.size != (expected_width, expected_height):
		issues.append(
			f"expected {expected_width}x{expected_height}, "
			f"found {image.width}x{image.height}"
		)
	if len(opaque_colors) > max_colors:
		issues.append(
			f"expected at most {max_colors} opaque colors, found {len(opaque_colors)}"
		)
	partial_alpha = sorted(value for value in alpha_values if value not in (0, 255))
	if partial_alpha:
		issues.append(f"partial alpha values present: {partial_alpha}")
	require_transparency = args.require_transparency or bool(
		role and role["require_transparency"]
	)
	if require_transparency and 0 not in alpha_values:
		issues.append("transparent pixels are required but none were found")
	off_palette: list[tuple[int, int, int]] = []
	if profile and not args.allow_off_palette:
		allowed_colors = load_hex_palette(
			resolve_palette(profile, profile_path, role.get("palette_file"))
		)
		off_palette = sorted(opaque_colors - allowed_colors)
		if off_palette:
			issues.append(
				"colors outside the LGD master palette: "
				+ ", ".join("#%02X%02X%02X" % color for color in off_palette)
			)

	report = {
		"path": str(args.input.resolve()),
		"size": [image.width, image.height],
		"opaque_colors": len(opaque_colors),
		"alpha_values": sorted(alpha_values),
		"profile": profile["profile_id"] if profile else None,
		"role": args.role,
		"off_palette": ["#%02X%02X%02X" % color for color in off_palette],
		"valid": not issues,
		"issues": issues,
	}
	print(json.dumps(report, indent=2))
	return 0 if not issues else 1


if __name__ == "__main__":
	raise SystemExit(main())
