# LGD Art Generation Workflow

Status: proposed workflow, grounded in the repository state and this workstation
as of 2026-12-23. No game assets are changed by this document.

This is the working playbook for turning the LGD Art & Style Guide v0.3
research into repeatable asset generation. It deliberately separates three
things that are easy to blur together:

1. **Creative synthesis** — models, LoRAs, references, and prompts.
2. **Contract enforcement** — deterministic alpha, grid, palette, outline, and
   staging rules that every asset must pass.
3. **Engine handoff** — versioned PNGs, `.import` metadata, UID-safe Godot
   resources, and automated QA.

The short version: **generate one approved anchor per asset, derive everything
else from it, and pass every output through one deterministic contract before
it enters `assets/`.**

---

## 1. Ground truth on this machine

The research describes a v0.3 contract and a late-2026 model stack. Some of it
is already here; some of it is not. Do not pretend otherwise in commands or
manifests.

| Area | Research target | Actual today | Consequence |
| --- | --- | --- | --- |
| Style contract | 75-color palette / 15 ramps, 32x64 actors, binary alpha, 1 px outline | Pulled `assets/palette/master_palette.{json,png,gpl}` is locked (version 1, 2026-12-22, 15 lowercase ramps x 5 steps, 75 unique colors, ink `#2E2019`), alongside `docs/ART_STYLE_GUIDE.md` v0.3. Local `assets/style/v0.3/contract.json` pins classes/rules. Legacy `tools/sprite_pipeline/style_profile*.json` remain untracked compatibility helpers. | Use the locked palette + `contract.json` + guide. The §14 reference pack and 32x64 guides still do not exist. |
| Repo state (after second pull) | — | `main` == `origin/main` `2be9d34` (2026-12-23, Godot 4.8). Pull adds the style guide v0.3, locked palette, `docs/prompts/vera_walk_sheet_prompt.md`, a committed look-dev JPEG, and macOS MCP paths in `opencode.json`. The live game still ships 64x64 look-dev sheets under `assets/characters/generated_64x64/` (256x320, 4x5 cells, soft alpha) driven by `resources/animations/*_sprite_frames.tres`. | Never overwrite existing sheets. 64x64 sheets are current compatibility art, **not** v0.3 examples. Write new outputs to versioned folders (`generated_32x64_v1/`); migrate consumers only after review. |
| Primary ComfyUI | v0.49.0+ with Subgraphs, loops, native seamless tiling | `C:\ai-studio\ComfyUI_windows_portable\ComfyUI` is **0.49.0**. Custom nodes: `ComfyUI-RMBG`, `ComfyUI_IPAdapter_plus`. | Use this install as the primary lab. It is the one that can grow into the research architecture. |
| Secondary ComfyUI | — | `C:\Users\eugen\AI\LGD-SpriteLab\ComfyUI` is **0.29.0** (SDXL + Wan 2.1 VACE 1.3B). | Keep for the existing sprite pipeline and VACE motion-reference experiments only. Do not build the new contract there. |
| GPU | 8-24 GB tiers | RTX 4070, 12 GB VRAM. | Sweet spot for FLUX.2 Klein FP8, SDXL FP16, Qwen-Image Q4/FP8 with offload, Wan VACE low-VRAM. One heavy server at a time. |
| Installed models | FLUX 3 Image Klein, Qwen-Image-2512/Edit-2511, Z-Image, Solstice | `ai-studio`: SDXL 1.0, **FLUX.2 Klein 4B FP8**, Flux2 VAE, Qwen3 4B text encoder, IPAdapter Plus SDXL, ControlNet Union ProMax, pixel-art-xl LoRA, LCM LoRA, BiRefNet/RMBG stack. | Start with the installed commercial-safe stack. Add Qwen/Solstice/PixelOE only when the contract phase says which gap they close. |
| Deterministic postprocess | OKLab ramp-scoped quantize, 4-connected 1 px outline, six-band night preview | Palette-agnostic engine under `tools/art_contract/` (`contract.py`, `validate_lgd_art.py`) implements premultiplied downscale, binary alpha, ramp-scoped OKLab quantize (no dithering), 4-connected 1 px outline, 4x preview, six-band night preview, manifest, and the six-check validator; `palette-check` passes the locked 15 x 5 = 75 palette and 21 tests pass. | Use `tools/art_contract/` with `assets/style/v0.3/contract.json`; mirror into a ComfyUI Subgraph later. Legacy `tools/sprite_pipeline/` is compatibility only. |

**Rule:** the locked palette, guide, and `contract.json` now exist. The §14
reference pack and proportion guides do not; until they are added, keep
generated look-dev in a clearly labelled `experimental/` area rather than
treating a model sheet as an approved style reference.

