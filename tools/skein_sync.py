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


MASTER_FLOW_NAME = "lgd_master_script"
MASTER_FLOW_ID = det_id("flow", MASTER_FLOW_NAME)
MASTER_FLOW_FILENAME = f"lgd-master-script.{MASTER_FLOW_ID[:6]}.json"

# Color-coded Act/Arc frames for the single-page master Skein v10 canvas.
# Note: Frame 3 intentionally uses "The Tinkerer" (no spoiler) so "Kevin"
# remains strictly confined to the `tinkerer_kevin_reveal` section.
MASTER_FRAMES: list[dict[str, Any]] = [
    {
        "key": "arc1_glider",
        "label": "Arc 1 — Awakening & Glider",
        "color": "#E8C170",
        "sections": [
            "intro_awakening",
            "glider_reveal",
            "glider_q1_start",
            "glider_q1_complete",
            "glider_q2_start",
            "glider_q2_complete",
            "glider_q3_start",
            "glider_q3_complete",
            "glider_cottage_start",
            "glider_cottage_complete",
            "glider_q4_start",
            "glider_q4_complete",
            "glider_greeting",
            "glider_busy",
        ],
    },
    {
        "key": "phase2_bucee",
        "label": "Phase 2 — Bucee & Commerce",
        "color": "#E09F6D",
        "sections": [
            "bucee_intro",
            "bucee_greeting",
            "bucee_store_start",
            "bucee_store_complete",
            "bucee_car_sale_event",
        ],
    },
    {
        "key": "cottage_basement_tinkerer",
        "label": "Cottage Basement — The Tinkerer",
        "color": "#7EA6C9",
        "sections": [
            "cottage_basement_note",
            "tinkerer_intro",
            "tinkerer_greeting",
            "tinkerer_kevin_reveal",
            "tinkerer_bob_unlocked",
            "tinkerer_stuart_unlocked",
            "tinkerer_hatch_day1_2",
            "tinkerer_hatch_day3_6",
            "tinkerer_hatch_day7_9",
            "tinkerer_hatch_day10",
        ],
    },
    {
        "key": "midgame_automation",
        "label": "Mid-Game Quests & Automation",
        "color": "#8FB996",
        "sections": [
            "fabricator_start",
            "fabricator_complete",
            "out_beyond_start",
            "out_beyond_complete",
            "roots_deeper_start",
            "roots_deeper_complete",
            "plumbing_start",
            "plumbing_complete",
            "mycelial_start",
            "mycelial_complete",
            "lanterns_start",
            "lanterns_complete",
        ],
    },
    {
        "key": "elias_playground",
        "label": "Elias & Playground",
        "color": "#B39CD0",
        "sections": [
            "parents_absence_note",
            "elias_arrival_cutscene",
            "elias_greeting_baby",
            "elias_greeting_kid",
            "elias_chess_intro",
            "glider_feeding_pause",
        ],
    },
    {
        "key": "calendar_holidays",
        "label": "Calendar, Birthdays & Holidays",
        "color": "#D98FA2",
        "sections": [
            "resurrection_sunday_note",
            "glider_birthday",
            "bucee_birthday",
            "elias_birthday",
        ],
    },
    {
        "key": "optional_side_arcs",
        "label": "Optional Side Arcs",
        "color": "#78B7B2",
        "sections": [
            "dads_note_found",
            "missing_sunday_start",
            "missing_sunday_complete",
            "barnaby_intro",
            "barnaby_complete",
            "tide_bottle_found",
            "big_sister_prep_complete",
        ],
    },
    {
        "key": "dandeloon_ending",
        "label": "Dandeloon Ending",
        "color": "#F2D06B",
        "sections": [
            "dandeloon_ending",
        ],
    },
]

SECTION_TO_FRAME_KEY: dict[str, str] = {
    sec: frame["key"]
    for frame in MASTER_FRAMES
    for sec in frame["sections"]
}

FRAME_LABEL_BY_KEY: dict[str, str] = {
    frame["key"]: frame["label"]
    for frame in MASTER_FRAMES
}

