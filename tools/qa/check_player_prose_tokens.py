#!/usr/bin/env python3
"""Lint player-facing talisman prose for leaked internal formula/debug tokens.

Scans:
  - `assets/data/crafting_talismans.json`
  - `assets/data/l10n/*/crafting_talismans.json` (plus required 12-talisman `desc` parity across active locales)
  - `src/gameplay/session/query_talismans.gd` string literals

Exits:
  0 on clean data
  1 on violations, missing locale coverage, or unreadable/invalid files
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Iterable

REPO_ROOT = Path(__file__).resolve().parents[2]
REQUIRED_ACTIVE_LOCALES: tuple[str, ...] = ("en", "vi", "zh_CN")
QUERY_TALISMANS_REL = Path("src") / "gameplay" / "session" / "query_talismans.gd"

PROSE_KEYS = frozenset(
    {
        "name",
        "name_en",
        "desc",
        "summary",
        "title",
        "label",
        "hint",
        "sourcing_hint",
        "text",
    }
)

FORBIDDEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("indexed_var", re.compile(r"[A-Z]_[a-z]+\[")),
    ("layer_token", re.compile(r"\bW\d+_[a-z]+")),
    ("coeff_assign", re.compile(r"\bc=\d")),
    ("zero_qi_num", re.compile(r"\b0-[Qq]i\b")),
    ("zero_qi_word", re.compile(r"\bzero-qi\b", re.IGNORECASE)),
    ("ward_more_token", re.compile(r"\bward_more\b")),
    ("zero_sp_token", re.compile(r"\b0-spiritual-power\b", re.IGNORECASE)),
)

GDSCRIPT_FORBIDDEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("indexed_var", re.compile(r"[A-Z]_[a-z]+\[")),
    ("layer_token", re.compile(r"\bW\d+_[a-z]+")),
    ("ward_more_token", re.compile(r"\bward_more\b")),
    ("zero_qi_num", re.compile(r"\b0-[Qq]i\b")),
    ("zero_sp_token", re.compile(r"\b0-spiritual-power\b", re.IGNORECASE)),
    ("rarity_debug_tag", re.compile(r"\(R[0-9]+ ")),
)


def _active_locales(root: Path) -> list[str]:
    locales: list[str] = list(REQUIRED_ACTIVE_LOCALES)
    cfg_path = root / "assets" / "data" / "l10n_config.json"
    if cfg_path.is_file():
        try:
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            for loc in cfg.get("enabled_locales", []):
                if isinstance(loc, str) and loc and loc not in locales:
                    locales.append(loc)
        except (OSError, json.JSONDecodeError):
            pass
    return locales


def _target_files(root: Path) -> list[Path]:
    files: list[Path] = [root / "assets" / "data" / "crafting_talismans.json"]
    l10n_dir = root / "assets" / "data" / "l10n"
    if l10n_dir.is_dir():
        files.extend(sorted(l10n_dir.glob("*/crafting_talismans.json")))
    return files


def _iter_prose_fields(node: object, path: str = "") -> Iterable[tuple[str, str]]:
    if isinstance(node, dict):
        for k, v in node.items():
            if k in {"_doc", "art_spec", "fight_payload", "utility_spec", "phu_bao"}:
                continue
            child_path = f"{path}.{k}" if path else str(k)
            if isinstance(v, str):
                if k in PROSE_KEYS:
                    yield child_path, v
            elif isinstance(v, (dict, list)):
                yield from _iter_prose_fields(v, child_path)
    elif isinstance(node, list):
        for idx, item in enumerate(node):
            item_id = ""
            if isinstance(item, dict) and isinstance(item.get("id"), str) and item["id"]:
                item_id = item["id"]
            label = f"{path}[{item_id or idx}]"
            yield from _iter_prose_fields(item, label)


def _scan_file(file_path: Path, root: Path) -> tuple[int, list[str]]:
    rel = file_path.relative_to(root).as_posix()
    if not file_path.is_file():
        return 0, [f"{rel} | <file> | missing_file | file not found"]
    try:
        data = json.loads(file_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return 0, [f"{rel} | <file> | invalid_json | {exc}"]

    fields_checked = 0
    violations: list[str] = []
    for json_path, text in _iter_prose_fields(data):
        fields_checked += 1
        for rule_name, pattern in FORBIDDEN_PATTERNS:
            for m in pattern.finditer(text):
                snippet = text if len(text) <= 120 else text[:117] + "..."
                violations.append(
                    f"{rel} | {json_path} | {rule_name} | match={m.group(0)!r} | {snippet}"
                )
    return fields_checked, violations


def _check_sidecar_desc_coverage(root: Path) -> tuple[int, list[str]]:
    base_path = root / "assets" / "data" / "crafting_talismans.json"
    base_rel = base_path.relative_to(root).as_posix()
    if not base_path.is_file():
        return 0, [f"{base_rel} | <file> | missing_file | file not found"]
    try:
        base_data = json.loads(base_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return 0, [f"{base_rel} | <file> | invalid_json | {exc}"]

    base_ids: list[str] = [
        str(entry["id"])
        for entry in base_data.get("talismans", [])
        if isinstance(entry, dict) and isinstance(entry.get("id"), str) and entry["id"].strip()
    ]
    violations: list[str] = []
    if len(base_ids) < 12:
        violations.append(
            f"{base_rel} | talismans | incomplete_base_catalog | expected >= 12 base talisman IDs, found {len(base_ids)}"
        )

    checked = 0
    for loc in _active_locales(root):
        sidecar_path = root / "assets" / "data" / "l10n" / loc / "crafting_talismans.json"
        rel = sidecar_path.relative_to(root).as_posix()
        if not sidecar_path.is_file():
            violations.append(f"{rel} | <file> | missing_locale_sidecar | required active locale '{loc}' sidecar missing")
            continue
        try:
            sidecar_data = json.loads(sidecar_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            violations.append(f"{rel} | <file> | invalid_json | {exc}")
            continue
        records = sidecar_data.get("records")
        if not isinstance(records, dict):
            violations.append(f"{rel} | records | missing_records_map | sidecar missing 'records' object")
            continue
        for tid in base_ids:
            checked += 1
            rec = records.get(tid)
            if not isinstance(rec, dict):
                violations.append(f"{rel} | records.{tid} | missing_talisman_record | base talisman ID missing in '{loc}'")
                continue
            desc = rec.get("desc")
            if not isinstance(desc, str) or not desc.strip():
                violations.append(f"{rel} | records.{tid}.desc | empty_talisman_desc | non-empty 'desc' required in '{loc}'")
    return checked, violations


def _iter_gdscript_string_literals(source: str) -> Iterable[tuple[int, str]]:
    """Yield (1-based line_number, decoded_literal_text) for every string literal in GDScript source."""
    i = 0
    n = len(source)
    line = 1
    while i < n:
        ch = source[i]
        if ch == "\n":
            line += 1
            i += 1
            continue
        if ch == "#":
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            start_line = line
            is_triple = source[i : i + 3] == quote * 3
            if is_triple:
                i += 3
                buf: list[str] = []
                while i < n:
                    if source[i : i + 3] == quote * 3:
                        i += 3
                        break
                    if source[i] == "\\" and i + 1 < n:
                        nxt = source[i + 1]
                        if nxt == "\n":
                            line += 1
                        buf.append(nxt)
                        i += 2
                        continue
                    if source[i] == "\n":
                        line += 1
                    buf.append(source[i])
                    i += 1
                yield start_line, "".join(buf)
                continue
            i += 1
            buf = []
            while i < n:
                c = source[i]
                if c == quote:
                    i += 1
                    break
                if c == "\\" and i + 1 < n:
                    nxt = source[i + 1]
                    if nxt == "\n":
                        line += 1
                    buf.append(nxt)
                    i += 2
                    continue
                if c == "\n":
                    line += 1
                    i += 1
                    break
                buf.append(c)
                i += 1
            yield start_line, "".join(buf)
            continue
        i += 1


def _scan_gdscript_literals(file_path: Path, root: Path) -> tuple[int, list[str]]:
    rel = file_path.relative_to(root).as_posix()
    if not file_path.is_file():
        return 0, [f"{rel} | <file> | missing_file | file not found"]
    try:
        source = file_path.read_text(encoding="utf-8")
    except OSError as exc:
        return 0, [f"{rel} | <file> | read_error | {exc}"]

    literals_checked = 0
    violations: list[str] = []
    for line_no, literal in _iter_gdscript_string_literals(source):
        literals_checked += 1
        for rule_name, pattern in GDSCRIPT_FORBIDDEN_PATTERNS:
            for m in pattern.finditer(literal):
                snippet = literal if len(literal) <= 120 else literal[:117] + "..."
                violations.append(
                    f"{rel}:{line_no} | <string_literal> | {rule_name} | match={m.group(0)!r} | {snippet}"
                )
    return literals_checked, violations


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    targets = _target_files(REPO_ROOT)
    total_fields = 0
    all_violations: list[str] = []

    for fp in targets:
        n_fields, file_violations = _scan_file(fp, REPO_ROOT)
        total_fields += n_fields
        all_violations.extend(file_violations)

    sidecar_checked, sidecar_violations = _check_sidecar_desc_coverage(REPO_ROOT)
    all_violations.extend(sidecar_violations)

    gd_path = REPO_ROOT / QUERY_TALISMANS_REL
    gd_literals, gd_violations = _scan_gdscript_literals(gd_path, REPO_ROOT)
    all_violations.extend(gd_violations)

    if all_violations:
        print(
            f"FAIL: {len(all_violations)} violation(s) found across "
            f"{len(targets)} JSON file(s) ({total_fields} prose fields), "
            f"{sidecar_checked} locale sidecar desc checks, and "
            f"{gd_literals} GDScript string literals in {QUERY_TALISMANS_REL.as_posix()}:"
        )
        for v in all_violations:
            print(f"  - {v}")
        return 1

    print(
        f"PASS: 0 violations across {len(targets)} JSON file(s) "
        f"({total_fields} prose fields), {sidecar_checked} locale sidecar desc checks, "
        f"and {gd_literals} GDScript string literals in {QUERY_TALISMANS_REL.as_posix()}."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
