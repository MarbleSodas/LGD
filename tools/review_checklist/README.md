# LGD Content Review Checklist (Blood)

A native tool written in **Blood** (`tools/review_checklist/`) that tracks every piece of **artwork** and **dialogue / game text** in LGD that still needs review, and automatically adds new items or flags modified items whenever you sync.

## What It Tracks (Player-Facing Only)
- **Artwork**: Only image files under `assets/` (`.png`, `.gif`, `.svg`, `.webp`, `.jpg`, `.jpeg`) that are actually referenced by game scenes, resources, scripts, themes, UI, or `project.godot` — automatically excluding dev previews (`art_review/`), `source_masters/`, `assets/palette/`, `*_preview*`/`*_nightbands*` sheets, and unused third-party asset pack files.
- **Dialogue & Text**:
  - `resources/dialogues/*.tres` (speaker, portrait thumbnail, all dialogue lines & choices)
  - `resources/quests/*.tres` (title, NPC, description)
  - `resources/items/*.tres` (display name, category, description, icon)
  - `resources/buildables/*.tres` (display name, description, icon)
  - `resources/narrative/lgd.game.json` (Journal entries, Calendar events, Tips, UI Strings)

## How It Stays Up-to-Date
- Every item is fingerprinted with a **BLAKE3** hash of its file bytes or extracted text.
- **New** artwork or text added to the repo is automatically added to `review_checklist.json` with a `NEW` badge.
- **Modified** artwork or text (whose hash changed since you reviewed it) is automatically unmarked and flagged `UPDATED` while preserving your previous review notes.
- **Deleted** files are automatically removed on sync.

## Quick Start

From the repo root (`c:\Coding\LGD`):

```powershell
# Launch the interactive web UI (syncs automatically on startup)
.\tools\review_checklist\run.ps1
```

Then open **http://127.0.0.1:4173** in your browser. Click **Sync / Scan for New Items** anytime to pick up new or edited assets live.

### CLI Commands

```powershell
# Sync new/updated items and print summary
.\tools\review_checklist\run.ps1 sync

# Show review progress by category
.\tools\review_checklist\run.ps1 status

# Print unreviewed checklist in the terminal (or add --all, --art, --text)
.\tools\review_checklist\run.ps1 list
.\tools\review_checklist\run.ps1 list --art
.\tools\review_checklist\run.ps1 list --text

# Mark an item reviewed/unreviewed from the CLI
.\tools\review_checklist\run.ps1 check dialogue:tinkerer_intro --note "Looks good"
.\tools\review_checklist\run.ps1 uncheck dialogue:tinkerer_intro
```
