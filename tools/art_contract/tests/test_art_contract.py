#!/usr/bin/env python3
"""Synthetic-fixture unit tests for the palette-agnostic art contract tools."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

TOOLS_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = TOOLS_DIR.parents[1]
sys.path.insert(0, str(TOOLS_DIR))

from contract import (  # noqa: E402
	ContractError,
	apply_outline,
	despeckle_4,
	dilate_4,
	load_contract,
	make_nightbands,
	make_preview,
	process_image,
	remove_edge_background,
)
from oklab import (  # noqa: E402
	hex_to_rgb,
	nearest_oklab_indices,
	srgb_to_oklab,
	srgb_to_oklch,
	wcag_contrast_ratio,
)
from palette import PaletteError, flatten_ramps, parse_ramps, resolve_outline_color  # noqa: E402
from validate_lgd_art import validate_asset  # noqa: E402

SYNTHETIC_PALETTE = {
	"schema": "lgd.master_palette.v1",
	"version": "0.3-test",
	"name": "Synthetic test palette only",
	"ramps": {
		"Ink": ["#2A2020", "#141018"],
		"Skin": ["#F2C8A0", "#C88C68"],
		"Hair": ["#5A2E4A", "#8A4A6A"],
	},
}

SYNTHETIC_CONTRACT = {
	"schema": "lgd.art_contract.v1",
	"contract_version": "0.3-test",
	"palette_file": "palette.json",
	"master": {
		"palette_version": "0.3-test",
		"ramps": 3,
		"steps_per_ramp": 2,
		"unique_colors": True,
	},
	"alpha": {"threshold": 128},
	"outline": {"enabled": True, "color": "Ink:1", "connectivity": 4, "thickness": 1},
	"night_bands": ["#FFE3C8", "#FFF6E6", "#FFFFFF", "#FFD9A0", "#C9A6C8", "#6E7FA8"],
	"asset_classes": {
		"unit": {"frame_size": [8, 8], "allowed_ramps": ["Ink", "Skin"]},
		"tile": {
			"frame_size": [8, 8],
			"allowed_ramps": ["Ink", "Skin"],
			"outline": {"enabled": False},
		},
		"hair_only": {
			"frame_size": [8, 8],
			"allowed_ramps": ["Ink", "Hair"],
			"outline": {"enabled": False},
		},
		"icon": {
			"frame_size": [16, 16],
			"allowed_ramps": ["Ink", "Skin"],
			"icon_padding": 2,
		},
		"character": {
			"frame_size": [8, 12],
			"allowed_ramps": ["Ink", "Skin"],
			"baseline": {"feet_y": 10, "outline_y": 11, "tolerance_px": 1},
		},
		"sheet_actor": {
			"frame_size": [4, 4],
			"allowed_ramps": ["Ink", "Skin"],
			"outline": {"enabled": False},
			"sheet": {"cols": 4, "rows": 4, "left_row": 1, "right_row": 2, "mirror_check": True},
		},
		"actor_sheet": {
			"frame_size": [8, 12],
			"allowed_ramps": ["Ink", "Skin"],
			"outline": {"enabled": False},
			"baseline": {"feet_y": 10, "outline_y": 11, "tolerance_px": 1},
			"sheet": {"cols": 4, "rows": 4, "left_row": 1, "right_row": 2, "mirror_check": True},
		},
	},
	"generated": {
		"preview_suffix": "_preview4x",
		"nightbands_suffix": "_nightbands",
		"require_provenance": True,
	},
}

INK = "#141018"
INK_RGB = hex_to_rgb(INK)
SKIN = "#F2C8A0"
HAIR = {"#5A2E4A", "#8A4A6A"}


def rgba_image(width: int, height: int, fill: tuple[int, int, int, int] = (0, 0, 0, 0)) -> Image.Image:
	return Image.new("RGBA", (width, height), fill)


def write_rgba(path: Path, pixels: np.ndarray) -> None:
	path.parent.mkdir(parents=True, exist_ok=True)
	Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8), mode="RGBA").save(path)


class ArtContractTestCase(unittest.TestCase):
	def setUp(self) -> None:
		self._tmp = tempfile.TemporaryDirectory()
		self.tmp = Path(self._tmp.name)
		self.palette_path = self.tmp / "palette.json"
		self.contract_path = self.tmp / "contract.json"
		self.palette_path.write_text(json.dumps(SYNTHETIC_PALETTE), encoding="utf-8")
		self.contract_path.write_text(json.dumps(SYNTHETIC_CONTRACT), encoding="utf-8")
		self.contract = load_contract(self.contract_path)

	def tearDown(self) -> None:
		self._tmp.cleanup()

	# ------------------------------------------------------------------ OKLab
	def test_oklab_metrics_and_nearest(self) -> None:
		white_lab = srgb_to_oklab(np.array([[255.0, 255.0, 255.0]]))[0]
		self.assertAlmostEqual(float(white_lab[0]), 1.0, places=3)
		self.assertAlmostEqual(float(white_lab[1]), 0.0, places=3)
		self.assertAlmostEqual(float(white_lab[2]), 0.0, places=3)
		palette = np.array([[255, 0, 0], [0, 255, 0], [0, 0, 255]], dtype=np.uint8)
		indices = nearest_oklab_indices(
			np.array([[250, 12, 10], [8, 240, 18], [20, 30, 246]], dtype=np.uint8),
			palette,
		)
		self.assertEqual(indices.tolist(), [0, 1, 2])

	# --------------------------------------------------------------- palette
	def test_palette_parsing_and_outline_reference(self) -> None:
		ramps = parse_ramps(SYNTHETIC_PALETTE)
		self.assertEqual(ramps["Ink"], ["#2A2020", "#141018"])
		self.assertEqual(resolve_outline_color("Ink:1", ramps), INK_RGB)
		with self.assertRaises(PaletteError):
			resolve_outline_color("Ink:9", ramps)
		with self.assertRaises(PaletteError):
			parse_ramps({"colors": ["#123"]})

	def test_contract_rejects_wrong_palette_shape(self) -> None:
		bad = dict(SYNTHETIC_CONTRACT)
		bad["master"] = {
			"palette_version": "0.3-test",
			"ramps": 15,
			"steps_per_ramp": 5,
			"unique_colors": True,
		}
		bad_path = self.tmp / "bad_contract.json"
		bad_path.write_text(json.dumps(bad), encoding="utf-8")
		with self.assertRaises(ContractError):
			load_contract(bad_path)

	def test_contract_rejects_wrong_palette_version(self) -> None:
		bad = json.loads(json.dumps(SYNTHETIC_CONTRACT))
		bad["master"]["palette_version"] = "999"
		bad_path = self.tmp / "bad_palette_version.json"
		bad_path.write_text(json.dumps(bad), encoding="utf-8")
		with self.assertRaises(ContractError):
			load_contract(bad_path)

	def test_locked_repo_palette_and_contract_load(self) -> None:
		palette_path = REPO_ROOT / "assets" / "palette" / "master_palette.json"
		contract_path = REPO_ROOT / "assets" / "style" / "v0.3" / "contract.json"
		palette_doc = json.loads(palette_path.read_text(encoding="utf-8"))
		ramps = parse_ramps(palette_doc)
		self.assertEqual(len(ramps), 15)
		self.assertTrue(all(len(steps) == 5 for steps in ramps.values()))
		self.assertEqual(sum(len(steps) for steps in ramps.values()), 75)
		self.assertEqual(len({h for steps in ramps.values() for h in steps}), 75)
		self.assertNotIn("#000000", {h for steps in ramps.values() for h in steps})
		self.assertNotIn("#FFFFFF", {h for steps in ramps.values() for h in steps})
		contract = load_contract(contract_path)
		self.assertEqual(contract.version, "0.3")
		self.assertEqual(len(contract.ramps), 15)
		vera = contract.asset_classes["character_vera"]
		self.assertEqual(vera.frame_size, (32, 64))
		self.assertEqual(vera.outline_color_hex, "#4A372E")
		self.assertEqual(vera.baseline["outline_y"], 63)
		self.assertEqual(contract.night_bands, tuple(SYNTHETIC_CONTRACT["night_bands"]))

	def test_locked_contract_processes_character_master(self) -> None:
		contract = load_contract(
			REPO_ROOT / "assets" / "style" / "v0.3" / "contract.json"
		)
		# 256x512 master = exact 8x of a 32x64 frame; off-palette magenta body
		# reaches interior row 62 so the synthesized outline lands on row 63.
		source = np.zeros((512, 256, 4), dtype=np.uint8)
		source[10 * 8 : 63 * 8, 10 * 8 : 22 * 8] = (255, 0, 255, 255)
		result, stats = process_image(
			Image.fromarray(source, mode="RGBA"),
			contract.asset_classes["character_vera"],
			contract,
		)
		self.assertEqual(result.size, (32, 64))
		arr = np.asarray(result)
		self.assertEqual(set(np.unique(arr[:, :, 3]).tolist()), {0, 255})
		self.assertEqual(tuple(arr[63, 15]), (74, 55, 46, 255))  # #4A372E ink:3
		allowed = {
			entry[2]
			for entry in flatten_ramps(
				contract.ramps,
				list(contract.asset_classes["character_vera"].allowed_ramps),
			)
		}
		self.assertTrue(set(stats["opaque_colors"]).issubset(allowed | {"#4A372E"}))
		path = self.tmp / "vera_smoke.png"
		result.save(path)
		report = validate_asset(
			path, contract, "character_vera", require_provenance=False
		)
		self.assertTrue(report["valid"], report["issues"])

	def test_contract_rejects_non_four_connected_outline(self) -> None:
		bad = json.loads(json.dumps(SYNTHETIC_CONTRACT))
		bad["outline"]["connectivity"] = 8
		bad_path = self.tmp / "bad_outline.json"
		bad_path.write_text(json.dumps(bad), encoding="utf-8")
		with self.assertRaises(ContractError):
			load_contract(bad_path)

	# ---------------------------------------------------------------- outline
	def test_outline_is_uniform_one_pixel_four_connected(self) -> None:
		mask = np.zeros((5, 5), dtype=bool)
		mask[2, 2] = True
		dilated = dilate_4(mask)
		expected = {(1, 2), (2, 1), (2, 2), (2, 3), (3, 2)}
		self.assertEqual(set(map(tuple, np.argwhere(dilated))), expected)
		rgba = np.zeros((5, 5, 4), dtype=np.uint8)
		rgba[mask] = (242, 200, 160, 255)
		outlined = apply_outline(rgba, mask, INK_RGB)
		self.assertEqual(tuple(outlined[1, 1]), (0, 0, 0, 0))
		self.assertEqual(tuple(outlined[1, 2]), (*INK_RGB, 255))
		self.assertEqual(tuple(outlined[2, 2]), (242, 200, 160, 255))

	# -------------------------------------------------------------- processing
	def test_downscale_quantize_and_outline(self) -> None:
		source = np.zeros((16, 16, 4), dtype=np.uint8)
		source[4:12, 4:12] = (248, 200, 160, 255)
		image = Image.fromarray(source, mode="RGBA")
		result, stats = process_image(image, self.contract.asset_classes["unit"], self.contract)
		arr = np.asarray(result)
		self.assertEqual(result.size, (8, 8))
		self.assertEqual(set(np.unique(arr[:, :, 3]).tolist()), {0, 255})
		self.assertEqual(stats["opaque_colors"], sorted([SKIN, INK]))
		self.assertEqual(tuple(arr[2, 2]), (*hex_to_rgb(SKIN), 255))
		self.assertEqual(tuple(arr[1, 1]), (0, 0, 0, 0))
		self.assertEqual(tuple(arr[1, 2]), (*INK_RGB, 255))
		self.assertEqual(tuple(arr[2, 1]), (*INK_RGB, 255))
		# 4x preview is exact nearest-neighbor repetition.
		preview = np.asarray(make_preview(result, 4))
		self.assertEqual(preview.shape[:2], (32, 32))
		self.assertTrue(np.array_equal(preview[0:4, 0:4], np.broadcast_to(arr[0, 0], (4, 4, 4))))

	def test_ramp_scoping_never_uses_forbidden_ramp(self) -> None:
		source = np.zeros((8, 8, 4), dtype=np.uint8)
		source[3:5, 3:5] = (242, 200, 160, 255)  # exact Skin[0], not allowed here
		result, stats = process_image(
			Image.fromarray(source, mode="RGBA"),
			self.contract.asset_classes["hair_only"],
			self.contract,
		)
		self.assertTrue(set(stats["opaque_colors"]).issubset(HAIR))
		self.assertNotIn(SKIN, stats["opaque_colors"])
		arr = np.asarray(result)
		self.assertNotEqual(tuple(arr[3, 3, :3]), hex_to_rgb(SKIN))
		self.assertIn(tuple(arr[3, 3, :3]), {hex_to_rgb(c) for c in HAIR})

	def test_sheet_cells_are_processed_independently(self) -> None:
		source = np.zeros((8, 16, 4), dtype=np.uint8)
		# top row = cell 0 at x=7 (right edge); cell 1 has content at bottom-left.
		source[3, 7] = (248, 200, 160, 255)
		source[7, 8] = (248, 200, 160, 255)
		sheet, stats = process_image(
			Image.fromarray(source, mode="RGBA"),
			self.contract.asset_classes["unit"],
			self.contract,
			cols=2,
			rows=1,
		)
		arr = np.asarray(sheet)
		self.assertEqual(sheet.size, (16, 8))
		self.assertEqual(stats["sheet_size"], [16, 8])
		# Cell 1 pixel (row 3,col 0) is transparent; no outline may bleed from cell 0.
		self.assertEqual(tuple(arr[3, 8]), (0, 0, 0, 0))
		# Cell 0's own boundary neighbor is outlined.
		self.assertEqual(tuple(arr[3, 6]), (*INK_RGB, 255))

	def test_edge_background_removal_preserves_enclosed_holes(self) -> None:
		source = np.zeros((8, 8, 4), dtype=np.uint8)
		source[:, :] = (250, 0, 250, 255)  # flat magenta backdrop
		source[2:6, 2:6] = (242, 200, 160, 255)
		source[4, 4] = (250, 0, 250, 255)  # enclosed backdrop-colored hole
		cleaned = np.asarray(remove_edge_background(Image.fromarray(source, mode="RGBA"), 4.0))
		self.assertEqual(tuple(cleaned[0, 0]), (0, 0, 0, 0))
		self.assertEqual(tuple(cleaned[4, 4]), (250, 0, 250, 255))
		self.assertEqual(tuple(cleaned[2, 2]), (242, 200, 160, 255))

	def test_nightbands_preview_layout(self) -> None:
		image = rgba_image(8, 8, (*hex_to_rgb(SKIN), 255))
		preview = make_nightbands(image, self.contract.night_bands, scale=4, pad=8, label_height=18)
		self.assertEqual(preview.size, ((32 + 16) * 6, 32 + 16 + 18))
		self.assertEqual(preview.mode, "RGBA")
		self.assertTrue(np.asarray(preview)[:, :, 3].min() == 255)

	# -------------------------------------------------------------- validator
	def _make_icon(self, rectangle: tuple[int, int, int, int] = (4, 4, 8, 8)) -> np.ndarray:
		x, y, w, h = rectangle
		source = np.zeros((16, 16, 4), dtype=np.uint8)
		source[y : y + h, x : x + w] = (242, 200, 160, 255)
		result, _ = process_image(
			Image.fromarray(source, mode="RGBA"),
			self.contract.asset_classes["icon"],
			self.contract,
		)
		return np.asarray(result)

	def test_validator_passes_clean_icon(self) -> None:
		icon_path = self.tmp / "icon_valid.png"
		write_rgba(icon_path, self._make_icon())
		report = validate_asset(icon_path, self.contract, "icon", require_provenance=False)
		self.assertTrue(report["valid"], report["issues"])
		self.assertTrue(report["checks"]["canvas"]["ok"])
		self.assertTrue(report["checks"]["palette"]["ok"])
		self.assertTrue(report["checks"]["alpha"]["ok"])

	def test_validator_icon_padding(self) -> None:
		icon_path = self.tmp / "icon_edge.png"
		write_rgba(icon_path, self._make_icon(rectangle=(1, 6, 6, 4)))
		report = validate_asset(icon_path, self.contract, "icon", require_provenance=False)
		self.assertFalse(report["valid"])
		self.assertFalse(report["checks"]["canvas"]["ok"])
		self.assertTrue(report["checks"]["canvas"]["icon_padding_failures"])
		self.assertTrue(any("padding" in issue for issue in report["issues"]))

	def test_validator_palette_alpha_and_size_failures(self) -> None:
		base = self._make_icon()
		bad_palette = base.copy()
		bad_palette[8, 8] = (255, 255, 255, 255)
		bad_palette[7, 8] = (255, 0, 255, 255)
		path = self.tmp / "icon_bad_palette.png"
		write_rgba(path, bad_palette)
		report = validate_asset(path, self.contract, "icon", require_provenance=False)
		self.assertFalse(report["checks"]["palette"]["ok"])
		self.assertIn("#FFFFFF", report["checks"]["palette"]["pure_black_or_white"])
		self.assertIn("#FF00FF", report["checks"]["palette"]["outside_master"])

		bad_alpha = base.copy()
		bad_alpha[8, 8, 3] = 128
		path = self.tmp / "icon_bad_alpha.png"
		write_rgba(path, bad_alpha)
		report = validate_asset(path, self.contract, "icon", require_provenance=False)
		self.assertFalse(report["checks"]["alpha"]["ok"])
		self.assertIn(128, report["checks"]["alpha"]["partial_values"])

		path = self.tmp / "icon_bad_size.png"
		write_rgba(path, base[:15, :15])
		report = validate_asset(path, self.contract, "icon", require_provenance=False)
		self.assertFalse(report["checks"]["canvas"]["ok"])
		self.assertFalse(report["valid"])

	def test_validator_baseline_lock(self) -> None:
		# Content rows 3..9 + outline row 10 => lowest=10, within 1 of y=11.
		good = np.zeros((12, 8, 4), dtype=np.uint8)
		good[3:10, 2:6] = (242, 200, 160, 255)
		good_img, _ = process_image(
			Image.fromarray(good, mode="RGBA"),
			self.contract.asset_classes["character"],
			self.contract,
		)
		good_path = self.tmp / "char_good.png"
		good_img.save(good_path)
		report = validate_asset(good_path, self.contract, "character", require_provenance=False)
		self.assertTrue(report["checks"]["baseline"]["ok"], report["issues"])
		self.assertEqual(report["checks"]["baseline"]["lowest_rows"], [10])

		# Content rows 3..7 + outline row 8 => lowest=8, 3 px above y=11 => fail.
		bad = np.zeros((12, 8, 4), dtype=np.uint8)
		bad[3:8, 2:6] = (242, 200, 160, 255)
		bad_img, _ = process_image(
			Image.fromarray(bad, mode="RGBA"),
			self.contract.asset_classes["character"],
			self.contract,
		)
		bad_path = self.tmp / "char_bad.png"
		bad_img.save(bad_path)
		report = validate_asset(bad_path, self.contract, "character", require_provenance=False)
		self.assertFalse(report["checks"]["baseline"]["ok"])
		self.assertTrue(any("baseline" in issue or "lowest row" in issue for issue in report["issues"]))

	def _make_sheet(self, mirrored: bool) -> np.ndarray:
		arr = np.zeros((16, 16, 4), dtype=np.uint8)
		skin = (*hex_to_rgb(SKIN), 255)
		ink = (*hex_to_rgb(INK), 255)
		left_pattern = [(0, 0, skin), (1, 2, ink), (2, 1, skin)]
		for col in range(4):
			ox = col * 4
			for x, y, color in left_pattern:
				arr[1 * 4 + y, ox + x] = color
				if mirrored:
					arr[2 * 4 + y, ox + (3 - x)] = color
				else:
					# Distinct right-facing pattern: never the horizontal mirror.
					arr[2 * 4 + y, ox + x] = color
					arr[2 * 4 + ((y + 2) % 4), ox + ((x + 1) % 4)] = ink
		return arr

	def test_validator_mirror_audit(self) -> None:
		path = self.tmp / "sheet_mirrored.png"
		write_rgba(path, self._make_sheet(mirrored=True))
		report = validate_asset(
			path, self.contract, "sheet_actor", cols=4, rows=4, require_provenance=False
		)
		self.assertTrue(report["checks"]["mirror_audit"]["checked"])
		self.assertFalse(report["checks"]["mirror_audit"]["ok"])
		self.assertGreater(report["checks"]["mirror_audit"]["identical_ratio"], 0.95)

		path = self.tmp / "sheet_asymmetric.png"
		write_rgba(path, self._make_sheet(mirrored=False))
		report = validate_asset(
			path, self.contract, "sheet_actor", cols=4, rows=4, require_provenance=False
		)
		self.assertTrue(report["checks"]["mirror_audit"]["ok"], report["issues"])
		self.assertTrue(report["valid"], report["issues"])

	def test_validator_sheet_allows_unused_trailing_columns(self) -> None:
		# 4x4 sheet of 8x12 cells; only columns 0 and 1 carry frames. Left and
		# right rows are deliberately different (not mirrored).
		source = np.zeros((48, 32, 4), dtype=np.uint8)
		skin = (*hex_to_rgb(SKIN), 255)
		ink = (*hex_to_rgb(INK), 255)
		for row in range(4):
			for col in range(2):
				ox, oy = col * 8, row * 12
				# Full-height content reaching row 11 (within 1 px of y=11).
				source[oy + 3 : oy + 12, ox + 2 : ox + 6] = skin
		# Distinct left (row 1) and right (row 2) frames so not a mirrored pair.
		source[12 + 4 : 12 + 6, 2:4] = ink
		source[12 + 7 : 12 + 9, 2:4] = ink
		source[24 + 4 : 24 + 6, 5:7] = ink
		source[24 + 8 : 24 + 10, 2:4] = ink
		result, _ = process_image(
			Image.fromarray(source, mode="RGBA"),
			self.contract.asset_classes["actor_sheet"],
			self.contract,
			cols=4,
			rows=4,
		)
		path = self.tmp / "actor_idle_4x4.png"
		result.save(path)
		report = validate_asset(path, self.contract, "actor_sheet", cols=4, rows=4, require_provenance=False)
		self.assertTrue(report["checks"]["baseline"]["ok"], report["issues"])
		self.assertEqual(report["checks"]["baseline"]["lowest_rows"][2:4], [None, None])
		mirror = report["checks"]["mirror_audit"]
		self.assertTrue(mirror["ok"], mirror)
		self.assertEqual(mirror["per_column"], [mirror["per_column"][0], mirror["per_column"][1], None, None])
		self.assertEqual(len(mirror["per_column"]), 4)
		# Now put content in a gap: column 2 used while column 1 is empty.
		gap = source.copy()
		for row in range(4):
			gap[row * 12 : (row + 1) * 12, 0:8] = 0
			gap[row * 12 + 3 : (row + 1) * 12, 16:20] = skin
		gap_result, _ = process_image(
			Image.fromarray(gap, mode="RGBA"),
			self.contract.asset_classes["actor_sheet"],
			self.contract,
			cols=4,
			rows=4,
		)
		gap_path = self.tmp / "actor_gap_4x4.png"
		gap_result.save(gap_path)
		report = validate_asset(gap_path, self.contract, "actor_sheet", cols=4, rows=4, require_provenance=False)
		self.assertFalse(report["checks"]["baseline"]["ok"])
		self.assertTrue(any("after an unused trailing cell" in issue for issue in report["issues"]))

	def test_validator_generated_provenance(self) -> None:
		folder = self.tmp / "assets" / "characters" / "generated_16x16_v1"
		image_path = folder / "icon.png"
		write_rgba(image_path, self._make_icon())
		report = validate_asset(image_path, self.contract, "icon")
		self.assertFalse(report["checks"]["provenance"]["ok"])
		self.assertTrue(any("six-band" in issue for issue in report["issues"]))
		self.assertTrue(any("provenance" in issue for issue in report["issues"]))
		# Six-band preview alone still misses provenance.
		(folder / "icon_nightbands.png").write_bytes(b"placeholder")
		report = validate_asset(image_path, self.contract, "icon")
		self.assertFalse(report["checks"]["provenance"]["ok"])
		self.assertTrue(any("provenance" in issue for issue in report["issues"]))
		# Adding the contract manifest completes provenance.
		(folder / "icon.contract.json").write_text("{}", encoding="utf-8")
		report = validate_asset(image_path, self.contract, "icon")
		self.assertTrue(report["checks"]["provenance"]["ok"], report["issues"])
		self.assertTrue(report["valid"], report["issues"])

	# -------------------------------------------------------------------- CLI
	def test_cli_process_and_validate(self) -> None:
		input_path = self.tmp / "master.png"
		source = np.zeros((16, 16, 4), dtype=np.uint8)
		source[4:12, 4:12] = (248, 200, 160, 255)
		write_rgba(input_path, source)
		output_path = self.tmp / "out" / "unit.png"
		preview_path = self.tmp / "out" / "unit_preview4x.png"
		night_path = self.tmp / "out" / "unit_nightbands.png"
		manifest_path = self.tmp / "out" / "unit.contract.json"
		cmd = [
			sys.executable,
			str(TOOLS_DIR / "contract.py"),
			"process",
			str(input_path),
			str(output_path),
			"--contract",
			str(self.contract_path),
			"--asset-class",
			"unit",
			"--preview",
			str(preview_path),
			"--nightbands",
			str(night_path),
			"--manifest",
			str(manifest_path),
		]
		completed = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8")
		self.assertEqual(completed.returncode, 0, completed.stderr)
		for path in (output_path, preview_path, night_path, manifest_path):
			self.assertTrue(path.is_file(), path)
		manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
		self.assertEqual(manifest["contract_version"], "0.3-test")
		self.assertEqual(manifest["asset_class"], "unit")
		self.assertEqual(manifest["night_bands"], SYNTHETIC_CONTRACT["night_bands"])
		self.assertTrue(manifest["outline"]["enabled"])

		validate_cmd = [
			sys.executable,
			str(TOOLS_DIR / "validate_lgd_art.py"),
			str(output_path),
			"--contract",
			str(self.contract_path),
			"--asset-class",
			"unit",
			"--no-require-provenance",
		]
		completed = subprocess.run(validate_cmd, capture_output=True, text=True, encoding="utf-8")
		self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
		report = json.loads(completed.stdout)
		self.assertTrue(report["valid"])
		self.assertEqual(report["size"], [8, 8])

		palette_cmd = [
			sys.executable,
			str(TOOLS_DIR / "contract.py"),
			"palette-check",
			"--palette",
			str(self.palette_path),
			"--expect-ramps",
			"3",
			"--expect-steps",
			"2",
			"--expect-colors",
			"6",
		]
		completed = subprocess.run(palette_cmd, capture_output=True, text=True, encoding="utf-8")
		self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
		self.assertTrue(json.loads(completed.stdout)["valid"])

	def test_despeckle_removes_isolated_confetti_only(self) -> None:
		arr = np.zeros((7, 7, 4), dtype=np.uint8)
		arr[1:6, 1:6] = (*hex_to_rgb(SKIN), 255)
		# One isolated interior speckle
		arr[3, 3] = (*INK_RGB, 255)
		cleaned, replaced = despeckle_4(arr)
		self.assertEqual(replaced, 1)
		self.assertEqual(tuple(cleaned[3, 3, :3]), hex_to_rgb(SKIN))
		# Clean 2x2 cluster must be preserved (only 2 neighbors differ)
		arr2 = np.zeros((7, 7, 4), dtype=np.uint8)
		arr2[1:6, 1:6] = (*hex_to_rgb(SKIN), 255)
		arr2[2:4, 2:4] = (*INK_RGB, 255)
		cleaned2, replaced2 = despeckle_4(arr2)
		self.assertEqual(replaced2, 0)
		self.assertEqual(tuple(cleaned2[2, 2, :3]), INK_RGB)

	def test_mode_resampler_votes_without_averaging(self) -> None:
		contract = load_contract(self.contract_path)
		asset = contract.asset_classes["tile"]
		# 16x16 source -> 8x8 tile (2x2 blocks); each 2x2 block has 3 SKIN + 1 INK
		arr = np.zeros((16, 16, 4), dtype=np.uint8)
		arr[:, :] = (*hex_to_rgb(SKIN), 255)
		arr[0::2, 0::2] = (*INK_RGB, 255)
		result, stats = process_image(
			Image.fromarray(arr, mode="RGBA"),
			asset,
			contract,
			resample="mode",
			outline=False,
		)
		self.assertEqual(stats["resample"], "mode")
		out = np.asarray(result)
		# Majority vote picks SKIN everywhere instead of darkening via RGB average
		self.assertTrue(np.all(out[:, :, :3] == np.array(hex_to_rgb(SKIN), dtype=np.uint8)))

	def test_directional_sel_out_lifts_upper_left_rim(self) -> None:
		rgba = np.zeros((8, 8, 4), dtype=np.uint8)
		rgba[2:6, 2:6] = (*hex_to_rgb(SKIN), 255)
		mask = rgba[:, :, 3] > 0
		lit_rgb = hex_to_rgb("#2A2020")
		outlined = apply_outline(rgba, mask, INK_RGB, lit_outline_rgb=lit_rgb)
		# Top edge (1, 3) and left edge (3, 1) face upper-left -> lit_rgb
		self.assertEqual(tuple(outlined[1, 3, :3]), lit_rgb)
		self.assertEqual(tuple(outlined[3, 1, :3]), lit_rgb)
		# Bottom edge (6, 3) and right edge (3, 6) stay in universal dark ink
		self.assertEqual(tuple(outlined[6, 3, :3]), INK_RGB)
		self.assertEqual(tuple(outlined[3, 6, :3]), INK_RGB)

	def test_wcag_contrast_and_cli(self) -> None:
		ratio_bw = wcag_contrast_ratio((255, 255, 255), (0, 0, 0))
		self.assertAlmostEqual(ratio_bw, 21.0, places=2)
		palette_path = REPO_ROOT / "assets" / "palette" / "master_palette.json"
		# parchment:1 + ink:3 must pass AAA (>= 7.0)
		pass_cmd = [
			sys.executable,
			str(TOOLS_DIR / "contract.py"),
			"wcag-check",
			"--palette",
			str(palette_path),
			"--surface",
			"parchment:1",
			"--ink",
			"ink:3",
			"--min-ratio",
			"7.0",
		]
		completed = subprocess.run(pass_cmd, capture_output=True, text=True, encoding="utf-8")
		self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
		data = json.loads(completed.stdout)
		self.assertEqual(data["grade"], "AAA")
		self.assertTrue(data["valid"])
		# wood:1 + parchment:0 must fail AA (4.5)
		fail_cmd = [
			sys.executable,
			str(TOOLS_DIR / "contract.py"),
			"wcag-check",
			"--palette",
			str(palette_path),
			"--surface",
			"wood:1",
			"--ink",
			"parchment:0",
			"--min-ratio",
			"4.5",
		]
		failed = subprocess.run(fail_cmd, capture_output=True, text=True, encoding="utf-8")
		self.assertEqual(failed.returncode, 1)
		self.assertEqual(json.loads(failed.stdout)["grade"], "FAIL")

	def test_validator_orphans_color_budget_and_tier_hygiene(self) -> None:
		custom = json.loads(json.dumps(SYNTHETIC_CONTRACT))
		custom["asset_classes"]["strict_ground"] = {
			"frame_size": [8, 8],
			"allowed_ramps": ["Ink", "Skin"],
			"outline": {"enabled": False},
			"max_colors": 1,
			"max_orphans": 0,
			"forbid_ink": True,
			"oklab_bounds": {"min_l": 0.65, "max_c": 0.12},
		}
		custom_path = self.tmp / "strict_contract.json"
		custom_path.write_text(json.dumps(custom), encoding="utf-8")
		contract = load_contract(custom_path)

		# Clean single-color light ground passes all new checks
		good_path = self.tmp / "good_ground.png"
		good = np.zeros((8, 8, 4), dtype=np.uint8)
		good[:, :] = (*hex_to_rgb(SKIN), 255)
		write_rgba(good_path, good)
		ok_report = validate_asset(good_path, contract, "strict_ground", require_provenance=False)
		self.assertTrue(ok_report["valid"], ok_report["issues"])
		self.assertEqual(ok_report["checks"]["orphans"]["count"], 0)
		self.assertTrue(ok_report["checks"]["color_budget"]["ok"])
		self.assertTrue(ok_report["checks"]["tier_hygiene"]["ok"])

		# Adding an interior dark ink pixel triggers orphans, max_colors, forbid_ink, and min_l
		bad_path = self.tmp / "bad_ground.png"
		bad = good.copy()
		bad[4, 4] = (*INK_RGB, 255)
		write_rgba(bad_path, bad)
		bad_report = validate_asset(bad_path, contract, "strict_ground", require_provenance=False)
		self.assertFalse(bad_report["valid"])
		self.assertFalse(bad_report["checks"]["orphans"]["ok"])
		self.assertFalse(bad_report["checks"]["color_budget"]["ok"])
		self.assertFalse(bad_report["checks"]["tier_hygiene"]["ok"])
		self.assertIn(INK, bad_report["checks"]["tier_hygiene"]["forbidden_ink_found"])


if __name__ == "__main__":
	unittest.main()
