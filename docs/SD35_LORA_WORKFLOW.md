# LGD Stable Diffusion 3.5 Medium + LoRA Art Workflow

Complete local fine-tuning and generation pipeline for **LGD** targeting a **soft pastel palette with flat color blocks and uniform 1 px warm-cocoa outlines (`#4A372E`)**, built for this workstation's verified hardware and tooling:

- **GPU:** NVIDIA GeForce RTX 4070 (`12 GB VRAM`)
- **Inference:** `C:\ai-studio\ComfyUI_windows_portable` (ComfyUI `0.49.0`, built-in SD 3.5 nodes only)
- **Training:** `C:\ai-studio\kohya_ss` (`sd-scripts/sd3_train_network.py` + `networks.lora_sd3`, `torch 2.11.0+cu128`, `bf16`, `bitsandbytes`, `prodigyopt`)
- **Style & Palette Contract:** `assets/palette/master_palette.json` (**v2**, locked `2026-12-25`, 15 × 5 = 75 lifted pastel colors, outline `ink:3 = #4A372E`) and `assets/style/v0.3/contract.json`

---

## 1. Curated Reference Audit (Included vs. Excluded)

Trigger token: **`lgd_pastel_style`** (kept pinned via `keep_tokens = 1` in Kohya).

### Included in `reference_manifest.json` (`style` subset)
| Category | Repeats | Curated Assets | Target Training Bucket |
| --- | --- | --- | --- |
| `buildings` | `6×` | `CozyCottage.png` (full, house crop `[0,0,121,128]`, noticeboard crop `[122,64,160,128]`), `MushroomHome.png`, `Barrel.png`, `StoneDeposit.png`, `processor/Processor_Full.png`, `Rat.png` | `1024×768`, `1024×1024`, `1024×512` |
| `plants` | `4×` | `Tree.png` (3 growth stages), `Dandelion.png` (3 stages), `Mushroom.png` (3 stages) | `768×1024`, `1024×1024` |
| `items` | `4×` | `Acorn.png`, `DandelionTuft.png`, `Shroom.png`, `Stone.png`, `Wood.png` | `1024×1024` |
| `portraits` | `4×` | `vera_portrait_64x64.png`, `glider_portrait_64x64.png`, `bucee_portrait_64x64.png` | `1024×1024` |
| `characters` | `2×` | 4-direction col-0 turnaround frames from `vera_idle_sheet_32x64.png`, `glider_idle_sheet_32x32.png`, `rat_idle_sheet_32x32.png`, `bucee_turnaround_sheet_32x64.png` | `512×1024`, `1024×1024` |
| `tiles` | `4×` | `Grass_0.png`, `Grass_Clear.png`, `WaterTile.png`, plus 4 clean crops from `home_meadow_tileset_32x32.png` (two 32×32 pure fills + two 64×64 transitions, edge-to-edge tiled) | `1024×1024` |
| `ui` | `3×` | `panel_parchment.png`, `panel_card.png`, `panel_dialogue.png`, `portrait_frame.png` | `1024×1024` |

Each character entry also carries a per-character subset tag (`character_vera`, `character_glider`, `character_rat`, `character_bucee`) so you can export focused identity LoRAs later with `--subset character_vera`.

### Explicitly Excluded (`excluded_globs` enforced in code & unit tests)
- `assets/objects/buildings/CottageInterior.png` & `assets/objects/buildings/cottage/**` (mushroom cottage interior & furniture)
- `assets/objects/buildings/BuceesStore.png`, `BuceesStoreInterior.png`, `assets/objects/buildings/bucees_store/**`, `source_masters/bucees_store_master.png`
- `assets/sproutlands/**` (third-party placeholder UI kit)
- Legacy pre-v0.3 blurry/incompatible character sheets: `assets/player/**`, `assets/characters/Glider.png`, `assets/characters/glider_*.png`, `assets/characters/helper_mouse_*.png`

### Caption Hygiene (Why Locked Style Words Are Banned)
`prepare_lora_dataset.py` rejects captions containing `"pixel art"`, `"flat color"`, `"flat colors"`, `"pastel palette"`, `"1px outline"`, `"cocoa outline"`, or `"upper-left light"`. Keeping those traits out of the captions forces the **`lgd_pastel_style`** trigger token to absorb the flat-pastel palette, clean shapes, and warm `#4A372E` outlines, so new prompts only need to describe *what* to draw.

---

## 2. Exact Architecture & RTX 4070 12 GB Fine-Tuning Strategy

