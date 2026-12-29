# Generated 32x32 Rat Helper Sheets v1 (Cute Chibi ~20 px Scale)

Game-ready transparent PNG sprite sheets following `docs/ART_STYLE_GUIDE.md` (v0.3) and `assets/palette/master_palette.json` (v2):

- **Canvas / cell size:** 32 × 32 px (drawn sprite ~20 px tall, feet anchored at bottom-centre `y = 30`)
- **Row order:** Row 0 = `down`, Row 1 = `left`, Row 2 = `right`, Row 3 = `up`
- **Palette:** Strictly quantized to `assets/palette/master_palette.json` (v2, 0 off-palette colours, `#4A372E` outline)
- **Alpha:** Binary hard alpha (`0` or `255` only), nearest-neighbour friendly

## Files

- `rat_idle_sheet_32x32.png` — **4 columns × 4 rows (`128 × 128` px)**; flicker-free 4-frame breathing idle loop per direction (`4.5` fps)
- `rat_walk_sheet_32x32.png` — **8 columns × 4 rows (`256 × 128` px)**; smooth 8-frame quadrupedal all-fours running/scampering loop per direction (`10.5` fps)
- `rat_harvest_sheet_32x32.png` — **4 columns × 4 rows (`128 × 128` px)**; flicker-free 4-frame harvesting/foraging loop per direction (`8.0` fps)
- `source_masters/` — High-resolution source masters (`rat_idle_master.png`, `rat_walk_down_left_8x2_master.png`, `rat_walk_right_up_8x2_master.png`), excluded from Godot import via `.gdignore`

## Verification

- Palette lock: 0 off-palette pixels across all 3 sheets
- Alpha lock: binary `[0, 255]` only
- Grounding & smoothness: feet anchored at `y = 29..30`, sprite height `19..21` px for upright idle/harvest and `15..19` px for crouched all-fours run, zero duplicate adjacent frames
