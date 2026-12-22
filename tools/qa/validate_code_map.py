#!/usr/bin/env python3
"""Validate docs/code-map.json, keep docs/code-map.md in sync, and look up code dirs.

Usage:
  python -I tools/qa/validate_code_map.py --check
  python -I tools/qa/validate_code_map.py --write-md   # alias: --sync-md
  python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/tribulation [--json]
"""

from __future__ import annotations

import argparse
import glob as glob_mod
import json
import sys
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
CODE_MAP_JSON_REL = "docs/code-map.json"
CODE_MAP_MD_REL = "docs/code-map.md"

# Umbrella directories that hold a root .gd file alongside independent subsystem subdirectories.
# --lookup-dir matches these ONLY on exact path match, never as a fallback for unmapped children.
CONTAINER_DIRS = frozenset({"src", "src/core", "src/gameplay", "src/ui"})

REQUIRED_SYSTEM_KEYS = (
    "id",
    "name",
    "code_dirs",
    "design_docs",
    "test_dirs",
    "key_entry_points",
    "summary",
)
ALLOWED_SYSTEM_KEYS = frozenset((*REQUIRED_SYSTEM_KEYS, "design_exempt_reason"))


def normalize_rel_path(raw: str) -> str:
    """Normalize a repo-relative path to clean POSIX form without leading ./ or trailing /."""
    p = raw.strip().replace("\\", "/")
    while p.startswith("./"):
        p = p[2:]
    p = p.rstrip("/")
    return p


def _is_non_empty_str(val: Any) -> bool:
    return isinstance(val, str) and bool(val.strip())


def _is_str_list(val: Any) -> bool:
    return isinstance(val, list) and all(_is_non_empty_str(item) for item in val)


def discover_src_gd_dirs(root: Path) -> set[str]:
    """Return every directory under src/ that directly contains at least one .gd file."""
    src_root = root / "src"
    if not src_root.is_dir():
        return set()
    dirs: set[str] = set()
    for gd in src_root.rglob("*.gd"):
        if not gd.is_file():
            continue
        rel_dir = gd.parent.relative_to(root).as_posix()
        dirs.add(rel_dir)
    return dirs


def discover_required_subsystem_dirs(root: Path) -> set[str]:
    """Return top-level src/* and 2nd-level src/{core,gameplay,ui}/* dirs containing any .gd file."""
    src_root = root / "src"
    if not src_root.is_dir():
        return set()
    required: set[str] = set()
    for top in sorted(src_root.iterdir()):
        if not top.is_dir() or top.name.startswith("."):
            continue
        if any(top.rglob("*.gd")):
            required.add(top.relative_to(root).as_posix())
            if top.name in ("core", "gameplay", "ui"):
                for sub in sorted(top.iterdir()):
                    if sub.is_dir() and not sub.name.startswith(".") and any(sub.rglob("*.gd")):
                        required.add(sub.relative_to(root).as_posix())
    return required


def load_code_map(root: Path) -> dict[str, Any]:
    path = root / CODE_MAP_JSON_REL
    return json.loads(path.read_text(encoding="utf-8"))


def _test_path_exists(root: Path, entry: str) -> bool:
    norm = normalize_rel_path(entry)
    if not norm.startswith("tests/") and norm != "tests":
        return False
    if any(ch in norm for ch in ("*", "?", "[")):
        matches = glob_mod.glob(str(root / norm), recursive=True)
        return len(matches) > 0
    return (root / norm).exists()


