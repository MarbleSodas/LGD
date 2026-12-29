#!/usr/bin/env python3
"""Extract a shared, deterministic hex palette from reference PNG files."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("inputs", nargs="+", type=Path)
	parser.add_argument("--output", type=Path, required=True)
	parser.add_argument("--colors", type=int, default=32)
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	samples: list[tuple[int, int, int]] = []
	for path in args.inputs:
		image = Image.open(path).convert("RGBA")
		samples.extend(
			color[:3] for color in image.get_flattened_data() if color[3] > 0
		)
	if not samples:
		raise ValueError("No opaque pixels found in the reference images")

	strip = Image.new("RGB", (len(samples), 1))
	strip.putdata(samples)
	indexed = strip.quantize(
		colors=args.colors,
		method=Image.Quantize.MEDIANCUT,
		dither=Image.Dither.NONE,
	)
	palette = indexed.getpalette()
	used = sorted(
		set(indexed.get_flattened_data()),
		key=lambda index: sum(palette[index * 3:index * 3 + 3]),
	)
	lines = [
		"# LGD reference palette generated from maintained game assets.",
		"# One RGB color per line; order is dark to light.",
	]
	for index in used:
		red, green, blue = palette[index * 3:index * 3 + 3]
		lines.append(f"#{red:02X}{green:02X}{blue:02X}")
	args.output.parent.mkdir(parents=True, exist_ok=True)
	args.output.write_text("\n".join(lines) + "\n", encoding="utf-8")
	print(f"Wrote {len(used)} colors to {args.output}")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
