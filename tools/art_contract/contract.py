#!/usr/bin/env python3
"""Deterministic LGD art-contract processor for LGD Art & Style Guide v0.3.

The processor is palette-agnostic: colors, ramps, white-listed asset ramps and
outline ink all come from JSON files supplied at run time. No palette hex values
are embedded in this module; only the six research-specified night tint bands
are kept as a fallback default.

Stages (per frame):
  1. optional edge-connected flat-background removal
  2. downscale to the native frame (premultiplied alpha)
  3. binary alpha threshold
  4. nearest-OKLab quantization, restricted to the asset class's allowed ramps
  5. optional uniform 1 px 4-connected outline on transparent pixels
"""

from __future__ import annotations

import argparse
import json
import sys
from collections import deque
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from oklab import hex_to_rgb, nearest_oklab_indices, rgb_to_hex, wcag_contrast_ratio
from palette import (
	PaletteError,
	flatten_ramps,
	load_palette_document,
	parse_ramps,
	resolve_outline_color,
)

DEFAULT_NIGHT_BANDS = [
	"#FFE3C8",
	"#FFF6E6",
	"#FFFFFF",
	"#FFD9A0",
	"#C9A6C8",
	"#6E7FA8",
]

RESAMPLERS = {
	"box": Image.Resampling.BOX,
	"nearest": Image.Resampling.NEAREST,
	"bilinear": Image.Resampling.BILINEAR,
	"bicubic": Image.Resampling.BICUBIC,
	"lanczos": Image.Resampling.LANCZOS,
}
VALID_RESAMPLERS = (*sorted(RESAMPLERS), "mode")
PURE_HEXES = {"#000000", "#FFFFFF"}


class ContractError(ValueError):
	"""Raised when the contract/palette files or processing inputs are invalid."""


@dataclass(frozen=True)
class AssetClassContract:
	name: str
	frame_size: tuple[int, int]
	allowed_ramps: tuple[str, ...]
	outline_enabled: bool
	outline_color: tuple[int, int, int] | None
	outline_color_hex: str | None
	outline_lit_color: tuple[int, int, int] | None
	outline_lit_color_hex: str | None
	alpha_threshold: int
	resample: str
	despeckle: bool
	baseline: dict[str, Any] | None
	icon_padding: int
	sheet: dict[str, Any] | None
	max_colors: int | None = None
	max_orphans: int | None = None
	forbid_ink: bool = False
	oklab_bounds: dict[str, float] | None = None


@dataclass(frozen=True)
class Contract:
	version: str
	palette_path: Path
	ramps: dict[str, list[str]]
	asset_classes: dict[str, AssetClassContract]
	night_bands: tuple[str, ...]
	generated: dict[str, Any]
	document: dict[str, Any]


def _normalize_hex(value: str, label: str) -> str:
	try:
		return rgb_to_hex(hex_to_rgb(value))
	except ValueError as exc:
		raise ContractError(f"{label} is not a 6-digit hex color: {value!r}") from exc


def _rgb_array(hex_values: list[str]) -> np.ndarray:
	return np.array([hex_to_rgb(value) for value in hex_values], dtype=np.uint8)


def validate_master_palette(
	palette_document: dict[str, Any],
	ramps: dict[str, list[str]],
	spec: dict[str, Any] | None,
) -> None:
	if not spec:
		return
	expected_ramps = spec.get("ramps")
	expected_steps = spec.get("steps_per_ramp")
	unique_colors = bool(spec.get("unique_colors", True))

	if expected_ramps is not None and len(ramps) != int(expected_ramps):
		raise ContractError(
			f"Master palette defines {len(ramps)} ramps; contract expects {expected_ramps}"
		)
	if expected_steps is not None:
		for name, steps in ramps.items():
			if len(steps) != int(expected_steps):
				raise ContractError(
					f"Ramp {name!r} has {len(steps)} steps; contract expects {expected_steps}"
				)
	expected_colors = spec.get("colors")
	if expected_colors is not None:
		total = sum(len(steps) for steps in ramps.values())
		if total != int(expected_colors):
			raise ContractError(
				f"Master palette defines {total} colors; contract expects {expected_colors}"
			)
	if unique_colors:
		seen: dict[str, str] = {}
		for name, steps in ramps.items():
			for index, value in enumerate(steps):
				if value in seen:
					raise ContractError(
						f"Duplicate master palette color {value}: "
						f"{seen[value]} and {name}:{index}"
					)
				seen[value] = f"{name}:{index}"
	if "palette_version" in spec:
		if "version" not in palette_document:
			raise ContractError(
				"Contract pins master.palette_version but the palette JSON has no 'version'"
			)
		expected_version = str(spec["palette_version"])
		palette_version = str(palette_document["version"])
		if expected_version != palette_version:
			raise ContractError(
				f"Palette version {palette_version!r} does not match contract "
				f"master.palette_version {expected_version!r}"
			)
	if bool(spec.get("locked", False)) and palette_document.get("locked") is not True:
		raise ContractError("Contract requires a locked master palette (locked: true)")
	if "locked_on" in spec:
		palette_locked_on = str(palette_document.get("locked_on"))
		if palette_locked_on != str(spec["locked_on"]):
			raise ContractError(
				f"Palette locked_on {palette_locked_on!r} does not match contract "
				f"master.locked_on {str(spec['locked_on'])!r}"
			)
	if "outline" in spec:
		palette_outline = palette_document.get("outline")
		if not isinstance(palette_outline, str):
			raise ContractError("Contract pins master.outline but palette has no 'outline'")
		expected_outline = _normalize_hex(str(spec["outline"]), "master.outline")
		actual_outline = _normalize_hex(palette_outline, "palette.outline")
		if expected_outline != actual_outline:
			raise ContractError(
				f"Palette outline {actual_outline} does not match contract "
				f"master.outline {expected_outline}"
			)


