---
title: "LGD — Art & Style Guide (Cozy Pastel Pixel Art, Hybrid Outlines & Chibi Craft)"
project: LGD
status: decisions-locked
version: "0.4"
date: 2026-12-22
updated: 2026-12-30
baseline_commit: "f61f8ee"
inspired_by: "Little Witch in the Woods (cozy storybook warmth & chibi character grammar)"
palette:
  - assets/palette/master_palette.png
  - assets/palette/master_palette.json
  - assets/palette/master_palette.gpl
contract:
  - assets/style/v0.3/contract.json
companion_docs:
  - docs/GDD.md
  - tools/art_contract/README.md
engine: "Godot 4.8 (GL Compatibility, GDScript)"
---

# LGD — Art & Style Guide (v0.4)

> [!NOTE] What this is
> The single machine-checkable and artist-actionable style contract for **sprites, tiles, animations, UI, and AI-assisted art** in LGD. Every qualitative aesthetic goal translates into a binary Yes/No numeric rule checked by `tools/art_contract/validate_lgd_art.py` and human 1× PR review.
>
> **What changed in v0.4 (2026-12-30):**
> - Synced palette tables and WCAG 2.2 contrast ratios to **Master Palette v2** (`assets/palette/master_palette.json`, locked `2026-12-25`, outline `#4A372E` / deep anchor `#3A2B24`).
> - Replaced qualitative saturation advice with the **Four-Tier OKLab Lightness & Chroma Hierarchy** (§5.3) and **Three-Tier Hybrid Outline System** (§6.1).
> - Added **Pixel-Craft Hygiene Laws** (§6.2), locked **48 px / 44 px Chibi Vertical Pixel Budgets** (§7.1), **uneven millisecond animation tables + Godot `AnimationPlayer` hold-truncation policy** (§10), **15-tile Dual-Grid & `TileSetAtlasSource` extrusion math** (§8), **WCAG 2.2 UI contrast tokens** (§12), **5-Stage Hybrid AI-to-Aseprite Pipeline SOP** (§14), **Top 10 Mistakes**, **Pass/Fail Rubrics** (§16), and **Validation Experiments** (§17).

> [!IMPORTANT] Locked in one breath
> **32×32 world grid · 32×64 character canvas (48 px standing chibi, feet at `y = 60` + 3 px shadow zone) · 4 unmirrored directions on actors · Master Palette v2 (`assets/palette/master_palette.json`, 15×5 = 75 colors, zero `#000000`/`#FFFFFF`) · Three-tier hybrid outlines (outline-less ground, material-colored props/foliage, 1 px dark ink + upper-left directional sel-out on actors) · Four-tier OKLab value/chroma separation · Uneven ms holds via `AnimationPlayer` · WCAG 2.2 gated storybook UI · Dither-free OKLab quantization + 4-neighbor despeckle + manual Aseprite polish.**

---

# Part I: Locked Machine-Checkable Specifications

## 1. Visual North Star & Design Tests

**In one line:** *a warm, handwritten storybook diorama — a small pastel world that looks quietly cared for, never washed out and never wild.*

Pastel pixel art collapses into visual mush when every surface shares the same high-lightness band. LGD stays soft and airy *without* washing out by compressing walkable ground into calm upper-midtones, shifting every ramp warm-cream in light and cool-plum/teal in shadow, and reserving dark chromatic ink and peak chroma strictly for actors and interactive focal points.

| # | Pillar | Visual Rule | 1× Design Test |
|---|---|---|---|
| **A1** | Cozy storybook | Chibi proportions (2–2.5 heads tall, big rounded head, low-set eyes, compact torso, stubby limbs, mitten hands), rounded silhouettes, warm pastel neutrals | Does it read as a soft, toy-like storybook character at 1×? |
| **A2** | Hand-made, quietly maintained | Tidy 32 px grid alignment, crisp cluster edges, small signs of care (oiled Processor, swept path) | Can you tell someone tends this place? |
| **A3** | Readable at living-room distance | Four-tier OKLab value/chroma hierarchy; strong silhouettes over texture noise | In perceptual grayscale at 1×, do you know what it is in 0.5 s? |
| **A4** | Constant warm upper-left light | Baked 10:30 o'clock warm key light; cool plum/teal shade; regional mood via palette ramps rather than muddy screen tints | Does every material respond to the same sun without graying out? |
| **A5** | Nothing is decorative | Oddities (grid, 3 px beaver-tooth notch, clean Processor) are deliberate diegetic clues, not noise | If it looks special, why is it special? |

---

## 2. Reference & Borrowing Rules

**Primary touchstone:** *Little Witch in the Woods* — borrow its **warmth, hand-dressed density, and chibi character grammar**, never its sprites.

| Borrow | Do not copy |
|---|---|
| Warm muted pastel palette with cream/olive/plum/berry accents | Specific characters, hats, creatures, or icons |
| **Chibi character grammar:** oversized rounded head (40–45% of standing height), big low-set eyes, compact torso, short stubby limbs, 3×3–3×4 mitten hands, chunky rounded hair masses, slightly oversized handheld props (§7.1) | Ellie's witch hat, hairstyle, outfit, face design, or any specific *Little Witch in the Woods* character, creature, or costume |
| Dense, hand-dressed environments that keep walkable floors calm | Exact tile art, UI frames, logos, fonts, or layouts |
| Gentle, slow ambient particle life (leaves, motes, fireflies) | Specific VFX sprites or 1:1 lighting setups |

**Secondary tonal references:** *Stardew Valley* (tile/actor separation), *Fields of Mistria* (luminous pastel focal pop), *Unpacking* (warm local contrast), *A Short Hike* (noise suppression).
**Avoid:** glossy mobile gradients, neon saturation, grimdark desaturation, 3D-like pillow shading, realistic 7–8-head anatomy.

---

## 3. Canvas, Grid & Godot Engine Contract

| Subject | Bound | Notes |
|---|---|---|
| World / ground tile | **32×32 px** | Everything snaps to this grid (GDD §3.7) |
| Characters (Vera, Glider, Father, human NPCs) | **32×64 px** | Untrimmed cells, bottom-center anchor; 48 px standing budget (44 px compact) |
| Small critters / helpers (Rat, woodland fauna) | **32×32 px** (or 32×64 if upright) | Exact 1:1 texel density everywhere |
| Buildings / tall props | Multiples of 32 px | Single sprite or modular pieces; grid-aligned footprint |
| Item & UI icons | **32×32 px** | 2 px transparent outer padding (max 28×28 content), 1 px exterior ink |

