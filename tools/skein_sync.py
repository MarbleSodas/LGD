#!/usr/bin/env python3
"""Non-destructive Skein v10 project synchronizer & v5 export compiler for LGD.

Keeps `narrative/lgd.skein/` and `resources/narrative/lgd.game.json` in 100%
parity with every player-facing text source in LGD (dialogues, quests, items,
buildables, tips, Herbarium journal entries, calendar events, and UI strings)
while preserving all existing hand-authored edits inside `narrative/lgd.skein/`.

Usage:
    python tools/skein_sync.py sync     # Merge missing templates/entities/flows & export
    python tools/skein_sync.py export   # Recompile narrative/lgd.skein/ -> lgd.game.json
"""

from __future__ import annotations

import argparse
import glob
import json
import re
import sys
import uuid
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
SKEIN_DIR = REPO_ROOT / "narrative" / "lgd.skein"
FLOWS_DIR = SKEIN_DIR / "flows"
PROJECT_PATH = SKEIN_DIR / "project.json"
EXPORT_PATH = REPO_ROOT / "resources" / "narrative" / "lgd.game.json"

NAMESPACE = uuid.UUID("7f3b5c1a-4b2e-4f88-9c31-6e1a9d4b2f01")


def det_id(kind: str, key: str) -> str:
    return str(uuid.uuid5(NAMESPACE, f"{kind}:{key}"))


def unescape_gd_string(raw: str) -> str:
    escapes = {'"': '"', "n": "\n", "t": "\t", "\\": "\\"}
    return re.sub(r'\\(["nt\\])', lambda m: escapes[m.group(1)], raw)


# ---------------------------------------------------------------------------
# Extractors for LGD source files (.tres, HerbariumManager, TimeManager)
# ---------------------------------------------------------------------------