def _merge_outline(defaults: dict[str, Any], override: Any, name: str) -> dict[str, Any]:
	merged = dict(defaults)
	if override is None:
		return merged
	if isinstance(override, bool):
		merged["enabled"] = override
		return merged
	if not isinstance(override, dict):
		raise ContractError(f"asset_classes.{name}.outline must be an object or boolean")
	merged.update(override)
	return merged


def _validate_outline_fields(outline: dict[str, Any], name: str) -> None:
	connectivity = int(outline.get("connectivity", 4))
	if connectivity != 4:
		raise ContractError(
			f"asset_classes.{name}.outline.connectivity must be 4 (got {connectivity})"
		)
	thickness = int(outline.get("thickness", 1))
	if thickness != 1:
		raise ContractError(
			f"asset_classes.{name}.outline.thickness must be 1 (got {thickness})"
		)


def load_contract(contract_path: Path, palette_path: Path | None = None) -> Contract:
	contract_path = Path(contract_path)
	try:
		document = json.loads(contract_path.read_text(encoding="utf-8"))
	except (OSError, json.JSONDecodeError) as exc:
		raise ContractError(f"Could not read contract JSON {contract_path}: {exc}") from exc
	if not isinstance(document, dict):
		raise ContractError(f"Contract {contract_path} must be a JSON object")

	resolved_palette_path: Path
	if palette_path is not None:
		resolved_palette_path = Path(palette_path)
	elif isinstance(document.get("palette_file"), str):
		raw = Path(document["palette_file"])
		resolved_palette_path = raw if raw.is_absolute() else contract_path.parent / raw
	else:
		raise ContractError(
			"Contract must set 'palette_file' or the caller must pass --palette"
		)

	try:
		palette_document = load_palette_document(resolved_palette_path)
		ramps = parse_ramps(palette_document)
	except PaletteError as exc:
		raise ContractError(str(exc)) from exc

	master_spec = document.get("master")
	if master_spec is not None and not isinstance(master_spec, dict):
		raise ContractError("Contract 'master' must be an object")
	validate_master_palette(palette_document, ramps, master_spec)

	version = str(document.get("contract_version", document.get("version", "unversioned")))

	alpha_defaults = document.get("alpha", {})
	if not isinstance(alpha_defaults, dict):
		raise ContractError("Contract 'alpha' must be an object")
	threshold = int(alpha_defaults.get("threshold", 128))
	if not 0 <= threshold <= 255:
		raise ContractError(f"alpha.threshold must be 0-255 (got {threshold})")

	outline_defaults = document.get("outline", {})
	if not isinstance(outline_defaults, dict):
		raise ContractError("Contract 'outline' must be an object")

	night_raw = document.get("night_bands", DEFAULT_NIGHT_BANDS)
	if not isinstance(night_raw, list) or not night_raw:
		raise ContractError("Contract 'night_bands' must be a non-empty list of hex colors")
	night_bands = tuple(
		_normalize_hex(str(value), f"night_bands[{index}]")
		for index, value in enumerate(night_raw)
	)

	generated = document.get("generated", {})
	if not isinstance(generated, dict):
		raise ContractError("Contract 'generated' must be an object")

	classes_raw = document.get("asset_classes")
	if not isinstance(classes_raw, dict) or not classes_raw:
		raise ContractError("Contract must define a non-empty 'asset_classes' object")

	asset_classes: dict[str, AssetClassContract] = {}
	for name, raw in classes_raw.items():
		if not isinstance(raw, dict):
			raise ContractError(f"asset_classes.{name} must be an object")
		frame_size = raw.get("frame_size")
		if (
			not isinstance(frame_size, list)
			or len(frame_size) != 2
			or not all(isinstance(v, int) and v > 0 for v in frame_size)
		):
			raise ContractError(
				f"asset_classes.{name}.frame_size must be [width, height] positive integers"
			)
		allowed_ramps = raw.get("allowed_ramps")
		if not isinstance(allowed_ramps, list) or not allowed_ramps:
			raise ContractError(
				f"asset_classes.{name}.allowed_ramps must be a non-empty list of ramp names"
			)
		for ramp_name in allowed_ramps:
			if ramp_name not in ramps:
				raise ContractError(
					f"asset_classes.{name}.allowed_ramps references unknown ramp {ramp_name!r}"
				)

		outline_cfg = _merge_outline(outline_defaults, raw.get("outline"), name)
		outline_enabled = bool(outline_cfg.get("enabled", True))
		_validate_outline_fields(outline_cfg, name)
		outline_hex: str | None = None
		outline_rgb: tuple[int, int, int] | None = None
		outline_lit_hex: str | None = None
		outline_lit_rgb: tuple[int, int, int] | None = None
		if outline_enabled:
			if "color" not in outline_cfg:
				raise ContractError(
					f"asset_classes.{name}.outline.color is required when outline is enabled"
				)
			try:
				outline_rgb = resolve_outline_color(str(outline_cfg["color"]), ramps)
			except PaletteError as exc:
				raise ContractError(str(exc)) from exc
			outline_hex = rgb_to_hex(outline_rgb)
			if outline_cfg.get("lit_color"):
				try:
					outline_lit_rgb = resolve_outline_color(
						str(outline_cfg["lit_color"]), ramps
					)
				except PaletteError as exc:
					raise ContractError(str(exc)) from exc
				outline_lit_hex = rgb_to_hex(outline_lit_rgb)

		class_alpha = raw.get("alpha", {})
		if not isinstance(class_alpha, dict):
			raise ContractError(f"asset_classes.{name}.alpha must be an object")
		class_threshold = int(class_alpha.get("threshold", threshold))
		if not 0 <= class_threshold <= 255:
			raise ContractError(
				f"asset_classes.{name}.alpha.threshold must be 0-255 (got {class_threshold})"
			)

		resample = str(raw.get("resample", document.get("resample", "box")))
		if resample not in VALID_RESAMPLERS:
			raise ContractError(
				f"asset_classes.{name}.resample must be one of {list(VALID_RESAMPLERS)}"
			)

		despeckle = bool(raw.get("despeckle", document.get("despeckle", False)))

		max_colors = raw.get("max_colors")
		if max_colors is not None:
			max_colors = int(max_colors)
			if max_colors <= 0:
				raise ContractError(f"asset_classes.{name}.max_colors must be > 0")

		max_orphans = raw.get("max_orphans")
		if max_orphans is not None:
			max_orphans = int(max_orphans)
			if max_orphans < 0:
				raise ContractError(f"asset_classes.{name}.max_orphans must be >= 0")

		forbid_ink = bool(raw.get("forbid_ink", False))

		oklab_bounds_raw = raw.get("oklab_bounds")
		oklab_bounds: dict[str, float] | None = None
		if oklab_bounds_raw is not None:
			if not isinstance(oklab_bounds_raw, dict):
				raise ContractError(f"asset_classes.{name}.oklab_bounds must be an object")
			oklab_bounds = {}
			for key in ("min_l", "max_l", "max_c"):
				if key in oklab_bounds_raw:
					oklab_bounds[key] = float(oklab_bounds_raw[key])

		baseline = raw.get("baseline")
		if baseline is not None:
			if not isinstance(baseline, dict):
				raise ContractError(f"asset_classes.{name}.baseline must be an object")
			if "outline_y" not in baseline:
				raise ContractError(
					f"asset_classes.{name}.baseline must define outline_y"
				)
			baseline = dict(baseline)
			baseline["outline_y"] = int(baseline["outline_y"])
			if "feet_y" in baseline:
				baseline["feet_y"] = int(baseline["feet_y"])
			baseline["tolerance_px"] = int(baseline.get("tolerance_px", 1))

		icon_padding = int(raw.get("icon_padding", 0))
		if icon_padding < 0:
			raise ContractError(f"asset_classes.{name}.icon_padding must be >= 0")

		sheet = raw.get("sheet")
		if sheet is not None:
			if not isinstance(sheet, dict):
				raise ContractError(f"asset_classes.{name}.sheet must be an object")
			sheet = dict(sheet)
			cols = int(sheet.get("cols", 0))
			rows = int(sheet.get("rows", 0))
			if cols <= 0 or rows <= 0:
				raise ContractError(
					f"asset_classes.{name}.sheet must define positive cols and rows"
				)
			sheet["cols"] = cols
			sheet["rows"] = rows
			if "left_row" in sheet:
				sheet["left_row"] = int(sheet["left_row"])
			if "right_row" in sheet:
				sheet["right_row"] = int(sheet["right_row"])
			for key in ("left_row", "right_row"):
				if key in sheet and not 0 <= sheet[key] < rows:
					raise ContractError(
						f"asset_classes.{name}.sheet.{key} must be 0-based within 0..{rows - 1}"
					)
			sheet["mirror_check"] = bool(sheet.get("mirror_check", True))

		asset_classes[str(name)] = AssetClassContract(
			name=str(name),
			frame_size=(int(frame_size[0]), int(frame_size[1])),
			allowed_ramps=tuple(str(item) for item in allowed_ramps),
			outline_enabled=outline_enabled,
			outline_color=outline_rgb,
			outline_color_hex=outline_hex,
			outline_lit_color=outline_lit_rgb,
			outline_lit_color_hex=outline_lit_hex,
			alpha_threshold=class_threshold,
			resample=resample,
			despeckle=despeckle,
			baseline=baseline,
			icon_padding=icon_padding,
			sheet=sheet,
			max_colors=max_colors,
			max_orphans=max_orphans,
			forbid_ink=forbid_ink,
			oklab_bounds=oklab_bounds,
		)

	return Contract(
		version=version,
		palette_path=resolved_palette_path,
		ramps=ramps,
		asset_classes=asset_classes,
		night_bands=night_bands,
		generated=dict(generated),
		document=document,
	)


