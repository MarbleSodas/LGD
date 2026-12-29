# Local LGD sprite pipeline

This workstation uses a local-only asset loop:

1. Block perspective and silhouette in Blender 5.0.1.
2. Generate a concept in ComfyUI `v0.29.0` with SDXL.
3. Convert it to an exact native grid and palette with the deterministic tools
   in `tools/sprite_pipeline`.
4. Retouch clusters, outlines, ramps, and animation frames in Pixelorama 1.1.10.
5. Import the reviewed PNG into Godot 4.7.1 with nearest filtering.

Read `docs/ART_STYLE_GUIDE.md` for the theme, palette, native-grid, prompt, and
animation contract. Its machine-readable source is
`tools/sprite_pipeline/style_profile.json`. For the cozy woodland palette
variant with the separate ComfyUI UI workflow, read
`docs/COZY_PIXEL_WORKFLOW.md`.

ComfyUI is installed outside the repository at
`%USERPROFILE%\AI\LGD-SpriteLab\ComfyUI`. Models and generated intermediates
remain there. Set `LGD_SPRITE_LAB` to relocate the installation.

## Start and generate

From the project root:

```powershell
.\tools\sprite_pipeline\start_comfyui.ps1
```

In another terminal:

```powershell
$python = "$env:USERPROFILE\AI\LGD-SpriteLab\ComfyUI\.venv\Scripts\python.exe"
& $python .\tools\sprite_pipeline\generate_sprite.py `
  "pixel art game sprite, mushroom workshop, orthographic front view, centered, clean silhouette, plain contrasting background" `
  --output-dir "$env:USERPROFILE\AI\LGD-SpriteLab\work\mushroom-workshop"
```

The API workflow intentionally uses only built-in ComfyUI nodes. The optional
Canny and depth weights in `model_manifest.json` are for later
geometry-conditioned workflows; do not stack both on the 12 GB GPU unless
`--lowvram` is acceptable.

The generator applies the versioned LGD style prompt by default. Pass `--role`
with `character`, `npc`, `item`, `plant`, `tall_plant`, `world_object`,
`wide_world_object`, `ground_tile`, or `ui`; use `--no-style` only for
deliberate experiments. Every run writes a manifest with the actual seed and
final prompts.

For identity-preserving concepts, pass an approved character or object image
with `--reference` and control how far SDXL may depart from it with `--denoise`.
This uses only built-in `LoadImage` and `VAEEncode` nodes. Start around `0.30`
for cleanup, `0.45` for a variant, and `0.60` only for deliberate redesign:

```powershell
& $python .\tools\sprite_pipeline\generate_sprite.py `
  "Hana walk contact key pose, preserve the reference character" `
  --role character --reference .\player_reference_1024.png `
  --denoise 0.32 --seed 7314119 `
  --output-dir "$env:LGD_SPRITE_LAB\work\hana-walk-a"
```

Use `--reference` for identity and appearance; use the optional `--guide`
ControlNet route for geometry. They are intentionally mutually exclusive.

After installing the optional Canny weight, pass a Blender line or Canny render
to select the built-in controlled workflow automatically:

```powershell
& $python .\tools\sprite_pipeline\generate_sprite.py `
  "pixel art game sprite, wooden mill, orthographic view, clean clusters" `
  --guide "$env:USERPROFILE\AI\LGD-SpriteLab\work\mill\line_guide.png" `
  --control-strength 0.65 `
  --output-dir "$env:USERPROFILE\AI\LGD-SpriteLab\work\mill"
```

## Make a production candidate

LGD's maintained object and character assets are commonly authored on 32-pixel
grids. Choose 64 or 128 only when the consuming scene and authored scale call
for it.

```powershell
$python = "$env:USERPROFILE\AI\LGD-SpriteLab\ComfyUI\.venv\Scripts\python.exe"
& $python .\tools\sprite_pipeline\postprocess_sprite.py `
  "$env:USERPROFILE\AI\LGD-SpriteLab\work\mushroom-workshop\sprite_concept_00001_.png" `
  "$env:USERPROFILE\AI\LGD-SpriteLab\work\mushroom-workshop\candidate.png" `
  --role world_object `
  --preview "$env:USERPROFILE\AI\LGD-SpriteLab\work\mushroom-workshop\candidate_preview.png"

& $python .\tools\sprite_pipeline\validate_sprite.py `
  "$env:USERPROFILE\AI\LGD-SpriteLab\work\mushroom-workshop\candidate.png" `
  --role world_object
```

Use `--resample nearest` only when the source already contains a trustworthy
pseudo-pixel grid. The default box resampling is better for continuous
diffusion output before palette quantization. Background removal is
edge-connected, so matching interior colors are preserved.

## Manual production gate

Before copying a candidate into `assets/`:

- fix silhouette stair steps at 800% nearest-neighbor zoom;
- remove only noise that does not describe form, material, or lighting;
- consolidate hue-shifted ramps and intentional outline weights;
- verify readability at 100% in the 1024x512 game viewport;
- review every animation frame with onion skinning;
- confirm the source model, references, and output are acceptable for the
  game's intended distribution;
- run `validate_sprite.py`, then import and smoke-test the owning Godot scene.

AI output is a starting point, not a production asset approval. Do not copy
ComfyUI models, caches, raw generations, or editor project files into the game
repository.

## Animate

Author fixed-size, bottom-center-anchored frames in Pixelorama, then use
`build_animation.py` and `validate_animation.py`. The complete key-pose,
timing, packing, preview, Godot handoff, and layered-machine workflow is in
`docs/ART_STYLE_GUIDE.md`. Do not generate animation frames independently;
reuse an approved design packet and draw motion around stable volumes.

For difficult character locomotion, `docs/VIDEO_MOTION_REFERENCE_WORKFLOW.md`
documents the optional native ComfyUI Wan-VACE 1.3B reference-video workflow.
Use it to judge anatomy and timing across a complete cycle, never as a direct
replacement for fixed-grid frame drawing and pixel cleanup.