**Post-pull reconciliation (2026-12-23):** `origin/main` was force-updated
(`fc7dc4b` -> `12b4bce`, no shared ancestor). The pulled tree is the current
game truth; it removed tracked legacy guides/review art and added 64x64
look-dev character sheets using the new `resources/animations/` SpriteFrames.
Local tracked edits from before the pull did **not** apply cleanly on top of the
new player/NPC animation code and are preserved only in the pre-pull backup
(`%TEMP%\opencode\LGD_pre_pull_20261223\local_tracked_changes.patch`, branch
`backup/pre-pull-20261223`). Local untracked docs, tools, review boards, and
the earlier 8-frame production sheets are restored in the worktree but are not
part of `origin/main`. The owner chose v0.3 (75-color, 32x64) as canonical;
the second pull below supplies the locked palette and guide, so the pulled
64x64 sheets remain existing game art rather than v0.3 contract examples.

**Second pull (2026-12-23):** `main` fast-forwarded `12b4bce` -> `2be9d34`.
The remote added the locked palette, `docs/ART_STYLE_GUIDE.md` v0.3, the Vera
walk prompt, one look-dev JPEG under `assets/characters/`, and changed
`opencode.json` to macOS absolute MCP paths. The restored untracked legacy
`docs/ART_STYLE_GUIDE.md` collided with the new tracked guide; it was verified
identical to the pre-pull backup, moved aside to
`%TEMP%\opencode\LGD_legacy_ART_STYLE_GUIDE_before_v0.3.md`, and is also still
in the pre-pull backup. `assets/style/v0.3/contract.json` is a new local
untracked contract built from the pulled guide; nothing was staged or
committed.

---

## 2. Workflow at a glance

```text
                 +------------------------------------------------------+
                 |  Stage 1: shared style inputs (locked, versioned)    |
                 |  master_palette.json/png  |  style LoRA  |  refs    |
                 |  32x64 proportion guides  |  approved anchors        |
                 +----------------------------+-------------------------+
                                              |
          +-------------------+---------------+------------------+
          |                   |               |                  |
   Track A: Characters   Track B: Ground   Track C: Props,    Track D: Sproutlands
   32x64, 4-dir sheets   tiles/autotiles   buildings, icons   UI repaint + 9-patch
          |                   |               |                  |
          +-------------------+---------------+------------------+
                                              |
                 +------------------------------------------------------+
                 |  Stage 3: LGD_PixelContract (deterministic)          |
                 |  cutout -> grid -> ramp-scoped OKLab -> 1 px outline |
                 |  -> outputs + six-band CanvasModulate QA preview     |
                 +----------------------------+-------------------------+
                                              |
                 +----------------------------+-------------------------+
                 |  source_masters/<asset>/   (pre-downscale + manifest)|
                 |  assets/<category>/generated_<WxH>_vN/*.png          |
                 |  batch README + validator report                     |
                 +------------------------------------------------------+
```

Every track is the same shape:

1. **Pick one anchor** and get it right at 1x and at game scale.
2. **Generate variants/angles/frames from the anchor** with reference
   conditioning or structural guides.
3. **Run the deterministic contract** and fix only what the contract cannot:
   eyes, hair locks, silhouettes, readable clusters.
4. **Validate and review** at native size, in the 1024x512 viewport, across all
   six time-of-day tints.
5. **Only then** copy into `assets/...` and update Godot consumers.

---

## 3. Phase 0 — lock the contract before generating anything

This is the highest-leverage phase and the one the research correctly puts
first. A validator against a formal spec is worth more than another checkpoint.

### 3.1 Choose the authoritative contract

Decide explicitly, with the project owner, one of:

- **A. v0.3 becomes the production contract** (75 colors / 15 ramps, 32x64
  actors, 32x32 tiles/icons, 4-row non-mirrored sheets). Recommended if the
  style guide v0.3 is approved. Keep the existing 64x64 assets until each
  replacement passes the contract.
- **B. Current style profile stays canonical for now**, and only the
  deterministic QA ideas from the research are adopted. In that case use
  `style_profile_storybook_v2.json` (19-color review palette, 64x64 Hana) or
  `style_profile.json`, and do not label outputs "v0.3".

Do not run both as "production". Experimental tracks must carry their
`style_profile` / contract version in every manifest.

**Decision (2026-12-23):** the owner chose **A** (v0.3 canonical), and the
second pull delivered the locked style guide v0.3 and palette. The 64x64
sheets stay as current compatibility art until replacements pass validation;
the first v0.3 slice targets Vera (code identifier Hana) at 32x64.

### 3.2 v0.3 palette and contract files

Files delivered by the pulled guide plus the local contract:

```text
assets/palette/master_palette.json    DONE (pulled, locked v1, 15 x 5 = 75)
assets/palette/master_palette.png     DONE (pulled swatch sheet)
assets/palette/master_palette.gpl     DONE (pulled GIMP/Aseprite list)
docs/ART_STYLE_GUIDE.md               DONE (pulled v0.3, D1-D6 locked)
assets/style/v0.3/contract.json       DONE (local, untracked; derived from guide)
assets/style/v0.3/references/         MISSING (§14 reference pack)
assets/style/v0.3/guides/             MISSING (32x64 proportion guides)
```