def get_asset_class(contract: Contract, name: str) -> AssetClassContract:
	try:
		return contract.asset_classes[name]
	except KeyError as exc:
		available = ", ".join(sorted(contract.asset_classes))
		raise ContractError(
			f"Unknown asset class {name!r}; available: {available}"
		) from exc


def allowed_palette_hexes(contract: Contract, asset: AssetClassContract) -> list[str]:
	return [entry[2] for entry in flatten_ramps(contract.ramps, list(asset.allowed_ramps))]


def _color_distance_squared(left: tuple[int, ...], right: tuple[int, ...]) -> int:
	return sum((int(left[index]) - int(right[index])) ** 2 for index in range(3))


def remove_edge_background(image: Image.Image, tolerance: float) -> Image.Image:
	"""Remove only flat background connected to the image border."""

	result = image.convert("RGBA")
	if tolerance <= 0:
		return result
	pixels = result.load()
	width, height = result.size
	corners = [
		pixels[0, 0],
		pixels[width - 1, 0],
		pixels[0, height - 1],
		pixels[width - 1, height - 1],
	]
	# Already-cutout art: do not sample a transparent corner and erase dark ink.
	if any(color[3] == 0 for color in corners):
		return result
	background = tuple(
		round(sum(color[channel] for color in corners) / len(corners))
		for channel in range(3)
	)
	limit = tolerance * tolerance
	queue: deque[tuple[int, int]] = deque()
	for x in range(width):
		queue.append((x, 0))
		queue.append((x, height - 1))
	for y in range(height):
		queue.append((0, y))
		queue.append((width - 1, y))
	seen: set[tuple[int, int]] = set()
	while queue:
		x, y = queue.popleft()
		if (x, y) in seen:
			continue
		seen.add((x, y))
		color = pixels[x, y]
		if color[3] == 0 or _color_distance_squared(color[:3], background) <= limit:
			pixels[x, y] = (0, 0, 0, 0)
			if x > 0:
				queue.append((x - 1, y))
			if x + 1 < width:
				queue.append((x + 1, y))
			if y > 0:
				queue.append((x, y - 1))
			if y + 1 < height:
				queue.append((x, y + 1))
	return result


