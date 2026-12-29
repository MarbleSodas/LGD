# Cozy woodland pixel-art draft workflow

This workflow drafts cozy, storybook woodland pixel art in ComfyUI and then
reduces it to an exact LGD-style palette and native sprite grid. It uses only
built-in ComfyUI nodes and the existing SDXL base checkpoint.

## Palette

Core five (keep these dominant):

| Hex | Name |
| --- | --- |
| `#CCD5AE` | sage |
| `#E9EDC9` | pale sage |
| `#FEFAE0` | cream |
| `#FAEDCD` | warm cream |
| `#D4A373` | caramel |

Accents added to extend the core without changing its warm, muted temperature:

| Hex | Name | Use |
| --- | --- | --- |
| `#2F2522` | cocoa | selective outlines and deepest separations |
| `#556B53` | deep moss | cool foliage shadows |
| `#7F5539` | walnut | bark, hair, dark wood |
| `#B08968` | warm wood | handles, frames, mid-brown materials |
| `#F4978E` | dusty coral | cheeks, berries, cloth, small focal accents |
| `#E7B45B` | honey gold | lantern light, brass, tiny magical highlights |
| `#9A8C98` | lavender gray | stone, dusk, restrained magic |
| `#FFF8E7` | warm white | brightest highlight instead of pure white |

The machine-readable palette is
`tools/sprite_pipeline/palettes/little_witch_core.hex`. The prompt profile is
`tools/sprite_pipeline/style_profile_little_witch.json`.

## Open in ComfyUI

Start ComfyUI, then drag
`tools/sprite_pipeline/workflows/sdxl_cozy_pixel_palette.json` into the canvas
or open it from the workflow menu.

The graph exposes three editable text nodes:

- **Subject**: start with `close-up of a single <subject>, centered, filling the
  frame, isolated on solid light gray background`. Add one or two concrete
  material or shape details, not a scene description.
- **Cozy style recipe**: storybook pixel clusters, selective cocoa and walnut
  outlines, sage and moss shadows, cream and caramel midtones, restrained
  coral and honey accents, upper-left light. Remove or add phrases here rather
  than rewriting the whole prompt each time.
- **Palette: core + accents**: the 13 hex colors. This is prompt guidance; the
  exact palette is enforced by the postprocess step below.

The sampler drafts at 1024×1024, then `ImageScale` and `ImageQuantize` save a
256×256, 16-color preview with no dithering. Use a fixed seed while comparing
subject wording, then switch to `randomize` for variations.

The inspiration is the warm, small-scale woodland mood of games like *Little
Witch in the Woods*: handmade objects, soft earthy color, tiny magical details,
and clear pixel clusters. Do not copy characters, logos, or specific game art.

## Generate from the command line

The API workflow
`tools/sprite_pipeline/workflows/sdxl_cozy_pixel_palette_api.json` is the same
graph wired for `generate_sprite.py`:

```powershell
$python = "$env:USERPROFILE\AI\LGD-SpriteLab\ComfyUI\.venv\Scripts\python.exe"
$work = "$env:USERPROFILE\AI\LGD-SpriteLab\work\cozy-acorn"

& $python .\tools\sprite_pipeline\generate_sprite.py `
  "close-up of a single acorn with a broad cap, centered, filling the frame, isolated on solid light gray background" `
  --profile .\tools\sprite_pipeline\style_profile_little_witch.json `
  --role item `
  --workflow .\tools\sprite_pipeline\workflows\sdxl_cozy_pixel_palette_api.json `
  --seed 7312037 `
  --output-dir $work
```

## Snap to the exact palette and native grid

The ComfyUI draft is intentionally a loose preview. The deterministic
postprocess step removes the flat background, reduces to the role's native
frame, snaps every opaque pixel to the palette, and keeps binary alpha:

```powershell
$draft = Get-ChildItem $work -Filter 'cozy_pixel_draft_*.png' |
  Sort-Object LastWriteTime | Select-Object -Last 1

& $python .\tools\sprite_pipeline\postprocess_sprite.py `
  $draft.FullName "$work\candidate.png" `
  --profile .\tools\sprite_pipeline\style_profile_little_witch.json `
  --role item `
  --preview "$work\candidate_preview.png"

& $python .\tools\sprite_pipeline\validate_sprite.py `
  "$work\candidate.png" `
  --profile .\tools\sprite_pipeline\style_profile_little_witch.json `
  --role item
```

Use `--role character`, `world_object`, `plant`, `tall_plant`, `ground_tile`,
or another role from the profile to change the native frame and color budget.
Inspect the result at 800% nearest-neighbor zoom before trusting the palette
snap; diffusion may merge small details when the image is reduced.

## Practical tuning

- Lead with one simple object and a close-up. "Mushroom lantern" may be drawn as
  a mushroom house; "single acorn" or "single round bottle" is more reliable.
- Avoid "sprite sheet", "inventory set", and "collection" in the subject; those
  words tend to produce grids of objects.
- If a generation returns several objects, keep the same prompt and change the
  seed before adding more negative words.
- The current checkpoint is SDXL base without a pixel-art LoRA. If a reviewed
  pixel-art LoRA is added later, start around 0.4–0.7 strength and re-check the
  silhouette, palette snap, and `validate_sprite.py` result.
- AI output remains a draft. Clean clusters, outlines, and ramps by hand before
  copying a candidate into `assets/`.
