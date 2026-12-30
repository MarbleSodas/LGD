#!/usr/bin/env python3
"""Single-page local web editor for ALL player-facing text in LGD's Skein project.

Loads `narrative/lgd.skein/` (both `project.json` entities and `flows/*.json`
dialogues & choices), displays every player-facing string on one searchable,
filterable page, and saves edits directly back to `narrative/lgd.skein/` while
recompiling `resources/narrative/lgd.game.json` and running `validate_skein.py`.

Usage:
    python tools/skein_text_editor.py [--port 8765] [--no-browser]
"""

from __future__ import annotations

import argparse
import http.server
import json
import subprocess
import sys
import threading
import webbrowser
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import skein_sync  # noqa: E402

REPO_ROOT = skein_sync.REPO_ROOT
VALIDATE_SCRIPT = TOOLS_DIR / "validate_skein.py"


def build_editor_payload() -> dict[str, Any]:
    proj, flows_map = skein_sync.load_project_and_flows()
    templates = proj.get("templates", {})
    entities = proj.get("entities", {})

    # Map speaker entity id -> display name
    char_names: dict[str, str] = {}
    for eid, ent in entities.items():
        tmpl = templates.get(ent.get("templateId", ""), {})
        if tmpl.get("technicalName") == "Character":
            char_names[eid] = ent.get("name") or ent.get("technicalName") or eid

    items: list[dict[str, Any]] = []

    # 1. Dialogues & Choices from the unified master flow (grouped by Frame / Section)
    sorted_flows = sorted(flows_map.values(), key=lambda pair: (pair[1].get("order", 0), pair[1].get("name", "")))
    frame_order: dict[str, int] = {f["label"]: idx for idx, f in enumerate(skein_sync.MASTER_FRAMES)}
    for fp, fl in sorted_flows:
        fid = fl["id"]
        fname = fl.get("name", fp.stem)
        nodes = fl.get("nodes", {})
        edges = fl.get("edges", {})

        # Sort dialogue nodes by Frame order, then section, then top-to-bottom (y, x)
        dlg_nodes = [
            n for n in nodes.values() if n.get("type") == "dialogue"
        ]
        dlg_nodes.sort(
            key=lambda n: (
                frame_order.get(n.get("data", {}).get("sectionFrame", ""), 999),
                n.get("data", {}).get("section", fname),
                n.get("position", {}).get("y", 0),
                n.get("position", {}).get("x", 0),
                n["id"],
            )
        )
        for node in dlg_nodes:
            data = node.get("data", {})
            spk = char_names.get(data.get("speakerId", ""), "")
            line_id = data.get("lineId") or node["id"][:8]
            sec_name = data.get("section") or fname
            sec_frame = data.get("sectionFrame") or fname
            items.append({
                "uid": f"flow_node:{fid}:{node['id']}",
                "category": "dialogues",
                "subcategory": sec_frame,
                "title": f"{sec_name} · {line_id}",
                "badge": spk or "Narrator",
                "meta": f"Frame: {sec_frame} | Section: {sec_name} ({fp.name})",
                "fields": [
                    {
                        "key": "text",
                        "label": "Dialogue Line",
                        "value": str(data.get("text", "")),
                        "multiline": True,
                    }
                ],
            })

        # Choice edges with choiceText
        choice_edges = [e for e in edges.values() if e.get("choiceText")]
        choice_edges.sort(key=lambda e: (e.get("order", 0), e["id"]))
        for edge in choice_edges:
            cid = edge.get("choiceLineId") or edge["id"][:8]
            src_node = nodes.get(edge.get("source", ""), {})
            src_data = src_node.get("data", {})
            sec_name = src_data.get("section") or fname
            sec_frame = src_data.get("sectionFrame") or fname
            items.append({
                "uid": f"flow_choice:{fid}:{edge['id']}",
                "category": "dialogues",
                "subcategory": sec_frame,
                "title": f"{sec_name} · Choice ({cid})",
                "badge": "Player Choice",
                "meta": (
                    f"Frame: {sec_frame} | Section: {sec_name} ({fp.name})"
                    + (f" | Requires: {edge['requires']}" if edge.get("requires") else "")
                ),
                "fields": [
                    {
                        "key": "choiceText",
                        "label": "Choice Text",
                        "value": str(edge.get("choiceText", "")),
                        "multiline": False,
                    }
                ],
            })

    # 2. Entities grouped by template
    tmpl_cat_map = {
        "JournalEntry": "journal",
        "Quest": "quests",
        "Item": "items",
        "Buildable": "buildables",
        "CalendarEvent": "calendar",
        "Character": "characters",
        "Tip": "tips",
        "UIString": "ui",
    }

    sorted_entities = sorted(
        entities.values(),
        key=lambda e: (e.get("order", 0), e.get("technicalName", "")),
    )

    for ent in sorted_entities:
        tid = ent.get("templateId", "")
        tmpl = templates.get(tid, {})
        t_tech = tmpl.get("technicalName", "")
        cat = tmpl_cat_map.get(t_tech)
        if not cat:
            continue

        props_by_order = sorted(tmpl.get("properties", {}).values(), key=lambda p: p.get("order", 0))
        vals = ent.get("values", {})
        prop_val_by_tech = {
            p.get("technicalName", ""): str(vals.get(p["id"], p.get("defaultValue", "")))
            for p in props_by_order
        }

        fields: list[dict[str, Any]] = []
        for p in props_by_order:
            if not p.get("translatable", False):
                continue
            p_tech = p.get("technicalName", "")
            # Only show post_elias_description when populated or for mem_07
            if t_tech == "JournalEntry" and p_tech == "post_elias_description":
                if prop_val_by_tech.get("entry_id") != "mem_07" and not prop_val_by_tech.get(p_tech):
                    continue
            if t_tech == "JournalEntry" and p_tech == "reward_label":
                if prop_val_by_tech.get("tab") != "memories" and not prop_val_by_tech.get(p_tech):
                    continue
            fields.append({
                "key": p["id"],
                "label": p.get("name", p_tech),
                "value": str(vals.get(p["id"], p.get("defaultValue", ""))),
                "multiline": p.get("type") == "longText",
            })

        if not fields:
            continue

        subcat = ""
        badge = t_tech
        meta = ent.get("technicalName", "")
        if t_tech == "JournalEntry":
            subcat = prop_val_by_tech.get("tab", "flora")
            badge = f"Journal · {subcat.capitalize()}"
            meta = f"ID: {prop_val_by_tech.get('entry_id', '')}"
        elif t_tech == "CalendarEvent":
            subcat = prop_val_by_tech.get("category", "holiday")
            badge = f"Event · {subcat.capitalize()}"
            meta = f"ID: {prop_val_by_tech.get('event_id', '')}"
        elif t_tech == "UIString":
            ctx = prop_val_by_tech.get("context", "")
            badge = "UI String"
            meta = ctx if ctx else ent.get("technicalName", "")
        elif t_tech == "Quest":
            badge = "Quest"
            meta = f"ID: {prop_val_by_tech.get('quest_id', '')}"
        elif t_tech == "Item":
            badge = "Item"
            meta = f"ID: {prop_val_by_tech.get('item_id', '')}"
        elif t_tech == "Buildable":
            badge = "Buildable"
            meta = f"ID: {prop_val_by_tech.get('buildable_id', '')}"
        elif t_tech == "Tip":
            badge = "Tip"
            meta = f"ID: {prop_val_by_tech.get('tip_id', '')}"
        elif t_tech == "Character":
            badge = "Character"
            meta = prop_val_by_tech.get("portrait_res", "")

        items.append({
            "uid": f"entity:{ent['id']}",
            "category": cat,
            "subcategory": subcat,
            "title": ent.get("name") or ent.get("technicalName") or ent["id"],
            "badge": badge,
            "meta": meta,
            "fields": fields,
        })

    return {
        "projectName": proj.get("meta", {}).get("name", "LGD"),
        "skeinPath": str(skein_sync.SKEIN_DIR.relative_to(REPO_ROOT)),
        "exportPath": str(skein_sync.EXPORT_PATH.relative_to(REPO_ROOT)),
        "items": items,
    }


