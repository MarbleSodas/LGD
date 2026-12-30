#!/usr/bin/env python3
"""Split Comfy-Org all-in-one SD 3.5 Medium safetensors for Kohya sd-scripts.

Kohya's library/sd3_utils.py expects flat CLIP-L/CLIP-G keys (no `.transformer.`
infix) and ignores `--t5xxl` whenever the checkpoint itself contains
`text_encoders.t5xxl.*` keys. This helper extracts clean standalone files from
the already-downloaded `sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors`
while leaving the original checkpoint untouched for ComfyUI inference:

  - checkpoints/sd3.5_medium_dit_vae.safetensors  (model.diffusion_model.* + first_stage_model.*)
  - text_encoders/clip_l.safetensors              (stripped text_encoders.clip_l.transformer.*)
  - text_encoders/clip_g.safetensors              (stripped text_encoders.clip_g.transformer.*)

Run with Kohya's venv Python (requires safetensors + torch).
"""

from __future__ import annotations

import argparse
from pathlib import Path

from safetensors import safe_open
from safetensors.torch import save_file


DEFAULT_MODELS_ROOT = Path(r"C:\ai-studio\models")
DEFAULT_SOURCE_NAME = "sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors"


def extract_subset(
	source_path: Path,
	dest_path: Path,
	key_rules: list[tuple[str, str]],
	drop_suffixes: tuple[str, ...] = (),
	overwrite: bool = False,
) -> int:
	if dest_path.is_file() and not overwrite:
		print(f"[SKIP] Already exists: {dest_path}")
		return 0

	tensors = {}
	with safe_open(str(source_path), framework="pt", device="cpu") as fh:
		for key in fh.keys():
			if any(key.endswith(suffix) for suffix in drop_suffixes):
				continue
			for prefix, replacement in key_rules:
				if key.startswith(prefix):
					new_key = replacement + key[len(prefix) :]
					tensors[new_key] = fh.get_tensor(key)
					break

	if not tensors:
		raise ValueError(f"No matching tensors extracted for {dest_path.name} from {source_path}")

	dest_path.parent.mkdir(parents=True, exist_ok=True)
	save_file(tensors, str(dest_path))
	size_gb = dest_path.stat().st_size / 1e9
	print(f"[OK] Wrote {dest_path} ({len(tensors)} tensors, {size_gb:.2f} GB)")
	return len(tensors)


def parse_args() -> argparse.Namespace:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--models-root", type=Path, default=DEFAULT_MODELS_ROOT)
	parser.add_argument("--source", type=Path, default=None)
	parser.add_argument("--overwrite", action="store_true")
	return parser.parse_args()


def main() -> int:
	args = parse_args()
	models_root = args.models_root
	source_path = args.source or (models_root / "checkpoints" / DEFAULT_SOURCE_NAME)
	if not source_path.is_file():
		raise FileNotFoundError(f"Source SD 3.5 checkpoint not found: {source_path}")

	dit_vae_path = models_root / "checkpoints" / "sd3.5_medium_dit_vae.safetensors"
	clip_l_path = models_root / "text_encoders" / "clip_l.safetensors"
	clip_g_path = models_root / "text_encoders" / "clip_g.safetensors"

	print(f"Splitting {source_path} for Kohya sd-scripts...")
	extract_subset(
		source_path,
		dit_vae_path,
		key_rules=[
			("model.diffusion_model.", "model.diffusion_model."),
			("first_stage_model.", "first_stage_model."),
		],
		overwrite=args.overwrite,
	)
	extract_subset(
		source_path,
		clip_l_path,
		key_rules=[("text_encoders.clip_l.transformer.", "")],
		drop_suffixes=("logit_scale",),
		overwrite=args.overwrite,
	)
	extract_subset(
		source_path,
		clip_g_path,
		key_rules=[("text_encoders.clip_g.transformer.", "")],
		drop_suffixes=("logit_scale",),
		overwrite=args.overwrite,
	)
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
