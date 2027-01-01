---
title: "Let's Grow Dandelions (LGD) — Consolidated Solo-Dev Development Plan"
project: LGD
status: active
date: 2026-12-31
baseline_commit: "3ff176d"
engine: "Godot 4.8 (GL Compatibility, GDScript)"
companion_docs:
  - docs/GDD.md
  - docs/ART_STYLE_GUIDE.md
  - docs/PROJECT_INDEX.md
---

# Let's Grow Dandelions (LGD) — Consolidated Development Plan

> **Purpose:** Single reference roadmap for taking LGD from **late Alpha (systems-complete)** to a **polished, shippable solo indie release** in Godot, optimized for solo-developer velocity, scope control, and early playtesting.

---

## 1. Current State Snapshot

**Stage:** **Late Alpha — Systems-Complete, Pre-Polish & Audio/Content Production.**

### What Is Built & Verified
- **Full Gameplay Spine:** 125+ runtime `.gd` scripts, 14 autoloads, 71 scenes, and 167 `.tres` resources covering Phases 1–5 of `docs/GDD.md` (Arc 1 quests, Bucee's Store, Mushroom Cottage + Basement/Tinkerer, Mouse Helpers, Processor/Fabricator, Water Pump + Fungal Aqueduct hydration, Mycelial Relays/STUART, Elias's arrival + Protection Battler + Companion Chess, and the Dandeloon ending).
- **Narrative & Data Parity:** Custom Skein runtime (`SkeinManager`, `SkeinStory`, `SkeinWorld`) validated at **100% parity** (1 flow, 8 frames, 59 sections, 243 entities).
- **Art Style & Cohesive Placeholders:** `docs/ART_STYLE_GUIDE.md` (v0.4), locked 75-color Master Palette v2, automated OKLab validator (`tools/art_contract`), and all **52 placeholder sprites** regenerated in v0.3 cozy pastel style (`3ff176d`), eliminating rough programmer-art visual jarring during playtesting.
- **Engineering & Dev Tooling:** 33 GUT unit/E2E test files, headless smoke tests, `gdlint`, Python tool tests in `.github/workflows/ci.yml`, `DevModeManager` + in-game Dev Console, atomic `.tmp`-then-rename saves in `SaveManager`, and `tools/review_checklist/`.

### Remaining Gaps & Risks
| Area | Current State | Solo-Dev Priority |
|---|---|---|
| **Audio & Soundscape** | `AudioManager` + volume buses + Godot 4.8 UI button theme hooks wired; **0** gameplay/music/ambience `AudioManager.play_*` calls | **Critical** (highest feel-per-hour ROI) |
| **Art Replacement** | 52 pastel-matched placeholders in `assets/placeholders/` (still need final polish/animation where applicable) + **41** `assets/sproutlands/` references remaining | **High** (batch by milestone, Arc 1 first) |
| **Viewport Scale** | `1024×512` (2:1) scales awkwardly on 1080p (`1×` or fractional `1.875×`); Style Guide §3 flags evaluating `960×540` | **High** (decide before final UI polish) |
| **Review Checklist** | `48 / 401` items reviewed in `tools/review_checklist/review_checklist.json` (`0/59` dialogues, `0/18` quests, `0/119` UI strings) | **Medium** (review per playable slice) |
| **World Scale vs. GDD** | `ResourceRingGenerator` spans ~240 tiles vs. 1,000-tile radius in GDD §1.4 | **Quick Win** (lock GDD to tighter ~240–300 tile playable radius) |
| **Save Safety** | Atomic `.tmp` rename exists; no `.bak` rolling fallback if a write fails mid-session | **Quick Win** |
| **Maintainability** | `scenes/world/world.gd` is 1,304 lines (`max-file-lines` disabled) | **Low/Opportunistic** (split only when touching) |
| **Release & Input** | No `export_presets.cfg`, no gamepad bindings, `MCPGameBridge` autoload active in `project.godot` | **Beta Gate** |

---

## 2. Solo-Dev Operating Principles

1. **Freeze new feature & pipeline tooling:** Core gameplay systems and art/narrative tools are already built. Invest hours in **playable polish, audio, art, and playtesting**, not more tools.
2. **Polish a Vertical Slice (Demo) before full-game art:** Take **Start Menu → Arc 1 → Bucee's Arrival** to 100% release quality first. Validate fun, readability, viewport scaling, and pacing with external testers before finalizing late-game assets.
3. **Keep scope tight and cohesive:** Favor a dense, lovingly dressed ~240–300 tile island over 1,000 tiles of sparse walking.
4. **Ship-ready discipline:** Keep `gdlint`, GUT tests, headless smoke tests, and `validate_skein.py` green on every milestone push.