### Why SD 3.5 Medium (`Comfy-Org/stable-diffusion-3.5-fp8`)
- **2.6B MMDiT** fits comfortably on 12 GB VRAM for both ComfyUI inference and Kohya LoRA training (unlike SD 3.5 Large 8B which is heavily constrained for training on 12 GB).
- **Strong text adherence** via triple encoders (`CLIP-L` + `CLIP-G` + `T5-XXL`).
- **Ungated Hugging Face download:** `Comfy-Org/stable-diffusion-3.5-fp8`.

> [!WARNING] Critical Kohya Prefix & `scale_weight` Pitfall
> `sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors` is repackaged for ComfyUI: its text encoder keys have an extra `.transformer.` infix (`text_encoders.clip_l.transformer.*`), and its bundled T5-XXL uses scaled FP8 (`scale_weight`).
> Kohya's `sd3_utils.py` expects flat CLIP-L/G keys **and** ignores `--t5xxl` whenever the base checkpoint contains `text_encoders.t5xxl.*`.
> Use [split_sd35_for_kohya.py](file:///c:/Coding/LGD/tools/sd35_pipeline/split_sd35_for_kohya.py) (invoked automatically by `download_sd35_models.ps1`) to extract clean standalone files while keeping the all-in-one checkpoint untouched for ComfyUI:
> ```toml
> pretrained_model_name_or_path = "C:/ai-studio/models/checkpoints/sd3.5_medium_dit_vae.safetensors"
> clip_l = "C:/ai-studio/models/text_encoders/clip_l.safetensors"
> clip_g = "C:/ai-studio/models/text_encoders/clip_g.safetensors"
> t5xxl = "C:/ai-studio/models/text_encoders/t5xxl_fp8_e4m3fn.safetensors"
> ```
> All presets also use `fp8_base = true` (not `fp8_base_unet`) so T5-XXL stays in FP8 (~4.9 GB) instead of upcasting to BF16 during text-encoder caching on 12 GB GPUs.

### Training Presets (`tools/sd35_pipeline/configs/`)
| Preset Flag | Config File | Optimizer | Rank/Alpha | LR / Schedule | Epochs | Best For |
| --- | --- | --- | --- | --- | --- | --- |
| `-Preset standard` | `sd35m_pastel_style.toml` | `AdamW8bit` | `16 / 16` | `1e-4`, cosine, 60 warmup | `14` | Primary first style LoRA |
| `-Preset prodigy` | `sd35m_pastel_style_prodigy.toml` | `Prodigy` | `16 / 16` | `1.0` (`d_coef=0.8`, cosine) | `14` | Adaptive LR comparison run |
| `-Preset highcap` | `sd35m_pastel_style_highcap.toml` | `AdamW8bit` | `32 / 16` | `8e-5`, cosine, 80 warmup | `16` | Larger multi-biome v2 datasets |

Key SD 3.5 settings shared across presets:
- `network_module = "networks.lora_sd3"` (required for SD 3/3.5 MMDiT)
- `network_train_unet_only = true` (keeps cached T5/CLIP text encoders frozen — saves VRAM and avoids overfitting text encoders on ~50 images)
- `weighting_scheme = "logit_normal"`, `logit_mean = 0.0`, `logit_std = 1.0`, `training_shift = 3.0` (matches SD 3.5 rectified flow training distribution)
- `enable_scaled_pos_embed = true` (for multi-bucket training across `512×1024`, `768×1024`, `1024×512`, `1024×768`, `1024×1024`)
- `fp8_base = true`, `blocks_to_swap = 18` (classic CPU↔GPU swap, max `22` on SD 3.5 Medium; pass `-BlocksToSwap 0` if desktop GPU apps are closed for faster steps), `mixed_precision = "bf16"`, `gradient_checkpointing = true`, `sdpa = true`
- `cache_latents_to_disk = true`, `cache_text_encoder_outputs_to_disk = true` (keeps VRAM well under 12 GB on RTX 4070)
- `save_every_n_epochs = 2` + `sample_every_n_epochs = 2` using `configs/sample_prompts.txt` — **pick the best checkpoint visually from sample outputs** (usually epoch 8–12 for ~50 images), not by lowest loss.

---

## 3. End-to-End Commands

### Step A — Build / refresh the curated LoRA dataset
```powershell
python .\tools\sd35_pipeline\prepare_lora_dataset.py --output-dir C:\ai-studio\datasets\lgd_pastel_v1
```
Inspect `C:\ai-studio\datasets\lgd_pastel_v1\dataset_contact_sheet.png` before training.

### Step B — Download ungated SD 3.5 Medium weights (one-time)
```powershell
# Preview exact files first:
pwsh -File .\tools\sd35_pipeline\download_sd35_models.ps1 -DryRun

# Download (~10–14 GB total):
pwsh -File .\tools\sd35_pipeline\download_sd35_models.ps1
```
Pass `-IncludeLarge` only if you also want `sd3.5_large_fp8_scaled.safetensors` for ComfyUI exploration.

### Step C — Train the Style LoRA
```powershell
# Preflight check without launching GPU:
pwsh -File .\tools\sd35_pipeline\train_sd35_lora.ps1 -Preset standard -DryRun

# Train (writes checkpoints every 2 epochs to C:\ai-studio\models\loras\):
pwsh -File .\tools\sd35_pipeline\train_sd35_lora.ps1 -Preset standard
```
Sample previews are saved under `C:\ai-studio\models\loras\sample\`. Compare epochs 6, 8, 10, 12, and 14 for:
1. flat pastel color blocks (no airbrush shading),
2. crisp warm-cocoa `#4A372E` outlines,
3. clean white background separation,
4. zero overfitting/copying of `CozyCottage.png`.

### Step D — Generate new game assets in ComfyUI
Start primary ComfyUI (`0.49.0`):
```powershell
C:\ai-studio\ComfyUI_windows_portable\run_nvidia_gpu.bat
```

Three built-in-node API workflows live in `tools/sd35_pipeline/workflows/`:
- `sd35m_pastel_lora_txt2img_api.json` — isolated buildings, props, plants, trees, items, characters, portraits, UI panels (`ModelSamplingSD3 shift=3.0`, `SkipLayerGuidanceSD3 layers="7, 8, 9" scale=2.5`, `dpmpp_2m` + `sgm_uniform`, `32` steps, `cfg 4.5`)
- `sd35m_pastel_lora_img2img_api.json` — reference-guided flat-pastel restyling (`denoise 0.45–0.60`)
- `sd35m_pastel_lora_tile_api.json` — top-down ground tiles (`SkipLayerGuidanceSD3 scale=1.5`, `cfg 4.2`)

Use `generate_sd35_asset.py` to queue, save manifests, and optionally run deterministic v2 palette quantization + 4-connected outline + six-band night preview + validation:
```powershell
# Text-to-image building + automatic v2 pastel contract post-process:
python .\tools\sd35_pipeline\generate_sd35_asset.py `
  "cozy pastel herb greenhouse with rounded glass panes, cream plaster base, sage green roof trim, tiny wooden door" `
  --role building `
  --style-strength 0.85 `
  --output-dir C:\ai-studio\output\LGD\greenhouse `
  --postprocess

# Dual-LoRA example (style LoRA + future character LoRA):
python .\tools\sd35_pipeline\generate_sd35_asset.py `
  "Vera holding a wooden watering can, smiling gently" `
  --role character `
  --style-lora lgd_pastel_style_sd35m.safetensors --style-strength 0.75 `
  --extra-lora lgd_character_vera_sd35m.safetensors --extra-strength 0.80 `
  --output-dir C:\ai-studio\output\LGD\vera_watering `
  --postprocess
```

> [!TIP] Recipe: Redesigning `BuceesStore` & `CottageInterior` into Flat Pastel
> Once `lgd_pastel_style_sd35m.safetensors` is trained, you can keep their silhouettes/layouts while pulling them completely into the flat pastel style via img2img (`--denoise 0.50–0.60`):
> ```powershell
> python .\tools\sd35_pipeline\generate_sd35_asset.py `
>   "cozy woodland general store exterior with rounded muted teal-sage roof, cream plaster walls, striped awning, warm wooden arched door, glowing shop window, small wooden beaver sign plaque" `
>   --role building `
>   --reference .\assets\objects\buildings\BuceesStore.png `
>   --denoise 0.55 `
>   --style-strength 0.90 `
>   --output-dir C:\ai-studio\output\LGD\bucees_pastel_rework `
>   --postprocess
> ```
> For `CottageInterior.png`, use `--width 1280 --height 832 --reference .\assets\objects\buildings\CottageInterior.png --denoise 0.50` and inspect the flat pastel walls/wood/rugs before slicing props.

---

## 4. Deterministic Post-Process (`tools/art_contract/`)

Because diffusion models cannot guarantee exact 75-color compliance or 1 px binary alpha, every generated asset passes through `tools/art_contract/contract.py` (now synced to **Master Palette v2**, outline `#4A372E`) to produce:
1. `<stem>_<class>.png` — edge-keyed binary alpha, premultiplied downscale, ramp-scoped OKLab quantization (no dithering), 4-connected 1 px `#4A372E` outline (disabled for `ground_tile`).
2. `<stem>_<class>_preview4x.png` — 4× nearest-neighbor inspection preview.
3. `<stem>_<class>_nightbands.png` — six `CanvasModulate` time-of-day tint checks.
4. Validator report JSON from `validate_lgd_art.py`.

---

## 5. Verification Tests

```powershell
python -m unittest discover -s tools\art_contract\tests -v
python -m unittest discover -s tools\sd35_pipeline\tests -v
```
