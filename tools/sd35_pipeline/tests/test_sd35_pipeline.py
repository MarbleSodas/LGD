#!/usr/bin/env python3
"""Unit tests for the LGD SD 3.5 Medium + LoRA pipeline."""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import unittest

from PIL import Image


PIPELINE_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = PIPELINE_DIR.parents[1]
sys.path.insert(0, str(PIPELINE_DIR))

from prepare_lora_dataset import (  # noqa: E402
	matches_any_glob,
	prepare_dataset,
	validate_manifest,
)


ALLOWED_COMFY_NODES = {
	"CheckpointLoaderSimple",
	"LoraLoaderModelOnly",
	"ModelSamplingSD3",
	"SkipLayerGuidanceSD3",
	"CLIPTextEncodeSD3",
	"EmptySD3LatentImage",
	"LoadImage",
	"ImageScale",
	"VAEEncode",
	"KSampler",
	"VAEDecode",
	"SaveImage",
}


class Sd35PipelineTestCase(unittest.TestCase):
	def test_manifest_valid_and_excludes_forbidden_assets(self) -> None:
		manifest_path = PIPELINE_DIR / "reference_manifest.json"
		manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
		entries = validate_manifest(manifest, REPO_ROOT, subset="style")
		self.assertGreaterEqual(len(entries), 40)

		excluded = manifest["excluded_globs"]
		for entry in manifest["entries"]:
			rel = entry["source"].replace("\\", "/")
			self.assertIsNone(matches_any_glob(rel, excluded), rel)
			self.assertNotIn("CottageInterior", rel)
			self.assertNotIn("BuceesStore", rel)
			self.assertNotIn("bucees_store", rel)
			self.assertNotIn("cottage/", rel)
			self.assertNotIn("sproutlands", rel)

	def test_manifest_exclusion_guardrail_raises(self) -> None:
		manifest_path = PIPELINE_DIR / "reference_manifest.json"
		manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
		bad = json.loads(json.dumps(manifest))
		bad["entries"].append(
			{
				"id": "bad_bucees",
				"category": "buildings",
				"source": "assets/objects/buildings/BuceesStore.png",
				"target_size": [1024, 1024],
				"fill_mode": "contain",
				"subsets": ["style"],
				"caption": "lgd_pastel_style, front view of a store",
			}
		)
		with self.assertRaises(ValueError):
			validate_manifest(bad, REPO_ROOT, subset="style")

	def test_manifest_caption_hygiene_guardrail_raises(self) -> None:
		manifest_path = PIPELINE_DIR / "reference_manifest.json"
		manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
		bad = json.loads(json.dumps(manifest))
		bad["entries"][0]["caption"] = "lgd_pastel_style, pixel art cozy cottage with pastel palette"
		with self.assertRaises(ValueError):
			validate_manifest(bad, REPO_ROOT, subset="style")

	def test_prepare_lora_dataset_builds_valid_structure(self) -> None:
		with tempfile.TemporaryDirectory() as tmp:
			out_dir = Path(tmp) / "dataset"
			summary = prepare_dataset(
				manifest_path=PIPELINE_DIR / "reference_manifest.json",
				repo_root=REPO_ROOT,
				output_dir=out_dir,
				subset="style",
			)
			self.assertGreaterEqual(summary["image_count"], 40)
			toml_path = Path(summary["dataset_config_toml"])
			self.assertTrue(toml_path.is_file())
			cfg = tomllib.loads(toml_path.read_text(encoding="utf-8"))
			self.assertTrue(cfg["general"]["enable_bucket"])
			self.assertEqual(cfg["general"]["keep_tokens"], 1)
			self.assertGreaterEqual(len(cfg["datasets"][0]["subsets"]), 5)

			cs_path = Path(summary["contact_sheet"])
			self.assertTrue(cs_path.is_file())
			with Image.open(cs_path) as cs:
				self.assertGreater(cs.width, 500)
				self.assertGreater(cs.height, 400)

			# Spot-check a rendered PNG + caption pair
			first = summary["entries"][0]
			img_path = Path(first["output_image"])
			txt_path = Path(first["output_caption"])
			self.assertTrue(img_path.is_file())
			self.assertTrue(txt_path.is_file())
			with Image.open(img_path) as im:
				self.assertEqual(im.mode, "RGB")
				self.assertEqual(list(im.size), first["target_size"])
			self.assertTrue(txt_path.read_text(encoding="utf-8").startswith("lgd_pastel_style,"))

	def test_kohya_toml_configs_valid(self) -> None:
		cfg_dir = PIPELINE_DIR / "configs"
		expected = [
			"sd35m_pastel_style.toml",
			"sd35m_pastel_style_prodigy.toml",
			"sd35m_pastel_style_highcap.toml",
		]
		for name in expected:
			path = cfg_dir / name
			self.assertTrue(path.is_file(), name)
			cfg = tomllib.loads(path.read_text(encoding="utf-8"))
			self.assertEqual(cfg["network_module"], "networks.lora_sd3", name)
			self.assertIn("sd3.5_medium_dit_vae.safetensors", cfg["pretrained_model_name_or_path"], name)
			self.assertIn("clip_l.safetensors", cfg["clip_l"], name)
			self.assertIn("clip_g.safetensors", cfg["clip_g"], name)
			self.assertIn("t5xxl_fp8_e4m3fn.safetensors", cfg["t5xxl"], name)
			self.assertTrue(cfg["fp8_base"], name)
			self.assertEqual(cfg["weighting_scheme"], "logit_normal", name)
			self.assertEqual(cfg["training_shift"], 3.0, name)
			self.assertTrue(cfg["cache_text_encoder_outputs"], name)
			self.assertTrue(cfg["cache_latents"], name)
			self.assertTrue(cfg["gradient_checkpointing"], name)
			self.assertTrue(cfg["enable_scaled_pos_embed"], name)

	def test_comfyui_workflows_valid_builtin_nodes_and_links(self) -> None:
		wf_dir = PIPELINE_DIR / "workflows"
		expected = [
			"sd35m_pastel_lora_txt2img_api.json",
			"sd35m_pastel_lora_img2img_api.json",
			"sd35m_pastel_lora_tile_api.json",
		]
		for name in expected:
			wf_path = wf_dir / name
			self.assertTrue(wf_path.is_file(), name)
			wf = json.loads(wf_path.read_text(encoding="utf-8"))
			for node_id, node in wf.items():
				self.assertIn(node["class_type"], ALLOWED_COMFY_NODES, f"{name}:{node_id}")
				for inp_val in node["inputs"].values():
					if isinstance(inp_val, list) and len(inp_val) == 2 and isinstance(inp_val[0], str):
						self.assertIn(inp_val[0], wf, f"{name}:{node_id} broken link {inp_val}")

	def test_generate_cli_dry_run_modes(self) -> None:
		cli = PIPELINE_DIR / "generate_sd35_asset.py"
		ref_img = REPO_ROOT / "assets" / "objects" / "buildings" / "CozyCottage.png"
		with tempfile.TemporaryDirectory() as tmp:
			out_dir = Path(tmp)
			cases = [
				("cozy pastel herb greenhouse", "building", None),
				("chibi forest postal fox", "character", None),
				("soft meadow clover grass", "ground_tile", None),
				("pastel woodland store exterior", "building", ref_img),
			]
			for prompt, role, ref in cases:
				cmd = [
					sys.executable,
					str(cli),
					prompt,
					"--role",
					role,
					"--output-dir",
					str(out_dir),
					"--seed",
					"12345",
					"--dry-run",
				]
				if ref is not None:
					cmd.extend(["--reference", str(ref)])
				res = subprocess.run(cmd, check=True, capture_output=True, text=True)
				lines = [ln.strip() for ln in res.stdout.splitlines() if ln.strip()]
				wf_file = Path(lines[0])
				self.assertTrue(wf_file.is_file())
				wf = json.loads(wf_file.read_text(encoding="utf-8"))
				# Extra LoRA node 3 must be bypassed when --extra-lora is omitted
				self.assertNotIn("3", wf)
				self.assertEqual(wf["4"]["inputs"]["model"], ["2", 0])
				if ref is not None:
					self.assertIn("12", wf)
					self.assertIn("14", wf)
				else:
					self.assertIn("8", wf)

	def test_comfy_input_default_and_lora_auto_bypass(self) -> None:
		import argparse
		import generate_sd35_asset as gen

		self.assertEqual(gen.DEFAULT_COMFY_INPUT, Path(r"C:\ai-studio\input"))

		args = argparse.Namespace(
			server="http://127.0.0.1:8188",
			checkpoint=gen.DEFAULT_CHECKPOINT,
			style_lora=gen.DEFAULT_STYLE_LORA,
			style_strength=0.85,
			extra_lora=None,
			extra_strength=0.0,
			trigger=gen.DEFAULT_TRIGGER,
		)
		server_info = {
			"checkpoints": [gen.DEFAULT_CHECKPOINT],
			"loras": ["pixel-art-xl.safetensors"],
		}
		gen.reconcile_live_models(args, server_info)
		self.assertEqual(args.style_lora, "none")
		self.assertEqual(args.style_strength, 0.0)
		self.assertEqual(args.trigger, "")

		# Explicit missing custom LoRA must raise
		bad_args = argparse.Namespace(
			server="http://127.0.0.1:8188",
			checkpoint=gen.DEFAULT_CHECKPOINT,
			style_lora="missing_custom_lora.safetensors",
			style_strength=0.8,
			extra_lora=None,
			extra_strength=0.0,
			trigger="",
		)
		with self.assertRaises(RuntimeError):
			gen.reconcile_live_models(bad_args, server_info)

	def test_v04_style_prompts_present(self) -> None:
		import generate_sd35_asset as gen

		_, _, t5_char, neg_char = gen.build_prompt_payload("Vera", "character", trigger="")
		self.assertIn("10:30", t5_char)
		self.assertIn("mitten hands", t5_char)
		self.assertIn("pillow shading", neg_char)

		_, _, t5_tile, neg_tile = gen.build_prompt_payload("meadow grass", "ground_tile", trigger="")
		self.assertIn("outline-less", t5_tile)
		self.assertIn("dark outlines", neg_tile)

	def test_blood_postprocess_backend_parity(self) -> None:
		import generate_sd35_asset as gen
		import numpy as np

		if not gen.DEFAULT_BLOOD_BIN.is_file():
			self.skipTest("art_contract_blood.exe not built")

		with tempfile.TemporaryDirectory() as tmp:
			out_dir = Path(tmp)
			src = out_dir / "draft.png"
			im = Image.new("RGBA", (128, 128), (255, 255, 255, 255))
			for y in range(28, 100):
				for x in range(28, 100):
					im.putpixel((x, y), (207, 160, 114, 255))
			im.save(src)

			res_blood = gen.run_postprocess(
				src, out_dir / "blood", "prop_32", gen.DEFAULT_CONTRACT, backend="blood"
			)
			res_py = gen.run_postprocess(
				src, out_dir / "py", "prop_32", gen.DEFAULT_CONTRACT, backend="python"
			)
			self.assertEqual(res_blood["backend"], "blood")
			self.assertEqual(res_blood["validation_exit_code"], 0)
			self.assertEqual(res_py["validation_exit_code"], 0)
			a = np.array(Image.open(res_blood["native_png"]))
			b = np.array(Image.open(res_py["native_png"]))
			self.assertTrue(np.array_equal(a, b))


if __name__ == "__main__":
	unittest.main()
