#!/usr/bin/env python3
"""Auto-generate Wave 0b oracle inventories from the frozen Godot reference worktree.

Generates deterministically (UTF-8 LF, zero wall-clock timestamps):
  1. v2/tests/sim-oracle-tests/fixtures/actions_inventory.json
  2. v2/tests/sim-oracle-tests/fixtures/query_map.json
  3. v2/tests/sim-oracle-tests/fixtures/ui_contract.json
  4. v2/tests/sim-oracle-tests/fixtures/esc_router_truth.json
  5. v2/parity/coverage_summary.json

With --write-manifest, also writes v2/tests/sim-oracle-tests/oracle_manifest.json
pinning commit, fight_core_py.dll SHA-256, aggregate assets/data SHA-256, w_meta,
and SHA-256 digests of every generated fixture.

Usage:
    python -I v2/tools/export_inventories.py --oracle-root ../my-game-oracle
    python -I v2/tools/export_inventories.py --oracle-root ../my-game-oracle --write-manifest
"""
from __future__ import annotations

import argparse
import fnmatch
import hashlib
import itertools
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
FIXTURES_DIR = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "fixtures"
COVERAGE_OUT = REPO_ROOT / "v2" / "parity" / "coverage_summary.json"
MANIFEST_OUT = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "oracle_manifest.json"
DATA_SUMMARY_PATH = FIXTURES_DIR / "data_summary.json"

ORACLE_TAG = "oracle-ref-v1"
FIGHT_CORE_DLL_REL = "bin/windows/fight_core_py.dll"

# Canonical Blueprint §4.4 classification of all 42 src/ui/windows/*.gd files.
WINDOW_FILE_CLASSES: dict[str, tuple[str, str | None]] = {
    # 16 WindowHost side panels
    "character_window.gd": ("window_host_side_panel", "character"),
    "inventory_window.gd": ("window_host_side_panel", "inventory"),
    "relationships_window.gd": ("window_host_side_panel", "relationships"),
    "rankings_window.gd": ("window_host_side_panel", "rankings"),
    "sect_window.gd": ("window_host_side_panel", "sect"),
    "province_window.gd": ("window_host_side_panel", "provinces"),
    "wiki_window.gd": ("window_host_side_panel", "wiki"),
    "codex_window.gd": ("window_host_side_panel", "codex"),
    "quests_window.gd": ("window_host_side_panel", "quests"),
    "news_window.gd": ("window_host_side_panel", "news"),
    "beasts_window.gd": ("window_host_side_panel", "beasts"),
    "market_window.gd": ("window_host_side_panel", "market"),
    "barter_window.gd": ("window_host_side_panel", "barter"),
    "economy_window.gd": ("window_host_side_panel", "economy"),
    "character_finder_window.gd": ("window_host_side_panel", "character_finder"),
    "world_legends_window.gd": ("window_host_side_panel", "world_legends"),
    # 6 FullScreenHost full screens (plus src/ui/dao_do/dao_do_screen.gd = 7)
    "abode_screen.gd": ("full_screen_host", "abode"),
    "tribulation_screen.gd": ("full_screen_host", "tribulation"),
    "succession_screen.gd": ("full_screen_host", "succession"),
    "refining_window.gd": ("full_screen_host", "refining"),
    "talisman_screen.gd": ("full_screen_host", "talismans"),
    "auction_house.gd": ("full_screen_host", "auction"),
    # 8 overlays
    "centre_window.gd": ("overlay", None),
    "god_mode_drawer.gd": ("overlay", None),
    "observer_journal_window.gd": ("overlay", None),
    "perk_picker_overlay.gd": ("overlay", None),
    "places_panel.gd": ("overlay", None),
    "map_context_menu.gd": ("overlay", None),
    "game_menu.gd": ("overlay", None),
    "companion_material_picker.gd": ("overlay", None),
    # 6 components
    "item_card_view.gd": ("component", None),
    "focus_comparison.gd": ("component", None),
    "build_preflight_strip.gd": ("component", None),
    "illustrated.gd": ("component", None),
    "place_land_plate.gd": ("component", None),
    "text_panel.gd": ("component", None),
    # 6 host/helper files
    "window_host.gd": ("host_helper", None),
    "full_screen_host.gd": ("host_helper", None),
    "game_window.gd": ("host_helper", None),
    "window_ui_helpers.gd": ("host_helper", None),
    "wiki_data.gd": ("host_helper", None),
    "non_combat_vfx_fx.gd": ("host_helper", None),
}

# Map map_screen.gd registration expressions to (source_file, fallback_kind).
MAP_SCREEN_EXPR_MAP: dict[str, str] = {
    "CharacterWindow.new()": "src/ui/windows/character_window.gd",
    "InventoryWindow.new()": "src/ui/windows/inventory_window.gd",
    "RelationshipsWindow.new()": "src/ui/windows/relationships_window.gd",
    "RankingsWindow.new()": "src/ui/windows/rankings_window.gd",
    "SectWindow.new()": "src/ui/windows/sect_window.gd",
    "_province": "src/ui/windows/province_window.gd",
    "WikiWindow.new()": "src/ui/windows/wiki_window.gd",
    "CodexWindow.new()": "src/ui/windows/codex_window.gd",
    "_QuestsWindow.new()": "src/ui/windows/quests_window.gd",
    "_NewsWindow.new()": "src/ui/windows/news_window.gd",
    "_beasts_win": "src/ui/windows/beasts_window.gd",
    "_market_win": "src/ui/windows/market_window.gd",
    "_barter_win": "src/ui/windows/barter_window.gd",
    "_economy_win": "src/ui/windows/economy_window.gd",
    "_character_finder_win": "src/ui/windows/character_finder_window.gd",
    "_abode_screen": "src/ui/windows/abode_screen.gd",
    "_dao_do_screen": "src/ui/dao_do/dao_do_screen.gd",
    "_tribulation_screen": "src/ui/windows/tribulation_screen.gd",
    "_succession_screen": "src/ui/windows/succession_screen.gd",
    "_refining_screen": "src/ui/windows/refining_window.gd",
    "_talisman_screen": "src/ui/windows/talisman_screen.gd",
    "_auction_screen": "src/ui/windows/auction_house.gd",
}