---

## 3. Phased Execution Roadmap

### Phase 0 — Technical Lock & Baseline Hygiene *(1–2 days)*
*Goal: Lock foundational decisions so art and UI work never needs rework.*

- [x] Pull remote v0.3 cozy pastel placeholders (`3ff176d`), restore Godot `4.8` feature lock in `project.godot`, and simplify repo (remove orphaned `scenes/barrel.tscn`, deduplicate `QuestManager` completion helper, ignore `build/`, sync Skein export, regenerate `docs/PROJECT_INDEX.md`).
- [ ] **Lock Reference Viewport:** Run a 1-hour A/B test on 1080p/1440p comparing `1024×512` vs. `960×540` (`2×` on 1080p, `4×` on 4K) per `docs/ART_STYLE_GUIDE.md` §3, and commit to one before further UI polish.
- [ ] **Update Local Editor to Godot 4.8:** Local CLI is currently `4.7.1` while project/CI target `4.8.0` (needed for Godot 4.8 `Theme` sound hooks).
- [x] **Add `.bak` Save Fallback:** Copy previous `save.json` to `save.json.bak` in `SaveManager` before overwriting, with automatic fallback on corrupted JSON + a GUT unit test.

---

### Phase 1 — Audio & Cozy Game Feel *(1–2 weeks)*
*Goal: Bring the existing playable loop to life with sound and tactile feedback.*

- [x] **Wire `AudioManager` into Core Gameplay & UI** (with subtle pitch variance `0.95–1.05`):
  - **UI:** Connected `ui_click.wav`, `ui_hover.wav`, `ui_disabled.wav`, plus panel open/close (`ui_panel_open.wav`, `ui_panel_close.wav`) and Herbarium page-turn (`ui_page_turn.wav`) sounds.
  - **World Actions:** Wired dandelion harvest pop, planting rustle, building placement thud, delete/refund chime, grass/wood footsteps, dialogue text blips, quest completion fanfare, and mouse deposit plinks via synthesized placeholders (`tools/generate_phase1_audio.py`) ready for drop-in replacement.
  - **Ambience & Music:** Wired seamless looping daytime ambient beds (`meadow_breeze.wav` + proximity-blended `stream_water.wav`) and 3 cozy loops (`title_theme.wav`, `meadow_day.wav`, `cottage_cozy.wav`) via `WorldSoundscape`. *(Swap in curated commercial/CC0 or commissioned tracks whenever ready.)*
- [x] **Tactile Cozy Juice:**
  - Micro-particle bursts (`CozyVfx`) on planting, harvesting, building placement, and dismantling.
  - Ambient daytime life (`AmbientLifeLayer`: floating dandelion seeds, soft leaves, golden-hour summer fireflies).
  - Subtle audio/visual confirmation (deposit particles, container pop tween, and distance-attenuated chime) when Mouse Helpers deposit into Barrels or Processors.

---

### Phase 2 — Vertical Slice / Playable Demo: Arc 1 → Bucee's Arrival *(2–4 weeks)*
*Goal: A complete, self-contained 30–60 minute demo with zero `sproutlands` leftovers and reviewed dialogue.*

- [x] **Arc 1 & Sanctuary Art & Asset Finalization:**
  - Verified complete 4-direction idle & walk animations (plus 4-direction harvest for Mouse Helper) for Vera, Glider, Bucee, and Mouse Helper on permanent `assets/characters/` sheets.
  - Migrated the last 6 `assets/sproutlands/` runtime references (fonts) to `assets/fonts/` — **0** `assets/sproutlands/` references remain across scenes, UI, themes, scripts, resources, and tests.
  - Verified Arc 1 core entities use permanent `assets/` paths (remaining `assets/placeholders/` assets are Mid-Game/Endgame Batch A & B).
