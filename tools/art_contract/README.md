# LGD Art Contract Tooling (v0.4)

Palette-agnostic deterministic post-processor and validator for the locked
**LGD Art & Style Guide v0.4** contract (75 colors = 15 five-step ramps in
Master Palette v2, 32x64 actors, 32x32 tiles/icons, binary alpha, 4-neighbor
majority despeckle, uniform or directional sel-out 1 px 4-connected outline,
Tier 1 ground hygiene, and WCAG 2.2 UI contrast verification).

The real palette and contract come from the repository:

- `assets/palette/master_palette.json` (plus `.png` / `.gpl`), locked
  `2026-12-25`, version `2`, 15 named lowercase ramps x 5 steps, ink outline
  `#4A372E` (`ink:3`) and deep anchor `#3A2B24` (`ink:4`).
- `docs/ART_STYLE_GUIDE.md` (v0.4, decisions D1-D8 locked).
- `assets/style/v0.3/contract.json` (asset classes and validator rules).

The tools never embed palette hex values; they read colors from the palette
JSON at run time.

## Files

| File | Purpose |
| --- | --- |
| `oklab.py` | sRGB -> OKLab math and nearest-OKLab palette matching. |
| `palette.py` | Loads `master_palette.json`; parses ramp steps; resolves `ramp:step` outline colors. |
| `contract.py` | CLI/processor: background removal option -> premultiplied downscale -> binary alpha -> ramp-scoped OKLab quantization -> 1 px 4-connected outline -> optional 4x preview, six-band night preview, manifest. Also `palette-check`. |
| `validate_lgd_art.py` | Six-check automated validator for generated PNGs. |
| `schema/master_palette.schema.json` | JSON Schema for the palette document. |
| `schema/contract.schema.json` | JSON Schema for the contract document. |
| `tests/test_art_contract.py` | Synthetic-fixture unit/CLI tests plus locked repo palette/contract load checks. |

## 1. `master_palette.json` shape

Canonical file: `assets/palette/master_palette.json`.

```json
{
  "name": "LGD Master Palette",
  "version": 1,
  "locked": true,
  "locked_on": "2026-12-22",
  "outline": "#2E2019",
  "ramps": {
    "<ramp_name>": {
      "usage": "human note",
      "steps": ["<#RRGGBB step 0>", "<#RRGGBB step 1>", "<#RRGGBB step 2>", "<#RRGGBB step 3>", "<#RRGGBB step 4>"]
    }
  }
}
```

`ramps` may also be written as `{"ramp_name": ["#...", ...]}`; a flat
`{"colors": [...]}` palette is accepted by `parse_ramps` only for ad-hoc tools
and is not valid for the v0.3 contract.

Rules enforced by `contract.py` / `palette-check`:

- exactly **15** ramps (`master.ramps = 15`);
- exactly **5** steps per ramp in authored order (`master.steps_per_ramp = 5`);
- **75 globally unique** hex colors (`master.unique_colors = true`, `colors = 75`);
- hex colors are 6-digit RGB, normalized to uppercase `#RRGGBB`;
- ramp arrays are never re-sorted or re-indexed. Step indices in the contract
  are **zero-based positions in the authored array** (0 = highlight,
  4 = deepest shadow);
- `master.palette_version` in `contract.json` must equal the palette JSON's
  `version` (palette lock version is `1`; style-guide/contract version is
  `"0.3"` - these are different revision numbers);
- if `master.locked` is true, the palette must have `"locked": true`;
- `master.locked_on` and `master.outline` are checked against the palette file
  when pinned.

Actual locked ramps (lowercase, in palette order): `parchment`, `wood`,
`meadow`, `forest`, `stone`, `water`, `plum`, `gold`, `berry`, `skin`, `hair`,
`russet`, `rat`, `metal`, `ink`.

## 2. `contract.json` shape

Canonical file: `assets/style/v0.3/contract.json`. `palette_file` is resolved
relative to the contract file unless `--palette` is passed.

