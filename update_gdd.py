with open('docs/GDD.md', 'r') as f:
    content = f.read()

# The exact old text
old_text = """## 3.2 Farming and ecology

**As built:** plants are placed `BuildableItem` scenes with `GrowthComponent` real-time stage timers, harvested through `InteractionManager` with a timed progress bar. There is no soil, water, or day logic.

**Target model:** separate soil from crop.

```text
SOIL TILE                         CROP (optional)
state: UNTILLED | TILLED          id, growth_points, stage, watered_today
moisture: 0 | 1 | 2               modifier: NONE | COMPOST | MULCH | RICH
modifier: NONE | COMPOST | MULCH  wilt_days
```

### Soil state machine

```text
UNTILLED ──hoe (2 energy)──► TILLED
TILLED ──water (1)──► moisture = min(2, moisture + 1)
TILLED ──day rollover──► moisture = max(0, moisture - 1)
TILLED + moisture 0 for 0 days ──► stays TILLED (no penalty)
```

### Crop life cycle

```text
PLANTED ──watered day──► GROWING (stage 1..n) ──final stage──► HARVESTABLE
HARVESTABLE ──harvest──► removed  OR  regrow reset to stage 0
GROWING ──7 days no water──► WILTED
WILTED ──water──► GROWING (resumes, no loss)
WILTED ──14 days──► returns seed to soil (still no item loss)
```

> [!WARNING] Design stance
> Nothing the player planted is permanently destroyed. Neglect costs time, never progress. This is also a story stance: the world repairs rather than decays.

### Growth tick

Runs once at 06:00, after weather is rolled, not per frame.

```gdscript
func advance_day(day: int) -> void:
	for plot in tilled_plots:
		var crop := plot.crop
		if crop == null:
			if not Weather.is_raining:
				plot.moisture = max(0, plot.moisture - 1)
			continue

		# Rain satisfies the full daily need; watering must reach crop.water_per_day.
		var watered := Weather.is_raining or plot.moisture >= crop.water_per_day

		if watered:
			crop.dry_days = 0
			crop.wilt_days = 0
			if crop.wilted:
				crop.wilted = false
			crop.growth_points += 1
		else:
			crop.dry_days += 1
			if crop.dry_days >= 7:
				crop.wilted = true
			if crop.wilted:
				crop.wilt_days += 1
				if crop.wilt_days >= 14:
					return_seed_to_soil(plot)  # seed is refunded; no item loss
					continue

		if not Weather.is_raining:
			plot.moisture = max(0, plot.moisture - 1)
```

**Ordering invariant:** weather is rolled first, then this tick runs. Rain therefore counts for the day being advanced.

**Growth representation:** keep integer `growth_points` (days), derive the visual stage:

```text
stage = floor(growth_points / growth_days * stage_count), clamped to stage_count - 1
```

### Crop roster (working names — rename freely)

| Crop | Seed | Yield | Days | Stages | Regrow | Moisture need | Notes |
|---|---|---|---|---|---|---|---|
| Dandelion | `dandelion_seed` | `dandelion_tuft` ×1 | 2 | 3 | No | 1/day | Tutorial crop |
| Mushroom | `shroom_spore` | `shroom` ×2 | 3 | 3 | 2 days | 1/day | +1 yield in shade |
| Reed | `reed_seed` | `reed` ×3 | 4 | 3 | 3 days | 2/day | Requires wet soil |
| Berry | `berry_seed` | `berry` ×2 | 5 | 3 | 2 days | 1/day | — |
| Root | `root_seed` | `root` ×1 | 6 | 3 | No | 1/day | Higher value; Phase 1 |
| Bloom | `bloom_seed` | `bloom` ×1 | 7 | 3 | No | 1/day | Decorative/value; Phase 1 |

### Fertilizer and modifiers

| Modifier | Effect | Duration | Source |
|---|---|---|---|
| Compost | +1 growth point immediately | One-time | Craft: 3 shroom |
| Mulch | Moisture does not decay for 2 days | 2 days | Craft: 2 wood |
| Rich soil | +1 harvest yield | One harvest | Quest reward |

One modifier per tile. Applying a second replaces the first with a confirmation prompt. Modifiers attach to and are consumed by the soil tile, not the crop: COMPOST applies immediately, MULCH expires with the tile, and RICH is consumed when that tile's crop is harvested.

**Harvest interaction:** 0.4 s hold, cancelable by movement, yields items directly to inventory. If the inventory is full, a `GroundItem` spawns at the plot instead of dropping the yield; ground items despawn at day rollover and are auto-swept to the nearest container if space exists — no lost loot.

**Wild ecology:** wild nodes are separate from crops. They respawn at day rollover, never grow in real time, and are capped per region.

## 3.3 Building, placement, storage, crafting

**As built:** `PlacementManager` handles snapping, previews, costs, flip, and bulk placement; `DeletionManager` handles highlight, bulk delete, and 100% refund; `PlantingSystem` owns `occupied_tiles`.

### Placement validation order

1. Mode is PLACE and a buildable is active
2. Player can afford `build_costs`
3. Tile is inside the buildable region (not water/cliff/road-blocked)
4. Footprint fits and every tile is free in `occupied_tiles`
5. No overlap with player, NPC, rat, or another footprint
6. Terrain tag allows it (e.g., reed only on wet soil)
7. Preview valid → confirm places, deducts cost, registers footprint

### Placement rules

| Rule | Value |
|---|---|
| Grid | 32×32 px |
| Rotation | 90° steps for supported buildables |
| Flip | Horizontal only, `supports_flip` |
> [!NOTE] 🧭 Target vs as-built
> **As built**, `_place_bulk()` in `placement_manager.gd` already validates all tiles before charging and consumes materials only after validation — so "validate all before charging" is already true. The **32-tile cap** is the only delta, and it is 🧭 Target: there is no cap today, so a drag can place unbounded tiles. Partial-report on a partial success is also 🧭 Target.
>
> | Bulk placement | Drag rectangle, max 32 tiles 🧭; validate all before charging (as-built) |
| Placement range | 3 tiles from Vera |
| Cancel | RMB / B — nothing was spent, so nothing is refunded |
| Occupied tiles | Center tile stored for multi-tile objects |

### Dismantle and refund rules

| Case | Behavior |
|---|---|
| Player-built, empty | 100% material refund |
| Player-built, container has items | Blocked: "Empty it first" (or explicit "send to inventory" if space) |
| Player-built, crop growing | Refund seed only; crop is lost with confirmation |
| World-generated node | No refund; yields normal harvest |
| Bulk dismantle | Per-object validation; partial success reported |

### Storage tiers

| Buildable | Slots | Restriction | Cost (target) |
|---|---|---|---|
| Barrel | **30** (as-built: `ContainerInventory` default) | Any | 20 wood |
| Chest 🧭 | 36 | Any | 30 wood + 5 stone — no `.tres` exists yet |
| Silo 🧭 | 48 | Materials only | 40 wood + 20 stone — no `.tres` exists yet |

> [!WARNING] Container migration invariant
> The barrel keeps its as-built 30 slots so v1 contents are never orphaned. On load, any saved container with more slots than its current `slot_count` merges overflow into free slots; if space runs out, the remainder spills to ground at the container with a `push_warning`. Container load never silently discards items.

**Container UI:** grid, sort, "Deposit all matching," "Take all," shift-click transfer, capacity label. Storage contents save inside the placed object's `get_save_data()` so `PlantingSystem` round-trips them unchanged.

### Crafting stations

| Station | Function | Phase |
|---|---|---|
| Processor | 1 input → 1 output over time (existing: wood → acorn) | ✅ Phase 0 |
| Workbench | Recipe list, multi-input crafting | Phase 0 |
| Kitchen | Consumable buffs (flavor only) | Phase 1 |

Recipes are `.tres` resources; unlocked recipes persist in `Registries` (`unlocked_recipes` already exists).

### Housing

- **`mushroom_house`** is both a building and the rat's home/task board. It stores assigned source zones, output container, and rat assignment. It must be placed before the rat can work.
- **`cozy_cottage`** is Vera's home. It is player-built (20 shroom + 30 wood, 2×2 footprint). It is the one interior Glider never enters (G4, §3.7).

## 3.4 Companion AI — the rat

**As built:** `RatAssistant` + `StateMachine` with Idle, MoveToSource, Harvest, Deposit, ReturnHome. Tasks assigned by `MushroomHouse`: deposit if full → harvest → flush inventory. Movement is direct steering with no pathfinding, so it can wedge on buildings.

> [!NOTE] 🧭 Target FSM
> The eight-state contract below (with `NavigationAgent2D`, `STUCK` recovery, and stamina) is a **Phase 1** upgrade. Phase 0 keeps the five-state direct-steering build. M3's exit criteria are written against the five-state build.

### Phase 0: as-built FSM

The rat ships today with **five states** and **direct steering** — no `NavigationAgent2D`, no stamina, no task chip. This is the Phase 0 contract.

```text
                 ┌──────────────┐
      ┌─────────►│    IDLE      │◄────────────┐
      │          └──────┬───────┘             │
      │                 │ task assigned       │
      │          ┌──────▼───────┐             │
      │          │   ASSIGNED   │             │
      │          └──────┬───────┘             │
      │                 │                     │
      │          ┌──────▼───────┐   unreachable│
      │          │    GOTO      ├──────► STUCK│
      │          └──────┬───────┘             │
      │                 │ arrived             │
      │          ┌──────▼───────┐             │
      │          │    WORK      │             │
      │          └──────┬───────┘             │
      │                 │ carry full / done   │
      │          ┌──────▼───────┐             │
      │          │    HAUL      │             │
      │          └──────┬───────┘             │
      │                 │ at container        │
      │          ┌──────▼───────┐             │
      │          │    STORE     ├─────────────┘
      │          └──────┬───────┘
      │                 │ stamina < 20
      │          ┌──────▼───────┐
      └──────────┤     REST     │
                 └──────────────┘
```

### State contract (Phase 0, as built)

| State | Enter | Update | Exit |
|---|---|---|---|
| **Idle** | Clear task, play idle | 1 Hz scan for new task | Task assigned |
| **Move** | Set `target_position` from coords | Direct steering toward target; `move_and_slide()` | Arrived within threshold |
| **Harvest** | Face source, play work anim | Harvest 1.2 s | Tile empty |
| **Deposit** | Face container, play work anim | Deposit 0.4 s | Carry empty |
| **ReturnHome** | Path home | Direct steering | Arrived |

> [!NOTE] 🧭 Target FSM (Phase 1)
> The eight-state contract below — `NavigationAgent2D` pathfinding, `STUCK` recovery, `REST` stamina, and the `ASSIGNED`/`GOTO`/`WORK`/`HAUL`/`STORE` split — is the **Phase 1 target**, not Phase 0. It is listed here so the milestone exit criteria stay legible, but M3 must not depend on nav-agent pathfinding. Direct steering is the Phase 0 truth.

| State | Enter | Update | Exit |
|---|---|---|---|
| IDLE | Clear task, play idle | 1 Hz scan for new task | Task assigned |
| ASSIGNED | Reserve target tile | Show task chip | Immediately → GOTO |
| GOTO | NavigationAgent2D target | Repath every 0.5 s; stuck timer 1.5 s | Arrived or STUCK |
| WORK | Face target, play work anim | Harvest 1.2 s / deposit 0.4 s | Carry full or tile empty |
| HAUL | Path to output container | — | Arrived |
| STORE | Transfer matching items | 0.4 s | Inventory empty |
| REST | Path home, sit | Restore 10 stamina/s | Stamina 100 |
| STUCK | Play confused anim, repath | 2 s | Retry once, then return home |

### Task priority

1. Deposit if carry ≥ 80% capacity
2. Deposit if the current item type is complete for the quest
3. Harvest nearest ready crop inside an assigned zone
4. Flush inventory at 20:00
5. Idle wander within 3 tiles of home

### Tuning

| Parameter | Value |
|---|---|
| Move speed | 80 px/s (as-built) |
| Carry capacity | **10 units** (as-built: `RatInventory.max_capacity`); 12 is 🧭 Target |
| Harvest duration | 1.2 s |
| Deposit duration | 0.4 s (as-built) |
| Work radius | Assigned zone, max 12 tiles from home |
| Repath interval | 0.5 s |
| Stuck threshold | 1.5 s without progress |
| Stamina | 100; work −5, travel −0.5/s, rest +10/s |
| Task scan | 1 Hz |

### Command interface

Hold **C / LB** to open a companion wheel with four context actions:

```text
            FOLLOW
   WAIT ────┼──── WORK HERE
            RETURN HOME
```

- **Follow** — trails Vera at 2 tiles.
- **Work here** — assigns the current 5×5 area as a temporary zone.
- **Wait** — stops in place, retains assignment.
- **Return home** — clears task, paths home, rests.

### Save policy

`CompanionManager` is the single source of truth. `MushroomHouse.get_save_data()` must stop embedding `rat.get_save_data()`; migration ignores the legacy rat sub-key. Save only `home_tile`, assigned zones, carried items, and stamina. On load the rat respawns at home in IDLE. The round-trip test asserts exactly one restore path.

**Ownership split:** `MushroomHouse` remains the task board (source/output zones, harvest priority). `CompanionManager` owns identity, assignment records, and persistence. The rat node executes tasks and never writes save data directly. If `home_tile` no longer resolves to a mushroom house on load, the rat returns to IDLE and the task board prompts reassignment.


"""

