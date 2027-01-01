#!/usr/bin/env python3
"""Small OKLab helpers shared by the art contract tools.

OKLab is used only for perceptual nearest-color matching. It is not an
alternative color space for the PNGs themselves; outputs stay 8-bit sRGB.
"""

from __future__ import annotations

from typing import Iterable

import numpy as np


def hex_to_rgb(value: str) -> tuple[int, int, int]:
	text = value.strip().lower()
	if text.startswith("#"):
		text = text[1:]
	if len(text) == 8:
		text = text[:6]
	if len(text) != 6:
		raise ValueError(f"Expected a 6-digit hex color, got {value!r}")
	return int(text[0:2], 16), int(text[2:4], 16), int(text[4:6], 16)


def rgb_to_hex(color: Iterable[int]) -> str:
	r, g, b = (int(channel) for channel in color)
	return f"#{r:02X}{g:02X}{b:02X}"


def _srgb_to_linear(rgb: np.ndarray) -> np.ndarray:
	channels = rgb.astype(np.float64) / 255.0
	return np.where(
		channels <= 0.04045,
		channels / 12.92,
		((channels + 0.055) / 1.055) ** 2.4,
	)


def srgb_to_oklab(rgb: np.ndarray) -> np.ndarray:
	"""Convert an (N, 3) array of 0-255 sRGB values to OKLab (N, 3)."""

	array = np.asarray(rgb, dtype=np.float64)
	if array.ndim == 1:
		array = array[None, :]
	if array.shape[-1] != 3:
		raise ValueError("rgb must have shape (N, 3)")
	linear = _srgb_to_linear(array)
	r = linear[:, 0]
	g = linear[:, 1]
	b = linear[:, 2]

	l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
	m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
	s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

	l_root = np.cbrt(l)
	m_root = np.cbrt(m)
	s_root = np.cbrt(s)

	lightness = 0.2104542553 * l_root + 0.7936177850 * m_root - 0.0040720468 * s_root
	a = 1.9779984951 * l_root - 2.4285922050 * m_root + 0.4505937099 * s_root
	b_axis = 0.0259040371 * l_root + 0.7827717662 * m_root - 0.8086757660 * s_root
	return np.stack((lightness, a, b_axis), axis=-1)


def srgb_to_oklch(rgb: np.ndarray) -> np.ndarray:
	"""Convert an (N, 3) array of 0-255 sRGB values to OKLCh (L, C, hue_deg)."""

	lab = srgb_to_oklab(rgb)
	lightness = lab[:, 0]
	chroma = np.hypot(lab[:, 1], lab[:, 2])
	hue = np.mod(np.degrees(np.arctan2(lab[:, 2], lab[:, 1])), 360.0)
	return np.stack((lightness, chroma, hue), axis=-1)


def relative_luminance(rgb: Iterable[int]) -> float:
	"""Return W3C WCAG 2.2 relative luminance in [0.0, 1.0] for one 0-255 sRGB color."""

	arr = np.asarray(tuple(int(c) for c in rgb), dtype=np.float64)[None, :]
	linear = _srgb_to_linear(arr)[0]
	return float(0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2])


def wcag_contrast_ratio(rgb_a: Iterable[int], rgb_b: Iterable[int]) -> float:
	"""Return W3C WCAG 2.2 contrast ratio (L1 + 0.05) / (L2 + 0.05) in [1.0, 21.0]."""

	lum_a = relative_luminance(rgb_a)
	lum_b = relative_luminance(rgb_b)
	hi = max(lum_a, lum_b)
	lo = min(lum_a, lum_b)
	return (hi + 0.05) / (lo + 0.05)


def nearest_oklab_indices(
	pixels_rgb: np.ndarray,
	palette_rgb: np.ndarray,
) -> np.ndarray:
	"""Return the index of the nearest palette entry for each pixel."""

	pixels = np.asarray(pixels_rgb, dtype=np.float64)
	palette = np.asarray(palette_rgb, dtype=np.float64)
	if len(palette) == 0:
		raise ValueError("palette must not be empty")
	pixel_lab = srgb_to_oklab(pixels)
	palette_lab = srgb_to_oklab(palette)
	# (N, 1, 3) - (1, M, 3) -> (N, M, 3) -> (N, M)
	delta = pixel_lab[:, None, :] - palette_lab[None, :, :]
	distances = np.einsum("nmk,nmk->nm", delta, delta)
	return np.argmin(distances, axis=1)