def parse_tres_scalars(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8")
    res_idx = text.find("\n[resource]")
    section = text[res_idx:] if res_idx >= 0 else text
    out: dict[str, Any] = {}
    for m in re.finditer(r'^([a-zA-Z0-9_]+)\s*=\s*"((?:\\.|[^"\\])*)"\s*$', section, re.M):
        out[m.group(1)] = unescape_gd_string(m.group(2))
    cf = re.search(r"completion_flags\s*=\s*Array\[String\]\(\[(.*?)\]\)", section, re.S)
    if cf:
        out["completion_flags"] = [
            unescape_gd_string(m.group(1))
            for m in re.finditer(r'"((?:\\.|[^"\\])*)"', cf.group(1))
        ]
    return out


def parse_dialogue_tres(path: Path) -> dict[str, Any]:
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


def extract_herbarium_entries() -> list[dict[str, str]]:
    """Parse every `_register({...})` block from `scripts/autoloads/herbarium_manager.gd`."""
    hp = REPO_ROOT / "scripts" / "autoloads" / "herbarium_manager.gd"
    if not hp.exists():
        return []
    text = hp.read_text(encoding="utf-8")
    tab_consts = {
        "TAB_FLORA": "flora",
        "TAB_MATERIALS": "materials",
        "TAB_STRUCTURES": "structures",
        "TAB_PEOPLE": "people",
        "TAB_MEMORIES": "memories",
    }
    entries: list[dict[str, str]] = []
    for m in re.finditer(r"_register\(\{(.*?)\}\)", text, re.S):
        block = m.group(1)
        rec: dict[str, str] = {}
        for fm in re.finditer(r'"([a-zA-Z0-9_]+)"\s*:\s*"((?:\\.|[^"\\])*)"', block):
            rec[fm.group(1)] = unescape_gd_string(fm.group(2))
        tm = re.search(r'"tab"\s*:\s*(TAB_[A-Z]+)', block)
        if tm and tm.group(1) in tab_consts:
            rec["tab"] = tab_consts[tm.group(1)]
        if rec.get("id"):
            entries.append(rec)
    return entries


def extract_calendar_events() -> list[dict[str, str]]:
    """Parse canonical calendar event definitions from `scripts/autoloads/time_manager.gd`."""
    tp = REPO_ROOT / "scripts" / "autoloads" / "time_manager.gd"
    if not tp.exists():
        return []
    text = tp.read_text(encoding="utf-8")
    fn_idx = text.find("func _get_all_event_definitions()")
    if fn_idx < 0:
        return []
    next_fn = text.find("\nfunc ", fn_idx + 1)
    section = text[fn_idx:next_fn] if next_fn > 0 else text[fn_idx:]

    events: list[dict[str, str]] = []
    for m in re.finditer(r"\{([^{}]*?\"id\"\s*:\s*\"[^\"]+\"[^{}]*?)\}", section, re.S):
        block = m.group(1)
        rec: dict[str, str] = {}
        for fm in re.finditer(r'"([a-zA-Z0-9_]+)"\s*:\s*"((?:\\.|[^"\\])*)"', block):
            rec[fm.group(1)] = unescape_gd_string(fm.group(2))
        if rec.get("id") and rec.get("title"):
            events.append(rec)
    return events


# Obsolete UIString keys removed after panel refactors
RETIRED_UI_STRINGS: set[str] = {
    "UI_CALENDAR_GLIDER_PREFIX",
    "UI_CALENDAR_GLIDER_SCHEDULE",
    "UI_CALENDAR_SEASON",
    "UI_COMMON_DEPOSIT",
    "UI_RAT_PRIORITY_HELP",
}

# All newly added player-facing UI strings (key -> (text, context))
NEW_UI_STRINGS: dict[str, tuple[str, str]] = {
    # Herbarium Panel
    "UI_HERBARIUM_CHAPTER_HEADER": ("%s — Field Notes", "Herbarium right-page chapter header format"),
    "UI_HERBARIUM_PAGE_NUM": ("p. %d", "Herbarium page number format"),
    "UI_HERBARIUM_SEARCH_RESULTS": ("Search Results: %d", "Herbarium search result count format"),
    "UI_HERBARIUM_PRESSED_COUNT": ("Pressed: %d / %d", "Herbarium tab progress format"),
    "UI_HERBARIUM_NO_MATCHES": ("No matching entries yet.", "Herbarium empty search results text"),
    "UI_HERBARIUM_SELECT_TITLE": ("Select an Entry", "Herbarium empty detail title"),
    "UI_HERBARIUM_SELECT_DESC": ("Turn to any pressed page on the left to read its notes.", "Herbarium empty detail prompt"),
    "UI_HERBARIUM_HEADER_SCHEDULE": ("Schedule & Keepsake:", "Herbarium People detail section header"),
    "UI_HERBARIUM_HEADER_REWARD": ("Chapter Reward:", "Herbarium Memories detail section header"),
    "UI_HERBARIUM_HEADER_SOURCE": ("Where Found / Uses:", "Herbarium Flora/Materials/Structures detail section header"),
    "UI_HERBARIUM_HEADER_LINKS": ("Related Entries:", "Herbarium related entries section header"),
    "UI_HERBARIUM_UNDISCOVERED_TITLE": ("??? (Undiscovered)", "Herbarium undiscovered entry title"),
    "UI_HERBARIUM_UNDISCOVERED_SUBTITLE": ("Not yet pressed in this book", "Herbarium undiscovered entry subtitle"),
    "UI_HERBARIUM_UNDISCOVERED_HINT": ("Keep exploring the meadow to discover this entry.", "Herbarium fallback undiscovered hint"),
    "UI_HERBARIUM_MEMORY_PROGRESS": ("Chapter Progress: %d / %d", "Herbarium memory progress label"),
    "UI_HERBARIUM_CLAIM_CLAIMED": ("Claimed (%s)", "Herbarium claimed memory button format"),
    "UI_HERBARIUM_CLAIM_READY": ("Claim %s", "Herbarium claimable memory button format"),
    "UI_HERBARIUM_CLAIM_LOCKED": ("Locked (%s)", "Herbarium locked memory button format"),
    "UI_HERBARIUM_FOOTER": ("Entries: %d/%d  •  Memories: %d/%d  •  [%s]", "Herbarium footer progress format"),
    "UI_HERBARIUM_TOAST_UNLOCKED": ("Herbarium Unlocked! Press [%s] to open.", "Herbarium unlock notification toast"),
    "UI_HERBARIUM_TOAST_UPDATED": ("Herbarium Updated: %s", "Herbarium entry discovered toast"),
    "UI_HERBARIUM_TOAST_MEMORY": ("★ Memory Unlocked: %s ([%s])", "Herbarium memory unlocked toast"),
    "UI_HERBARIUM_SCHED_GLIDER": ("Mon–Sat: 7:00 AM – 10:00 PM (Unavailable Sundays)", "Herbarium live schedule base for Glider"),
    "UI_HERBARIUM_SCHED_GLIDER_NOW": ("%s\nRight now: %s", "Herbarium live schedule with current Glider phase"),
    "UI_HERBARIUM_SCHED_BUCEE_CAR": (
        "Weekdays: 5:00 PM – 10:00 PM\nWeekends / Holidays / Birthday (3/17): 7:00 AM – 9:00 PM",
        "Herbarium live schedule for Bucee before car sale",
    ),
    "UI_HERBARIUM_SCHED_BUCEE_BIKE": (
        "Weekdays: 6:00 PM – 10:00 PM (Bike & Metro)\nWeekends / Holidays / Birthday (3/17): 7:00 AM – 9:00 PM",
        "Herbarium live schedule for Bucee after car sale",
    ),
    "UI_HERBARIUM_SCHED_ELIAS": (
        "Arrives on the first Hallow's Eve.\nLocation: Elias's Playground (All Day).",
        "Herbarium live schedule for Elias",
    ),
    # Bucee's Store Menu
    "UI_BUCEE_STORE_TITLE": ("Bucee's Store", "Bucee's Store menu header"),
    "UI_BUCEE_STORE_BALANCE": ("Dandelion Tufts: %d", "Bucee's Store currency balance format"),
    "UI_BUCEE_STORE_SOLD_OUT": ("Sold Out", "Bucee's Store sold-out button label"),
    "UI_BUCEE_STORE_BUY": ("Buy (%d)", "Bucee's Store purchase button format"),
    # Clock HUD
    "UI_CLOCK_YEAR_DAY": ("Year %d · Day %d", "Clock HUD year and day counter format"),
    "UI_CLOCK_MORNING_TOAST": ("A bright new morning begins.", "Clock HUD daily morning toast subtitle"),
    # Calendar Panel
    "UI_CALENDAR_SEASON_YEAR": ("%s · Year %d", "Calendar panel season and year header format"),
    "UI_CALENDAR_UPCOMING_HEADER": ("Upcoming Events:", "Calendar panel upcoming events header"),
    "UI_CALENDAR_UPCOMING_EMPTY": ("  • No upcoming events scheduled.", "Calendar panel no upcoming events notice"),
    "UI_CALENDAR_BEFORE_ARRIVAL": ("%s %d, Year %d (%s): Before your arrival.", "Calendar panel pre-arrival day notice"),
    "UI_CALENDAR_NO_EVENTS": ("%s %d, Year %d (%s) — Day %d: No events scheduled.", "Calendar panel empty selected day notice"),
    "UI_CALENDAR_TODAY": ("Today!", "Calendar panel event timing: today"),
    "UI_CALENDAR_TOMORROW": ("Tomorrow", "Calendar panel event timing: tomorrow"),
    "UI_CALENDAR_IN_DAYS": ("in %d days", "Calendar panel event timing: N days away"),
    # Taskboard Panel
    "UI_TASKBOARD_ACTIVE": ("Active Quests", "Taskboard active quests section header"),
    "UI_TASKBOARD_COMPLETED": ("Completed Quests", "Taskboard completed quests section header"),
    "UI_TASKBOARD_DONE_PREFIX": ("[Done] ", "Taskboard completed quest title prefix"),
    # Quest Deposit Panel
    "UI_QUEST_NO_SELECTION": ("No quest selected.", "Quest deposit panel empty selection status"),
    "UI_QUEST_INVENTORY_FULL": ("Make room in your inventory to claim rewards.", "Quest deposit panel inventory full warning"),
    "UI_QUEST_ACTIVATE_FIRST": ("Activate this quest before turning it in.", "Quest deposit panel unlocked-only notice"),
    "UI_QUEST_COMPLETED": ("Quest completed.", "Quest deposit panel already completed notice"),
    "UI_QUEST_UNAVAILABLE": ("Quest unavailable.", "Quest deposit panel locked/unavailable notice"),
    "UI_QUEST_MISSING_ITEMS": ("Still missing required items.", "Quest deposit panel missing items warning"),
    "UI_QUEST_COMPLETE_FAILED": ("Could not complete the quest.", "Quest deposit panel generic failure notice"),
    # Rat Manager Panel
    "UI_RAT_SOURCES": ("Sources: %d / %d", "Rat manager assigned sources counter"),
    "UI_RAT_OUTPUTS": ("Outputs: %d / %d", "Rat manager assigned outputs counter"),
    # NPC Action
    "UI_NPC_TALK_ACTION": ("Talk", "NPC action menu Talk button"),
}


# ---------------------------------------------------------------------------
# Expression & Script Compiler (Skein v10 -> Skein Export v5 AST)
# ---------------------------------------------------------------------------

def _tokenize_expr(src: str) -> list[tuple[str, str]]:
    token_spec = [
        ("WS", r"\s+"),
        ("OP", r"==|!=|<=|>=|<|>"),
        ("LPAREN", r"\("),
        ("RPAREN", r"\)"),
        ("STRING", r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\''),
        ("NUMBER", r"-?\d+(?:\.\d+)?"),
        ("IDENT", r"[A-Za-z_][A-Za-z0-9_.]*"),
    ]
    regex = re.compile("|".join(f"(?P<{k}>{v})" for k, v in token_spec))
    tokens: list[tuple[str, str]] = []
    for m in regex.finditer(src):
        kind = m.lastgroup
        if kind == "WS" or kind is None:
            continue
        val = m.group()
        if kind == "IDENT" and val in ("and", "or", "not", "true", "false"):
            tokens.append((val.upper(), val))
        else:
            tokens.append((kind, val))
    return tokens


class _ExprParser:
    def __init__(self, tokens: list[tuple[str, str]]):
        self.tokens = tokens
        self.pos = 0

    def peek(self) -> tuple[str, str] | None:
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def consume(self) -> tuple[str, str]:
        tok = self.tokens[self.pos]
        self.pos += 1
        return tok

    def parse(self) -> dict[str, Any]:
        return self.parse_or()

    def parse_or(self) -> dict[str, Any]:
        node = self.parse_and()
        while (p := self.peek()) and p[0] == "OR":
            self.consume()
            node = {"op": "or", "a": node, "b": self.parse_and()}
        return node

    def parse_and(self) -> dict[str, Any]:
        node = self.parse_not()
        while (p := self.peek()) and p[0] == "AND":
            self.consume()
            node = {"op": "and", "a": node, "b": self.parse_not()}
        return node

    def parse_not(self) -> dict[str, Any]:
        if (p := self.peek()) and p[0] == "NOT":
            self.consume()
            return {"not": self.parse_not()}
        return self.parse_cmp()

    def parse_cmp(self) -> dict[str, Any]:
        left = self.parse_atom()
        if (p := self.peek()) and p[0] == "OP":
            op = self.consume()[1]
            right = self.parse_atom()
            return {"op": op, "a": left, "b": right}
        return left

    def parse_atom(self) -> dict[str, Any]:
        p = self.peek()
        if p is None:
            return {"lit": True}
        kind, val = self.consume()
        if kind == "LPAREN":
            inner = self.parse_or()
            if (r := self.peek()) and r[0] == "RPAREN":
                self.consume()
            return inner
        if kind == "TRUE":
            return {"lit": True}
        if kind == "FALSE":
            return {"lit": False}
        if kind == "NUMBER":
            return {"lit": float(val) if "." in val else int(val)}
        if kind == "STRING":
            return {"lit": unescape_gd_string(val[1:-1])}
        if kind == "IDENT":
            return {"get": "var", "var": val}
        return {"lit": val}


def compile_expression(src: str) -> dict[str, Any]:
    tokens = _tokenize_expr(src.strip())
    if not tokens:
        return {"lit": True}
    return _ExprParser(tokens).parse()


def compile_script(src: str) -> list[dict[str, Any]]:
    stmts: list[dict[str, Any]] = []
    for raw_line in src.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("//") or line.startswith("#"):
            continue
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_.]*)\s*(\+=|-=|=)\s*(.+)$", line)
        if not m:
            continue
        var_name, op, rhs = m.group(1), m.group(2), m.group(3).strip()
        stmts.append({
            "set": {"get": "var", "var": var_name},
            "op": op,
            "value": compile_expression(rhs),
        })
    return stmts