def apply_edits_and_export(edits: dict[str, dict[str, str]]) -> dict[str, Any]:
    proj, flows_map = skein_sync.load_project_and_flows()
    entities = proj.get("entities", {})
    templates = proj.get("templates", {})

    saved_count = 0
    for uid, field_updates in edits.items():
        if not isinstance(field_updates, dict):
            continue
        if uid.startswith("entity:"):
            eid = uid[len("entity:"):]
            ent = entities.get(eid)
            if not ent:
                continue
            vals = ent.setdefault("values", {})
            tmpl = templates.get(ent.get("templateId", ""), {})
            props = tmpl.get("properties", {})
            for prop_id, new_val in field_updates.items():
                if prop_id in props:
                    vals[prop_id] = str(new_val)
                    saved_count += 1
                    # Keep entity display name in sync with title/display_name if edited
                    p_tech = props[prop_id].get("technicalName")
                    if p_tech in ("title", "display_name") and str(new_val).strip():
                        ent["name"] = str(new_val).strip()
        elif uid.startswith("flow_node:"):
            _, fid, nid = uid.split(":", 2)
            pair = flows_map.get(fid)
            if not pair:
                continue
            node = pair[1].get("nodes", {}).get(nid)
            if not node:
                continue
            if "text" in field_updates:
                node.setdefault("data", {})["text"] = str(field_updates["text"])
                saved_count += 1
        elif uid.startswith("flow_choice:"):
            _, fid, edge_id = uid.split(":", 2)
            pair = flows_map.get(fid)
            if not pair:
                continue
            edge = pair[1].get("edges", {}).get(edge_id)
            if not edge:
                continue
            if "choiceText" in field_updates:
                edge["choiceText"] = str(field_updates["choiceText"])
                saved_count += 1

    skein_sync.save_project_and_export(proj, flows_map)

    val_ok = True
    val_out = ""
    if VALIDATE_SCRIPT.exists():
        proc = subprocess.run(
            [sys.executable, str(VALIDATE_SCRIPT)],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
        )
        val_ok = proc.returncode == 0
        val_out = (proc.stdout + proc.stderr).strip()

    return {
        "ok": True,
        "savedCount": saved_count,
        "validationOk": val_ok,
        "validationOutput": val_out,
    }


