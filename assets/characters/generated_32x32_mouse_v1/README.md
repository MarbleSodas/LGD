# Generated 32x32 Mouse Helper Sheets v2 (Cute Chibi ~24 px Upright Scale)

Game-ready transparent PNG sprite sheets regenerated with Nano Banana and processed via `docs/ART_STYLE_GUIDE.md` (v0.4) and `assets/palette/master_palette.json` (v2):

- **Canvas / cell size:** 32 × 32 px (drawn sprite ~23–24 px tall upright chibi matching Glider's scale, feet anchored at bottom-centre `y = 29..30`)
- **Row order:** Row 0 = `down`, Row 1 = `left`, Row 2 = `right`, Row 3 = `up`
- **Palette:** Strictly quantized to 16 colors from `assets/palette/master_palette.json` (v2) across 5 semantic ramps (`rat`, `parchment`, `wood`, `berry`, `ink`), zero off-palette colors, zero `#000000`/`#FFFFFF`
  - **Fur (`rat:0`–`rat:3`):** `#E5DDD4`, `#CBC0B5`, `#ACA096`, `#8A7E77`
  - **Belly & muzzle (`parchment:1`–`parchment:2`):** `#FAF0D7`, `#EDD8B0`
  - **Leather backpack & straps (`wood:0`–`wood:3`):** `#E8BF87`, `#CFA072`, `#AC7D59`, `#855E46`
  - **Inner ears, blush, nose, paws & tail (`berry:0`–`berry:2`):** `#FBD9D4`, `#EBABA8`, `#D1818E`
  - **Hybrid outlines & eye anchors (`ink:1`, `ink:3`, `ink:4`):** `#665146` (upper-left directional sel-out), `#4A372E` (bottom/right/occluded exterior ink), `#3A2B24` (crisp dot eyes)
- **Alpha:** Binary hard alpha (`0` or `255` only), nearest-neighbour friendly

## Files

- `mouse_idle_sheet_32x32.png` — **4 columns × 4 rows (`128 × 128` px)**; flicker-free 4-frame cozy breathing idle loop per direction (`4.5` fps)
- `mouse_walk_sheet_32x32.png` — **8 columns × 4 rows (`256 × 128` px)**; smooth 8-frame upright chibi toddle walk loop per direction (`10.5` fps)
- `mouse_harvest_sheet_32x32.png` — **4 columns × 4 rows (`128 × 128` px)**; distinct 4-frame foraging/harvesting loop (reach/dip → pluck → happy lift → settle) per direction (`8.0` fps)
- `*_nightbands.png` — Six-band `CanvasModulate` QA previews (Dawn, Morning, Midday, Golden, Dusk, Night)
- `source_masters/` — High-resolution source masters (`mouse_idle_master.png`, `mouse_walk_master.png`, `mouse_walk_down_left_8x2_master.png`, `mouse_walk_right_up_8x2_master.png`, `mouse_harvest_master.png`), excluded from Godot import via `.gdignore`

## Verification

- Art contract (`character_mouse` in `assets/style/v0.3/contract.json`): **PASS** across all 3 sheets (`validate_lgd_art.py`)
- Color budget: **16 / 16** colors (down from 37–42 colors across 9 ramps)
- Palette lock: 0 off-palette pixels, 0 off-scope ramp warnings
- Alpha lock: binary `[0, 255]` only
- Grounding & smoothness: feet anchored at `y = 29..30`, consistent ~23–24 px upright chibi height across idle, walk, and harvest, zero duplicate adjacent frames
