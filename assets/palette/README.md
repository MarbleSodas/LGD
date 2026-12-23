# LGD Master Palette (locked 2026-12-22)

Canonical art palette for LGD — cozy storybook pixel art inspired by
*Little Witch in the Woods* (warmth, proportions, detail density; no asset copying).

## Files

| File | Purpose |
| --- | --- |
| `master_palette.json` | Canonical lock: 15 ramps × 5 steps light → dark, usage notes, outline colour |
| `master_palette.png` | Visual swatch sheet (rows = ramps in JSON order, columns = light → dark) |
| `master_palette.gpl` | GIMP / Aseprite / Photoshop palette import list |

## Rules

- 5 steps per ramp: index 0 = highlight, index 4 = deepest shadow.
- Warm hue-shifted ramps; no pure black `#000000`, no pure white `#FFFFFF`.
- Default outline ink: `#2E2019` (1 px, uniform weight across all art).
- Time-of-day tints are applied with `CanvasModulate`, not baked into sprites.
- The Processor is the only material allowed to read as clean/oiled metal
  (`metal` ramp); the rest of the world stays warm and rustic.
- Changing this palette is a reviewed style decision, not a per-asset tweak.

See `docs/ART_STYLE_GUIDE.md` §5 for ramp usage and semantic colour rules.
