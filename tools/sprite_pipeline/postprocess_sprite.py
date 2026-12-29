#!/usr/bin/env python3
"""Convert a generated raster into a deterministic, grid-aligned RGBA sprite."""

from __future__ import annotations

import argparse
from collections import Counter, deque
from pathlib import Path
import re

from PIL import Image, ImageOps

from style_profile import load_profile, resolve_palette


RESAMPLERS = {
	"box": Image.Resampling.BOX,
	"lanczos": Image.Resampling.LANCZOS,
	"nearest": Image.Resampling.NEAREST,
}


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("input", type=Path)
	parser.add_argument("output", type=Path)
	parser.add_argument("--width", type=int)
	parser.add_argument("--height", type=int)
	parser.add_argument("--colors", type=int)
	parser.add_argument("--palette", type=Path)
	parser.add_argument("--profile", type=Path)
	parser.add_argument("--role")
	parser.add_argument("--resample", choices=RESAMPLERS, default="box")
	parser.add_argument("--background-tolerance", type=float, default=24.0)
	parser.add_argument("--keep-background", action="store_true")
	parser.add_argument("--alpha-threshold", type=int, default=128)
	parser.add_argument("--cleanup-orphans", type=int, default=0, metavar="PASSES")
	parser.add_argument("--preview", type=Path)
	parser.add_argument("--preview-scale", type=int, default=8)
	return parser.parse_args()


def color_distance_squared(left: tuple[int, ...], right: tuple[int, ...]) -> int:
	return sum((int(left[index]) - int(right[index])) ** 2 for index in range(3))


def remove_connected_background(image: Image.Image, tolerance: float) -> Image.Image:
	result = image.convert("RGBA")
	pixels = result.load()
	width, height = result.size
	corners = [
		pixels[0, 0],
		pixels[width - 1, 0],
		pixels[0, height - 1],
		pixels[width - 1, height - 1],
	]
	# Existing transparent art already has an intentional cutout. Sampling the
	# transparent corner RGB (often black) would erase connected black outlines.
	if any(color[3] == 0 for color in corners):
		return result
	background = tuple(
		round(sum(color[channel] for color in corners) / len(corners))
		for channel in range(3)
	)
	limit = tolerance * tolerance
	queue: deque[tuple[int, int]] = deque()
	seen: set[tuple[int, int]] = set()
	for x in range(width):
		queue.append((x, 0))
		queue.append((x, height - 1))
	for y in range(height):
		queue.append((0, y))
		queue.append((width - 1, y))

	while queue:
		x, y = queue.popleft()
		if (x, y) in seen:
			continue
		seen.add((x, y))
		color = pixels[x, y]
		if color[3] == 0 or color_distance_squared(color, background) <= limit:
			pixels[x, y] = (color[0], color[1], color[2], 0)
			if x > 0:
				queue.append((x - 1, y))
			if x + 1 < width:
				queue.append((x + 1, y))
			if y > 0:
				queue.append((x, y - 1))
			if y + 1 < height:
				queue.append((x, y + 1))
	return result