def validate_code_map_data(root: Path, data: Any) -> list[str]:
    """Validate schema, referenced paths, and complete src/ directory coverage."""
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["code-map.json root must be a JSON object"]

    if data.get("schema_version") != SCHEMA_VERSION:
        errors.append(
            f"schema_version must be {SCHEMA_VERSION}, got {data.get('schema_version')!r}"
        )

    systems = data.get("systems")
    if not isinstance(systems, list) or not systems:
        errors.append("systems must be a non-empty list")
        return errors

    seen_ids: set[str] = set()
    ids_in_order: list[str] = []
    mapped_code_dirs: dict[str, str] = {}

    for idx, entry in enumerate(systems):
        prefix = f"systems[{idx}]"
        if not isinstance(entry, dict):
            errors.append(f"{prefix}: entry must be an object")
            continue

        unknown = sorted(set(entry.keys()) - ALLOWED_SYSTEM_KEYS)
        if unknown:
            errors.append(f"{prefix}: unknown key(s): {', '.join(unknown)}")

        for req in REQUIRED_SYSTEM_KEYS:
            if req not in entry:
                errors.append(f"{prefix}: missing required key '{req}'")

        sys_id = entry.get("id")
        if not _is_non_empty_str(sys_id):
            errors.append(f"{prefix}: 'id' must be a non-empty string")
            sys_id = f"#{idx}"
        else:
            if sys_id in seen_ids:
                errors.append(f"{prefix}: duplicate system id '{sys_id}'")
            seen_ids.add(sys_id)
            ids_in_order.append(sys_id)
            prefix = f"system '{sys_id}'"

        if not _is_non_empty_str(entry.get("name")):
            errors.append(f"{prefix}: 'name' must be a non-empty string")

        if not _is_non_empty_str(entry.get("summary")):
            errors.append(f"{prefix}: 'summary' must be a non-empty string")

        code_dirs = entry.get("code_dirs")
        if not _is_str_list(code_dirs) or len(code_dirs) == 0:
            errors.append(f"{prefix}: 'code_dirs' must be a non-empty list of strings")
        else:
            for raw_dir in code_dirs:
                norm = normalize_rel_path(raw_dir)
                if norm != raw_dir:
                    errors.append(f"{prefix}: code_dir '{raw_dir}' must be normalized as '{norm}'")
                if not (norm == "src" or norm.startswith("src/")):
                    errors.append(f"{prefix}: code_dir '{raw_dir}' must be under src/")
                    continue
                if norm in mapped_code_dirs:
                    errors.append(
                        f"{prefix}: code_dir '{norm}' already mapped by system '{mapped_code_dirs[norm]}'"
                    )
                else:
                    mapped_code_dirs[norm] = sys_id
                if not (root / norm).is_dir():
                    errors.append(f"{prefix}: code_dir does not exist: {norm}")

        design_docs = entry.get("design_docs")
        exempt_reason = entry.get("design_exempt_reason")
        if not _is_str_list(design_docs):
            errors.append(f"{prefix}: 'design_docs' must be a list of non-empty strings")
        else:
            if len(design_docs) == 0:
                if not _is_non_empty_str(exempt_reason):
                    errors.append(
                        f"{prefix}: 'design_docs' is empty so 'design_exempt_reason' must be a non-empty string"
                    )
            else:
                if exempt_reason is not None and str(exempt_reason).strip():
                    errors.append(
                        f"{prefix}: 'design_exempt_reason' must not be set when 'design_docs' is non-empty"
                    )
                for raw_doc in design_docs:
                    norm = normalize_rel_path(raw_doc)
                    if norm != raw_doc:
                        errors.append(f"{prefix}: design_doc '{raw_doc}' must be normalized as '{norm}'")
                    if not norm.startswith("design/"):
                        errors.append(f"{prefix}: design_doc '{raw_doc}' must be under design/")
                    elif not (root / norm).is_file():
                        errors.append(f"{prefix}: design_doc does not exist: {norm}")

        test_dirs = entry.get("test_dirs")
        if not _is_str_list(test_dirs):
            errors.append(f"{prefix}: 'test_dirs' must be a list of non-empty strings")
        else:
            for raw_test in test_dirs:
                norm = normalize_rel_path(raw_test)
                if norm != raw_test:
                    errors.append(f"{prefix}: test_dir '{raw_test}' must be normalized as '{norm}'")
                if not (norm == "tests" or norm.startswith("tests/")):
                    errors.append(f"{prefix}: test_dir '{raw_test}' must be under tests/")
                elif not _test_path_exists(root, norm):
                    errors.append(f"{prefix}: test_dir does not exist: {norm}")

        entry_points = entry.get("key_entry_points")
        if not _is_str_list(entry_points) or not (1 <= len(entry_points) <= 4):
            errors.append(f"{prefix}: 'key_entry_points' must contain 1 to 4 .gd file paths")
        else:
            for raw_ep in entry_points:
                norm = normalize_rel_path(raw_ep)
                if norm != raw_ep:
                    errors.append(
                        f"{prefix}: key_entry_point '{raw_ep}' must be normalized as '{norm}'"
                    )
                if not norm.endswith(".gd"):
                    errors.append(f"{prefix}: key_entry_point '{raw_ep}' must end with .gd")
                elif not (root / norm).is_file():
                    errors.append(f"{prefix}: key_entry_point does not exist: {norm}")

    if ids_in_order != sorted(ids_in_order):
        errors.append("systems must be sorted alphabetically by 'id'")

    # Verify every directory under src/ directly containing .gd files is mapped.
    gd_dirs = discover_src_gd_dirs(root)
    for d in sorted(gd_dirs):
        if d not in mapped_code_dirs:
            errors.append(f"unmapped src/ directory containing .gd files: {d}")

    # Verify every top-level src/* and src/{core,gameplay,ui}/* dir with .gd files is mapped
    # directly OR has all of its .gd-bearing descendants mapped.
    req_dirs = discover_required_subsystem_dirs(root)
    for d in sorted(req_dirs):
        if d in mapped_code_dirs:
            continue
        descendants = [gd for gd in gd_dirs if gd.startswith(d + "/")]
        if not descendants or any(gd not in mapped_code_dirs for gd in descendants):
            errors.append(f"unmapped subsystem directory: {d}")

    return errors