def _resize_rgba_mode(
	image: Image.Image,
	target_size: tuple[int, int],
	alpha_threshold: int = 128,
) -> Image.Image:
	"""Naming-first majority-vote downscale (avoids RGB averaging edge fringes)."""

	src = np.asarray(image.convert("RGBA"), dtype=np.uint8)
	src_h, src_w = src.shape[:2]
	dst_w, dst_h = target_size
	if (src_w, src_h) == (dst_w, dst_h):
		return Image.fromarray(src, mode="RGBA")
	out = np.zeros((dst_h, dst_w, 4), dtype=np.uint8)
	y_edges = np.linspace(0, src_h, dst_h + 1, dtype=int)
	x_edges = np.linspace(0, src_w, dst_w + 1, dtype=int)
	for dy in range(dst_h):
		y0, y1 = int(y_edges[dy]), max(int(y_edges[dy + 1]), int(y_edges[dy]) + 1)
		for dx in range(dst_w):
			x0, x1 = int(x_edges[dx]), max(int(x_edges[dx + 1]), int(x_edges[dx]) + 1)
			cell = src[y0:y1, x0:x1]
			opaque = cell[:, :, 3] >= alpha_threshold
			if opaque.mean() < 0.5:
				continue
			rgb = cell[:, :, :3][opaque].reshape(-1, 3)
			# Pack RGB into 24-bit int for fast exact mode voting
			packed = (
				(rgb[:, 0].astype(np.uint32) << 16)
				| (rgb[:, 1].astype(np.uint32) << 8)
				| rgb[:, 2].astype(np.uint32)
			)
			values, counts = np.unique(packed, return_counts=True)
			winner = int(values[int(np.argmax(counts))])
			out[dy, dx, 0] = (winner >> 16) & 0xFF
			out[dy, dx, 1] = (winner >> 8) & 0xFF
			out[dy, dx, 2] = winner & 0xFF
			out[dy, dx, 3] = 255
	return Image.fromarray(out, mode="RGBA")


def _resize_rgba_premultiplied(
	image: Image.Image,
	target_size: tuple[int, int],
	resample_name: str,
	alpha_threshold: int = 128,
) -> Image.Image:
	if image.size == target_size:
		return image.convert("RGBA")
	if resample_name == "mode":
		return _resize_rgba_mode(image, target_size, alpha_threshold)
	arr = np.asarray(image.convert("RGBA"), dtype=np.float64) / 255.0
	alpha = arr[:, :, 3]
	premultiplied = np.empty_like(arr)
	premultiplied[:, :, :3] = arr[:, :, :3] * alpha[:, :, None]
	premultiplied[:, :, 3] = alpha
	resized_channels: list[np.ndarray] = []
	resampler = RESAMPLERS[resample_name]
	for channel in range(4):
		channel_image = Image.fromarray(premultiplied[:, :, channel].astype(np.float32), mode="F")
		resized = channel_image.resize(target_size, resampler)
		resized_channels.append(np.asarray(resized, dtype=np.float64))
	out_alpha = np.clip(resized_channels[3], 0.0, 1.0)
	out_rgb = np.zeros((target_size[1], target_size[0], 3), dtype=np.float64)
	nonzero = out_alpha > 1e-6
	for channel in range(3):
		out_rgb[:, :, channel][nonzero] = (
			np.clip(resized_channels[channel][nonzero], 0.0, None) / out_alpha[nonzero]
		)
	out = np.zeros((target_size[1], target_size[0], 4), dtype=np.uint8)
	out[:, :, :3] = np.clip(np.rint(out_rgb * 255.0), 0, 255).astype(np.uint8)
	out[:, :, 3] = np.clip(np.rint(out_alpha * 255.0), 0, 255).astype(np.uint8)
	return Image.fromarray(out, mode="RGBA")


