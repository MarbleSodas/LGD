# LGD Master Palette (v2, locked 2026-12-25)

Canonical art palette for LGD — cozy storybook pastel pixel art inspired by
*Little Witch in the Woods* (warmth, chibi proportions, detail density; no asset copying).

## Files

| File | Purpose |
| --- | --- |
| `master_palette.json` | Canonical lock (v2): 15 ramps × 5 steps light → dark, usage notes, outline colour |
| `master_palette.png` | Visual swatch sheet (rows = ramps in JSON order, columns = light → dark) |
| `master_palette.gpl` | GIMP / Aseprite / Photoshop palette import list |

## Rules

- 5 steps per ramp: index 0 = highlight, index 4 = deepest shadow.
- Warm hue-shifted highlights (+10°–20° toward yellow/cream), cool hue-shifted shadows (-15°–30° toward plum/teal); no pure black `#000000`, no pure white `#FFFFFF`.
- Default outline ink: `ink:3` (`#4A372E`, OKLab `L = 0.355`); deepest dark anchor: `ink:4` (`#3A2B24`, OKLab `L = 0.304`). Walkable ground tiles are outline-less (zero `ink:3`/`ink:4`).
- Regional and indoor/outdoor mood is baked into biome ramps under fixed upper-left warm lighting to prevent `CanvasModulate` chroma collapse.
- The Processor is the only material allowed to read as clean/oiled metal
  (`metal` ramp); the rest of the world stays warm and rustic.
- Changing this palette is a reviewed style decision, not a per-asset tweak.

See `docs/ART_STYLE_GUIDE.md` §5 for OKLab tier bounds, semantic colour rules, and §12 for WCAG 2.2 UI contrast pairs.
