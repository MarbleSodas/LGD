#!/usr/bin/env python3
"""Generate a compact, deterministic Godot 4 architecture index (docs/PROJECT_INDEX.md).

Parses project.godot, GDScript (.gd), scenes (.tscn), data resources (.tres),
Skein narrative flows, and GUT tests using only the Python standard library.

Usage:
    python tools/generate_project_index.py
    python tools/generate_project_index.py --check
    python tools/generate_project_index.py --output docs/PROJECT_INDEX.md
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys
from collections import defaultdict
from dataclasses import dataclass, field


ROOT = pathlib.Path(__file__).resolve().parent.parent
SKIP_DIRS = {".git", ".godot", ".opencode", "addons", "art_review", "__pycache__"}


@dataclass
class ProjectConfig:
    name: str = ""
    main_scene: str = ""
    features: str = ""
    viewport: str = ""
    autoloads: list[tuple[str, str]] = field(default_factory=list)
    input_actions: list[str] = field(default_factory=list)
    layer_names_2d: list[tuple[str, str]] = field(default_factory=list)


@dataclass
class ScriptInfo:
    rel_path: str
    res_path: str
    class_name: str = ""
    extends: str = ""
    signals: list[str] = field(default_factory=list)
    enums: list[str] = field(default_factory=list)
    exports: list[str] = field(default_factory=list)
    public_funcs: list[str] = field(default_factory=list)
    preloads: list[str] = field(default_factory=list)
    attached_scenes: list[str] = field(default_factory=list)


@dataclass
class SceneInfo:
    rel_path: str
    res_path: str
    root_name: str = ""
    root_type: str = ""
    root_script: str = ""
    child_scripts: list[tuple[str, str]] = field(default_factory=list)
    subscenes: list[tuple[str, str]] = field(default_factory=list)
    connections: list[tuple[str, str, str, str]] = field(default_factory=list)


@dataclass
class ResourceInfo:
    rel_path: str
    script_class: str = ""
    summary: dict[str, str] = field(default_factory=dict)


def should_skip(path: pathlib.Path) -> bool:
    return any(part in SKIP_DIRS for part in path.relative_to(ROOT).parts)


def to_res_path(path: pathlib.Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def parse_project_godot(path: pathlib.Path) -> ProjectConfig:
    cfg = ProjectConfig()
    if not path.exists():
        return cfg

    section = ""
    viewport_w = ""
    viewport_h = ""

    for raw_line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw_line.strip()
        if not line or line.startswith(";"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue

        if section == "application":
            if line.startswith("config/name="):
                cfg.name = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("run/main_scene="):
                cfg.main_scene = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("config/features="):
                cfg.features = line.split("=", 1)[1].strip()
        elif section == "display":
            if line.startswith("window/size/viewport_width="):
                viewport_w = line.split("=", 1)[1].strip()
            elif line.startswith("window/size/viewport_height="):
                viewport_h = line.split("=", 1)[1].strip()
        elif section == "autoload" and "=" in line:
            name, val = line.split("=", 1)
            val = val.strip().strip('"').lstrip("*")
            cfg.autoloads.append((name.strip(), val))
        elif section == "input":
            m = re.match(r"^([A-Za-z0-9_]+)=\{$", line)
            if m:
                cfg.input_actions.append(m.group(1))
        elif section == "layer_names" and "=" in line:
            k, v = line.split("=", 1)
            if k.startswith("2d_physics/"):
                cfg.layer_names_2d.append((k.split("/", 1)[1].strip(), v.strip().strip('"')))

    if viewport_w and viewport_h:
        cfg.viewport = f"{viewport_w}x{viewport_h}"
    return cfg


def _clean_signature(sig: str) -> str:
    sig = re.sub(r"\s+", " ", sig).strip()
    sig = sig.rstrip(":").strip()
    return sig


def _md_cell(text: str) -> str:
    return text.replace("|", "\\|")


def parse_gdscript(path: pathlib.Path) -> ScriptInfo:
    rel = path.relative_to(ROOT).as_posix()
    info = ScriptInfo(rel_path=rel, res_path=to_res_path(path))
    lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()

    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i]
        stripped = raw.strip()

        # Only inspect top-level declarations (no leading indentation)
        if not raw.startswith((" ", "\t")) and stripped and not stripped.startswith("#"):
            if m := re.match(r"^class_name\s+([A-Za-z_]\w*)", stripped):
                info.class_name = m.group(1)
            elif m := re.match(r'^extends\s+([^\s#]+)', stripped):
                info.extends = m.group(1).strip('"')
            elif m := re.match(r"^signal\s+([A-Za-z_]\w*(?:\([^)]*\))?)", stripped):
                info.signals.append(m.group(1))
            elif m := re.match(r"^enum\s+([A-Za-z_]\w*)", stripped):
                info.enums.append(m.group(1))
            elif stripped.startswith("@export"):
                m = re.search(r"\bvar\s+([A-Za-z_]\w*(?:\s*:\s*[A-Za-z_][\w\[\]\.]*)?)", stripped)
                if m:
                    info.exports.append(re.sub(r"\s+", " ", m.group(1)))
            elif re.match(r"^(?:static\s+)?func\s+", stripped):
                sig_parts = [stripped]
                # Handle multiline function signatures until closing ':'
                while not sig_parts[-1].split("#", 1)[0].rstrip().endswith(":") and i + 1 < n:
                    i += 1
                    sig_parts.append(lines[i].strip())
                full_sig = " ".join(p.split("#", 1)[0].strip() for p in sig_parts)
                m = re.match(r"^((?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(.*?\)(?:\s*->\s*[^:]+)?)\s*:", full_sig)
                if m:
                    func_name = m.group(2)
                    if not func_name.startswith("_"):
                        cleaned = _clean_signature(m.group(1))
                        cleaned = re.sub(r"^func\s+", "", cleaned)
                        info.public_funcs.append(cleaned)

        # Capture preload/load references anywhere in file
        for pm in re.finditer(r'(?:preload|load)\(\s*"(res://[^"]+)"\s*\)', raw):
            target = pm.group(1)
            if target not in info.preloads:
                info.preloads.append(target)

        i += 1

    return info


def parse_tscn(path: pathlib.Path) -> SceneInfo:
    rel = path.relative_to(ROOT).as_posix()
    info = SceneInfo(rel_path=rel, res_path=to_res_path(path))
    text = path.read_text(encoding="utf-8", errors="ignore")

    ext_resources: dict[str, tuple[str, str]] = {}
    for m in re.finditer(r'^\[ext_resource\s+([^\]]+)\]', text, re.M):
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', m.group(1)))
        res_id = attrs.get("id", "")
        res_type = attrs.get("type", "")
        res_path = attrs.get("path", "")
        if res_id and res_path:
            ext_resources[res_id] = (res_type, res_path)

    # Parse [node ...] blocks
    current_node_name = ""
    current_is_root = False
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("[node "):
            attrs = dict(re.findall(r'(\w+)="([^"]*)"', stripped))
            node_name = attrs.get("name", "")
            node_type = attrs.get("type", "")
            parent = attrs.get("parent", None)
            inst_m = re.search(r'instance=ExtResource\("([^"]+)"\)', stripped)

            current_node_name = node_name
            current_is_root = parent is None

            if current_is_root:
                info.root_name = node_name
                info.root_type = node_type
                if inst_m and inst_m.group(1) in ext_resources:
                    info.root_type = f"instance({ext_resources[inst_m.group(1)][1]})"
            elif inst_m and inst_m.group(1) in ext_resources:
                sub_path = ext_resources[inst_m.group(1)][1]
                node_path = node_name if parent == "." else f"{parent}/{node_name}"
                info.subscenes.append((node_path, sub_path))

        elif stripped.startswith("[connection "):
            attrs = dict(re.findall(r'(\w+)="([^"]*)"', stripped))
            sig = attrs.get("signal", "")
            src = attrs.get("from", "")
            dst = attrs.get("to", "")
            method = attrs.get("method", "")
            if sig and method:
                info.connections.append((src, sig, dst, method))
            current_node_name = ""
            current_is_root = False

        elif stripped.startswith("["):
            current_node_name = ""
            current_is_root = False

        elif current_node_name and stripped.startswith("script = ExtResource("):
            sm = re.search(r'ExtResource\("([^"]+)"\)', stripped)
            if sm and sm.group(1) in ext_resources:
                script_path = ext_resources[sm.group(1)][1]
                if current_is_root:
                    info.root_script = script_path
                else:
                    info.child_scripts.append((current_node_name, script_path))

    return info


def parse_tres(path: pathlib.Path) -> ResourceInfo:
    rel = path.relative_to(ROOT).as_posix()
    info = ResourceInfo(rel_path=rel)
    text = path.read_text(encoding="utf-8", errors="ignore")

    header_m = re.search(r'^\[gd_resource\s+([^\]]+)\]', text, re.M)
    if header_m:
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', header_m.group(1)))
        info.script_class = attrs.get("script_class", attrs.get("type", ""))

    ext_resources: dict[str, str] = {}
    for m in re.finditer(r'^\[ext_resource\s+([^\]]+)\]', text, re.M):
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', m.group(1)))
        if "id" in attrs and "path" in attrs:
            ext_resources[attrs["id"]] = attrs["path"]

    interesting_keys = {
        "id",
        "item_id",
        "quest_id",
        "dialogue_id",
        "display_name",
        "title",
        "category",
        "scene",
        "next_quest",
    }

    in_resource = False
    for line in text.splitlines():
        stripped = line.strip()
        if stripped == "[resource]":
            in_resource = True
            continue
        if stripped.startswith("[") and in_resource:
            break
        if not in_resource or "=" not in stripped:
            continue

        k, v = [p.strip() for p in stripped.split("=", 1)]
        if k in interesting_keys:
            ext_m = re.match(r'^ExtResource\("([^"]+)"\)$', v)
            if ext_m and ext_m.group(1) in ext_resources:
                info.summary[k] = ext_resources[ext_m.group(1)]
            else:
                info.summary[k] = v.strip('"')

    return info


def parse_skein_flows() -> list[tuple[str, str]]:
    flows_dir = ROOT / "narrative" / "lgd.skein" / "flows"
    if not flows_dir.exists():
        return []
    results: list[tuple[str, str]] = []
    for p in sorted(flows_dir.glob("*.json")):
        title = p.stem
        try:
            data = json.loads(p.read_text(encoding="utf-8", errors="ignore"))
            if isinstance(data, dict):
                title = data.get("name") or data.get("title") or data.get("id") or title
        except Exception:
            pass
        results.append((p.name, str(title)))
    return results


def group_script(rel_path: str) -> str:
    parts = rel_path.split("/")
    if rel_path.startswith("scripts/autoloads/"):
        return "Autoloads"
    if rel_path.startswith("scripts/components/"):
        return "Components"
    if rel_path.startswith("scripts/systems/"):
        return "Systems"
    if rel_path.startswith("scripts/resources/"):
        return "Resource Classes"
    if rel_path.startswith("scripts/skein/"):
        return "Narrative (Skein)"
    if rel_path.startswith("scripts/rat/"):
        return "Rat Assistant & AI"
    if rel_path.startswith("scripts/npc/") or rel_path.startswith("scripts/npcs/"):
        return "NPCs & AI"
    if rel_path.startswith("scripts/buildings/"):
        return "Buildings"
    if rel_path.startswith("scripts/world/"):
        return "World"
    if rel_path.startswith("scripts/debug/"):
        return "Debug"
    if parts[0] == "scripts":
        return "Core Scripts"
    if parts[0] == "scenes":
        return "Scene Scripts"
    if parts[0] == "ui":
        return "UI Scripts"
    return "Other Scripts"


def generate_markdown() -> str:
    cfg = parse_project_godot(ROOT / "project.godot")

    gd_files = sorted(
        p for p in ROOT.rglob("*.gd") if p.is_file() and not should_skip(p)
    )
    tscn_files = sorted(
        p for p in ROOT.rglob("*.tscn") if p.is_file() and not should_skip(p)
    )
    tres_files = sorted(
        p for p in (ROOT / "resources").rglob("*.tres") if p.is_file() and not should_skip(p)
    ) if (ROOT / "resources").exists() else []

    scripts_by_res: dict[str, ScriptInfo] = {}
    test_scripts: list[ScriptInfo] = []

    for p in gd_files:
        info = parse_gdscript(p)
        if info.rel_path.startswith("test/"):
            test_scripts.append(info)
        else:
            scripts_by_res[info.res_path] = info

    scenes: list[SceneInfo] = []
    for p in tscn_files:
        s_info = parse_tscn(p)
        scenes.append(s_info)
        if s_info.root_script in scripts_by_res:
            scripts_by_res[s_info.root_script].attached_scenes.append(s_info.rel_path)
        for _, cs in s_info.child_scripts:
            if cs in scripts_by_res and s_info.rel_path not in scripts_by_res[cs].attached_scenes:
                scripts_by_res[cs].attached_scenes.append(s_info.rel_path)

    resources = [parse_tres(p) for p in tres_files]
    skein_flows = parse_skein_flows()

    out: list[str] = []
    out.append("# LGD Project Index")
    out.append("")
    out.append("> Auto-generated by `python tools/generate_project_index.py`. Do not edit manually; re-run after structural changes.")
    out.append("")

    # 1. Overview
    out.append("## 1. Project Overview")
    out.append("")
    out.append(f"- **Project:** `{cfg.name}` ({cfg.features})")
    out.append(f"- **Main Scene:** `{cfg.main_scene}`")
    if cfg.viewport:
        out.append(f"- **Viewport:** `{cfg.viewport}`")
    out.append(
        f"- **Codebase Scale (excl. `addons/`):** "
        f"`{len(scripts_by_res)}` runtime `.gd` scripts, `{len(test_scripts)}` test `.gd` scripts, "
        f"`{len(scenes)}` `.tscn` scenes, `{len(resources)}` data `.tres` resources, `{len(skein_flows)}` Skein flows."
    )
    if cfg.input_actions:
        out.append(f"- **Input Actions:** {', '.join(f'`{a}`' for a in cfg.input_actions)}")
    if cfg.layer_names_2d:
        layers = ", ".join(f"{k}=`{v}`" for k, v in cfg.layer_names_2d)
        out.append(f"- **2D Physics Layers:** {layers}")
    out.append("")

    # 2. Autoloads
    out.append("## 2. Autoloads (Global Singletons)")
    out.append("")
    out.append("| Singleton | Script | Signals | Public API (Key Methods) |")
    out.append("|---|---|---|---|")
    for name, res_path in cfg.autoloads:
        s = scripts_by_res.get(res_path)
        if s:
            sigs = ", ".join(f"`{sig}`" for sig in s.signals) if s.signals else "—"
            funcs = ", ".join(f"`{f}`" for f in s.public_funcs[:12])
            if len(s.public_funcs) > 12:
                funcs += f" *(+{len(s.public_funcs) - 12} more)*"
            funcs = funcs or "—"
            out.append(f"| `{name}` | `{s.rel_path}` | {_md_cell(sigs)} | {_md_cell(funcs)} |")
        else:
            out.append(f"| `{name}` | `{res_path}` | — | *(addon/external)* |")
    out.append("")

    # 3. Runtime Scripts by Domain
    out.append("## 3. Runtime GDScript Map")
    out.append("")
    grouped: dict[str, list[ScriptInfo]] = defaultdict(list)
    for s in sorted(scripts_by_res.values(), key=lambda x: x.rel_path):
        grouped[group_script(s.rel_path)].append(s)

    group_order = [
        "Autoloads",
        "Core Scripts",
        "Systems",
        "Components",
        "Resource Classes",
        "Buildings",
        "Rat Assistant & AI",
        "NPCs & AI",
        "Narrative (Skein)",
        "World",
        "Scene Scripts",
        "UI Scripts",
        "Debug",
        "Other Scripts",
    ]

    for gname in group_order:
        items = grouped.get(gname)
        if not items:
            continue
        out.append(f"### {gname}")
        out.append("")
        for s in items:
            header_bits = [f"`{s.rel_path}`"]
            if s.class_name:
                header_bits.append(f"**class `{s.class_name}`**")
            if s.extends:
                header_bits.append(f"extends `{s.extends}`")
            out.append(f"- {' — '.join(header_bits)}")
            if s.attached_scenes:
                sc_list = ", ".join(f"`{sc}`" for sc in sorted(s.attached_scenes))
                out.append(f"  - Scenes: {sc_list}")
            if s.signals:
                out.append(f"  - Signals: {', '.join(f'`{sig}`' for sig in s.signals)}")
            if s.enums:
                out.append(f"  - Enums: {', '.join(f'`{e}`' for e in s.enums)}")
            if s.exports:
                out.append(f"  - Exports: {', '.join(f'`{ex}`' for ex in s.exports)}")
            if s.public_funcs:
                out.append(f"  - Methods: {', '.join(f'`{fn}`' for fn in s.public_funcs)}")
            if s.preloads:
                out.append(f"  - Loads: {', '.join(f'`{pl}`' for pl in s.preloads)}")
        out.append("")

    # 4. Scene Wiring Map
    out.append("## 4. Scene (`.tscn`) Wiring Map")
    out.append("")
    out.append("| Scene | Root | Script(s) | Sub-scenes | Signal Connections |")
    out.append("|---|---|---|---|---|")
    for sc in scenes:
        root_col = f"`{sc.root_name}` ({sc.root_type})" if sc.root_type else f"`{sc.root_name}`"
        script_bits = []
        if sc.root_script:
            script_bits.append(f"`{sc.root_script.removeprefix('res://')}`")
        for node_name, sp in sc.child_scripts:
            script_bits.append(f"{node_name}: `{sp.removeprefix('res://')}`")
        scripts_col = ", ".join(script_bits) if script_bits else "—"

        sub_col = ", ".join(
            f"{np} → `{sp.removeprefix('res://')}`" for np, sp in sc.subscenes
        ) or "—"
        conn_col = ", ".join(
            f"`{src}.{sig}` → `{dst}.{meth}`" for src, sig, dst, meth in sc.connections
        ) or "—"

        out.append(f"| `{sc.rel_path}` | {root_col} | {scripts_col} | {sub_col} | {conn_col} |")
    out.append("")

    # 5. Data Resources & Narrative
    out.append("## 5. Data Resources (`resources/`) & Narrative")
    out.append("")
    res_groups: dict[str, list[ResourceInfo]] = defaultdict(list)
    for r in resources:
        parts = r.rel_path.split("/")
        bucket = parts[1] if len(parts) > 2 else "root"
        res_groups[bucket].append(r)

    for bucket in sorted(res_groups.keys()):
        out.append(f"### `resources/{bucket}/`")
        out.append("")
        for r in res_groups[bucket]:
            cls_tag = f" (`{r.script_class}`)" if r.script_class else ""
            details = ", ".join(f"{k}=`{v}`" for k, v in r.summary.items())
            suffix = f" — {details}" if details else ""
            out.append(f"- `{r.rel_path}`{cls_tag}{suffix}")
        out.append("")

    if skein_flows:
        out.append("### Narrative Flows (`narrative/lgd.skein/flows/`)")
        out.append("")
        for fname, title in skein_flows:
            out.append(f"- `{fname}` — {title}")
        out.append("")

    # 6. Tests & Tooling
    out.append("## 6. Tests & Tooling")
    out.append("")
    out.append("- **Test runner:** GUT (`.gutconfig.json` -> `res://test/unit`)")
    out.append("- **Linter:** `.gdlintrc`")
    if test_scripts:
        out.append(f"- **Unit tests ({len(test_scripts)}):** " + ", ".join(f"`{t.rel_path}`" for t in test_scripts))

    docs_files = sorted(
        p.relative_to(ROOT).as_posix()
        for p in (ROOT / "docs").rglob("*.md")
        if p.is_file() and p.name != "PROJECT_INDEX.md"
    ) if (ROOT / "docs").exists() else []
    if docs_files:
        out.append("- **Docs:** " + ", ".join(f"`{d}`" for d in docs_files))

    tool_scripts = sorted(
        p.relative_to(ROOT).as_posix()
        for p in (ROOT / "tools").rglob("*.py")
        if p.is_file() and not should_skip(p)
    ) if (ROOT / "tools").exists() else []
    if tool_scripts:
        out.append("- **Python Tools:** " + ", ".join(f"`{t}`" for t in tool_scripts))
    out.append("")

    return "\n".join(out)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Godot project architecture index.")
    parser.add_argument(
        "--output",
        default="docs/PROJECT_INDEX.md",
        help="Output path relative to repo root (default: docs/PROJECT_INDEX.md)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Check whether the existing index matches the generated output without writing.",
    )
    parser.add_argument(
        "--stdout",
        action="store_true",
        help="Print generated markdown to stdout instead of writing a file.",
    )
    args = parser.parse_args()

    content = generate_markdown()

    if args.stdout:
        sys.stdout.write(content)
        return 0

    out_path = (ROOT / args.output).resolve()
    if args.check:
        if not out_path.exists():
            print(f"MISSING: {out_path}", file=sys.stderr)
            return 1
        existing = out_path.read_text(encoding="utf-8")
        if existing != content:
            print(f"OUT OF DATE: {out_path} — run `python tools/generate_project_index.py`", file=sys.stderr)
            return 1
        print(f"UP TO DATE: {out_path}")
        return 0

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(content, encoding="utf-8", newline="\n")
    print(f"Generated {out_path} ({len(content.splitlines())} lines, {len(content.encode('utf-8'))} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