def dilate_4(mask: np.ndarray) -> np.ndarray:
	"""4-connected cross dilation by 1 px (GrowMask expand=1, tapered corners)."""

	dilated = mask.astype(bool).copy()
	if mask.shape[0] > 1:
		dilated[1:, :] |= mask[:-1, :]
		dilated[:-1, :] |= mask[1:, :]
	if mask.shape[1] > 1:
		dilated[:, 1:] |= mask[:, :-1]
		dilated[:, :-1] |= mask[:, 1:]
	return dilated


def despeckle_4(rgba: np.ndarray) -> tuple[np.ndarray, int]:
	"""4-neighbor majority despeckle: replace isolated interior pixels whose 3-4
	orthogonal opaque neighbors all share a single different RGB color."""

	result = rgba.copy()
	height, width = rgba.shape[:2]
	if height < 3 or width < 3:
		return result, 0
	alpha = rgba[:, :, 3]
	replaced = 0
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if alpha[y, x] == 0:
				continue
			neighbors = (
				rgba[y - 1, x],
				rgba[y + 1, x],
				rgba[y, x - 1],
				rgba[y, x + 1],
			)
			opaque_rgbs = [
				(int(n[0]), int(n[1]), int(n[2])) for n in neighbors if n[3] > 0
			]
			if len(opaque_rgbs) < 3:
				continue
			current = (int(rgba[y, x, 0]), int(rgba[y, x, 1]), int(rgba[y, x, 2]))
			counts: dict[tuple[int, int, int], int] = {}
			for color in opaque_rgbs:
				counts[color] = counts.get(color, 0) + 1
			best_color, best_count = max(counts.items(), key=lambda item: item[1])
			if best_count >= 3 and best_color != current:
				result[y, x, :3] = best_color
				replaced += 1
	return result, replaced


def apply_outline(
	rgba: np.ndarray,
	opaque_mask: np.ndarray,
	outline_rgb: tuple[int, int, int],
	lit_outline_rgb: tuple[int, int, int] | None = None,
) -> np.ndarray:
	"""Add a 1 px 4-connected outline to transparent pixels touching content.

	When lit_outline_rgb is supplied, exterior outline pixels on the upper-left
	directly lit silhouette edge (opaque neighbor right/below, transparent above/left)
	receive lit_outline_rgb (directional sel-out).
	"""

	if not opaque_mask.any():
		return rgba
	ring = dilate_4(opaque_mask) & ~opaque_mask
	result = rgba.copy()
	result[ring, :3] = outline_rgb
	result[ring, 3] = 255
	if lit_outline_rgb is not None:
		h, w = opaque_mask.shape
		has_above = np.zeros_like(opaque_mask)
		has_left = np.zeros_like(opaque_mask)
		has_below = np.zeros_like(opaque_mask)
		has_right = np.zeros_like(opaque_mask)
		if h > 1:
			has_above[1:, :] = opaque_mask[:-1, :]
			has_below[:-1, :] = opaque_mask[1:, :]
		if w > 1:
			has_left[:, 1:] = opaque_mask[:, :-1]
			has_right[:, :-1] = opaque_mask[:, 1:]
		lit_ring = ring & (has_below | has_right) & ~has_above & ~has_left
		result[lit_ring, :3] = lit_outline_rgb
	return result


def process_cell(
	image: Image.Image,
	asset: AssetClassContract,
	contract: Contract,
	*,
	resample: str | None = None,
	outline: bool | None = None,
	alpha_threshold: int | None = None,
	background_tolerance: float = 0.0,
	despeckle: bool | None = None,
) -> tuple[Image.Image, dict[str, Any]]:
	"""Run all deterministic contract stages on one frame."""

	resample_name = resample or asset.resample
	if resample_name not in VALID_RESAMPLERS:
		raise ContractError(f"Unknown resample method {resample_name!r}")
	threshold = asset.alpha_threshold if alpha_threshold is None else int(alpha_threshold)
	if not 0 <= threshold <= 255:
		raise ContractError(f"alpha threshold must be 0-255 (got {threshold})")
	outline_enabled = asset.outline_enabled if outline is None else bool(outline)
	if outline_enabled and asset.outline_color is None:
		raise ContractError(f"Asset class {asset.name!r} has no outline color")
	despeckle_enabled = asset.despeckle if despeckle is None else bool(despeckle)

	working = image.convert("RGBA")
	if background_tolerance and background_tolerance > 0:
		working = remove_edge_background(working, background_tolerance)
	working = _resize_rgba_premultiplied(working, asset.frame_size, resample_name, threshold)
	arr = np.asarray(working, dtype=np.uint8).copy()
	opaque_mask = arr[:, :, 3] >= threshold
	allowed_hexes = allowed_palette_hexes(contract, asset)
	palette_rgb = _rgb_array(allowed_hexes)

	out = np.zeros_like(arr)
	outline_ring_pixels = 0
	despeckled_pixels = 0
	if opaque_mask.any():
		palette_indices = nearest_oklab_indices(arr[opaque_mask, :3], palette_rgb)
		out[opaque_mask, :3] = palette_rgb[palette_indices]
		out[opaque_mask, 3] = 255
	if despeckle_enabled and opaque_mask.any():
		out, despeckled_pixels = despeckle_4(out)
	if outline_enabled and opaque_mask.any():
		out = apply_outline(
			out,
			opaque_mask,
			asset.outline_color or (0, 0, 0),
			asset.outline_lit_color,
		)
		outline_ring_pixels = int((dilate_4(opaque_mask) & ~opaque_mask).sum())

	result_image = Image.fromarray(out, mode="RGBA")
	opaque_colors = {
		rgb_to_hex(out[y, x, :3])
		for y in range(out.shape[0])
		for x in range(out.shape[1])
		if out[y, x, 3] == 255
	}
	stats = {
		"frame_size": [asset.frame_size[0], asset.frame_size[1]],
		"resample": resample_name,
		"alpha_threshold": threshold,
		"despeckle": despeckle_enabled,
		"despeckled_pixels": despeckled_pixels,
		"outline_enabled": outline_enabled,
		"outline_color": asset.outline_color_hex if outline_enabled else None,
		"outline_lit_color": asset.outline_lit_color_hex if outline_enabled else None,
		"outline_pixels": outline_ring_pixels,
		"opaque_colors": sorted(opaque_colors),
		"opaque_color_count": len(opaque_colors),
		"opaque_pixels": int(opaque_mask.sum()),
	}
	return result_image, stats


