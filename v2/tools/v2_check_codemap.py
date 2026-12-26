"""`v2/code-map.json` validation and deterministic `v2/code-map.md` rendering
extracted from `v2_check.py`."""
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
CODE_MAP_JSON = V2_ROOT / "code-map.json"
CODE_MAP_MD = V2_ROOT / "code-map.md"
GODOT_CODE_MAP_JSON = REPO_ROOT / "docs" / "code-map.json"

REQUIRED_CRATE_KEYS = ("name", "kind", "layer", "path", "direct_deps", "owns", "godot_systems", "notes")
REQUIRED_JS_KEYS = ("name", "kind", "path", "owns", "godot_systems", "notes")


def _read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def _is_non_empty_str(val: Any) -> bool:
    return isinstance(val, str) and bool(val.strip())


def _is_str_list(val: Any) -> bool:
    return isinstance(val, list) and all(_is_non_empty_str(x) for x in val)


def _load_active_godot_system_ids() -> set[str]:
    if not GODOT_CODE_MAP_JSON.is_file():
        return set()
    data = json.loads(_read_text(GODOT_CODE_MAP_JSON))
    cut = set()
    if CODE_MAP_JSON.is_file():
        v2_data = json.loads(_read_text(CODE_MAP_JSON))
        if isinstance(v2_data.get("cut_systems"), dict):
            cut = set(v2_data["cut_systems"].keys())
    return {
        s["id"]
        for s in data.get("systems", [])
        if isinstance(s, dict) and _is_non_empty_str(s.get("id")) and s["id"] not in cut
    }


