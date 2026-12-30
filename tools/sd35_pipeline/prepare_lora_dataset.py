#!/usr/bin/env python3
"""Prepare a curated, nearest-neighbor-upscaled SD 3.5 LoRA dataset for LGD.

Reads tools/sd35_pipeline/reference_manifest.json, enforces explicit exclusion
globs (e.g. CottageInterior, BuceesStore, BuceesStoreInterior, Sproutlands, and
legacy blurry sheets) and caption hygiene rules, upscales every approved sprite
with exact integer nearest-neighbor scaling, and emits:
  - <output_dir>/images/<category>/<id>.png
  - <output_dir>/images/<category>/<id>.txt
  - <output_dir>/dataset_config.toml
  - <output_dir>/dataset_manifest.json
  - <output_dir>/dataset_contact_sheet.png
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import math
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont


DEFAULT_REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_MANIFEST = Path(__file__).with_name("reference_manifest.json")
DEFAULT_OUTPUT_DIR = Path(r"C:\ai-studio\datasets\lgd_pastel_v1")


def parse_hex_rgb(value: str) -> tuple[int, int, int]:
	text = value.strip().lstrip("#")
	if len(text) != 6:
		raise ValueError(f"Expected 6-digit hex color, got {value!r}")
	return (int(text[0:2], 16), int(text[2:4], 16), int(text[4:6], 16))


def matches_any_glob(rel_posix: str, patterns: list[str]) -> str | None:
	rel_lower = rel_posix.casefold()
	for pattern in patterns:
		pat_lower = pattern.casefold()
		if pat_lower.endswith("/**"):
			prefix = pat_lower[:-3].rstrip("/") + "/"
			if rel_lower.startswith(prefix):
				return pattern
		elif fnmatch.fnmatch(rel_lower, pat_lower):
			return pattern
	return None


def validate_manifest(
	manifest: dict[str, Any],
	repo_root: Path,
	subset: str = "style",
) -> list[dict[str, Any]]:
	excluded_globs: list[str] = list(manifest.get("excluded_globs", []))
	forbidden_terms: list[str] = [t.casefold() for t in manifest.get("forbidden_caption_terms", [])]
	trigger_token: str = str(manifest.get("trigger_token", "")).strip()
	categories: dict[str, Any] = manifest.get("categories", {})

	seen_ids: set[str] = set()
	selected: list[dict[str, Any]] = []
	for entry in manifest.get("entries", []):
		entry_id = str(entry["id"])
		if entry_id in seen_ids:
			raise ValueError(f"Duplicate manifest entry id: {entry_id!r}")
		seen_ids.add(entry_id)

		source_rel = str(entry["source"]).replace("\\", "/")
		hit = matches_any_glob(source_rel, excluded_globs)
		if hit is not None:
			raise ValueError(
				f"Entry {entry_id!r} references excluded path {source_rel!r} "
				f"(matched exclusion glob {hit!r})"
			)

		source_path = repo_root / Path(source_rel)
		if not source_path.is_file():
			raise FileNotFoundError(f"Entry {entry_id!r} missing source file: {source_path}")

		category = str(entry["category"])
		if category not in categories:
			raise ValueError(f"Entry {entry_id!r} uses unknown category {category!r}")

		caption = str(entry["caption"]).strip()
		if trigger_token and not caption.startswith(trigger_token):
			raise ValueError(
				f"Entry {entry_id!r} caption must start with trigger token {trigger_token!r}"
			)
		caption_lower = caption.casefold()
		for term in forbidden_terms:
			if term in caption_lower:
				raise ValueError(
					f"Entry {entry_id!r} caption contains forbidden style term {term!r}: {caption!r}"
				)

		subsets = entry.get("subsets", ["style"])
		if subset == "all" or subset in subsets:
			selected.append(entry)

	if not selected:
		raise ValueError(f"No manifest entries matched subset {subset!r}")
	return selected


def render_training_image(
	source_path: Path,
	target_size: tuple[int, int],
	fill_mode: str,
	background_rgb: tuple[int, int, int],
	crop: list[int] | None = None,
	margin_ratio: float = 0.08,
) -> tuple[Image.Image, dict[str, Any]]:
	tw, th = target_size
	img = Image.open(source_path).convert("RGBA")
	orig_size = img.size
	if crop is not None:
		if len(crop) != 4:
			raise ValueError(f"Invalid crop box {crop!r}; expected [x0, y0, x1, y1]")
		img = img.crop(tuple(crop))

	if fill_mode == "tile":
		# Composite onto solid backdrop first if any alpha exists.
		bg = Image.new("RGBA", img.size, (*background_rgb, 255))
		composed = Image.alpha_composite(bg, img).convert("RGB")
		cw, ch = composed.size
		scale = max(1, min(tw // cw, th // ch))
		if cw * scale == tw and ch * scale == th:
			out = composed.resize((tw, th), Image.Resampling.NEAREST)
		else:
			# Integer nearest upscale then center crop or tile to fill edge-to-edge.
			up_scale = max(1, math.ceil(max(tw / cw, th / ch)))
			up = composed.resize((cw * up_scale, ch * up_scale), Image.Resampling.NEAREST)
			ox = (up.width - tw) // 2
			oy = (up.height - th) // 2
			out = up.crop((ox, oy, ox + tw, oy + th))
			scale = up_scale
		return out, {
			"source_size": list(orig_size),
			"crop": crop,
			"integer_scale": scale,
			"fill_mode": "tile",
		}

	if fill_mode != "contain":
		raise ValueError(f"Unsupported fill_mode: {fill_mode!r}")

	alpha = img.getchannel("A")
	bbox = alpha.getbbox()
	if bbox is not None:
		trimmed = img.crop(bbox)
	else:
		trimmed = img

	sw, sh = trimmed.size
	avail_w = max(1, int(tw * (1.0 - 2.0 * margin_ratio)))
	avail_h = max(1, int(th * (1.0 - 2.0 * margin_ratio)))
	scale = min(avail_w // sw, avail_h // sh)
	if scale < 1:
		# Fallback if a source crop is larger than target bucket (rare).
		scale = max(1, min(tw // sw, th // sh))
		if scale < 1:
			ratio = min(avail_w / sw, avail_h / sh)
			nw = max(1, round(sw * ratio))
			nh = max(1, round(sh * ratio))
			scaled = trimmed.resize((nw, nh), Image.Resampling.NEAREST)
			meta_scale: float = ratio
		else:
			scaled = trimmed.resize((sw * scale, sh * scale), Image.Resampling.NEAREST)
			meta_scale = scale
	else:
		scaled = trimmed.resize((sw * scale, sh * scale), Image.Resampling.NEAREST)
		meta_scale = scale

	canvas = Image.new("RGBA", (tw, th), (*background_rgb, 255))
	px = (tw - scaled.width) // 2
	py = (th - scaled.height) // 2
	canvas.alpha_composite(scaled, (px, py))
	return canvas.convert("RGB"), {
		"source_size": list(orig_size),
		"crop": crop,
		"trimmed_bbox": list(bbox) if bbox is not None else None,
		"integer_scale": meta_scale,
		"fill_mode": "contain",
	}


def write_dataset_config_toml(
	output_dir: Path,
	categories_meta: dict[str, Any],
	used_categories: dict[str, int],
) -> Path:
	lines = [
		"# Auto-generated by tools/sd35_pipeline/prepare_lora_dataset.py",
		"[general]",
		"enable_bucket = true",
		"resolution = 1024",
		"min_bucket_reso = 512",
		"max_bucket_reso = 1024",
		"bucket_reso_steps = 64",
		"bucket_no_upscale = true",
		'caption_extension = ".txt"',
		"keep_tokens = 1",
		"shuffle_caption = false",
		"",
		"[[datasets]]",
		"",
	]
	for cat_name in sorted(used_categories):
		repeats = int(categories_meta[cat_name]["num_repeats"])
		image_dir = (output_dir / "images" / cat_name).resolve().as_posix()
		lines.extend(
			[
				"  [[datasets.subsets]]",
				f'  image_dir = "{image_dir}"',
				f"  num_repeats = {repeats}",
				"  flip_aug = false",
				"  color_aug = false",
				"  random_crop = false",
				"",
			]
		)
	toml_path = output_dir / "dataset_config.toml"
	toml_path.write_text("\n".join(lines), encoding="utf-8")
	return toml_path


def build_contact_sheet(
	records: list[dict[str, Any]],
	output_path: Path,
	cols: int = 7,
	thumb_size: int = 160,
) -> Path:
	pad = 12
	label_h = 30
	rows = math.ceil(len(records) / cols)
	sheet_w = pad + cols * (thumb_size + pad)
	sheet_h = pad + rows * (thumb_size + label_h + pad) + 28
	sheet = Image.new("RGB", (sheet_w, sheet_h), (242, 238, 232))
	draw = ImageDraw.Draw(sheet)
	font = ImageFont.load_default()
	draw.text(
		(pad, 8),
		f"LGD Pastel SD3.5 LoRA Dataset ({len(records)} images) - EXCLUDES CottageInterior / BuceesStore / Sproutlands",
		fill=(74, 55, 46),
		font=font,
	)

	for idx, rec in enumerate(records):
		r = idx // cols
		c = idx % cols
		x = pad + c * (thumb_size + pad)
		y = 30 + pad + r * (thumb_size + label_h + pad)

		# Card background + border
		draw.rectangle([x - 1, y - 1, x + thumb_size, y + thumb_size + label_h], outline=(180, 166, 152), fill=(255, 255, 255))
		im = Image.open(rec["output_image"]).convert("RGB")
		im.thumbnail((thumb_size - 4, thumb_size - 4), Image.Resampling.NEAREST)
		tx = x + (thumb_size - im.width) // 2
		ty = y + (thumb_size - im.height) // 2
		sheet.paste(im, (tx, ty))

		label_1 = rec["id"][:24]
		w, h = rec["target_size"]
		label_2 = f"{rec['category']} {w}x{h} (x{rec['num_repeats']})"
		draw.text((x + 4, y + thumb_size + 2), label_1, fill=(74, 55, 46), font=font)
		draw.text((x + 4, y + thumb_size + 15), label_2, fill=(117, 107, 98), font=font)

	output_path.parent.mkdir(parents=True, exist_ok=True)
	sheet.save(output_path)
	return output_path


def prepare_dataset(
	manifest_path: Path,
	repo_root: Path,
	output_dir: Path,
	subset: str = "style",
	background_hex: str | None = None,
	contact_sheet_path: Path | None = None,
	clean: bool = True,
) -> dict[str, Any]:
	manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
	entries = validate_manifest(manifest, repo_root, subset=subset)
	bg_hex = background_hex or str(manifest.get("default_background", "#FFFFFF"))
	bg_rgb = parse_hex_rgb(bg_hex)
	categories_meta: dict[str, Any] = manifest["categories"]

	images_root = output_dir / "images"
	if clean and images_root.exists():
		for child in images_root.rglob("*"):
			if child.is_file():
				child.unlink()
	images_root.mkdir(parents=True, exist_ok=True)

	records: list[dict[str, Any]] = []
	used_categories: dict[str, int] = {}
	total_epoch_steps = 0

	for entry in entries:
		category = str(entry["category"])
		entry_id = str(entry["id"])
		source_rel = str(entry["source"]).replace("\\", "/")
		source_path = repo_root / Path(source_rel)
		target_size = (int(entry["target_size"][0]), int(entry["target_size"][1]))
		fill_mode = str(entry.get("fill_mode", "contain"))
		crop = entry.get("crop")
		caption = str(entry["caption"]).strip()
		repeats = int(categories_meta[category]["num_repeats"])

		cat_dir = images_root / category
		cat_dir.mkdir(parents=True, exist_ok=True)

		rendered, meta = render_training_image(
			source_path=source_path,
			target_size=target_size,
			fill_mode=fill_mode,
			background_rgb=bg_rgb,
			crop=crop,
		)
		out_img = cat_dir / f"{entry_id}.png"
		out_txt = cat_dir / f"{entry_id}.txt"
		rendered.save(out_img)
		out_txt.write_text(caption + "\n", encoding="utf-8")

		used_categories[category] = used_categories.get(category, 0) + 1
		total_epoch_steps += repeats
		records.append(
			{
				"id": entry_id,
				"category": category,
				"num_repeats": repeats,
				"source": source_rel,
				"target_size": list(target_size),
				"output_image": str(out_img.resolve()),
				"output_caption": str(out_txt.resolve()),
				"caption": caption,
				**meta,
			}
		)

	toml_path = write_dataset_config_toml(output_dir, categories_meta, used_categories)
	cs_path = contact_sheet_path or (output_dir / "dataset_contact_sheet.png")
	build_contact_sheet(records, cs_path)

	summary = {
		"schema": "lgd.sd35_dataset_manifest.v1",
		"manifest_source": str(manifest_path.resolve()),
		"subset": subset,
		"trigger_token": manifest.get("trigger_token"),
		"background": bg_hex,
		"excluded_globs": manifest.get("excluded_globs", []),
		"image_count": len(records),
		"category_counts": used_categories,
		"images_per_epoch_with_repeats": total_epoch_steps,
		"dataset_config_toml": str(toml_path.resolve()),
		"contact_sheet": str(cs_path.resolve()),
		"entries": records,
	}
	manifest_out = output_dir / "dataset_manifest.json"
	manifest_out.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
	return summary


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--manifest", type=Path, default=DEFAULT_MANIFEST)
	parser.add_argument("--repo-root", type=Path, default=DEFAULT_REPO_ROOT)
	parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
	parser.add_argument("--subset", default="style")
	parser.add_argument("--background", default=None)
	parser.add_argument("--contact-sheet", type=Path, default=None)
	parser.add_argument("--no-clean", action="store_true")
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	summary = prepare_dataset(
		manifest_path=args.manifest,
		repo_root=args.repo_root,
		output_dir=args.output_dir,
		subset=args.subset,
		background_hex=args.background,
		contact_sheet_path=args.contact_sheet,
		clean=not args.no_clean,
	)
	print(
		f"Prepared {summary['image_count']} images "
		f"({summary['images_per_epoch_with_repeats']} effective samples/epoch)"
	)
	print(f"Categories: {summary['category_counts']}")
	print(f"TOML: {summary['dataset_config_toml']}")
	print(f"Contact sheet: {summary['contact_sheet']}")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
