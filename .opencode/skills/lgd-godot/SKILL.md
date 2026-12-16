---
name: LGD Godot
description: Use for any Godot 4.7 work in the LGD repository — GDScript, .tscn scenes, .tres resources, UI, themes, input actions, autoloads, or save/load changes. Contains the project map, stable names, known traps, and headless validation commands.
---

# LGD Godot

`AGENTS.md` is authoritative. Read it first; this skill adds the fast path and
the project-specific traps.

## Orient

1. Check `git status --short` and preserve unrelated changes.
2. Read `project.godot` for autoloads, input actions, and engine settings.
3. Entry scenes:
   - Main menu: `res://scenes/start_menu/start_menu.tscn`
   - Gameplay: `res://scenes/world/world.tscn`
4. Trace a feature through every layer before editing:
   `.tres` data → autoload/registry → `scripts/components/` → `.tscn` → UI.
5. `rg` every `res://` reference before moving or renaming a resource or scene.

## Project map

| Area | Location |
| --- | --- |
| Data resources | `resources/{items,buildables,recipes,quests,dialogues,npc_actions,ui}/` |
| Typed resource scripts | `scripts/resources/` |
| Autoloads | `scripts/autoloads/` |
| Reusable behavior | `scripts/components/` |
| Placement/deletion/interaction | `scripts/systems/` |
| Gameplay scenes | `scenes/{world,player,entities,systems}/` |
| UI scenes and scripts | `ui/`, `ui/components/` |
| Theme | `themes/sproutlands_ui_theme.tres` |

Autoloads, in order: `Registries`, `Inventory`, `GameState`, `SaveManager`,
`DialogueManager`, `QuestManager`, `TipsManager`. Each name is a separate node
with separate state; do not register the same script twice.

## Stable names — do not rename casually

- Nodes used by `SaveManager`: `Hana`, `PlantingSystem`, `BuildMenu`.
- Groups: `player`, `ui_layer`, `interactable`, `planting_system`,
  `rat_manager_panel`, `mushroom_houses`, `build_menu`, `container_panel`,
  `inventory_panel`, `processor_menu`.
- Resource `id` fields are save keys. Renaming an item, buildable, quest, or
  dialogue ID silently breaks existing saves.
- Input actions use mixed casing: `Up`, `Left`, `Right`, `Down` are
  capitalized; interaction is `harvest` (not `interact`); the rest
  (`place`, `cancel`, `sprint`, `toggle_inventory`, ...) are lowercase.

## Editing rules

- Use tabs, LF, `snake_case` files/functions, `PascalCase` `class_name`.
- Keep `@export` for scene-authored config and `@onready` for required children.
- Reuse the typed resource + component patterns; keep gameplay values in `.tres`.
- Keep `_process`/`_input` allocation-light; cache stable lookups.
- Never edit `.godot/`. Commit generated `.gd.uid` files with their scripts.
- Do not dump or rewrite `scenes/world/world.tscn` wholesale — it is ~1.7 MB,
  mostly embedded tilemap data. Use targeted `rg` or line-specific reads.
- Prefer Godot for scene/resource moves so UIDs and references stay coherent.

## Save/load

- `SaveManager` writes `user://saves/<world>/save.json`; world metadata is
  `world.json`. Current save shape is `version: 1`.
- `SaveableComponent.save_version` (`2`) is unrelated to the file version.
- Preserve existing keys, default missing keys when loading older saves, and
  bump the save version when the stored shape changes materially.
- Test new world, save, load, return-to-menu, and delete against an isolated
  user-data directory or temporary project copy. Never touch real
  `user://saves` in routine checks.

## Validation

Godot binary on this workstation:

```bash
/Applications/Godot.app/Contents/MacOS/Godot
```

Run the import/parse check, then both entry points:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import --no-header
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 120 --no-header
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --scene res://scenes/world/world.tscn --quit-after 120 --no-header
```

Read the logs. Godot can exit `0` while logging errors: fail on `ERROR`,
`SCRIPT ERROR`, parse errors, missing resources, or failed assertions. For
stale-import doubts, reproduce in a temporary copy without `.git` or `.godot`.

## Tooling traps

- `godot-cli status` reporting the MCP server unavailable is expected: this
  repo has the raw `addons/godot_cli` TCP bridge, not the C# Godot-MCP addon.
  Do not use `godot-cli run-tool` or install/enable addons without permission.
- `@tool` scripts run in the editor; guard editor-only side effects.
- `class_name` changes need an import/reload before the global class cache
  sees them.
- Pausing uses `get_tree().paused`; modal/autoload nodes may need
  `PROCESS_MODE_ALWAYS`.
- A space-aware reference scan is required — asset paths contain spaces and
  naive shell loops produce false missing-resource results.

## Done

Inspect the final diff and `git status`, confirm every new or moved `res://`
reference resolves, run the owning scene plus the main-scene smoke test, and
report exact commands and any remaining warnings.