# ---------------------------------------------------------------------------
# Skein v10 -> Skein Export v5 Compiler
# ---------------------------------------------------------------------------

def compile_export(proj: dict[str, Any], flows_by_id: dict[str, dict[str, Any]]) -> dict[str, Any]:
    # 1. Templates
    exp_templates: dict[str, Any] = {}
    tmpl_by_id: dict[str, dict[str, Any]] = proj.get("templates", {})
    for tid, tmpl in tmpl_by_id.items():
        t_tech = tmpl.get("technicalName") or tmpl.get("name", tid)
        props_out: dict[str, Any] = {}
        for prop in sorted(tmpl.get("properties", {}).values(), key=lambda p: p.get("order", 0)):
            p_tech = prop.get("technicalName") or prop.get("name", prop["id"])
            ptype = prop.get("type", "text")
            exp_type = "text" if ptype in ("text", "longText") else ptype
            props_out[p_tech] = {
                "type": exp_type,
                "default": prop.get("defaultValue", ""),
            }
        exp_templates[t_tech] = {
            "id": tid,
            "name": tmpl.get("name", t_tech),
            "properties": props_out,
        }

    # 2. Entities
    exp_entities: dict[str, Any] = {}
    entity_tech_by_id: dict[str, str] = {}
    for eid, ent in proj.get("entities", {}).items():
        tid = ent.get("templateId", "")
        tmpl = tmpl_by_id.get(tid, {})
        t_tech = tmpl.get("technicalName") or tmpl.get("name", tid)
        e_tech = ent.get("technicalName") or ent.get("name", eid)
        entity_tech_by_id[eid] = e_tech

        raw_vals = ent.get("values", {})
        out_vals: dict[str, Any] = {}
        for prop in sorted(tmpl.get("properties", {}).values(), key=lambda p: p.get("order", 0)):
            p_tech = prop.get("technicalName") or prop.get("name", prop["id"])
            out_vals[p_tech] = raw_vals.get(prop["id"], prop.get("defaultValue", ""))

        exp_entities[e_tech] = {
            "id": eid,
            "name": ent.get("name", e_tech),
            "template": t_tech,
            "values": out_vals,
        }

    # 3. State
    state = proj.get("state", {})
    exp_vars: dict[str, Any] = {}
    for var in state.get("variables", {}).values():
        ns = var.get("namespace", "World")
        v_tech = var.get("technicalName") or var.get("name", var["id"])
        full_key = f"{ns}.{v_tech}" if ns else v_tech
        exp_vars[full_key] = {
            "type": var.get("type", "text"),
            "default": var.get("defaultValue", ""),
        }

    time_cfg = state.get("time", {})
    phases = sorted(time_cfg.get("phases", {}).values(), key=lambda p: p.get("order", 0))
    phase_names = [p.get("technicalName") or p.get("label", "Day") for p in phases]
    phase_labels = [p.get("label", n) for p, n in zip(phases, phase_names)]
    phase_minutes = [p.get("minutes", 660) for p in phases]
    start_phase_id = time_cfg.get("startPhaseId")
    start_phase_name = "Day"
    for p, n in zip(phases, phase_names):
        if p.get("id") == start_phase_id:
            start_phase_name = n
            break

    # 4. Flows
    exp_flows: dict[str, Any] = {}
    for fid, fl in flows_by_id.items():
        nodes = fl.get("nodes", {})
        edges = fl.get("edges", {})

        out_edges_by_src: dict[str, list[dict[str, Any]]] = {}
        in_degree: dict[str, int] = {nid: 0 for nid in nodes}
        for edge in edges.values():
            src = edge.get("source")
            dst = edge.get("target")
            if src in nodes and dst in nodes:
                out_edges_by_src.setdefault(src, []).append(edge)
                in_degree[dst] = in_degree.get(dst, 0) + 1

        for elist in out_edges_by_src.values():
            elist.sort(key=lambda e: (e.get("order", 0), e.get("id", "")))

        # Determine start nodes: explicit data.isStart first (sorted by startOrder), else in_degree == 0
        explicit_starts = [
            (n.get("data", {}).get("startOrder", 0), nid)
            for nid, n in nodes.items()
            if n.get("data", {}).get("isStart")
        ]
        if explicit_starts:
            explicit_starts.sort()
            start_ids = [nid for _, nid in explicit_starts]
        else:
            zero_in = [
                (n.get("position", {}).get("y", 0), n.get("position", {}).get("x", 0), nid)
                for nid, n in nodes.items()
                if in_degree.get(nid, 0) == 0
            ]
            zero_in.sort()
            start_ids = [nid for _, _, nid in zero_in]

        exp_nodes: dict[str, Any] = {}
        for nid, node in nodes.items():
            ntype = node.get("type", "dialogue")
            data = node.get("data", {})
            out_e = out_edges_by_src.get(nid, [])

            if ntype == "condition":
                expr_src = str(data.get("expression", ""))
                on_true = None
                on_false = None
                for e in out_e:
                    sh = e.get("sourceHandle")
                    if sh == "true" or (sh is None and on_true is None):
                        on_true = e["target"]
                    elif sh == "false" or (sh is None and on_false is None):
                        on_false = e["target"]
                n_out: dict[str, Any] = {
                    "id": nid,
                    "type": "condition",
                    "condition": {
                        "expr": compile_expression(expr_src),
                        "source": expr_src,
                    },
                }
                if on_true is not None:
                    n_out["onTrue"] = on_true
                if on_false is not None:
                    n_out["onFalse"] = on_false
                if data.get("isStart"):
                    n_out["start"] = True
                if data.get("isEnd"):
                    n_out["end"] = True
                exp_nodes[nid] = n_out
                continue

            n_out = {"id": nid, "type": ntype}
            if ntype == "dialogue":
                spk_id = data.get("speakerId")
                if spk_id and spk_id in entity_tech_by_id:
                    n_out["speaker"] = entity_tech_by_id[spk_id]
                n_out["text"] = str(data.get("text", ""))
                if data.get("lineId"):
                    n_out["line"] = str(data["lineId"])
            elif ntype == "call":
                n_out["flow"] = data.get("flowId")
            elif ntype == "hub":
                if data.get("label") is not None:
                    n_out["label"] = str(data["label"])
                if data.get("lineId"):
                    n_out["line"] = str(data["lineId"])
            elif ntype == "instruction":
                script_src = str(data.get("script", ""))
                n_out["instruction"] = {
                    "do": compile_script(script_src),
                    "source": script_src,
                }

            next_ids = [e["target"] for e in out_e]
            n_out["next"] = next_ids

            has_choices = any(e.get("choiceText") for e in out_e)
            if has_choices:
                choices_out: list[Any] = []
                for e in out_e:
                    if e.get("choiceText"):
                        ch: dict[str, Any] = {
                            "id": e["id"],
                            "text": str(e["choiceText"]),
                        }
                        if e.get("choiceLineId"):
                            ch["line"] = str(e["choiceLineId"])
                        if e.get("requires"):
                            req_src = str(e["requires"])
                            ch["requires"] = {
                                "expr": compile_expression(req_src),
                                "source": req_src,
                            }
                        if e.get("once"):
                            ch["once"] = True
                        choices_out.append(ch)
                    else:
                        choices_out.append(None)
                n_out["choices"] = choices_out

            if data.get("isStart"):
                n_out["start"] = True
            if data.get("isEnd"):
                n_out["end"] = True
            exp_nodes[nid] = n_out

        exp_flows[fid] = {
            "id": fid,
            "name": fl.get("name", fid),
            "start": start_ids,
            "nodes": exp_nodes,
        }

    meta = proj.get("meta", {})
    return {
        "format": "skein.export",
        "version": 5,
        "project": {
            "id": meta.get("id", det_id("project", "LGD")),
            "name": meta.get("name", "LGD"),
        },
        "templates": dict(sorted(exp_templates.items())),
        "entities": dict(sorted(exp_entities.items())),
        "state": {
            "variables": dict(sorted(exp_vars.items())),
            "relationships": {},
            "time": {
                "phases": phase_names,
                "labels": phase_labels,
                "minutes": phase_minutes,
                "dayStart": time_cfg.get("dayStart", 300),
                "start": {
                    "day": time_cfg.get("startDay", 1),
                    "phase": start_phase_name,
                    "minute": time_cfg.get("startMinute", 0),
                },
            },
            "rules": [],
        },
        "flows": dict(sorted(exp_flows.items())),
    }


