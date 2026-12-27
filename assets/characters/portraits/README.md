# Character Dialogue Portraits (64×64 px)

Front-facing retro pixel-art dialogue portraits matching the in-game sprites and `assets/palette/master_palette.json` (v2):

- **Canvas:** 64 × 64 px transparent PNG (renders crisply inside the `100 × 110` px `PortraitFrame` in `ui/components/dialogue_box.tscn` with nearest filtering)
- **Palette:** Strictly quantized to `assets/palette/master_palette.json` (v2, 0 off-palette colours, `#4A372E` uniform 1 px outer outline)
- **Alpha:** Binary hard alpha (`0` or `255` only)

## Files

- `vera_portrait_64x64.png` — Front-facing Vera dialogue bust portrait (referenced by `resources/ui/player_portrait.tres`)
- `glider_portrait_64x64.png` — Front-facing Glider sugar glider dialogue portrait (referenced by `resources/ui/glider_portrait.tres`)
- `source_masters/` — High-resolution source masters, excluded from Godot import via `.gdignore`