```json
{
  "schema": "lgd.art_contract.v1",
  "contract_version": "0.3",
  "guide_file": "../../../docs/ART_STYLE_GUIDE.md",
  "palette_file": "../../palette/master_palette.json",
  "master": {
    "palette_version": 1,
    "locked": true,
    "locked_on": "2026-12-22",
    "outline": "#2E2019",
    "ramps": 15,
    "steps_per_ramp": 5,
    "colors": 75,
    "unique_colors": true
  },
  "resample": "box",
  "alpha": { "threshold": 128 },
  "outline": {
    "enabled": true,
    "color": "ink:3",
    "connectivity": 4,
    "thickness": 1
  },
  "night_bands": ["#FFE3C8", "#FFF6E6", "#FFFFFF", "#FFD9A0", "#C9A6C8", "#6E7FA8"],
  "generated": {
    "preview_suffix": "_preview4x",
    "nightbands_suffix": "_nightbands",
    "require_provenance": true
  },
  "asset_classes": {
    "character_vera": {
      "frame_size": [32, 64],
      "allowed_ramps": ["skin", "hair", "parchment", "ink", "berry", "meadow"],
      "outline": { "enabled": true, "color": "ink:3" },
      "baseline": { "feet_y": 62, "outline_y": 63, "tolerance_px": 1 },
      "sheet": {
        "cols": 4,
        "rows": 4,
        "left_row": 1,
        "right_row": 2,
        "mirror_check": true
      }
    },
    "ui_icon": {
      "frame_size": [32, 32],
      "allowed_ramps": ["parchment", "wood", "ink", "gold", "meadow"],
      "icon_padding": 2
    },
    "ground_tile": {
      "frame_size": [32, 32],
      "allowed_ramps": ["meadow", "forest", "stone", "water", "wood", "ink"],
      "outline": { "enabled": false }
    }
  }
}
```

The committed `contract.json` defines these initial classes:
`character_vera` (32x64, Hana/Vera player; the code identifier Hana is pending
rename per GDD), `character_glider`, `character_rat`, `character_father`
(32x64), `ui_icon` (32x32, 2 px padding), and `ground_tile` (32x32, no
outline). Expand it as each asset track is approved; do not snap an asset to
all 75 colors.

Notes:

- `outline.color` is `"#RRGGBB"` or `"<ramp>:<zero-based step>"`; `ink:3` is
  `#2E2019`. Only `connectivity: 4` and `thickness: 1` are accepted:
  transparent pixels sharing an edge with opaque content become the outline
  ring; diagonal corners stay transparent (same shape as GrowMask `expand=1,
  tapered_corners=True`).
- Class-level fields override top-level `outline`, `alpha`, and `resample`.
- `sheet` is **optional** metadata used when validating a sheet layout. Rows
  are 0-based. For the locked 4-row layout (down / left / right / up),
  `left_row = 1`, `right_row = 2`. Unused trailing columns are allowed
  transparent; a gap before a later used frame fails. `mirror_check` fails when
  the left row and horizontally flipped right row are >95% identical across
  paired non-empty frames.
- `baseline` is optional; for characters it pins the lowest opaque row in each
  cell to within `tolerance_px` of `outline_y` (feet interior y=62, outline
  y=63, so lowest opaque row 62 or 63 passes).
- `icon_padding` requires the outer N-pixel ring of every cell to be fully
  transparent (icons max 28x28 content in a 32x32 canvas).
- `night_bands` defaults to the six locked CanvasModulate tints if omitted.
  Preview is a QA artifact only; actual night grading belongs to Godot
  `CanvasModulate`.
- `generated` controls validator provenance checks for paths containing a
  `generated_*` component. By default the validator expects sibling
  `<stem>_nightbands.png` and one of `README.md`, `<stem>.contract.json`,
  `<stem>.manifest.json`, or `manifest.json` in the same directory.
- `resample`: `box` (default, premultiplied area average for high-res master
  downscale), `nearest`, `bilinear`, `bicubic`, `lanczos`. Never dithers;
  OKLab nearest-color quantization only, restricted to the class's
  `allowed_ramps`.

## 3. Commands

Run from the repository root with system `python` (Pillow + NumPy required).

```powershell
# 1. Verify the locked 15 x 5 = 75 palette
python tools\art_contract\contract.py palette-check `
  --palette assets\palette\master_palette.json `
  --expect-ramps 15 --expect-steps 5 --expect-colors 75

# 2. Process one master frame or an R x C sheet (cells processed independently)
python tools\art_contract\contract.py process `
  assets\characters\generated_32x64_v1\source_masters\vera_walk_master.png `
  assets\characters\generated_32x64_v1\vera_walk_sheet_32x64.png `
  --contract assets\style\v0.3\contract.json `
  --asset-class character_vera --cols 4 --rows 4 `
  --manifest assets\characters\generated_32x64_v1\vera_walk_sheet_32x64.contract.json `
  --preview assets\characters\generated_32x64_v1\vera_walk_sheet_32x64_preview4x.png `
  --nightbands assets\characters\generated_32x64_v1\vera_walk_sheet_32x64_nightbands.png

