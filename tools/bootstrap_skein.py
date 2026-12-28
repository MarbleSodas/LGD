#!/usr/bin/env python3
"""Bootstrap LGD's local Skein v10 project folder (`narrative/lgd.skein/`)
and initial compiled `skein.export` v5 file (`resources/narrative/lgd.game.json`)
directly from LGD's live `.tres` resources and player-facing UI strings.

Usage:
    python3 tools/bootstrap_skein.py [--force]

By default, refuses to overwrite an existing `narrative/lgd.skein/` project
so authored edits in Skein are never clobbered accidentally.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import sys
import uuid
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
SKEIN_DIR = REPO_ROOT / "narrative" / "lgd.skein"
EXPORT_PATH = REPO_ROOT / "resources" / "narrative" / "lgd.game.json"

NAMESPACE = uuid.UUID("7f3b5c1a-4b2e-4f88-9c31-6e1a9d4b2f01")
PINNED_CREATED_AT = "2026-12-26T00:00:00.000Z"


def det_id(kind: str, key: str) -> str:
    return str(uuid.uuid5(NAMESPACE, f"{kind}:{key}"))


def unescape_gd_string(raw: str) -> str:
    escapes = {'"': '"', "n": "\n", "t": "\t", "\\": "\\"}
    return re.sub(r'\\(["nt\\])', lambda m: escapes[m.group(1)], raw)


def parse_tres_scalars(path: Path) -> dict[str, Any]:
    """Parse top-level [resource] scalar string fields from a Godot .tres file."""
    text = path.read_text(encoding="utf-8")
    res_idx = text.find("\n[resource]")
    section = text[res_idx:] if res_idx >= 0 else text
    out: dict[str, Any] = {}
    for m in re.finditer(r'^([a-zA-Z0-9_]+)\s*=\s*"((?:\\.|[^"\\])*)"\s*$', section, re.M):
        out[m.group(1)] = unescape_gd_string(m.group(2))
    # Also collect completion_flags if present
    cf = re.search(r"completion_flags\s*=\s*Array\[String\]\(\[(.*?)\]\)", section, re.S)
    if cf:
        out["completion_flags"] = [
            unescape_gd_string(m.group(1))
            for m in re.finditer(r'"((?:\\.|[^"\\])*)"', cf.group(1))
        ]
    return out


def parse_dialogue_tres(path: Path) -> dict[str, Any]:
    """Parse a DialogueResource .tres file including ordered DialogueEntry sub-resources."""
    text = path.read_text(encoding="utf-8")
    ext_paths: dict[str, str] = {}
    for m in re.finditer(r'\[ext_resource[^\]]*path="([^"]+)"[^\]]*id="([^"]+)"', text):
        ext_paths[m.group(2)] = m.group(1)

    sub_blocks: dict[str, dict[str, Any]] = {}
    parts = re.split(r"(?m)^\[sub_resource\s+", text)
    for part in parts[1:]:
        header_end = part.find("]")
        header = part[:header_end]
        body = part[header_end + 1 :]
        next_sec = re.search(r"(?m)^\[", body)
        if next_sec:
            body = body[: next_sec.start()]
        id_m = re.search(r'id="([^"]+)"', header)
        if not id_m:
            continue
        sub_id = id_m.group(1)
        fields: dict[str, Any] = {}
        for fm in re.finditer(r'^([a-zA-Z0-9_]+)\s*=\s*"((?:\\.|[^"\\])*)"\s*$', body, re.M):
            fields[fm.group(1)] = unescape_gd_string(fm.group(2))
        po = re.search(r'^portrait_override\s*=\s*ExtResource\("([^"]+)"\)', body, re.M)
        if po and po.group(1) in ext_paths:
            fields["portrait_override_path"] = ext_paths[po.group(1)]
        sub_blocks[sub_id] = fields

    res_idx = text.find("\n[resource]")
    res_body = text[res_idx:] if res_idx >= 0 else text
    meta: dict[str, Any] = {}
    for fm in re.finditer(r'^([a-zA-Z0-9_]+)\s*=\s*"((?:\\.|[^"\\])*)"\s*$', res_body, re.M):
        meta[fm.group(1)] = unescape_gd_string(fm.group(2))
    p_m = re.search(r'^portrait\s*=\s*ExtResource\("([^"]+)"\)', res_body, re.M)
    if p_m and p_m.group(1) in ext_paths:
        meta["portrait_path"] = ext_paths[p_m.group(1)]

    entries: list[dict[str, Any]] = []
    ent_m = re.search(r"entries\s*=\s*Array\[[^\]]+\]\(\[(.*?)\]\)", res_body, re.S)
    if ent_m:
        for sr in re.finditer(r'SubResource\("([^"]+)"\)', ent_m.group(1)):
            if sr.group(1) in sub_blocks:
                entries.append(sub_blocks[sr.group(1)])

    return {
        "file": path.name,
        "dialogue_id": meta.get("dialogue_id", path.stem),
        "speaker_name": meta.get("speaker_name", ""),
        "portrait_path": meta.get("portrait_path", ""),
        "entries": entries,
    }


def discover_story_flags() -> list[str]:
    flags: set[str] = {
        "glider_intro_gift_given",
        "herbarium_unlocked",
        "helpers_unlocked",
        "bucee_arrived",
        "dads_notes_unlocked",
    }
    for pattern in ("scripts/**/*.gd", "scenes/**/*.gd", "ui/**/*.gd"):
        for fp in glob.glob(str(REPO_ROOT / pattern), recursive=True):
            txt = Path(fp).read_text(encoding="utf-8", errors="ignore")
            for m in re.finditer(r'(?:set_flag|get_flag|has_flag)\(\s*"([^"]+)"', txt):
                val = m.group(1)
                if not val.startswith("--") and not val.isupper():
                    flags.add(val)
    for qp in sorted((REPO_ROOT / "resources" / "quests").glob("*.tres")):
        q = parse_tres_scalars(qp)
        for fl in q.get("completion_flags", []):
            flags.add(fl)
    return sorted(flags)


# Canonical player-facing UI strings & dynamic fragments (key -> (text, context))
UI_STRINGS: dict[str, tuple[str, str]] = {
    # Start Menu
    "UI_START_TITLE": ("LGD", "Start menu main title"),
    "UI_START_SUBTITLE": ("A Cozy Meadow & Automation Tale", "Start menu subtitle"),
    "UI_START_PLAY": ("Play", "Start menu Play button"),
    "UI_START_SETTINGS": ("Settings", "Start menu Settings button"),
    "UI_START_QUIT": ("Quit", "Start menu Quit button"),
    "UI_START_SELECT_WORLD": ("SELECT WORLD", "World list panel header"),
    "UI_START_NEW_WORLD": ("NEW WORLD", "World list New World button"),
    "UI_START_ENTER_WORLD_NAME": ("Enter World Name:", "New world dialog prompt"),
    "UI_START_WORLD_PLACEHOLDER": ("New World", "New world name input placeholder"),
    "UI_START_CREATE": ("Create", "New world dialog Create button"),
    "UI_START_DELETE_CONFIRM": ("Delete '%s'?\nThis cannot be undone.", "Delete world confirmation prompt"),
    "UI_START_DELETE": ("Delete", "Delete world confirmation Delete button"),
    "UI_START_CANCEL": ("Cancel", "Dialog Cancel button"),
    # Controls Hint Fragments (composed dynamically with live keybinds)
    "UI_HINT_MOVE": ("WASD: Move", "Start menu controls hint: movement"),
    "UI_HINT_INVENTORY": ("Inventory", "Controls hint label for inventory key"),
    "UI_HINT_INTERACT": ("Interact", "Controls hint label for interact key"),
    "UI_HINT_DISMANTLE": ("Dismantle", "Controls hint label for dismantle key"),
    "UI_HINT_BUILD": ("Build", "Controls hint label for build menu key"),
    # Pause Menu
    "UI_PAUSE_TITLE": ("PAUSED", "Pause menu header"),
    "UI_PAUSE_RESUME": ("Resume", "Pause menu Resume button"),
    "UI_PAUSE_SETTINGS": ("Settings", "Pause menu Settings button"),
    "UI_PAUSE_RETURN_MENU": ("Return to Menu", "Pause menu Return to Menu button"),
    "UI_PAUSE_QUIT": ("Quit Game", "Pause menu Quit Game button"),
    # Settings Panel
    "UI_SETTINGS_TITLE": ("SETTINGS", "Settings panel header"),
    "UI_SETTINGS_AUDIO": ("Audio", "Settings Audio tab"),
    "UI_SETTINGS_DISPLAY": ("Display", "Settings Display tab"),
    "UI_SETTINGS_CONTROLS": ("Controls", "Settings Controls tab"),
    "UI_SETTINGS_WINDOW_MODE": ("Window Mode", "Settings Window Mode label"),
    "UI_SETTINGS_VSYNC": ("V-Sync", "Settings V-Sync label"),
    "UI_SETTINGS_ON": ("On", "Settings toggle On label"),
    "UI_SETTINGS_OFF": ("Off", "Settings toggle Off label"),
    "UI_SETTINGS_TEXT_SPEED": ("Dialogue Text Speed", "Settings dialogue text speed label"),
    "UI_SETTINGS_REBIND_HINT": ("Click a key to rebind. Press Esc to cancel.", "Settings key rebinding instruction"),
    "UI_SETTINGS_RESET": ("Reset Defaults", "Settings Reset Defaults button"),
    "UI_SETTINGS_DONE": ("Done", "Settings Done button"),
    # Gameplay Panels & HUD
    "UI_BUILD_TITLE": ("BUILD", "Build menu header"),
    "UI_BUILD_SEARCH": ("Search...", "Build menu search placeholder"),
    "UI_INVENTORY_TITLE": ("INVENTORY", "Inventory panel header"),
    "UI_CONTAINER_TITLE": ("CONTAINER", "Storage container panel header"),
    "UI_PROCESSOR_TITLE": ("PROCESSOR", "Processor menu header"),
    "UI_PROCESSOR_RECIPES": ("Recipes", "Processor recipes section header"),
    "UI_COMMON_SORT": ("Sort", "Inventory/container Sort button"),
    "UI_COMMON_CLOSE": ("Close", "Generic panel Close button"),
    "UI_COMMON_COMPLETE": ("Complete", "Quest deposit Complete button"),
    "UI_COMMON_DEPOSIT": ("Deposit", "Quest requirement row Deposit button"),
    "UI_COMMON_GOT_IT": ("Got it!", "Tutorial tip acknowledgement button"),
    "UI_COMMON_HINT": ("Hint", "Default tutorial tip header"),
    # Cottage Calendar & Taskboard
    "UI_CALENDAR_TITLE": ("Cottage Calendar", "Cottage calendar panel header"),
    "UI_CALENDAR_SEASON": ("Meadow Season — Day 1", "Cottage calendar season banner"),
    "UI_CALENDAR_GLIDER_SCHEDULE": ("Glider's Schedule", "Cottage calendar Glider schedule header"),
    "UI_CALENDAR_GLIDER_PREFIX": ("Glider right now: ", "Prefix before Glider's current schedule phase"),
    "UI_TASKBOARD_TITLE": ("Cottage Taskboard", "Cottage taskboard panel header"),
    "UI_TASKBOARD_EMPTY": ("No quests posted yet. Explore the meadow!", "Cottage taskboard empty state"),
    # Rat Manager
    "UI_RAT_TITLE": ("RAT MANAGER", "Rat manager panel header"),
    "UI_RAT_PRIORITY_HELP": (
        "Badge # = deposit priority (1 first)\nUnassign & re-add an output to reorder",
        "Rat manager priority instructions",
    ),
    "UI_RAT_CONTROLS_HELP": (
        "L-Click: Manage | R-Click: Output\nCtrl+Drag: Bulk | Range: %d tiles",
        "Rat manager controls help text",
    ),
    # NPC & Glider Dynamic Prompts
    "UI_NPC_ACTION_PROMPT": ("What would you like to do?", "NPC action menu default prompt"),
    "UI_NPC_QUEST_ACTION": ("Quest", "NPC action menu Quest button"),
    "UI_QUEST_REQS_NOT_MET": ("Requirements are not met yet.", "Quest submission blocked notice"),
    "UI_GLIDER_SCHED_HOME": ("Home Meadow", "Glider schedule label when no cottage is built"),
    "UI_GLIDER_SCHED_MORNING": ("Morning — Cottage Yard", "Glider morning schedule label"),
    "UI_GLIDER_SCHED_AFTERNOON": ("Afternoon — Meadow Forage", "Glider afternoon schedule label"),
    "UI_GLIDER_SCHED_EVENING": ("Evening — Indoors at Cottage", "Glider evening schedule label"),
}


def make_prop(tmpl_key: str, tech_name: str, label: str, ptype: str, order: int, default: Any = "", translatable: bool = False) -> dict[str, Any]:
    return {
        "id": det_id("prop", f"{tmpl_key}.{tech_name}"),
        "name": label,
        "technicalName": tech_name,
        "type": ptype,
        "defaultValue": default,
        "mutable": False,
        "translatable": translatable,
        "order": order,
    }


def build_project_and_export() -> tuple[dict[str, Any], dict[str, dict[str, Any]], dict[str, Any]]:
    # 1. Templates
    template_specs = [
        ("Character", "Character", [
            make_prop("Character", "speaker_label", "Speaker Label", "text", 0, "", True),
            make_prop("Character", "portrait_res", "Portrait Resource", "text", 1, "", False),
        ]),
        ("Quest", "Quest", [
            make_prop("Quest", "quest_id", "Quest ID", "text", 0, "", False),
            make_prop("Quest", "title", "Title", "text", 1, "", True),
            make_prop("Quest", "description", "Description", "longText", 2, "", True),
        ]),
        ("Item", "Item", [
            make_prop("Item", "item_id", "Item ID", "text", 0, "", False),
            make_prop("Item", "display_name", "Display Name", "text", 1, "", True),
            make_prop("Item", "description", "Description", "longText", 2, "", True),
        ]),
        ("Buildable", "Buildable", [
            make_prop("Buildable", "buildable_id", "Buildable ID", "text", 0, "", False),
            make_prop("Buildable", "display_name", "Display Name", "text", 1, "", True),
            make_prop("Buildable", "description", "Description", "longText", 2, "", True),
        ]),
        ("UIString", "UI String", [
            make_prop("UIString", "key", "Key", "text", 0, "", False),
            make_prop("UIString", "text", "Text", "longText", 1, "", True),
            make_prop("UIString", "context", "Context", "text", 2, "", False),
        ]),
        ("Tip", "Tip", [
            make_prop("Tip", "tip_id", "Tip ID", "text", 0, "", False),
            make_prop("Tip", "title", "Title", "text", 1, "", True),
            make_prop("Tip", "body", "Body", "longText", 2, "", True),
        ]),
    ]

    proj_templates: dict[str, Any] = {}
    exp_templates: dict[str, Any] = {}
    prop_id_map: dict[tuple[str, str], str] = {}
    tmpl_id_map: dict[str, str] = {}

    for t_idx, (t_tech, t_name, props) in enumerate(template_specs):
        tid = det_id("template", t_tech)
        tmpl_id_map[t_tech] = tid
        p_proj_map: dict[str, Any] = {}
        p_exp_map: dict[str, Any] = {}
        for p in props:
            p_proj_map[p["id"]] = p
            prop_id_map[(t_tech, p["technicalName"])] = p["id"]
            p_exp_map[p["technicalName"]] = {
                "type": "text",
                "default": p["defaultValue"],
            }
        proj_templates[tid] = {
            "id": tid,
            "name": t_name,
            "technicalName": t_tech,
            "order": t_idx,
            "properties": p_proj_map,
        }
        exp_templates[t_tech] = {
            "id": tid,
            "name": t_name,
            "properties": p_exp_map,
        }

    # 2. Entities
    proj_entities: dict[str, Any] = {}
    exp_entities: dict[str, Any] = {}
    entity_id_by_tech: dict[str, str] = {}
    ent_order = 0

    def add_entity(t_tech: str, tech_name: str, display_name: str, values: dict[str, Any]) -> str:
        nonlocal ent_order
        eid = det_id("entity", tech_name)
        entity_id_by_tech[tech_name] = eid
        proj_vals = {prop_id_map[(t_tech, k)]: v for k, v in values.items()}
        # Ensure all template properties exist in export values with defaults
        full_exp_vals: dict[str, Any] = {}
        for pk, pdef in exp_templates[t_tech]["properties"].items():
            full_exp_vals[pk] = values.get(pk, pdef["default"])
        proj_entities[eid] = {
            "id": eid,
            "name": display_name,
            "technicalName": tech_name,
            "templateId": tmpl_id_map[t_tech],
            "order": ent_order,
            "values": proj_vals,
        }
        exp_entities[tech_name] = {
            "id": eid,
            "name": display_name,
            "template": t_tech,
            "values": full_exp_vals,
        }
        ent_order += 1
        return eid

    # Characters
    add_entity("Character", "Glider", "Glider", {
        "speaker_label": "Glider",
        "portrait_res": "res://resources/ui/glider_portrait.tres",
    })
    add_entity("Character", "GliderUnknown", "??? (Glider)", {
        "speaker_label": "???",
        "portrait_res": "res://resources/ui/glider_portrait.tres",
    })
    add_entity("Character", "Hana", "Hana", {
        "speaker_label": "Hana",
        "portrait_res": "res://resources/ui/player_portrait.tres",
    })
    add_entity("Character", "HanaUnknown", "??? (Hana)", {
        "speaker_label": "???",
        "portrait_res": "res://resources/ui/player_portrait.tres",
    })

    # Quests (inventory-driven)
    for qp in sorted((REPO_ROOT / "resources" / "quests").glob("*.tres")):
        q = parse_tres_scalars(qp)
        qid = q.get("id", qp.stem)
        tech = f"Quest_{qid}"
        add_entity("Quest", tech, q.get("title", qid), {
            "quest_id": qid,
            "title": q.get("title", ""),
            "description": q.get("description", ""),
        })

    # Items (inventory-driven)
    for ip in sorted((REPO_ROOT / "resources" / "items").glob("*.tres")):
        it = parse_tres_scalars(ip)
        iid = it.get("id", ip.stem)
        add_entity("Item", f"Item_{iid}", it.get("display_name", iid), {
            "item_id": iid,
            "display_name": it.get("display_name", ""),
            "description": it.get("description", ""),
        })

    # Buildables (inventory-driven)
    for bp in sorted((REPO_ROOT / "resources" / "buildables").glob("*.tres")):
        b = parse_tres_scalars(bp)
        bid = b.get("id", bp.stem)
        add_entity("Buildable", f"Buildable_{bid}", b.get("display_name", bid), {
            "buildable_id": bid,
            "display_name": b.get("display_name", ""),
            "description": b.get("description", ""),
        })

    # Tips (inventory-driven from TipIcon instances in ui/ and scenes/)
    seen_tips: dict[str, str] = {}
    for pattern in ("ui/**/*.tscn", "scenes/**/*.tscn"):
        for fp in sorted(glob.glob(str(REPO_ROOT / pattern), recursive=True)):
            txt = Path(fp).read_text(encoding="utf-8", errors="ignore")
            for m in re.finditer(r'tip_id\s*=\s*"([^"]+)"\s*\n\s*tip_text\s*=\s*"((?:\\.|[^"\\])*)"', txt):
                tid_val = m.group(1)
                tbody = unescape_gd_string(m.group(2))
                if tid_val and tid_val not in seen_tips:
                    seen_tips[tid_val] = tbody
    for tid_val in sorted(seen_tips.keys()):
        add_entity("Tip", f"Tip_{tid_val}", f"Tip: {tid_val}", {
            "tip_id": tid_val,
            "title": "Hint",
            "body": seen_tips[tid_val],
        })

    # UI Strings
    for key in sorted(UI_STRINGS.keys()):
        txt, ctx = UI_STRINGS[key]
        add_entity("UIString", key, key, {
            "key": key,
            "text": txt,
            "context": ctx,
        })

    # 3. State (Flags.* + Command.*)
    flags = discover_story_flags()
    proj_vars: dict[str, Any] = {}
    exp_vars: dict[str, Any] = {}
    v_order = 0
    for fl in flags:
        vid = det_id("var", f"Flags.{fl}")
        proj_vars[vid] = {
            "id": vid,
            "name": fl,
            "technicalName": fl,
            "namespace": "Flags",
            "type": "boolean",
            "defaultValue": False,
            "mutable": True,
            "order": v_order,
        }
        exp_vars[f"Flags.{fl}"] = {"type": "boolean", "default": False}
        v_order += 1

    for cmd in ("StartQuest", "CompleteQuest"):
        vid = det_id("var", f"Command.{cmd}")
        proj_vars[vid] = {
            "id": vid,
            "name": cmd,
            "technicalName": cmd,
            "namespace": "Command",
            "type": "text",
            "defaultValue": "",
            "mutable": True,
            "order": v_order,
        }
        exp_vars[f"Command.{cmd}"] = {"type": "text", "default": ""}
        v_order += 1

    phase_specs = [("Dawn", 120), ("Day", 660), ("Dusk", 120), ("Night", 540)]
    phase_names = [p for p, _ in phase_specs]
    proj_phases = {
        det_id("phase", p): {
            "id": det_id("phase", p),
            "label": p,
            "technicalName": p,
            "minutes": mins,
            "order": i,
        }
        for i, (p, mins) in enumerate(phase_specs)
    }
    day_phase_id = det_id("phase", "Day")

    # 4. Flows (inventory-driven from resources/dialogues/*.tres)
    flow_files: dict[str, dict[str, Any]] = {}
    exp_flows: dict[str, Any] = {}
    seen_dialogue_ids: set[str] = set()

    def resolve_speaker_tech(dlg: dict[str, Any], entry: dict[str, Any]) -> str:
        spk = entry.get("speaker_override") or dlg.get("speaker_name") or ""
        portrait = entry.get("portrait_override_path") or dlg.get("portrait_path") or ""
        is_hana = "player_portrait" in portrait
        if spk == "???":
            return "HanaUnknown" if is_hana else "GliderUnknown"
        if spk == "Glider":
            return "Glider"
        if spk == "Hana" or is_hana:
            return "Hana"
        return "Glider"

    for f_idx, dp in enumerate(sorted((REPO_ROOT / "resources" / "dialogues").glob("*.tres")), start=1):
        dlg = parse_dialogue_tres(dp)
        did = dlg["dialogue_id"]
        if did in seen_dialogue_ids:
            raise ValueError(f"Duplicate dialogue_id '{did}' in {dp}")
        seen_dialogue_ids.add(did)

        fid = det_id("flow", did)
        prefix = re.sub(r"[^A-Z0-9]+", "_", did.upper()).strip("_")

        proj_nodes: dict[str, Any] = {}
        proj_edges: dict[str, Any] = {}
        exp_nodes: dict[str, Any] = {}
        node_ids: list[str] = []

        for idx, entry in enumerate(dlg["entries"]):
            nid = det_id("node", f"{did}:{idx}")
            node_ids.append(nid)
            spk_tech = resolve_speaker_tech(dlg, entry)
            spk_eid = entity_id_by_tech[spk_tech]
            line_id = f"{prefix}_{idx + 1:02d}"
            text_val = entry.get("text", "")

            proj_nodes[nid] = {
                "id": nid,
                "type": "dialogue",
                "position": {"x": 120, "y": 80 + idx * 180},
                "data": {
                    "speakerId": spk_eid,
                    "text": text_val,
                    "lineId": line_id,
                },
            }
            exp_nodes[nid] = {
                "id": nid,
                "type": "dialogue",
                "speaker": spk_tech,
                "text": text_val,
                "line": line_id,
                "next": [],
            }

        for idx in range(len(node_ids) - 1):
            src = node_ids[idx]
            dst = node_ids[idx + 1]
            eid = det_id("edge", f"{did}:{idx}->{idx + 1}")
            proj_edges[eid] = {
                "id": eid,
                "source": src,
                "target": dst,
                "sourceHandle": None,
                "targetHandle": None,
                "order": 0,
            }
            exp_nodes[src]["next"].append(dst)

        flow_slug = f"{did}.{fid[:6]}.json"
        flow_files[flow_slug] = {
            "format": "skein.flow",
            "id": fid,
            "name": did,
            "linePrefix": prefix,
            "order": f_idx,
            "nodes": proj_nodes,
            "edges": proj_edges,
            "frames": {},
            "comments": {},
            "tests": {},
        }
        exp_flows[fid] = {
            "id": fid,
            "name": did,
            "start": [node_ids[0]] if node_ids else [],
            "nodes": exp_nodes,
        }

    # 4b. Master Overview Flow (`lgd_arc_overview`) connecting all 16 flows with Frames, Hubs, Calls & Flag Instructions
    flow_id_by_name = {f["name"]: fid for fid, f in exp_flows.items()}
    overview_fid = det_id("flow", "lgd_arc_overview")
    ov_proj_nodes: dict[str, Any] = {}
    ov_proj_edges: dict[str, Any] = {}
    ov_proj_frames: dict[str, Any] = {}
    ov_exp_nodes: dict[str, Any] = {}

    def ov_frame(key: str, label: str, color: str, x: int, y: int, w: int, h: int) -> None:
        fr_id = det_id("ov_frame", key)
        ov_proj_frames[fr_id] = {
            "id": fr_id,
            "label": label,
            "color": color,
            "position": {"x": x, "y": y},
            "width": w,
            "height": h,
        }

    def ov_call(key: str, target_flow_name: str, x: int, y: int) -> str:
        nid = det_id("ov_node", key)
        target_fid = flow_id_by_name.get(target_flow_name)
        ov_proj_nodes[nid] = {
            "id": nid,
            "type": "call",
            "position": {"x": x, "y": y},
            "data": {"flowId": target_fid},
        }
        ov_exp_nodes[nid] = {
            "id": nid,
            "type": "call",
            "flow": target_fid,
            "next": [],
        }
        return nid

    def ov_hub(key: str, label: str, x: int, y: int) -> str:
        nid = det_id("ov_node", key)
        ov_proj_nodes[nid] = {
            "id": nid,
            "type": "hub",
            "position": {"x": x, "y": y},
            "data": {"label": label},
        }
        ov_exp_nodes[nid] = {
            "id": nid,
            "type": "hub",
            "label": label,
            "next": [],
        }
        return nid

    def ov_instr(key: str, flags_to_set: list[str], x: int, y: int) -> str:
        nid = det_id("ov_node", key)
        script_lines = [f"Flags.{fl} = true" for fl in flags_to_set]
        script_src = "\n".join(script_lines)
        stmts = [
            {"set": {"get": "var", "var": f"Flags.{fl}"}, "op": "=", "value": {"lit": True}}
            for fl in flags_to_set
        ]
        ov_proj_nodes[nid] = {
            "id": nid,
            "type": "instruction",
            "position": {"x": x, "y": y},
            "data": {"script": script_src},
        }
        ov_exp_nodes[nid] = {
            "id": nid,
            "type": "instruction",
            "instruction": {"do": stmts, "source": script_src},
            "next": [],
        }
        return nid

    def ov_edge(src: str, dst: str, order: int = 0, choice_text: str | None = None) -> None:
        eid = det_id("ov_edge", f"{src}->{dst}:{order}")
        edge_obj: dict[str, Any] = {
            "id": eid,
            "source": src,
            "target": dst,
            "sourceHandle": None,
            "targetHandle": None,
            "order": order,
        }
        if choice_text:
            edge_obj["choiceText"] = choice_text
        ov_proj_edges[eid] = edge_obj
        ov_exp_nodes[src]["next"].append(dst)
        if choice_text:
            choices_list = ov_exp_nodes[src].setdefault("choices", [])
            while len(choices_list) < len(ov_exp_nodes[src]["next"]) - 1:
                choices_list.append(None)
            choices_list.append({"id": eid, "text": choice_text})

    # Act 0: Awakening & Reveal
    ov_frame("act0", "Act 0: Awakening & Glider Reveal", "#6366f1", 20, 20, 380, 620)
    n_intro = ov_call("intro", "intro_awakening", 60, 80)
    n_reveal = ov_call("reveal", "glider_reveal", 60, 260)
    n_gift = ov_instr("gift_flag", ["glider_intro_gift_given"], 60, 440)
    ov_edge(n_intro, n_reveal)
    ov_edge(n_reveal, n_gift)

    # Quest Arcs Q1-Q4 laid out in clean columns
    quest_arcs = [
        ("q1", "Q1: Getting Started", "#10b981", 440, "glider_q1_start", "glider_q1_wait", "glider_q1_complete", ["herbarium_unlocked"], "Turn in 10 Dandelion Tufts"),
        ("q2", "Q2: Shrooms & Helper Mouse Huts", "#f59e0b", 880, "glider_q2_start", "glider_q2_wait", "glider_q2_complete", ["helpers_unlocked"], "Complete Shrooms & Helpers"),
        ("q3", "Q3: Trees & Acorns", "#84cc16", 1320, "glider_q3_start", "glider_q3_wait", "glider_q3_complete", [], "Complete Trees & Acorns"),
        ("q4", "Q4: The Processor", "#ec4899", 1760, "glider_q4_start", "glider_q4_wait", "glider_q4_complete", ["bucee_arrived", "dads_notes_unlocked"], "Complete The Processor"),
    ]
    prev_tail = n_gift
    for qkey, qlabel, qcolor, qx, f_start, f_wait, f_comp, qflags, turn_in_txt in quest_arcs:
        ov_frame(qkey, qlabel, qcolor, qx, 20, 400, 820)
        n_s = ov_call(f"{qkey}_start", f_start, qx + 40, 80)
        n_h = ov_hub(f"{qkey}_hub", f"{qkey.upper()} Active", qx + 40, 250)
        n_w = ov_call(f"{qkey}_wait", f_wait, qx + 200, 410)
        n_c = ov_call(f"{qkey}_complete", f_comp, qx + 40, 560)
        ov_edge(prev_tail, n_s)
        ov_edge(n_s, n_h)
        ov_edge(n_h, n_w, order=0, choice_text="Check in with Glider (Wait)")
        ov_edge(n_h, n_c, order=1, choice_text=turn_in_txt)
        ov_edge(n_w, n_c)
        if qflags:
            n_f = ov_instr(f"{qkey}_flags", qflags, qx + 40, 710)
            ov_edge(n_c, n_f)
            prev_tail = n_f
        else:
            prev_tail = n_c

    # Post-Arc / Repeat Interactions
    ov_frame("post", "Post-Arc & Repeat Interactions", "#0ea5e9", 2200, 20, 400, 520)
    n_post_hub = ov_hub("post_hub", "Post-Arc Glider Talk", 2240, 80)
    n_greet = ov_call("greeting", "glider_greeting", 2240, 260)
    n_busy = ov_call("busy", "glider_busy", 2420, 260)
    ov_edge(prev_tail, n_post_hub)
    ov_edge(n_post_hub, n_greet, order=0, choice_text="Repeat Greeting")
    ov_edge(n_post_hub, n_busy, order=1, choice_text="No Active Quests (Busy)")

    ov_slug = f"lgd_arc_overview.{overview_fid[:6]}.json"
    flow_files[ov_slug] = {
        "format": "skein.flow",
        "id": overview_fid,
        "name": "lgd_arc_overview",
        "linePrefix": "ARC",
        "order": 0,
        "nodes": ov_proj_nodes,
        "edges": ov_proj_edges,
        "frames": ov_proj_frames,
        "comments": {},
        "tests": {},
    }
    exp_flows[overview_fid] = {
        "id": overview_fid,
        "name": "lgd_arc_overview",
        "start": [n_intro],
        "nodes": ov_exp_nodes,
    }

    project_id = det_id("project", "LGD")
    project_json = {
        "format": "skein.project",
        "schemaVersion": 10,
        "meta": {
            "id": project_id,
            "name": "LGD",
            "description": "Single source of truth for all player-facing text in LGD.",
            "createdAt": PINNED_CREATED_AT,
        },
        "templates": proj_templates,
        "entities": proj_entities,
        "tags": {},
        "folders": {},
        "media": {},
        "state": {
            "variables": proj_vars,
            "relationships": {},
            "time": {
                "enabled": False,
                "phases": proj_phases,
                "startDay": 1,
                "startPhaseId": day_phase_id,
                "startMinute": 0,
                "dayStart": 300,
                "activities": {},
            },
            "rules": {},
        },
        "scenarios": {},
        "languages": {"source": "en", "targets": []},
    }

    export_json = {
        "format": "skein.export",
        "version": 5,
        "project": {"id": project_id, "name": "LGD"},
        "templates": dict(sorted(exp_templates.items())),
        "entities": dict(sorted(exp_entities.items())),
        "state": {
            "variables": dict(sorted(exp_vars.items())),
            "relationships": {},
            "time": {
                "phases": phase_names,
                "labels": phase_names,
                "minutes": [120, 660, 120, 540],
                "dayStart": 300,
                "start": {"day": 1, "phase": "Day", "minute": 0},
            },
            "rules": [],
        },
        "flows": dict(sorted(exp_flows.items())),
    }

    return project_json, flow_files, export_json


def main() -> int:
    parser = argparse.ArgumentParser(description="Bootstrap LGD Skein v10 project and v5 export.")
    parser.add_argument("--force", action="store_true", help="Overwrite existing narrative/lgd.skein/ and lgd.game.json.")
    args = parser.parse_args()

    if SKEIN_DIR.exists() and not args.force:
        print(f"Refusing to overwrite existing Skein project at {SKEIN_DIR}. Pass --force to regenerate.", file=sys.stderr)
        return 1

    project_json, flow_files, export_json = build_project_and_export()

    flows_dir = SKEIN_DIR / "flows"
    flows_dir.mkdir(parents=True, exist_ok=True)
    (SKEIN_DIR / "media").mkdir(exist_ok=True)
    (SKEIN_DIR / "translations").mkdir(exist_ok=True)

    # Clear old flow files only when regenerating with --force
    for old_flow in flows_dir.glob("*.json"):
        old_flow.unlink()

    (SKEIN_DIR / "project.json").write_text(
        json.dumps(project_json, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    for fname, fdata in sorted(flow_files.items()):
        (flows_dir / fname).write_text(
            json.dumps(fdata, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )

    EXPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    EXPORT_PATH.write_text(
        json.dumps(export_json, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    print(
        f"Bootstrapped Skein project at {SKEIN_DIR.relative_to(REPO_ROOT)} "
        f"({len(flow_files)} flows, {len(export_json['entities'])} entities, "
        f"{len(export_json['state']['variables'])} variables) -> {EXPORT_PATH.relative_to(REPO_ROOT)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
