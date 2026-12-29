# Generated 32x32 Glider Sheets v1 (Cute Sugar Glider ~23-24 px Scale)

Game-ready transparent PNG sprite sheets following `docs/ART_STYLE_GUIDE.md` (v0.3) and `assets/palette/master_palette.json` (v2):

- **Canvas / cell size:** 32 × 32 px (drawn sprite ~23–24 px tall, feet anchored at bottom-centre `y = 30` with 1 px walk bob to `y = 29`)
- **Proportions:** Compact, chubby sugar glider critter (~half Vera's 48 px height, slightly larger/fluffier than the 20 px rat helper) with oversized round head, big glossy eyes, pink-lined ears, dark dorsal stripe, cream belly, tiny paws, and a big fluffy curling dark-tipped tail
- **Row order:** Row 0 = `down`, Row 1 = `left`, Row 2 = `right`, Row 3 = `up` (separate left/right drawings, no mirroring)
- **Palette:** Strictly quantized to `assets/palette/master_palette.json` (v2, 0 off-palette colours, uniform 1 px `#4A372E` outline)
- **Alpha:** Binary hard alpha (`0` or `255` only), nearest-neighbour friendly

## Files

- `glider_idle_sheet_32x32.png` — **4 columns × 4 rows (`128 × 128` px)**; 4-frame breathing + tail-sway idle loop per direction (`5.0` fps)
- `glider_walk_sheet_32x32.png` — **8 columns × 4 rows (`256 × 128` px)**; smooth 8-frame scurrying walk + bouncy tail loop per direction (`10.5` fps)
- `source_masters/` — High-resolution source masters (`glider_idle_master.png`, `glider_walk_down_left_8x2_master.png`, `glider_walk_right_up_8x2_master.png`), excluded from Godot import via `.gdignore`

## Verification

- Palette lock: 0 off-palette pixels across both sheets (flat pastel v2 palette: 9–10 colors, no gradient/AA fringe pixels)
- Alpha lock: binary `[0, 255]` only
- Grounding & proportions: feet anchored at `y = 29..30`, sprite height `23..24` px (idle) / `22..25` px (walk), uniform 1 px `#4A372E` outline