# Single frame, keying out edge-connected flat #FF00FF art backdrop
python tools\art_contract\contract.py process `
  source_masters\vera_front\master.png `
  assets\characters\generated_32x64_v1\vera_front.png `
  --contract assets\style\v0.3\contract.json `
  --asset-class character_vera --background-tolerance 8

# 3. Validate (JSON report; --quiet for PASS/FAIL lines)
python tools\art_contract\validate_lgd_art.py `
  assets\characters\generated_32x64_v1\vera_walk_sheet_32x64.png `
  --contract assets\style\v0.3\contract.json --asset-class character_vera
```

Processing options:

- `--no-outline` bypasses the outline stage (also defined per class as
  `outline.enabled: false`, e.g. ground tiles).
- `--despeckle` / `--no-despeckle` enables or disables 4-neighbor majority
  despeckle after OKLab quantization (strips isolated 1x1 AI confetti without
  blurring boundaries).
- `--resample mode` performs naming-first majority-vote downscaling (ideal for
  pseudo-pixel / macro-pixel drafts to avoid RGB-averaged edge fringes).
- `outline.lit_color` in `contract.json` enables directional selective
  outlining (upper-left lit silhouette pixels use `lit_color`, e.g. `ink:1`,
  while bottom/right/occluded edges stay in `outline.color`).
- `wcag-check` computes exact WCAG 2.2 contrast ratios for UI token pairs:

```powershell
python tools\art_contract\contract.py wcag-check `
  --palette assets\palette\master_palette.json `
  --surface parchment:1 --ink ink:3 --min-ratio 4.5
```
- `--background-tolerance N` removes only flat background connected to the
  image border (Euclidean RGB tolerance; 0 disables). Enclosed holes are kept.
  With `#FF00FF` art masters, `8` is a safe starting tolerance; verify the
  result.
- `--alpha-threshold N` overrides the contract threshold before binary alpha.
- `--resample` overrides the class/top-level resample method.
- Default manifest path: `<output stem>.contract.json`.

Python API: `process_image(image, asset, contract, cols, rows, ...)`,
`process_cell(...)`, `make_preview(...)`, `make_nightbands(...)`,
`validate_asset(path, contract, asset_class, ...)`.

## 4. Validator checks

`validate_lgd_art.py` reports JSON (`--quiet` prints one line per file) and
returns 0 only if every file passes. Checked against `contract.json` and the
locked palette:

1. **Palette**: every visible color must be in `master_palette.json` and must
   not be pure `#000000` / `#FFFFFF`. Colors in the master palette but outside
   the class's allowed ramps are reported as warnings.
2. **Binary alpha**: alpha values must be only 0 or 255.
3. **Canvas**: exact single-frame or sheet size, plus transparent outer
   `icon_padding` ring when configured.
4. **Baseline**: for classes with `baseline`, every non-empty cell's lowest
   opaque row must be within `tolerance_px` of `outline_y`. On configured
   sheets, trailing unused cells may be transparent; every row must contain
   content; an empty cell followed by a later used cell fails.
5. **Mirror audit**: on sheets with `left_row` / `right_row` and
   `mirror_check`, identical-pixel ratio against horizontally flipped paired
   right frames must be `<= 0.95` (0.85-0.95 warns; trailing empty pairs are
   skipped; mismatched frame counts warn).
6. **Provenance**: for generated paths (or `--require-provenance`), requires
   the sibling `<stem>_nightbands.png` and a sibling `README.md` or contract /
   manifest JSON. Auxiliary `_preview4x` / `_nightbands` PNGs skip this check.
7. **Orphans**: counts isolated 1x1 interior opaque pixels whose 4 orthogonal
   neighbors are all opaque and differ in RGB. Fails above `max_orphans` when
   configured, or warns above 4.
8. **Color budget**: when `max_colors` is configured on an asset class (e.g.
   `16` for characters), fails if opaque colors exceed the budget.
9. **Tier hygiene**: reports OKLab `min_l`, `max_l`, and `max_c`; enforces
   `forbid_ink: true` (zero universal dark ink on outline-less Tier 1 ground
   tiles) and optional `oklab_bounds` (`min_l`, `max_l`, `max_c`).

## 5. Tests

```powershell
python -m unittest discover -s tools\art_contract\tests -v
```

21 tests cover OKLab matching, palette parsing/rejections, palette/contract
lock validation, 4-connected outline shape, downscale + binary alpha +
ramp-scoped quantization, per-cell sheet isolation, edge-connected background
removal, night preview layout, trailing-empty sheet cells, real-contract
32x64 processing/validation, and all six validator checks plus the CLI.