The `contract.json` pins:

- frame sizes per asset class and sheet layouts;
- allowed ramps per asset class (the ramp-scoped subset, not all 75 colors);
- outline color(s), 4-connected rule, and padding/baseline rules;
- six CanvasModulate values (`#FFE3C8`, `#FFF6E6`, `#FFFFFF`, `#FFD9A0`,
  `#C9A6C8`, `#6E7FA8`);
- crop/export naming and output directories.

The exact expected JSON schemas, CLI commands, and processing order are
documented in `tools/art_contract/README.md` (with machine-readable JSON
Schemas under `tools/art_contract/schema/`). The tool verifies the locked
15 x 5 unique palette, palette lock version `1`, lock date `2026-12-22`, and
ink `#2E2019`, and never hard-codes palette hex values. Initial classes:
`character_vera`, `character_glider`, `character_rat`, `character_father`,
`ui_icon`, `ground_tile`. `character_vera` allows `skin`, `hair`, `parchment`,
`ink` plus optional `berry` / `meadow` accents per the pulled Vera walk prompt.

### 3.3 Build the §14 reference pack

Minimum contents, generated or picked from approved art only:

- `master_palette.png` swatch sheet;
- one approved 32x64 front anchor for the player character (Vera/Hana), one for
  Glider, one compact 32x32 Rat;
- environment board for Home Meadow and Shade Grove;
- a repainted Sproutlands UI sample (normal button/slot/panel);
- reusable proportion guides: 32x64 humanoid, squirrel, rat, 32x32 icon, 9-patch
  8 px margins.

Never include Little Witch in the Woods sprites or any other third-party game
art in training data, reference packs, or LoRA datasets.

### 3.4 License and provenance register

Create `docs/MODEL_LICENSES.md` (or keep this in the contract README) listing
for each checkpoint, LoRA, and postprocess model: name, source URL, revision,
hash, license, commercial constraints, and date checked.

Reject from the commercial path unless the owner accepts the risk in writing:

- Qwen-Image 2.1 (non-commercial research license);
- MiniMax H3 (territorial restrictions);
- FLUX.1/2 `[dev]` and FLUX.1 Kontext `[dev]` (non-commercial restrictions);
- BRIA RMBG-2.0 / 3.0 (CC BY-NC 4.0) and rembg defaults that use them;
- Illustrious v0.1 (copyleft Fair AI terms);
- Pixal3D until its conflicting license terms are resolved.

The installed `FLUX.2 Klein 4B` is the Klein/Apache-2.0 line, not a `[dev]`
checkpoint; still record its exact license file and revision in the register.

### 3.5 Exit criteria for Phase 0

- [x] `contract.json` and `master_palette.json` exist and parse
      (`palette-check` reports 15 ramps / 5 steps / 75 unique colors).
- [ ] A validator run over the §14 reference pack reports zero
      palette/alpha/grid errors (reference pack still absent; legacy 64x64
      sheets are expected to fail palette, alpha, and 32x64 size checks).
- [ ] Model licenses are recorded.
- [ ] The test command below runs from a clean checkout. *(21 contract tests
      pass in the current worktree.)*

---

## 4. Model and tool stack for this workstation

### 4.1 Primary lab: `C:\ai-studio` ComfyUI 0.49.0

Start it (one server at a time; do not also run the 0.29 lab on the same GPU):

```powershell
cd C:\ai-studio\ComfyUI_windows_portable
.\run_nvidia_gpu.bat
```

Model files live in `C:\ai-studio\models\...`; verify them with:

```powershell
& "C:\ai-studio\ComfyUI_windows_portable\python_embeded\python.exe" C:\ai-studio\scripts\verify-models.py
```

Use this stack first:

