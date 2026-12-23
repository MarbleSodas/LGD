---
title: "LGD — Art & Style Guide (Outline + Chibi Character Grammar)"
project: LGD
status: decisions-locked
date: 2026-12-22
updated: 2026-12-22
baseline_commit: "12b4bce"
inspired_by: "Little Witch in the Woods (cozy storybook pixel art)"
palette:
  - assets/palette/master_palette.png
  - assets/palette/master_palette.json
  - assets/palette/master_palette.gpl
companion_docs:
  - docs/GDD.md
engine: "Godot 4.7, GL Compatibility, GDScript"
---

# LGD — Art & Style Guide (v0.3)

> [!NOTE] What this is
> The style contract for keeping **generated sprites, animations, and graphics** visually consistent. Decisions D1–D6 (§18) are locked as of 2026-12-22; the master palette is committed under `assets/palette/`. Numbers marked **[AS BUILT]** reflect the repository at `12b4bce`. v0.3 adds the **chibi character grammar** in §7.1 (borrowed from *Little Witch in the Woods*' proportions, never its sprites).

> [!IMPORTANT] Locked in one breath
> **32×32 world grid · 32×64 character sprite canvas · chibi actors (2–2.5 heads tall: oversized head, big low-set eyes, compact body, stubby limbs, mitten hands, chunky rounded hair) · 4 directions (down/left/right/up) on actors only · locked palette in `assets/palette/` · uniform 1 px coloured outline everywhere · repaint the Sproutlands UI into LGD's storybook look · borrow Little Witch in the Woods' warmth and chibi shape language, not its assets.**

---

## 1. Purpose & how to use this document

- One source of truth for anyone (human or image model) producing art for LGD.
- Written for **asset generation first**: every rule should be checkable against a PNG before it enters the repo.
- When a rule and an existing asset disagree, log it under §18 rather than silently matching the old asset.

**Three checks for every new asset**
1. Does it belong to the same world as the last asset? (palette, line weight, light direction)
2. Does it read clearly at 1× on the 1024×512 reference canvas?
3. Does it serve the GDD tone — warm, handmade, quietly maintained? (Never loud, never grim.)

---

## 2. Visual north star

**In one line:** *a warm, handwritten storybook diorama — a small world that looks cared for, not wild.*

| # | Pillar | What it means visually | Design test |
|---|---|---|---|
| **A1** | Cozy storybook | Chibi proportions (big head, small body, stubby limbs, big readable shapes), rounded silhouettes, earthy warm neutrals, gentle detail density | Does it feel safe to stand next to — and does it read as a soft little storybook character? |
| **A2** | Hand-made, quietly maintained | Tidy spacing, crisp edges, small signs of care (oiled machine, swept path) | Can you tell someone tends this place? |
| **A3** | Readable at living-room distance | Strong value grouping, clear functional silhouettes over texture noise | Do you know what it is in 0.5 s? |
| **A4** | Soft daylight, soft night | Warm upper-left key light; cool, low-saturation shade | Does every material respond to the same sun? |
| **A5** | Nothing is decorative | Oddities (grid, maker's mark, clean Processor) are deliberate clues, not noise | If it looks special, why is it special? |

---

## 3. Reference & borrowing rules

**Primary touchstone:** *Little Witch in the Woods* — borrow its **feeling and its chibi character grammar**, not its sprites.

| Borrow | Do not copy |
|---|---|
| Warm muted palette with cream/olive/plum accents | Specific characters, hats, creatures, or icons |
| **Chibi character proportions and shape language:** oversized rounded head (~40–45% of sprite height), big low-set expressive eyes, compact torso, short stubby limbs, simplified mitten hands, small rounded feet, chunky soft hair masses, simplified faces, oversized handheld props (see §7.1) | Ellie's witch hat, hairstyle, outfit, face design, or any specific *Little Witch in the Woods* character, creature, or costume |
| Chunky, friendly proportions and soft silhouettes | Its exact tile art or UI frames |
| Dense, hand-dressed environments that stay readable | Its lighting setups 1:1 |
| Storybook UI framing (parchment, wood, stitched edges) | Its logos, fonts, or interface layouts |
| Gentle particle life (leaves, motes, fireflies) | Its specific VFX sprites |

**Secondary tonal references:** *Stardew Valley* (tile clarity), *A Short Hike* (soft warmth), *Cozy Grove* (hand-drawn texture).
**Avoid:** glossy mobile-game gradients, high-saturation neon, grimdark desaturation, chunky 3D-like shading, realistic textures.

---

## 4. Canvas & technical baseline

| Subject | Bound | Notes |
|---|---|---|
| World / ground tile | 32×32 px | Everything snaps to this grid (GDD §3.7) |
| Characters (Vera, Glider, rat, NPCs) | **32×64 px canvas generally** | Feet anchored at bottom-centre; occupies 1 tile wide × 2 tiles tall visually |
| Small creatures, items, crops | 32×32 px | May sit inside a 32×64 character canvas if animated as an actor |
| Buildings / tall props | Multiples of 32 px | One sprite or assembled pieces; grid-aligned footprint |
| Item icons | 32×32 px | 2 px transparent padding, same outline weight |

| Topic | Rule | Status |
|---|---|---|
| Reference viewport | 1024×512; window 1152×648; `canvas_items` + `expand` | [AS BUILT] |
| World grid | **32×32 px** tiles; everything snaps to it | [AS BUILT] GDD §3.7 |
| Texture filter | Nearest (`default_texture_filter=0`); never override per sprite | [AS BUILT] |
| Pixel snap | `snap_2d_transforms_to_pixel` + `snap_2d_vertices_to_pixel` on | [AS BUILT] |
| Alpha | Binary/hard alpha for sprites; no semi-transparent soft edges | Locked |
| Sheet format | PNG, lossless, sRGB, no mipmaps | [AS BUILT] |
| Character sheets | 32×64 cells; 4 columns × 4 rows (see §10) | Locked |
| Prop / tile sheets | 32×32 cells or native-size single sprites; horizontal frame strips for animated props | Locked |
| Animation data | Godot `SpriteFrames` `.tres` in `resources/animations/` | [AS BUILT] |
| Pixel density | One logical pixel = one screen pixel pre-stretch; no sub-pixel animation | Locked |

> [!NOTE] D1 resolved — character canvas
> Standardise on **32×32 world cells** with **32×64 character canvases** (feet at bottom-centre). The existing `generated_64x64/` sheets and the live `hana_sprite_frames.tres` / `glider_sprite_frames.tres` are legacy; the `generated_16x32_v2/` sheets are too small for the general character standard. Migrate animation resources in a dedicated art pass (see §17/§18).

---

## 5. Palette & colour rules

### 5.1 Structure (locked)
- **One shared master palette**, committed and locked at:
  - `assets/palette/master_palette.png` — visual swatch sheet (rows = ramps, columns = light → dark)
  - `assets/palette/master_palette.json` — canonical machine-readable lock (names, usage, 5 steps per ramp)
  - `assets/palette/master_palette.gpl` — GIMP/Aseprite/Photoshop-importable ramp list
- **5 steps per ramp** (index 0 = highlight → index 4 = deepest shadow). Do not invent extra steps; reuse or mix adjacent ramps.
- **Warm hue-shifted ramps:** highlights shift toward yellow/cream, shadows shift toward plum/teal — never grey-only and never pure black `#000000` or pure white `#FFFFFF`.
- **Value first:** every sprite must read as a single grayscale thumbnail before colour is added.
- **Saturation hierarchy:** characters & interactables slightly more saturated than ground/canopy; backgrounds stay muted.
- **Outlines:** uniform **1 px coloured outline** in every world sprite, building, prop, and UI icon (D4); use ink `#2E2019` or the ramp's darkest step relative to the material. Equal weight everywhere — no thicker 2 px building outlines, no outline-less sprites.

### 5.2 Locked ramps (light → dark)
Full hex values live in `assets/palette/master_palette.json`; visual reference in `master_palette.png`.

| Ramp | Role | Steps (light → dark) |
|---|---|---|
| Parchment | UI panels, paper, cream highlights, cloth | `#FFF8E7` `#F5E3BE` `#E2C48D` `#C29A63` `#96724A` |
| Wood | Buildings, tools, furniture, frames | `#D9A05B` `#B57A47` `#8A5635` `#5E3A26` `#3B2419` |
| Meadow | Grass, crops, sunlit foliage | `#C7D98C` `#9DBE6B` `#749F54` `#4F7845` `#33523A` |
| Forest | Canopy shade, hedges, deep leaves | `#6E9A72` `#4D7A63` `#355A50` `#27403D` `#1B2C30` |
| Stone | Rock, clay, paths, ruin stone | `#E0D6C3` `#C4B7A1` `#9E917C` `#786C5E` `#524A43` |
| Water | Creek, puddles, blue shadow accents | `#D6EFE4` `#A5D6CB` `#70B2B0` `#4A8590` `#335C70` |
| Plum | Dusk, cool shadows, night accents | `#D1B3CC` `#AC8BAE` `#846A90` `#5E4D72` `#3F3457` |
| Gold | Ready sparkles, fireflies, warm accents | `#FFF2C2` `#FFD98A` `#F5B85A` `#D98E3F` `#A6632F` |
| Berry | Ripe fruit, rare blooms, rose accents | `#F5C6C0` `#D98A8A` `#B85C6E` `#8E4157` `#632C40` |
| Skin | Vera and human skin tones | `#FFE6CC` `#F4CBA4` `#DCA57B` `#B87F60` `#8C5C48` |
| Hair | Vera's hair, dark plum locks | `#7A6A88` `#5E5070` `#463C58` `#332C44` `#241F31` |
| Russet | Glider fur, leather, autumn accents | `#F0C18C` `#D6945B` `#B06B3F` `#824B2F` `#583023` |
| Rat | Rat helper body, neutral cloth, fur | `#D2C6B9` `#AD9F92` `#88796E` `#635750` `#443C39` |
| Metal | Clean Processor metal, oiled parts | `#F1F5F6` `#CEDADF` `#A3B6BF` `#778C98` `#50616C` |
| Ink | Outlines, UI text, dark anchors | `#5A4538` `#46352B` `#3B2A20` `#2E2019` `#211713` |

> [!CAUTION] Palette lock
> Changing `master_palette.json` is a deliberate style decision, not a per-asset tweak. When a new material is genuinely needed, extend the palette as a reviewed ramp and keep the 5-step/light→dark convention.

### 5.3 Semantic colour rules
- **Warm light = safe / harvestable / ready.** Use gold/cream glints sparingly.
- **Cool/dim = asleep, unwatered, shade, night.** Never use red as a failure state.
- **Processor is the exception:** `metal` ramp + oiled highlights, visibly distinct from the rustic world (GDD §3.7).
- Time-of-day tints come from `CanvasModulate`, not baked into sprite palettes (GDD §4.4).

---

## 6. Form, line & silhouette language

- **Top-down 3/4 view** (GDD world); characters show face + front, buildings show front + roof.
- **Silhouette-first:** each object type has a recognizable outline: round = plant/organic, square = built/storage, jagged = wild edge.
- **Chunky chibi proportions (locked):** characters are roughly 2–2.5 heads tall within a **32×64 px canvas** — the head is ~40–45% of the drawn sprite height, wider than the shoulders, with oversized hands/feet and short limbs for charm and readability at 32 px tiles. Full grammar in §7.1.
- **Outline weight (locked):** uniform **1 px** coloured outline on every sprite, building, prop, and UI icon; never vary weight by asset size.
- **Detail budget:** small sprites 3–5 colour clusters max; buildings one focal detail + quiet fill; avoid noisy 1-px checker textures.
- **Corners & curves:** gentle rounded corners and soft bevels; no razor-sharp industrial geometry except the Processor.
- **Grounding:** every world object gets a contact shadow (soft, cool, lower-right-opposite key) and sits on the grid.
- **Scale table (locked):** 1 tile = 32×32 px; characters use a 32×64 px sprite canvas with feet at bottom-centre; Vera, Glider, rat and human NPCs fit inside that canvas (rat may use 32×32 if simpler); item icons 32×32 px; crops fit ≤1 tile unless multi-tile by design; buildings snap to 32 px multiples.

---

## 7. Character styling

| Subject | Identity cues | Palette notes |
|---|---|---|
| **Vera** | 12-year-old girl; cream/white sleep dress, long dark-plum hair, small, curious, calm | Soft skin warm, hair plum-brown, dress cream; keep her the brightest figure on screen |
| **Glider** | Flying-squirrel cover; warm russet/tan fur, cream belly, expressive tail, slightly guarded eyes | Honey/russet + cream; subtly richer saturation than background fauna; readable silhouette with tail |
| **Rat** | Helper mechanism, not a pet; chunky body, backpack/harness, no sad expressions | Earthy grey-brown, tiny metal/leather accents; never cute-ified with big wet eyes |
| **Father (later)** | Beaver builder: broad, patient, work-worn, tooth/timber motif | Deep wood browns, tool-leather; only when story reaches him |

**Character rules (locked)**
- All characters use the **32×64 px sprite canvas**; feet sit at bottom-centre so the sprite overlaps the tile above naturally. Rat may use a 32×32 canvas if its silhouette is clearer.
- Faces readable at smallest size: 2–3 px eyes, minimal mouth, expression through brow/eye shape + body pose.
- **4 directions: down / left / right / up — do not mirror side sprites.** Draw left and right separately so props, hair, and held items stay correct.
- **Most art does not need directional sets.** Only the player, Glider, rat, and other moving actors get 4-direction sheets; static props, buildings, crops, VFX, and UI icons use a single view (or their needed animation frames only).
- Idle = gentle 1–2 px breathing/tail sway; never static mannequin.
- Hand-authored consistency beats generative variance: keep model/prompt seeds and reference sheets (§14).

### 7.1 Chibi character grammar (locked)

> [!IMPORTANT] Chibi read
> Every actor in LGD reads as a small, soft, toy-like storybook character: **a big rounded head on a compact body with short stubby limbs**. Borrow the proportion grammar and shape language of *Little Witch in the Woods* — never its characters, hats, costumes, or sprites. If a pose or asset would look natural in a 7–8-head realistic figure, it is off-style.

| Aspect | Rule |
|---|---|
| **Head-to-body ratio** | 2–2.5 heads tall total. Head ≈ **40–45% of the drawn sprite height** (about 22–26 px of the ~52–56 px figure inside the 32×64 cell) and **wider than the shoulders**. Head + hair is the largest, simplest shape in the silhouette. |
| **Face** | Big, wide-set eyes placed **low** on the face (roughly 55–60% down the head) to leave a large forehead for bangs. At 1× each eye is a 2–3 px dark-ink shape with one 1 px cream highlight; brows are 1–2 px marks; mouth is 1 px (minimal); nose is omitted or a single shadow pixel. Expression comes from eye shape and brow angle, not extra pixels. Optional 1–2 px berry-ramp blush, used sparingly. |
| **Hair** | 2–4 chunky rounded locks forming a big framing mass, bangs in simple shapes, soft rounded tips, one upper-left highlight band and one lower-right deepest-shadow band. No thin wispy strands, no strand-by-strand linework. |
| **Torso & limbs** | Narrow shoulders (roughly half the head width), compact torso, short tapered arms ending in **simplified rounded mitten hands** (3–4 px, no separate fingers at 1×), short legs (~25–30% of sprite height) with small rounded feet. No visible elbow/knee anatomy, no muscular or elongated limbs. Dresses/coats flare softly like a bell (gentle A-line) and hide the hips. |
| **Silhouette** | Rounded bell/teardrop mass: head + hair + body read as one soft blob with one recognizable cue per character (Vera's long plum hair and cream hem, Glider's tail, rat's pack). Fill the sprite solid at 1× and it must still be identifiable. |
| **Chibi prop scale** | Handheld tools and harvest items are slightly oversized relative to the small hands (**about +25–40%**, still snapping to world grid/tile rules) so they read at 1×. One focal detail per item, never busy. |
| **Chibi motion** | The oversized head leads the action and settles 1 px after the body; hair and hem follow through with 1–2 px lag. Walk cycles use short small steps, small arm swings (2–3 px), and at most 1–2 px bob; idle raises head + shoulders 1 px. Anticipation/settle holds are allowed, but no rubbery squash-and-stretch, no sub-pixel drift; grounded feet stay on the baseline. |
| **Never** | Realistic 7–8-head anatomy; long legs or tiny heads; detailed fingers, noses, or anatomically drawn knees/elbows; glamorous anime proportions; noodle-thin limbs; outlined-every-strand hair; copying *Little Witch in the Woods* hats, outfits, faces, or cast. |

**Apply by subject (existing subjects, restated in chibi terms):**
- **Vera:** oversized round head framed by a chunky long-plum hair mass, low wide eyes (2–3 px, calm and curious), tiny mouth, small mitten hands and bare rounded feet; cream bell-shaped sleep dress with one quiet hem detail. She is the brightest figure on screen. Always reads as small and gently out of place in the big tidy world.
- **Glider:** chunky round squirrel body with a big expressive tail, slightly oversized relative to her torso; oversized head with low-set guarded eyes and rounded cheeks; cream belly, russet fur; tiny mitten paws.
- **Rat:** compact rounded barrel body with oversized backpack/harness (chibi prop scale), short stubby legs, tiny dark dot eyes — no big wet eyes, no sad expression; reads as a sturdy little mechanism, not a mascot.
- **Father (later):** same chibi head ratio as everyone, taller only through torso/coat mass, broad soft shoulders, oversized builder's hands/mittens; deep wood-browns and tool-leather.

---

## 8. Environment & tiles

- **Tile grammar:** 32×32 base tiles; 2–4 variants per ground type to avoid visible repetition; grass/dirt/stone share edge softness.
- **Regions have visual identity** (GDD §4.2):
  - Home Meadow — warm cream-green, dandelions, tidy plot.
  - Wetstone Creek — cool grey-blue water, wet stone, reed bands.
  - Shade Grove — deep canopy, mushroom rings, plum/teal shadow.
  - Windward Rise — exposed stone, wind-blown grass, wide sky feel.
  - Quiet Ruin — manufactured salvage, damp overgrowth.
- **Clutter density:** small ground decals (flowers, pebbles, leaves) fill empty tiles but never obscure interactables.
- **Layering:** ground layer → decals → Y-sorted objects/characters → canopy overlay → weather/VFX → UI. Tall props respect Y-sort pivot at base.
- **Edges are natural blockers** (creek, hedge, fallen log, fog), never invisible walls.

---

## 9. Lighting, time & weather

- **Key light:** baked upper-left, warm (`#FFF3D6`-ish); shadows lower-right, cool and low-saturation.
- **Shading style:** 3–4 value bands per material, soft form shading; dappled canopy light as sparse cream dabs.
- **Time bands** (GDD §4.4) applied via low-saturation `CanvasModulate`: Dawn `#FFE3C8`, Morning `#FFF6E6`, Midday `#FFFFFF`, Golden `#FFD9A0`, Dusk `#C9A6C8`, Night `#6E7FA8`. Sprites must stay readable under all six.
- **Weather:** overcast = slight desaturation; rain = streak particles + puddle decals; wind = leaf drift; mist = fog overlay (Phase 1). No weather sprite should introduce new base palette colours.
- **Special lighting:** window glow, fireflies, Processor oil sheen are additive/small; avoid bloom-heavy modern effects under GL Compatibility.

---

## 10. Animation guidelines

| Topic | Guidance |
|---|---|
| Character sheet layout (locked) | One action per sheet; **4 columns × 4 rows** of **32×64 px cells**; rows = **down / left / right / up**; columns = frames 0–3 (unused cells transparent) |
| Static / prop sheets | Single sprite at native size, or horizontal frame strip on 32×32 grid; no direction rows unless the prop genuinely animates in multiple directions |
| Existing sheets | `generated_64x64/` and current 5-row layouts are legacy — keep until the animation pass replaces them with 32×64, 4-row sheets |
| Idle | 2–4 frame loop, breathing / hair / tail / leaf sway; 4–6 fps |
| Walk | 4-frame loop per direction (one row), clear contact/pass poses; ~8 fps (matches current `walk_*` speed 8) |
| Action/tool | Anticipation (1–2 f) → action (1–2 f) → settle (1–2 f), 8–12 fps, readable silhouette changes |
| Harvest / collect | 1–2 px squash/bounce + sparkle frame; match GDD 0.3–2 s action beat |
| Timing | Snappy, cozy, no rubbery tweening; hold key poses; loop seamlessly (first ≠ duplicate last frame). Chibi follow-through: head leads, hair/hem lag 1–2 px; keep small steps and small arm swings (§7.1) |
| Technical | No rotation/scaling blur, no sub-pixel drift, keep pivot at feet bottom-centre, keep frame bounds consistent |
| Naming | `idle_down`, `idle_left`, `idle_right`, `idle_up`, `walk_down`, `walk_left`, `walk_right`, `walk_up`, … (matches existing `.tres` naming style) |

> [!TIP] While animating
> Check the loop in a strip/contact sheet first (readable silhouettes), then in Godot with nearest filtering at 1×.

---

## 11. VFX & particles

- **Palette:** reuse master palette + gold/cream accents only.
- **Signature beats:** harvest glint, soil dust puff, water droplets, leaf drift, firefly motes, gentle sparkle on ready crops.
- **Shape language:** chunky pixels, short lifetimes, few particles; never dense screen-filling bursts.
- **Readability:** VFX lives in the upper layer, never hides interaction targets or UI text.
- **Weather particles** stay behind UI and softly ambient; no lightning/thunder or punishing visuals.

---

## 12. UI & icons — Sproutlands repaint (locked: D5)

> [!IMPORTANT] Direction
> The Sproutlands kit (`assets/sproutlands/`, `themes/sproutlands_ui_theme.tres`) is **placeholder UI to be repainted** into LGD's storybook style. Do not add new screens that rely on raw Sproutlands art as final; repaint surfaces and frames incrementally and keep the existing component layout/9-patch structure working while doing it.

**Target UI look**
- **Materials:** warm parchment panels (`parchment` ramp), wood/ribbon trim (`wood` ramp), stitched or pressed-leaf accents; handmade book feel rather than glossy tech.
- **Outline weight:** same uniform **1 px** coloured outline as world sprites (`ink` `#2E2019`) on every frame, button, slot, and icon.
- **Colour roles:** panel fill `#FFF8E7`/`#F5E3BE`, frame/trim `#8A5635`/`#5E3A26`, body text `#3B2A20`, secondary text `#5A4538`, focus/highlight `#FFD98A`/`#F5B85A`, selected slot with `meadow`/`gold` accent; no raw reds.
- **Fonts:** keep `friendlyscribbles.ttf` for titles/buttons and `pixelFont-7-8x14-sproutLands.ttf` for body/numbers (GDD §6.3: 8×14 body text, 3 lines max) unless a later typography pass replaces them.
- **9-patch discipline:** preserve grid-aligned margins (current button margins 8 px; check each repainted frame at 1×); pixel-crisp at integer scale; no filtered edges.
- **Icons:** 32×32 px on transparent background, 2 px padding, consistent 1 px outline and upper-left light; distinct monochrome silhouettes.

**Repaint queue (track per component)**
- [ ] Theme buttons: normal / hover / pressed / disabled / focus
- [ ] Inventory & build-menu slots: normal / hover / selected
- [ ] Panels: inventory, container, build menu, processor, rat manager, pause, dialogue
- [ ] Dialogue box: frame, nameplate, portrait border, continue indicator
- [ ] Buttons/icons: action buttons, tabs/categories, skill/progress bars, floating text plate
- [ ] Cursor/pointer, speech bubbles, weather icons, toasts/prompts
- [ ] Keep functional tests passing; check every repainted screen at 1024×512 and 1152×648

---

## 13. Diegetic consistency — "the maintained world"

Visual tells that must stay consistent across all art (GDD §3.7, §4.6, §5):
- **The grid:** objects sit on 32 px cells; tidy alignment is part of the look.
- **The Processor:** clean/oiled metal, deliberate highlights, never overgrown or weathered; 3-pixel beaver-tooth notch on casing.
- **Maker's mark:** same 3 px notch repeated on field-note bindings and ruin salvage.
- **Regrowth:** wild nodes look fresh and replenished, not decayed.
- **Field notes:** warm paper, adult handwriting feel; never restyled as modern UI cards.

---

## 14. Generation workflow & prompts (for AI-assisted assets)

1. **Reference pack:** always generate from a locked reference set — `assets/palette/master_palette.png`, 1 Vera/Glider sheet on the 32×64 canvas, 1 environment board, 1 repainted UI sample.
2. **Prompt template:** subject + action/frame + direction (`down/left/right/up`, only when the asset is an actor) + style descriptor ("cozy storybook pixel art, chibi proportions (big rounded head ~40–45% of height, big low-set eyes, compact body, short stubby limbs, mitten hands, chunky rounded hair locks), chunky silhouette, warm upper-left light, 1 px coloured dark-brown outline, muted earthy palette, parchment/wood/meadow, hard pixels, transparent background, 32×64 character cell" or "32×32 tile cell") + sheet layout (4 columns × 4 rows for character actions; cell size 32×64) + negative prompt ("no blur, no anti-aliasing, no gradients, no photoreal, no realistic anatomy, no long legs, no tiny head, no thin limbs, no wispy hair strands, no text, no neon, no 3D render, no pure black").
3. **Post-process:** nearest-neighbor reduction, hard alpha threshold, **quantise strictly to `master_palette.json` ramps**, verify 32×32 grid alignment and 32×64 character canvas; retain source master separately.
4. **Validation before commit:** 1× view on 1024×512, check against §16 checklist, import with nearest filter, verify `.import` has no mipmaps/compression.
5. **Folder pattern:** `assets/<category>/generated_<WxH>[_vN]/` with a short README recording cell size, columns/rows, palette version, and source master provenance (mirrors current `generated_16x32_v2/README.md`).

---

## 15. File & naming conventions

| Item | Convention |
|---|---|
| Folders | `assets/palette/`, `assets/world/`, `assets/characters/`, `assets/objects/{items,plants,buildings}/`, `assets/player/`, `assets/sproutlands/` (UI kit, pending repaint), `resources/animations/` |
| Palette | `assets/palette/master_palette.{json,png,gpl}` — canonical names and steps; do not hand-pick off-palette hexes |
| Sprites | snake_case; character sheets `<name>_<action>_sheet_<cellW>x<cellH>.png` (e.g. `girl_walk_sheet_32x64.png`); props PascalCase currently (exceptions stay until a planned migration) |
| Sheets | One action per sheet; character grids 4×4 on 32×64 cells; prop strips documented in folder README |
| Sources | `source_masters/` kept for generated art, never loaded by the game |
| Godot files | Never hand-edit `.godot/`; commit `.import` and `.uid` files; keep `uid://` references stable |
| Attribution | Record source/date/generator per generated batch in folder README |

---

## 16. Acceptance checklist (per asset / batch)

- [ ] Palette strictly from `assets/palette/master_palette.json`; no stray saturated colours; no pure black/white
- [ ] Uniform 1 px coloured outline on every sprite, building, prop, and UI icon
- [ ] Key light upper-left; shadows cool, lower-right
- [ ] Reads clearly at 1×; silhouette distinct from neighbours
- [ ] Binary alpha; no blur/AA/fringing; nearest filtering respected
- [ ] Characters fit 32×64 canvas with feet bottom-centre; actors provide all 4 directions (down/left/right/up) with no mirrored side; non-actors use only needed views/frames
- [ ] Chibi read holds (§7.1): head ≈40–45% of drawn height, wider than shoulders; big low-set 2–3 px eyes; compact torso, short limbs, mitten hands, small feet, chunky rounded hair; no realistic anatomy
- [ ] Loops seamless; frame timing matches table in §10
- [ ] Consistent scale against reference set (Vera, Glider, rat, cottage)
- [ ] UI asset: matches repainted LGD storybook look (parchment/wood/ink), frame weight, font size, margin, 32×32 icon padding
- [ ] No lore contradictions (Glider never named mother; rat never emotional; Processor always clean)
- [ ] Source master + README recorded; `.import` verified in Godot

---

## 17. Planned appendices (later passes)

- **A. Master palette swatch sheet** — ✅ locked: `assets/palette/master_palette.png` + `master_palette.json` + `master_palette.gpl`
- **B. Character model sheets** (Vera, Glider, rat, father) on the 32×64 canvas, 4-direction turnarounds
- **C. Tile/autotile atlas manifest** and region sample boards
- **D. UI component gallery** for the repainted storybook UI (exact margins and font sizes)
- **E. Prompt library** (validated prompt presets per asset class)
- **F. Before/after exemplars** of in-style vs off-style assets
- **G. Legacy migration notes**: replace 64×64 character sheets + 5-row SpriteFrames with 32×64 4-row sheets; repaint UI queue in §12

---

## 18. Decisions log (locked 2026-12-22)

| ID | Decision | Locked choice |
|---|---|---|
| **D1** | World cell vs character canvas | **32×32 px world cells; 32×64 px character sprite canvas generally**, feet bottom-centre. Retire 64×64 sheets; 16×32 v2 is below the general character standard. |
| **D2** | Direction count | **4 directions: down / left / right / up, no mirroring** for actors that need direction sets; most props, buildings, crops, VFX, and icons need only single-view art. |
| **D3** | Palette lock | **Yes** — committed `assets/palette/master_palette.png`, `master_palette.json`, `master_palette.gpl` (15 five-step ramps light → dark, ink outline `#2E2019`). |
| **D4** | Outline weight | **Equal weight everywhere** — uniform 1 px coloured outline on small sprites, buildings, props, and UI icons. |
| **D5** | UI kit | **Repaint Sproutlands UI** into LGD's storybook look; current kit is placeholder pending repaint queue in §12. |
| **D6** | *Little Witch in the Woods* closeness | **Recommended balance** — borrow palette warmth, **chibi character grammar** (§7.1: 2–2.5 heads, head ≈40–45% of height, big low-set eyes, short limbs, mitten hands, chunky rounded hair, oversized handheld props), and hand-dressed detail density; never copy assets, characters, hats, costumes, or layouts. |

**Follow-up implementation tasks (not yet done)**
- [ ] Migrate `resources/animations/hana_sprite_frames.tres` and `glider_sprite_frames.tres` to 32×64, 4-row sheets (`down/left/right/up`, separate left/right frames)
- [ ] Regenerate/output character sheets under `assets/characters/generated_32x64*/` using palette lock
- [ ] Repaint Sproutlands UI per §12 queue
- [ ] Add palette-check step to art validation (e.g. script comparing PNG colours to `master_palette.json`)

---

*Status: v0.3 — decisions locked, palette committed, chibi character grammar added (§7.1). Next art pass: character model sheets (Appendix B) and legacy animation migration.*
