#!/usr/bin/env python3
"""Validate generated LGD pixel-art PNGs against the locked v0.3 contract.

Six automated checks (from the research / workflow):
  1. palette membership: opaque colors must be in master_palette.json and not
     pure #000000 / #FFFFFF
  2. binary alpha: alpha values are only 0 or 255
  3. canvas size (single frame or sheet layout) and icon outer padding
  4. character foot-baseline lock
  5. mirror audit: left vs flipped right sheet rows must not be >95% identical
  6. generated batch provenance: six-band preview plus batch README / manifest
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image

from contract import (
	Contract,
	ContractError,
	AssetClassContract,
	get_asset_class,
	load_contract,
	allowed_palette_hexes,
)
from oklab import hex_to_rgb, rgb_to_hex, srgb_to_oklch
from palette import PaletteError, flatten_ramps

PURE_BLACK = "#000000"
PURE_WHITE = "#FFFFFF"
MIRROR_WARN_RATIO = 0.85
MIRROR_FAIL_RATIO = 0.95


def _hex_of_rgb(color: np.ndarray | tuple[int, ...]) -> str:
	return rgb_to_hex(int(channel) for channel in color[:3])


def _resolve_layout(
	image_size: tuple[int, int],
	asset: AssetClassContract,
	cols_override: int | None,
	rows_override: int | None,
) -> tuple[int, int, tuple[int, int], bool, dict[str, Any] | None]:
	"""Return (cols, rows, expected_size, explicit_sheet, sheet_cfg)."""

	frame_w, frame_h = asset.frame_size
	if cols_override is not None or rows_override is not None:
		cols = int(cols_override or 1)
		rows = int(rows_override or 1)
		return cols, rows, (frame_w * cols, frame_h * rows), True, asset.sheet
	if asset.sheet:
		cfg = asset.sheet
		candidate = (frame_w * cfg["cols"], frame_h * cfg["rows"])
		if image_size == candidate and (cfg["cols"] > 1 or cfg["rows"] > 1):
			return cfg["cols"], cfg["rows"], candidate, True, cfg
	return 1, 1, (frame_w, frame_h), False, asset.sheet


def _cell(arr: np.ndarray, cols: int, rows: int, row: int, col: int) -> np.ndarray:
	height, width = arr.shape[:2]
	cell_h = height // rows
	cell_w = width // cols
	return arr[row * cell_h : (row + 1) * cell_h, col * cell_w : (col + 1) * cell_w]


def _count_interior_orphans(cell: np.ndarray) -> int:
	"""Count isolated 1x1 interior opaque pixels whose 4 orthogonal neighbors are
	all opaque and all differ in RGB from the pixel."""

	height, width = cell.shape[:2]
	if height < 3 or width < 3:
		return 0
	alpha = cell[:, :, 3] > 0
	rgb = cell[:, :, :3]
	center_opaque = alpha[1:-1, 1:-1]
	all_neighbors_opaque = (
		alpha[:-2, 1:-1] & alpha[2:, 1:-1] & alpha[1:-1, :-2] & alpha[1:-1, 2:]
	)
	c = rgb[1:-1, 1:-1]
	diff_up = np.any(rgb[:-2, 1:-1] != c, axis=-1)
	diff_dn = np.any(rgb[2:, 1:-1] != c, axis=-1)
	diff_lt = np.any(rgb[1:-1, :-2] != c, axis=-1)
	diff_rt = np.any(rgb[1:-1, 2:] != c, axis=-1)
	orphans = center_opaque & all_neighbors_opaque & diff_up & diff_dn & diff_lt & diff_rt
	return int(orphans.sum())


def _is_auxiliary_png(path: Path, contract: Contract) -> bool:
	generated = contract.generated
	preview_suffix = str(generated.get("preview_suffix", "_preview4x"))
	night_suffix = str(generated.get("nightbands_suffix", "_nightbands"))
	stem = path.stem
	return stem.endswith(preview_suffix) or stem.endswith(night_suffix)


def _looks_generated(path: Path) -> bool:
	return any(part.startswith("generated_") for part in path.parts)


def validate_asset(
	path: Path,
	contract: Contract,
	asset_class_name: str,
	*,
	cols: int | None = None,
	rows: int | None = None,
	require_provenance: bool | None = None,
) -> dict[str, Any]:
	asset = get_asset_class(contract, asset_class_name)
	issues: list[str] = []
	warnings: list[str] = []
	checks: dict[str, dict[str, Any]] = {}

	try:
		with Image.open(path) as source:
			source.load()
			image = source.convert("RGBA")
	except OSError as exc:
		raise ContractError(f"Could not read image {path}: {exc}") from exc
	arr = np.asarray(image, dtype=np.uint8)
	height, width = arr.shape[:2]
	image_size = (width, height)

	master_hexes = [entry[2] for entry in flatten_ramps(contract.ramps, None)]
	master_set = set(master_hexes)
	ramp_hexes = set(allowed_palette_hexes(contract, asset))
	if asset.outline_enabled and asset.outline_color_hex:
		ramp_hexes.add(asset.outline_color_hex)
	if asset.outline_enabled and asset.outline_lit_color_hex:
		ramp_hexes.add(asset.outline_lit_color_hex)

	# --- Check 1: palette membership + pure black/white prohibition ---------
	alpha = arr[:, :, 3]
	visible = alpha > 0
	if visible.any():
		flat_rgb = arr[:, :, :3][visible].reshape(-1, 3)
		opaque_colors = {_hex_of_rgb(row) for row in flat_rgb}
	else:
		opaque_colors = set()
	outside_master = sorted(opaque_colors - master_set)
	pure_banned = sorted(color for color in opaque_colors if color in (PURE_BLACK, PURE_WHITE))
	palette_bad = sorted(set(outside_master) | set(pure_banned))
	checks["palette"] = {
		"ok": not palette_bad,
		"opaque_color_count": len(opaque_colors),
		"outside_master": outside_master,
		"pure_black_or_white": pure_banned,
	}
	if outside_master:
		preview = ", ".join(outside_master[:20])
		extra = len(outside_master) - 20
		if extra > 0:
			preview += f", ... (+{extra} more; see checks.palette.outside_master)"
		issues.append(
			f"{len(outside_master)} opaque colors outside master palette: {preview}"
		)
	if pure_banned:
		issues.append("forbidden pure color(s): " + ", ".join(pure_banned))
	off_scope = sorted((opaque_colors & master_set) - ramp_hexes)
	if off_scope:
		warnings.append(
			f"colors in master palette but outside {asset.name} allowed ramps: "
			+ ", ".join(off_scope)
		)

	# --- Check 2: binary alpha ------------------------------------------------
	alpha_values = sorted({int(value) for value in np.unique(alpha)})
	partial_alpha = [value for value in alpha_values if value not in (0, 255)]
	checks["alpha"] = {
		"ok": not partial_alpha,
		"alpha_values": alpha_values,
		"partial_values": partial_alpha,
	}
	if partial_alpha:
		issues.append(f"partial alpha values present: {partial_alpha}")

	# --- Check 3: canvas size + icon padding ---------------------------------
	cols_n, rows_n, expected_size, explicit_sheet, sheet_cfg = _resolve_layout(
		image_size, asset, cols, rows
	)
	size_ok = image_size == expected_size
	icon_padding = int(asset.icon_padding or 0)
	padding_failures: list[str] = []
	if size_ok and icon_padding > 0:
		for row in range(rows_n):
			for col in range(cols_n):
				cell = _cell(arr, cols_n, rows_n, row, col)
				cell_h, cell_w = cell.shape[:2]
				ring_mask = np.zeros((cell_h, cell_w), dtype=bool)
				ring_mask[:icon_padding, :] = True
				ring_mask[-icon_padding:, :] = True
				ring_mask[:, :icon_padding] = True
				ring_mask[:, -icon_padding:] = True
				if (cell[:, :, 3][ring_mask] > 0).any():
					padding_failures.append(f"cell r{row}c{col}")
	checks["canvas"] = {
		"ok": size_ok and not padding_failures,
		"size": [width, height],
		"expected_size": [expected_size[0], expected_size[1]],
		"frame_size": [asset.frame_size[0], asset.frame_size[1]],
		"cols": cols_n,
		"rows": rows_n,
		"sheet": explicit_sheet,
		"icon_padding": icon_padding,
		"icon_padding_failures": padding_failures,
	}
	if not size_ok:
		detail = (
			f"expected {expected_size[0]}x{expected_size[1]} "
			f"({cols_n}x{rows_n} of {asset.frame_size[0]}x{asset.frame_size[1]})"
		)
		issues.append(f"wrong canvas size: found {width}x{height}, {detail}")
	if padding_failures:
		issues.append(
			f"icon content reaches outer {icon_padding}px transparent padding ring: "
			+ ", ".join(padding_failures)
		)

	# --- Check 4: character foot baseline lock -------------------------------
	baseline_cfg = asset.baseline
	if baseline_cfg is not None:
		outline_y = int(baseline_cfg["outline_y"])
		tolerance = int(baseline_cfg.get("tolerance_px", 1))
		lowest_rows: list[int | None] = []
		baseline_failures: list[str] = []
		if size_ok:
			has_any_opaque = False
			for row in range(rows_n):
				seen_empty = False
				row_has_content = False
				for col in range(cols_n):
					cell = _cell(arr, cols_n, rows_n, row, col)
					cell_visible = cell[:, :, 3] > 0
					if not cell_visible.any():
						lowest_rows.append(None)
						seen_empty = True
						if not explicit_sheet:
							baseline_failures.append(f"cell r{row}c{col} is empty")
						continue
					row_has_content = True
					has_any_opaque = True
					if explicit_sheet and seen_empty:
						baseline_failures.append(
							f"cell r{row}c{col} has content after an unused trailing cell"
						)
					ys = np.where(cell_visible.any(axis=1))[0]
					lowest = int(ys.max())
					lowest_rows.append(lowest)
					if abs(lowest - outline_y) > tolerance:
						baseline_failures.append(
							f"cell r{row}c{col} lowest row {lowest} is more than "
							f"{tolerance}px from y={outline_y}"
						)
				if explicit_sheet and not row_has_content:
					baseline_failures.append(f"row {row} has no opaque frames")
			if not has_any_opaque:
				baseline_failures.append("no opaque cells found")
		checks["baseline"] = {
			"ok": size_ok and not baseline_failures,
			"outline_y": outline_y,
			"feet_y": baseline_cfg.get("feet_y"),
			"tolerance_px": tolerance,
			"lowest_rows": lowest_rows,
			"failures": baseline_failures,
		}
		if baseline_failures:
			issues.extend(baseline_failures)
	else:
		checks["baseline"] = {"ok": True, "checked": False}

	# --- Check 5: mirror audit ------------------------------------------------
	mirror_ok = True
	mirror_report: dict[str, Any] = {"ok": True, "checked": False}
	if (
		size_ok
		and explicit_sheet
		and sheet_cfg
		and sheet_cfg.get("mirror_check", True)
		and "left_row" in sheet_cfg
		and "right_row" in sheet_cfg
	):
		left_row = int(sheet_cfg["left_row"])
		right_row = int(sheet_cfg["right_row"])
		if left_row != right_row:
			per_column: list[float | None] = []
			matches = 0
			total = 0
			unpaired: list[str] = []
			for col in range(cols_n):
				left = _cell(arr, cols_n, rows_n, left_row, col)
				right = _cell(arr, cols_n, rows_n, right_row, col)
				left_has = bool((left[:, :, 3] > 0).any())
				right_has = bool((right[:, :, 3] > 0).any())
				if not left_has and not right_has:
					per_column.append(None)
					continue
				if left_has != right_has:
					per_column.append(0.0)
					unpaired.append(
						f"column {col} ({'left' if left_has else 'right'} row only)"
					)
					continue
				flipped = np.fliplr(right)
				equal = np.all(left == flipped, axis=-1)
				ratio = float(equal.mean())
				per_column.append(round(ratio, 4))
				matches += int(equal.sum())
				total += int(equal.size)
			if total == 0:
				mirror_report = {
					"ok": True,
					"checked": True,
					"left_row": left_row,
					"right_row": right_row,
					"identical_ratio": None,
					"reason": "no paired non-empty frames to compare",
					"per_column": per_column,
				}
			else:
				identical_ratio = matches / total
				mirror_ok = identical_ratio <= MIRROR_FAIL_RATIO
				mirror_report = {
					"ok": mirror_ok,
					"checked": True,
					"left_row": left_row,
					"right_row": right_row,
					"identical_ratio": round(identical_ratio, 4),
					"threshold": MIRROR_FAIL_RATIO,
					"per_column": per_column,
					"unpaired_columns": unpaired,
				}
				if not mirror_ok:
					issues.append(
						f"left row {left_row} and flipped right row {right_row} are "
						f"{identical_ratio * 100:.1f}% identical "
						f"(fail above {MIRROR_FAIL_RATIO * 100:.0f}%)"
					)
				elif identical_ratio > MIRROR_WARN_RATIO:
					warnings.append(
						f"left row {left_row} and flipped right row {right_row} are "
						f"{identical_ratio * 100:.1f}% identical; verify this is not a mirror"
					)
			if unpaired:
				warnings.append("left/right frame counts differ at: " + ", ".join(unpaired))
		else:
			mirror_report = {
				"ok": True,
				"checked": False,
				"reason": "left_row and right_row are identical",
			}
	checks["mirror_audit"] = mirror_report

	# --- Check 6: generated batch provenance + six-band preview --------------
	generated_cfg = contract.generated
	preview_suffix = str(generated_cfg.get("preview_suffix", "_preview4x"))
	night_suffix = str(generated_cfg.get("nightbands_suffix", "_nightbands"))
	default_required = bool(generated_cfg.get("require_provenance", True))
	need_provenance = (
		bool(require_provenance)
		if require_provenance is not None
		else (_looks_generated(path.resolve()) and default_required)
	)
	provenance_checked = False
	provenance_issues: list[str] = []
	nightbands_file: str | None = None
	provenance_file: str | None = None
	if need_provenance and not _is_auxiliary_png(path, contract):
		provenance_checked = True
		stem = path.stem
		nightbands_path = path.with_name(f"{stem}{night_suffix}.png")
		if not nightbands_path.is_file():
			provenance_issues.append(
				f"missing six-band CanvasModulate preview: {nightbands_path.name}"
			)
		else:
			nightbands_file = nightbands_path.name
		for candidate in (
			path.with_name(f"{stem}.contract.json"),
			path.with_name(f"{stem}.manifest.json"),
			path.with_name("manifest.json"),
			path.with_name("README.md"),
		):
			if candidate.is_file():
				provenance_file = candidate.name
				break
		if provenance_file is None:
			provenance_issues.append(
				"missing provenance: expected sibling batch README.md, "
				f"{stem}.contract.json, {stem}.manifest.json, or manifest.json"
			)
	checks["provenance"] = {
		"ok": not provenance_issues,
		"checked": provenance_checked,
		"required": need_provenance,
		"nightbands": nightbands_file,
		"provenance_file": provenance_file,
		"issues": provenance_issues,
	}
	issues.extend(provenance_issues)

	# --- Check 7: interior orphan pixel hygiene ------------------------------
	orphan_count = 0
	if size_ok:
		for row in range(rows_n):
			for col in range(cols_n):
				orphan_count += _count_interior_orphans(
					_cell(arr, cols_n, rows_n, row, col)
				)
	else:
		orphan_count = _count_interior_orphans(arr)
	orphan_ok = True
	if asset.max_orphans is not None:
		orphan_ok = orphan_count <= asset.max_orphans
		if not orphan_ok:
			issues.append(
				f"interior orphan pixel count {orphan_count} exceeds "
				f"max_orphans={asset.max_orphans}"
			)
	elif orphan_count > 4:
		warnings.append(
			f"high interior orphan pixel count ({orphan_count}); consider --despeckle or manual cleanup"
		)
	checks["orphans"] = {
		"ok": orphan_ok,
		"count": orphan_count,
		"max_orphans": asset.max_orphans,
	}

	# --- Check 8: per-asset color budget -------------------------------------
	color_budget_ok = True
	if asset.max_colors is not None:
		color_budget_ok = len(opaque_colors) <= asset.max_colors
		if not color_budget_ok:
			issues.append(
				f"opaque color count {len(opaque_colors)} exceeds "
				f"max_colors={asset.max_colors}"
			)
	checks["color_budget"] = {
		"ok": color_budget_ok,
		"count": len(opaque_colors),
		"max_colors": asset.max_colors,
	}

	# --- Check 9: Tier 1 ground hygiene & OKLab bounds -----------------------
	tier_issues: list[str] = []
	min_l: float | None = None
	max_l: float | None = None
	max_c: float | None = None
	forbidden_ink_found: list[str] = []
	if opaque_colors:
		rgb_samples = np.array([hex_to_rgb(c) for c in sorted(opaque_colors)], dtype=np.uint8)
		lch = srgb_to_oklch(rgb_samples)
		min_l = round(float(lch[:, 0].min()), 4)
		max_l = round(float(lch[:, 0].max()), 4)
		max_c = round(float(lch[:, 1].max()), 4)
		if asset.forbid_ink:
			dark_inks: set[str] = set()
			ink_ramp = contract.ramps.get("ink") or contract.ramps.get("Ink")
			if ink_ramp:
				dark_inks.update(ink_ramp[-2:])
			master_outline = contract.document.get("master", {}).get("outline")
			if isinstance(master_outline, str):
				dark_inks.add(rgb_to_hex(hex_to_rgb(master_outline)))
			forbidden_ink_found = sorted(opaque_colors & dark_inks)
			if forbidden_ink_found:
				tier_issues.append(
					"universal dark ink forbidden on outline-less ground class: "
					+ ", ".join(forbidden_ink_found)
				)
		if asset.oklab_bounds:
			if "min_l" in asset.oklab_bounds and min_l < asset.oklab_bounds["min_l"]:
				tier_issues.append(
					f"OKLab min lightness {min_l:.4f} below bound {asset.oklab_bounds['min_l']:.4f}"
				)
			if "max_l" in asset.oklab_bounds and max_l > asset.oklab_bounds["max_l"]:
				tier_issues.append(
					f"OKLab max lightness {max_l:.4f} above bound {asset.oklab_bounds['max_l']:.4f}"
				)
			if "max_c" in asset.oklab_bounds and max_c > asset.oklab_bounds["max_c"]:
				tier_issues.append(
					f"OKLab max chroma {max_c:.4f} above bound {asset.oklab_bounds['max_c']:.4f}"
				)
	checks["tier_hygiene"] = {
		"ok": not tier_issues,
		"min_l": min_l,
		"max_l": max_l,
		"max_c": max_c,
		"forbid_ink": asset.forbid_ink,
		"forbidden_ink_found": forbidden_ink_found,
		"oklab_bounds": asset.oklab_bounds,
		"issues": tier_issues,
	}
	issues.extend(tier_issues)

	report = {
		"path": str(path),
		"valid": not issues,
		"asset_class": asset.name,
		"contract_version": contract.version,
		"size": [width, height],
		"opaque_colors": sorted(opaque_colors),
		"alpha_values": alpha_values,
		"checks": checks,
		"issues": issues,
		"warnings": warnings,
	}
	return report


def build_parser() -> argparse.ArgumentParser:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("images", type=Path, nargs="+")
	parser.add_argument("--contract", type=Path, required=True)
	parser.add_argument("--palette", type=Path, help="override contract palette_file")
	parser.add_argument("--asset-class", required=True)
	parser.add_argument("--cols", type=int)
	parser.add_argument("--rows", type=int)
	group = parser.add_mutually_exclusive_group()
	group.add_argument("--require-provenance", action="store_true", default=None)
	group.add_argument("--no-require-provenance", action="store_false", dest="require_provenance")
	parser.add_argument("--quiet", action="store_true", help="print only issues/valid lines")
	return parser


def main(argv: list[str] | None = None) -> int:
	parser = build_parser()
	args = parser.parse_args(argv)
	try:
		contract = load_contract(args.contract, args.palette)
		reports = [
			validate_asset(
				path,
				contract,
				args.asset_class,
				cols=args.cols,
				rows=args.rows,
				require_provenance=args.require_provenance,
			)
			for path in args.images
		]
	except (ContractError, PaletteError, OSError, ValueError) as exc:
		print(f"error: {exc}", file=sys.stderr)
		return 2
	if args.quiet:
		for report in reports:
			status = "PASS" if report["valid"] else "FAIL"
			print(f"{status} {report['path']}")
			for issue in report["issues"]:
				print(f"  - {issue}")
			for warning in report["warnings"]:
				print(f"  ! {warning}")
	else:
		print(json.dumps(reports[0] if len(reports) == 1 else reports, indent=2))
	return 0 if all(report["valid"] for report in reports) else 1


if __name__ == "__main__":
	raise SystemExit(main())