HTML_PAGE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>LGD Skein — Single-Page Text Editor</title>
<style>
  :root {
    --bg: #f6f1e6;
    --surface: #fffdf8;
    --surface-2: #efe6d5;
    --border: #d7c7ae;
    --ink: #2f241d;
    --muted: #715e50;
    --accent: #3d6b47;
    --accent-hover: #2f5538;
    --dirty: #c87b1e;
    --dirty-bg: #fff8ea;
    --danger: #a63d3d;
    --radius: 8px;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
    background: var(--bg);
    color: var(--ink);
    line-height: 1.45;
  }
  header {
    position: sticky;
    top: 0;
    z-index: 20;
    background: var(--surface);
    border-bottom: 1px solid var(--border);
    padding: 12px 20px;
    box-shadow: 0 2px 8px rgba(47, 36, 29, 0.06);
  }
  .top-row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 12px;
    justify-content: space-between;
  }
  .brand h1 {
    margin: 0;
    font-size: 18px;
    font-weight: 700;
  }
  .brand .sub {
    font-size: 12px;
    color: var(--muted);
  }
  .actions {
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }
  .search-wrap {
    flex: 1 1 260px;
    max-width: 440px;
  }
  .search-wrap input {
    width: 100%;
    padding: 8px 12px;
    border: 1px solid var(--border);
    border-radius: var(--radius);
    font-size: 14px;
    background: var(--bg);
    color: var(--ink);
  }
  .search-wrap input:focus {
    outline: 2px solid var(--accent);
    background: #fff;
  }
  button {
    border: 1px solid var(--border);
    background: var(--surface);
    color: var(--ink);
    padding: 7px 13px;
    border-radius: var(--radius);
    font-size: 13px;
    font-weight: 600;
    cursor: pointer;
    transition: background 0.12s, border-color 0.12s;
  }
  button:hover:not(:disabled) { background: var(--surface-2); }
  button:disabled { opacity: 0.45; cursor: not-allowed; }
  button.primary {
    background: var(--accent);
    border-color: var(--accent);
    color: #fff;
  }
  button.primary:hover:not(:disabled) { background: var(--accent-hover); }
  button.pill {
    padding: 5px 11px;
    font-size: 12px;
    border-radius: 999px;
  }
  button.pill.active {
    background: var(--ink);
    color: #fff;
    border-color: var(--ink);
  }
  .filters {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
    margin-top: 10px;
    align-items: center;
  }
  .subfilters {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
    margin-top: 8px;
    padding-top: 8px;
    border-top: 1px dashed var(--border);
    align-items: center;
  }
  .banner {
    margin-top: 8px;
    padding: 8px 12px;
    border-radius: var(--radius);
    font-size: 13px;
    display: none;
  }
  .banner.ok { display: block; background: #e6f4ea; color: #1e4d2b; border: 1px solid #a8d5b5; }
  .banner.err { display: block; background: #fdecea; color: #7a1f1f; border: 1px solid #f2b8b5; }
  main {
    max-width: 1120px;
    margin: 18px auto 60px;
    padding: 0 20px;
  }
  .summary-bar {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 12px;
    font-size: 13px;
    color: var(--muted);
  }
  .card {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 12px 14px;
    margin-bottom: 10px;
    transition: border-color 0.12s, background 0.12s;
  }
  .card.dirty {
    border-color: var(--dirty);
    background: var(--dirty-bg);
  }
  .card-head {
    display: flex;
    justify-content: space-between;
    align-items: baseline;
    gap: 10px;
    margin-bottom: 8px;
    flex-wrap: wrap;
  }
  .card-title {
    font-weight: 700;
    font-size: 14px;
  }
  .badge {
    display: inline-block;
    font-size: 11px;
    font-weight: 600;
    padding: 2px 8px;
    border-radius: 999px;
    background: var(--surface-2);
    color: var(--muted);
    margin-left: 6px;
  }
  .meta {
    font-size: 12px;
    color: var(--muted);
  }
  .field {
    margin-top: 8px;
  }
  .field-head {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 3px;
  }
  .field label {
    font-size: 12px;
    font-weight: 600;
    color: var(--muted);
  }
  .field .revert-btn {
    padding: 2px 7px;
    font-size: 11px;
    color: var(--dirty);
    border-color: var(--dirty);
  }
  .field input[type="text"],
  .field textarea {
    width: 100%;
    font-family: inherit;
    font-size: 14px;
    color: var(--ink);
    background: #fff;
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 7px 10px;
    resize: vertical;
  }
  .field textarea {
    min-height: 58px;
  }
  .field input[type="text"]:focus,
  .field textarea:focus {
    outline: 2px solid var(--accent);
    border-color: var(--accent);
  }
  .empty {
    text-align: center;
    padding: 40px 20px;
    color: var(--muted);
    font-size: 14px;
  }
</style>
</head>
<body>
<header>
  <div class="top-row">
    <div class="brand">
      <h1 id="projectTitle">LGD Skein — All Player-Facing Text</h1>
      <div class="sub" id="projectSub">Loading...</div>
    </div>
    <div class="search-wrap">
      <input id="searchInput" type="search" placeholder="Search all dialogues, journal entries, quests, items, UI..." />
    </div>
    <div class="actions">
      <button id="dirtyOnlyBtn" class="pill" title="Show only modified entries">Modified (0)</button>
      <button id="revertAllBtn" disabled>Revert All</button>
      <button id="saveBtn" class="primary" disabled>Save &amp; Export (Ctrl+S)</button>
    </div>
  </div>
  <div class="filters" id="categoryFilters"></div>
  <div class="subfilters" id="subFilters" style="display:none"></div>
  <div class="banner" id="banner"></div>
</header>

<main>
  <div class="summary-bar">
    <span id="visibleCount">Loading...</span>
    <span>Edits write directly to <code>narrative/lgd.skein/</code> &amp; recompile <code>resources/narrative/lgd.game.json</code></span>
  </div>
  <div id="list"></div>
</main>

<script>
const CATEGORIES = [
  { id: "all", label: "All" },
  { id: "dialogues", label: "Dialogues" },
  { id: "journal", label: "Journal (Herbarium)" },
  { id: "quests", label: "Quests" },
  { id: "items", label: "Items" },
  { id: "buildables", label: "Buildables" },
  { id: "calendar", label: "Calendar Events" },
  { id: "characters", label: "Characters" },
  { id: "tips", label: "Tips" },
  { id: "ui", label: "UI Strings" },
];

let allItems = [];
let activeCategory = "all";
let activeSubcategory = "all";
let dirtyOnly = false;
let searchQuery = "";
// Map uid -> { fieldKey -> newValue }
const pendingEdits = new Map();

function getOriginalValue(item, fieldKey) {
  const f = item.fields.find(x => x.key === fieldKey);
  return f ? f.value : "";
}

function getCurrentValue(item, fieldKey) {
  const ed = pendingEdits.get(item.uid);
  if (ed && Object.prototype.hasOwnProperty.call(ed, fieldKey)) return ed[fieldKey];
  return getOriginalValue(item, fieldKey);
}

function isFieldDirty(item, fieldKey) {
  return getCurrentValue(item, fieldKey) !== getOriginalValue(item, fieldKey);
}

function isItemDirty(item) {
  return item.fields.some(f => isFieldDirty(item, f.key));
}

function countDirtyFields() {
  let n = 0;
  for (const ed of pendingEdits.values()) n += Object.keys(ed).length;
  return n;
}

function setFieldValue(item, fieldKey, val) {
  const orig = getOriginalValue(item, fieldKey);
  if (val === orig) {
    const ed = pendingEdits.get(item.uid);
    if (ed) {
      delete ed[fieldKey];
      if (Object.keys(ed).length === 0) pendingEdits.delete(item.uid);
    }
  } else {
    if (!pendingEdits.has(item.uid)) pendingEdits.set(item.uid, {});
    pendingEdits.get(item.uid)[fieldKey] = val;
  }
  updateToolbarState();
}

function updateToolbarState() {
  const n = countDirtyFields();
  const dirtyItems = pendingEdits.size;
  const saveBtn = document.getElementById("saveBtn");
  const revertBtn = document.getElementById("revertAllBtn");
  const dirtyBtn = document.getElementById("dirtyOnlyBtn");
  saveBtn.disabled = n === 0;
  saveBtn.textContent = n > 0 ? `Save & Export (${n} change${n === 1 ? "" : "s"})` : "Save & Export (Ctrl+S)";
  revertBtn.disabled = n === 0;
  dirtyBtn.textContent = `Modified (${dirtyItems})`;
  dirtyBtn.classList.toggle("active", dirtyOnly);
}

function showBanner(ok, msg) {
  const b = document.getElementById("banner");
  b.className = "banner " + (ok ? "ok" : "err");
  b.textContent = msg;
}

function hideBanner() {
  const b = document.getElementById("banner");
  b.className = "banner";
  b.textContent = "";
}

function renderFilters() {
  const wrap = document.getElementById("categoryFilters");
  wrap.innerHTML = "";
  const counts = { all: allItems.length };
  for (const it of allItems) counts[it.category] = (counts[it.category] || 0) + 1;

  for (const cat of CATEGORIES) {
    const btn = document.createElement("button");
    btn.className = "pill" + (activeCategory === cat.id ? " active" : "");
    btn.textContent = `${cat.label} (${counts[cat.id] || 0})`;
    btn.onclick = () => {
      activeCategory = cat.id;
      activeSubcategory = "all";
      renderFilters();
      renderSubfilters();
      renderList();
    };
    wrap.appendChild(btn);
  }
}

function renderSubfilters() {
  const wrap = document.getElementById("subFilters");
  if (activeCategory !== "journal" && activeCategory !== "dialogues") {
    wrap.style.display = "none";
    wrap.innerHTML = "";
    return;
  }
  const subs = new Map();
  for (const it of allItems) {
    if (it.category === activeCategory && it.subcategory) {
      subs.set(it.subcategory, (subs.get(it.subcategory) || 0) + 1);
    }
  }
  wrap.style.display = "flex";
  wrap.innerHTML = "";

  const allBtn = document.createElement("button");
  allBtn.className = "pill" + (activeSubcategory === "all" ? " active" : "");
  allBtn.textContent = `All ${activeCategory === "journal" ? "Tabs" : "Frames"}`;
  allBtn.onclick = () => { activeSubcategory = "all"; renderSubfilters(); renderList(); };
  wrap.appendChild(allBtn);

  for (const [sub, cnt] of subs.entries()) {
    const btn = document.createElement("button");
    btn.className = "pill" + (activeSubcategory === sub ? " active" : "");
    btn.textContent = `${sub} (${cnt})`;
    btn.onclick = () => { activeSubcategory = sub; renderSubfilters(); renderList(); };
    wrap.appendChild(btn);
  }
}

function matchesFilter(item) {
  if (activeCategory !== "all" && item.category !== activeCategory) return false;
  if (activeSubcategory !== "all" && item.subcategory !== activeSubcategory) return false;
  if (dirtyOnly && !isItemDirty(item)) return false;
  if (searchQuery) {
    const q = searchQuery.toLowerCase();
    const hay = [
      item.title,
      item.badge,
      item.meta,
      item.subcategory,
      ...item.fields.map(f => f.label + " " + getCurrentValue(item, f.key)),
    ].join("\n").toLowerCase();
    if (!hay.includes(q)) return false;
  }
  return true;
}

function autoSize(ta) {
  ta.style.height = "auto";
  ta.style.height = Math.max(54, ta.scrollHeight + 2) + "px";
}

function renderList() {
  const list = document.getElementById("list");
  list.innerHTML = "";
  const visible = allItems.filter(matchesFilter);
  document.getElementById("visibleCount").textContent = `Showing ${visible.length} of ${allItems.length} entries`;

  if (visible.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty";
    empty.textContent = "No entries match your current filter.";
    list.appendChild(empty);
    return;
  }

  const frag = document.createDocumentFragment();
  for (const item of visible) {
    const card = document.createElement("div");
    card.className = "card" + (isItemDirty(item) ? " dirty" : "");

    const head = document.createElement("div");
    head.className = "card-head";
    const titleWrap = document.createElement("div");
    const titleEl = document.createElement("span");
    titleEl.className = "card-title";
    titleEl.textContent = item.title;
    const badgeEl = document.createElement("span");
    badgeEl.className = "badge";
    badgeEl.textContent = item.badge;
    titleWrap.appendChild(titleEl);
    titleWrap.appendChild(badgeEl);

    const metaEl = document.createElement("div");
    metaEl.className = "meta";
    metaEl.textContent = item.meta;

    head.appendChild(titleWrap);
    head.appendChild(metaEl);
    card.appendChild(head);

    for (const f of item.fields) {
      const fWrap = document.createElement("div");
      fWrap.className = "field";

      const fHead = document.createElement("div");
      fHead.className = "field-head";
      const lbl = document.createElement("label");
      lbl.textContent = f.label;
      fHead.appendChild(lbl);

      const revBtn = document.createElement("button");
      revBtn.className = "revert-btn";
      revBtn.textContent = "Revert";
      revBtn.style.display = isFieldDirty(item, f.key) ? "inline-block" : "none";
      fHead.appendChild(revBtn);
      fWrap.appendChild(fHead);

      const input = f.multiline ? document.createElement("textarea") : document.createElement("input");
      if (!f.multiline) input.type = "text";
      input.value = getCurrentValue(item, f.key);
      input.addEventListener("input", () => {
        setFieldValue(item, f.key, input.value);
        if (f.multiline) autoSize(input);
        const fDirty = isFieldDirty(item, f.key);
        revBtn.style.display = fDirty ? "inline-block" : "none";
        card.classList.toggle("dirty", isItemDirty(item));
      });
      revBtn.onclick = () => {
        input.value = getOriginalValue(item, f.key);
        setFieldValue(item, f.key, input.value);
        if (f.multiline) autoSize(input);
        revBtn.style.display = "none";
        card.classList.toggle("dirty", isItemDirty(item));
      };
      fWrap.appendChild(input);
      card.appendChild(fWrap);
      if (f.multiline) requestAnimationFrame(() => autoSize(input));
    }
    frag.appendChild(card);
  }
  list.appendChild(frag);
}

async function loadData() {
  const res = await fetch("/api/data");
  const data = await res.json();
  allItems = data.items || [];
  document.getElementById("projectTitle").textContent = `${data.projectName} Skein — All Player-Facing Text`;
  document.getElementById("projectSub").textContent = `${data.skeinPath} → ${data.exportPath} (${allItems.length} editable entries)`;
  renderFilters();
  renderSubfilters();
  renderList();
  updateToolbarState();
}

async function saveAll() {
  if (countDirtyFields() === 0) return;
  const saveBtn = document.getElementById("saveBtn");
  saveBtn.disabled = true;
  saveBtn.textContent = "Saving & Exporting...";
  hideBanner();

  const payload = {};
  for (const [uid, ed] of pendingEdits.entries()) payload[uid] = ed;

  try {
    const res = await fetch("/api/save", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ edits: payload }),
    });
    const out = await res.json();
    if (!res.ok || !out.ok) {
      showBanner(false, "Save failed: " + (out.error || res.statusText));
      updateToolbarState();
      return;
    }
    pendingEdits.clear();
    await loadData();
    const msg = `Saved ${out.savedCount} field(s) to Skein & exported lgd.game.json. ` +
      (out.validationOutput ? `Validation: ${out.validationOutput}` : "");
    showBanner(out.validationOk, msg);
  } catch (err) {
    showBanner(false, "Save error: " + err.message);
    updateToolbarState();
  }
}