| Job | Use now | Why |
| --- | --- | --- |
| Multi-reference character / concept generation | FLUX.2 Klein 4B FP8 + Qwen3 text encoder | Best installed general generator; fits 12 GB; check multi-ref node names in 0.49.0 |
| Style-isolated SDXL generation | SDXL 1.0 + `pixel-art-xl` LoRA + IPAdapter Plus + ControlNet Union ProMax | Installed, commercially permissive, good for controlled drafts and anchor variants |
| Cutout | ComfyUI-RMBG with BiRefNet-general (verify the loaded model's license first) | Native alpha without BRIA NC weights |
| 9-patch, UI, deterministic work | Pixelorama + the contract CLI | No model can guarantee exact margins/alpha |

### 4.2 Extensions to add (pinned, minimal)

Only add what a track actually needs, pinned to a reviewed commit, into
`C:\ai-studio\ComfyUI_windows_portable\ComfyUI\custom_nodes`:

1. `comfyui-pixel-art-nodes` (Apache-2.0) — Solstice 62M/80M, palette node,
   atlas, 9-patch, optional autotile sampler.
2. PixelOE (official GitHub repo, Apache-2.0) — contrast-aware downscaling for
   smooth illustration -> pixel art.
3. `ComfyUI-Krea2-Pixel-Art-Refiner` or `ComfyUI-ProperPixelArt` — grid
   collapse/recovery for pseudo-pixel output.
4. `comfyui_controlnet_aux` (only if the installed ControlNet route needs
   depth/canny/pose preprocessors).

Skip mega-packs. Re-verify nodes after every ComfyUI update.

### 4.3 Models to add later only when a track needs them

- **Qwen-Image-2512 / Qwen-Image-Edit-2511 (Apache-2.0)** — pure Apache
  multi-angle / illustration editing. On 12 GB run Q4_K_M/FP8 with offload or
  accept slower generation. Requires the pad-to-preset -> edit -> crop wrapper.
- **Solstice 62M (Apache-2.0)** — native 32x32 icons, crops, tiles, decals, and
  9-patch. Ideal first addition for the 32x32 tracks; trains a LoRA on 4 GB.
- **Wan 2.2 14B or LTX-2.5** — only for looping motion reference on
  Glider's tail or tool swings; do not add before a static anchor pipeline
  works. The installed Wan 2.1 VACE 1.3B covers early motion experiments.

The research's "FLUX 3 Image Klein" checkpoint is not installed here; use
FLUX.2 Klein 4B until a verified commercial-safe FLUX 3 build exists on the
machine.

### 4.4 Train one LGD style LoRA, then stop

- Dataset: 20-35 original, hand-cleaned images covering characters, props, and
  environments — not 20 near-identical poses. Never third-party game sprites.
- Upscale training images with **nearest-neighbor exact 8x/16x** integer
  multiples; keep aspect-ratio bucketing.
- Captions start with a unique trigger token (`lgd_storybook,`) and describe
  only what varies: subject, action, direction, outfit, props, backdrop. Never
  caption the locked style ("pixel art", "1 px outline", "warm light").
- Train on the undistilled Base weights (FLUX.2 Klein Base / Z-Image Base /
  Qwen-Image-2512 / SDXL 1.0), then run the LoRA on the fast distilled weights.
- Rank/dim 16-32 for a small dataset; save often; judge samples, not loss.
- Use `dim 16` for the first pass. Strength 0.6-0.85 for generation.
- Ostris AI Toolkit, OneTrainer, or Musubi Tuner; start with one environment
  and record every hyperparameter in the batch README.

This is Phase 1 work, after the contract and reference pack exist — a LoRA
trained on an inconsistent style locks in the inconsistency.

---

## 5. The shared deterministic contract (`LGD_PixelContract`)

Implement this once and call it from every track. Start as a Python CLI in the
repo (`tools/art_contract/contract.py` is the suggested home) because it is
unit-testable, runs in CI, and does not depend on a node release. Once it is
stable, wrap the same stages into a ComfyUI Subgraph (`LGD_PixelContract_v1`)
for in-canvas previews. Both must share the same `contract.json`.

**Do not** make the mistake of only prompting for pixel art. The contract
takes any draft raster and produces the native asset deterministically.

### Stage 1 — cutout and binary alpha

- Prefer native RGBA (AlphaAnything on Qwen / Solstice 32x32) when available.
- Otherwise generate on a solid key chosen to stay clear of the palette:
  `#FF00FF` magenta for plants/stone/water/metal; `#0000FF` blue for plum hair
  and berry assets. Do not key on pure white (eats cream `#FFF8E7` and bright
  metal) or hardcode green (too close to Meadow[0]).
- Use edge-connected background removal only; verify enclosed holes against
  the outer backdrop RGB within tolerance 10/255 so eyes and cream interiors
  stay intact.
- Finish with alpha threshold 0.5 and defringe. Every pixel alpha must be 0 or
  255.

### Stage 2 — grid recovery and downscale

Choose by what the upstream model actually emitted:

| Draft type | Use |
| --- | --- |
| Block-aligned pseudo-pixel art (pixel LoRA at exact 16x/32x canvas) | Pixel Grid Collapse (modal RGB per logical cell, OKLab center tie-break) |
| Slightly drifted pseudo-pixel pitch | ProperPixelArt / spritefusion-pixel-snapper / Unfake-Pixels |
| Smooth storybook illustration | PixelOE contrast-aware downscale, keeping `upscale=False` |

Generate at exact multiples of the native canvas (32x64 -> 512x1024 or
1024x2048; 32x32 -> 512x512 or 1024x1024; 64x64 -> 1024x1024; wide 128x96 ->
2048x1536). Never ask for arbitrary "sprite sheet" sizes and then stretch.

### Stage 3 — ramp-scoped OKLab quantization

Never snap an asset to all 75 colors. Use the asset-class ramp subset from
`contract.json` (15-25 colors max), nearest in OKLab, no dithering. The
research's known cross-ramp collisions (`Plum[3]` vs `Hair[1]` at 0.0102;
`Parchment[1]` vs `Skin[0]` at 0.0239) are exactly why full-palette snapping
speckles.