# ---------------------------------------------------------------------------
# Non-Destructive Sync into `narrative/lgd.skein/`
# ---------------------------------------------------------------------------

def _make_prop(tmpl_key: str, tech_name: str, label: str, ptype: str, order: int, default: Any = "", translatable: bool = False) -> dict[str, Any]:
    return {
        "id": det_id("prop", f"{tmpl_key}.{tech_name}"),
        "name": label,
        "technicalName": tech_name,
        "type": ptype,
        "defaultValue": default,
        "description": "",
        "mutable": False,
        "translatable": translatable,
        "order": order,
    }


def _ensure_template(proj: dict[str, Any], tech_name: str, display_name: str, order: int, props: list[dict[str, Any]], color: str = "#818cf8") -> tuple[str, dict[str, str]]:
    for tid, tmpl in proj.get("templates", {}).items():
        if tmpl.get("technicalName") == tech_name:
            pmap = {p["technicalName"]: pid for pid, p in tmpl.get("properties", {}).items()}
            for p in props:
                if p["technicalName"] not in pmap:
                    tmpl["properties"][p["id"]] = p
                    pmap[p["technicalName"]] = p["id"]
            return tid, pmap
    tid = det_id("template", tech_name)
    proj.setdefault("templates", {})[tid] = {
        "id": tid,
        "name": display_name,
        "technicalName": tech_name,
        "description": "",
        "color": color,
        "icon": "book" if tech_name == "JournalEntry" else ("calendar" if tech_name == "CalendarEvent" else "box"),
        "folderId": None,
        "order": order,
        "properties": {p["id"]: p for p in props},
    }
    return tid, {p["technicalName"]: p["id"] for p in props}