document.getElementById("searchInput").addEventListener("input", (e) => {
  searchQuery = e.target.value.trim();
  renderList();
});

document.getElementById("dirtyOnlyBtn").onclick = () => {
  dirtyOnly = !dirtyOnly;
  updateToolbarState();
  renderList();
};

document.getElementById("revertAllBtn").onclick = () => {
  pendingEdits.clear();
  updateToolbarState();
  renderList();
  hideBanner();
};

document.getElementById("saveBtn").onclick = saveAll;

window.addEventListener("keydown", (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "s") {
    e.preventDefault();
    saveAll();
  }
});

window.addEventListener("beforeunload", (e) => {
  if (countDirtyFields() > 0) {
    e.preventDefault();
    e.returnValue = "";
  }
});

loadData();
</script>
</body>
</html>
"""


class SkeinEditorHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: Any) -> None:
        return  # Keep console clean

    def _send_json(self, obj: dict[str, Any], status: int = 200) -> None:
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        if self.path == "/" or self.path.startswith("/?"):
            body = HTML_PAGE.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/api/data":
            try:
                self._send_json(build_editor_payload())
            except Exception as exc:
                self._send_json({"ok": False, "error": str(exc)}, 500)
        else:
            self.send_error(404)

    def do_POST(self) -> None:
        if self.path != "/api/save":
            self.send_error(404)
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length).decode("utf-8")
            req = json.loads(raw)
            edits = req.get("edits", {})
            if not isinstance(edits, dict):
                self._send_json({"ok": False, "error": "Invalid edits payload"}, 400)
                return
            result = apply_edits_and_export(edits)
            self._send_json(result)
        except Exception as exc:
            self._send_json({"ok": False, "error": str(exc)}, 500)


def main() -> int:
    parser = argparse.ArgumentParser(description="Launch single-page Skein text editor for LGD.")
    parser.add_argument("--port", type=int, default=8765, help="Local port to bind (default: 8765)")
    parser.add_argument("--no-browser", action="store_true", help="Do not auto-open browser tab")
    args = parser.parse_args()

    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), SkeinEditorHandler)
    url = f"http://127.0.0.1:{args.port}/"
    print(f"LGD Skein Single-Page Text Editor running at {url}")
    print("Press Ctrl+C to stop.")
    if not args.no_browser:
        threading.Timer(0.3, lambda: webbrowser.open(url)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