Encoded in `assets/style/v0.3/contract.json` on 2026-12-23 (ramp names are
lowercase as in the locked palette; `character_vera` / `character_glider` /
`character_rat` / `character_father` are the initial character classes):

| Asset | Allowed ramps | Night-mode guardrail |
| --- | --- | --- |
| Player character (Vera/Hana) | `skin`, `hair`, `parchment`, `ink` (+ optional `berry`, `meadow` tiny accents) | Keep `hair[0]` highlight band; `forest[3]` would make hair unreadable at night |
| Glider | `russet`, `parchment`, `gold`, `wood`, `ink` | Keep cream belly and `russet[0]` upper-left fur |
| Rat | `rat`, `wood`, `metal`, `ink` | Give `metal[0..1]` specular so Rat reads on `stone[2]` paths |
| Father (later) | `wood`, `russet`, `parchment`, `skin`, `ink` | Separate coat/leather by value; `ink[3..4]` only for outlines/anchor shadows |
| Processor | `metal`, `ink`, `gold` only | No Wood/Meadow/Stone; `metal[1]` keeps strong contrast against `forest[2]` |
| Home Meadow / crops | `meadow`, `forest`, `parchment`, `gold`, `berry`, `wood`, `ink` | Ground stays in muted `meadow[1..3]`; keep bright accents for harvestables |
| Wetstone Creek / Shade Grove | `water`, `stone`, `forest`, `plum`, `meadow[3..4]`, `ink` | Avoid `ink[3]` directly beside `forest[4]` without a mid-value rim |
| Sproutlands UI | `parchment`, `wood`, `ink`, `gold`, `meadow` | No Berry red; UI lives in its own CanvasLayer |

Processor, crop, and region-specific classes still need to be added to
`contract.json` as those tracks are approved. `ground_tile` is currently the
only no-outline class.

### Stage 4 — deterministic 4-connected 1 px outline

- Extract the binary alpha mask `M` at native resolution.
- Dilate with a **4-connected cross kernel** (ComfyUI GrowMask
  `expand=1, tapered_corners=True`; square/8-connected kernels add ~48
  redundant corner pixels around a 24 px head).
- Ring = dilated mask minus `M`.
- Fill ring with Ink[3] `#2E2019`; optionally material-tinted darkest steps for
  foliage/stone/metal, falling back to `#2E2019`.
- Composite the quantized interior over the ring.
- Character canvas: feet interior at y=62, outline at y=63, 1 px bottom margin.
- 32x32 icon: max 28x28 content (26x26 interior + 1 px outline), centered with
  2 px transparent padding.
- Ground tiles: bypass the outer outline stage entirely.

### Stage 5 — outputs, provenance, and QA preview

Every asset run writes:

```text
source_masters/<asset>/master.png        pre-downscale draft + workflow.json
source_masters/<asset>/manifest.json     model, revision, LoRA, refs, seed, steps, contract version
assets/<category>/generated_<WxH>_vN/<name>.png
assets/<category>/generated_<WxH>_vN/<name>_preview4x.png   nearest-neighbor 4x
assets/<category>/generated_<WxH>_vN/<name>_nightbands.png  six CanvasModulate bands
assets/<category>/generated_<WxH>_vN/README.md             batch provenance
```

The night preview multiplies the 4x preview by the six hex tints over a Home
Meadow and Shade Grove swatch so failures are visible before Godot.

### Validator checks (`tools/art_contract/validate_lgd_art.py`)

Fail the commit if any generated PNG under `assets/**/generated_*/`:

1. contains an opaque color outside `master_palette.json` or pure
   `#000000`/`#FFFFFF`;
2. has any alpha value other than 0 or 255;
3. has the wrong canvas size (tiles/icons 32x32, character frames 32x64,
   action sheets 128x256, etc.), or an icon with opaque pixels in the outer
   2 px ring;
4. fails the foot-baseline lock: the lowest opaque row in a character cell is
   more than 1 px away from y=63 (trailing unused cells on a 4x4 sheet may be
   transparent; a gap before a later used frame fails);
5. has a left row and horizontally flipped right row that are >95% identical
   across paired non-empty frames (mirroring audit);
6. is missing a batch README/provenance manifest or the six-band preview.

Warnings do not fail the build; they are listed in the report for review.

---

## 6. The four asset tracks

### Track A — Characters and 4x4 action sheets (32x64, non-mirrored)

