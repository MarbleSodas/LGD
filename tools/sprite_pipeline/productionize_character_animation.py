#!/usr/bin/env python3
"""Convert approved LGD motion-reference boards into native-grid frame PNGs.

This tool is intentionally project-specific. It extracts the reviewed Hana,
Glider, and helper-mouse poses, reduces them to fixed character palettes, and
anchors every frame before ``build_animation.py`` packs the final sheets.
"""

from __future__ import annotations

import argparse
import json
import math
from collections import deque
from pathlib import Path

from PIL import Image


HANA_PALETTE = (
	(46, 34, 47),
	(104, 64, 37),
	(214, 187, 159),
	(212, 163, 115),
	(250, 224, 196),
	(244, 151, 142),
	(230, 230, 230),
	(255, 255, 255),
)

GLIDER_PALETTE = (
	(0, 0, 0),
	(46, 34, 47),
	(70, 63, 58),
	(143, 141, 137),
	(188, 184, 177),
	(214, 187, 159),
	(244, 151, 142),
	(244, 243, 238),
)

MOUSE_PALETTE = (
	(0, 0, 0),
	(47, 37, 34),
	(104, 64, 37),
	(176, 137, 104),
	(107, 112, 92),
	(244, 151, 142),
	(250, 224, 196),
	(244, 243, 238),
)


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument(
		"--project-root",
		type=Path,
		default=Path(__file__).resolve().parents[2],
	)
	parser.add_argument("--output-dir", type=Path, required=True)
	return parser.parse_args()


def _color_distance(left: tuple[int, int, int], right: tuple[int, int, int]) -> int:
	red = left[0] - right[0]
	green = left[1] - right[1]
	blue = left[2] - right[2]
	return 3 * red * red + 4 * green * green + 2 * blue * blue


def _nearest_color(
	color: tuple[int, int, int], palette: tuple[tuple[int, int, int], ...]
) -> tuple[int, int, int]:
	return min(palette, key=lambda candidate: _color_distance(color, candidate))


def _largest_component(mask: Image.Image) -> Image.Image:
	width, height = mask.size
	pixels = mask.load()
	visited: set[tuple[int, int]] = set()
	best: list[tuple[int, int]] = []

	for start_y in range(height):
		for start_x in range(width):
			start = (start_x, start_y)
			if start in visited or pixels[start_x, start_y] == 0:
				continue
			queue = deque([start])
			visited.add(start)
			component: list[tuple[int, int]] = []
			while queue:
				x, y = queue.popleft()
				component.append((x, y))
				for offset_y in (-1, 0, 1):
					for offset_x in (-1, 0, 1):
						if offset_x == 0 and offset_y == 0:
							continue
						next_x = x + offset_x
						next_y = y + offset_y
						next_point = (next_x, next_y)
						if not (0 <= next_x < width and 0 <= next_y < height):
							continue
						if next_point in visited or pixels[next_x, next_y] == 0:
							continue
						visited.add(next_point)
						queue.append(next_point)
			if len(component) > len(best):
				best = component

	result = Image.new("L", mask.size, 0)
	result_pixels = result.load()
	for x, y in best:
		result_pixels[x, y] = 255
	return result


