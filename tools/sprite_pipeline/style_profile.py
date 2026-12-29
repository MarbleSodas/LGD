"""Shared helpers for LGD's machine-readable sprite style profile."""

from __future__ import annotations

import json
from pathlib import Path
import re


DEFAULT_PROFILE = Path(__file__).with_name("style_profile.json")


def load_profile(path: Path | None = None) -> tuple[dict, Path]:
	profile_path = (path or DEFAULT_PROFILE).resolve()
	profile = json.loads(profile_path.read_text(encoding="utf-8"))
	if profile.get("schema_version") != 1:
		raise ValueError(f"Unsupported style profile schema: {profile_path}")
	return profile, profile_path


def resolve_palette(
	profile: dict,
	profile_path: Path,
	palette_file: str | None = None,
) -> Path:
	palette = Path(palette_file or profile["palette_file"])
	return palette if palette.is_absolute() else profile_path.parent / palette


def load_hex_palette(path: Path) -> set[tuple[int, int, int]]:
	colors: set[tuple[int, int, int]] = set()
	for line in path.read_text(encoding="utf-8").splitlines():
		match = re.fullmatch(r"\s*#?([0-9a-fA-F]{6})\s*", line)
		if not match:
			continue
		value = match.group(1)
		colors.add(tuple(int(value[index:index + 2], 16) for index in (0, 2, 4)))
	if not colors:
		raise ValueError(f"No RGB colors found in {path}")
	return colors