- [ ] **Arc 1 Content & Dialogue Review:**
  - [x] Fixed Arc 1 canonical glossary drift (`docs/GDD.md` §1.3: *Mushroom Mouse Hut*, *Mouse Helper*, *Barrel*, *Shrooms*) across Skein master script, compiled `lgd.game.json`, and `.tres` quest/dialogue fallbacks.
  - [x] Wired dynamic keybind formatting (`SettingsManager.format_action_prompt()`) globally in `InteractPrompt` and `DialogueBox` so all world prompts and dialogue hints update live when keys are rebound.
  - [ ] Complete human pass through Intro → *Getting Started* → *Shrooms & Mushroom Mouse Huts* → *Trees & Acorns* → *The Processor* → *Setting Up Shop* and core UI strings in `tools/review_checklist/`.
- [ ] **External Playtest #1 (3–5 Uncoached Testers):**
  - Observe fresh players from Start Menu through Bucee's Store.
  - Fix onboarding friction, unclear quest goals, UI hiccups, and pacing dead spots.

---

### Phase 3 — Mid-Game & Endgame Art, Content & Balance *(4–8 weeks, batched)*
*Goal: Promote remaining pastel placeholders to final assets and tune the full game curve.*

- [ ] **Batch A — Mid-Game Automation & Cottage Basement:**
  - Finalize Tinkerer (Kevin) sprites/portrait, Fabricator, Water Pump, Fungal Aqueduct, Mossy Granite, Geode, Willow Wrench, BOB, STUART, and processed item icons.
- [ ] **Batch B — Elias, Barnaby & Endgame:**
  - Finalize Elias's 4 life-stage sprites + portrait, Barnaby, Dandeloon monument, keepsakes, and Bucee's Store cozy decor pack.
- [ ] **Full-Game Economy & Pacing Pass:**
  - Use `DevModeManager` / Dev Console to run timed playthroughs through Mid-Game → Fall 30 (Elias) → Dandeloon.
  - Tune endgame scaling (verify `1,000,000,000` Dandelion Tufts Dandeloon target vs. Tier III Seedbed + Wish Amplifier curve feels rewarding, not grindy).
  - Update `docs/GDD.md` §1.4 world radius to match the tuned playable map size (~240–300 tiles).
- [ ] **Complete `tools/review_checklist/` pass** across remaining dialogues, quests, Herbarium entries, and UI strings.

---

### Phase 4 — Performance, Maintainability & Accessibility *(1–2 weeks)*
*Goal: Rock-solid 60 FPS in dense late-game farms and comfortable play across desktop and Steam Deck.*

- [ ] **Late-Game Factory Stress Test:**
  - Spawn 20+ Mushroom Mouse Huts, 50+ Seedbeds, Aqueducts, and Processors via Dev Console; profile `_process` / `_physics_process` in Godot Profiler and optimize any hot paths (`RatAssistant`, `PlantingSystem`, `HydrationOverlay`).
- [ ] **Opportunistic Refactoring:**
  - Extract interior transitions and world pickup spawning out of `scenes/world/world.gd` if needed to keep bug-fixing clean.
- [ ] **Accessibility & Controls:**
  - Add gamepad bindings (or verify Steam Input layout for Steam Deck).
  - Audit UI panels for WCAG 2.2 AA contrast per `docs/ART_STYLE_GUIDE.md` §12.

---

### Phase 5 — Beta, Exports & Release Pipeline *(1–2 weeks)*
*Goal: Clean, reproducible release builds verified end-to-end outside the editor.*

- [ ] **Export Presets & Release Gating:**
  - Create `export_presets.cfg` for target platforms (Windows / Linux / macOS).
  - Gate or strip `MCPGameBridge` and `DevModeManager` cheats in release builds (`OS.has_feature("editor")` / export feature tags).
  - Add a CI release-export check.
- [ ] **Exported-Build Full Playthrough:**
  - Complete a fresh-save-to-Dandeloon run on an exported binary to catch case-sensitive resource paths, missing `.import` files, and save/load edge cases.
- [ ] **Launch & Storefront Assets:**
  - Capture gameplay trailer/GIFs from the polished Vertical Slice, create storefront capsule art, and publish Demo / Release build.

---

## 4. Definition of Done (Per Milestone)

Before merging or pushing any milestone to `main`:
1. `gdlint .` passes with zero errors.
2. GUT unit/E2E suite passes with zero errors (`godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json -gexit`).
3. Headless smoke tests for `start_menu.tscn` and `world.tscn` pass with no `SCRIPT ERROR` or `ERROR:`.
4. `python tools/validate_skein.py` reports 100% parity.
5. `pytest tools/art_contract/tests/` passes.
