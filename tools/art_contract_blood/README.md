# LGD Art Contract Tooling — Native Blood CLI (`art_contract_blood`)

Zero-dependency native **Blood** implementation of the LGD art-contract processor and validator (`tools/art_contract/`), built strictly on Blood's `std` library (`std.compress.deflate`, `std.hash.crc32`, `std.json`, `std.f64`).

On a 1024×2048 4×4 character master sheet (background keying + premultiplied box downscale + OKLab quantization + 4-neighbor despeckle + 1 px outline), the release binary runs in **~72 ms vs. ~2,070 ms in Python (~28.6× faster)** with **bit-for-bit pixel-exact parity**.

## Modules

| File | Purpose |
| --- | --- |
| `oklab.blood` | Hex/RGB packing, sRGB → OKLab / OKLCh, nearest-OKLab matching, WCAG 2.2 luminance & contrast. |
| `png.blood` | Pure Blood lossless PNG RGBA8 decoder (all 5 scanline filters, RGB/RGBA/Gray/Indexed) and encoder. |
| `contract.blood` | Palette/contract JSON loader, BFS edge background removal, `box`/`nearest`/`mode` resamplers, 4-neighbor despeckle, 4-connected + directional sel-out outliner, and full asset validator. |
| `main.blood` | CLI entry point (`process`, `validate`, `palette-check`, `wcag-check`). |
| `art_contract_tests.blood` | Native unit tests. |

## Build & Test

```powershell
cd tools\art_contract_blood
blood check --offline
blood test
blood build --release --offline -o ..\..\build\art_contract_blood.exe
```

> [!NOTE] Windows linker libraries
> If running outside a *Visual Studio x64 Native Tools Command Prompt*, point `LIB` at your MSVC and Windows SDK `x64` library folders before running `blood test` or `blood build`.

## Usage

```powershell
# Verify locked 15x5 = 75 master palette
art_contract_blood palette-check `
  --palette assets\palette\master_palette.json `
  --expect-ramps 15 --expect-steps 5 --expect-colors 75

# Check WCAG 2.2 UI contrast ratio
art_contract_blood wcag-check `
  --palette assets\palette\master_palette.json `
  --surface parchment:1 --ink ink:3 --min-ratio 7.0

# Process a 4x4 character master with despeckle and 4x preview
art_contract_blood process `
  source_master.png output_sheet_32x64.png `
  --contract assets\style\v0.3\contract.json `
  --asset-class character_vera --cols 4 --rows 4 `
  --background-tolerance 8 --despeckle `
  --preview output_sheet_32x64_preview4x.png

# Validate a generated sprite sheet
art_contract_blood validate output_sheet_32x64.png `
  --contract assets\style\v0.3\contract.json `
  --asset-class character_vera --quiet
```