| Engine Topic | Locked Rule | Status |
|---|---|---|
| Reference viewport | `1024×512` (`window 1152×648`, `canvas_items` + `expand`). **Viewport scaling alert:** `1024×512` (2:1) fits 1080p at only **1× integer scale (25.3% screen area)** and 1.875× fractional. Evaluate pivoting to **`960×540`** (2× on 1080p, 4× on 4K, 100% fill) or **`640×360`** (3×/4×/6×) in Experiment 2 (§17). | [AS BUILT] / Review |
| Texture filter | `Nearest` (`default_texture_filter = 0`); never override per sprite | [AS BUILT] |
| Pixel snap | `snap_2d_transforms_to_pixel` + `snap_2d_vertices_to_pixel` ON | [AS BUILT] |
| Alpha | Strictly **binary alpha** (`0` or `255`) on all sprites, decals, and UI icons; zero semi-transparent anti-aliased fringes | Locked |
| Sheet format | PNG, lossless, sRGB, no mipmaps, flush zero-gutter cells | Locked |
| Character sheets | 32×64 cells; **4 columns × 4 rows** (or 6 columns for 6-frame walks/tools); rows = `down / left / right / up` | Locked |
| TileMap atlas extrusion | Extrude every 32×32 tile by `E = 2 px` with `P = 2 px` padding → `TileSetAtlasSource` `Texture Region Size = (32, 32)`, `Margin = (2, 2)`, **`Separation = (6, 6)`** (`2E + P`) | Locked |
| Font import flags | Set per `.ttf`/`.otf` in Import Dock (not only Project Settings): `Antialiasing = None`, `Hinting = None`, `Subpixel Positioning = Disabled`, `Generate Mipmaps = Off`, `MSDF = Off` | [AS BUILT] / Locked |
| Animation playback | Use **`AnimationPlayer` with discrete `Sprite2D:frame` tracks** (or equal-duration duplicated frames) for any uneven hold timing — `AnimatedSprite2D` truncates uneven holds at 60 FPS in Godot 4.7+ (§10.2) | Locked |
| Runtime transforms | Never tween `scale` or arbitrary `rotation` on pixel art; draw squash/stretch and tilts in whole pixels | Locked |

---

## 4. Explicit Do-Not-Do List (Hard CI & PR Rejections)

1. **No pure `#000000` or pure `#FFFFFF`** anywhere in sprites, tiles, or UI.
2. **No dark universal ink outlines on Tier 1 walkable ground tiles** (grass, dirt, paths, floor planks).
3. **No horizontal mirroring of left/right character rows** under fixed upper-left lighting.
4. **No partial alpha (`0 < a < 255`) or outer-edge anti-aliasing** on sprites or decals.
5. **No dithering** (Floyd–Steinberg, Atkinson, Bayer) on characters, skin, hair, or UI fills.
6. **No > 16 colors (or > 4 ramps)** on a single character sprite.
7. **No uneven frame holds in `AnimatedSprite2D`** without equal-duration frame duplication.
8. **No cream text over mid honey-wood** (`wood:0`–`wood:2`) without a deep backing (`wood:4`) or 1 px dark ink text outline; **no UI body text below 4.5:1 WCAG 2.2 AA contrast**.
9. **No smears on anticipation or recovery frames** of tool animations.

---

## 5. Master Palette v2 & Four-Tier Value/Chroma Hierarchy

### 5.1 Structure (Locked — Palette v2, 2026-12-25)
- **Canonical files:** `assets/palette/master_palette.json` (machine lock), `master_palette.png` (visual swatch sheet), `master_palette.gpl` (Aseprite/GIMP import).
- **15 named lowercase ramps × 5 steps = 75 globally unique colors** (index `0` = highlight → index `4` = deepest shadow). Never re-sort or re-index ramp steps.
- **Default outline ink:** `ink:3` (`#4A372E`, OKLab `L = 0.355`) and **deepest chromatic anchor:** `ink:4` (`#3A2B24`, OKLab `L = 0.304`).
- **Hue-shifting law:** Never shade a pastel by pulling brightness straight down. Shift highlights **10°–20° warmer toward yellow/cream** while tapering saturation down; pull shadows **15°–30° cooler toward plum, periwinkle, or blue-teal** while sustaining mid-shadow chroma.
- **Scene & asset budgets:** Keep active scene colors focused (Global Core ramps + 2–3 biome ramps). Cap every individual character sprite at **3–4 ramps (≤ 16 total colors including outline and skin)** via `allowed_ramps` in `contract.json` — never quantize an asset against all 75 colors.

### 5.2 Locked Master Palette v2 Ramps (with Measured OKLab Lightness `L` & Chroma `C`)

| Ramp | Role | Steps (0 = light → 4 = dark) | OKLab `L` Span | Peak `C` |
|---|---|---|---|---|
| `parchment` | UI panels, paper, cream highlights, Vera's dress | `#FFFBF0` `#FAF0D7` `#EDD8B0` `#D6B889` `#B08E65` | 0.988 → 0.669 | 0.071 |
| `wood` | Buildings, tools, furniture, UI frames | `#E8BF87` `#CFA072` `#AC7D59` `#855E46` `#614434` | 0.828 → 0.414 | 0.086 |
| `meadow` | Grass, crops, sunlit foliage | `#DDF0B4` `#BEE096` `#98C47B` `#73A168` `#527A56` | 0.926 → 0.539 | 0.110 |
| `forest` | Canopy shade, hedges, deep leaves | `#9AC29C` `#78A38A` `#5B8578` `#466863` `#354F52` | 0.775 → 0.408 | 0.068 |
| `stone` | Rock, clay, paths, ruin stone | `#EFE8DC` `#DCD2C2` `#BEB3A2` `#9A8E80` `#756B62` | 0.933 → 0.534 | 0.027 |
| `water` | Creek, puddles, blue shadow accents | `#E6F7F0` `#C2E8DF` `#94CEC9` `#6FA8B0` `#528094` | 0.962 → 0.575 | 0.061 |
| `plum` | Dusk, cool shadows, lavender accents | `#E4CFE0` `#C9AFCB` `#A790B3` `#837299` `#63567D` | 0.877 → 0.482 | 0.063 |
| `gold` | Ready sparkles, fireflies, warm focus | `#FFF7D6` `#FFE7AB` `#FAD082` `#E5AE65` `#BF874E` | 0.974 → 0.667 | 0.111 |
| `berry` | Ripe fruit, rare blooms, rose blush/accents | `#FBD9D4` `#EBABA8` `#D1818E` `#AE6375` `#85495B` | 0.912 → 0.483 | 0.100 |
| `skin` | Vera and human skin tones | `#FFF0DF` `#FADDC0` `#E8BE9B` `#CC9A7C` `#A67862` | 0.962 → 0.613 | 0.073 |
| `hair` | Vera's hair, dark plum locks | `#A392B3` `#867599` `#6B5C80` `#524666` `#3D344E` | 0.686 → 0.346 | 0.059 |
| `russet` | Glider fur, leather, autumn accents | `#F6D7B2` `#E5B487` `#C98E66` `#A36F52` `#7C5240` | 0.896 → 0.480 | 0.090 |
| `rat` | Rat helper body, neutral cloth, fur | `#E5DDD4` `#CBC0B5` `#ACA096` `#8A7E77` `#69605B` | 0.901 → 0.496 | 0.020 |
| `metal` | Clean Processor metal, oiled parts | `#F5F8F9` `#DCE6EA` `#BACAD2` `#94A8B3` `#6E808C` | 0.977 → 0.590 | 0.028 |
| `ink` | Outlines, UI text, dark anchors | `#7A6355` `#665146` `#574338` `#4A372E` `#3A2B24` | 0.518 → 0.304 | 0.037 |