def _md_code_list(items: list[str], empty_text: str = "—") -> str:
    if not items:
        return empty_text
    return ", ".join(f"`{item}`" for item in items)


def _escape_md_cell(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def render_code_map_md(data: dict[str, Any]) -> str:
    """Deterministically render docs/code-map.md from docs/code-map.json."""
    systems: list[dict[str, Any]] = data["systems"]
    total_code_dirs = sum(len(s["code_dirs"]) for s in systems)
    total_exempt = sum(1 for s in systems if not s["design_docs"])

    lines: list[str] = [
        "# Code Map",
        "",
        "<!-- Generated from docs/code-map.json by tools/qa/validate_code_map.py --write-md. Do not edit by hand. -->",
        "",
        "Canonical directory-to-design-doc, test, and entry-point index for Ten Thousand Daos.",
        "Machine-readable source of truth: [`docs/code-map.json`](code-map.json).",
        "",
        f"- **Systems mapped:** {len(systems)} ({total_code_dirs} `src/` directories; {total_exempt} explicitly doc-exempt)",
        "- **Verify sync:** `python -I tools/qa/validate_code_map.py --check`",
        "- **Regenerate this file:** `python -I tools/qa/validate_code_map.py --write-md`",
        "- **Query a directory:** `python -I tools/qa/validate_code_map.py --lookup-dir src/gameplay/tribulation`",
        "",
        "## Quick Lookup Table",
        "",
        "| ID | System | Code Dirs | Design Docs | Test Dirs | Key Entry Points |",
        "|---|---|---|---|---|---|",
    ]

    for s in systems:
        sys_id = _escape_md_cell(s["id"])
        name = _escape_md_cell(s["name"])
        code_cell = _md_code_list(s["code_dirs"])
        if s["design_docs"]:
            docs_cell = _md_code_list(s["design_docs"])
        else:
            reason = _escape_md_cell(s.get("design_exempt_reason", ""))
            docs_cell = f"_Exempt:_ {reason}"
        tests_cell = _md_code_list(s["test_dirs"])
        entry_cell = _md_code_list(s["key_entry_points"])
        lines.append(
            f"| `{sys_id}` | {name} | {code_cell} | {docs_cell} | {tests_cell} | {entry_cell} |"
        )

    lines.extend(
        [
            "",
            "## System Summaries",
            "",
        ]
    )
    for s in systems:
        lines.append(f"### `{s['id']}` — {s['name']}")
        lines.append("")
        lines.append(s["summary"])
        lines.append("")
        lines.append(f"- **Code dirs:** {_md_code_list(s['code_dirs'])}")
        if s["design_docs"]:
            lines.append(f"- **Design docs:** {_md_code_list(s['design_docs'])}")
        else:
            lines.append(f"- **Design docs:** _Exempt_ — {s.get('design_exempt_reason', '')}")
        lines.append(f"- **Test dirs:** {_md_code_list(s['test_dirs'])}")
        lines.append(f"- **Key entry points:** {_md_code_list(s['key_entry_points'])}")
        lines.append("")

    return "\n".join(lines)


def _looks_like_file(segment: str) -> bool:
    """Return True when a final path segment looks like a filename with an extension (e.g. game_data.gd)."""
    return "." in segment and not segment.startswith(".") and not segment.endswith(".")


def lookup_dir(data: dict[str, Any], raw_query: str) -> dict[str, Any]:
    """Look up design docs / exempt status for a repo-relative directory (or file under it)."""
    query = normalize_rel_path(raw_query)
    dir_to_system: dict[str, dict[str, Any]] = {}
    for s in data.get("systems", []):
        for cd in s.get("code_dirs", []):
            dir_to_system[normalize_rel_path(cd)] = s

    # Strip trailing filename so root files inside CONTAINER_DIRS (e.g. src/gameplay/game_data.gd)
    # match their owning container directory, while unmapped sibling directories (and files inside
    # them) still stop at CONTAINER_DIRS and return unmapped.
    parts = query.split("/") if query else []
    dir_query = "/".join(parts[:-1]) if len(parts) >= 2 and _looks_like_file(parts[-1]) else query

    matched_dir: str | None = None
    matched_system: dict[str, Any] | None = None

    if dir_query in dir_to_system:
        matched_dir = dir_query
        matched_system = dir_to_system[dir_query]
    else:
        # Walk parents ONLY up to non-container directories so unmapped siblings under
        # src/gameplay/ or src/ui/ never silently inherit src/gameplay or src/ui.
        dir_parts = dir_query.split("/") if dir_query else []
        for end in range(len(dir_parts) - 1, 0, -1):
            candidate = "/".join(dir_parts[:end])
            if candidate in CONTAINER_DIRS:
                break
            if candidate in dir_to_system:
                matched_dir = candidate
                matched_system = dir_to_system[candidate]
                break

    if matched_system is None:
        return {
            "found": False,
            "query": query,
            "matched_dir": None,
            "status": "unmapped",
            "systems": [],
            "design_docs": [],
            "design_exempt_reason": None,
        }

    design_docs = list(matched_system.get("design_docs", []))
    exempt_reason = matched_system.get("design_exempt_reason")
    status = "documented" if design_docs else "exempt"
    return {
        "found": True,
        "query": query,
        "matched_dir": matched_dir,
        "status": status,
        "systems": [
            {
                "id": matched_system["id"],
                "name": matched_system["name"],
                "design_docs": design_docs,
                "design_exempt_reason": exempt_reason if not design_docs else None,
                "test_dirs": list(matched_system.get("test_dirs", [])),
                "key_entry_points": list(matched_system.get("key_entry_points", [])),
            }
        ],
        "design_docs": design_docs,
        "design_exempt_reason": exempt_reason if not design_docs else None,
    }


def check_all(root: Path, check_md: bool = True) -> dict[str, Any]:
    """Run full validation and return a structured result dictionary."""
    json_path = root / CODE_MAP_JSON_REL
    md_path = root / CODE_MAP_MD_REL

    try:
        data = load_code_map(root)
    except (OSError, ValueError) as exc:
        return {
            "ok": False,
            "systems_count": 0,
            "mapped_dirs_count": 0,
            "md_in_sync": False,
            "errors": [f"cannot read {CODE_MAP_JSON_REL}: {exc}"],
        }

    errors = validate_code_map_data(root, data)
    md_in_sync = True
    if check_md and not errors:
        expected_md = render_code_map_md(data)
        if not md_path.is_file():
            md_in_sync = False
            errors.append(
                f"{CODE_MAP_MD_REL} is missing; run 'python -I tools/qa/validate_code_map.py --write-md'"
            )
        else:
            actual_md = md_path.read_text(encoding="utf-8").replace("\r\n", "\n")
            if actual_md != expected_md:
                md_in_sync = False
                errors.append(
                    f"{CODE_MAP_MD_REL} is out of sync with {CODE_MAP_JSON_REL}; "
                    f"run 'python -I tools/qa/validate_code_map.py --write-md'"
                )

    systems = data.get("systems", []) if isinstance(data, dict) and isinstance(data.get("systems"), list) else []
    mapped_dirs = sum(
        len(s.get("code_dirs", []))
        for s in systems
        if isinstance(s, dict) and isinstance(s.get("code_dirs"), list)
    )
    return {
        "ok": len(errors) == 0,
        "systems_count": len(systems),
        "mapped_dirs_count": mapped_dirs,
        "md_in_sync": md_in_sync,
        "errors": errors,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Validate code-map.json and code-map.md sync (default)")
    mode.add_argument(
        "--write-md",
        "--sync-md",
        dest="write_md",
        action="store_true",
        help="Regenerate docs/code-map.md from docs/code-map.json",
    )
    mode.add_argument(
        "--lookup-dir",
        metavar="PATH",
        help="Print mapped design docs or exempt status for a repo-relative directory",
    )
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")
    args = ap.parse_args(argv)
    root = Path(args.root)

    if args.lookup_dir is not None:
        try:
            data = load_code_map(root)
        except (OSError, ValueError) as exc:
            err = {"found": False, "error": str(exc)}
            if args.json:
                print(json.dumps(err, indent=2))
            else:
                print(f"ERROR: cannot read {CODE_MAP_JSON_REL}: {exc}", file=sys.stderr)
            return 1
        res = lookup_dir(data, args.lookup_dir)
        if args.json:
            print(json.dumps(res, indent=2))
        elif not res["found"]:
            print(f"UNMAPPED: {res['query']}")
        else:
            sys_entry = res["systems"][0]
            print(f"system: {sys_entry['id']}")
            print(f"matched_dir: {res['matched_dir']}")
            print(f"status: {res['status']}")
            if res["design_docs"]:
                print("design_docs: " + ", ".join(res["design_docs"]))
            else:
                print(f"design_exempt_reason: {res['design_exempt_reason']}")
        return 0 if res["found"] else 1

    if args.write_md:
        res = check_all(root, check_md=False)
        if not res["ok"]:
            if args.json:
                print(json.dumps(res, indent=2))
            else:
                for err in res["errors"]:
                    print(f"ERROR: {err}")
            return 1
        data = load_code_map(root)
        rendered = render_code_map_md(data)
        md_path = root / CODE_MAP_MD_REL
        md_path.parent.mkdir(parents=True, exist_ok=True)
        with md_path.open("w", encoding="utf-8", newline="\n") as fh:
            fh.write(rendered)
        out = {
            "ok": True,
            "wrote": CODE_MAP_MD_REL,
            "systems_count": res["systems_count"],
            "mapped_dirs_count": res["mapped_dirs_count"],
        }
        if args.json:
            print(json.dumps(out, indent=2))
        else:
            print(
                f"validate_code_map: wrote {CODE_MAP_MD_REL} "
                f"({res['systems_count']} systems, {res['mapped_dirs_count']} code dirs)"
            )
        return 0

    res = check_all(root, check_md=True)
    if args.json:
        print(json.dumps(res, indent=2))
    else:
        for err in res["errors"]:
            print(f"ERROR: {err}")
        status = "PASS" if res["ok"] else "FAIL"
        print(
            f"validate_code_map: {status} "
            f"({res['systems_count']} systems, {res['mapped_dirs_count']} code dirs, "
            f"{len(res['errors'])} error(s))"
        )
    return 0 if res["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
