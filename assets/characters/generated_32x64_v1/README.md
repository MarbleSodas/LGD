# Generated 32x64 Character Sheets v1 (Vera & Glider)

Game-ready transparent PNG sprite sheets following `docs/ART_STYLE_GUIDE.md` (v0.3):

- **Canvas / cell size:** 32 × 64 px (feet/paws anchored at bottom-centre, `y = 61..62` with ±1 px walk bob)
- **Row order:** Row 0 = `down`, Row 1 = `left`, Row 2 = `right`, Row 3 = `up` (separate left/right drawings, no mirroring)
- **Palette:** Strictly quantized to `assets/palette/master_palette.json` (v1, 0 off-palette colours, `#2E2019` uniform 1 px outline)
- **Alpha:** Binary hard alpha (`0` or `255` only), nearest-neighbour friendly

## Files

- `vera_walk_sheet_32x64.png` — **8 columns × 4 rows (`256 × 256` px)**; smooth 8-frame walk loop per direction (`10.5` fps)
- `vera_idle_sheet_32x64.png` — **4 columns × 4 rows (`128 × 256` px)**; 4-frame breathing idle loop per direction (`5.0` fps)
- `glider_walk_sheet_32x64.png` — **8 columns × 4 rows (`256 × 256` px)**; grey sugar-glider smooth 8-frame walk + tail-bounce loop per direction (`10.5` fps)
- `glider_idle_sheet_32x64.png` — **4 columns × 4 rows (`128 × 256` px)**; grey sugar-glider 4-frame breathing + tail-sway idle loop per direction (`5.0` fps)
- `source_masters/` — High-resolution source masters (`vera_walk_master.png`, `vera_walk_down_left_8x2_master.png`, `vera_walk_right_up_8x2_master.png`, `vera_idle_master.png`, `glider_walk_master.png`), excluded from Godot import via `.gdignore`

## Provenance

- **Date:** 2026-12-24 – 2026-12-25
- **Generator:** Nano Banana (`image-generator`) with `assets/palette/master_palette.png` reference + canonical-base animation cleanup (zero face/hair/fur flicker, continuous 8-frame limb arcs, locked `Rat` grey sugar-glider palette for Glider)
- **Style contract:** `docs/ART_STYLE_GUIDE.md` v0.3 (§5 palette lock, §7.1 chibi grammar, §10 4-direction character sheets)
