#!/usr/bin/env python3
"""Fast inner-loop and CI gate checker for the v2/ Rust + Electron/Web workspace.

    python -I v2/tools/v2_check.py                          fast inner loop (< 15 s target)
    python -I v2/tools/v2_check.py --crate sim-core         scope cargo check/clippy to one crate
    python -I v2/tools/v2_check.py --check-locks            enforce write-lock policy on locked paths
    python -I v2/tools/v2_check.py --only sizes,banned,code-map [--json]
    python -I v2/tools/v2_check.py --ci [--json]            full CI gate suite
    python -I v2/tools/v2_check.py --sync-code-map          regenerate v2/code-map.md from v2/code-map.json
    python -I v2/tools/v2_check.py --list                   list available gates

Exit codes: 0 all selected gates passed/skipped, 1 a gate failed, 2 bad usage.
"""
from __future__ import annotations

import argparse
import dataclasses
import fnmatch
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Callable, Optional

REPO_ROOT = Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
CODE_MAP_JSON = V2_ROOT / "code-map.json"
CODE_MAP_MD = V2_ROOT / "code-map.md"
GODOT_CODE_MAP_JSON = REPO_ROOT / "docs" / "code-map.json"
GENERATED_BRIDGE_REL = "v2/packages/bridge-types/src/generated/"

PASS, FAIL, SKIP = "PASS", "FAIL", "SKIP"

SOFT_LOC_LIMIT = 800
HARD_LOC_LIMIT = 1200
WAIVER_LOC_LIMIT = 1500
WAIVER_HEADER_LINES = 20
CMD_TIMEOUT_S = 300
GIT_TIMEOUT_S = 30

SKIP_DIRS = frozenset({
    ".targets",
    "target",
    "node_modules",
    "dist",
    "build",
    ".turbo",
    ".vite",
    "__pycache__",
    "pkg",
    "native",
})
SIZE_EXTS = frozenset({".rs", ".ts", ".tsx", ".css"})
JS_EXTS = frozenset({".ts", ".tsx", ".js", ".mjs", ".cjs"})
TS_EXTS = frozenset({".ts", ".tsx"})
LOC_WAIVER_RE = re.compile(r"(?://|/\*)\s*LOC-WAIVER:\s*(\S.*?)(?:\*/|$)")

LOCKED_PATTERNS = (
    "v2/tests/sim-oracle-tests/**",
    "v2/Cargo.toml",
    "v2/crates/*/Cargo.toml",
    "v2/edge/*/Cargo.toml",
    "v2/tools/oracle*.py",
    "v2/tools/run_mutation_gate.py",
    "v2/parity/**",
    "v2/clippy.toml",
    "v2/eslint.config.mjs",
)

# Exact (repo-relative posix path, clippy lint name) pairs approved for #[allow(clippy::...)] in v2/crates/.
APPROVED_CLIPPY_ALLOWS: frozenset[tuple[str, str]] = frozenset({
    ("v2/crates/sim-session/tests/perf_ratchet.rs", "disallowed_types"),
    ("v2/crates/sim-session/tests/perf_ratchet.rs", "disallowed_methods"),
    ("v2/crates/sim-session/tests/soak_35_checks.rs", "disallowed_types"),
    ("v2/crates/sim-session/tests/soak_35_checks.rs", "disallowed_methods"),
})

SLOTMAP_RE = re.compile(r"\bslotmap\b")
STD_HASHMAP_RE = re.compile(r"\bstd::collections::(?:HashMap\b|\{[^}]*\bHashMap\b)")
BUFFER_FROM_EXT_RE = re.compile(r"\bBuffer::from_external\b")
SEND_SYNC_RE = re.compile(r"\bipcRenderer\.sendSync\b")
ATTR_IGNORE_RE = re.compile(r"#\[\s*ignore(?:\s*=\s*\"[^\"]*\")?\s*\]")
ALLOW_CLIPPY_RE = re.compile(r"#!?\[\s*allow\s*\(([^)]*)\)")
CLIPPY_LINT_RE = re.compile(r"\bclippy::([a-z0-9_]+)\b")
AS_ANY_RE = re.compile(r"\bas\s+any\b")
TS_IGNORE_RE = re.compile(r"@ts-ignore\b")