# Approximate rendered node dimensions for guaranteed non-overlapping frame layout
NODE_BOX_W = 280
NODE_BOX_H = 140
SECTION_GAP_X = 90
FRAME_PAD_X = 60
FRAME_PAD_TOP = 90
FRAME_PAD_BOTTOM = 60
FRAME_GAP_Y = 120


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
    """Parse catalog entry dicts from `scripts/data/herbarium_catalog.gd`."""
    hp = REPO_ROOT / "scripts" / "data" / "herbarium_catalog.gd"
    if not hp.exists():
        return []
    text = hp.read_text(encoding="utf-8")
    fn_idx = text.find("static func get_entries()")
    section = text[fn_idx:] if fn_idx >= 0 else text
    # Strip GDScript comment lines so commented entry templates are ignored
    section = "\n".join(line for line in section.splitlines() if not line.lstrip().startswith("#"))
    tab_consts = {
        "TAB_NOTES": "notes",
        "TAB_PEOPLE": "people",
        "TAB_MEMORIES": "memories",
    }
    entries: list[dict[str, str]] = []
    for m in re.finditer(r"\{([^{}]*?\"id\"\s*:\s*\"[^\"]+\"[^{}]*?)\}", section, re.S):
        block = m.group(1)
        rec: dict[str, str] = {}
        for fm in re.finditer(r'"([a-zA-Z0-9_]+)"\s*:\s*"((?:\\.|[^"\\])*)"', block):
            rec[fm.group(1)] = unescape_gd_string(fm.group(2))
        for pm in re.finditer(
            r'"([a-zA-Z0-9_]+)"\s*:\s*\((\s*(?:"(?:\\.|[^"\\])*"\s*\+?\s*)+)\)',
            block,
            re.S,
        ):
            parts = [
                unescape_gd_string(sm.group(1))
                for sm in re.finditer(r'"((?:\\.|[^"\\])*)"', pm.group(2))
            ]
            if parts:
                rec[pm.group(1)] = "".join(parts)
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
        for pm in re.finditer(
            r'"([a-zA-Z0-9_]+)"\s*:\s*\((\s*(?:"(?:\\.|[^"\\])*"\s*\+?\s*)+)\)',
            block,
            re.S,
        ):
            parts = [
                unescape_gd_string(sm.group(1))
                for sm in re.finditer(r'"((?:\\.|[^"\\])*)"', pm.group(2))
            ]
            if parts:
                rec[pm.group(1)] = "".join(parts)
        if rec.get("id") and rec.get("title"):
            events.append(rec)
    return events


# Obsolete UIString keys removed after panel refactors
RETIRED_UI_STRINGS: set[str] = {
    "UI_CALENDAR_GLIDER_PREFIX",
    "UI_CALENDAR_GLIDER_SCHEDULE",
    "UI_CALENDAR_SEASON",
    "UI_COMMON_DEPOSIT",
    "UI_HERBARIUM_TAB_FLORA",
    "UI_HERBARIUM_TAB_MATERIALS",
    "UI_HERBARIUM_TAB_STRUCTURES",
    "UI_RAT_PRIORITY_HELP",
}

RETIRED_JOURNAL_TABS: set[str] = {"flora", "materials", "structures"}