> [!CAUTION] Palette lock
> Changing `master_palette.json` is a reviewed style decision, not a per-asset tweak. Verify changes with `python tools/art_contract/contract.py palette-check`.

### 5.3 Four-Tier Visual Hierarchy (Enforceable OKLab Contract)

| Hierarchy Tier | Asset Classes | OKLab `L` Band | OKLab `C` Ceiling | Outline & Texture Contract |
|---|---|---|---|---|
| **Tier 1: Ground & Background** | Walkable grass, dirt paths, cobble, floor planks, ground decals | **0.65–0.93** (narrow step span) | **≤ 0.110** (dirt/stone ≤ 0.050; meadow midtones calm) | **Outline-less.** Zero `ink:3`/`ink:4` pixels. 75%–85% calm flat base; sparse 2–4 px low-contrast clusters. |
| **Tier 2: Props, Foliage & Architecture** | Trees, bushes, fences, cottages, roofs, furniture | **0.40–0.85** (canopies darker than grass) | **≤ 0.110** | **Material-colored outlines** (darkest step of local ramp, or `ink:3` where contract requires); soft ground contact shadow. |
| **Tier 3: Actors & Interactive Focal Points** | Vera, Glider, Rat, NPCs, ripe crops, pickups, chests/doors | **0.30–0.98** (full dynamic span) | **Peak scene chroma** (≥ 1.5× adjacent ground) | **1 px exterior ink (`ink:3` / `ink:4`) + upper-left directional sel-out** (`L ≤ 0.50`); colored/broken interior seams; ≤ 16 colors per character. |
| **Tier 4: UI Frames, Icons & VFX** | Parchment boxes, wood trims, buttons, 32×32 icons, sparkles | **WCAG 2.2 gated** (§12) | **Fills ≤ 0.075; Icons/FX full** | 1 px `ink:3` frame border; palette-locked VFX stepping discrete colors (no alpha-fade fog). |

### 5.4 Semantic Colour Rules
- **Warm light = safe / harvestable / ready.** Use `gold:0`–`gold:2` glints sparingly.
- **Cool/dim = asleep, unwatered, shade.** Never use raw red as a failure state.
- **The Processor is the deliberate exception:** `metal` ramp + oiled highlights, visibly cleaner than the rustic world (GDD §3.7).

---

## 6. Outlines, Form & Pixel-Craft Hygiene Laws

### 6.1 Three-Tier Hybrid Outline System

Applying one heavy dark border to every edge fights a soft storybook mood, while removing outlines from actors makes pale characters dissolve into bright paths. Use this three-tier contract:

| Tier | Exterior Outline | Interior Lines | Ground Contact |
|---|---|---|---|
| **Tier 1: Walkable Ground** | **None** (0 px; zero `ink:3`/`ink:4` pixels) | Soft 1-step cluster shading only | Flat navigable plane |
| **Tier 2: Trees, Props, Buildings** | **1 px material-colored** (local ramp step 4, e.g., `forest:4`, `wood:4`, `stone:4`; or `ink:3` for small high-contrast props) | Local shadow step; never double-stacked outlines | Dedicated cool contact shadow beneath base |
| **Tier 3: Characters & 32×32 Icons** | **1 px exterior `ink:3` (`#4A372E`)** on bottom, right, and occluded edges; **directional sel-out** on upper-left directly lit crown/cheek/shoulder edges stepped 1–2 shades lighter (`ink:1` `#665146`, `L = 0.453`, or local ramp step 4 — always **`L ≤ 0.50`**) | **Colored or broken internal lines** (1–2 px light-facing gaps); reserve `ink:3` inside *only* for sharp 3D depth overlaps (chin over neck, bangs over brow, strap over dress) | Elliptical cool contact shadow on separate layer (`y = 61..63`) |

> [!TIP] Never stack adjacent outlines
> Where two forms meet (e.g., arm over torso), outline **only the form in front**; never place two 1 px outlines side-by-side (which creates a muddy 2 px seam).

### 6.2 Pixel-Craft Hygiene Laws (Pass/Fail)

| Defect | Exact Diagnostic | Mandatory Fix |
|---|---|---|
| **Unintentional Doubles (L-Corners)** | Three pixels forming an L-shaped corner inside a 1 px diagonal outline | Connect diagonals corner-to-corner; use Aseprite's *Pixel-Perfect* mode, then manually delete inner L-corner pixels |
| **Jaggies (Broken Curves)** | Curve segment run-lengths break monotonic order (e.g., `3-1-2-1` instead of `4-2-1-1`) | Smooth every outline and major cluster boundary so step lengths increase/decrease monotonically |
| **Pillow Shading** | Concentric shadow rings hug every outer edge toward a bright center, ignoring light direction | Sculpt matte forms lit from 10:30 o'clock (upper-left); keep top-left edges in base/highlight and restrict shadows to lower-right undersides |
| **Banding (Parallel Grid Stripes)** | Adjacent color strips share equal lengths and align on the same X/Y row | Vary cluster widths, stagger step endpoints, and compress transitions into bold clusters (≥ 4–6 px) |
| **Outer-Edge AA & Stray Orphans** | Mid-tone AA pixels outside a sprite's silhouette, or lone 1×1 pixels disconnected from any cluster | Strictly ban outer-edge AA; merge lone 1×1 pixels into neighbor clusters (allow **≤ 4 intentional orphans** per sprite: eye speculars, buttons, sparkles) |

---