**A1. Master proportion guide.** Draw one reusable 32x64 guide in Pixelorama:
54 px tall (y=9..62), 22-24 px oversized rounded head, eye line 12-14 px below
crown, ~16 px bell torso, 14-16 px short legs, feet planted bottom-center.
Upscale 16x nearest-neighbor (512x1024) for depth/Canny/reference use. Make a
chunky squirrel guide for Glider and a compact 32x32 rat guide.

**A2. Front ("down") anchor.** Generate at 512x1024 (or 1024x2048) with the
LGD style LoRA + proportion guide + §14 refs. Use prose for FLUX/Qwen/Z-Image
(concrete geometry, low wide eyes, cream glint, rounded hair locks, mitten
hands, warm upper-left light, flat 3-band shading, solid magenta or blue
backdrop); use Danbooru-style tags + full negative for SDXL/Illustrious.

Run the winner through the contract, then spend 10-15 minutes in Pixelorama
fixing 2-3 px eyes, bangs, and the bell silhouette at 1x. This approved 32x64
PNG is the source of truth for every other angle and frame.

**A3. Non-mirrored four-direction turnaround.** Never horizontally flip the
left view into the right view (warm key light stays upper-left on both; hair,
bags, and held tools must be correct).

- FLUX route: one 2048x1024 canvas with four 512x1024 columns via bounding
  boxes (front, left, right, back), front anchor as reference, upsampler
  bypassed when using box tables; describe lit face vs. lit back.
- Pure Apache route: Qwen-Image-Edit-2511 at 20 steps, no 4-step Lightning
  LoRA; feed the 512x1024 anchor sequentially for left, right, up inside the
  pad-to-preset -> edit -> exact-crop wrapper.
- Installed fallback: SDXL/FLUX.2 with the anchor as reference or IPAdapter;
  generate each direction separately with the same seed family and compare
  height/head/hem against the front anchor.

**A4. Idle and walk frames.** Draw/sketch four 32x64 pose frames per direction
(contact A -> pass A -> contact B -> pass B) and run Keyframe-Guided Editing
with `[approved direction anchor + pose frame]` references. For 2-4 frame
breathing idles, hand-shifting head/shoulders 1 px and trailing hair/hem 1 px
in Pixelorama is usually faster and cleaner than inference.

Use video-to-sprite only for fluid secondary motion (Glider's tail, tool
swings): pad the anchor to 80% height with 12-16% margins, use first and last
frame conditioning (Wan 2.2 / LTX-2.5, or existing Wan 2.1 VACE as a motion
reference), extract evenly spaced frames omitting the duplicate final frame,
register each frame at a constant bottom-center anchor, run the contract on the
whole batch, then pack rows down/left/right/up into
`<name>_<action>_sheet_32x64.png` at 128x256. The existing
`build_animation.py` / `validate_animation.py` remain useful for current
64x64 presets; add 32x64 presets to the contract rather than hand-editing
ratios into assets.

**A5. Review.** Inspect at 1x and 4x, then in the 1024x512 viewport under all
six tints. Only then update the consuming Godot `.tres` using the
UID-preserving migration script.

### Track B — Seamless ground tiles and autotiles (32x32)

- Prompt strictly for a flat orthographic top-down seamless surface, uniform
  warm daylight, no centered focal object, no vignette, no border shading.
- On ComfyUI 0.49.0 use native Seamless Tiling nodes (model/patch
  `tile_x=True, tile_y=True` and VAE seamless tiling) where the checkpoint is
  on the supported DiT list; on older builds or unsupported models use
  latent-rolling/circular VAE tiling. There is no point enabling seamless
  nodes on unsupported models — they can silently do nothing.
- Generate 512x512 (16x) or 1024x1024 (32x), run the contract with the outer
  outline stage bypassed and the active region's ramp subset, and check the
  seam with a 50% X/Y offset 2x2 preview. Wrap in a loop (seed) for 2-4
  variants per biome.
- Never ask a diffusion model for a 47-tile blob sheet. Use Tileset Forge
  (5 hand-painted base tiles -> 47-tile/16-tile PNG + Godot `.tres`), the
  Solstice Pixel Art Tileset Sampler for native 32x32 transitions, or
  Rasterloom Autotiler Lite for peering-bit assignment.

Regions: Home Meadow, Wetstone Creek, Shade Grove, Windward Rise, Quiet Ruin.
Keep ground colors in muted mid-steps so props and characters separate.

### Track C — Props, buildings, crops, VFX, 32x32 icons, Processor

- **Icons/crops/decals/VFX:** native 32x32 with Solstice 62M/80M when
  installed; otherwise 512x512 draft -> contract -> hand polish. Use a plain
  `.txt` item list in a list loop for batches. Enforce functional silhouettes
  (round = organic, square = built/storage, jagged = wild). Keep VFX to short
  3-6 frame horizontal strips of chunky clusters, never screen-filling noise.