REQUIRED_CRATE_KEYS = ("name", "kind", "layer", "path", "direct_deps", "owns", "godot_systems", "notes")
REQUIRED_JS_KEYS = ("name", "kind", "path", "owns", "godot_systems", "notes")


@dataclasses.dataclass
class GateResult:
    name: str
    status: str
    seconds: float
    note: str = ""
    warnings: list[str] = dataclasses.field(default_factory=list)
    errors: list[str] = dataclasses.field(default_factory=list)
    output: str = ""

    def to_dict(self) -> dict[str, Any]:
        payload: dict[str, Any] = {
            "name": self.name,
            "status": self.status,
            "seconds": round(self.seconds, 3),
            "note": self.note,
            "warnings": self.warnings,
            "errors": self.errors,
        }
        if self.output:
            payload["output"] = self.output
        return payload


# --- path & source scanning helpers -------------------------------------------------------------------------------

def _rel_posix(path: Path) -> str:
    return path.resolve().relative_to(REPO_ROOT.resolve()).as_posix()


def _is_exempt_generated_or_fixture(rel_path: str) -> bool:
    parts = rel_path.split("/")
    if "fixtures" in parts:
        return True
    for i in range(len(parts) - 1):
        if parts[i] == "src" and parts[i + 1] == "generated":
            return True
    return False


def _iter_v2_files(root: Path = V2_ROOT) -> list[Path]:
    """Walk v2/ deterministically while pruning build/vendor caches."""
    if not root.is_dir():
        return []
    found: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for fname in sorted(filenames):
            found.append(Path(dirpath) / fname)
    return found


def _read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def _blank_keeping_newlines(chars: list[str], start: int, end: int) -> None:
    for idx in range(start, end):
        if chars[idx] != "\n":
            chars[idx] = " "


def _rust_raw_string_hashes(text: str, pos: int) -> Optional[tuple[int, int]]:
    """If text[pos:] starts a Rust raw string (r#\"...\"#), return (content_start, hashes)."""
    n = len(text)
    i = pos
    if i < n and text[i] in ("b", "c") and i + 1 < n and text[i + 1] == "r":
        i += 2
    elif i < n and text[i] == "r":
        i += 1
    else:
        return None
    if pos > 0 and (text[pos - 1].isalnum() or text[pos - 1] == "_"):
        return None
    hashes = 0
    while i < n and text[i] == "#":
        hashes += 1
        i += 1
    if i < n and text[i] == '"':
        return (i + 1, hashes)
    return None


def _scan_rust(text: str, blank_comments: bool = True, blank_strings: bool = False) -> str:
    """Return a same-length view of Rust source with comments (and optionally strings) blanked."""
    out = list(text)
    n = len(text)
    i = 0
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            end = text.find("\n", i + 2)
            end = n if end == -1 else end
            if blank_comments:
                _blank_keeping_newlines(out, i, end)
            i = end
            continue
        if ch == "/" and nxt == "*":
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if text[j] == "/" and j + 1 < n and text[j + 1] == "*":
                    depth += 1
                    j += 2
                elif text[j] == "*" and j + 1 < n and text[j + 1] == "/":
                    depth -= 1
                    j += 2
                else:
                    j += 1
            if blank_comments:
                _blank_keeping_newlines(out, i, j)
            i = j
            continue
        raw = _rust_raw_string_hashes(text, i)
        if raw is not None:
            content_start, hashes = raw
            closer = '"' + ("#" * hashes)
            end_pos = text.find(closer, content_start)
            j = n if end_pos == -1 else end_pos + len(closer)
            if blank_strings:
                _blank_keeping_newlines(out, i, j)
            i = j
            continue
        if ch == '"' or (ch in ("b", "c") and nxt == '"' and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] == "_"))):
            j = i + (2 if ch in ("b", "c") else 1)
            while j < n:
                if text[j] == "\\":
                    j += 2
                elif text[j] == '"':
                    j += 1
                    break
                else:
                    j += 1
            if blank_strings:
                _blank_keeping_newlines(out, i, j)
            i = j
            continue
        if ch == "'":
            if i + 1 < n and text[i + 1] == "\\":
                search_from = i + 3 if (i + 2 < n and text[i + 2] == "'") else i + 2
                end_q = text.find("'", search_from)
                if end_q != -1 and end_q - i <= 12:
                    if blank_strings:
                        _blank_keeping_newlines(out, i, end_q + 1)
                    i = end_q + 1
                    continue
            elif i + 2 < n and text[i + 2] == "'" and text[i + 1] != "\n":
                if blank_strings:
                    _blank_keeping_newlines(out, i, i + 3)
                i += 3
                continue
        i += 1
    return "".join(out)