# Part II: Craft Playbooks & Hybrid AI Workflow

## 7. Chibi Character Styling & 32×64 Construction

| Subject | Identity Cues | Palette Ramps |
|---|---|---|
| **Vera** | 12-year-old girl; cream bell-shaped sleep dress, long dark-plum hair in 2–4 chunky locks, calm curious eyes, bare rounded feet; brightest figure on screen | `skin`, `hair`, `parchment`, `ink` (+ tiny `berry`/`meadow` accents) |
| **Glider** | Flying-squirrel cover; warm russet fur, cream belly, oversized expressive curved tail, slightly guarded low-set eyes, tiny mitten paws | `russet`, `parchment`, `wood`, `gold`, `ink` |
| **Rat** | Compact barrel-bodied helper mechanism (not a mascot/pet); oversized backpack/harness, stubby legs, tiny dark dot eyes, no sad expressions | `rat`, `wood`, `metal`, `ink` |
| **Father (later)** | Beaver builder; same chibi head ratio, taller through broad coat/torso mass, oversized builder mitten hands, timber/leather motif | `wood`, `russet`, `parchment`, `skin`, `ink` |

### 7.1 Locked 48 px Chibi Vertical Pixel Budget (on 32×64 Canvas)

Never stretch an idle standing character to fill all 64 vertical pixels — hats, hair bounce, and jump/tool lifts need headroom. Lock new character masters to a **48 px standing height** (**44 px compact variant** for petite NPCs) anchored bottom-center (`x = 15–16`, feet flat on **`y = 60`**):

| Region | Standard 48 px Chibi (`y` rows) | Height (% Standing) | Compact 44 px Variant | Construction Standard |
|---|---|---|---|---|
| **Top Headroom** | `y = 0..12` | 13 px buffer | 17 px buffer | Hats, ears, hair bounce, jump apex, overhead tool lifts |
| **Chunky Hair Crown** | `y = 13..16` | 4 px | 4 px | 2–4 broad rounded locks; zero thin 1 px wispy strands |
| **Head / Face / Jaw** | `y = 17..33` | 17 px (**21 px total head = 43.8%**, 2.29 heads) | 15 px (19 px = 43.2%) | Width **16–18 px** (up to 22 px with side hair); soft rounded cheeks, no sharp anime chin |
| **Compact Torso & Arms** | `y = 34..48` | 15 px (31.2%) | 14 px | Tucked neck with 1 px chin shadow; shoulders narrower than head (**12–14 px**); arms **≥ 3 px thick** (Chunky Pixels Rule) ending in **3×3 or 3×4 px mitten hands** (no separate fingers) |
| **Stubby Legs & Feet** | `y = 49..60` | 12 px (25.0%) | 11 px | Each leg **3–4 px wide** with 2 px gap; rounded feet/shoes locked flat on **`y = 60`** |
| **Contact Shadow Zone** | `y = 61..63` | 3 px ground zone | 3 px | Holds lower half of cool elliptical contact shadow and stride step offset |

> [!NOTE] Baseline migration note
> Legacy `v0.3` sheets in `assets/characters/generated_32x64*_v1/` use `feet_y = 62 / outline_y = 63` (validated by `contract.json`). Keep existing sheets passing until their dedicated animation pass migrates them to the `y = 60` + 3 px shadow zone budget.