- **Buildings:** 64x64 -> 1024x1024, 96x96 -> 1536x1536, 128x96 -> 2048x1536
  (exact 16x), top-down 3/4 with front facade and sloped roof, rounded corners,
  one focal detail, quiet fill. All go through the same 1 px outline contract.
  Keep contact shadows aligned to the base grid pivot for Y-sorting.
- **Processor:** quantize strictly to `{Metal, Ink, Gold}`; stamp the 3 px
  beaver-tooth maker's mark deterministically as an overlay (not via prompt)
  across casing, field notes, and salvage clues. Block Wood/Meadow/Stone.

### Track D — Sproutlands UI repaint and 9-patch states

1. Keep the licensed Sproutlands art as the geometry source; do not train the
   style LoRA on it.
2. Upscale each placeholder 16x nearest-neighbor so existing 8 px 9-patch
   margins land on 128 px boundaries.
3. Repaint `button_normal`, `slot_normal`, `panel`, `dialogue_box`,
   `portrait_border` with the LoRA + depth/Canny guides (Z-Image Turbo Fun
   ControlNet Union, FLUX, or Qwen-Edit-2511 denoise 0.45-0.65) using: flat
   orthographic handmade storybook parchment panel, tidy rounded warm wood
   trim, subtle stitched corners, warm upper-left bevel highlight, quiet flat
   center fill, zero text, zero drop shadow.
4. Quantize only to `{Parchment, Wood, Ink, Gold, Meadow}` (no Berry), uniform
   1 px `#2E2019` outline, verify font readability with `friendlyscribbles.ttf`
   and `pixelFont-7-8x14-sproutLands.ttf`.
5. Stress-test the 9-patch with left/top/right/bottom = 8 at 96x32, 256x160,
   and 400x96 preview sizes. Corners must copy 1:1; edges/center stretch with
   nearest sampling; if the center bands, flatten it before saving.
6. Generate only the normal state with AI. Derive hover/pressed/disabled/focus
   deterministically: hover = Gold[1..2] upper-left bevel; pressed = interior
   shifted 1 px down, upper bevel darkened to Wood[3], bottom trim trimmed
   1 px; disabled = remap Wood/Parchment to Stone/Rat; focus = 1 px Gold[2]
   or Meadow[1] inner ring.
7. Keep UI in its own `CanvasLayer` (and unshaded floating world text) so
   Night CanvasModulate never dims the UI.

---

## 7. Godot 4.7 handoff

- Project setting `default_texture_filter=0` (Nearest) covers textures, but
  still verify each committed `.png.import`:
  `compress/mode=0` (Lossless), `mipmaps/generate=false`,
  `process/fix_alpha_border=true`, `detect_3d/compress_to=0`. Never hand-edit
  `.godot/`.
- Commit `.import` and `.uid` sidecars with every new PNG or script.
- Migrate legacy `SpriteFrames` `.tres` files with a script that **preserves the
  existing `uid="uid://..."` header**, rewrites `[ext_resource]` paths to the
  new PNG, and rebuilds `SubResource("AtlasTexture_...")` slices at
  `Rect2(col * W, row * H, W, H)`. Never delete and recreate the `.tres` (new
  UIDs break scene links). Re-open Godot once afterward to refresh its UID cache.
  Existing uncommitted migration work must be inspected first and preserved.
- Run after changing scenes/resources/scripts:

```powershell
cd C:\Coding\LGD
godot --headless --path . --import --no-header
godot --headless --path . --quit-after 120 --no-header
godot --headless --path . --scene res://scenes/world/world.tscn --quit-after 120 --no-header
```

Read the logs and fail on `ERROR`, `SCRIPT ERROR`, parse errors, missing
resources, or failed assertions even when exit status is 0.

---

## 8. Phased rollout

### Phase 0 — contract and guardrails (start now)
- [x] Confirm whether v0.3 (75-color, 32x64) is canonical or current profile
      stays canonical. *(v0.3 chosen 2026-12-23; re-check against pulled 64x64 sheets.)*
- [x] `assets/palette/master_palette.json/.png/.gpl` and
      `docs/ART_STYLE_GUIDE.md` v0.3 pulled and locked.
- [x] Local `assets/style/v0.3/contract.json` derives classes and rules from the
      locked guide; `palette-check` passes 15 / 5 / 75 and the contract loads.
- [ ] Build `assets/style/v0.3/references/` (§14 reference pack) and
      `assets/style/v0.3/guides/` (32x64 proportion guides; still absent).
- [x] Implement the contract CLI stages and `validate_lgd_art.py`; synthetic
      fixtures and locked palette/contract tests pass (21 tests).
- [ ] Validate an approved reference asset (pending the reference pack).
- [ ] Decide model install queue (likely `comfyui-pixel-art-nodes` + Solstice +
      PixelOE first).

### Phase 1 — one playable anchor and LoRA prep
- [x] Pick one character (Hana/player first) and one prop (Processor or
      MushroomHome) as vertical slices. *(Hana front + walk chosen; prop pending.)*