def _strip_js_comments_and_strings(text: str, blank_strings: bool = True) -> str:
    """Return a same-length view of JS/TS source with comments (and optionally strings) blanked."""
    out = list(text)
    n = len(text)
    i = 0
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            end = text.find("\n", i + 2)
            end = n if end == -1 else end
            _blank_keeping_newlines(out, i, end)
            i = end
            continue
        if ch == "/" and nxt == "*":
            end = text.find("*/", i + 2)
            j = n if end == -1 else end + 2
            _blank_keeping_newlines(out, i, j)
            i = j
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                elif text[j] == quote:
                    j += 1
                    break
                else:
                    j += 1
            if blank_strings:
                _blank_keeping_newlines(out, i, j)
            i = j
            continue
        i += 1
    return "".join(out)


def _strip_toml_comments(text: str) -> str:
    lines: list[str] = []
    for line in text.splitlines():
        in_single = False
        in_double = False
        escaped = False
        cut = len(line)
        for idx, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if in_double and ch == "\\":
                escaped = True
                continue
            if ch == '"' and not in_single:
                in_double = not in_double
            elif ch == "'" and not in_double:
                in_single = not in_single
            elif ch == "#" and not in_single and not in_double:
                cut = idx
                break
        lines.append(line[:cut])
    return "\n".join(lines)


def _strip_rust_cfg_test(text: str) -> str:
    """Remove #[cfg(test)] items and #![cfg(test)] files from Rust source for LOC counting."""
    masked = _scan_rust(text, blank_comments=True, blank_strings=True)
    if re.search(r"#!\[\s*cfg\s*\(\s*test\s*\)\s*\]", masked):
        return ""
    lines = text.splitlines()
    masked_lines = masked.splitlines()
    excluded = [False] * len(lines)
    attr_re = re.compile(r"#\[\s*cfg\s*\(\s*test\s*\)\s*\]")
    n = len(masked)
    line_starts = [0]
    for idx, ch in enumerate(masked):
        if ch == "\n":
            line_starts.append(idx + 1)

    def offset_to_line(offset: int) -> int:
        lo, hi = 0, len(line_starts) - 1
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if line_starts[mid] <= offset:
                lo = mid
            else:
                hi = mid - 1
        return lo

    pos = 0
    while True:
        match = attr_re.search(masked, pos)
        if match is None:
            break
        start_line = offset_to_line(match.start())
        j = match.end()
        brace_depth = 0
        entered_block = False
        end_pos = j
        while j < n:
            ch = masked[j]
            if ch == "{":
                brace_depth += 1
                entered_block = True
            elif ch == "}" and entered_block:
                brace_depth -= 1
                if brace_depth == 0:
                    end_pos = j
                    break
            elif ch == ";" and not entered_block:
                end_pos = j
                break
            j += 1
        else:
            end_pos = n - 1
        end_line = min(len(lines) - 1, offset_to_line(max(0, end_pos)))
        for ln in range(start_line, end_line + 1):
            excluded[ln] = True
        pos = end_pos + 1

    # Ensure line_starts matches masked_lines cleanly when trailing newline absent.
    _ = masked_lines
    kept = [line for idx, line in enumerate(lines) if not excluded[idx]]
    return "\n".join(kept)


