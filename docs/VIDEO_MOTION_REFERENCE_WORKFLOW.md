# LGD Wan-VACE motion-reference workflow

This workflow uses the Apache-2.0 Wan2.1-VACE 1.3B video model to evaluate and
refine character motion while preserving a separate identity reference. It is a
motion-reference tool, not a production sprite exporter. Final animation frames
still need fixed-grid drawing, palette reduction, binary alpha, anchor checks,
and manual pixel cleanup.

The graph is based on ComfyUI's native Wan-VACE video-to-video workflow. It uses
only built-in ComfyUI nodes; no custom node manager or third-party node pack is
required.

## Why VACE 1.3B

- VACE accepts a reference image and a control video in the same workflow.
- The 1.3B model supports 480p-class output and is the practical Wan-VACE choice
  for the workstation's RTX 4070 12 GB GPU.
- The model and official ComfyUI repack are Apache-2.0.
- The control video locks the six gait phases together temporally instead of
  asking an image model to invent six unrelated frames.

Official references:

- https://docs.comfy.org/tutorials/video/wan/vace
- https://github.com/ali-vilab/VACE
- https://huggingface.co/Wan-AI/Wan2.1-VACE-1.3B

## One-time model installation

The required files total 11,299,242,015 bytes (about 10.52 GiB). The installer
downloads from the pinned `Comfy-Org/Wan_2.1_ComfyUI_repackaged` revision,
supports resume through `.partial` files, and validates exact sizes and SHA-256
hashes before installation.

```powershell
.\tools\sprite_pipeline\install_wan_vace_models.ps1
```

Installed files:

```text
ComfyUI/models/diffusion_models/wan2.1_vace_1.3B_fp16.safetensors
ComfyUI/models/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors
ComfyUI/models/vae/wan_2.1_vae.safetensors
```

## Prepare the six-pose control loop

Preferred input is six ordered, fixed-size RGBA frames with the bottom-center
anchor already locked:

```powershell
$python = "$env:USERPROFILE\AI\LGD-SpriteLab\ComfyUI\.venv\Scripts\python.exe"
$inputDir = "$env:USERPROFILE\AI\LGD-SpriteLab\ComfyUI\input"
$workDir = "$env:USERPROFILE\AI\LGD-SpriteLab\work\hana-vace"

& $python .\tools\sprite_pipeline\prepare_vace_motion_guide.py `
  --frames .\walk_00.png .\walk_01.png .\walk_02.png `
           .\walk_03.png .\walk_04.png .\walk_05.png `
  --output-dir $workDir `
  --comfy-input-dir $inputDir
```

For review-board experiments, the script can extract a detected six-pose row.
Hana's left-facing row is zero-based row `2`:

```powershell
& $python .\tools\sprite_pipeline\prepare_vace_motion_guide.py `
  --review-board .\art_review\lgd_cozy_pixel_v2_animation\hana_animation_review_v5.png `
  --row-index 2 `
  --output-dir $workDir `
  --comfy-input-dir $inputDir
```

The script creates:

- `lgd_vace_reference.png`: centered identity reference;
- `lgd_vace_control.mp4`: 49 frames at 16 FPS, replaying six poses at 8 FPS;
- `motion_guide_manifest.json`: source hashes and the motion contract.

The 49-frame length follows Wan's `4n+1` requirement. The guide keeps a fixed
512x512 canvas and bottom-center anchor. Do not use a moving camera or root
translation; game movement belongs in Godot.

## Run in ComfyUI

Start ComfyUI in low-VRAM mode:

```powershell
.\tools\sprite_pipeline\start_comfyui.ps1 -LowVram
```

Open this workflow in ComfyUI:

```text
tools/sprite_pipeline/workflows/wan_vace_sprite_motion.json
```

Default graph contract:

- model: `wan2.1_vace_1.3B_fp16.safetensors`;
- canvas: 512x512;
- length: 49 frames;
- output: 16 FPS looping motion reference;
- sampler: 20 steps, CFG 6, `uni_pc`, fixed seed `7314119`;
- VACE control strength: 1.0;
- reference: `lgd_vace_reference.png`;
- control: full-color frames from `lgd_vace_control.mp4`.

The Canny node is intentionally bypassed by default. Enabling it gives the
model more freedom to restyle the character and is useful only for silhouette
experiments; it is not the identity-preserving default.

The validated Hana pass on the RTX 4070 12 GB completed a 512x512, 49-frame,
20-step render in low-VRAM mode in about two minutes. Full-color control kept
the recognizable hair, face, dress length, floral hem, bare feet, and overall
head-to-body ratio substantially better than Canny-only control. It still
exaggerated some stride transitions and changed the background, so treat those
frames as gait/anatomy references rather than pixels to downsample directly.

For early iteration, reduce to 33 frames, which also satisfies `4n+1`. Do not
raise resolution or frame count until the 512x512 pass completes without an
out-of-memory error. If the output merely traces the guide without coherent
motion, reduce control strength in small steps toward `0.85`; do not switch to
Canny-only control merely to create more variation.

## Turning the result back into sprites

1. Inspect the generated video for believable contacts, passing poses, foot
   clearance, body compression, arm opposition, and loop continuity.
2. Select six motion-reference frames matching the animation contract. Do not
   downscale all generated frames into a sprite sheet.
3. Redraw or retouch those six poses on the native 64x64 grid with a stable
   bottom-center anchor.
4. Reduce to `palettes/hana_player.hex`, binary alpha, and the character color
   limit.
5. Pack with `build_animation.py --preset character_walk` and validate with
   `validate_animation.py --preset character_walk`.
6. Inspect at native size and smoke-test the owning Godot scene before replacing
   a production asset.

Video output is anatomical and temporal reference material. It is not evidence
that pixel clusters, frame anchors, palette, collision footprint, or character
identity are production-ready.