ESC_BOOL_KEYS: list[str] = [
    "in_fight",
    "modal_open",
    "tooltip_first",
    "text_input_active",
    "tooltip_open",
    "confirm_armed",
    "result_card_open",
    "card_blocking",
    "banner",
    "running",
    "z7_open",
    "panel_open",
    "places_open",
]
ESC_FOCUS_VALUES: list[str] = ["", "tooltip", "panel", "places", "z7"]


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest().upper()


def sha256_file(path: Path) -> str:
    return sha256_bytes(path.read_bytes())


def read_text(path: Path) -> str:
    return path.read_bytes().decode("utf-8")


def write_json_lf(path: Path, payload: Any, compact_keys: set[str] | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if compact_keys:
        text = json.dumps(payload, indent=2, ensure_ascii=False)
        for key in compact_keys:
            # Collapse integer arrays under designated keys onto one line for compactness.
            pat = re.compile(rf'("{re.escape(key)}": \[)\s*([\d,\s]+?)\s*(\])')
            text = pat.sub(lambda m: f"{m.group(1)}{re.sub(r'\s+', '', m.group(2))}{m.group(3)}", text)
        text += "\n"
    else:
        text = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def strip_gd_comment(line: str) -> str:
    """Strip trailing GDScript '#' comment outside quoted strings."""
    in_quote: str | None = None
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if in_quote is not None:
            if ch == "\\":
                escaped = True
            elif ch == in_quote:
                in_quote = None
        else:
            if ch in ('"', "'"):
                in_quote = ch
            elif ch == "#":
                return line[:idx]
    return line


def _extract_gd_string_array(text: str, const_name: str) -> list[dict[str, str]]:
    pat = re.compile(
        rf"const\s+{re.escape(const_name)}(?:\s*:\s*[A-Za-z0-9_\[\]]+)?\s*:?=\s*\[(.*?)\]",
        re.S,
    )
    match = pat.search(text)
    if match is None:
        raise ValueError(f"Could not find const array {const_name}")
    category = ""
    items: list[dict[str, str]] = []
    for raw_line in match.group(1).splitlines():
        stripped = raw_line.strip()
        if stripped.startswith("#"):
            cat = stripped.lstrip("#").strip()
            if cat:
                category = cat
            continue
        code = strip_gd_comment(raw_line)
        for name in re.findall(r'"([^"]+)"', code):
            entry = {"name": name}
            if category:
                entry["category"] = category
            items.append(entry)
    return items


def build_actions_inventory(oracle_root: Path) -> dict[str, Any]:
    """Parse router actions, turn verbs, god mode ops, and direct UI session calls."""
    router_rel = "src/ui/greybox/map_window_router.gd"
    router_path = oracle_root / router_rel
    router_text = read_text(router_path)
    router_lines = router_text.splitlines()

    table_actions: list[dict[str, Any]] = []
    table_counts: dict[str, int] = {}
    for match in re.finditer(r"const\s+(_ACT_[A-Z0-9_]+)\s*:=\s*\[([^\]]*)\]", router_text, re.S):
        table_name = match.group(1)
        sig_class = table_name.removeprefix("_ACT_")
        start_line = router_text.count("\n", 0, match.start()) + 1
        names = re.findall(r'"([^"]+)"', match.group(2))
        table_counts[table_name] = len(names)
        for act in names:
            table_actions.append({
                "action": act,
                "source": "table",
                "table": table_name,
                "signature_class": sig_class,
                "line": start_line,
            })

    in_match = False
    match_actions: list[dict[str, Any]] = []
    for line_no, raw in enumerate(router_lines, 1):
        code = strip_gd_comment(raw)
        if re.match(r"^\tmatch action:\s*$", code):
            in_match = True
            continue
        if not in_match:
            continue
        if re.match(r"^\t\t_:\s*$", code):
            break
        arm = re.match(r'^\t\t((?:"[^"]+"\s*,?\s*)+):\s*$', code)
        if arm:
            for act in re.findall(r'"([^"]+)"', arm.group(1)):
                match_actions.append({
                    "action": act,
                    "source": "match_arm",
                    "table": None,
                    "signature_class": "CUSTOM",
                    "line": line_no,
                })

    all_router = table_actions + match_actions
    dup_router = sorted(k for k, v in Counter(a["action"] for a in all_router).items() if v > 1)
    if dup_router:
        raise ValueError(f"Duplicate router actions detected: {dup_router}")

    # TurnController verbs
    tc_rel = "src/ui/turn/turn_controller.gd"
    tc_text = read_text(oracle_root / tc_rel)
    turn_verbs: list[dict[str, Any]] = []
    for line_no, raw in enumerate(tc_text.splitlines(), 1):
        m = re.match(r'^const\s+(FOCUS_[A-Z0-9_]+)\s*:=\s*"([^"]+)"', strip_gd_comment(raw))
        if m:
            turn_verbs.append({"const": m.group(1), "verb": m.group(2), "line": line_no})

    # GodMode ops + story seeds across god_mode*.gd
    god_files = sorted((oracle_root / "src" / "gameplay" / "session").glob("god_mode*.gd"))
    god_ops: list[dict[str, str]] = []
    story_seeds: list[str] = []
    for gf in god_files:
        gtxt = read_text(gf)
        if "const _SUPPORTED_OPS" in gtxt:
            god_ops = _extract_gd_string_array(gtxt, "_SUPPORTED_OPS")
        if "const _SUPPORTED_STORY_SEEDS" in gtxt:
            story_seeds = [item["name"] for item in _extract_gd_string_array(gtxt, "_SUPPORTED_STORY_SEEDS")]

    # Direct UI session.run(...) and session.<method>(...) calls
    ui_dir = oracle_root / "src" / "ui"
    direct_run_sites: list[dict[str, Any]] = []
    direct_run_methods: Counter[str] = Counter()
    direct_session_calls: dict[str, list[str]] = {}
    for gd in sorted(ui_dir.rglob("*.gd")):
        rel = gd.relative_to(oracle_root).as_posix()
        for line_no, raw in enumerate(read_text(gd).splitlines(), 1):
            code = strip_gd_comment(raw)
            if not code.strip():
                continue
            for m in re.finditer(r"\b(?:_session|session)\.run\(\s*(?:_session|session)\.([A-Za-z_][A-Za-z0-9_]*)", code):
                method = m.group(1)
                direct_run_methods[method] += 1
                direct_run_sites.append({"method": method, "site": f"{rel}:{line_no}", "code": code.strip()[:160]})
            for m in re.finditer(r"\b(?:_session|session)\.run\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)", code):
                arg = m.group(1)
                if arg not in ("session", "_session"):
                    direct_run_sites.append({"method": f"<indirect:{arg}>", "site": f"{rel}:{line_no}", "code": code.strip()[:160]})
            for m in re.finditer(r"\b(?:_session|session)\.([a-z][A-Za-z0-9_]*)\s*\(", code):
                method = m.group(1)
                if method == "run":
                    continue
                direct_session_calls.setdefault(method, []).append(f"{rel}:{line_no}")

    return {
        "schema_version": 1,
        "router_file": router_rel,
        "router_file_sha256": sha256_file(router_path),
        "turn_controller_file": tc_rel,
        "god_mode_files": [p.relative_to(oracle_root).as_posix() for p in god_files],
        "counts": {
            "router_total": len(all_router),
            "router_table_actions": len(table_actions),
            "router_match_arms": len(match_actions),
            "router_unique": len({a["action"] for a in all_router}),
            "turn_verbs": len(turn_verbs),
            "god_mode_ops": len(god_ops),
            "god_mode_story_seeds": len(story_seeds),
            "direct_session_run_methods": len(direct_run_methods),
            "direct_session_run_sites": len(direct_run_sites),
            "direct_session_call_methods": len(direct_session_calls),
        },
        "router_table_counts": table_counts,
        "router_actions": all_router,
        "turn_verbs": turn_verbs,
        "god_mode_ops": god_ops,
        "god_mode_story_seeds": story_seeds,
        "direct_session_run_methods": dict(sorted(direct_run_methods.items())),
        "direct_session_run_sites": direct_run_sites,
        "direct_session_calls": {
            k: {"count": len(v), "sites": v} for k, v in sorted(direct_session_calls.items())
        },
    }


def _collect_signature(lines: list[str], start_idx: int) -> str:
    """Collect a GDScript func signature up to the closing ':' header."""
    parts = [lines[start_idx].strip()]
    idx = start_idx
    while not parts[-1].endswith(":") and idx + 1 < len(lines) and idx - start_idx < 12:
        idx += 1
        parts.append(strip_gd_comment(lines[idx]).strip())
    return " ".join(p for p in parts if p)


def build_query_map(oracle_root: Path) -> dict[str, Any]:
    """Enumerate all public methods across game_query.gd + sibling query_*.gd and map UI call sites."""
    session_dir = oracle_root / "src" / "gameplay" / "session"
    query_files = [session_dir / "game_query.gd"] + sorted(session_dir.glob("query_*.gd"))

    methods: list[dict[str, Any]] = []
    nested_methods: list[dict[str, Any]] = []
    class_names: dict[str, str] = {}
    file_counts: dict[str, int] = {}

    for qf in query_files:
        rel = qf.relative_to(oracle_root).as_posix()
        txt = read_text(qf)
        m_cls = re.search(r"^class_name\s+(\w+)", txt, re.M)
        cname = m_cls.group(1) if m_cls else qf.stem
        class_names[qf.name] = cname
        lines = txt.splitlines()
        count_here = 0
        for idx, raw in enumerate(lines):
            pub = re.match(r"^(static\s+)?func\s+([A-Za-z][A-Za-z0-9_]*)\s*\(", raw)
            if pub:
                is_static = pub.group(1) is not None
                fn_name = pub.group(2)
                count_here += 1
                methods.append({
                    "name": fn_name,
                    "file": rel,
                    "class_name": cname,
                    "is_static": is_static,
                    "line": idx + 1,
                    "signature": _collect_signature(lines, idx),
                    "ui_call_count": 0,
                    "ui_call_sites": [],
                    "v2_mapping_status": "pending",
                })
                continue
            nested = re.match(r"^\t+(static\s+)?func\s+([A-Za-z][A-Za-z0-9_]*)\s*\(", raw)
            if nested:
                nested_methods.append({
                    "name": nested.group(2),
                    "file": rel,
                    "class_name": cname,
                    "is_static": nested.group(1) is not None,
                    "line": idx + 1,
                    "signature": _collect_signature(lines, idx),
                })
        file_counts[rel] = count_here

    # Scan src/ui/**/*.gd for call sites to GameQuery.<fn>( or sibling <ClassName>.<fn>(
    ui_sites_by_class_fn: dict[tuple[str, str], list[str]] = {}
    target_classes = sorted(set(class_names.values()))
    call_re = re.compile(rf"\b({'|'.join(re.escape(c) for c in target_classes)})\.([A-Za-z][A-Za-z0-9_]*)\s*\(")
    for gd in sorted((oracle_root / "src" / "ui").rglob("*.gd")):
        rel = gd.relative_to(oracle_root).as_posix()
        for line_no, raw in enumerate(read_text(gd).splitlines(), 1):
            code = strip_gd_comment(raw)
            if not code.strip():
                continue
            for m in call_re.finditer(code):
                ui_sites_by_class_fn.setdefault((m.group(1), m.group(2)), []).append(f"{rel}:{line_no}")

    # Also record UI calls to GameQuery.<fn> even if defined on a sibling file via delegation/alias
    used_methods = 0
    unmatched_ui_calls: dict[str, list[str]] = {}
    defined_pairs = {(m["class_name"], m["name"]) for m in methods}
    for m in methods:
        sites = ui_sites_by_class_fn.get((m["class_name"], m["name"]), [])
        m["ui_call_sites"] = sites
        m["ui_call_count"] = len(sites)
        if sites:
            used_methods += 1

    for (cname, fn_name), sites in sorted(ui_sites_by_class_fn.items()):
        if (cname, fn_name) not in defined_pairs:
            unmatched_ui_calls[f"{cname}.{fn_name}"] = sites

    return {
        "schema_version": 1,
        "files_scanned": len(query_files),
        "file_counts": dict(sorted(file_counts.items())),
        "counts": {
            "total_public_methods": len(methods),
            "nested_public_methods": len(nested_methods),
            "methods_called_from_ui": used_methods,
            "methods_unreferenced_by_ui": len(methods) - used_methods,
            "total_ui_call_sites": sum(len(v) for v in ui_sites_by_class_fn.values()),
            "unmatched_ui_calls": len(unmatched_ui_calls),
        },
        "methods": methods,
        "nested_methods": nested_methods,
        "unmatched_ui_calls": unmatched_ui_calls,
    }


def parse_po_file(path: Path) -> dict[str, Any]:
    """Parse a gettext .po file supporting msgctxt, msgid_plural, msgstr[n], and multiline strings."""
    lines = read_text(path).splitlines()
    entries: list[dict[str, Any]] = []
    cur: dict[str, Any] = {}
    mode: str | None = None

    def _flush() -> None:
        nonlocal cur, mode
        if "msgid" in cur:
            entries.append(cur)
        cur = {}
        mode = None

    for raw in lines:
        s = raw.strip()
        if not s:
            _flush()
            continue
        if s.startswith("#"):
            continue
        if s.startswith("msgctxt "):
            if "msgid" in cur:
                _flush()
            cur["msgctxt"] = json.loads(s[8:])
            mode = "msgctxt"
        elif s.startswith("msgid_plural "):
            cur["msgid_plural"] = json.loads(s[13:])
            mode = "msgid_plural"
        elif s.startswith("msgid "):
            if "msgid" in cur:
                _flush()
            cur["msgid"] = json.loads(s[6:])
            mode = "msgid"
        elif s.startswith("msgstr "):
            cur["msgstr"] = json.loads(s[7:])
            mode = "msgstr"
        elif s.startswith("msgstr["):
            m = re.match(r"^msgstr\[(\d+)\]\s+(.*)$", s)
            if m:
                idx = m.group(1)
                cur.setdefault("msgstr_plural", {})[idx] = json.loads(m.group(2))
                mode = f"msgstr_plural:{idx}"
        elif s.startswith('"') and mode is not None:
            chunk = json.loads(s)
            if mode.startswith("msgstr_plural:"):
                idx = mode.split(":", 1)[1]
                cur["msgstr_plural"][idx] += chunk
            else:
                cur[mode] += chunk
    _flush()

    real = [e for e in entries if e.get("msgid", "") != ""]
    keys: set[tuple[str, str]] = set()
    bare_ids: set[str] = set()
    empty_keys: list[str] = []
    msgctxt_count = 0
    plural_count = 0
    duplicate_ctx_ids: list[str] = []

    for e in real:
        ctx = e.get("msgctxt", "")
        mid = e["msgid"]
        if ctx:
            msgctxt_count += 1
        key = (ctx, mid)
        if key in keys:
            duplicate_ctx_ids.append(f"{ctx}::{mid}" if ctx else mid)
        keys.add(key)
        bare_ids.add(mid)
        if "msgid_plural" in e:
            plural_count += 1
            forms = e.get("msgstr_plural", {})
            if not forms or any(str(v) == "" for v in forms.values()):
                empty_keys.append(mid)
        else:
            if e.get("msgstr", "") == "":
                empty_keys.append(mid)

    return {
        "file": path.name,
        "sha256": sha256_file(path),
        "total_entries": len(real),
        "unique_msgids": len(bare_ids),
        "unique_ctx_msgids": len(keys),
        "msgctxt_entries": msgctxt_count,
        "plural_entries": plural_count,
        "missing_translations": len(empty_keys),
        "empty_translation_keys": sorted(empty_keys),
        "duplicate_ctx_msgids": sorted(duplicate_ctx_ids),
        "_keys": keys,
    }


def _extract_gd_window_kind(path: Path) -> str | None:
    txt = read_text(path)
    m = re.search(r'^func\s+kind\s*\([^)]*\)\s*->\s*String\s*:\s*\n?\s*return\s+"([^"]+)"', txt, re.M)
    if m:
        return m.group(1)
    return None


def _parse_map_screen_array(lines: list[str], marker: str) -> tuple[int, list[str]]:
    for idx, raw in enumerate(lines):
        if marker in raw:
            items: list[str] = []
            j = idx + 1
            while j < len(lines) and "]:" not in lines[j]:
                code = strip_gd_comment(lines[j]).strip().rstrip(",")
                if code:
                    items.append(code)
                j += 1
            return idx + 1, items
    raise ValueError(f"Could not locate {marker!r} in map_screen.gd")


def build_ui_contract(oracle_root: Path) -> dict[str, Any]:
    """Generate UI contract from map_screen.gd, all 42 windows/*.gd files, and .po catalogs."""
    map_screen_rel = "src/ui/greybox/map_screen.gd"
    ms_path = oracle_root / map_screen_rel
    ms_lines = read_text(ms_path).splitlines()

    win_line, win_exprs = _parse_map_screen_array(ms_lines, "for w_reg in [")
    fs_line, fs_exprs = _parse_map_screen_array(ms_lines, "for fs_reg in [")

    obs_reg_line: int | None = None
    for idx, raw in enumerate(ms_lines, 1):
        if "register_observer_windows(" in strip_gd_comment(raw):
            obs_reg_line = idx
            break
    if obs_reg_line is None:
        raise ValueError("Could not locate register_observer_windows() call in map_screen.gd")

    window_host_regs: list[dict[str, Any]] = []
    for expr in win_exprs:
        if expr not in MAP_SCREEN_EXPR_MAP:
            raise ValueError(f"Unmapped WindowHost registration expression: {expr!r}")
        src_rel = MAP_SCREEN_EXPR_MAP[expr]
        kind = _extract_gd_window_kind(oracle_root / src_rel)
        window_host_regs.append({
            "kind": kind,
            "expr": expr,
            "source_file": src_rel,
            "registration_line": win_line,
            "via": "map_screen.gd:_win.register",
        })
    window_host_regs.append({
        "kind": "world_legends",
        "expr": "WorldLegendsWindow",
        "source_file": "src/ui/windows/world_legends_window.gd",
        "registration_line": obs_reg_line,
        "via": "map_window_router.gd:register_observer_windows",
    })

    full_screen_regs: list[dict[str, Any]] = []
    for expr in fs_exprs:
        if expr not in MAP_SCREEN_EXPR_MAP:
            raise ValueError(f"Unmapped FullScreenHost registration expression: {expr!r}")
        src_rel = MAP_SCREEN_EXPR_MAP[expr]
        kind = _extract_gd_window_kind(oracle_root / src_rel)
        full_screen_regs.append({
            "kind": kind,
            "expr": expr,
            "source_file": src_rel,
            "registration_line": fs_line,
            "via": "map_screen.gd:_full.register",
        })

    # Classify all 42 src/ui/windows/*.gd files
    win_dir = oracle_root / "src" / "ui" / "windows"
    actual_files = sorted(p.name for p in win_dir.glob("*.gd"))
    expected_files = sorted(WINDOW_FILE_CLASSES.keys())
    if actual_files != expected_files:
        missing = sorted(set(actual_files) - set(expected_files))
        extra = sorted(set(expected_files) - set(actual_files))
        raise ValueError(f"src/ui/windows/*.gd classification mismatch: missing={missing}, extra={extra}")

    classified_files: list[dict[str, Any]] = []
    class_counts: Counter[str] = Counter()
    for fname in actual_files:
        fpath = win_dir / fname
        txt = read_text(fpath)
        cls_match = re.search(r"^class_name\s+(\w+)", txt, re.M)
        ext_match = re.search(r"^extends\s+(\w+)", txt, re.M)
        role, expected_kind = WINDOW_FILE_CLASSES[fname]
        detected_kind = _extract_gd_window_kind(fpath) or expected_kind
        class_counts[role] += 1
        classified_files.append({
            "file": f"src/ui/windows/{fname}",
            "class_name": cls_match.group(1) if cls_match else None,
            "extends": ext_match.group(1) if ext_match else None,
            "classification": role,
            "kind": detected_kind,
            "line_count": len(txt.splitlines()),
        })

    # Parse PO files
    po_dir = oracle_root / "assets" / "l10n" / "ui"
    po_en = parse_po_file(po_dir / "en.po")
    po_vi = parse_po_file(po_dir / "vi.po")
    po_zh = parse_po_file(po_dir / "zh_CN.po")
    en_keys = po_en.pop("_keys")
    vi_keys = po_vi.pop("_keys")
    zh_keys = po_zh.pop("_keys")

    en_missing_in_vi = len(en_keys - vi_keys)
    vi_extra_vs_en = len(vi_keys - en_keys)
    en_missing_in_zh = len(en_keys - zh_keys)
    zh_extra_vs_en = len(zh_keys - en_keys)

    if po_en["missing_translations"] != 0 or po_vi["missing_translations"] != 0:
        raise ValueError("Strict en/vi PO gate failed: empty translation(s) found")
    if en_missing_in_vi != 0 or vi_extra_vs_en != 0:
        raise ValueError(f"Strict en/vi key parity failed: en-vi={en_missing_in_vi}, vi-en={vi_extra_vs_en}")

    l10n_summary = {
        "en": {
            **po_en,
            "strict_zero_missing": True,
            "missing_vs_en": 0,
            "extra_vs_en": 0,
        },
        "vi": {
            **po_vi,
            "strict_zero_missing": True,
            "missing_vs_en": en_missing_in_vi,
            "extra_vs_en": vi_extra_vs_en,
        },
        "zh_CN": {
            **po_zh,
            "strict_zero_missing": False,
            "beta_allowlist": True,
            "missing_vs_en": en_missing_in_zh,
            "extra_vs_en": zh_extra_vs_en,
        },
    }

    # Summarize ui_windows.json layout constants
    ui_windows_cfg = json.loads(read_text(oracle_root / "assets" / "data" / "ui_windows.json"))
    ui_windows_summary = {
        "history_max": ui_windows_cfg.get("history_max"),
        "outliner_pins_max": ui_windows_cfg.get("outliner_pins_max"),
        "refusal_seconds": ui_windows_cfg.get("refusal_seconds"),
        "compact_width": ui_windows_cfg.get("compact_width"),
        "panel_share": ui_windows_cfg.get("panel_share"),
        "width_override_kinds": sorted(ui_windows_cfg.get("widths", {}).keys() - {"_doc"}),
    }

    return {
        "schema_version": 1,
        "map_screen_file": map_screen_rel,
        "counts": {
            "window_host_registered": len(window_host_regs),
            "full_screen_host_registered": len(full_screen_regs),
            "total_routed_kinds": len(window_host_regs) + len(full_screen_regs),
            "window_gd_files_total": len(classified_files),
            "window_gd_by_class": dict(sorted(class_counts.items())),
            "esc_router_truth_rows": (1 << len(ESC_BOOL_KEYS)) * len(ESC_FOCUS_VALUES),
        },
        "window_host": window_host_regs,
        "full_screen_host": full_screen_regs,
        "windows_files": classified_files,
        "ui_windows_config": ui_windows_summary,
        "l10n": l10n_summary,
        "esc_router_truth_fixture": "v2/tests/sim-oracle-tests/fixtures/esc_router_truth.json",
    }


def _eval_gd_esc_expr(expr: str, state: dict[str, Any]) -> Any:
    """Evaluate a safe restricted GDScript expression used in esc_router.gd."""
    expr = expr.strip()
    ternary = re.match(r'^"([^"]+)"\s+if\s+(.+)\s+else\s+"([^"]+)"$', expr)
    if ternary:
        cond = _eval_gd_esc_expr(ternary.group(2), state)
        return ternary.group(1) if cond else ternary.group(3)
    if expr.startswith('"') and expr.endswith('"'):
        return expr[1:-1]
    eq = re.match(r'^str\(s\.get\("([a-z0-9_]+)",\s*""\)\)\s*==\s*"([^"]*)"$', expr)
    if eq:
        return str(state.get(eq.group(1), "")) == eq.group(2)
    b = re.match(r'^bool\(s\.get\("([a-z0-9_]+)",\s*(true|false)\)\)$', expr)
    if b:
        default = b.group(2) == "true"
        return bool(state.get(b.group(1), default))
    raise ValueError(f"Unsupported esc_router.gd expression: {expr!r}")


def _parse_esc_router_body(esc_path: Path) -> list[tuple[int, str]]:
    """Parse static func pick(s: Dictionary) -> String: into (indent_tabs, code) lines."""
    lines = read_text(esc_path).splitlines()
    in_pick = False
    body: list[tuple[int, str]] = []
    for raw in lines:
        code = strip_gd_comment(raw).rstrip()
        if not code.strip():
            continue
        if re.match(r"^static func pick\(", code):
            in_pick = True
            continue
        if in_pick:
            if not code.startswith("\t"):
                break
            tabs = len(code) - len(code.lstrip("\t"))
            body.append((tabs, code.lstrip("\t")))
    if not body:
        raise ValueError(f"Could not parse pick() body from {esc_path}")
    return body


def _exec_esc_block(body: list[tuple[int, str]], start: int, base_indent: int, state: dict[str, Any]) -> str | None:
    i = start
    n = len(body)
    while i < n:
        tabs, stmt = body[i]
        if tabs < base_indent:
            break
        if tabs > base_indent:
            i += 1
            continue
        if stmt.startswith("if ") and stmt.endswith(":"):
            cond = _eval_gd_esc_expr(stmt[3:-1], state)
            if cond:
                res = _exec_esc_block(body, i + 1, base_indent + 1, state)
                if res is not None:
                    return res
            i += 1
            while i < n and body[i][0] > base_indent:
                i += 1
            continue
        if stmt.startswith("match ") and stmt.endswith(":"):
            m_arg = re.match(r'^match\s+str\(s\.get\("([a-z0-9_]+)",\s*""\)\):$', stmt)
            if not m_arg:
                raise ValueError(f"Unsupported match header in esc_router.gd: {stmt!r}")
            val = str(state.get(m_arg.group(1), ""))
            i += 1
            while i < n and body[i][0] >= base_indent + 1:
                atabs, astmt = body[i]
                if atabs == base_indent + 1 and astmt.startswith('"') and astmt.endswith('":'):
                    arm_val = astmt[1:-2]
                    if arm_val == val:
                        res = _exec_esc_block(body, i + 1, base_indent + 2, state)
                        if res is not None:
                            return res
                i += 1
            continue
        if stmt.startswith("return "):
            return str(_eval_gd_esc_expr(stmt[7:], state))
        raise ValueError(f"Unsupported statement in esc_router.gd: {stmt!r}")
    return None


def _esc_pick_reference(s: dict[str, Any]) -> str:
    """Independent reference mirror of EscRouter.pick() for cross-checking."""
    if bool(s.get("in_fight", False)):
        return "settings"
    if bool(s.get("modal_open", False)):
        return "modal"
    if bool(s.get("tooltip_first", False)):
        if str(s.get("focus", "")) == "tooltip":
            return "tooltip"
        if bool(s.get("text_input_active", False)):
            return "text_blur"
        if bool(s.get("tooltip_open", False)):
            return "tooltip"
        if bool(s.get("confirm_armed", False)):
            return "confirm"
        if bool(s.get("result_card_open", False)):
            return "result_card"
        return "exit"
    if str(s.get("focus", "")) == "tooltip":
        return "tooltip"
    if bool(s.get("text_input_active", False)):
        return "text_blur"
    focus = str(s.get("focus", ""))
    if focus == "panel":
        return "panel"
    if focus == "places":
        return "places"
    if focus == "z7":
        return "card" if bool(s.get("card_blocking", False)) else "z7"
    if bool(s.get("banner", False)):
        return "banner"
    if bool(s.get("confirm_armed", False)):
        return "confirm"
    if bool(s.get("tooltip_open", False)):
        return "tooltip"
    if bool(s.get("running", False)):
        return "stop"
    if bool(s.get("z7_open", False)):
        return "card" if bool(s.get("card_blocking", False)) else "z7"
    if bool(s.get("panel_open", False)):
        return "panel"
    if bool(s.get("places_open", False)):
        return "places"
    if bool(s.get("text_input_active", False)):
        return "text_blur"
    return "menu"


def build_esc_router_truth(oracle_root: Path) -> dict[str, Any]:
    """Generate the full 40,960-row EscRouter truth table directly from esc_router.gd."""
    esc_rel = "src/ui/hud/esc_router.gd"
    esc_path = oracle_root / esc_rel
    body = _parse_esc_router_body(esc_path)

    raw_outcomes: list[str] = []
    for mask in range(1 << len(ESC_BOOL_KEYS)):
        state: dict[str, Any] = {
            key: bool((mask >> bit) & 1) for bit, key in enumerate(ESC_BOOL_KEYS)
        }
        for focus in ESC_FOCUS_VALUES:
            state["focus"] = focus
            parsed_out = _exec_esc_block(body, 0, 1, state)
            ref_out = _esc_pick_reference(state)
            if parsed_out is None:
                raise ValueError(f"esc_router.gd returned None for state={state}")
            if parsed_out != ref_out:
                raise ValueError(
                    f"EscRouter drift! esc_router.gd={parsed_out!r} vs reference={ref_out!r} for {state}"
                )
            raw_outcomes.append(parsed_out)

    outcomes = sorted(set(raw_outcomes))
    outcome_to_idx = {name: idx for idx, name in enumerate(outcomes)}
    rows = [outcome_to_idx[name] for name in raw_outcomes]
    counts = dict(sorted(Counter(raw_outcomes).items()))

    return {
        "schema_version": 1,
        "source_file": esc_rel,
        "source_sha256": sha256_file(esc_path),
        "encoding": "rows[bool_mask * len(focus_values) + focus_index] -> index into outcomes; bit i of bool_mask is bool_keys[i]",
        "bool_keys": ESC_BOOL_KEYS,
        "focus_values": ESC_FOCUS_VALUES,
        "outcomes": outcomes,
        "row_count": len(rows),
        "outcome_counts": counts,
        "rows": rows,
    }


def build_coverage_summary(oracle_root: Path) -> dict[str, Any]:
    """Auto-discover all *_test.gd suites under tests/ and map them via docs/code-map.json."""
    tests_dir = oracle_root / "tests"
    cm_path = oracle_root / "docs" / "code-map.json"
    cm = json.loads(read_text(cm_path))

    # Build (system_id, normalized test_dir/glob) list
    sys_patterns: list[tuple[str, str]] = []
    for sys_obj in cm.get("systems", []):
        sid = sys_obj["id"]
        for td in sys_obj.get("test_dirs", []):
            sys_patterns.append((sid, td.replace("\\", "/").rstrip("/")))

    test_files = sorted(
        (p for p in tests_dir.rglob("*_test.gd") if p.is_file()),
        key=lambda p: p.relative_to(oracle_root).as_posix(),
    )

    suites: list[dict[str, Any]] = []
    by_suite_kind: Counter[str] = Counter()
    by_system_bucket: Counter[str] = Counter()
    unmapped_files: list[str] = []
    total_test_funcs = 0

    for tf in test_files:
        rel = tf.relative_to(oracle_root).as_posix()
        parts = rel.split("/")
        suite_kind = parts[1] if len(parts) > 2 else "other"
        dir_bucket = "/".join(parts[1:-1]) if len(parts) > 2 else parts[1]
        by_suite_kind[suite_kind] += 1

        txt = read_text(tf)
        test_funcs = len(re.findall(r"^func\s+test_[A-Za-z0-9_]*\s*\(", txt, re.M))
        total_test_funcs += test_funcs

        matched_systems = sorted({
            sid
            for sid, pat in sys_patterns
            if (
                fnmatch.fnmatch(rel, pat)
                if ("*" in pat or "?" in pat)
                else (rel == pat or rel.startswith(pat + "/"))
            )
        })
        in_code_map = bool(matched_systems)
        if in_code_map:
            bucket = matched_systems[0]
        else:
            bucket = f"unmapped:{dir_bucket}"
            unmapped_files.append(rel)
        by_system_bucket[bucket] += 1

        suites.append({
            "path": rel,
            "suite_kind": suite_kind,
            "dir_bucket": dir_bucket,
            "system_bucket": bucket,
            "matched_systems": matched_systems,
            "in_code_map": in_code_map,
            "test_func_count": test_funcs,
            "status": "pending",
        })

    return {
        "schema_version": 1,
        "code_map_source": "docs/code-map.json",
        "counts": {
            "total_files": len(suites),
            "total_test_funcs": total_test_funcs,
            "mapped_in_code_map": len(suites) - len(unmapped_files),
            "unmapped_in_code_map": len(unmapped_files),
            "by_suite_kind": dict(sorted(by_suite_kind.items())),
        },
        "by_system_bucket": dict(sorted(by_system_bucket.items())),
        "unmapped_files": unmapped_files,
        "suites": suites,
    }


def write_oracle_manifest(oracle_root: Path, out_path: Path) -> dict[str, Any]:
    """Build and write oracle_manifest.json pinning git commit, DLL, data, and all fixtures."""
    commit = subprocess.check_output(
        ["git", "-C", str(oracle_root), "rev-parse", "HEAD"],
        text=True,
        encoding="utf-8",
    ).strip()
    dll_path = oracle_root / FIGHT_CORE_DLL_REL
    if not dll_path.is_file():
        raise FileNotFoundError(f"Missing {dll_path}")

    data_summary = json.loads(read_text(DATA_SUMMARY_PATH))
    discovered_fixtures = sorted(
        (p for p in FIXTURES_DIR.iterdir() if p.is_file() and p.suffix in {".json", ".jsonl"}),
        key=lambda p: p.name,
    )
    required_fixtures = {
        "data_summary.json",
        "actions_inventory.json",
        "query_map.json",
        "ui_contract.json",
        "esc_router_truth.json",
        "primitives_vectors.json",
        "combat_vectors.json",
        "combat_dll_fuzz_200.jsonl",
        "state_census.json",
        "y200_prestate.json",
        "step_replay_deltas.json",
        "action_vectors.json",
        "soak_envelope.json",
        "vfx_census.json",
    }
    present_names = {p.name for p in discovered_fixtures}
    missing_fixtures = sorted(required_fixtures - present_names)
    if missing_fixtures:
        raise FileNotFoundError(f"Missing required Wave 0b fixture(s): {', '.join(missing_fixtures)}")
    if not COVERAGE_OUT.is_file():
        raise FileNotFoundError(f"Missing coverage summary: {COVERAGE_OUT}")

    fixture_paths = [*discovered_fixtures, COVERAGE_OUT]
    fixtures: dict[str, dict[str, Any]] = {}
    for fp in sorted(fixture_paths, key=lambda p: p.resolve().relative_to(REPO_ROOT.resolve()).as_posix()):
        rel = fp.resolve().relative_to(REPO_ROOT.resolve()).as_posix()
        fixtures[rel] = {
            "sha256": sha256_file(fp),
            "size_bytes": fp.stat().st_size,
        }

    manifest = {
        "schema_version": 1,
        "tag": ORACLE_TAG,
        "commit": commit,
        "fight_core_py_dll_path": FIGHT_CORE_DLL_REL,
        "fight_core_py_dll_sha256": sha256_file(dll_path),
        "assets_data_file_count": data_summary["total_files"],
        "assets_data_sha256": data_summary["assets_data_sha256"],
        "assets_data_sha256_algorithm": data_summary["assets_data_sha256_algorithm"],
        "w_meta": data_summary["w_meta"],
        "env": {"TTD_DISABLE_DATA_CACHE": "1"},
        "deviations_file": "v2/tests/sim-oracle-tests/oracle_deviations.json",
        "fixtures": fixtures,
    }
    write_json_lf(out_path, manifest)
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export Wave 0b oracle inventories.")
    parser.add_argument(
        "--oracle-root",
        type=Path,
        default=DEFAULT_ORACLE_ROOT,
        help="Path to pinned read-only my-game-oracle worktree.",
    )
    parser.add_argument(
        "--write-manifest",
        action="store_true",
        help="Also write/update v2/tests/sim-oracle-tests/oracle_manifest.json.",
    )
    parser.add_argument(
        "--manifest-only",
        action="store_true",
        help="Only refresh oracle_manifest.json from existing fixtures on disk.",
    )
    args = parser.parse_args(argv)
    oracle_root = args.oracle_root.resolve()

    if args.manifest_only:
        manifest = write_oracle_manifest(oracle_root, MANIFEST_OUT)
        print(
            f"oracle_manifest: commit={manifest['commit'][:12]}, "
            f"fixtures={len(manifest['fixtures'])}, agg_sha256={manifest['assets_data_sha256']}"
        )
        return 0

    actions = build_actions_inventory(oracle_root)
    write_json_lf(FIXTURES_DIR / "actions_inventory.json", actions)

    query_map = build_query_map(oracle_root)
    write_json_lf(FIXTURES_DIR / "query_map.json", query_map)

    esc_truth = build_esc_router_truth(oracle_root)
    write_json_lf(FIXTURES_DIR / "esc_router_truth.json", esc_truth, compact_keys={"rows"})

    ui_contract = build_ui_contract(oracle_root)
    write_json_lf(FIXTURES_DIR / "ui_contract.json", ui_contract)

    coverage = build_coverage_summary(oracle_root)
    write_json_lf(COVERAGE_OUT, coverage)

    print(
        f"actions_inventory: router={actions['counts']['router_total']} "
        f"(tables={actions['counts']['router_table_actions']}, match={actions['counts']['router_match_arms']}), "
        f"turn={actions['counts']['turn_verbs']}, god={actions['counts']['god_mode_ops']}, "
        f"direct_run={actions['counts']['direct_session_run_methods']} ({actions['counts']['direct_session_run_sites']} sites)"
    )
    print(
        f"query_map: public_methods={query_map['counts']['total_public_methods']} "
        f"(nested={query_map['counts']['nested_public_methods']}), "
        f"ui_called={query_map['counts']['methods_called_from_ui']}, "
        f"ui_sites={query_map['counts']['total_ui_call_sites']}"
    )
    print(
        f"ui_contract: WindowHost={ui_contract['counts']['window_host_registered']}, "
        f"FullScreenHost={ui_contract['counts']['full_screen_host_registered']}, "
        f"window_gd={ui_contract['counts']['window_gd_files_total']}, "
        f"po=(en={ui_contract['l10n']['en']['total_entries']}, "
        f"vi={ui_contract['l10n']['vi']['total_entries']}, "
        f"zh_CN={ui_contract['l10n']['zh_CN']['total_entries']}, "
        f"zh_missing_vs_en={ui_contract['l10n']['zh_CN']['missing_vs_en']})"
    )
    print(f"esc_router_truth: rows={esc_truth['row_count']}, outcomes={len(esc_truth['outcomes'])}")
    print(
        f"coverage_summary: suites={coverage['counts']['total_files']}, "
        f"test_funcs={coverage['counts']['total_test_funcs']}, "
        f"mapped={coverage['counts']['mapped_in_code_map']}, "
        f"unmapped={coverage['counts']['unmapped_in_code_map']}"
    )

    if args.write_manifest:
        manifest = write_oracle_manifest(oracle_root, MANIFEST_OUT)
        print(
            f"oracle_manifest: commit={manifest['commit'][:12]}, "
            f"fixtures={len(manifest['fixtures'])}, agg_sha256={manifest['assets_data_sha256']}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