def _line_of_offset(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


# --- code-map validation & generator ------------------------------------------------------------------------------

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
            lines.append(f"| `{_esc_md(sys_id)}` | {_esc_md(str(cut_systems[sys_id]))} |")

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
    print(f"Synced {_rel_posix(CODE_MAP_MD)} from {_rel_posix(CODE_MAP_JSON)}")
    return 0


# --- gates --------------------------------------------------------------------------------------------------------

def gate_sizes() -> GateResult:
    started = time.monotonic()
    warnings: list[str] = []
    errors: list[str] = []
    checked = 0
    for path in _iter_v2_files():
        if path.suffix not in SIZE_EXTS:
            continue
        rel = _rel_posix(path)
        if _is_exempt_generated_or_fixture(rel):
            continue
        checked += 1
        text = _read_text(path)
        header = "\n".join(text.splitlines()[:WAIVER_HEADER_LINES])
        waiver_match = LOC_WAIVER_RE.search(header)
        waived = waiver_match is not None and bool(waiver_match.group(1).strip())
        countable = _strip_rust_cfg_test(text) if path.suffix == ".rs" else text
        loc = len(countable.splitlines()) if countable else 0
        if waived:
            if loc > WAIVER_LOC_LIMIT:
                errors.append(f"{rel}: {loc} LOC (exceeds waiver hard cap {WAIVER_LOC_LIMIT})")
            elif loc > HARD_LOC_LIMIT:
                warnings.append(f"{rel}: {loc} LOC (LOC-WAIVER active; soft {HARD_LOC_LIMIT}, hard {WAIVER_LOC_LIMIT})")
        else:
            if loc > HARD_LOC_LIMIT:
                errors.append(f"{rel}: {loc} LOC (exceeds hard cap {HARD_LOC_LIMIT}; add LOC-WAIVER only for tables)")
            elif loc > SOFT_LOC_LIMIT:
                warnings.append(f"{rel}: {loc} LOC (exceeds soft cap {SOFT_LOC_LIMIT})")
    status = FAIL if errors else PASS
    note = f"{checked} file(s) checked, {len(warnings)} warning(s), {len(errors)} error(s)"
    return GateResult("sizes", status, time.monotonic() - started, note, warnings, errors)


def gate_banned() -> GateResult:
    started = time.monotonic()
    errors: list[str] = []
    checked = 0
    for path in _iter_v2_files():
        rel = _rel_posix(path)
        is_cargo_toml = path.name == "Cargo.toml"
        if not is_cargo_toml and path.suffix not in (JS_EXTS | {".rs"}):
            continue
        if not is_cargo_toml and _is_exempt_generated_or_fixture(rel):
            continue
        checked += 1
        raw = _read_text(path)
        in_crates = rel.startswith("v2/crates/")

        if is_cargo_toml:
            clean = _strip_toml_comments(raw)
            for m in SLOTMAP_RE.finditer(clean):
                errors.append(f"{rel}:{_line_of_offset(clean, m.start())}: banned dependency 'slotmap'")
            continue

        if path.suffix == ".rs":
            code = _scan_rust(raw, blank_comments=True, blank_strings=False)
            for m in SLOTMAP_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned pattern 'slotmap'")
            for m in BUFFER_FROM_EXT_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned pattern 'Buffer::from_external'")
            for m in ATTR_IGNORE_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned test suppression '#[ignore]'")
            if in_crates:
                for m in STD_HASHMAP_RE.finditer(code):
                    errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'std::collections::HashMap' in crates/")
                for m in ALLOW_CLIPPY_RE.finditer(code):
                    line = _line_of_offset(code, m.start())
                    for lint_m in CLIPPY_LINT_RE.finditer(m.group(1)):
                        lint = lint_m.group(1)
                        if (rel, lint) not in APPROVED_CLIPPY_ALLOWS:
                            errors.append(f"{rel}:{line}: unapproved '#[allow(clippy::{lint})]' in crates/")
            continue

        # JS/TS files
        for m in TS_IGNORE_RE.finditer(raw):
            errors.append(f"{rel}:{_line_of_offset(raw, m.start())}: banned '@ts-ignore'")
        code = _strip_js_comments_and_strings(raw, blank_strings=True)
        for m in SEND_SYNC_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'ipcRenderer.sendSync'")
        if path.suffix in TS_EXTS:
            for m in AS_ANY_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'as any'")

    status = FAIL if errors else PASS
    note = f"{checked} file(s) scanned, {len(errors)} violation(s)"
    return GateResult("banned", status, time.monotonic() - started, note, errors=errors)


def gate_code_map() -> GateResult:
    started = time.monotonic()
    errors: list[str] = []
    if not CODE_MAP_JSON.is_file():
        return GateResult("code-map", FAIL, time.monotonic() - started, "missing v2/code-map.json", errors=["missing v2/code-map.json"])
    try:
        data = json.loads(_read_text(CODE_MAP_JSON))
    except json.JSONDecodeError as exc:
        msg = f"invalid JSON in v2/code-map.json: {exc}"
        return GateResult("code-map", FAIL, time.monotonic() - started, msg, errors=[msg])
    errors.extend(validate_code_map(data))
    if not errors:
        expected = render_code_map_md(data)
        if not CODE_MAP_MD.is_file():
            errors.append("missing v2/code-map.md (run --sync-code-map)")
        else:
            actual = CODE_MAP_MD.read_text(encoding="utf-8")
            if actual != expected:
                errors.append("v2/code-map.md is out of sync with v2/code-map.json (run --sync-code-map)")
    note = "in sync" if not errors else f"{len(errors)} issue(s)"
    return GateResult("code-map", FAIL if errors else PASS, time.monotonic() - started, note, errors=errors)


def _matches_locked(rel_path: str) -> bool:
    norm = rel_path.replace("\\", "/").lstrip("./")
    for pat in LOCKED_PATTERNS:
        if pat.endswith("/**"):
            prefix = pat[:-3]
            if norm == prefix or norm.startswith(prefix + "/"):
                return True
        elif fnmatch.fnmatch(norm, pat):
            return True
    return False


def _git_lines(*args: str) -> tuple[int, list[str], str]:
    proc = subprocess.run(
        ["git", "-c", "core.quotepath=off", *args],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=GIT_TIMEOUT_S,
    )
    return proc.returncode, [ln.strip() for ln in proc.stdout.splitlines() if ln.strip()], proc.stderr.strip()


def gate_locks() -> GateResult:
    started = time.monotonic()
    try:
        rc1, staged, err1 = _git_lines("diff", "--cached", "--name-only")
        rc2, unstaged, err2 = _git_lines("diff", "--name-only")
    except (OSError, subprocess.TimeoutExpired) as exc:
        return GateResult("locks", FAIL, time.monotonic() - started, f"git failed: {exc}", errors=[str(exc)])
    if rc1 != 0 or rc2 != 0:
        msg = err1 or err2 or "git diff failed"
        return GateResult("locks", FAIL, time.monotonic() - started, msg, errors=[msg])
    touched = sorted({p for p in (*staged, *unstaged) if _matches_locked(p)})
    if not touched:
        return GateResult("locks", PASS, time.monotonic() - started, "no locked paths modified")
    if os.environ.get("ALLOW_LOCK_EDIT") == "1":
        return GateResult(
            "locks",
            PASS,
            time.monotonic() - started,
            f"ALLOW_LOCK_EDIT=1 override active ({len(touched)} locked path(s))",
            warnings=[f"lock override: {p}" for p in touched],
        )
    return GateResult(
        "locks",
        FAIL,
        time.monotonic() - started,
        f"{len(touched)} locked path(s) modified without ALLOW_LOCK_EDIT=1",
        errors=[f"locked path modified: {p}" for p in touched],
    )


def _cargo_env() -> dict[str, str]:
    env = dict(os.environ)
    raw_target = env.get("CARGO_TARGET_DIR")
    if not raw_target:
        env["CARGO_TARGET_DIR"] = str(V2_ROOT / ".targets" / "slot-0")
    else:
        target_path = Path(raw_target)
        if not target_path.is_absolute():
            env["CARGO_TARGET_DIR"] = str((REPO_ROOT / target_path).resolve())
    return env


def _run_cmd(name: str, cmd: list[str], cwd: Path, missing_msg: Optional[str] = None, env: Optional[dict[str, str]] = None) -> GateResult:
    started = time.monotonic()
    if missing_msg is not None:
        return GateResult(name, FAIL, 0.0, missing_msg, errors=[missing_msg])
    try:
        proc = subprocess.run(
            cmd,
            cwd=cwd,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=CMD_TIMEOUT_S,
        )
    except subprocess.TimeoutExpired:
        msg = f"timed out after {CMD_TIMEOUT_S} s"
        return GateResult(name, FAIL, time.monotonic() - started, msg, errors=[msg])
    except OSError as exc:
        msg = f"could not run {' '.join(cmd)}: {exc}"
        return GateResult(name, FAIL, time.monotonic() - started, msg, errors=[msg])
    out = proc.stdout.strip()
    if proc.returncode == 0:
        return GateResult(name, PASS, time.monotonic() - started, "ok", output=out[-2000:] if out else "")
    tail = "\n".join(out.splitlines()[-20:]) if out else f"exit {proc.returncode}"
    return GateResult(name, FAIL, time.monotonic() - started, f"exit {proc.returncode}", errors=[tail], output=out[-4000:])


def _require_tool(tool: str, name: str, ci: bool) -> tuple[Optional[str], Optional[GateResult]]:
    exe = shutil.which(tool)
    if exe:
        return exe, None
    status = FAIL if ci else SKIP
    msg = f"{tool} not found on PATH"
    return None, GateResult(name, status, 0.0, msg, errors=[msg] if ci else [])


def gate_cargo_fast(crate: Optional[str], ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        msg = "v2/Cargo.toml not scaffolded yet"
        return GateResult("cargo", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "cargo", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    started = time.monotonic()
    env = _cargo_env()
    if crate:
        r1 = _run_cmd("cargo", [cargo, "check", "-p", crate], V2_ROOT, env=env)
        if r1.status == FAIL:
            r1.seconds = time.monotonic() - started
            return r1
        r2 = _run_cmd("cargo", [cargo, "clippy", "-p", crate, "--all-targets", "--", "-D", "warnings"], V2_ROOT, env=env)
        r2.seconds = time.monotonic() - started
        r2.note = f"check+clippy -p {crate}: {r2.note}"
        return r2
    res = _run_cmd("cargo", [cargo, "check", "--workspace"], V2_ROOT, env=env)
    res.seconds = time.monotonic() - started
    res.note = f"workspace check: {res.note}"
    return res


def gate_cargo_fmt(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        msg = "v2/Cargo.toml not found"
        return GateResult("cargo-fmt", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "cargo-fmt", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo-fmt", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    return _run_cmd("cargo-fmt", [cargo, "fmt", "--check"], V2_ROOT, env=_cargo_env())


def gate_cargo_clippy(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        msg = "v2/Cargo.toml not found"
        return GateResult("cargo-clippy", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "cargo-clippy", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo-clippy", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    return _run_cmd("cargo-clippy", [cargo, "clippy", "--workspace", "--all-targets", "--", "-D", "warnings"], V2_ROOT, env=_cargo_env())


def gate_cargo_nextest(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        msg = "v2/Cargo.toml not found"
        return GateResult("cargo-nextest", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "cargo-nextest", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo-nextest", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    nextest, err2 = _require_tool("cargo-nextest", "cargo-nextest", ci)
    if err2 is not None or nextest is None:
        return err2 or GateResult("cargo-nextest", FAIL if ci else SKIP, 0.0, "cargo-nextest not found on PATH")
    return _run_cmd("cargo-nextest", [cargo, "nextest", "run", "--workspace"], V2_ROOT, env=_cargo_env())


def gate_wasm_check(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        msg = "v2/Cargo.toml not found"
        return GateResult("wasm-check", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "wasm-check", ci)
    if err is not None or cargo is None:
        return err or GateResult("wasm-check", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    return _run_cmd("wasm-check", [cargo, "check", "-p", "sim-wasm", "--target", "wasm32-unknown-unknown"], V2_ROOT, env=_cargo_env())


def gate_pnpm(name: str, script: str, ci: bool) -> GateResult:
    if not (V2_ROOT / "pnpm-workspace.yaml").is_file() and not (V2_ROOT / "package.json").is_file():
        msg = "v2 JS workspace not scaffolded yet"
        return GateResult(name, FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    exe = shutil.which("pnpm")
    if not exe:
        msg = "pnpm not found on PATH"
        return GateResult(name, FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    return _run_cmd(name, [exe, script], V2_ROOT)


def gate_ts_rs_drift(ci: bool) -> GateResult:
    gen_dir = REPO_ROOT / GENERATED_BRIDGE_REL
    if not gen_dir.is_dir():
        msg = f"missing {GENERATED_BRIDGE_REL}"
        return GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "ts-rs-drift", ci)
    if err is not None or cargo is None:
        return err or GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    started = time.monotonic()
    # Run from V2_ROOT so v2/.cargo/config.toml sets TS_RS_EXPORT_DIR and TS_RS_LARGE_INT.
    regen = _run_cmd(
        "ts-rs-drift",
        [cargo, "test", "-p", "sim-api", "-p", "sim-core", "--lib", "export_bindings"],
        V2_ROOT,
        env=_cargo_env(),
    )
    if regen.status == FAIL:
        regen.seconds = time.monotonic() - started
        return regen
    diff = _run_cmd(
        "ts-rs-drift",
        ["git", "diff", "--exit-code", "--", "packages/bridge-types/src/generated/"],
        V2_ROOT,
    )
    diff.seconds = time.monotonic() - started
    return diff


def build_gate_registry(crate: Optional[str], ci: bool) -> dict[str, tuple[str, Callable[[], GateResult]]]:
    return {
        "sizes": ("file-size caps (<=800 warn / <=1200 fail; 1500 LOC-WAIVER; excludes #[cfg(test)])", gate_sizes),
        "banned": ("banned patterns (slotmap, HashMap in crates/, sendSync, Buffer::from_external, #[ignore], clippy allow, as any, @ts-ignore)", gate_banned),
        "code-map": ("validate v2/code-map.json and verify v2/code-map.md sync", gate_code_map),
        "locks": ("verify no locked paths touched without ALLOW_LOCK_EDIT=1", gate_locks),
        "cargo": ("fast cargo check (or check+clippy when --crate is set)", lambda: gate_cargo_fast(crate, ci)),
        "cargo-fmt": ("cargo fmt --check (CI)", lambda: gate_cargo_fmt(ci)),
        "cargo-clippy": ("cargo clippy --workspace --all-targets -- -D warnings (CI)", lambda: gate_cargo_clippy(ci)),
        "cargo-nextest": ("cargo nextest run (CI)", lambda: gate_cargo_nextest(ci)),
        "wasm-check": ("cargo check -p sim-wasm --target wasm32-unknown-unknown (CI)", lambda: gate_wasm_check(ci)),
        "pnpm-typecheck": ("pnpm typecheck (CI)", lambda: gate_pnpm("pnpm-typecheck", "typecheck", ci)),
        "pnpm-lint": ("pnpm lint (CI)", lambda: gate_pnpm("pnpm-lint", "lint", ci)),
        "ts-rs-drift": (f"regen ts-rs bindings + git diff --exit-code {GENERATED_BRIDGE_REL} (CI)", lambda: gate_ts_rs_drift(ci)),
    }


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Fast inner-loop and CI checker for v2/.")
    parser.add_argument("--crate", help="Scope fast cargo check+clippy to a single crate name.")
    parser.add_argument("--check-locks", action="store_true", help="Run the write-lock guard check.")
    parser.add_argument("--ci", action="store_true", help="Run full CI gate suite.")
    parser.add_argument("--only", help="Comma-separated list of gate names to run.")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit a single JSON report to stdout.")
    parser.add_argument("--sync-code-map", action="store_true", help="Regenerate v2/code-map.md from v2/code-map.json.")
    parser.add_argument("--list", action="store_true", help="List available gates and exit.")
    args = parser.parse_args(argv)

    if args.sync_code_map:
        return sync_code_map()

    registry = build_gate_registry(args.crate, args.ci)

    if args.list:
        for name, (desc, _) in registry.items():
            print(f"{name:16s} {desc}")
        return 0

    if args.only:
        selected = [part.strip() for part in args.only.split(",") if part.strip()]
        unknown = [name for name in selected if name not in registry]
        if not selected or unknown:
            print(f"ERROR: unknown gate(s): {', '.join(unknown) or '(empty)'}; use --list", file=sys.stderr)
            return 2
        if args.check_locks and "locks" not in selected:
            selected.append("locks")
    elif args.ci:
        selected = [
            "sizes",
            "banned",
            "code-map",
            "locks",
            "cargo-fmt",
            "cargo-clippy",
            "cargo-nextest",
            "wasm-check",
            "pnpm-typecheck",
            "pnpm-lint",
            "ts-rs-drift",
        ]
    else:
        selected = ["sizes", "banned", "code-map", "cargo"]
        if args.check_locks:
            selected.append("locks")

    results: list[GateResult] = [registry[name][1]() for name in selected]
    failed = any(r.status == FAIL for r in results)

    if args.as_json:
        payload = {
            "ok": not failed,
            "mode": "ci" if args.ci else ("only" if args.only else "fast"),
            "gates": [r.to_dict() for r in results],
        }
        print(json.dumps(payload, indent=2))
    else:
        for r in results:
            suffix = f" ({r.note})" if r.note else ""
            print(f"[{r.status:4s}] {r.name:16s} {r.seconds:5.2f}s{suffix}")
            for w in r.warnings:
                print(f"  WARN: {w}")
            for e in r.errors:
                print(f"  ERR : {e}")

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