def _isolate_subject(source: Image.Image, bounds: tuple[int, int, int, int]) -> Image.Image:
	left, top, right, bottom = bounds
	padding = 8
	crop = source.crop(
		(
			max(0, left - padding),
			max(0, top - padding),
			min(source.width, right + padding),
			min(source.height, bottom + padding),
		)
	).convert("RGB")
	corner_samples: list[tuple[int, int, int]] = []
	for y in list(range(min(5, crop.height))) + list(range(max(0, crop.height - 5), crop.height)):
		for x in list(range(min(5, crop.width))) + list(range(max(0, crop.width - 5), crop.width)):
			corner_samples.append(crop.getpixel((x, y)))
	background = tuple(
		sorted(sample[channel] for sample in corner_samples)[len(corner_samples) // 2]
		for channel in range(3)
	)
	mask = Image.new("L", crop.size, 0)
	mask_pixels = mask.load()
	for y in range(crop.height):
		for x in range(crop.width):
			color = crop.getpixel((x, y))
			distance = math.sqrt(sum((color[channel] - background[channel]) ** 2 for channel in range(3)))
			if distance >= 24 and max(color) >= 40:
				mask_pixels[x, y] = 255
	mask = _largest_component(mask)
	alpha_bounds = mask.getbbox()
	if alpha_bounds is None:
		raise ValueError(f"No subject found in bounds {bounds}")
	result = Image.new("RGBA", crop.size, (0, 0, 0, 0))
	result.paste(crop, mask=mask)
	return result.crop(alpha_bounds)


def _make_native_frame(
	source: Image.Image,
	bounds: tuple[int, int, int, int],
	cell_size: tuple[int, int],
	max_sprite_size: tuple[int, int],
	baseline_y: int,
	palette: tuple[tuple[int, int, int], ...],
) -> Image.Image:
	subject = _isolate_subject(source, bounds)
	scale = min(
		max_sprite_size[0] / subject.width,
		max_sprite_size[1] / subject.height,
	)
	target_size = (
		max(1, round(subject.width * scale)),
		max(1, round(subject.height * scale)),
	)
	subject = subject.resize(target_size, Image.Resampling.BOX)
	alpha = subject.getchannel("A").point(lambda value: 255 if value >= 72 else 0)
	alpha_bounds = alpha.getbbox()
	if alpha_bounds is None:
		raise ValueError(f"Subject vanished while resizing bounds {bounds}")
	subject = subject.crop(alpha_bounds)
	alpha = alpha.crop(alpha_bounds)
	pixels = subject.load()
	alpha_pixels = alpha.load()
	for y in range(subject.height):
		for x in range(subject.width):
			if alpha_pixels[x, y] == 0:
				pixels[x, y] = (0, 0, 0, 0)
				continue
			nearest = _nearest_color(pixels[x, y][:3], palette)
			pixels[x, y] = (*nearest, 255)

	cell = Image.new("RGBA", cell_size, (0, 0, 0, 0))
	position_x = round((cell_size[0] - subject.width) / 2)
	position_y = baseline_y - subject.height + 1
	if position_x < 0 or position_y < 0:
		raise ValueError(
			f"Subject {subject.size} does not fit cell {cell_size} at baseline {baseline_y}"
		)
	cell.alpha_composite(subject, (position_x, position_y))
	return cell


def _write_animation_frames(
	source_path: Path,
	bounds: tuple[tuple[int, int, int, int], ...],
	output_dir: Path,
	cell_size: tuple[int, int],
	max_sprite_size: tuple[int, int],
	baseline_y: int,
	palette: tuple[tuple[int, int, int], ...],
) -> list[Path]:
	source = Image.open(source_path).convert("RGB")
	output_dir.mkdir(parents=True, exist_ok=True)
	outputs: list[Path] = []
	for index, frame_bounds in enumerate(bounds):
		frame = _make_native_frame(
			source,
			frame_bounds,
			cell_size,
			max_sprite_size,
			baseline_y,
			palette,
		)
		output = output_dir / f"frame_{index:02d}.png"
		frame.save(output, format="PNG", optimize=True)
		outputs.append(output)
	return outputs


def main() -> int:
	args = parse_args()
	project_root = args.project_root.resolve()
	review_root = project_root / "art_review" / "lgd_cozy_pixel_v2_animation"
	output_root = args.output_dir.resolve()

	specifications = {
		"hana_walk_side": {
			"source": review_root / "hana_walk_motion_reference_v6.png",
			"bounds": (
				(76, 328, 235, 589), (288, 331, 425, 592),
				(497, 330, 641, 593), (686, 322, 830, 591),
				(887, 331, 1044, 591), (1086, 331, 1223, 591),
				(1278, 328, 1415, 591), (1467, 324, 1609, 591),
			),
			"cell_size": (64, 64), "max_sprite_size": (50, 44),
			"baseline_y": 55, "palette": HANA_PALETTE,
		},
		"hana_walk_down": {
			"source": review_root / "hana_vertical_walk_motion_reference_v6.png",
			"bounds": (
				(63, 194, 176, 408), (270, 195, 381, 409),
				(473, 193, 584, 408), (677, 189, 787, 405),
				(880, 187, 991, 406), (1086, 189, 1197, 408),
				(1291, 194, 1402, 409), (1496, 194, 1606, 408),
			),
			"cell_size": (64, 64), "max_sprite_size": (32, 44),
			"baseline_y": 55, "palette": HANA_PALETTE,
		},
		"hana_walk_up": {
			"source": review_root / "hana_vertical_walk_motion_reference_v6.png",
			"bounds": (
				(59, 503, 176, 722), (263, 503, 379, 722),
				(467, 503, 582, 722), (671, 501, 788, 722),
				(875, 500, 991, 722), (1082, 500, 1199, 722),
				(1284, 501, 1401, 722), (1489, 502, 1606, 722),
			),
			"cell_size": (64, 64), "max_sprite_size": (32, 44),
			"baseline_y": 55, "palette": HANA_PALETTE,
		},
		"glider_idle": {
			"source": review_root / "glider_animation_review_v3.png",
			"bounds": (
				(491, 69, 589, 224), (693, 69, 791, 224),
				(893, 69, 991, 224), (1097, 69, 1236, 224),
			),
			"cell_size": (64, 64), "max_sprite_size": (36, 38),
			"baseline_y": 55, "palette": GLIDER_PALETTE,
		},
		"glider_trot": {
			"source": review_root / "glider_trot_motion_reference_v4.png",
			"bounds": (
				(62, 267, 293, 414), (336, 298, 543, 414),
				(590, 268, 818, 412), (838, 290, 1105, 414),
				(1167, 287, 1362, 414), (1392, 287, 1637, 414),
			),
			"cell_size": (64, 64), "max_sprite_size": (56, 32),
			"baseline_y": 55, "palette": GLIDER_PALETTE,
		},
		"glider_transition": {
			"source": review_root / "glider_trot_motion_reference_v4.png",
			"bounds": (
				(471, 551, 627, 719), (702, 608, 927, 719),
				(996, 596, 1234, 719),
			),
			"cell_size": (64, 64), "max_sprite_size": (56, 38),
			"baseline_y": 55, "palette": GLIDER_PALETTE,
		},
		"helper_mouse_idle": {
			"source": review_root / "helper_mouse_animation_review_v3.png",
			"bounds": (
				(398, 98, 598, 246), (649, 101, 836, 246),
				(886, 99, 1066, 246), (1122, 103, 1318, 245),
			),
			"cell_size": (32, 32), "max_sprite_size": (29, 21),
			"baseline_y": 27, "palette": MOUSE_PALETTE,
		},
		"helper_mouse_scamper": {
			"source": review_root / "helper_mouse_scamper_motion_reference_v4.png",
			"bounds": (
				(39, 387, 283, 524), (307, 412, 542, 537),
				(581, 396, 825, 530), (853, 402, 1089, 538),
				(1116, 413, 1349, 538), (1381, 396, 1608, 530),
			),
			"cell_size": (32, 32), "max_sprite_size": (30, 18),
			"baseline_y": 27, "palette": MOUSE_PALETTE,
		},
	}

	manifest: dict[str, object] = {
		"schema_version": 1,
		"workflow": "image-generation motion references, deterministic native-grid reduction",
		"seed": None,
		"animations": {},
	}
	for name, specification in specifications.items():
		outputs = _write_animation_frames(
			specification["source"],
			specification["bounds"],
			output_root / name,
			specification["cell_size"],
			specification["max_sprite_size"],
			specification["baseline_y"],
			specification["palette"],
		)
		manifest["animations"][name] = {
			"source": str(specification["source"]),
			"cell_size": list(specification["cell_size"]),
			"baseline_y": specification["baseline_y"],
			"frame_count": len(outputs),
			"palette": ["#%02X%02X%02X" % color for color in specification["palette"]],
			"frames": [str(path) for path in outputs],
		}
	manifest_path = output_root / "productionize_manifest.json"
	manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
	print(manifest_path)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