### 7.2 Facial Geometry, Unmirrored 4-Direction Lighting & Non-Human Actors
- **Eyes (`y = 26..29`, lower 40% of head):** **2×2 px** (or **2×3 px** for softer warmth), spaced 3–4 px apart; dark `ink:3`/`ink:4` anchor + **1×1 px warm-cream highlight** (`parchment:0` `#FFFBF0`) in upper-left. Avoid tall 1×3 highlight-less dark slits.
- **Cheeks, Nose & Mouth:** Optional **2×1 px** `berry:1` blush outward below eyes; omit front nose (at most a 1 px rounded bump in side view); mouth implied in idle or 1–2 px soft rose-brown (`berry:3` / `skin:4`) — **never dark outline ink**.
- **True 4-Direction Construction (Zero Mirroring):** Model left and right views at a subtle **3/4 angle** (1–2 px sliver of far cheek/eye, torso shifted 1 px forward). Keep upper-left key light strictly upper-left in all four rows: on **LEFT**, face/bangs/chest catch direct key light while rear hair sits in shadow; on **RIGHT**, back hair crown/shoulder catch key light while the face stays in soft warm midtone with a clean forehead rim. Track asymmetric hair parts, satchels, and held tools faithfully across all four rows.
- **Silhouette Test:** Fill the opaque mask solid dark ink at 1×; role, facing direction, and signature cue (Vera's hair/hem, Glider's tail, Rat's pack) must read immediately.
- **Non-Human Cozy Actors:** Small critters use `32×32` (3 px shadow zone), upright companions `32×48` or `32×64`, exact 1:1 texel scale. Build from an oval/potato core + **one exaggerated trait** (ears, plush tail, domed casing). For mechanical helpers, use warm pastel enamel + antique brass (`wood`/`gold` ramps + 2×1 cream highlight), chamfered corners, and warm 2×2 eyes — never cold sharp-spiked industrial gray (except the clean oiled `metal` Processor).

---

## 8. Environment, Tiles & Dual-Grid Architecture

- **Low-noise ground plane:** Let one calm mid-light fill cover **75%–85%** of every walkable 32×32 tile. Scatter 2–4 small asymmetric clusters (2–4 px wide, 1 step darker at base, 1 step lighter at tips) in Aseprite **Tiled Mode**. Weight 3–4 variants at **~60% plain / ~30% light tufts / ~10% subtle clover or pebble**.
- **15-Tile Dual-Grid (`TileMapLayer`):** Offset the visual `TileMapLayer` by **16 px (half a tile)** in X and Y relative to the gameplay grid so rounded organic grass/dirt/shoreline transitions require **15 hand-crafted corner tiles** instead of 47 blob autotiles.
- **Decals & Layering:** Keep flowers, pebbles, mushrooms, and fallen leaves off the base tileset; place them as transparent binary-alpha decals on an overlay layer (or 8×8 px sub-grid) governed by natural cues (pebbles on dirt, flowers near trunks/cottages). Layer order: `Ground → Decals → Contact Shadows → Y-sorted Actors/Props → Canopy Overlay → Weather/VFX → UI`.
- **Drop shadows:** Match rocks/cliffs to adjacent soil hues; cast conservative wall/tree drop shadows along 1–2 shadow-facing sides capped at **≤ 1 tile (32 px)** on the shadow layer.
- **Godot 4 Atlas Extrusion:** Pack tile atlases with `E = 2 px` edge extrusion and `P = 2 px` padding; configure `TileSetAtlasSource` with `Texture Region Size = (32, 32)`, `Margin = (2, 2)`, **`Separation = (6, 6)`** to eliminate nearest-neighbor seam bleeding.
- **Region Visual Identity (GDD §4.2):**
  - *Home Meadow* — warm `meadow` + `parchment` dandelions, tidy plot.
  - *Wetstone Creek* — cool `water` + damp `stone`, reed bands.
  - *Shade Grove* — deeper `forest` canopy (`L` drops ~0.09 vs. meadow), mushroom rings, `plum` shade.
  - *Windward Rise* — exposed `stone`, wind-bent grass, airy contrast.
  - *Quiet Ruin* — `stone` + clean salvaged `metal`, damp moss overgrowth.

---

## 9. Lighting, Mood & Chroma Preservation

- **Fixed upper-left warm key light (10:30 o'clock):** Warm highlights (`parchment:0` / `gold:0` bias), cool low-saturation lower-right shadows (`plum` / `forest` / `water` bias).
- **Chroma-Preserving Mood Strategy:** Uniform dark/gray `CanvasModulate` overlays compress OKLab chroma by > 50% (e.g., 0.081 → 0.038) and dull warm lamps identically to stone. Author regional and indoor/outdoor mood primarily through **baked biome & interior ramps** (e.g., dropping Shaded Grove ground lightness ~0.09 and halving chroma relative to Home Meadow, using warm `wood` plank floors indoors) while keeping hero focal ramps constant.
- **Time-of-day QA compatibility:** Where subtle `CanvasModulate` bands are enabled (GDD §4.4: Dawn `#FFE3C8`, Morning `#FFF6E6`, Midday `#FFFFFF`, Golden `#FFD9A0`, Dusk `#C9A6C8`, Night `#6E7FA8`), keep tints gentle and verify actor silhouette pop across all six bands via `contract.py --nightbands`.
- **Weather & special lighting:** Rain streaks, leaf drift, window glow, fireflies, and Processor oil sheen stay strictly on-palette and avoid heavy bloom under GL Compatibility.

---

## 10. Cozy Animation Standards & Godot Timing Policy

### 10.1 Canonical Frame Counts & Uneven Millisecond Timings

Most cozy pixel art runs at **6–12 FPS** (`1, 2, 3, 4, 6, 12 FPS` divide 60/120/144 Hz evenly with zero cadence judder). Snappy cozy weight comes from **uneven millisecond holds**:

| State | Frames | Millisecond Timing / FPS | Motion Mechanics at 32×64 |
|---|---|---|---|
| **Idle (Breathing + Sway)** | **4 f** | `400 / 300 / 400 / 300 ms` (1.4 s loop) | Neutral → exhale **−1 px down** (hair lags 1 f) → neutral → gentle inhale **+1 px up** (or sub-pixel shading shift if 1 px full-body pop feels abrupt) |
| **Walk Cycle (4-Dir)** | **6 f** (ideal) or **4 f** | **4 f:** `120 / 100 / 120 / 100 ms` · **6 f:** `100–120 ms/f` (~8–10 FPS) | Hold Contact poses slightly longer than Passing; **triangle-wave bob** (`Down 1 px → Down 1 px → Up 2 px`); stubby legs pushed ~30% past realistic stride; feet planted on `y = 60` |
| **Run / Cozy Hop-Jog** | **6 f** | `80–100 ms/f` (10–12 FPS) | 1 px forward torso lean, triangle-wave bob, brief airborne stretch |
| **Tool Action (Light / Med / Heavy)** | **6 f** | **Quick:** `100/50/50/50/100/50 ms` · **Med:** `200/50/50/50/150/50 ms` · **Heavy:** `250/50/50/50/300/100 ms` | F1 Anticipation (**no smear**) → F2–F4 Strike + crisp solid-cluster smear (rebound on F4) → F5 Follow-through hold (+1 px, **no smear**) → F6 Recover (**no smear**) |
| **Harvest / Interact** | **4 f** | `100 / 80 / 160 / 100 ms` | Dip **−2 px** to pluck → rise **+1 px** cheerful hold → settle |
| **Blink Overlay** | **2–3 f** | `60–100 ms`, randomized every 3–5 s | Decoupled from breathing loop so NPCs never blink in robotic unison |
| **Emote Bubble** | **3 f** | `80 / 80 / 400 ms` (`pop → overshoot → bounce`) | Anchored 4–6 px above headroom using shared 16×16 palette icons |

### 10.2 Godot Engine Policy: Avoiding `AnimatedSprite2D` Hold Truncation
Benchmarks of Godot 4.7+ (`animated_sprite_2d.cpp`) show that `AnimatedSprite2D` carries fractional tick remainder across frames scaled by the *previous* short frame's speed, truncating long holds by ~100 ms at 60 FPS (e.g., a 600 ms hold drops to ~501 ms and drifts 2.58 s over 30 s).
- **Mandatory rule:** Drive all character idles, walks with uneven contact holds, blinks, and tool actions through **`AnimationPlayer` with discrete `Sprite2D:frame` tracks** (which also synchronizes audio cues, hitboxes, and particles), OR duplicate frames in `SpriteFrames` at a common-divisor FPS (e.g., 20 FPS = 50 ms base step, relative duration `1.0` on every frame).
- Reserve `AnimatedSprite2D` strictly for **equal-duration ambient loops**.

### 10.3 Secondary Motion, Squash-and-Stretch & Grounding
- **Secondary lag:** Chunky hair, ears, dress hem, tails, and packs trail torso bob by **1–2 px** (1 frame behind) and settle across 1–2 frames on stop. Edit via copy-paste-modify with onion skinning so head/torso pixel mass stays conserved.
- **Squash-and-stretch:** Hand-drawn in whole pixels only — max **1–2 px vertical** paired with **+1 px horizontal** for 1–2 frames on crouches, landings, plucks, and heavy strikes.
- **Contact shadow:** Soft cool ellipse (~14–16×5 px for 32×64 characters) pinned to ground height beneath feet; widens +1 px on stride contact and narrows 25%–30% at hop apex.

### 10.4 Ambient World Loops (Calm & Low-Noise)
- **Grass tuft wind sway:** 8 f @ 8 FPS (staggered phase), locked base, tips lean 1–2 px downwind, zero dark outlines.
- **Water shimmer:** 4 f @ 4–5 FPS (slow — fast water reads as noise), broken highlight curves (no "ramen noodles"), soft shadow 1–2 px below glint.
- **Chimney / cauldron smoke:** 8 f @ 8 FPS, spawn soft `parchment`/`plum` puff every 4 f, expand 1–2 px while stepping 2 palette values, wrap smoothly to F1.
- **Butterflies / motes:** 4 f @ 8 FPS wing flap (independent 6×6 px actors on whole-pixel drift).
- **Ready-crop sparkles:** 4 f @ 6 FPS (`1 px dot → 3×3 cross → 5×5 star → 3×3 hollow`) in `gold:0`/`gold:1` with staggered idle pause.

---

## 11. VFX & Particles

- Strictly on-palette (`master_palette.json`, primarily `gold`, `parchment`, `water`, `meadow`, `plum`).
- Chunky pixel shapes, short lifetimes, discrete palette step fades (avoid murky low-alpha fog clouds).
- VFX lives above Y-sorted actors and behind UI; never obscures interaction targets or text.

---

## 12. Storybook UI, 9-Slice Blueprints & WCAG 2.2 Contrast (Locked: D5)

> [!IMPORTANT] Sproutlands repaint direction
> The Sproutlands kit (`assets/sproutlands/`, `themes/sproutlands_ui_theme.tres`) is **placeholder UI to be repainted** into LGD's warm parchment-and-wood storybook look while preserving existing layout and 9-slice structure.

### 12.1 9-Slice & Typography Standards
- **9-slice panels:** Author at **1× native resolution** (24×24, 32×32, or 48×48 px) with a uniform **6 px border** (including 1 px `ink:3` outer border). Keep straight edges uniform or cleanly tileable (`Axis Stretch = Tile` for stitched seams), decorative leaves/rivets strictly inside unstretched corners, and centers flat warm `parchment:0`/`parchment:1`. In Godot `StyleBoxTexture`: `Texture Margins = 6`, `Content Margins ≥ 8`, `custom_minimum_size ≥ 2 × margin`. Pressed buttons darken 1 step and shift text down 1 px.
- **Fonts:** Keep `friendlyscribbles.ttf` for titles/buttons and `pixelFont-7-8x14-sproutLands.ttf` for short HUD/labels at exact native integer heights (Import Dock flags locked in §3). Provide an accessible clean sans-serif toggle in Settings for long dialogue passages.
- **Icons:** 32×32 px, 2 px transparent padding, 1 px `ink:3` outline, upper-left light, distinct monochrome silhouettes.

### 12.2 Verified Master Palette v2 WCAG 2.2 Contrast Matrix

Under W3C **WCAG 2.2**: normal body text requires **≥ 4.5:1 (AA)** and targets **≥ 7.0:1 (AAA)**; large text and **SC 1.4.11 Non-text UI controls/borders/focus** require **≥ 3.0:1**. Computed directly from `assets/palette/master_palette.json` (v2):

| UI Surface (v2) | `ink:4` (`#3A2B24`) | `ink:3` (`#4A372E`) | `ink:2` (`#574338`) | `ink:1` (`#665146`) | `ink:0` (`#7A6355`) | `hair:4` (`#3D344E`) | `parchment:0` (`#FFFBF0`) |
|---|---|---|---|---|---|---|---|
| **`parchment:0`** (`#FFFBF0`) | **13.09 AAA** | **10.82 AAA** | **8.97 AAA** | **7.18 AAA** | **5.43 AA** | **11.29 AAA** | 1.00 FAIL |
| **`parchment:1`** (`#FAF0D7`) | **11.93 AAA** | **9.86 AAA** | **8.17 AAA** | **6.54 AA** | **4.94 AA** | **10.29 AAA** | 1.10 FAIL |
| **`parchment:2`** (`#EDD8B0`) | **9.70 AAA** | **8.02 AAA** | **6.64 AA** | **5.32 AA** | 4.02 UI-only | **8.36 AAA** | 1.35 FAIL |
| **`wood:0`** (`#E8BF87`) | **7.89 AAA** | **6.52 AA** | **5.40 AA** | 4.32 UI-only | 3.27 UI-only | **6.80 AA** | 1.66 FAIL |
| **`wood:1`** (`#CFA072`) | **5.75 AA** | **4.75 AA** | 3.94 UI-only | 3.15 UI-only | 2.38 FAIL | **4.96 AA** | **2.28 FAIL** |
| **`wood:2`** (`#AC7D59`) | 3.76 UI-only | 3.11 UI-only | 2.57 FAIL | 2.06 FAIL | 1.56 FAIL | 3.24 UI-only | 3.48 UI-only |

- **Enforceable UI Rules:**
  1. Primary body text on `parchment:0`/`parchment:1` uses **`ink:4` (`#3A2B24`)** or **`ink:3` (`#4A372E`)** (9.86–13.09:1 AAA); secondary labels use **`ink:1` (`#665146`)** or **`ink:2` (`#574338`)**.
  2. **Never set `parchment:0` cream text directly on `wood:0`/`wood:1`/`wood:2`** (1.66–3.48:1 FAIL for body text) without either deepening the banner to `wood:4` (`#614434`, 8.95:1 AAA) or adding a crisp 1 px `ink:4` text outline.
  3. **WCAG SC 1.4.1 (Use of Color):** Never indicate selected slots, focus, or affordability by hue shift alone — pair a ≥ 3:1 contrasting outer frame with corner brackets or an icon.

**Repaint queue (track per component)**
- [ ] Theme buttons: normal / hover / pressed / disabled / focus
- [ ] Inventory & build-menu slots: normal / hover / selected (with corner brackets)
- [ ] Panels: inventory, container, build menu, processor, rat manager, pause, dialogue
- [ ] Dialogue box: frame, nameplate, portrait border, continue indicator
- [ ] Action buttons, tabs, progress bars, floating text plate, cursor, weather icons, toasts
- [ ] Run `python tools/art_contract/contract.py wcag-check` on every new UI token pair

---

## 13. Diegetic Consistency — "The Maintained World"

Visual tells that must stay consistent across all art (GDD §3.7, §4.6, §5):
- **The grid:** Objects sit cleanly on 32 px cells; tidy alignment is part of the story.
- **The Processor:** Clean oiled `metal` ramp, deliberate highlights, never overgrown or weathered; **3-pixel beaver-tooth notch** on casing.
- **Maker's mark:** Same 3 px notch repeated on field-note bindings and ruin salvage.
- **Regrowth:** Wild nodes look fresh and replenished, not decayed.
- **Field notes:** Warm parchment paper, adult handwriting feel; never modern sci-fi cards.
- **Lore guardrails:** Glider is never labeled mother; Rat is never given sad/emotional wet eyes.

---

## 14. Hybrid AI-to-Aseprite Generation Pipeline SOP

Averaging or resampling raw AI drafts *before* quantizing invents dusty fringe colors along silhouettes. Every AI-assisted asset (ComfyUI / SD3.5 LoRA / SDXL / Nano Banana) follows this deterministic **five-stage pipeline**:

1. **Generate Clean Isolated Drafts:** Prompt for upper-left warm key light, flat cluster shading, zero ground cast shadow, and a flat solid backdrop (`#FFFFFF` for SD3.5 LoRA or `#FF00FF` for chroma-key sheets). Record prompt, negative prompt, model/LoRA version, and seed in the batch `README.md` or `.contract.json` manifest.
2. **Binary Alpha Cutout on a Shared Bounding Box:** Strip the backdrop *before* downscaling using hard binary alpha (`alpha_threshold = 128`, edge-connected removal via `--background-tolerance 8` or `LF_PixelOE` `alpha_cut = 0.5`). For multi-frame character sheets, lock one shared bounding box (`fit = shared`) so poses never rescale independently.
3. **Snap to Native Grid Without Averaging Fringes:**
   - For high-resolution illustrated drafts: use contrast-aware reduction (`PixelOE` `k-centroid` or `contrast` mode) or premultiplied `box` downscale (`--resample box`).
   - For pseudo-pixel LoRA / macro-pixel drafts: use **naming-first majority/mode voting** (`--resample mode`) so each logical cell takes its dominant solid color rather than blurring edges.
4. **Ramp-Scoped OKLab Quantization (Zero Dither) + 4-Neighbor Despeckle:**
   - Quantize strictly in **OKLab** restricted to the asset class's `allowed_ramps` (never sRGB Euclidean, never all 75 colors, **zero dithering**).
   - Run **4-neighbor majority despeckle** (`--despeckle`) to replace any opaque pixel whose 3 or 4 orthogonal opaque neighbors share a single different color, stripping isolated AI confetti while keeping edges razor-sharp.
   - Apply the class's outline rule (uniform `ink:3` or directional sel-out via `outline.lit_color` in `contract.json`; disabled on `ground_tile`).
5. **Manual Aseprite Polish & Automated CI Gating:**
   - Open the native PNG in Aseprite to hand-polish 2×2/2×3 eyes, remove doubles/jaggies/banding/pillow shading, refine directional sel-out, verify true 4-direction lighting, and animate with onion skinning.
   - Run `python tools/art_contract/validate_lgd_art.py <path> --contract assets/style/v0.3/contract.json --asset-class <class>` before commit.

**Folder & naming conventions:**
- Generated batches live in `assets/<category>/generated_<WxH>[_vN]/` with `source_masters/` (`.gdignore`d) and provenance (`README.md` or `<stem>.contract.json`).
- Character sheets: `<name>_<action>_sheet_<cellW>x<cellH>.png` (snake_case). Never hand-edit `.godot/`; commit `.import` and `.uid` files.

---

# Part III: Top 10 Mistakes, Rubrics & Validation Experiments

## 15. Top 10 Cozy Pastel Pixel Art Mistakes & Catches

| # | Mistake | Visual Symptom | Automated / PR Catch |
|---|---|---|---|
| **1** | **All-pastel without dark anchor** | Everything floats in `L = 0.70–0.90`; silhouettes dissolve at 1× | Grayscale squint test + check darkest actor/UI ink ≤ `L = 0.36` (`ink:3`/`ink:4`) |
| **2** | **Straight value ramps (gray shadows)** | Peaches and mints turn into muddy sludge | Palette audit: warm-shifted lights, cool plum/teal shadows |
| **3** | **Full-range shading on ground tiles** | Busy grass/paths steal focus from actors | `validate_lgd_art.py` Tier 1 OKLab `L`/`C` bounds check |
| **4** | **Outlined walkable ground tiles** | Flat terrain reads as impassable bushes | `validate_lgd_art.py` `forbid_ink` check on `ground_tile` |
| **5** | **Mirroring left/right under fixed light** | Flips upper-left light to upper-right; teleports bags/hair parts | `validate_lgd_art.py` `mirror_audit` (> 95% fail, > 85% warn) + 4-dir lighting review |
| **6** | **Outer-edge AA or partial alpha** | Pale/muddy halos when crossing bright dirt to dark wood | `validate_lgd_art.py` binary alpha gate (`0` or `255` only) |
| **7** | **Dithering / orphan pixel confetti** | Skin and hair strobe during movement | Zero dither + `--despeckle` + `validate_lgd_art.py` `orphans` check (≤ 4) |
| **8** | **Pillow shading & parallel banding** | Concentric shadow rings flatten 3D volume | Light-direction check: top-left rim touches base/highlight, never shadow ring |
| **9** | **Drifting foot row or trimmed exports** | Characters wobble horizontally or pogo-bounce | `validate_lgd_art.py` `baseline` lock + untrimmed 32×64 cell check |
| **10** | **Failing UI contrast & Godot hold drift** | Cream on honey-wood fails WCAG (2.28:1); `AnimatedSprite2D` clips holds | `contract.py wcag-check` (≥ 4.5:1 text / ≥ 3.0:1 UI) + `AnimationPlayer` policy |

---

## 16. Actionable Pass/Fail Acceptance Rubrics (1× Native Scale)

### 16.1 Rubric A — 32×32 Environment Tiles & Dual-Grid Sets
- [ ] **Grid & Atlas Extrusion:** Native `32×32` grid; packed with `2 px` extrusion + `2 px` padding matching Godot `Margin (2, 2)` and `Separation (6, 6)`.
- [ ] **Palette & Alpha:** 100% of opaque pixels in `master_palette.json` (`allowed_ramps`); binary alpha (`0` or `255`) on decals; zero `#000000`/`#FFFFFF`.
- [ ] **Tier 1 Value & Chroma Cap:** Walkable ground stays within OKLab `L = 0.65–0.93` and calm chroma with **75%–85%** dominant fill.
- [ ] **Outline-Less Ground Plane:** Zero `ink:3`/`ink:4` pixels on grass, dirt, path, or floor tiles.
- [ ] **Seamless 4×4 Tiling:** Zero visible seams, rhythmic rows, or "ramen noodle" water loops.
- [ ] **Prop & Shadow Hierarchy:** Canopies sit darker/richer than grass; rocks match adjacent soil hues; drop shadows live on shadow layer capped at ≤ 32 px.

### 16.2 Rubric B — 32×64 Character Sprites & Animations
- [ ] **Canvas, Packing & Grounding:** Untrimmed `32×64` flush cells; lowest planted foot row locked on baseline (`y = 60` for v0.4 masters; `y = 62/63` for legacy v0.3); bottom-center pivot aligned across all frames.
- [ ] **Palette, Color Budget & Purity:** ≤ 16 colors (3–4 ramps) strictly from `allowed_ramps`; binary alpha; zero dithering; ≤ 4 intentional orphan pixels.
- [ ] **Chibi Silhouette & Chunkiness:** 44–48 px standing height (head+hair 40%–45%), limbs ≥ 3 px thick, 3×3/3×4 mitten hands, instantly recognizable as a solid dark silhouette at 1×.
- [ ] **Hybrid Outline & Craft Hygiene:** `ink:3` (`#4A372E`) bottom/right/occluded exterior; upper-left lit rim selectively softened (`L ≤ 0.50`); colored/broken interior seams; zero doubles, jaggies, pillow shading, banding, or outer-edge AA.
- [ ] **True 4-Direction Asymmetry:** Unmirrored left/right rows (`mirror_audit` pass); upper-left key light stays upper-left in all four views; hair parts and accessories stay on their true side.
- [ ] **In-Situ & Grayscale Pop:** Tested over brightest meadow path and darkest shaded glade/interior — and in perceptual grayscale — actor pops cleanly in both extremes.
- [ ] **Mass Conservation & Motion:** Head/torso pixel mass conserved; triangle-wave walk bob with 1–2 px secondary lag; zero smears on anticipation/recovery; uneven holds driven by `AnimationPlayer` with zero drift at 60 FPS.
- [ ] **Lore & Provenance:** No lore contradictions; source master + `README.md`/`.contract.json` recorded; `.import` verified in Godot.

---

## 17. Planned Appendices & Time-Boxed Validation Experiments

**Pinned visual appendices:**
- **A. Master palette swatch sheet** — ✅ locked (`assets/palette/master_palette.{json,png,gpl}`, v2)
- **B. Gold-standard protagonist benchmark** — one hand-polished `32×64` Vera sheet (4 unmirrored directions × idle 4f, walk 6f, tool 6f) driven by `AnimationPlayer`
- **C. Biome value-separation boards** — full-color + perceptual-grayscale 12×8 tile vertical slice (Meadow → Shade Grove → Cottage → Interior)
- **D. Do / Don't craft pairs** — 4× annotated examples of doubles, jaggies, banding, pillow shading, hybrid sel-out, and despeckle cleanup
- **E. Repainted UI component gallery** & **F. Validated prompt library**

**Five validation experiments (run before large-scale asset reworks):**
1. **Outline & Sel-Out A/B/C Test (2 h):** Compare uniform `ink:3` (`#4A372E`), deeper `ink:4` (`#3A2B24`), and hybrid directional sel-out (`ink:3` + upper-left `ink:1` `#665146` + colored internal seams) at 1× native scale and in grayscale over bright meadow, warm wood floor, and shaded grove.
2. **Viewport Scaling & Font Spike (2 h):** Compare `1024×512`, `960×540`, and `640×360` fullscreen on 1080p/1440p with `Scale Mode = integer` plus a 9-sliced parchment dialogue box (`#FAF0D7` + `#3A2B24` ink) before locking final camera/UI geometry.
3. **Biome Value-Separation Board (Half Day):** Build a 12×8 tile slice joining Home Meadow, Shade Grove, Cottage wall, and interior floor with zero heavy `CanvasModulate`, and audit in perceptual grayscale.
4. **Protagonist Gold-Standard Benchmark (1 Day):** Complete Appendix B (Vera 4-dir idle/walk/tool on 48 px budget via `AnimationPlayer`) and playtest live in Experiment 3.
5. **AI Quantization Bake-Off (3 h):** Process 3 raw SD3.5/SDXL drafts through naive downscale+dither vs. `contract.py --resample mode --despeckle` (OKLab zero-dither + 4-neighbor despeckle) and time manual Aseprite cleanup minutes to freeze the production workflow.

---

## 18. Decisions Log

| ID | Decision | Locked Choice |
|---|---|---|
| **D1** | World cell vs. character canvas | **32×32 px world tiles; 32×64 px character canvas** (48 px standing chibi budget, `y = 60` foot baseline + 3 px shadow zone for v0.4 masters; legacy v0.3 `y = 62/63` supported until migrated). |
| **D2** | Direction count | **4 unmirrored directions (`down / left / right / up`)** for moving actors; single-view (or needed frames) for static props, buildings, crops, VFX, and icons. |
| **D3** | Master Palette v2 lock | **15×5 = 75 unique colors** (`assets/palette/master_palette.json`, v2, `2026-12-25`, outline `ink:3` `#4A372E`, deep anchor `ink:4` `#3A2B24`), enforced via Four-Tier OKLab hierarchy. |
| **D4** | Hybrid outline weight | **Three-tier 1 px system:** outline-less Tier 1 walkable ground; 1 px material-colored Tier 2 foliage/props/buildings; 1 px `ink:3` exterior + upper-left directional sel-out (`L ≤ 0.50`) + colored/broken internal seams on Tier 3 actors. |
| **D5** | UI kit & accessibility | **Repaint Sproutlands UI** into parchment/wood storybook style; enforce **WCAG 2.2 AA (≥ 4.5:1 text / ≥ 3.0:1 UI)** and SC 1.4.1 non-color-only states. |
| **D6** | *Little Witch in the Woods* closeness | Borrow warmth, chibi grammar (§7.1), and hand-dressed density; never copy assets, characters, hats, costumes, or layouts. |
| **D7** | Animation timing engine | Drive uneven millisecond holds via **`AnimationPlayer`** (or equal-duration duplicated frames) to prevent Godot 4.7+ `AnimatedSprite2D` hold truncation; reserve `AnimatedSprite2D` for equal-duration ambient loops. |
| **D8** | AI post-processing contract | Binary alpha cutout on shared bbox → non-averaging (`mode` / contrast-aware) or premultiplied `box` downscale → dither-free ramp-scoped **OKLab** quantization → **4-neighbor majority despeckle** → Aseprite polish → automated `validate_lgd_art.py` gate. |

*Status: v0.4 — synced to Master Palette v2 and upgraded with quantitative OKLab tiers, hybrid sel-out, pixel-craft hygiene, 48 px chibi budgets, Godot 4.7+ animation timing policy, Dual-Grid/extrusion math, WCAG 2.2 tokens, and 5-stage AI-to-Aseprite SOP.*