def _ensure_folder(proj: dict[str, Any], key: str, name: str, section: str, order: int, parent_id: str | None = None) -> str:
    folders = proj.setdefault("folders", {})
    fid = det_id("folder", f"{section}:{key}")
    if fid not in folders:
        folders[fid] = {
            "id": fid,
            "name": name,
            "section": section,
            "order": order,
            "parentId": parent_id,
        }
    return fid


def load_project_and_flows() -> tuple[dict[str, Any], dict[str, tuple[Path, dict[str, Any]]]]:
    proj = json.loads(PROJECT_PATH.read_text(encoding="utf-8"))
    flows_map: dict[str, tuple[Path, dict[str, Any]]] = {}
    for fp in sorted(FLOWS_DIR.glob("*.json")):
        fl = json.loads(fp.read_text(encoding="utf-8"))
        flows_map[fl["id"]] = (fp, fl)
    return proj, flows_map


def sync_project() -> tuple[dict[str, Any], dict[str, tuple[Path, dict[str, Any]]], dict[str, int]]:
    proj, flows_map = load_project_and_flows()
    stats = {"entities_added": 0, "entities_removed": 0, "flows_added": 0}

    # 1. Ensure all templates exist
    tmpl_ids: dict[str, str] = {}
    prop_maps: dict[str, dict[str, str]] = {}
    for tid, tmpl in proj.get("templates", {}).items():
        t_tech = tmpl.get("technicalName", "")
        tmpl_ids[t_tech] = tid
        prop_maps[t_tech] = {p["technicalName"]: pid for pid, p in tmpl.get("properties", {}).items()}

    je_tid, je_pmap = _ensure_template(
        proj,
        "JournalEntry",
        "Journal Entry",
        6,
        [
            _make_prop("JournalEntry", "entry_id", "Entry ID", "text", 0, "", False),
            _make_prop("JournalEntry", "tab", "Tab", "text", 1, "", False),
            _make_prop("JournalEntry", "title", "Title", "text", 2, "", True),
            _make_prop("JournalEntry", "subtitle", "Subtitle", "text", 3, "", True),
            _make_prop("JournalEntry", "description", "Description", "longText", 4, "", True),
            _make_prop("JournalEntry", "post_elias_description", "Post-Elias Description", "longText", 5, "", True),
            _make_prop("JournalEntry", "hint", "Discovery Hint", "longText", 6, "", True),
            _make_prop("JournalEntry", "source", "Source / Reward", "longText", 7, "", True),
            _make_prop("JournalEntry", "reward_label", "Reward Button Label", "text", 8, "", True),
        ],
        color="#10b981",
    )
    tmpl_ids["JournalEntry"] = je_tid
    prop_maps["JournalEntry"] = je_pmap

    ce_tid, ce_pmap = _ensure_template(
        proj,
        "CalendarEvent",
        "Calendar Event",
        7,
        [
            _make_prop("CalendarEvent", "event_id", "Event ID", "text", 0, "", False),
            _make_prop("CalendarEvent", "category", "Category", "text", 1, "", False),
            _make_prop("CalendarEvent", "title", "Title", "text", 2, "", True),
            _make_prop("CalendarEvent", "description", "Description", "longText", 3, "", True),
        ],
        color="#f59e0b",
    )
    tmpl_ids["CalendarEvent"] = ce_tid
    prop_maps["CalendarEvent"] = ce_pmap

    # 2. Ensure clean entity folders for easy browsing inside Skein
    folder_chars = _ensure_folder(proj, "characters", "Characters", "entities", 0)
    folder_quests = _ensure_folder(proj, "quests", "Quests", "entities", 1)
    folder_items = _ensure_folder(proj, "items", "Items", "entities", 2)
    folder_buildables = _ensure_folder(proj, "buildables", "Buildables", "entities", 3)
    folder_journal = _ensure_folder(proj, "journal", "Herbarium (Journal)", "entities", 4)
    folder_journal_tabs = {
        "flora": _ensure_folder(proj, "journal_flora", "Flora & Fauna", "entities", 0, folder_journal),
        "materials": _ensure_folder(proj, "journal_materials", "Materials & Crafts", "entities", 1, folder_journal),
        "structures": _ensure_folder(proj, "journal_structures", "Structures & Tools", "entities", 2, folder_journal),
        "people": _ensure_folder(proj, "journal_people", "People & Schedules", "entities", 3, folder_journal),
        "memories": _ensure_folder(proj, "journal_memories", "Pressed Memories", "entities", 4, folder_journal),
    }
    folder_events = _ensure_folder(proj, "calendar_events", "Calendar Events", "entities", 5)
    folder_tips = _ensure_folder(proj, "tips", "Tips", "entities", 6)
    folder_ui = _ensure_folder(proj, "ui_strings", "UI Strings", "entities", 7)

    entities = proj.setdefault("entities", {})

    # Remove retired/obsolete UIString entities
    to_remove = [
        eid
        for eid, ent in entities.items()
        if ent.get("templateId") == tmpl_ids.get("UIString")
        and ent.get("technicalName") in RETIRED_UI_STRINGS
    ]
    for eid in to_remove:
        del entities[eid]
        stats["entities_removed"] += 1

    # Assign existing unfoldered entities into their category folder
    tmpl_to_folder = {
        tmpl_ids.get("Character"): folder_chars,
        tmpl_ids.get("Quest"): folder_quests,
        tmpl_ids.get("Item"): folder_items,
        tmpl_ids.get("Buildable"): folder_buildables,
        tmpl_ids.get("CalendarEvent"): folder_events,
        tmpl_ids.get("Tip"): folder_tips,
        tmpl_ids.get("UIString"): folder_ui,
    }
    for ent in entities.values():
        if not ent.get("folderId") and ent.get("templateId") in tmpl_to_folder:
            ent["folderId"] = tmpl_to_folder[ent["templateId"]]

    existing_by_tech = {ent.get("technicalName", ""): eid for eid, ent in entities.items()}
    next_order = max((int(e.get("order", 0)) for e in entities.values()), default=-1) + 1

    def ensure_entity(t_tech: str, tech_name: str, display_name: str, values: dict[str, Any], folder_id: str | None) -> str:
        nonlocal next_order
        if tech_name in existing_by_tech:
            eid = existing_by_tech[tech_name]
            if not entities[eid].get("folderId") and folder_id:
                entities[eid]["folderId"] = folder_id
            return eid
        eid = det_id("entity", tech_name)
        pmap = prop_maps[t_tech]
        proj_vals = {pmap[k]: v for k, v in values.items() if k in pmap}
        entities[eid] = {
            "id": eid,
            "name": display_name,
            "technicalName": tech_name,
            "templateId": tmpl_ids[t_tech],
            "folderId": folder_id,
            "order": next_order,
            "values": proj_vals,
        }
        existing_by_tech[tech_name] = eid
        next_order += 1
        stats["entities_added"] += 1
        return eid

    # Characters
    ensure_entity(
        "Character",
        "Bucee",
        "Bucee",
        {"speaker_label": "Bucee", "portrait_res": "res://resources/ui/bucee_portrait.tres"},
        folder_chars,
    )

    # Quests (.tres)
    for qp in sorted((REPO_ROOT / "resources" / "quests").glob("*.tres")):
        q = parse_tres_scalars(qp)
        qid = q.get("id", qp.stem)
        ensure_entity(
            "Quest",
            f"Quest_{qid}",
            q.get("title", qid),
            {"quest_id": qid, "title": q.get("title", ""), "description": q.get("description", "")},
            folder_quests,
        )

    # Items (.tres)
    for ip in sorted((REPO_ROOT / "resources" / "items").glob("*.tres")):
        it = parse_tres_scalars(ip)
        iid = it.get("id", ip.stem)
        ensure_entity(
            "Item",
            f"Item_{iid}",
            it.get("display_name", iid),
            {"item_id": iid, "display_name": it.get("display_name", ""), "description": it.get("description", "")},
            folder_items,
        )

    # Buildables (.tres)
    for bp in sorted((REPO_ROOT / "resources" / "buildables").glob("*.tres")):
        b = parse_tres_scalars(bp)
        bid = b.get("id", bp.stem)
        ensure_entity(
            "Buildable",
            f"Buildable_{bid}",
            b.get("display_name", bid),
            {"buildable_id": bid, "display_name": b.get("display_name", ""), "description": b.get("description", "")},
            folder_buildables,
        )

    # Tips (.tscn)
    for pattern in ("ui/**/*.tscn", "scenes/**/*.tscn"):
        for fp in sorted(glob.glob(str(REPO_ROOT / pattern), recursive=True)):
            txt = Path(fp).read_text(encoding="utf-8", errors="ignore")
            for m in re.finditer(r'tip_id\s*=\s*"([^"]+)"\s*\n\s*tip_text\s*=\s*"((?:\\.|[^"\\])*)"', txt):
                tid_val = m.group(1)
                tbody = unescape_gd_string(m.group(2))
                if tid_val:
                    ensure_entity(
                        "Tip",
                        f"Tip_{tid_val}",
                        f"Tip: {tid_val}",
                        {"tip_id": tid_val, "title": "Hint", "body": tbody},
                        folder_tips,
                    )

    # Journal Entries (HerbariumManager)
    for je in extract_herbarium_entries():
        eid_key = je["id"]
        tab = je.get("tab", "flora")
        ensure_entity(
            "JournalEntry",
            f"Journal_{eid_key}",
            je.get("title", eid_key),
            {
                "entry_id": eid_key,
                "tab": tab,
                "title": je.get("title", ""),
                "subtitle": je.get("subtitle", ""),
                "description": je.get("description", ""),
                "post_elias_description": je.get("post_elias_description", ""),
                "hint": je.get("hint", ""),
                "source": je.get("source", ""),
                "reward_label": je.get("reward_label", ""),
            },
            folder_journal_tabs.get(tab, folder_journal),
        )

    # Calendar Events (TimeManager)
    for ev in extract_calendar_events():
        ev_id = ev["id"]
        ensure_entity(
            "CalendarEvent",
            f"Event_{ev_id}",
            ev.get("title", ev_id),
            {
                "event_id": ev_id,
                "category": ev.get("category", "holiday"),
                "title": ev.get("title", ""),
                "description": ev.get("description", ""),
            },
            folder_events,
        )

    # UI Strings (new ones only; existing ones preserved)
    for key in sorted(NEW_UI_STRINGS.keys()):
        txt, ctx = NEW_UI_STRINGS[key]
        ensure_entity(
            "UIString",
            key,
            key,
            {"key": key, "text": txt, "context": ctx},
            folder_ui,
        )

    # 3. Missing Dialogue Flows (.tres -> flows/*.json)
    existing_flow_names = {fl.get("name") for _, fl in flows_map.values()}
    next_flow_order = max((int(fl.get("order", 0)) for _, fl in flows_map.values()), default=0) + 1

    def resolve_speaker_eid(dlg: dict[str, Any], entry: dict[str, Any]) -> str:
        spk = entry.get("speaker_override") or dlg.get("speaker_name") or ""
        portrait = entry.get("portrait_override_path") or dlg.get("portrait_path") or ""
        if spk == "Bucee" or "bucee_portrait" in portrait:
            return existing_by_tech["Bucee"]
        is_hana = "player_portrait" in portrait
        if spk == "???":
            return existing_by_tech["HanaUnknown" if is_hana else "GliderUnknown"]
        if spk == "Hana" or is_hana:
            return existing_by_tech["Hana"]
        return existing_by_tech["Glider"]

    for dp in sorted((REPO_ROOT / "resources" / "dialogues").glob("*.tres")):
        dlg = parse_dialogue_tres(dp)
        did = dlg["dialogue_id"]
        if did in existing_flow_names:
            continue
        fid = det_id("flow", did)
        prefix = re.sub(r"[^A-Z0-9]+", "_", did.upper()).strip("_")
        proj_nodes: dict[str, Any] = {}
        proj_edges: dict[str, Any] = {}
        node_ids: list[str] = []
        for idx, entry in enumerate(dlg["entries"]):
            nid = det_id("node", f"{did}:{idx}")
            node_ids.append(nid)
            spk_eid = resolve_speaker_eid(dlg, entry)
            data: dict[str, Any] = {
                "speakerId": spk_eid,
                "text": entry.get("text", ""),
                "lineId": f"{prefix}_{idx + 1:02d}",
            }
            if idx == 0:
                data["isStart"] = True
                data["startOrder"] = 0
            if idx == len(dlg["entries"]) - 1:
                data["isEnd"] = True
            proj_nodes[nid] = {
                "id": nid,
                "type": "dialogue",
                "position": {"x": 120, "y": 80 + idx * 180},
                "data": data,
            }
        for idx in range(len(node_ids) - 1):
            eid = det_id("edge", f"{did}:{idx}->{idx + 1}")
            proj_edges[eid] = {
                "id": eid,
                "source": node_ids[idx],
                "target": node_ids[idx + 1],
                "sourceHandle": None,
                "targetHandle": None,
                "order": 0,
            }
        slug = did.replace("_", "-")
        fp = FLOWS_DIR / f"{slug}.{fid[:6]}.json"
        fl_obj = {
            "format": "skein.flow",
            "id": fid,
            "name": did,
            "linePrefix": prefix,
            "order": next_flow_order,
            "folderId": None,
            "nodes": proj_nodes,
            "edges": proj_edges,
            "frames": {},
            "comments": {},
            "tests": {},
        }
        flows_map[fid] = (fp, fl_obj)
        existing_flow_names.add(did)
        next_flow_order += 1
        stats["flows_added"] += 1

    return proj, flows_map, stats


