#!/usr/bin/env python3
"""Validate LGD's Skein v10 project folder (`narrative/lgd.skein/`),
compiled export (`resources/narrative/lgd.game.json`), and ID parity against
LGD's `.tres` resources.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SKEIN_DIR = REPO_ROOT / "narrative" / "lgd.skein"
EXPORT_PATH = REPO_ROOT / "resources" / "narrative" / "lgd.game.json"


def _extract_id(path: Path, field: str) -> str:
    txt = path.read_text(encoding="utf-8")
    res_idx = txt.find("\n[resource]")
    sec = txt[res_idx:] if res_idx >= 0 else txt
    m = re.search(rf'^{field}\s*=\s*"([^"]+)"', sec, re.M)
    return m.group(1) if m else path.stem


def main() -> int:
    errors: list[str] = []

    proj_path = SKEIN_DIR / "project.json"
    if not proj_path.exists():
        errors.append(f"Missing {proj_path}")
        proj = {}
    else:
        proj = json.loads(proj_path.read_text(encoding="utf-8"))
        if proj.get("format") != "skein.project":
            errors.append(f"project.json format != 'skein.project' (got {proj.get('format')!r})")
        if proj.get("schemaVersion") != 10:
            errors.append(f"project.json schemaVersion != 10 (got {proj.get('schemaVersion')!r})")
        meta = proj.get("meta", {})
        for req in ("id", "name", "createdAt"):
            if not meta.get(req):
                errors.append(f"project.json meta missing '{req}'")

    flows_dir = SKEIN_DIR / "flows"
    flow_files = sorted(flows_dir.glob("*.json")) if flows_dir.exists() else []
    if not flow_files:
        errors.append(f"No flow JSON files in {flows_dir}")
    elif len(flow_files) != 1 or not flow_files[0].name.startswith("lgd-master-script."):
        errors.append(
            f"Expected single master flow 'lgd-master-script.<id>.json' in {flows_dir}, "
            f"found {[fp.name for fp in flow_files]}"
        )

    master_sections_seen: set[str] = set()
    master_frame_count = 0
    for fp in flow_files:
        fl = json.loads(fp.read_text(encoding="utf-8"))
        if fl.get("format") != "skein.flow":
            errors.append(f"{fp.name}: format != 'skein.flow'")
        if not fl.get("id") or not fl.get("name"):
            errors.append(f"{fp.name}: missing id or name")
        frames = fl.get("frames", {})
        master_frame_count = len(frames)
        if not isinstance(frames, dict) or master_frame_count < 8:
            errors.append(f"{fp.name}: expected at least 8 color-coded frames, found {master_frame_count}")
        else:
            # Verify frame schema fields & zero frame overlap
            frame_rects: list[tuple[str, float, float, float, float]] = []
            for fid, fr in frames.items():
                if not fr.get("color") or not fr.get("label"):
                    errors.append(f"{fp.name}: frame {fid} missing 'color' or 'label'")
                pos = fr.get("position", {})
                x1, y1 = float(pos.get("x", 0)), float(pos.get("y", 0))
                w, h = float(fr.get("width", 0)), float(fr.get("height", 0))
                if w <= 0 or h <= 0:
                    errors.append(f"{fp.name}: frame {fid} has non-positive size ({w}x{h})")
                x2, y2 = x1 + w, y1 + h
                for oname, ox1, oy1, ox2, oy2 in frame_rects:
                    if x1 < ox2 and x2 > ox1 and y1 < oy2 and y2 > oy1:
                        errors.append(f"{fp.name}: frame '{fr.get('label')}' overlaps frame '{oname}'")
                frame_rects.append((fr.get("label", fid), x1, y1, x2, y2))

        for nid, node in fl.get("nodes", {}).items():
            for req in ("id", "type", "position"):
                if req not in node:
                    errors.append(f"{fp.name}: node {nid} missing '{req}'")
            sec_id = node.get("data", {}).get("sectionId")
            if sec_id:
                if sec_id in master_sections_seen:
                    errors.append(f"{fp.name}: duplicate sectionId '{sec_id}' on node {nid}")
                master_sections_seen.add(sec_id)

        for eid, edge in fl.get("edges", {}).items():
            nodes_dict = fl.get("nodes", {})
            if edge.get("source") not in nodes_dict:
                errors.append(f"{fp.name}: edge {eid} references missing source node {edge.get('source')}")
            if edge.get("target") not in nodes_dict:
                errors.append(f"{fp.name}: edge {eid} references missing target node {edge.get('target')}")

    if not EXPORT_PATH.exists():
        errors.append(f"Missing export {EXPORT_PATH}")
        exp = {}
    else:
        exp = json.loads(EXPORT_PATH.read_text(encoding="utf-8"))
        if exp.get("format") != "skein.export":
            errors.append(f"lgd.game.json format != 'skein.export'")
        ver = exp.get("version", 0)
        if not isinstance(ver, int) or ver < 1 or ver > 5:
            errors.append(f"lgd.game.json unsupported version {ver!r}")
        for req in ("project", "templates", "entities", "state", "flows"):
            if not isinstance(exp.get(req), dict):
                errors.append(f"lgd.game.json missing object '{req}'")

        # Check parity against live .tres IDs (matches either standalone flow name OR section tag)
        exp_flow_names = {f.get("name") for f in exp.get("flows", {}).values()}
        exp_section_names: set[str] = set()
        for f in exp.get("flows", {}).values():
            for n in f.get("nodes", {}).values():
                tag = str(n.get("tag", ""))
                if tag.startswith("section:"):
                    sname = tag[len("section:"):]
                    if sname in exp_section_names:
                        errors.append(f"Duplicate exported section tag 'section:{sname}'")
                    exp_section_names.add(sname)
        available_dialogues = exp_flow_names | exp_section_names
        for dp in sorted((REPO_ROOT / "resources" / "dialogues").glob("*.tres")):
            did = _extract_id(dp, "dialogue_id")
            if did not in available_dialogues:
                errors.append(f"Dialogue '{did}' ({dp.name}) missing from lgd.game.json flows/sections")
        if "lgd_arc_overview" in available_dialogues:
            errors.append("Deprecated section 'lgd_arc_overview' should be removed from lgd.game.json")

        exp_quests = {
            e["values"].get("quest_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "Quest"
        }
        for qp in sorted((REPO_ROOT / "resources" / "quests").glob("*.tres")):
            qid = _extract_id(qp, "id")
            if qid not in exp_quests:
                errors.append(f"Quest '{qid}' ({qp.name}) missing from lgd.game.json entities")

        exp_items = {
            e["values"].get("item_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "Item"
        }
        for ip in sorted((REPO_ROOT / "resources" / "items").glob("*.tres")):
            iid = _extract_id(ip, "id")
            if iid not in exp_items:
                errors.append(f"Item '{iid}' ({ip.name}) missing from lgd.game.json entities")

        exp_buildables = {
            e["values"].get("buildable_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "Buildable"
        }
        for bp in sorted((REPO_ROOT / "resources" / "buildables").glob("*.tres")):
            bid = _extract_id(bp, "id")
            if bid not in exp_buildables:
                errors.append(f"Buildable '{bid}' ({bp.name}) missing from lgd.game.json entities")

        # Verify every TipIcon in ui/ and scenes/ has a matching Tip entity
        exp_tips = {
            e["values"].get("tip_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "Tip"
        }
        for folder in ("ui", "scenes"):
            for tp in sorted((REPO_ROOT / folder).rglob("*.tscn")):
                txt = tp.read_text(encoding="utf-8", errors="ignore")
                for m in re.finditer(r'tip_id\s*=\s*"([^"]+)"', txt):
                    if m.group(1) not in exp_tips:
                        errors.append(f"Tip '{m.group(1)}' ({tp.name}) missing from lgd.game.json entities")

        # Verify every Herbarium journal entry has a matching JournalEntry entity
        exp_journals = {
            e["values"].get("entry_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "JournalEntry"
        }
        herb_path = REPO_ROOT / "scripts" / "data" / "herbarium_catalog.gd"
        if herb_path.exists():
            herb_txt = herb_path.read_text(encoding="utf-8", errors="ignore")
            fn_idx = herb_txt.find("static func get_entries()")
            herb_sec = herb_txt[fn_idx:] if fn_idx >= 0 else herb_txt
            # Strip GDScript comment lines so commented entry templates are ignored
            herb_sec = "\n".join(line for line in herb_sec.splitlines() if not line.lstrip().startswith("#"))
            for m in re.finditer(r'\{[^{}]*?"id"\s*:\s*"([^"]+)"[^{}]*?\}', herb_sec, re.S):
                if m.group(1) not in exp_journals:
                    errors.append(f"JournalEntry '{m.group(1)}' (herbarium_catalog.gd) missing from lgd.game.json entities")

        # Verify every canonical TimeManager calendar event has a matching CalendarEvent entity
        exp_events = {
            e["values"].get("event_id")
            for e in exp.get("entities", {}).values()
            if e.get("template") == "CalendarEvent"
        }
        time_path = REPO_ROOT / "scripts" / "autoloads" / "time_manager.gd"
        if time_path.exists():
            time_txt = time_path.read_text(encoding="utf-8", errors="ignore")
            fn_idx = time_txt.find("func _get_all_event_definitions()")
            if fn_idx >= 0:
                next_fn = time_txt.find("\nfunc ", fn_idx + 1)
                sec = time_txt[fn_idx:next_fn] if next_fn > 0 else time_txt[fn_idx:]
                for m in re.finditer(r'\{[^{}]*?"id"\s*:\s*"([^"]+)"[^{}]*?"title"\s*:\s*"([^"]+)"[^{}]*?\}', sec, re.S):
                    if m.group(1) not in exp_events:
                        errors.append(f"CalendarEvent '{m.group(1)}' (time_manager.gd) missing from lgd.game.json entities")

        # Verify every exported UIString key is actively referenced in at least one .gd script
        gd_corpus = "\n".join(
            p.read_text(encoding="utf-8", errors="ignore")
            for folder in ("scripts", "scenes", "ui")
            for p in (REPO_ROOT / folder).rglob("*.gd")
        )
        for tech, ent in exp.get("entities", {}).items():
            if ent.get("template") == "UIString":
                key = ent.get("values", {}).get("key", tech)
                if f'"{key}"' not in gd_corpus:
                    errors.append(f"UIString '{key}' is exported but not wired in any .gd script")

        # Run official JSON Schema validation when jsonschema + vendored schemas are present
        schemas_dir = REPO_ROOT / "tools" / "schemas"
        try:
            import jsonschema  # type: ignore

            if (schemas_dir / "skein.project.v10.json").exists() and proj:
                jsonschema.validate(proj, json.loads((schemas_dir / "skein.project.v10.json").read_text(encoding="utf-8")))
            if (schemas_dir / "skein.flow.v10.json").exists():
                f_schema = json.loads((schemas_dir / "skein.flow.v10.json").read_text(encoding="utf-8"))
                for fp in flow_files:
                    jsonschema.validate(json.loads(fp.read_text(encoding="utf-8")), f_schema)
            if (schemas_dir / "skein.export.v5.json").exists():
                jsonschema.validate(exp, json.loads((schemas_dir / "skein.export.v5.json").read_text(encoding="utf-8")))
        except ImportError:
            pass
        except Exception as exc:
            errors.append(f"Official JSON Schema validation failed: {exc}")

    if errors:
        for e in errors:
            print("ERROR:", e, file=sys.stderr)
        return 1

    print(
        f"OK: Skein master flow ({len(flow_files)} file, {master_frame_count} frames, "
        f"{len(master_sections_seen)} sections) and export "
        f"({len(exp.get('entities', {}))} entities, {len(exp.get('flows', {}))} flow, "
        f"{len(exp_section_names)} sections) validated cleanly with 100% parity."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