def contain_on_canvas(
	image: Image.Image,
	size: tuple[int, int],
	resampler: Image.Resampling,
) -> Image.Image:
	contained = ImageOps.contain(image, size, method=resampler)
	canvas = Image.new("RGBA", size, (0, 0, 0, 0))
	offset = ((size[0] - contained.width) // 2, (size[1] - contained.height) // 2)
	canvas.alpha_composite(contained, offset)
	return canvas


def load_palette(path: Path) -> list[tuple[int, int, int]]:
	colors: list[tuple[int, int, int]] = []
	for line in path.read_text(encoding="utf-8").splitlines():
		match = re.search(r"#?([0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?", line)
		if match:
			value = match.group(1)
			colors.append(tuple(int(value[index:index + 2], 16) for index in (0, 2, 4)))
	if not colors:
		raise ValueError(f"No RGB hex colors found in {path}")
	if len(colors) > 256:
		raise ValueError("Palette files may contain at most 256 colors")
	return colors


def palette_image(colors: list[tuple[int, int, int]]) -> Image.Image:
	image = Image.new("P", (16, 16))
	flat = [channel for color in colors for channel in color]
	flat.extend([0] * (768 - len(flat)))
	image.putpalette(flat)
	return image


def snap_to_palette(
	image: Image.Image,
	colors: list[tuple[int, int, int]],
) -> Image.Image:
	cache: dict[tuple[int, int, int], tuple[int, int, int]] = {}
	result = Image.new("RGB", image.size)
	snapped: list[tuple[int, int, int]] = []
	for color in image.get_flattened_data():
		if color not in cache:
			cache[color] = min(
				colors,
				key=lambda candidate: color_distance_squared(color, candidate),
			)
		snapped.append(cache[color])
	result.putdata(snapped)
	return result


def quantize(image: Image.Image, color_count: int, palette_path: Path | None) -> Image.Image:
	alpha = image.getchannel("A")
	rgb = image.convert("RGB")
	# Transparent chroma-key pixels can dominate a small sprite's histogram and
	# consume most of its limited palette. Replace their hidden RGB with the most
	# common opaque color before quantization, then restore the original alpha.
	opaque_colors = [
		(count, color[:3])
		for count, color in (image.getcolors(image.width * image.height) or [])
		if color[3] > 0
	]
	if opaque_colors:
		matte_color = max(opaque_colors, key=lambda entry: entry[0])[1]
		matte = Image.new("RGB", image.size, matte_color)
		matte.paste(rgb, mask=alpha)
		rgb = matte
	if palette_path:
		palette_colors = load_palette(palette_path)
		if len(palette_colors) > color_count:
			reduced = rgb.quantize(
				colors=color_count,
				method=Image.Quantize.MEDIANCUT,
				dither=Image.Dither.NONE,
			).convert("RGB")
			result = snap_to_palette(reduced, palette_colors).convert("RGBA")
			result.putalpha(alpha)
			return result
		indexed = rgb.quantize(
			palette=palette_image(palette_colors),
			dither=Image.Dither.NONE,
		)
	else:
		indexed = rgb.quantize(
			colors=color_count,
			method=Image.Quantize.MEDIANCUT,
			dither=Image.Dither.NONE,
		)
	result = indexed.convert("RGBA")
	result.putalpha(alpha)
	return result


def threshold_alpha(image: Image.Image, threshold: int) -> Image.Image:
	result = image.copy()
	alpha = result.getchannel("A").point(lambda value: 255 if value >= threshold else 0)
	result.putalpha(alpha)
	return result


def cleanup_orphans(image: Image.Image, passes: int) -> Image.Image:
	result = image.copy()
	width, height = result.size
	for _pass in range(passes):
		source = result.copy()
		source_pixels = source.load()
		target_pixels = result.load()
		for y in range(height):
			for x in range(width):
				color = source_pixels[x, y]
				if color[3] == 0:
					continue
				neighbors: list[tuple[int, int, int, int]] = []
				for offset_y in (-1, 0, 1):
					for offset_x in (-1, 0, 1):
						if offset_x == 0 and offset_y == 0:
							continue
						next_x, next_y = x + offset_x, y + offset_y
						if 0 <= next_x < width and 0 <= next_y < height:
							neighbor = source_pixels[next_x, next_y]
							if neighbor[3] > 0:
								neighbors.append(neighbor)
				if neighbors and color not in neighbors:
					target_pixels[x, y] = Counter(neighbors).most_common(1)[0][0]
	return result


def main() -> int:
	args = parse_args()
	profile = None
	role = None
	profile_path = None
	if args.role:
		profile, profile_path = load_profile(args.profile)
		if args.role not in profile["roles"]:
			raise ValueError(
				f"Unknown style role {args.role!r}; choose from "
				+ ", ".join(sorted(profile["roles"]))
			)
		role = profile["roles"][args.role]
	width = args.width or (role["frame_size"][0] if role else 32)
	height = args.height or (role["frame_size"][1] if role else 32)
	color_count = args.colors or (role["max_colors_per_frame"] if role else 32)
	palette = args.palette
	if role and palette is None:
		palette = resolve_palette(profile, profile_path, role.get("palette_file"))
	if width < 1 or height < 1:
		raise ValueError("Target dimensions must be positive")
	if not 2 <= color_count <= 256:
		raise ValueError("--colors must be between 2 and 256")
	if not 0 <= args.alpha_threshold <= 255:
		raise ValueError("--alpha-threshold must be between 0 and 255")

	source = Image.open(args.input).convert("RGBA")
	target = contain_on_canvas(
		source,
		(width, height),
		RESAMPLERS[args.resample],
	)
	if not args.keep_background:
		target = remove_connected_background(target, args.background_tolerance)
	target = threshold_alpha(target, args.alpha_threshold)
	target = quantize(target, color_count, palette)
	target = cleanup_orphans(target, args.cleanup_orphans)

	args.output.parent.mkdir(parents=True, exist_ok=True)
	target.save(args.output, format="PNG", optimize=True)
	if args.preview:
		args.preview.parent.mkdir(parents=True, exist_ok=True)
		preview = target.resize(
			(target.width * args.preview_scale, target.height * args.preview_scale),
			Image.Resampling.NEAREST,
		)
		preview.save(args.preview, format="PNG", optimize=True)
	print(
		f"Wrote {args.output} ({target.width}x{target.height}, "
		f"{len(target.getcolors(maxcolors=256 * 256) or [])} RGBA colors)"
	)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