new_text = """## 3.2 Farming and ecology (Current implementation)

**As built:** plants are `BuildableItem` scenes with `GrowthComponent` real-time stage timers. Harvest is through `InteractionManager`. There is no soil, water, or day logic.

### Crop life cycle (As built)
- Plant a seed (placed `BuildableItem`).
- `GrowthComponent` advances stages based on a fixed timer (`duration` in `.tres`).
- When `duration == 0` or final stage is reached, `harvest_ready` is emitted.
- Harvest yields the configured item and amount.

## 3.3 Building, placement, storage, crafting (Current implementation)
- `PlacementManager` handles snapping, previews, costs, flip, and bulk placement.
- `DeletionManager` handles highlight, bulk delete, and 100% refund.
- `PlantingSystem` owns `occupied_tiles`.
- `ProcessorBuilding` uses a timer-based `State` (IDLE, PROCESSING, WAITING_OUTPUT) to convert input items to output items.

## 3.4 Companion AI — the rat (Current implementation)
- `RatAssistant` uses a 5-state FSM (Idle, Move, Harvest, Deposit, ReturnHome).
- Uses direct steering; no `NavigationAgent2D` / pathfinding.
- Carry capacity is 10 items.


"""

if old_text in content:
    new_content = content.replace(old_text, new_text)
    with open('docs/GDD.md', 'w') as f:
        f.write(new_content)
    print('SUCCESS: Replacement done!')
else:
    print('FAILURE: Old text not found exactly')
    # Debug: find differences
    start_idx = content.index('## 3.2 Farming and ecology')
    end_idx = content.index('## 3.5 Glider — gameplay role')
    actual = content[start_idx:end_idx]
    if old_text == actual:
        print('But they ARE equal!')
    else:
        print('Lengths:', len(old_text), len(actual))
        for i, (o, a) in enumerate(zip(old_text, actual)):
            if o != a:
                print(f'First diff at {i}: old={repr(o)} actual={repr(a)}')
                print(f'Context old: {repr(old_text[max(0,i-20):i+20])}')
                print(f'Context act: {repr(actual[max(0,i-20):i+20])}')
                break