def save_project_and_export(proj: dict[str, Any], flows_map: dict[str, tuple[Path, dict[str, Any]]]) -> dict[str, Any]:
    PROJECT_PATH.write_text(json.dumps(proj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    for fp, fl in flows_map.values():
        fp.write_text(json.dumps(fl, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    export_data = compile_export(proj, {fid: fl for fid, (_, fl) in flows_map.items()})
    EXPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    EXPORT_PATH.write_text(json.dumps(export_data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return export_data


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync LGD player-facing text into Skein & compile lgd.game.json.")
    parser.add_argument("command", choices=["sync", "export"], nargs="?", default="sync")
    args = parser.parse_args()

    if args.command == "sync":
        proj, flows_map, stats = sync_project()
        exp = save_project_and_export(proj, flows_map)
        print(
            f"Synced Skein project (+{stats['entities_added']} entities, "
            f"-{stats['entities_removed']} retired, +{stats['flows_added']} flows) -> "
            f"{len(exp['entities'])} entities, {len(exp['flows'])} flows exported to {EXPORT_PATH.relative_to(REPO_ROOT)}"
        )
    else:
        proj, flows_map = load_project_and_flows()
        exp = compile_export(proj, {fid: fl for fid, (_, fl) in flows_map.items()})
        EXPORT_PATH.write_text(json.dumps(exp, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Exported {len(exp['entities'])} entities and {len(exp['flows'])} flows to {EXPORT_PATH.relative_to(REPO_ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