def validate_code_map(data: Any) -> list[str]:
    """Validate v2/code-map.json structure and cross-references (no AST parsing)."""
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["v2/code-map.json root must be a JSON object"]
    if data.get("schema_version") != 1:
        errors.append(f"schema_version must be 1, got {data.get('schema_version')!r}")

    crates = data.get("crates")
    js_packages = data.get("js_packages")
    godot_systems = data.get("godot_systems")
    cut_systems = data.get("cut_systems", {})

    if not isinstance(crates, list) or not crates:
        errors.append("crates must be a non-empty list")
        return errors
    if not isinstance(js_packages, list) or not js_packages:
        errors.append("js_packages must be a non-empty list")
        return errors
    if not isinstance(godot_systems, dict) or not godot_systems:
        errors.append("godot_systems must be a non-empty object")
        return errors
    if not isinstance(cut_systems, dict):
        errors.append("cut_systems must be an object when present")
        cut_systems = {}

    known_targets: set[str] = set()
    crate_names: set[str] = set()
    lib_count = 0
    leaf_count = 0
    crate_sys_refs: list[tuple[str, str]] = []

    for idx, entry in enumerate(crates):
        if not isinstance(entry, dict):
            errors.append(f"crates[{idx}] must be an object")
            continue
        for key in REQUIRED_CRATE_KEYS:
            if key not in entry:
                errors.append(f"crates[{idx}] missing key '{key}'")
        name = entry.get("name")
        if not _is_non_empty_str(name):
            errors.append(f"crates[{idx}].name must be a non-empty string")
            continue
        if name in known_targets:
            errors.append(f"duplicate target name '{name}'")
        known_targets.add(name)
        crate_names.add(name)
        kind = entry.get("kind")
        if kind == "lib":
            lib_count += 1
        elif kind == "leaf":
            leaf_count += 1
        else:
            errors.append(f"crate '{name}' kind must be 'lib' or 'leaf', got {kind!r}")
        if not _is_non_empty_str(entry.get("path")) or not str(entry["path"]).startswith("v2/"):
            errors.append(f"crate '{name}' path must start with 'v2/'")
        if not _is_str_list(entry.get("direct_deps")):
            errors.append(f"crate '{name}' direct_deps must be a list of strings")
        if not _is_str_list(entry.get("owns")):
            errors.append(f"crate '{name}' owns must be a list of strings")
        if not _is_str_list(entry.get("godot_systems")):
            errors.append(f"crate '{name}' godot_systems must be a list of strings")
        else:
            for sys_id in entry["godot_systems"]:
                crate_sys_refs.append((name, sys_id))

    if lib_count != 9 or leaf_count != 5:
        errors.append(f"expected 9 lib crates and 5 leaf crates, got {lib_count} libs and {leaf_count} leaves")

    for entry in crates:
        if not isinstance(entry, dict) or not _is_non_empty_str(entry.get("name")):
            continue
        for dep in entry.get("direct_deps", []):
            if dep not in crate_names:
                errors.append(f"crate '{entry['name']}' references unknown direct_dep '{dep}'")
        if entry["name"] == "napi-steam" and entry.get("direct_deps"):
            errors.append("napi-steam must have zero sim-* / crate dependencies")

    for idx, entry in enumerate(js_packages):
        if not isinstance(entry, dict):
            errors.append(f"js_packages[{idx}] must be an object")
            continue
        for key in REQUIRED_JS_KEYS:
            if key not in entry:
                errors.append(f"js_packages[{idx}] missing key '{key}'")
        name = entry.get("name")
        if not _is_non_empty_str(name):
            errors.append(f"js_packages[{idx}].name must be a non-empty string")
            continue
        if name in known_targets:
            errors.append(f"duplicate target name '{name}'")
        known_targets.add(name)
        if entry.get("kind") not in ("app", "package"):
            errors.append(f"js package '{name}' kind must be 'app' or 'package'")
        if not _is_non_empty_str(entry.get("path")) or not str(entry["path"]).startswith("v2/"):
            errors.append(f"js package '{name}' path must start with 'v2/'")
        if not _is_str_list(entry.get("godot_systems")):
            errors.append(f"js package '{name}' godot_systems must be a list of strings")
        else:
            for sys_id in entry["godot_systems"]:
                crate_sys_refs.append((name, sys_id))

    sys_keys = list(godot_systems.keys())
    if sys_keys != sorted(sys_keys):
        errors.append("godot_systems keys must be sorted alphabetically")

    for owner, sys_id in crate_sys_refs:
        if sys_id not in godot_systems:
            errors.append(f"target '{owner}' references unmapped godot system '{sys_id}'")
        elif isinstance(godot_systems[sys_id], list) and owner not in godot_systems[sys_id]:
            errors.append(f"target '{owner}' lists godot system '{sys_id}', but godot_systems['{sys_id}'] omits '{owner}'")

    for sys_id, targets in godot_systems.items():
        if sys_id in cut_systems:
            errors.append(f"godot system '{sys_id}' cannot be in both godot_systems and cut_systems")
        if not _is_str_list(targets) or not targets:
            errors.append(f"godot_systems['{sys_id}'] must be a non-empty list of target names")
            continue
        if targets != sorted(set(targets)):
            errors.append(f"godot_systems['{sys_id}'] must be unique and sorted")
        for target in targets:
            if target not in known_targets:
                errors.append(f"godot_systems['{sys_id}'] references unknown target '{target}'")

    active_godot = _load_active_godot_system_ids()
    if active_godot:
        missing = sorted(active_godot - set(godot_systems.keys()))
        extra = sorted(set(godot_systems.keys()) - active_godot)
        if missing:
            errors.append(f"missing active Godot system ID(s): {', '.join(missing)}")
        if extra:
            errors.append(f"unknown Godot system ID(s) vs docs/code-map.json: {', '.join(extra)}")

    return errors


def _md_codes(items: list[str], empty: str = "—") -> str:
    return ", ".join(f"`{item}`" for item in items) if items else empty