# All newly added player-facing UI strings (key -> (text, context))
NEW_UI_STRINGS: dict[str, tuple[str, str]] = {
    # Herbarium Panel
    "UI_HERBARIUM_TAB_NOTES": ("Field Notes", "Herbarium Field Notes bookmark tab label"),
    "UI_HERBARIUM_NO_NOTES": ("No field notes yet.", "Herbarium empty field notes tab text"),
    "UI_HERBARIUM_NO_MEMORIES": ("No memories yet.", "Herbarium empty memories tab text"),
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
                sec_id = data.get("sectionId") or data.get("flowAlias")
                if sec_id:
                    n_out["tag"] = f"section:{sec_id}"
                elif data.get("tag"):
                    n_out["tag"] = str(data["tag"])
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
            sec_id = data.get("sectionId") or data.get("flowAlias")
            if sec_id:
                n_out["tag"] = f"section:{sec_id}"
            elif data.get("tag"):
                n_out["tag"] = str(data["tag"])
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
        "notes": _ensure_folder(proj, "journal_notes", "Field Notes", "entities", 0, folder_journal),
        "people": _ensure_folder(proj, "journal_people", "People & Schedules", "entities", 1, folder_journal),
        "memories": _ensure_folder(proj, "journal_memories", "Pressed Memories", "entities", 2, folder_journal),
    }
    # Remove retired Herbarium tab folders
    retired_folder_ids = {det_id("folder", f"entities:journal_{t}") for t in RETIRED_JOURNAL_TABS}
    for rfid in retired_folder_ids:
        proj.get("folders", {}).pop(rfid, None)
    folder_events = _ensure_folder(proj, "calendar_events", "Calendar Events", "entities", 5)
    folder_tips = _ensure_folder(proj, "tips", "Tips", "entities", 6)
    folder_ui = _ensure_folder(proj, "ui_strings", "UI Strings", "entities", 7)

    entities = proj.setdefault("entities", {})

    # Remove retired/obsolete UIString entities and retired Herbarium tab JournalEntry entities
    je_tab_prop_id = prop_maps["JournalEntry"]["tab"]
    to_remove = [
        eid
        for eid, ent in entities.items()
        if (
            ent.get("templateId") == tmpl_ids.get("UIString")
            and ent.get("technicalName") in RETIRED_UI_STRINGS
        )
        or (
            ent.get("templateId") == tmpl_ids.get("JournalEntry")
            and ent.get("values", {}).get(je_tab_prop_id) in RETIRED_JOURNAL_TABS
        )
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
    character_defs = [
        ("Bucee", "Bucee", "Bucee", "res://resources/ui/bucee_portrait.tres"),
        ("Vera", "Vera", "Vera", "res://resources/ui/player_portrait.tres"),
        ("Tinkerer", "The Tinkerer", "The Tinkerer", "res://assets/placeholders/tinkerer_portrait.png"),
        ("TinkererUnknown", "??? (The Tinkerer)", "???", "res://assets/placeholders/tinkerer_portrait.png"),
        ("Kevin", "Kevin", "Kevin", "res://assets/placeholders/tinkerer_portrait.png"),
        ("Elias", "Elias", "Elias", "res://assets/placeholders/elias_portrait.png"),
        ("Barnaby", "Barnaby", "Barnaby", "res://assets/placeholders/barnaby_portrait.png"),
        ("Note", "Note", "Note", ""),
        ("FoldedNote", "A Folded Note", "A Folded Note", ""),
        ("Echo", "Echo", "Echo", ""),
    ]
    for tech, disp, label, portrait in character_defs:
        ensure_entity(
            "Character",
            tech,
            disp,
            {"speaker_label": label, "portrait_res": portrait},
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

    # 3. Aggregate ALL dialogues into ONE master Skein v10 flow with color-coded frames
    def resolve_speaker_eid(dlg: dict[str, Any], entry: dict[str, Any]) -> str:
        spk = entry.get("speaker_override") or dlg.get("speaker_name") or ""
        portrait = entry.get("portrait_override_path") or dlg.get("portrait_path") or ""
        if spk == "Kevin":
            return existing_by_tech["Kevin"]
        if spk == "The Tinkerer":
            return existing_by_tech["Tinkerer"]
        if spk == "???" and "tinkerer_portrait" in portrait:
            return existing_by_tech["TinkererUnknown"]
        if spk == "Elias" or "elias_portrait" in portrait:
            return existing_by_tech["Elias"]
        if spk == "Barnaby" or "barnaby_portrait" in portrait:
            return existing_by_tech["Barnaby"]
        if spk == "Bucee" or "bucee_portrait" in portrait:
            return existing_by_tech["Bucee"]
        if spk == "A Folded Note":
            return existing_by_tech["FoldedNote"]
        if spk == "Note":
            return existing_by_tech["Note"]
        if spk == "Echo":
            return existing_by_tech["Echo"]
        if spk == "Vera":
            return existing_by_tech["Vera"]
        is_hana = "player_portrait" in portrait
        if spk == "???":
            return existing_by_tech["HanaUnknown" if is_hana else "GliderUnknown"]
        if spk == "Hana" or is_hana:
            return existing_by_tech["Hana"]
        if "tinkerer_portrait" in portrait:
            return existing_by_tech["Tinkerer"]
        return existing_by_tech["Glider"]

    def _find_entry_node_id(nodes: dict[str, Any], edges: dict[str, Any]) -> str | None:
        explicit = [
            (n.get("data", {}).get("startOrder", 0), nid)
            for nid, n in nodes.items()
            if n.get("data", {}).get("isStart")
        ]
        if explicit:
            explicit.sort()
            return explicit[0][1]
        in_deg = {nid: 0 for nid in nodes}
        for e in edges.values():
            dst = e.get("target")
            if dst in in_deg:
                in_deg[dst] += 1
        zero = [
            (n.get("position", {}).get("y", 0), n.get("position", {}).get("x", 0), nid)
            for nid, n in nodes.items()
            if in_deg.get(nid, 0) == 0
        ]
        if zero:
            zero.sort()
            return zero[0][2]
        return next(iter(nodes.keys()), None)

    def _build_tres_section(dlg: dict[str, Any]) -> tuple[dict[str, Any], dict[str, Any], str]:
        did = dlg["dialogue_id"]
        prefix = re.sub(r"[^A-Z0-9]+", "_", did.upper()).strip("_")
        sec_nodes: dict[str, Any] = {}
        sec_edges: dict[str, Any] = {}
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
            if idx == len(dlg["entries"]) - 1:
                data["isEnd"] = True
            sec_nodes[nid] = {
                "id": nid,
                "type": "dialogue",
                "position": {"x": 0, "y": idx * 180},
                "data": data,
            }
        for idx in range(len(node_ids) - 1):
            eid = det_id("edge", f"{did}:{idx}->{idx + 1}")
            sec_edges[eid] = {
                "id": eid,
                "source": node_ids[idx],
                "target": node_ids[idx + 1],
                "sourceHandle": None,
                "targetHandle": None,
                "order": 0,
            }
        return sec_nodes, sec_edges, node_ids[0]

    # Separate existing master flow (if present) vs any legacy standalone flows to migrate
    master_fp = FLOWS_DIR / MASTER_FLOW_FILENAME
    master_flow: dict[str, Any] | None = None
    legacy_flows: list[tuple[Path, dict[str, Any]]] = []
    old_flow_id_to_name: dict[str, str] = {}

    for fid, (fp, fl) in list(flows_map.items()):
        old_flow_id_to_name[fid] = fl.get("name", fid)
        if fl.get("name") == MASTER_FLOW_NAME or fp.name.startswith("lgd-master-script."):
            master_fp = fp
            master_flow = fl
        else:
            legacy_flows.append((fp, fl))

    # Extract sections grouped by section name: section_name -> {nodes, edges, entry_id}
    sections_data: dict[str, dict[str, Any]] = {}

    if master_flow is not None:
        m_nodes = master_flow.get("nodes", {})
        m_edges = master_flow.get("edges", {})
        node_to_sec: dict[str, str] = {}
        for nid, node in m_nodes.items():
            d = node.get("data", {})
            sec_name = d.get("section") or d.get("sectionId") or d.get("flowAlias")
            if sec_name:
                node_to_sec[nid] = str(sec_name)
                sec_bucket = sections_data.setdefault(
                    str(sec_name), {"nodes": {}, "edges": {}, "entry_id": None}
                )
                sec_bucket["nodes"][nid] = node
                if d.get("isSectionStart") or d.get("sectionId"):
                    sec_bucket["entry_id"] = nid
        for eid, edge in m_edges.items():
            sec_name = node_to_sec.get(edge.get("source", ""))
            if sec_name and sec_name in sections_data:
                sections_data[sec_name]["edges"][eid] = edge

    # Merge any legacy standalone flow files (preserving ALL hand-authored edits!)
    files_to_delete: list[Path] = []
    for fp, fl in sorted(legacy_flows, key=lambda p: (p[1].get("order", 0), p[1].get("name", ""))):
        sec_name = fl.get("name", fp.stem)
        files_to_delete.append(fp)
        if sec_name in sections_data:
            continue
        fl_nodes = json.loads(json.dumps(fl.get("nodes", {})))
        fl_edges = json.loads(json.dumps(fl.get("edges", {})))
        # Rewrite call node flowId UUIDs to section names so calls stay inside lgd_master_script
        for node in fl_nodes.values():
            if node.get("type") == "call":
                target_fid = node.get("data", {}).get("flowId")
                if target_fid and target_fid in old_flow_id_to_name:
                    node["data"]["flowId"] = old_flow_id_to_name[target_fid]
        entry_id = _find_entry_node_id(fl_nodes, fl_edges)
        sections_data[sec_name] = {
            "nodes": fl_nodes,
            "edges": fl_edges,
            "entry_id": entry_id,
        }
        stats["flows_added"] += 1

    # Add any missing .tres dialogues as sections (non-destructive: never overwrite existing!)
    for dp in sorted((REPO_ROOT / "resources" / "dialogues").glob("*.tres")):
        dlg = parse_dialogue_tres(dp)
        did = dlg["dialogue_id"]
        if did in sections_data:
            continue
        if not dlg["entries"]:
            continue
        sec_nodes, sec_edges, entry_id = _build_tres_section(dlg)
        sections_data[did] = {
            "nodes": sec_nodes,
            "edges": sec_edges,
            "entry_id": entry_id,
        }
        stats["flows_added"] += 1

    # Rebuild clean, strictly non-overlapping layout grouped inside the 8 color-coded Act frames
    frame_sections_map: dict[str, list[str]] = {f["key"]: [] for f in MASTER_FRAMES}
    for f in MASTER_FRAMES:
        for sec_name in f["sections"]:
            if sec_name in sections_data:
                frame_sections_map[f["key"]].append(sec_name)
    # Place any unmapped future dialogues inside Optional Side Arcs
    known_secs = {s for lst in frame_sections_map.values() for s in lst}
    for sec_name in sorted(sections_data.keys()):
        if sec_name not in known_secs:
            frame_sections_map["optional_side_arcs"].append(sec_name)

    all_nodes: dict[str, Any] = {}
    all_edges: dict[str, Any] = {}
    all_frames: dict[str, Any] = {}
    cur_frame_y = 40
    start_order = 0

    for f_def in MASTER_FRAMES:
        fkey = f_def["key"]
        flabel = f_def["label"]
        fcolor = f_def["color"]
        sec_list = frame_sections_map[fkey]
        if not sec_list:
            continue

        cur_x = 40 + FRAME_PAD_X
        max_sec_h = 0

        for sec_name in sec_list:
            bucket = sections_data[sec_name]
            s_nodes = bucket["nodes"]
            s_edges = bucket["edges"]
            entry_id = bucket["entry_id"] or _find_entry_node_id(s_nodes, s_edges)

            min_x = min(float(n["position"]["x"]) for n in s_nodes.values())
            min_y = min(float(n["position"]["y"]) for n in s_nodes.values())
            max_x = max(float(n["position"]["x"]) for n in s_nodes.values())
            max_y = max(float(n["position"]["y"]) for n in s_nodes.values())

            sec_w = (max_x - min_x) + NODE_BOX_W
            sec_h = (max_y - min_y) + NODE_BOX_H
            offset_x = cur_x - min_x
            offset_y = (cur_frame_y + FRAME_PAD_TOP) - min_y

            for nid, node in s_nodes.items():
                pos = node["position"]
                pos["x"] = round(float(pos["x"]) + offset_x, 2)
                pos["y"] = round(float(pos["y"]) + offset_y, 2)
                d = node.setdefault("data", {})
                d["section"] = sec_name
                d["sectionFrame"] = flabel
                if nid == entry_id:
                    d["sectionId"] = sec_name
                    d["flowAlias"] = sec_name
                    d["isSectionStart"] = True
                    d["isStart"] = True
                    d["startOrder"] = start_order
                    start_order += 1
                else:
                    d.pop("isStart", None)
                    d.pop("startOrder", None)
                    d.pop("sectionId", None)
                    d.pop("flowAlias", None)
                    d.pop("isSectionStart", None)
                all_nodes[nid] = node

            for eid, edge in s_edges.items():
                all_edges[eid] = edge

            cur_x += sec_w + SECTION_GAP_X
            if sec_h > max_sec_h:
                max_sec_h = sec_h

        frame_w = max(480, (cur_x - SECTION_GAP_X) - 40 + FRAME_PAD_X)
        frame_h = max(320, max_sec_h + FRAME_PAD_TOP + FRAME_PAD_BOTTOM)
        frame_id = det_id("frame", f"master:{fkey}")
        all_frames[frame_id] = {
            "id": frame_id,
            "label": flabel,
            "color": fcolor,
            "position": {"x": 40, "y": cur_frame_y},
            "width": round(frame_w, 2),
            "height": round(frame_h, 2),
        }
        cur_frame_y += frame_h + FRAME_GAP_Y

    master_obj: dict[str, Any] = {
        "format": "skein.flow",
        "id": MASTER_FLOW_ID,
        "name": MASTER_FLOW_NAME,
        "linePrefix": "LGD",
        "order": 0,
        "folderId": None,
        "nodes": all_nodes,
        "edges": all_edges,
        "frames": all_frames,
        "comments": master_flow.get("comments", {}) if master_flow else {},
        "tests": master_flow.get("tests", {}) if master_flow else {},
    }

    # Replace flows_map with ONLY the single master flow & delete migrated legacy files
    flows_map.clear()
    flows_map[MASTER_FLOW_ID] = (FLOWS_DIR / MASTER_FLOW_FILENAME, master_obj)
    for old_fp in files_to_delete:
        if old_fp.exists():
            old_fp.unlink()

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