def process_image(
	image: Image.Image,
	asset: AssetClassContract,
	contract: Contract,
	*,
	cols: int = 1,
	rows: int = 1,
	resample: str | None = None,
	outline: bool | None = None,
	alpha_threshold: int | None = None,
	background_tolerance: float = 0.0,
	despeckle: bool | None = None,
) -> tuple[Image.Image, dict[str, Any]]:
	"""Process a single frame or a row-major sheet; cells never bleed outlines."""

	if cols <= 0 or rows <= 0:
		raise ContractError("cols and rows must be positive integers")
	if image.width % cols != 0 or image.height % rows != 0:
		raise ContractError(
			f"Image size {image.width}x{image.height} is not divisible by {cols}x{rows}"
		)
	source_w = image.width // cols
	source_h = image.height // rows
	target_w, target_h = asset.frame_size
	sheet = Image.new("RGBA", (target_w * cols, target_h * rows), (0, 0, 0, 0))
	all_colors: set[str] = set()
	outline_pixels = 0
	despeckled_pixels = 0
	for row in range(rows):
		for col in range(cols):
			box = (
				col * source_w,
				row * source_h,
				(col + 1) * source_w,
				(row + 1) * source_h,
			)
			cell = image.crop(box).convert("RGBA")
			processed, cell_stats = process_cell(
				cell,
				asset,
				contract,
				resample=resample,
				outline=outline,
				alpha_threshold=alpha_threshold,
				background_tolerance=background_tolerance,
				despeckle=despeckle,
			)
			sheet.paste(processed, (col * target_w, row * target_h))
			all_colors.update(cell_stats["opaque_colors"])
			outline_pixels += cell_stats["outline_pixels"]
			despeckled_pixels += cell_stats["despeckled_pixels"]
	despeckle_enabled = asset.despeckle if despeckle is None else bool(despeckle)
	stats = {
		"frame_size": [target_w, target_h],
		"cols": cols,
		"rows": rows,
		"sheet_size": [target_w * cols, target_h * rows],
		"resample": resample or asset.resample,
		"alpha_threshold": asset.alpha_threshold if alpha_threshold is None else int(alpha_threshold),
		"despeckle": despeckle_enabled,
		"despeckled_pixels": despeckled_pixels,
		"outline_enabled": asset.outline_enabled if outline is None else bool(outline),
		"outline_color": (
			asset.outline_color_hex
			if (asset.outline_enabled if outline is None else bool(outline))
			else None
		),
		"outline_lit_color": (
			asset.outline_lit_color_hex
			if (asset.outline_enabled if outline is None else bool(outline))
			else None
		),
		"opaque_colors": sorted(all_colors),
		"opaque_color_count": len(all_colors),
		"outline_pixels": outline_pixels,
	}
	return sheet, stats


def make_preview(image: Image.Image, scale: int = 4) -> Image.Image:
	if scale <= 0:
		raise ContractError("preview scale must be a positive integer")
	return image.resize(
		(image.width * scale, image.height * scale),
		Image.Resampling.NEAREST,
	)