- [ ] Produce a 32x64 front anchor + 32x32 prop that pass the validator.
- [ ] Assemble 20-35 cleaned originals (characters, props, environments),
      16x nearest-neighbor, caption subjects only, train `LGD Style LoRA v1`
      at dim 16 on Base weights.

### Phase 2 — character sheets
- [ ] Non-mirrored four-direction turnarounds for Hana, Glider, Rat.
- [ ] Idle + walk 128x256 sheets (4 rows x 4 frames), contract pass, visible
      before/after night-band review.
- [ ] UID-preserving `.tres` migration for one character; smoke-test all scenes.

### Phase 3 — Sproutlands UI
- [ ] Repaint normal states for the five key widgets; verify 9-patch margins.
- [ ] Deterministically derive hover/pressed/disabled/focus; confirm CanvasLayer
      isolation in Godot.

### Phase 4 — world content
- [ ] Five region ground tiles + seam checks; compile autotiles.
- [ ] Batch 32x32 icons/crops/VFX in Solstice; Processor with beaver-tooth mark.
- [ ] Buildings at exact 16x canvases; Y-sort contact footprints verified.

### Phase 5 — motion (only after static tracks are boringly reliable)
- [ ] Glider tail / tool-swing loops via video-to-sprite reference frames,
      contract pass, and atlas packing.

---

## 9. Command and path reference

```powershell
# Primary ComfyUI lab (0.49.0)
C:\ai-studio\ComfyUI_windows_portable\run_nvidia_gpu.bat
# Model files
C:\ai-studio\models\{checkpoints,diffusion_models,text_encoders,vae,controlnet,clip_vision,ipadapter,loras}
# Outputs / inputs
C:\ai-studio\output\LGD\     C:\ai-studio\input\

# Legacy sprite lab (0.29.0, SDXL + Wan VACE) — existing docs/scripts
$env:LGD_SPRITE_LAB = "C:\Users\eugen\AI\LGD-SpriteLab"
.\tools\sprite_pipeline\start_comfyui.ps1          # old SDXL workflows only

# Current deterministic helpers (today's 64x64/34-color pipeline)
& "$env:LGD_SPRITE_LAB\ComfyUI\.venv\Scripts\python.exe" .\tools\sprite_pipeline\validate_sprite.py `
  .\art_review\...\candidate.png --role world_object
& "$env:LGD_SPRITE_LAB\ComfyUI\.venv\Scripts\python.exe" .\tools\sprite_pipeline\validate_animation.py `
  .\art_review\...\sheet.png --preset character_walk_8

# New v0.3 contract engine (palette-agnostic; needs real palette/contract JSON)
python .\tools\art_contract\contract.py palette-check --palette .\assets\palette\master_palette.json --expect-ramps 15 --expect-steps 5 --expect-colors 75
python .\tools\art_contract\contract.py process input.png out.png --contract .\assets\style\v0.3\contract.json --asset-class character --preview out_preview4x.png --nightbands out_nightbands.png
python .\tools\art_contract\validate_lgd_art.py out.png --contract .\assets\style\v0.3\contract.json --asset-class character
python -m unittest discover -s tools\art_contract\tests -v

# Existing pipeline guides
docs\ART_STYLE_GUIDE.md
docs\LOCAL_SPRITE_PIPELINE.md
docs\COZY_PIXEL_WORKFLOW.md
docs\VIDEO_MOTION_REFERENCE_WORKFLOW.md
```

Known repo docs are written for the older 64x64/34-color contract. Treat them
as the legacy/current-state reference until v0.3 tooling replaces them. After
the 2026-12-23 pull, these legacy docs plus `tools/sprite_pipeline/`,
`art_review/`, and the earlier 8-frame Hana/Glider/helper sheets exist only as
restored untracked working-tree files (backup copy in
`%TEMP%\opencode\LGD_pre_pull_20261223`); `origin/main` no longer tracks them.

---

## 10. Open decisions (need the project owner)

1. **Contract version:** is the 75-color/15-ramp/32x64 v0.3 guide approved and
   available to transcribe, or do we keep the current 34-color profile and
   adapt the research as a future migration?
2. **First vertical slice:** which asset should prove the pipeline end to end —
   Hana 32x64 front + idle/walk, Glider, or the Processor prop?
3. **Model install queue:** pure Apache-2.0 path (Qwen-Image-2512/Edit-2511 +
   Solstice + Z-Image) versus fastest local route with installed FLUX.2 Klein +
   SDXL, or hybrid.
4. **Master storage:** should high-resolution `source_masters/` be committed
   (possibly Git LFS) or kept outside the repo with only manifests committed?

Until decision 1 is made, the safe move is to approve the architecture, build
the contract tooling and validator against a supplied palette file, and keep
AI generations in `source_masters/` / `experimental/` — never directly in
`assets/`.