def _esc_md(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def render_code_map_md(data: dict[str, Any]) -> str:
    """Deterministically render v2/code-map.md from v2/code-map.json."""
    crates = data["crates"]
    js_packages = data["js_packages"]
    godot_systems = data["godot_systems"]
    cut_systems = data.get("cut_systems", {})
    libs = sum(1 for c in crates if c["kind"] == "lib")
    leaves = sum(1 for c in crates if c["kind"] == "leaf")

    lines = [
        "# v2 Code Map",
        "",
        "<!-- Generated from v2/code-map.json by `python -I v2/tools/v2_check.py --sync-code-map`. Do not edit by hand. -->",
        "",
        "Machine-readable source of truth: [`code-map.json`](code-map.json).",
        "",
        f"- **Rust workspace:** {libs} lib crates + {leaves} thin leaves = {len(crates)} members",
        f"- **JS workspace:** {len(js_packages)} apps/packages",
        f"- **Active Godot systems mapped:** {len(godot_systems)} ({len(cut_systems)} cut/parked)",
        "- **Regenerate:** `python -I v2/tools/v2_check.py --sync-code-map`",
        "",
        "## Rust Workspace (9 Lib Crates + 5 Thin Leaves)",
        "",
        "| Crate | Layer | Path | Direct Deps | Owns | Godot Systems | Notes |",
        "|---|---|---|---|---|---|---|",
    ]
    for c in crates:
        flags = []
        if c.get("pure"):
            flags.append("PURE")
        if c.get("locked"):
            flags.append("LOCKED")
        if c.get("default_member") is False:
            flags.append("excluded-default")
        note = c["notes"]
        if flags:
            note = f"[{', '.join(flags)}] {note}"
        lines.append(
            f"| `{_esc_md(c['name'])}` | {_esc_md(c['layer'])} | `{_esc_md(c['path'])}` "
            f"| {_md_codes(c['direct_deps'])} | {_md_codes(c['owns'])} "
            f"| {_md_codes(c['godot_systems'])} | {_esc_md(note)} |"
        )

    lines.extend([
        "",
        "## JS Workspace (Apps & Packages)",
        "",
        "| Name | Kind | Path | Owns | Godot Systems | Notes |",
        "|---|---|---|---|---|---|",
    ])
    for p in js_packages:
        lines.append(
            f"| `{_esc_md(p['name'])}` | {_esc_md(p['kind'])} | `{_esc_md(p['path'])}` "
            f"| {_md_codes(p['owns'])} | {_md_codes(p['godot_systems'])} | {_esc_md(p['notes'])} |"
        )

    lines.extend([
        "",
        "## Active Godot System ID -> v2 Target Mapping",
        "",
        "| Godot System ID | v2 Targets |",
        "|---|---|",
    ])
    for sys_id in sorted(godot_systems.keys()):
        lines.append(f"| `{_esc_md(sys_id)}` | {_md_codes(godot_systems[sys_id])} |")

    if cut_systems:
        lines.extend([
            "",
            "## Cut / Parked Systems",
            "",
            "| Godot System ID | Reason |",
            "|---|---|",
        ])
        for sys_id in sorted(cut_systems.keys()):
            lines.append(f"| `{_esc_md(sys_id)}` | {_md_codes([]) if cut_systems[sys_id] is None else _esc_md(str(cut_systems[sys_id]))} |")

    return "\n".join(lines) + "\n"


def sync_code_map() -> int:
    if not CODE_MAP_JSON.is_file():
        print(f"ERROR: missing {CODE_MAP_JSON}", file=sys.stderr)
        return 1
    try:
        data = json.loads(_read_text(CODE_MAP_JSON))
    except json.JSONDecodeError as exc:
        print(f"ERROR: invalid JSON in v2/code-map.json: {exc}", file=sys.stderr)
        return 1
    errors = validate_code_map(data)
    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1
    CODE_MAP_MD.write_text(render_code_map_md(data), encoding="utf-8", newline="\n")
    print(f"Synced {CODE_MAP_MD.resolve().relative_to(REPO_ROOT.resolve()).as_posix()} from v2/code-map.json")
    return 0
