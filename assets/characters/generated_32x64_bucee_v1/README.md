# Generated 32x64 Bucee the Beaver Sheets v1 (Black Glasses)

Game-ready transparent PNG sprite sheets and dialogue portrait following `docs/ART_STYLE_GUIDE.md` (v0.3) and `assets/palette/master_palette.json` (v2):

- **Canvas / cell size:** 32 × 64 px (feet anchored at `y = 61`; back-view paddle tail dips 1 px to `y = 62`)
- **Row order:** Row 0 = `down`, Row 1 = `left`, Row 2 = `right`, Row 3 = `up` (separate left/right pixel data, no mirroring)
- **Glasses:** Near-black `ink` step 4 (`#3A2B24` — darkest allowed v2 palette tone, never pure `#000000`)
- **Palette:** Strictly quantized via OKLab distance to `assets/palette/master_palette.json` (v2, 0 off-palette colours, uniform 1 px `#4A372E` outer outline)
- **Alpha:** Binary hard alpha (`0` or `255` only), nearest-neighbour friendly

## Files

- `bucee_idle_sheet_32x64.png` — **4 columns × 4 rows (`128 × 256` px)**; seamless 4-frame breathing + paddle-tail sway idle loop per direction (`5.0` fps, mirror ratio `0.766`)
- `bucee_walk_sheet_32x64.png` — **8 columns × 4 rows (`256 × 256` px)**; seamless 8-frame waddling walk + tail-lag loop per direction (`10.5` fps, mirror ratio `0.747`)
- `bucee_turnaround_sheet_32x64.png` — **4 columns × 1 row (`128 × 64` px)**; horizontal 4-direction turnaround (`down / left / right / up`)
- `bucee_idle_4dir_32x64.png` — **1 column × 4 rows (`32 × 256` px)**; vertical 4-direction stack matching LGD row order (`down / left / right / up`)
- `bucee_idle_preview4x.gif` — 4× animated idle preview (all 4 directions side-by-side)
- `bucee_walk_preview4x.gif` — 4× animated walk preview (all 4 directions side-by-side)
- `bucee_idle_sheet_32x64_preview2x.png` / `bucee_walk_sheet_32x64_preview2x.png` — 2× static sheet previews
- `bucee_idle_sheet_32x64_nightbands.png` / `bucee_walk_sheet_32x64_nightbands.png` / `bucee_turnaround_sheet_32x64_nightbands.png` — Six-band `CanvasModulate` readability checks
- `bucee_turnaround_sheet_32x64_preview4x.png` — 4× nearest-neighbor turnaround preview
- `bucee_vs_vera_preview4x.png` — 4× side-by-side scale check next to `vera_idle_sheet_32x64.png`
- `bucee_portrait_64x64_preview4x.png` — 4× preview of `assets/characters/portraits/bucee_portrait_64x64.png`
- `source_masters/` — High-resolution source master (`bucee_turnaround_master.png`), excluded from Godot import via `.gdignore`

## Companion Portrait

- `assets/characters/portraits/bucee_portrait_64x64.png` — **64 × 64 px** front-facing dialogue bust portrait with near-black `#3A2B24` glasses (26 palette colours, binary alpha)
- `assets/characters/portraits/source_masters/bucee_portrait_master.png` — High-resolution source master

## Provenance

- **Date:** 2026-12-28
- **Generator:** Nano Banana (`image-generator`) with `assets/palette/master_palette.png`, `vera_idle_sheet_32x64.png`, and `vera_portrait_64x64.png` references + OKLab palette quantization, `#3A2B24` glasses pass, and canonical-base animation build
- **Style contract:** `docs/ART_STYLE_GUIDE.md` v0.3 (§5 palette lock, §7.1 chibi grammar, §10 4-direction character sheets)