def make_nightbands(
	image: Image.Image,
	bands: tuple[str, ...] | list[str],
	scale: int = 4,
	pad: int = 8,
	label_height: int = 18,
) -> Image.Image:
	"""Preview the sprite multiplied by each CanvasModulate tint band."""

	sprite = make_preview(image, scale)
	cell_w, cell_h = sprite.size
	tile_w = cell_w + pad * 2
	tile_h = cell_h + pad * 2 + label_height
	canvas = Image.new("RGBA", (tile_w * len(bands), tile_h), (20, 20, 24, 255))
	draw = ImageDraw.Draw(canvas)
	try:
		font = ImageFont.load_default()
	except Exception:  # pragma: no cover - Pillow always ships a default font
		font = None
	sprite_arr = np.asarray(sprite, dtype=np.float64)
	sprite_alpha = sprite_arr[:, :, 3:4] / 255.0
	sprite_rgb = sprite_arr[:, :, :3]
	checker_pair = (np.array([108.0, 114.0, 100.0]), np.array([88.0, 94.0, 84.0]))
	yy, xx = np.indices((cell_h, cell_w))
	checker = np.where(
		(((xx // 16) + (yy // 16)) % 2 == 0)[:, :, None],
		checker_pair[0],
		checker_pair[1],
	)
	for index, band in enumerate(bands):
		tint = np.array(hex_to_rgb(band), dtype=np.float64) / 255.0
		background = checker * tint
		tinted_sprite = sprite_rgb * tint
		composite = tinted_sprite * sprite_alpha + background * (1.0 - sprite_alpha)
		tile = Image.fromarray(
			np.clip(np.rint(composite), 0, 255).astype(np.uint8),
			mode="RGB",
		).convert("RGBA")
		x0 = index * tile_w + pad
		y0 = pad
		canvas.paste(tile, (x0, y0))
		draw.text(
			(x0, y0 + cell_h + pad),
			_normalize_hex(band, "night band"),
			fill=(235, 235, 230, 255),
			font=font,
		)
	return canvas


def build_manifest(
	*,
	input_path: Path,
	output_path: Path,
	contract: Contract,
	asset: AssetClassContract,
	stats: dict[str, Any],
	cols: int,
	rows: int,
	resample: str | None,
	outline: bool | None,
	alpha_threshold: int | None,
	background_tolerance: float,
	preview_path: Path | None = None,
	nightbands_path: Path | None = None,
	manifest_path: Path | None = None,
) -> dict[str, Any]:
	outline_enabled = asset.outline_enabled if outline is None else bool(outline)
	return {
		"schema": "lgd.art_contract.manifest.v1",
		"contract_version": contract.version,
		"asset_class": asset.name,
		"allowed_ramps": list(asset.allowed_ramps),
		"palette_file": contract.palette_path.name,
		"input": input_path.name,
		"output": output_path.name,
		"manifest": manifest_path.name if manifest_path else None,
		"preview": preview_path.name if preview_path else None,
		"nightbands": nightbands_path.name if nightbands_path else None,
		"sheet": {"cols": cols, "rows": rows},
		"frame_size": list(asset.frame_size),
		"resample": resample or asset.resample,
		"alpha_threshold": asset.alpha_threshold if alpha_threshold is None else int(alpha_threshold),
		"outline": {
			"enabled": outline_enabled,
			"color": asset.outline_color_hex if outline_enabled else None,
			"connectivity": 4,
			"thickness": 1,
		},
		"background_tolerance": background_tolerance,
		"night_bands": list(contract.night_bands),
		"stats": stats,
	}


def _cmd_process(args: argparse.Namespace) -> int:
	contract = load_contract(args.contract, args.palette)
	asset = get_asset_class(contract, args.asset_class)
	if args.cols <= 0 or args.rows <= 0:
		raise ContractError("--cols and --rows must be positive integers")
	try:
		with Image.open(args.input) as source:
			source.load()
			image = source.convert("RGBA")
	except OSError as exc:
		raise ContractError(f"Could not read input image {args.input}: {exc}") from exc

	result, stats = process_image(
		image,
		asset,
		contract,
		cols=args.cols,
		rows=args.rows,
		resample=args.resample,
		outline=False if args.no_outline else None,
		alpha_threshold=args.alpha_threshold,
		background_tolerance=args.background_tolerance,
		despeckle=True if args.despeckle else (False if args.no_despeckle else None),
	)
	args.output.parent.mkdir(parents=True, exist_ok=True)
	result.save(args.output, format="PNG")

	preview_path: Path | None = None
	if args.preview is not None:
		preview_path = args.preview
		preview_path.parent.mkdir(parents=True, exist_ok=True)
		make_preview(result, args.preview_scale).save(preview_path, format="PNG")

	night_path: Path | None = None
	if args.nightbands is not None:
		night_path = args.nightbands
		night_path.parent.mkdir(parents=True, exist_ok=True)
		make_nightbands(result, contract.night_bands, args.preview_scale).save(
			night_path, format="PNG"
		)

	manifest_path = args.manifest
	if manifest_path is None:
		manifest_path = args.output.with_suffix(".contract.json")
	manifest_path.parent.mkdir(parents=True, exist_ok=True)
	outline_override = False if args.no_outline else None
	manifest = build_manifest(
		input_path=args.input,
		output_path=args.output,
		contract=contract,
		asset=asset,
		stats=stats,
		cols=args.cols,
		rows=args.rows,
		resample=args.resample,
		outline=outline_override,
		alpha_threshold=args.alpha_threshold,
		background_tolerance=args.background_tolerance,
		preview_path=preview_path,
		nightbands_path=night_path,
		manifest_path=manifest_path,
	)
	manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
	print(
		json.dumps(
			{
				"ok": True,
				"output": str(args.output),
				"manifest": str(manifest_path),
				"sheet_size": stats["sheet_size"],
				"opaque_color_count": stats["opaque_color_count"],
				"opaque_colors": stats["opaque_colors"],
			},
			indent=2,
		)
	)
	return 0


def _cmd_palette_check(args: argparse.Namespace) -> int:
	try:
		document = load_palette_document(args.palette)
		ramps = parse_ramps(document)
	except PaletteError as exc:
		print(f"error: {exc}", file=sys.stderr)
		return 2
	issues: list[str] = []
	seen: dict[str, str] = {}
	for name, steps in ramps.items():
		if args.expect_steps is not None and len(steps) != args.expect_steps:
			issues.append(
				f"ramp {name!r} has {len(steps)} steps, expected {args.expect_steps}"
			)
		for index, value in enumerate(steps):
			if value in PURE_HEXES:
				issues.append(f"ramp {name!r} step {index} uses forbidden pure color {value}")
			if value in seen:
				issues.append(f"duplicate color {value} at {seen[value]} and {name}:{index}")
			seen[value] = f"{name}:{index}"
	if args.expect_ramps is not None and len(ramps) != args.expect_ramps:
		issues.append(
			f"palette has {len(ramps)} ramps, expected {args.expect_ramps}"
		)
	if args.expect_colors is not None and len(seen) != args.expect_colors:
		issues.append(
			f"palette has {len(seen)} unique colors, expected {args.expect_colors}"
		)
	report = {
		"palette": str(args.palette),
		"name": document.get("name"),
		"version": document.get("version"),
		"locked": document.get("locked"),
		"locked_on": document.get("locked_on"),
		"outline": document.get("outline"),
		"ramp_count": len(ramps),
		"color_count": sum(len(steps) for steps in ramps.values()),
		"unique_colors": len(seen),
		"ramps": {name: list(steps) for name, steps in ramps.items()},
		"valid": not issues,
		"issues": issues,
	}
	print(json.dumps(report, indent=2))
	return 0 if not issues else 1


def _cmd_wcag_check(args: argparse.Namespace) -> int:
	ramps: dict[str, list[str]] = {}
	if args.palette is not None:
		document = load_palette_document(args.palette)
		ramps = parse_ramps(document)
	surface_rgb = resolve_outline_color(args.surface, ramps)
	ink_rgb = resolve_outline_color(args.ink, ramps)
	ratio = wcag_contrast_ratio(surface_rgb, ink_rgb)
	if ratio >= 7.0:
		grade = "AAA"
	elif ratio >= 4.5:
		grade = "AA"
	elif ratio >= 3.0:
		grade = "UI_ONLY"
	else:
		grade = "FAIL"
	ok = ratio >= float(args.min_ratio)
	report = {
		"surface": args.surface,
		"surface_hex": rgb_to_hex(surface_rgb),
		"ink": args.ink,
		"ink_hex": rgb_to_hex(ink_rgb),
		"contrast_ratio": round(ratio, 2),
		"grade": grade,
		"min_ratio": float(args.min_ratio),
		"valid": ok,
	}
	print(json.dumps(report, indent=2))
	return 0 if ok else 1


def build_parser() -> argparse.ArgumentParser:
	parser = argparse.ArgumentParser(description=__doc__)
	subparsers = parser.add_subparsers(dest="command", required=True)

	process = subparsers.add_parser("process", help="process one frame or sheet")
	process.add_argument("input", type=Path)
	process.add_argument("output", type=Path)
	process.add_argument("--contract", type=Path, required=True)
	process.add_argument("--palette", type=Path, help="override contract palette_file")
	process.add_argument("--asset-class", required=True)
	process.add_argument("--cols", type=int, default=1)
	process.add_argument("--rows", type=int, default=1)
	process.add_argument("--resample", choices=list(VALID_RESAMPLERS))
	process.add_argument("--alpha-threshold", type=int)
	process.add_argument("--background-tolerance", type=float, default=0.0)
	process.add_argument("--no-outline", action="store_true")
	despeckle_group = process.add_mutually_exclusive_group()
	despeckle_group.add_argument("--despeckle", action="store_true")
	despeckle_group.add_argument("--no-despeckle", action="store_true")
	process.add_argument("--preview", type=Path)
	process.add_argument("--nightbands", type=Path)
	process.add_argument("--manifest", type=Path)
	process.add_argument("--preview-scale", type=int, default=4)
	process.set_defaults(func=_cmd_process)

	palette_check = subparsers.add_parser(
		"palette-check", help="validate palette shape and uniqueness"
	)
	palette_check.add_argument("--palette", type=Path, required=True)
	palette_check.add_argument("--expect-ramps", type=int)
	palette_check.add_argument("--expect-steps", type=int)
	palette_check.add_argument("--expect-colors", type=int)
	palette_check.set_defaults(func=_cmd_palette_check)

	wcag_check = subparsers.add_parser(
		"wcag-check", help="compute WCAG 2.2 contrast ratio for a UI surface/ink pair"
	)
	wcag_check.add_argument("--palette", type=Path, help="palette JSON for ramp:step tokens")
	wcag_check.add_argument("--surface", required=True, help="#RRGGBB or ramp:step")
	wcag_check.add_argument("--ink", required=True, help="#RRGGBB or ramp:step")
	wcag_check.add_argument("--min-ratio", type=float, default=4.5)
	wcag_check.set_defaults(func=_cmd_wcag_check)
	return parser


def main(argv: list[str] | None = None) -> int:
	parser = build_parser()
	args = parser.parse_args(argv)
	try:
		return int(args.func(args))
	except (ContractError, PaletteError, OSError, ValueError) as exc:
		print(f"error: {exc}", file=sys.stderr)
		return 2


if __name__ == "__main__":
	raise SystemExit(main())
