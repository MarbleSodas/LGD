#!/usr/bin/env python3
"""Palette loading for the LGD art contract tools."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from oklab import hex_to_rgb, rgb_to_hex

PURE_BLACK = (0, 0, 0)
PURE_WHITE = (255, 255, 255)


class PaletteError(ValueError):
	pass


def load_palette_document(path: Path) -> dict[str, Any]:
	try:
		document = json.loads(path.read_text(encoding="utf-8"))
	except (OSError, json.JSONDecodeError) as exc:
		raise PaletteError(f"Could not read palette JSON {path}: {exc}") from exc
	if not isinstance(document, dict):
		raise PaletteError(f"Palette {path} must contain a JSON object")
	return document


def parse_ramps(document: dict[str, Any]) -> dict[str, list[str]]:
	"""Return ramp name -> ordered list of uppercase #RRGGBB values.

	Accepted shapes:
	  {"ramps": {"Ink": ["#...", ...], ...}}
	  {"ramps": {"Ink": {"steps": ["#...", ...]}, ...}}
	  {'colors': ['#...', ...]}  (flat palette, exposed as ramp "All")
	"""

	ramps_raw = document.get("ramps")
	result: dict[str, list[str]] = {}
	if isinstance(ramps_raw, dict):
		for name, value in ramps_raw.items():
			if isinstance(value, dict):
				value = value.get("steps") or value.get("colors")
			if not isinstance(value, list) or not value:
				raise PaletteError(f"Ramp {name!r} must be a non-empty list of hex colors")
			steps: list[str] = []
			for entry in value:
				if isinstance(entry, dict):
					entry = entry.get("hex")
				if not isinstance(entry, str):
					raise PaletteError(f"Ramp {name!r} contains a non-hex entry")
				try:
					steps.append(rgb_to_hex(hex_to_rgb(entry)))
				except ValueError as exc:
					raise PaletteError(f"Ramp {name!r} contains an invalid hex color: {entry!r}") from exc
			result[str(name)] = steps
	elif isinstance(document.get("colors"), list):
		steps = []
		for entry in document["colors"]:
			if not isinstance(entry, str):
				raise PaletteError("Palette colors must be hex strings")
			try:
				steps.append(rgb_to_hex(hex_to_rgb(entry)))
			except ValueError as exc:
				raise PaletteError(f"Palette contains an invalid hex color: {entry!r}") from exc
		result["All"] = steps
	else:
		raise PaletteError("Palette JSON must define 'ramps' or 'colors'")
	if not result:
		raise PaletteError("Palette JSON defines no ramps")
	return result


def flatten_ramps(
	ramps: dict[str, list[str]],
	selected: list[str] | None = None,
) -> list[tuple[str, int, str]]:
	"""Return (ramp, step, hex) entries for selected ramps.

	Step numbers are zero-based positions in the authored array. The guide's
	indexing is respected as written; tools never reorder ramp steps.
	"""

	names = list(ramps) if selected is None else selected
	entries: list[tuple[str, int, str]] = []
	for name in names:
		if name not in ramps:
			raise PaletteError(
				f"Unknown ramp {name!r}; available: " + ", ".join(sorted(ramps))
			)
		for index, value in enumerate(ramps[name]):
			entries.append((name, index, value))
	if not entries:
		raise PaletteError("The selected ramp set is empty")
	return entries


def resolve_outline_color(
	value: str | None,
	ramps: dict[str, list[str]],
	default: str = "#2E2019",
) -> tuple[int, int, int]:
	"""Resolve '#RRGGBB' or 'Ink:3' to an RGB tuple."""

	if not value:
		value = default
	text = value.strip()
	if ":" in text:
		name, index_text = text.split(":", 1)
		if name not in ramps:
			raise PaletteError(f"Unknown outline ramp {name!r}")
		try:
			index = int(index_text)
		except ValueError as exc:
			raise PaletteError(f"Outline step must be an integer: {value!r}") from exc
		steps = ramps[name]
		if index < 0 or index >= len(steps):
			raise PaletteError(f"Outline step {index} out of range for ramp {name!r}")
		return hex_to_rgb(steps[index])
	return hex_to_rgb(text)
