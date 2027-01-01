# Nano Banana prompt — Vera walk sprite sheet (32×64, 4×4)

Target output: `assets/characters/generated_32x64_v1/vera_walk_sheet_32x64.png` (128×256 px game-ready, reduced from a high-res source master).

## Attach these reference images

1. `assets/palette/master_palette.png` — locked 15-ramp master palette (colour source of truth).
2. `assets/characters/generated_16x32_v2/source_masters/girl_walk_master.png` — existing Vera identity reference: use for face, hair, dress design, proportions, and pixel-art feel. Do **not** copy its 5-row layout or its red-outlined pixels; the new sheet is 4 rows on 32×64 cells with the locked palette.

## Prompt (copy everything in the block)

```text
Create a single high-resolution pixel-art character sprite sheet (a source master) for "Vera", the 12-year-old player character of a cozy storybook game, for the WALK animation. Follow every specification exactly.

==================================================
1. REFERENCES
==================================================
- Image 1 is the locked master palette for the entire game. Every colour in this sprite must come from this palette (ramps: skin, hair, parchment, ink; optional tiny accents only from meadow/berry). Never use pure black #000000 or pure white #FFFFFF, no off-palette colours, no gradients.
- Image 2 is Vera's existing identity reference. Preserve her identity exactly:
  • a small 12-year-old girl, calm, curious, quietly practical
  • long dark-plum hair falling past her shoulders with soft gentle waves and a simple fringe/parting
  • warm soft skin
  • a simple cream/off-white sleep dress: short sleeves, knee-length, gentle A-line shape, minimal soft folds, plain hem (no logos, no text, no modern buttons)
  • bare feet (simple and minimal)
  • she must be the brightest, cleanest figure in the scene (Master Palette v2): cream dress (#FFFBF0 / #FAF0D7 / #EDD8B0), skin (#FFF0DF / #FADDC0 / #E8BE9B), hair (#A392B3 highlight / #867599 / #6B5C80 / #524666 / #3D344E deepest).
  • CHIBI proportions (48 px standing budget inside the 32×64 cell): 13 px top headroom, oversized rounded head (~21 px = 43.8% of standing height, 2.29 heads tall, wider than shoulders), big wide-set 2×2 or 2×3 px eyes set low on the face (lower 40% of head) with a single 1×1 px warm-cream highlight (#FFFBF0), tiny rose-brown mouth (never dark ink), no front nose, compact 15 px torso, short chunky limbs (≥ 3 px thick, no 1 px thin limbs), 3×3 or 3×4 px rounded mitten hands (no separate fingers), 12 px stubby legs with small rounded bare feet, and 2–4 chunky rounded hair locks framing the face.
Do NOT copy the reference image's layout, borders, outlines, or extra red rim pixels. Use only the character design and general chunky storybook feel.

==================================================
2. CANVAS, GRID & LAYOUT (CRITICAL)
==================================================
- The sheet is a strict grid of 4 COLUMNS × 4 ROWS = 16 cells, with NO gutters and NO visible grid lines.
- Each cell is a portrait rectangle of aspect ratio 1:2 (final game size 32×64 px). The whole sheet has a 1:2 aspect ratio: 4 cells wide × 4 cells tall = 128×256 final pixels.
- Render the master at a clean integer pixel-art scale: 8× (each logical pixel = an 8×8 block of solid colour), so each cell is 256×512 master pixels and the full sheet is 1024×2048 master pixels. If the canvas aspect ratio forces a slightly different ratio, keep the 4×4 grid perfectly even, centered, and fully visible with flat background margins, and keep every cell's 1:2 proportion.
- Rows are directions, fixed order top to bottom:
  Row 1 = DOWN  (front view, facing the viewer)
  Row 2 = LEFT  (side profile, facing screen-left)
  Row 3 = RIGHT (side profile, facing screen-right)
  Row 4 = UP    (back view, facing away)
- Columns are animation frames 0,1,2,3 from left to right (one seamless 4-frame walk loop per direction).
- In EVERY cell, Vera fits completely inside her cell with at least a 1 logical-pixel (8 master px) clear margin on all sides; no hair, dress, foot, outline, or shadow crosses a cell boundary.
- In EVERY cell, Vera is horizontally centered on the cell's vertical centerline, and her feet sit flat on the same baseline (y = 60 in final 32×64 px, leaving a 3 px contact shadow zone at y = 61..63).
- Character height: 48 logical pixels tall standing inside the 64-pixel-tall cell (13 px top headroom for hair bounce, 21 px head+hair, 15 px torso, 12 px stubby legs = 2.29 heads tall).

==================================================
3. STYLE & PIXEL-ART RENDERING RULES
==================================================
- Art style: cozy storybook pixel art, warm, handmade, quiet, hand-dressed detail density; inspiration: soft storybook warmth and chibi shape language (Little Witch in the Woods / A Short Hike / Cozy Grove feeling) — never copy any existing character, hat, costume, icon, or asset.
- CHIBI character grammar (locked): 2–2.5 heads tall total; the oversized head + hair is the largest, simplest shape in the silhouette and is wider than the shoulders; big low-set eyes; compact torso; short tapered arms and legs; soft bell-shaped dress; no visible elbow/knee anatomy; hair drawn as 2–4 chunky rounded locks with rounded tips (never thin wispy strands). Keep her soft, toy-like, and readable as a solid silhouette at 1×.
- TRUE PIXEL ART, not a painted illustration:
  • every logical pixel is a crisp hard-edged square aligned to the 8×8 master pixel grid; NO anti-aliasing, NO blur, NO soft brushes, NO gradient fills, NO dithering, NO noise, NO sub-pixel offsets, NO mixed pixel sizes, NO "oil painting" smoothing
  • flat colour fills with 2–4 discrete value bands per material (skin, hair, dress) — no continuous shading
  • detail budget: 3–5 colour clusters on the whole character; keep it clean and readable at small size; avoid 1-pixel checker noise
- Outline (three-tier hybrid spec): a 1-logical-pixel (8 master px) coloured exterior outline in ink #4A372E (deepest anchor #3A2B24) on bottom, right, and occluded silhouette edges, with upper-left directly lit crown/shoulder outer pixels optionally stepped 1–2 shades lighter (#665146, still dark enough to read cleanly). Interior seams use colored/broken local shadow hues rather than heavy dark ink (use #4A372E inside only at sharp 3D depth overlaps such as chin over neck or bangs over brow). Never stack two adjacent outlines side-by-side, never use pure black, and never leave L-corner doubles or jagged curves.
- Shading/light: one warm key light from the UPPER-LEFT (10:30 o'clock). Highlights warm cream/yellow-tinted on the upper-left of hair, head, shoulders, dress; cool plum-tinted low-saturation shadows on the lower-right (hair shadow #524666/#3D344E, skin shadow #CC9A7C/#A67862, dress shadow #EDD8B0/#D6B889). Bold clean clusters (≥ 4–6 px), zero pillow shading, zero parallel banding, zero dithering, zero cast shadows onto the background.
- Face: readable at 1× — two 2×2 or 2×3 logical-pixel eyes in dark ink (#4A372E/#3A2B24) with a single 1×1 warm-cream highlight (#FFFBF0) in the upper-left, optional 2×1 px rose blush (#EBABA8), minimal 1–2 px soft rose-brown mouth (never dark ink), soft brows; expression calm, gentle, slightly curious. In the UP row the face is not visible at all (back of head/hair only).
- Silhouette: rounded, soft, readable; chunky oversized head and hands; no sharp angular shapes. Hair has a clear, memorable silhouette with soft wave tips and one or two small locks.
- Grounding: a small, tight cool contact shadow directly under her feet (2–3 logical pixels tall, plum/ink tone at edge of the soles and shifted slightly lower-right) — identical size and placement in every frame and never crossing cell borders.

==================================================
4. WALK ANIMATION — FRAME-BY-FRAME (ROWS 1–4)
==================================================
All four rows are the SAME girl, same height, same design, same colours, same outline weight, same baseline; only direction and gait phase differ. The 4 frames must loop seamlessly (frame 3 flows back into frame 0; frame 0 and frame 3 must not be identical copies). This is a classic 4-frame walk cycle for an 8 fps cozy pixel-art game: frame 0 and frame 2 are contact poses, frame 1 and frame 3 are passing poses. Clear contact and passing silhouettes; snappy and grounded, no rubbery tweening, no foot sliding. Maximum vertical body bob = 1–2 logical pixels (body highest during passing frames 1 and 3, lowest at contact frames 0 and 2). At contact, the grounded foot sits flat on the shared cell baseline. Arms swing gently opposite the legs (amplitude small and cozy, about 2–3 logical px at the hand). Long hair trails the motion with 1–2 logical px of lag and a tiny side sway; cream dress hem swishes 1–2 logical px. Face stays calm and softly curious in every frame (no expression changes). In all 16 cells she fits fully inside the cell, centered, feet within 1–2 logical pixels of the cell bottom edge, nothing crossing a cell border.

Row 1 — DOWN (front view, facing the viewer, walking toward the camera). Remember: in a front view her right side is on the viewer's LEFT, and her left side is on the viewer's RIGHT.
- Frame 0 (contact): her right foot steps forward toward the viewer (on the viewer's left) with heel down; her left foot is back with toe touching the ground; her left arm swings gently forward, her right arm swings back; dress hem and hair tips lag slightly behind.
- Frame 1 (passing): her left leg passes under her body with a softly bent knee, her right leg straight and supporting; body rises 1 logical px; arms pass near neutral at her sides; hair lifts 1 px.
- Frame 2 (opposite contact): her left foot steps forward toward the viewer (on the viewer's right) with heel down; her right foot is back with toe touching; her right arm swings gently forward, her left arm swings back; hem and hair trail to the opposite side by 1 px.
- Frame 3 (opposite passing): her right leg passes under her body, her left leg straight and supporting; body rises 1 logical px; arms near neutral; hair settles 1 px. Loop back into frame 0.
Feet make small, readable steps; no wide leg scissor or lunging; the face stays front-facing, calm, eyes open.

Row 2 — LEFT (true left-facing profile, walking toward screen-left; her left side faces the viewer and her near arm is her left arm):
- Frame 0 (contact): her near (left) leg reaches forward to screen-left with heel down; her far (right) leg pushes back to screen-right with heel lifted and toe on the ground; her near (left) arm swings back to screen-right, her far arm swings forward; hair and dress hem stream gently to the right (behind her) by 1–2 px.
- Frame 1 (passing): her far (right) leg swings forward under her body with a softly bent knee; her near (left) leg is straight and supporting; body rises 1 logical px; near arm passes near neutral; hair and hem settle slightly.
- Frame 2 (opposite contact): her far (right) leg reaches forward to screen-left with heel down; her near (left) leg pushes back to screen-right with heel lifted; near arm swings forward to screen-left; hair and hem trail right again.
- Frame 3 (opposite passing): her near (left) leg swings forward under her body, far leg straight and supporting; body rises 1 logical px; near arm near neutral; loop into frame 0.
One 2–3 px eye and a small nose bump are visible in profile; back of hair mass sits behind her to the right. Drawn as a true left-facing profile.

Row 3 — RIGHT (true right-facing profile, walking toward screen-right — DO NOT horizontally mirror the left row):
- Same 4-frame walk-cycle timing, redrawn correctly facing screen-right. Her right side faces the viewer and her near arm is her right arm; hair mass falls behind her to the LEFT (screen-left) and streams left by 1–2 px; dress hem trails left.
- Frame 0 (contact): her near (right) leg reaches forward to screen-right with heel down; her far (left) leg pushes back to screen-left with heel lifted and toe on the ground; near (right) arm swings back to screen-left, far arm swings forward.
- Frame 1 (passing): her far (left) leg swings forward under her body with a softly bent knee; her near (right) leg is straight and supporting; body rises 1 logical px; near arm passes near neutral.
- Frame 2 (opposite contact): her far (left) leg reaches forward to screen-right with heel down; her near (right) leg pushes back to screen-left with heel lifted; near arm swings forward to screen-right.
- Frame 3 (opposite passing): her near (right) leg swings forward under her body, far leg straight and supporting; body rises 1 logical px; near arm near neutral; loop into frame 0.
Visibly different from the left row: profile faces right, hair falls left, arm and dress folds are on the correct side; hair parting/fringe and asymmetric details match the same girl turned around. No horizontal flipping of the left row.

Row 4 — UP (back view, facing away, walking away from the camera):
- Same 4-frame cycle seen from behind: long dark-plum hair covers the back of the head and falls over the cream dress; no face, no eyes, no mouth. Alternating heel lifts and legs swing visibly below the dress hem; slight shoulder counter-rotation; hair sways 1 px with the gait.
- Frame 0 (contact): her left leg steps forward (mostly hidden under the hem), her right foot is back with heel lifted so the sole shows; her left arm swings back, right arm forward (arms mostly hidden by the hair and dress, only small hand hints).
- Frame 1 (passing): her right leg swings forward under the hem, body rises 1 logical px; arms near neutral; hair lifts 1 px.
- Frame 2 (opposite contact): her right leg steps forward, her left foot is back with heel lifted showing the sole; right arm back, left arm forward.
- Frame 3 (opposite passing): her left leg swings forward under the hem, body rises 1 logical px; arms near neutral; hair sways back 1 px; loop into frame 0.
Feet stay on the same baseline; the back view is consistent with the front-view design (same hair length, same dress hem, same colours, same outline weight).

==================================================
5. BACKGROUND & PRESENTATION
==================================================
- Background: ONE perfectly flat, uniform, saturated chroma-key magenta #FF00FF filling the entire canvas behind the character. No gradient, no texture, no vignette, no transparency checkerboard, no paper grain.
- No grid lines, no cell borders, no frames, no labels, no numbers, no title, no arrows, no text, no watermark, no signature, no UI, no scenery, no ground plane, no props, no extra characters, no decorative border.
- All 16 cells evenly spaced on the exact 4×4 grid; every figure identical in scale and centered consistently.

==================================================
6. AVOID / NEGATIVE
==================================================
No anti-aliasing, no blur, no soft edges, no gradients, no photorealistic rendering, no 3D render, no glossy highlights, no neon or oversaturated colours, no pure black, no pure white, no off-palette colours, no modern clothes, no hats, no bags, no shoes that are not in the reference, no wings, no text/letters/numbers, no logos, no frame lines, no grid lines, no drop shadows on the background, no cropped body parts, no characters crossing cell borders, no mirrored left/right rows, no duplicate frames, no extra fingers, no extra limbs, no large motion, no facial expression changes beyond gentle calm, no semi-transparent pixels, no realistic 7–8-head anatomy, no long legs, no tiny head, no long thin limbs, no detailed fingers or noses, no wispy strand-by-strand hair, no glamorous anime proportions.

==================================================
7. FINAL SELF-CHECK BEFORE OUTPUT
==================================================
Confirm silently before producing the image:
(1) exact 4×4 grid, 4 equal columns and 4 equal rows, rows = down/left/right/up, columns = 4 walk-cycle frames (0/2 contact, 1/3 passing);
(2) Vera fully inside every cell, same baseline, same size in all 16 cells;
(3) only master-palette colours, no pure black/white;
(4) one uniform 1-logical-pixel ink outline on every silhouette;
(5) warm upper-left light, cool lower-right shade;
(6) flat #FF00FF background with zero text/grid/props;
(7) left and right rows are separate drawings, not mirror copies;
(8) crisp hard-edged 8×8 macro pixels everywhere, no anti-aliasing;
(9) chibi read holds: head ≈40–45% of height and wider than shoulders, big low-set eyes, short limbs, mitten hands, chunky rounded hair, no realistic anatomy.
Output only the finished sprite sheet image.
```

## Post-processing notes (outside the prompt)

1. Save the raw output under `assets/characters/generated_32x64_v1/source_masters/vera_walk_master.png` (`.gdignore` in `source_masters/`).
2. Key out `#FF00FF` to hard binary alpha (`--background-tolerance 8`, no feathering).
3. Downscale cleanly to 128×256 (cells = 32×64) using naming-first majority voting (`--resample mode`) or premultiplied box reduction (`--resample box`) via `tools/art_contract/contract.py process --despeckle` so edges stay crisp with zero dithering and zero isolated orphan confetti.
4. Quantise strictly in OKLab to `assets/palette/master_palette.json` (`character_vera` allowed ramps, ≤ 16 colors, `#4A372E` exterior outline).
5. Polish faces, jaggies, L-corners, and directional sel-out by hand in Aseprite; run `python tools/art_contract/validate_lgd_art.py` and check at 1× against `docs/ART_STYLE_GUIDE.md` §16.2 rubric.
6. Record generator/date/prompt provenance and cell layout in the folder README; drive uneven holds in Godot via `AnimationPlayer` (not `AnimatedSprite2D`).
