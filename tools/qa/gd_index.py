#!/usr/bin/env python3
"""Zero-RAM Python GDScript & Native C++ symbol & dependency index (`tools/qa/gd_index.py`).

Fast disk-cached static analysis and navigation for large Godot 4 GDScript + native C++ codebases
using Python stdlib only — zero external dependencies, zero resident daemon.

Usage:
  python -I tools/qa/gd_index.py stats [--json]
  python -I tools/qa/gd_index.py outline <file> [--funcs-only] [--filter <substr>] [--full-sigs] [--json]
  python -I tools/qa/gd_index.py slice <file> <symbol> [--kind func|class|struct|signal|const|enum|var|all] [--context N] [--max-lines N] [--index N] [--json]
  python -I tools/qa/gd_index.py def <symbol> [--kind func|class|struct|signal|const|enum|var|all] [--scope src|tests|tools|native|all] [--exact] [--full-sigs] [--json]
  python -I tools/qa/gd_index.py refs <symbol> [--scope src|tests|tools|native|all] [--limit N] [--json]
  python -I tools/qa/gd_index.py signals <class_or_file_or_signal> [--json]
  python -I tools/qa/gd_index.py deps <file> [--depth N] [--json]
  python -I tools/qa/gd_index.py rdeps <file> [--depth N] [--json]
  python -I tools/qa/gd_index.py affected [--since REF] [--files path1 ...] [--depth N] [--json]
"""

from __future__ import annotations

import argparse
import bisect
from collections import deque
import difflib
import json
import os
from pathlib import Path
import posixpath
import re
import subprocess
import sys
import time
from typing import Any

SCHEMA_VERSION = 2
CACHE_REL_PATH = "reports/cache/gd_index.json"
GD_SCOPES: tuple[str, ...] = ("src", "tests", "tools")
ALL_SCOPES: tuple[str, ...] = ("src", "tests", "tools", "native")
NATIVE_INDEXED_SUBDIRS: tuple[str, ...] = ("world_core", "fight_core", "sim_cli")
CPP_EXTENSIONS: tuple[str, ...] = (".h", ".hpp", ".c", ".cc", ".cpp")
SLICE_MAX_MATCHES = 10
SLICE_DEFAULT_MAX_LINES = 200
DEFAULT_MAX_SIG_CHARS = 120

# Excluded directories during repo scanning.
# Top-level exclusions skip non-scene asset/docs/vendor/tooling folders so warm scandir stays <20 ms.
# Nested exclusions only skip directories that never belong to game code/tests (preserving e.g.
# src/gameplay/build/, src/gameplay/combat/fight/native/, tests/unit/build/, tools/design/).
TOP_LEVEL_EXCLUDED_DIRS: frozenset[str] = frozenset(
    {
        "addons",
        "prototypes",
        ".godot",
        "reports",
        "build",
        "builds",
        "dist",
        ".git",
        ".github",
        ".agents",
        ".claude",
        "__pycache__",
        "node_modules",
        ".venv",
        "venv",
        "native",
        "assets",
        "design",
        "docs",
        "production",
        "studio-tests",
        "site",
        "bin",
        "obj",
        "out",
    }
)

NESTED_EXCLUDED_DIRS: frozenset[str] = frozenset(
    {
        "addons",
        "prototypes",
        ".godot",
        "reports",
        "dist",
        ".git",
        "__pycache__",
        "node_modules",
    }
)

NATIVE_EXCLUDED_DIRS: frozenset[str] = NESTED_EXCLUDED_DIRS | frozenset(
    {
        "godot-cpp",
        "build",
        "builds",
        "bin",
        "obj",
        "out",
        "cmake-build-debug",
        "cmake-build-release",
    }
)

# Keep union alias for backwards reference / tests
EXCLUDED_DIRS: frozenset[str] = TOP_LEVEL_EXCLUDED_DIRS

# Single-pass lexical regexes: match triple-quoted strings (raw or normal),
# single-line strings (raw, StringName &, NodePath ^, or normal), and # comments.
# Order guarantees comments never open triple-quoted strings and '#' inside strings is ignored.
_LEX_STRIP_RE = re.compile(
    r"(?P<tq>[rR]?\"\"\"(?:\\[\s\S]|[^\\])*?\"\"\"|[rR]?'''(?:\\[\s\S]|[^\\])*?''')"
    r"|(?P<rstr>[rR]\"[^\"\r\n]*\"|[rR]'[^'\r\n]*')"
    r"|(?P<str>[&^]?\"(?:\\.|[^\"\\\r\n])*\"|[&^]?'(?:\\.|[^'\\\r\n])*')"
    r"|(?P<cmt>#[^\r\n]*)"
)

_LEX_STRIP_FAST_RE = re.compile(
    r"(?P<rstr>[rR]\"[^\"\r\n]*\"|[rR]'[^'\r\n]*')"
    r"|(?P<str>[&^]?\"(?:\\.|[^\"\\\r\n])*\"|[&^]?'(?:\\.|[^'\\\r\n])*')"
    r"|(?P<cmt>#[^\r\n]*)"
)

_IDENT_RE = re.compile(r"\b[A-Za-z_][A-Za-z0-9_]*\b")
_CLASS_NAME_RE = re.compile(r"^class_name\s+([A-Za-z_][A-Za-z0-9_]*)\b")
_EXTENDS_RE = re.compile(r"^extends\s+([A-Za-z_][A-Za-z0-9_.]*|\"[^\"]+\"|'[^']+')")
_INNER_CLASS_RE = re.compile(
    r"^class\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s+extends\s+([A-Za-z_][A-Za-z0-9_.]*|\"[^\"]+\"|'[^']+'))?\s*:"
)
_FUNC_RE = re.compile(r"^(?:(?P<static>static)\s+)?(?:abstract\s+)?func\s+(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*\(")
_SIGNAL_RE = re.compile(r"^signal\s+([A-Za-z_][A-Za-z0-9_]*)\b")
_CONST_RE = re.compile(r"^const\s+([A-Za-z_][A-Za-z0-9_]*)\b")
_CONST_RES_PATH_RE = re.compile(
    r"^const\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*String\s*)?:?=\s*[\"'](res://[^\"'\r\n]+)[\"']"
)
_ENUM_RE = re.compile(r"^enum(?:\s+([A-Za-z_][A-Za-z0-9_]*))?\s*\{")
_VAR_RE = re.compile(r"^(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b")

_PRELOAD_LITERAL_RE = re.compile(r"\b(?:preload|load)\s*\(\s*[\"'](res://[^\"'\r\n]+)[\"']\s*\)")
_LOAD_IDENT_RE = re.compile(r"\bload\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)")

_DOT_EMIT_RE = re.compile(r"(?:^|[^\w])([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*emit\s*\(")
_EMIT_SIGNAL_RE = re.compile(r"\bemit_signal\s*\(\s*[&^]?[\"']([A-Za-z_][A-Za-z0-9_]*)[\"']")
_DYN_CONNECT_RE = re.compile(r"\bconnect\s*\(\s*[&^]?[\"']([A-Za-z_][A-Za-z0-9_]*)[\"']")
_DOT_CONNECT_RE = re.compile(r"(?:^|[^\w])([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*connect\s*\(")

_TSCN_EXT_RES_RE = re.compile(r"\[ext_resource\b([^\]]*)\]")
_TSCN_ATTR_PATH_RE = re.compile(r'\bpath="([^"]+)"')
_TSCN_ATTR_TYPE_RE = re.compile(r'\btype="([^"]+)"')


# ---------------------------------------------------------------------------
# Path & text normalization helpers
# ---------------------------------------------------------------------------


def default_repo_root() -> Path:
    """Resolve the repository root relative to tools/qa/gd_index.py."""
    return Path(__file__).resolve().parents[2]


def normalize_rel_path(raw: str, root: Path | None = None) -> str:
    """Normalize a user-provided path (res://, Windows backslash, or abs path) to repo-relative POSIX."""
    s = raw.strip()
    if s.startswith("res://"):
        s = s[6:]
    s = s.replace("\\", "/")
    if root is not None:
        candidate = Path(raw)
        if candidate.is_absolute():
            try:
                return candidate.resolve().relative_to(root.resolve()).as_posix()
            except ValueError:
                pass
    while s.startswith("./"):
        s = s[2:]
    return s.lstrip("/").rstrip("/")


def classify_scope(rel_path: str) -> str:
    """Return top-level scope ('src', 'tests', 'tools', 'native', or 'other') for a repo-relative POSIX path."""
    head = rel_path.split("/", 1)[0] if "/" in rel_path else ""
    if head in ALL_SCOPES:
        return head
    return "other"


def is_cpp_path(rel_path: str) -> bool:
    """Return True if `rel_path` has a C/C++ source or header extension."""
    low = rel_path.lower()
    return low.endswith(CPP_EXTENSIONS)


def _normalize_newlines(text: str) -> str:
    if text.startswith("\ufeff"):
        text = text[1:]
    if "\r" in text:
        text = text.replace("\r\n", "\n").replace("\r", "\n")
    return text


def strip_strings_and_comments(text: str) -> tuple[str, set[int]]:
    """Replace all GDScript strings and # comments with inert placeholders while preserving line numbers.

    Returns ``(code_only_text, tq_continuation_lines)`` where ``tq_continuation_lines`` holds
    1-indexed line numbers that lie inside a multiline triple-quoted string after its opening line.
    """
    tq_cont: set[int] = set()
    if '"""' not in text and "'''" not in text:
        def _repl_fast(match: re.Match[str]) -> str:
            return "" if match.group("cmt") is not None else '""'

        return _LEX_STRIP_FAST_RE.sub(_repl_fast, text), tq_cont

    # Precompute newline positions only when a multiline triple-quoted string actually appears.
    newline_offsets: list[int] | None = None

    def _repl(match: re.Match[str]) -> str:
        nonlocal newline_offsets
        if match.group("tq") is not None:
            raw = match.group(0)
            nl_count = raw.count("\n")
            if nl_count > 0:
                if newline_offsets is None:
                    newline_offsets = [i for i, ch in enumerate(text) if ch == "\n"]
                start_line = bisect.bisect_left(newline_offsets, match.start()) + 1
                for ln in range(start_line + 1, start_line + nl_count + 1):
                    tq_cont.add(ln)
                return '""' + ("\n" * nl_count)
            return '""'
        if match.group("cmt") is not None:
            return ""
        return '""'

    stripped = _LEX_STRIP_RE.sub(_repl, text)
    return stripped, tq_cont


def strip_comments_only(text: str) -> str:
    """Strip `#` comments while preserving string literals and line numbers."""
    if "#" not in text:
        return text

    def _repl(match: re.Match[str]) -> str:
        if match.group("cmt") is not None:
            return ""
        return match.group(0)

    if '"""' not in text and "'''" not in text:
        return _LEX_STRIP_FAST_RE.sub(_repl, text)
    return _LEX_STRIP_RE.sub(_repl, text)


def _indent_width(line: str) -> int:
    """Return indentation width (tabs expanded to 4 spaces) of a line."""
    i = 0
    w = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if ch == " ":
            w += 1
        elif ch == "\t":
            w += 4
        else:
            break
        i += 1
    return w


def _paren_delta(code_line: str) -> int:
    """Return net change in (), [], {} depth for a string/comment-stripped code line."""
    return (
        code_line.count("(")
        + code_line.count("[")
        + code_line.count("{")
        - code_line.count(")")
        - code_line.count("]")
        - code_line.count("}")
    )


def _strip_leading_annotations(code: str) -> tuple[list[str], str]:
    """Strip leading `@annotation` / `@annotation(...)` prefixes from a stripped statement.

    Returns ``(annotation_names, remaining_code)``.
    """
    annots: list[str] = []
    s = code.lstrip()
    while s.startswith("@"):
        m = re.match(r"^@([A-Za-z_][A-Za-z0-9_]*)", s)
        if not m:
            break
        annots.append(m.group(1))
        pos = m.end()
        # Skip optional balanced (...) argument list on the same line
        if pos < len(s) and s[pos] == "(":
            depth = 0
            while pos < len(s):
                if s[pos] == "(":
                    depth += 1
                elif s[pos] == ")":
                    depth -= 1
                    if depth == 0:
                        pos += 1
                        break
                pos += 1
        s = s[pos:].lstrip()
    return annots, s


def _clean_signature(raw_lines: list[str], *, strip_colon_and_body: bool) -> str:
    """Collapse a single- or multi-line declaration header into a clean single-line signature."""
    joined = " ".join(part.strip() for part in raw_lines if part.strip())
    # Remove any leading annotations attached to the first line
    _, joined = _strip_leading_annotations(joined)
    if strip_colon_and_body:
        # Find the header-closing ':' at paren depth 0 after the parameter list closes.
        in_str: str | None = None
        esc = False
        depth = 0
        seen_paren = False
        colon_idx = -1
        for idx, ch in enumerate(joined):
            if in_str is not None:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == in_str:
                    in_str = None
                continue
            if ch in ('"', "'"):
                in_str = ch
                continue
            if ch in "([{":
                depth += 1
                if ch == "(":
                    seen_paren = True
            elif ch in ")]}":
                depth = max(0, depth - 1)
            elif ch == ":" and depth == 0 and seen_paren:
                colon_idx = idx
                break
        if colon_idx >= 0:
            joined = joined[:colon_idx]
    # Normalize spacing cleanly
    joined = re.sub(r"\s+", " ", joined).strip()
    joined = re.sub(r"\(\s+", "(", joined)
    joined = re.sub(r"\s+\)", ")", joined)
    joined = re.sub(r",\s*\)", ")", joined)
    return joined


def _find_header_colon(stripped_header: str) -> tuple[bool, bool]:
    """Check if a stripped `func` header contains its closing `:` at paren depth 0.

    Returns ``(has_colon, has_inline_body)``.
    """
    depth = 0
    seen_paren = False
    for idx, ch in enumerate(stripped_header):
        if ch in "([{":
            depth += 1
            if ch == "(":
                seen_paren = True
        elif ch in ")]}":
            depth = max(0, depth - 1)
        elif ch == ":" and depth == 0 and seen_paren:
            after = stripped_header[idx + 1 :].strip()
            return True, bool(after)
    return False, False


def _find_enclosing_func(
    functions: list[dict[str, Any]],
    func_starts: list[int],
    lineno: int,
    top_class_name: str | None,
) -> str | None:
    """Return enclosing function name (or `InnerClass.func` for inner classes) for `lineno`."""
    if not functions:
        return None
    idx = bisect.bisect_right(func_starts, lineno) - 1
    if idx < 0:
        return None
    fn = functions[idx]
    if fn["line"] <= lineno <= fn["end_line"]:
        owner = fn.get("owner_class")
        if owner and owner != top_class_name:
            return f"{owner}.{fn['name']}"
        return fn["name"]
    return None


# ---------------------------------------------------------------------------
# GDScript & .tscn parsers
# ---------------------------------------------------------------------------


def parse_gd_source(text: str, rel_path: str) -> tuple[dict[str, Any], set[str]]:
    """Parse one GDScript file into a structured symbol record plus its set of code identifiers."""
    norm_text = _normalize_newlines(text)
    stripped_text, tq_cont = strip_strings_and_comments(norm_text)

    raw_lines = norm_text.split("\n")
    stripped_lines = stripped_text.split("\n")
    if len(raw_lines) > 1 and raw_lines[-1] == "":
        raw_lines.pop()
        stripped_lines.pop()
    line_count = len(raw_lines)

    class_name: str | None = None
    class_name_line: int | None = None
    extends_name: str | None = None

    inner_classes: list[dict[str, Any]] = []
    functions: list[dict[str, Any]] = []
    signals: list[dict[str, Any]] = []
    consts: list[dict[str, Any]] = []
    enums: list[dict[str, Any]] = []
    vars_list: list[dict[str, Any]] = []
    const_res_paths: dict[str, str] = {}

    # Stack of active inner classes:
    # {name, qualified_name, header_indent, body_indent, start_line, last_code_line, extends, record}
    class_stack: list[dict[str, Any]] = []

    # Active open function:
    # {record, indent, last_code_line}
    active_func: dict[str, Any] | None = None

    # Pending multiline header accumulation:
    # {kind: "func"|"signal", start_line, indent, is_static, name, owner_class, stripped_parts, raw_parts}
    pending_header: dict[str, Any] | None = None

    pending_annotations: list[str] = []
    pending_annot_indent: int | None = None

    paren_depth = 0
    prev_backslash_cont = False

    def _current_owner() -> str | None:
        if class_stack:
            return class_stack[-1]["qualified_name"]
        return class_name

    def _close_active_func() -> None:
        nonlocal active_func
        if active_func is not None:
            active_func["record"]["end_line"] = active_func["last_code_line"]
            active_func = None

    def _close_classes_to(indent: int) -> None:
        while class_stack and indent <= class_stack[-1]["header_indent"]:
            frame = class_stack.pop()
            frame["record"]["end_line"] = frame["last_code_line"]

    def _touch_open_scopes(lineno: int) -> None:
        if active_func is not None:
            active_func["last_code_line"] = lineno
        for frame in class_stack:
            frame["last_code_line"] = lineno

    def _at_class_member_level(indent: int) -> bool:
        if active_func is not None:
            return False
        if not class_stack:
            return indent == 0
        top = class_stack[-1]
        if top["body_indent"] is None:
            if indent > top["header_indent"]:
                top["body_indent"] = indent
                return True
            return False
        return indent == top["body_indent"]

    for idx in range(line_count):
        lineno = idx + 1
        sline = stripped_lines[idx]
        code_trimmed = sline.strip()

        is_cont = (paren_depth > 0) or prev_backslash_cont or (lineno in tq_cont)

        # Update multiline backslash continuation flag for the NEXT line
        next_backslash_cont = False
        if code_trimmed.endswith("\\"):
            next_backslash_cont = True

        # Continue accumulating a multiline func / signal header
        if pending_header is not None:
            cfree = strip_comments_only(raw_lines[idx])
            pending_header["stripped_parts"].append(sline)
            pending_header["raw_parts"].append(cfree)
            paren_depth = max(0, paren_depth + _paren_delta(sline))
            prev_backslash_cont = next_backslash_cont
            _touch_open_scopes(lineno)

            if pending_header["kind"] == "func":
                joined_stripped = " ".join(p.strip() for p in pending_header["stripped_parts"])
                has_colon, has_inline_body = _find_header_colon(joined_stripped)
                if paren_depth == 0 and has_colon:
                    sig = _clean_signature(pending_header["raw_parts"], strip_colon_and_body=True)
                    rec = {
                        "name": pending_header["name"],
                        "owner_class": pending_header["owner_class"],
                        "is_static": pending_header["is_static"],
                        "line": pending_header["start_line"],
                        "end_line": lineno,
                        "signature": sig,
                    }
                    functions.append(rec)
                    if not has_inline_body:
                        active_func = {
                            "record": rec,
                            "indent": pending_header["indent"],
                            "last_code_line": lineno,
                        }
                    pending_header = None
            else:
                if paren_depth == 0 and not next_backslash_cont:
                    sig = _clean_signature(pending_header["raw_parts"], strip_colon_and_body=False)
                    signals.append(
                        {
                            "name": pending_header["name"],
                            "owner_class": pending_header["owner_class"],
                            "line": pending_header["start_line"],
                            "signature": sig,
                        }
                    )
                    pending_header = None
            continue

        # Blank or comment-only lines (outside triple-quoted continuations)
        if not code_trimmed:
            if lineno in tq_cont:
                _touch_open_scopes(lineno)
            prev_backslash_cont = False
            continue

        # Continuation lines inside (), [], {}, \, or triple-quoted strings
        if is_cont:
            paren_depth = max(0, paren_depth + _paren_delta(sline))
            prev_backslash_cont = next_backslash_cont
            _touch_open_scopes(lineno)
            continue

        indent = _indent_width(sline)

        # Close open function / inner classes when dedented
        if active_func is not None and indent <= active_func["indent"]:
            _close_active_func()
        if class_stack and indent <= class_stack[-1]["header_indent"]:
            _close_classes_to(indent)

        # Reset stacked annotations if indentation changed
        if pending_annotations and pending_annot_indent is not None and indent != pending_annot_indent:
            pending_annotations = []
            pending_annot_indent = None

        # Update paren depth & backslash continuation for this line
        line_paren_delta = _paren_delta(sline)
        paren_depth = max(0, paren_depth + line_paren_delta)
        prev_backslash_cont = next_backslash_cont

        # Inside an active function body: only update last_code_line
        if active_func is not None:
            _touch_open_scopes(lineno)
            continue

        # Only inspect declarations at top level (indent 0) or inner-class body indent
        if not _at_class_member_level(indent):
            _touch_open_scopes(lineno)
            continue

        # Touch enclosing inner classes for this member line
        _touch_open_scopes(lineno)

        # Strip leading @annotations on this line
        line_annots, stmt = _strip_leading_annotations(code_trimmed)
        if line_annots:
            if not stmt:
                pending_annotations.extend(line_annots)
                pending_annot_indent = indent
                continue
            combined_annots = pending_annotations + line_annots
        else:
            combined_annots = pending_annotations
        pending_annotations = []
        pending_annot_indent = None

        # 1. Top-level class_name
        if not class_stack and stmt.startswith("class_name"):
            m = _CLASS_NAME_RE.match(stmt)
            if m:
                class_name = m.group(1)
                class_name_line = lineno
                continue

        # 2. extends (top-level or inner class)
        if stmt.startswith("extends"):
            _, raw_stmt = _strip_leading_annotations(strip_comments_only(raw_lines[idx]).strip())
            m = _EXTENDS_RE.match(raw_stmt)
            if m:
                ext_val = m.group(1).strip().strip('"').strip("'")
                if class_stack:
                    if class_stack[-1]["record"]["extends"] is None:
                        class_stack[-1]["record"]["extends"] = ext_val
                else:
                    extends_name = ext_val
                continue

        # 3. Inner class declaration
        if stmt.startswith("class "):
            _, raw_stmt = _strip_leading_annotations(strip_comments_only(raw_lines[idx]).strip())
            m = _INNER_CLASS_RE.match(raw_stmt)
            if m:
                ic_name = m.group(1)
                ic_ext = m.group(2)
                if ic_ext is not None:
                    ic_ext = ic_ext.strip().strip('"').strip("'")
                qualified = f"{class_stack[-1]['qualified_name']}.{ic_name}" if class_stack else ic_name
                ic_rec = {
                    "name": ic_name,
                    "start_line": lineno,
                    "end_line": lineno,
                    "extends": ic_ext,
                }
                inner_classes.append(ic_rec)
                class_stack.append(
                    {
                        "name": ic_name,
                        "qualified_name": qualified,
                        "header_indent": indent,
                        "body_indent": None,
                        "start_line": lineno,
                        "last_code_line": lineno,
                        "record": ic_rec,
                    }
                )
                continue

        # 4. Function declaration (single-line or multiline header)
        m = _FUNC_RE.match(stmt)
        if m:
            _, raw_stmt = _strip_leading_annotations(strip_comments_only(raw_lines[idx]).strip())
            fn_name = m.group("name")
            is_static = m.group("static") is not None
            owner = _current_owner()
            has_colon, has_inline_body = _find_header_colon(stmt)
            if paren_depth == 0 and has_colon:
                sig = _clean_signature([raw_stmt], strip_colon_and_body=True)
                rec = {
                    "name": fn_name,
                    "owner_class": owner,
                    "is_static": is_static,
                    "line": lineno,
                    "end_line": lineno,
                    "signature": sig,
                }
                functions.append(rec)
                if not has_inline_body:
                    active_func = {
                        "record": rec,
                        "indent": indent,
                        "last_code_line": lineno,
                    }
            else:
                pending_header = {
                    "kind": "func",
                    "start_line": lineno,
                    "indent": indent,
                    "is_static": is_static,
                    "name": fn_name,
                    "owner_class": owner,
                    "stripped_parts": [stmt],
                    "raw_parts": [raw_stmt],
                }
            continue

        # 5. Signal declaration
        if stmt.startswith("signal"):
            m = _SIGNAL_RE.match(stmt)
            if m:
                _, raw_stmt = _strip_leading_annotations(strip_comments_only(raw_lines[idx]).strip())
                sig_name = m.group(1)
                owner = _current_owner()
                if paren_depth == 0 and not prev_backslash_cont:
                    sig = _clean_signature([raw_stmt], strip_colon_and_body=False)
                    signals.append(
                        {
                            "name": sig_name,
                            "owner_class": owner,
                            "line": lineno,
                            "signature": sig,
                        }
                    )
                else:
                    pending_header = {
                        "kind": "signal",
                        "start_line": lineno,
                        "indent": indent,
                        "is_static": False,
                        "name": sig_name,
                        "owner_class": owner,
                        "stripped_parts": [stmt],
                        "raw_parts": [raw_stmt],
                    }
                continue

        # 6. Const declaration (class-level)
        if stmt.startswith("const"):
            m = _CONST_RE.match(stmt)
            if m:
                cname = m.group(1)
                consts.append(
                    {
                        "name": cname,
                        "owner_class": _current_owner(),
                        "line": lineno,
                    }
                )
                if "res://" in raw_lines[idx]:
                    _, raw_stmt = _strip_leading_annotations(strip_comments_only(raw_lines[idx]).strip())
                    cm = _CONST_RES_PATH_RE.match(raw_stmt)
                    if cm:
                        const_res_paths[cm.group(1)] = cm.group(2)
                continue

        # 7. Enum declaration (class-level)
        if stmt.startswith("enum"):
            m = _ENUM_RE.match(stmt)
            if m:
                ename = m.group(1) or "(anonymous)"
                enums.append(
                    {
                        "name": ename,
                        "owner_class": _current_owner(),
                        "line": lineno,
                    }
                )
                continue

        # 8. Var declaration (class-level)
        m = _VAR_RE.match(stmt)
        if m:
            vname = m.group(1)
            exported = any(a == "export" or a.startswith("export_") for a in combined_annots)
            vars_list.append(
                {
                    "name": vname,
                    "owner_class": _current_owner(),
                    "line": lineno,
                    "exported": exported,
                }
            )
            continue

    # Close any open function/inner classes at EOF
    _close_active_func()
    _close_classes_to(-1)

    # Backfill owner_class for top-level declarations encountered before `class_name`
    if class_name is not None:
        for coll in (functions, signals, consts, enums, vars_list):
            for item in coll:
                if item["owner_class"] is None:
                    item["owner_class"] = class_name

    # Extract preload(...) / load(...) res:// paths (comment-stripped only on matching lines)
    preload_set: set[str] = set()
    if "res://" in norm_text and ("preload" in norm_text or "load" in norm_text):
        for idx, sline in enumerate(stripped_lines):
            if "preload" not in sline and "load" not in sline:
                continue
            cfree = strip_comments_only(raw_lines[idx])
            for pm in _PRELOAD_LITERAL_RE.finditer(cfree):
                preload_set.add(pm.group(1))
    if const_res_paths:
        for lm in _LOAD_IDENT_RE.finditer(stripped_text):
            ident = lm.group(1)
            if ident in const_res_paths:
                preload_set.add(const_res_paths[ident])

    # Extract signal emit / connect sites across the file with enclosing function attribution
    func_starts = [fn["line"] for fn in functions]
    signal_sites: list[dict[str, Any]] = []
    for idx in range(line_count):
        sline = stripped_lines[idx]
        if ".emit" not in sline and "emit_signal" not in sline and "connect" not in sline:
            continue
        lineno = idx + 1
        cfree = strip_comments_only(raw_lines[idx])
        snippet = raw_lines[idx].strip()
        enclosing = _find_enclosing_func(functions, func_starts, lineno, class_name)

        seen_on_line: set[tuple[str, str]] = set()

        # 1. Dynamic emit_signal("sig", ...) / emit_signal(&"sig", ...)
        for sm in _EMIT_SIGNAL_RE.finditer(cfree):
            key = (sm.group(1), "emit")
            if key not in seen_on_line:
                seen_on_line.add(key)
                signal_sites.append(
                    {
                        "signal": sm.group(1),
                        "kind": "emit",
                        "line": lineno,
                        "enclosing_func": enclosing,
                        "snippet": snippet,
                    }
                )

        # 2. Godot 4 sig.emit(...)
        for sm in _DOT_EMIT_RE.finditer(sline):
            key = (sm.group(1), "emit")
            if key not in seen_on_line:
                seen_on_line.add(key)
                signal_sites.append(
                    {
                        "signal": sm.group(1),
                        "kind": "emit",
                        "line": lineno,
                        "enclosing_func": enclosing,
                        "snippet": snippet,
                    }
                )

        # 3. Dynamic obj.connect("sig", ...) vs Godot 4 sig.connect(...)
        dyn_connect_spans: list[tuple[int, int]] = []
        for sm in _DYN_CONNECT_RE.finditer(cfree):
            dyn_connect_spans.append((sm.start(), sm.end()))
            key = (sm.group(1), "connect")
            if key not in seen_on_line:
                seen_on_line.add(key)
                signal_sites.append(
                    {
                        "signal": sm.group(1),
                        "kind": "connect",
                        "line": lineno,
                        "enclosing_func": enclosing,
                        "snippet": snippet,
                    }
                )

        if not dyn_connect_spans:
            for sm in _DOT_CONNECT_RE.finditer(sline):
                key = (sm.group(1), "connect")
                if key not in seen_on_line:
                    seen_on_line.add(key)
                    signal_sites.append(
                        {
                            "signal": sm.group(1),
                            "kind": "connect",
                            "line": lineno,
                            "enclosing_func": enclosing,
                            "snippet": snippet,
                        }
                    )

    # All code-only identifier tokens (for computing exact class_name references)
    code_idents = set(_IDENT_RE.findall(stripped_text))

    entry: dict[str, Any] = {
        "scope": classify_scope(rel_path),
        "line_count": line_count,
        "class_name": class_name,
        "class_name_line": class_name_line,
        "extends": extends_name,
        "inner_classes": inner_classes,
        "functions": functions,
        "signals": signals,
        "consts": consts,
        "enums": enums,
        "vars": vars_list,
        "preloads": sorted(preload_set),
        "signal_sites": signal_sites,
        "class_refs": [],
    }
    return entry, code_idents


def parse_tscn_source(text: str) -> dict[str, Any]:
    """Parse [ext_resource ... path='res://...'] references to .gd and .tscn files from a .tscn."""
    ext_resources: list[dict[str, str]] = []
    seen_paths: set[str] = set()
    for m in _TSCN_EXT_RES_RE.finditer(text):
        attrs = m.group(1)
        pm = _TSCN_ATTR_PATH_RE.search(attrs)
        if not pm:
            continue
        res_path = pm.group(1)
        lower = res_path.lower()
        if not res_path.startswith("res://") or not (lower.endswith(".gd") or lower.endswith(".tscn")):
            continue
        if res_path in seen_paths:
            continue
        seen_paths.add(res_path)
        tm = _TSCN_ATTR_TYPE_RE.search(attrs)
        ext_resources.append(
            {
                "type": tm.group(1) if tm else ("Script" if lower.endswith(".gd") else "PackedScene"),
                "path": res_path,
            }
        )
    return {"ext_resources": ext_resources}


# ---------------------------------------------------------------------------
# Native C++ lexer & parser (stdlib-only, comment/string/raw-string aware)
# ---------------------------------------------------------------------------

_CPP_LEX_FULL_RE = re.compile(
    r"(?P<lcmt>//[^\r\n]*)"
    r"|(?P<bcmt>/\*[\s\S]*?\*/)"
    r'|(?P<rstr>(?<![A-Za-z0-9_])(?:u8|[uUL])?R"(?P<rdelim>[^()\s\\]{0,16})\([\s\S]*?\)(?P=rdelim)")'
    r'|(?P<str>"(?:\\[\s\S]|[^"\\\r\n])*")'
    r"|(?P<num>(?:\b[0-9]|\.[0-9])(?:[eEpP][+-]|[0-9A-Za-z_.])*'[0-9A-Za-z_](?:[eEpP][+-]|'[0-9A-Za-z_]|[0-9A-Za-z_.])*)"
    r"|(?P<chr>(?:\b(?:u8|[uUL]))?'(?:\\.|[^'\\\r\n])*')"
)

_CPP_LEX_FAST_RE = re.compile(
    r"(?P<lcmt>//[^\r\n]*)"
    r"|(?P<bcmt>/\*[\s\S]*?\*/)"
    r'|(?P<str>"(?:\\[\s\S]|[^"\\\r\n])*")'
    r"|(?P<num>(?:\b[0-9]|\.[0-9])(?:[eEpP][+-]|[0-9A-Za-z_.])*'[0-9A-Za-z_](?:[eEpP][+-]|'[0-9A-Za-z_]|[0-9A-Za-z_.])*)"
    r"|(?P<chr>(?:\b(?:u8|[uUL]))?'(?:\\.|[^'\\\r\n])*')"
)

_CPP_INCLUDE_QUOTED_RE = re.compile(r'^\s*#\s*include\s+"([^"]+)"')
_CPP_DEFINE_RE = re.compile(r"^\s*#\s*define\s+([A-Za-z_][A-Za-z0-9_]*)(\([^)]*\))?")
_CPP_STRUCT_TOKEN_RE = re.compile(r"[{};()\[\]]")
_CPP_BRACE_RE = re.compile(r"[{}]")
_CPP_NL_RE = re.compile(r"\n")
_CPP_ACCESS_SPEC_RE = re.compile(r"^(?:public|private|protected)\s*:\s*")
_CPP_LEADING_ATTR_RE = re.compile(r"^\[\[[^\]]*\]\]\s*")
_CPP_LEADING_MACRO_CALL_RE = re.compile(r"^[A-Z_][A-Z0-9_]{2,}\s*\([^;{}()]*\)\s+(?=\S)")
_CPP_NAMESPACE_RE = re.compile(
    r"^(?:inline\s+)?namespace(?:\s+([A-Za-z_][A-Za-z0-9_]*(?:\s*::\s*[A-Za-z_][A-Za-z0-9_]*)*))?\s*$"
)
_CPP_EXTERN_BLOCK_RE = re.compile(r'^extern\s+"[^"]*"\s*$')
_CPP_ENUM_HDR_RE = re.compile(
    r"^(?:typedef\s+)?enum(?:\s+(?:class|struct))?(?:\s+([A-Za-z_][A-Za-z0-9_]*(?:\s*::\s*[A-Za-z_][A-Za-z0-9_]*)*))?(?:\s*:\s*[^;{]+)?\s*$"
)
_CPP_TYPE_HDR_RE = re.compile(r"^(?:typedef\s+)?(?P<kind>class|struct|union)\b(?P<rest>[\s\S]*)$")
_CPP_QUAL_IDENT_RE = re.compile(
    r"(?P<qual>(?:[A-Za-z_][A-Za-z0-9_]*(?:\s*<[^;{}()]*>)?\s*::\s*)*)(?P<name>~?[A-Za-z_][A-Za-z0-9_]*)\s*$"
)
_CPP_OPERATOR_RE = re.compile(
    r"(?P<qual>(?:[A-Za-z_][A-Za-z0-9_]*(?:\s*<[^;{}()]*>)?\s*::\s*)*)"
    r"(?P<name>operator\s*(?:\(\s*\)|\[\s*\]|<<=|>>=|->\*|<=>|==|!=|<=|>=|&&|\|\||\+\+|--|<<|>>|->|[+\-*/%^&|]=|[+\-*/%^&|~!=<>?,]|new\s*\[\s*\]|delete\s*\[\s*\]|new|delete))\s*$"
)
_CPP_TRAILING_OK_RE = re.compile(
    r"^(?:$|const\b|volatile\b|mutable\b|noexcept\b|override\b|final\b|requires\b|throw\b|->|:|&&|&|\[\[|__attribute__)"
)
_CPP_CONTROL_KEYWORDS: frozenset[str] = frozenset(
    {
        "if",
        "for",
        "while",
        "switch",
        "catch",
        "else",
        "do",
        "try",
        "return",
        "sizeof",
        "alignof",
        "decltype",
        "static_assert",
        "requires",
        "throw",
        "co_return",
        "co_await",
        "co_yield",
        "new",
        "delete",
        "case",
        "goto",
        "alignas",
    }
)
_CPP_SKIP_BEFORE_PAREN: frozenset[str] = frozenset(
    {"alignas", "decltype", "__attribute__", "__declspec", "noexcept", "sizeof", "alignof", "typeof"}
)


def strip_cpp_strings_and_comments(text: str) -> str:
    """Replace C/C++ comments, strings, char literals, and raw strings while preserving exact offsets & line numbers."""
    rx = _CPP_LEX_FULL_RE if 'R"' in text else _CPP_LEX_FAST_RE

    def _repl(match: re.Match[str]) -> str:
        kind = match.lastgroup
        raw = match.group(0)
        if kind == "num":
            return raw
        if kind == "lcmt":
            return " " * len(raw)
        if kind == "bcmt":
            if "\n" in raw:
                return "\n".join(" " * len(part) for part in raw.split("\n"))
            return " " * len(raw)
        if kind == "chr":
            return "'" + (" " * (len(raw) - 2)) + "'"
        if "\n" in raw:
            inner = "\n".join(" " * len(part) for part in raw[1:-1].split("\n"))
            return '"' + inner + '"'
        return '"' + (" " * (len(raw) - 2)) + '"'

    return rx.sub(_repl, text)


def strip_cpp_comments_only(text: str) -> str:
    """Strip C/C++ `//` and `/* */` comments while preserving strings and line numbers."""
    if "//" not in text and "/*" not in text:
        return text
    rx = _CPP_LEX_FULL_RE if 'R"' in text else _CPP_LEX_FAST_RE

    def _repl(match: re.Match[str]) -> str:
        kind = match.lastgroup
        if kind == "lcmt":
            return ""
        if kind == "bcmt":
            raw = match.group(0)
            return " " + ("\n" * raw.count("\n")) if "\n" in raw else " "
        return match.group(0)

    return rx.sub(_repl, text)


def _cpp_skip_template_prefix(s: str) -> tuple[str, int]:
    """Strip one or more leading `template <...>` prefixes from `s`. Returns `(rest, consumed_offset)`."""
    pos = 0
    n = len(s)
    while True:
        while pos < n and s[pos].isspace():
            pos += 1
        if not s.startswith("template", pos):
            break
        after = pos + 8
        if after < n and (s[after].isalnum() or s[after] == "_"):
            break
        while after < n and s[after].isspace():
            after += 1
        if after >= n or s[after] != "<":
            break
        depth = 0
        i = after
        while i < n:
            ch = s[i]
            if ch == "<":
                depth += 1
            elif ch == ">":
                depth -= 1
                if depth == 0:
                    pos = i + 1
                    break
            i += 1
        else:
            break
    while pos < n and s[pos].isspace():
        pos += 1
    return s[pos:], pos


def _cpp_strip_leading_noise(s: str) -> tuple[str, int]:
    """Strip leading whitespace, `public:`/`private:`/`protected:`, `[[...]]`, and macro calls like `GDCLASS(...)`."""
    pos = 0
    n = len(s)
    while pos < n:
        while pos < n and s[pos].isspace():
            pos += 1
        if pos >= n:
            break
        m = _CPP_ACCESS_SPEC_RE.match(s, pos)
        if m:
            pos = m.end()
            continue
        m = _CPP_LEADING_ATTR_RE.match(s, pos)
        if m:
            pos = m.end()
            continue
        m = _CPP_LEADING_MACRO_CALL_RE.match(s, pos)
        if m:
            # Ensure we do not strip a macro that is followed directly by trailing qualifiers (i.e. a function)
            tail = s[m.end() :]
            if tail and not tail.startswith((":", "->", "const", "noexcept", "override", "final")):
                pos = m.end()
                continue
        break
    return s[pos:], pos


def _cpp_has_top_level_equals(s: str) -> bool:
    """Return True if `s` contains an assignment `=` at paren/bracket/angle depth 0 (ignoring `operator=`, `==`, `!=`, `<=`, `>=`)."""
    p_depth = 0
    a_depth = 0
    n = len(s)
    i = 0
    while i < n:
        ch = s[i]
        if ch in "([":
            p_depth += 1
        elif ch in ")]":
            p_depth = max(0, p_depth - 1)
        elif p_depth == 0:
            if ch == "<":
                a_depth += 1
            elif ch == ">" and a_depth > 0:
                a_depth -= 1
            elif ch == "=" and a_depth == 0:
                prev_ch = s[i - 1] if i > 0 else ""
                next_ch = s[i + 1] if i + 1 < n else ""
                if next_ch == "=" or prev_ch in ("!", "<", ">", "=", "+", "-", "*", "/", "%", "&", "|", "^"):
                    i += 2 if next_ch == "=" else 1
                    continue
                # Ignore `operator=`
                prefix = s[:i].rstrip()
                if prefix.endswith("operator") and (len(prefix) == 8 or not (prefix[-9].isalnum() or prefix[-9] == "_")):
                    i += 1
                    continue
                return True
        i += 1
    return False


def _cpp_strip_template_args(qual: str) -> str:
    """Strip `<...>` template arguments and extra whitespace from a C++ qualifier like `Foo<T>::Bar`."""
    out: list[str] = []
    depth = 0
    for ch in qual:
        if ch == "<":
            depth += 1
        elif ch == ">":
            depth = max(0, depth - 1)
        elif depth == 0:
            out.append(ch)
    cleaned = "".join(out)
    parts = [p.strip() for p in cleaned.split("::") if p.strip()]
    return "::".join(parts)


def _cpp_join_owner(scope_owner: str | None, extra_qual: str | None) -> str | None:
    parts: list[str] = []
    if scope_owner:
        parts.extend(p for p in scope_owner.split("::") if p)
    if extra_qual:
        cleaned = _cpp_strip_template_args(extra_qual)
        if cleaned:
            parts.extend(p for p in cleaned.split("::") if p)
    return "::".join(parts) if parts else None


def _cpp_parse_type_header(hdr_body: str) -> tuple[str, str, str | None, str | None, int] | None:
    """Parse a `class`/`struct`/`union` header (already stripped of `template <...>`).

    Returns ``(kind, name, extra_qual, extends, name_offset)`` or ``None`` if not a type definition.
    """
    m = _CPP_TYPE_HDR_RE.match(hdr_body)
    if not m:
        return None
    kind = m.group("kind")
    rest_start = m.start("rest")
    rest_raw = hdr_body[rest_start:]
    ws_lead = len(rest_raw) - len(rest_raw.lstrip())
    rest_start += ws_lead
    rest = rest_raw[ws_lead:].rstrip()
    if not rest:
        return None
    # Strip alignas(...) or __attribute__((...)) immediately after class/struct/union
    attr_m = re.match(r"^(?:alignas|__attribute__|__declspec)\s*\([^)]*\)\s*", rest)
    if attr_m:
        rest_start += attr_m.end()
        rest = rest[attr_m.end() :]
    # Split off inheritance `: public Base, ...` at angle/paren depth 0
    colon_idx = -1
    a_depth = 0
    p_depth = 0
    n = len(rest)
    i = 0
    while i < n:
        ch = rest[i]
        if ch == "<":
            a_depth += 1
        elif ch == ">":
            a_depth = max(0, a_depth - 1)
        elif ch == "(":
            p_depth += 1
        elif ch == ")":
            p_depth = max(0, p_depth - 1)
        elif ch == ":" and a_depth == 0 and p_depth == 0:
            if i + 1 < n and rest[i + 1] == ":":
                i += 2
                continue
            colon_idx = i
            break
        i += 1

    head = rest[:colon_idx].rstrip() if colon_idx >= 0 else rest
    extends_raw = rest[colon_idx + 1 :].strip() if colon_idx >= 0 else None

    # Reject elaborated function return types like `struct Foo *make_foo(...)`
    if "(" in head or ")" in head or "*" in head or "&" in head:
        return None

    # Strip trailing `final`
    head = re.sub(r"\bfinal\b\s*$", "", head).rstrip()
    if not head:
        return None

    # Extract last qualified identifier (handles export macros like `FC_API MyClass`)
    qm = _CPP_QUAL_IDENT_RE.search(head)
    if not qm:
        return None
    name = qm.group("name")
    if name.startswith("~") or name in _CPP_CONTROL_KEYWORDS:
        return None
    extra_qual = _cpp_strip_template_args(qm.group("qual") or "") or None
    name_offset = rest_start + qm.start("name")

    extends: str | None = None
    if extends_raw:
        # Clean `public godot::RefCounted` -> `godot::RefCounted`
        cleaned_bases: list[str] = []
        for base in extends_raw.split(","):
            b = re.sub(r"\b(?:public|private|protected|virtual)\b", "", base).strip()
            if b:
                cleaned_bases.append(re.sub(r"\s+", " ", b))
        extends = ", ".join(cleaned_bases) if cleaned_bases else None

    return kind, name, extra_qual, extends, name_offset


def _cpp_parse_func_header(hdr_body: str) -> tuple[str, str | None, bool, int] | None:
    """Parse a C++ function/method definition header (after stripping `template <...>`).

    Returns ``(name, extra_qual, is_static, name_offset)`` or ``None`` if not a function definition.
    """
    n = len(hdr_body)
    # Scan left-to-right to locate the function parameter list `(...)`
    pos = 0
    angle_depth = 0
    param_open = -1
    param_close = -1
    is_op_call = False

    while pos < n:
        ch = hdr_body[pos]
        if angle_depth == 0 and ch in ("<", ">"):
            # Skip `operator<`, `operator<=`, `operator<<`, `operator<<=`, `operator<=>`, `operator>`, `operator>=`, `operator>>`, `operator>>=`
            prefix = hdr_body[:pos].rstrip()
            if prefix.endswith("operator") and (len(prefix) == 8 or not (prefix[-9].isalnum() or prefix[-9] == "_")):
                if hdr_body.startswith(("<<=", ">>=", "<=>"), pos):
                    pos += 3
                elif hdr_body.startswith(("<<", ">>", "<=", ">="), pos):
                    pos += 2
                else:
                    pos += 1
                continue
        if ch == "<":
            angle_depth += 1
        elif ch == ">" and angle_depth > 0:
            angle_depth -= 1
        elif ch == "(" and angle_depth == 0:
            # Find matching `)`
            depth = 0
            j = pos
            while j < n:
                if hdr_body[j] == "(":
                    depth += 1
                elif hdr_body[j] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            if j >= n:
                return None

            before = hdr_body[:pos].rstrip()
            # Check if this `(...)` belongs to `alignas(...)`, `decltype(...)`, etc.
            tok_m = re.search(r"([A-Za-z_][A-Za-z0-9_]*)\s*$", before)
            if tok_m and tok_m.group(1) in _CPP_SKIP_BEFORE_PAREN:
                pos = j + 1
                continue
            # Check `operator()` where `()` is part of the function name and the NEXT `(` is the param list
            if tok_m and tok_m.group(1) == "operator" and hdr_body[pos + 1 : j].strip() == "":
                is_op_call = True
                pos = j + 1
                # Next non-whitespace must be `(`
                while pos < n and hdr_body[pos].isspace():
                    pos += 1
                if pos < n and hdr_body[pos] == "(":
                    d2 = 0
                    k = pos
                    while k < n:
                        if hdr_body[k] == "(":
                            d2 += 1
                        elif hdr_body[k] == ")":
                            d2 -= 1
                            if d2 == 0:
                                break
                        k += 1
                    if k >= n:
                        return None
                    param_open = pos
                    param_close = k
                break

            param_open = pos
            param_close = j
            break
        pos += 1

    if param_open < 0 or param_close < 0:
        return None

    before_paren = hdr_body[:param_open].rstrip()
    after_paren = hdr_body[param_close + 1 :].strip()

    if not before_paren:
        return None
    if not _CPP_TRAILING_OK_RE.match(after_paren):
        return None

    # Extract name & qualifier
    op_m = _CPP_OPERATOR_RE.search(before_paren)
    if op_m:
        raw_op = re.sub(r"\s+", "", op_m.group("name"))
        # Preserve space for `operator new` / `operator delete`
        if raw_op in ("operatornew", "operatordelete", "operatornew[]", "operatordelete[]"):
            raw_op = "operator " + raw_op[8:]
        name = raw_op
        extra_qual = _cpp_strip_template_args(op_m.group("qual") or "") or None
        name_offset = op_m.start("name")
    else:
        if is_op_call:
            return None
        qm = _CPP_QUAL_IDENT_RE.search(before_paren)
        if not qm:
            return None
        name = qm.group("name")
        if name in _CPP_CONTROL_KEYWORDS:
            return None
        extra_qual = _cpp_strip_template_args(qm.group("qual") or "") or None
        name_offset = qm.start("name")

    is_static = bool(re.search(r"\bstatic\b", before_paren))
    return name, extra_qual, is_static, name_offset


def _cpp_parse_const_stmt(stmt_clean: str, in_class: bool) -> str | None:
    """If a `;`-terminated C++ statement is a `constexpr` or `const` constant definition, return its name."""
    if "constexpr" not in stmt_clean and "const" not in stmt_clean:
        return None
    if re.match(r"^(?:typedef|using|friend|return|static_assert|class|struct|enum|namespace)\b", stmt_clean):
        return None
    # Split on first top-level `=`
    p_depth = 0
    a_depth = 0
    eq_idx = -1
    for i, ch in enumerate(stmt_clean):
        if ch in "([":
            p_depth += 1
        elif ch in ")]":
            p_depth = max(0, p_depth - 1)
        elif p_depth == 0:
            if ch == "<":
                a_depth += 1
            elif ch == ">" and a_depth > 0:
                a_depth -= 1
            elif ch == "=" and a_depth == 0:
                eq_idx = i
                break
    if eq_idx < 0:
        return None
    lhs = stmt_clean[:eq_idx].strip()
    if "(" in lhs or ")" in lhs:
        return None
    has_constexpr = bool(re.search(r"\bconstexpr\b|\bconstinit\b", lhs))
    has_const = bool(re.search(r"\bconst\b", lhs))
    if not has_constexpr and not has_const:
        return None
    # Inside a class/struct, require `constexpr` or `static` to avoid indexing non-static member fields
    if in_class and not has_constexpr and not re.search(r"\bstatic\b", lhs):
        return None
    # Ignore reference aliases (`const Foo &ref = ...`)
    if "&" in lhs and not has_constexpr:
        return None
    # Strip trailing array brackets `[...]`
    lhs_no_arr = re.sub(r"(\s*\[[^\]]*\])+\s*$", "", lhs).strip()
    m = re.search(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*$", lhs_no_arr)
    if not m:
        return None
    name = m.group(1)
    if name in _CPP_CONTROL_KEYWORDS:
        return None
    return name


def _find_matching_brace(code_text: str, open_pos: int) -> int:
    """Fast C-speed scan from an opening `{` at `open_pos` to its matching `}`. Returns index or `-1`."""
    depth = 0
    for m in _CPP_BRACE_RE.finditer(code_text, open_pos):
        if m.group(0) == "{":
            depth += 1
        else:
            depth -= 1
            if depth == 0:
                return m.start()
    return -1


def _find_enclosing_cpp_func(
    functions: list[dict[str, Any]],
    func_starts: list[int],
    lineno: int,
) -> str | None:
    """Return enclosing C++ function name (`Owner::func` when qualified) for `lineno`."""
    if not functions:
        return None
    idx = bisect.bisect_right(func_starts, lineno) - 1
    if idx < 0:
        return None
    fn = functions[idx]
    if fn["line"] <= lineno <= fn["end_line"]:
        owner = fn.get("owner_class")
        return f"{owner}::{fn['name']}" if owner else fn["name"]
    return None


def parse_cpp_source(
    text: str,
    rel_path: str,
    *,
    collect_idents: bool = True,
) -> tuple[dict[str, Any], set[str]]:
    """Parse one C/C++ source or header file into a structured symbol record plus code identifiers."""
    norm_text = _normalize_newlines(text)
    stripped_text = strip_cpp_strings_and_comments(norm_text)

    raw_lines = norm_text.split("\n")
    stripped_lines = stripped_text.split("\n")
    if len(raw_lines) > 1 and raw_lines[-1] == "":
        raw_lines.pop()
        stripped_lines.pop()
    line_count = len(raw_lines)

    includes: list[str] = []
    seen_includes: set[str] = set()
    consts: list[dict[str, Any]] = []
    namespaces: list[dict[str, Any]] = []
    classes: list[dict[str, Any]] = []
    enums: list[dict[str, Any]] = []
    functions: list[dict[str, Any]] = []

    # Preprocessor pass: extract `#include "..."` and `#define` macros, and blank preprocessor lines
    # from `code_lines` so macro bodies containing `{` or `}` never corrupt brace-depth tracking.
    code_lines = list(stripped_lines)
    idx = 0
    while idx < line_count:
        sline = stripped_lines[idx]
        if sline.lstrip().startswith("#"):
            start_idx = idx
            end_idx = idx
            while end_idx + 1 < line_count and stripped_lines[end_idx].rstrip().endswith("\\"):
                end_idx += 1

            # Active `#include "..."` (stripped string keeps quotes; raw line holds actual path)
            if "include" in sline and '"' in sline:
                im = _CPP_INCLUDE_QUOTED_RE.match(raw_lines[start_idx])
                if im:
                    inc_path = im.group(1).replace("\\", "/")
                    if inc_path not in seen_includes:
                        seen_includes.add(inc_path)
                        includes.append(inc_path)
            elif "define" in sline:
                dm = _CPP_DEFINE_RE.match(sline)
                if dm:
                    mname = dm.group(1)
                    mparams = dm.group(2) or ""
                    consts.append(
                        {
                            "name": mname,
                            "owner_class": None,
                            "line": start_idx + 1,
                            "end_line": end_idx + 1,
                            "is_macro": True,
                            "signature": f"#define {mname}{mparams}",
                        }
                    )

            for k in range(start_idx, end_idx + 1):
                code_lines[k] = " " * len(stripped_lines[k])
            idx = end_idx + 1
            continue
        idx += 1

    code_text = "\n".join(code_lines)
    nl_offsets = [m.start() for m in _CPP_NL_RE.finditer(code_text)]

    def _pos_to_line(pos: int) -> int:
        return bisect.bisect_left(nl_offsets, pos) + 1

    # Stack of open scopes:
    # {kind: "namespace"|"extern"|"class"|"struct"|"union", owner_part: str|None, record: dict|None}
    scope_stack: list[dict[str, Any]] = []

    def _current_owner() -> str | None:
        parts = [fr["owner_part"] for fr in scope_stack if fr["owner_part"]]
        return "::".join(parts) if parts else None

    def _in_class() -> bool:
        return any(fr["kind"] in ("class", "struct", "union") for fr in scope_stack)

    text_len = len(code_text)
    stmt_start = 0
    scan_pos = 0
    paren_depth = 0

    while scan_pos < text_len:
        m = _CPP_STRUCT_TOKEN_RE.search(code_text, scan_pos)
        if not m:
            break
        tok = m.group(0)
        pos = m.start()

        if tok in ("(", "["):
            paren_depth += 1
            scan_pos = pos + 1
            continue
        if tok in (")", "]"):
            paren_depth = max(0, paren_depth - 1)
            scan_pos = pos + 1
            continue
        if paren_depth > 0:
            scan_pos = pos + 1
            continue

        if tok == ";":
            raw_stmt = code_text[stmt_start:pos]
            stmt_clean, off = _cpp_strip_leading_noise(raw_stmt)
            if stmt_clean:
                cname = _cpp_parse_const_stmt(stmt_clean, _in_class())
                if cname is not None:
                    abs_start = stmt_start + off
                    start_ln = _pos_to_line(abs_start)
                    end_ln = _pos_to_line(pos)
                    # Build clean signature from raw lines
                    sig_raw = strip_cpp_comments_only("\n".join(raw_lines[start_ln - 1 : end_ln]))
                    sig_raw = re.sub(r"\s+", " ", sig_raw).strip()
                    consts.append(
                        {
                            "name": cname,
                            "owner_class": _current_owner(),
                            "line": start_ln,
                            "end_line": end_ln,
                            "is_macro": False,
                            "signature": sig_raw,
                        }
                    )
            stmt_start = pos + 1
            scan_pos = pos + 1
            continue

        if tok == "}":
            if scope_stack:
                frame = scope_stack.pop()
                if frame["record"] is not None:
                    frame["record"]["end_line"] = _pos_to_line(pos)
            stmt_start = pos + 1
            scan_pos = pos + 1
            continue

        # tok == "{" at paren_depth == 0
        raw_hdr = code_text[stmt_start:pos]
        hdr_clean, noise_off = _cpp_strip_leading_noise(raw_hdr)
        hdr_abs_start = stmt_start + noise_off
        hdr_no_tpl, tpl_off = _cpp_skip_template_prefix(hdr_clean)

        # 1. Namespace block (`namespace foo { ... }`, `namespace a::b { ... }`, `namespace { ... }`)
        ns_m = _CPP_NAMESPACE_RE.match(hdr_no_tpl)
        if ns_m:
            ns_name = re.sub(r"\s+", "", ns_m.group(1)) if ns_m.group(1) else None
            ns_rec: dict[str, Any] | None = None
            if ns_name:
                start_ln = _pos_to_line(hdr_abs_start)
                ns_rec = {
                    "name": ns_name,
                    "owner_class": _current_owner(),
                    "start_line": start_ln,
                    "end_line": start_ln,
                    "signature": f"namespace {ns_name}",
                }
                namespaces.append(ns_rec)
            scope_stack.append({"kind": "namespace", "owner_part": ns_name, "record": ns_rec})
            stmt_start = pos + 1
            scan_pos = pos + 1
            continue

        # 2. `extern "C" { ... }` linkage block (transparent scope)
        if _CPP_EXTERN_BLOCK_RE.match(hdr_no_tpl):
            scope_stack.append({"kind": "extern", "owner_part": None, "record": None})
            stmt_start = pos + 1
            scan_pos = pos + 1
            continue

        # 3. `enum` / `enum class` / `enum struct`
        if hdr_no_tpl.startswith(("enum ", "enum\t", "enum\n", "typedef enum")) or hdr_no_tpl == "enum":
            em = _CPP_ENUM_HDR_RE.match(hdr_no_tpl)
            if em and not _cpp_has_top_level_equals(hdr_no_tpl):
                close_pos = _find_matching_brace(code_text, pos)
                if close_pos < 0:
                    break
                start_ln = _pos_to_line(hdr_abs_start)
                end_ln = _pos_to_line(close_pos)
                raw_ename = re.sub(r"\s+", "", em.group(1)) if em.group(1) else "(anonymous)"
                extra_q: str | None = None
                ename = raw_ename
                if "::" in raw_ename:
                    qpart, ename = raw_ename.rsplit("::", 1)
                    extra_q = qpart
                name_ln = (
                    _pos_to_line(hdr_abs_start + tpl_off + em.end(1) - len(ename))
                    if em.group(1)
                    else start_ln
                )
                sig = re.sub(r"\s+", " ", hdr_no_tpl).strip()
                enums.append(
                    {
                        "name": ename,
                        "owner_class": _cpp_join_owner(_current_owner(), extra_q),
                        "line": start_ln,
                        "name_line": name_ln,
                        "end_line": end_ln,
                        "signature": sig,
                    }
                )
                # Advance past optional trailing `;` or typedef name + `;`
                after = close_pos + 1
                while after < text_len and code_text[after].isspace():
                    after += 1
                if after < text_len and code_text[after] == ";":
                    after += 1
                stmt_start = after
                scan_pos = after
                continue

        # 4. `class` / `struct` / `union` definition (not forward decl, not `=` initializer, not func return type)
        if (
            hdr_no_tpl.startswith(("class ", "class\t", "class\n", "struct ", "struct\t", "struct\n", "union ", "union\t", "union\n", "typedef "))
            and not _cpp_has_top_level_equals(hdr_no_tpl)
        ):
            parsed_type = _cpp_parse_type_header(hdr_no_tpl)
            if parsed_type is not None:
                tkind, tname, extra_qual, extends, tname_off = parsed_type
                start_ln = _pos_to_line(hdr_abs_start)
                name_ln = _pos_to_line(hdr_abs_start + tpl_off + tname_off)
                owner = _cpp_join_owner(_current_owner(), extra_qual)
                ext_sfx = f" : {extends}" if extends else ""
                rec = {
                    "name": tname,
                    "kind": tkind,
                    "owner_class": owner,
                    "start_line": start_ln,
                    "name_line": name_ln,
                    "end_line": start_ln,
                    "extends": extends,
                    "signature": f"{tkind} {tname}{ext_sfx}",
                }
                classes.append(rec)
                owner_part = f"{extra_qual}::{tname}" if extra_qual else tname
                scope_stack.append({"kind": tkind, "owner_part": owner_part, "record": rec})
                stmt_start = pos + 1
                scan_pos = pos + 1
                continue

        # 5. Brace-enclosed initializer / constructor member brace-init / function body
        close_pos = _find_matching_brace(code_text, pos)
        if close_pos < 0:
            break

        # 5a. Variable / constant brace-initializer (`int x = {1, 2};` or `std::vector<int> v{1, 2};`)
        if _cpp_has_top_level_equals(hdr_no_tpl) or "(" not in hdr_no_tpl:
            scan_pos = close_pos + 1
            continue

        # 5b. Constructor initializer list item using brace-init (`Foo(int x) : a{x}, b{2} { body }`):
        # If the next non-whitespace char after `}` is `,` or `{`, this `{...}` is a member initializer, not the body!
        nxt = close_pos + 1
        while nxt < text_len and code_text[nxt].isspace():
            nxt += 1
        if nxt < text_len and code_text[nxt] in (",", "{"):
            scan_pos = close_pos + 1
            continue

        # 5c. Function / method definition!
        parsed_fn = _cpp_parse_func_header(hdr_no_tpl)
        if parsed_fn is not None:
            fn_name, extra_qual, is_static, name_off = parsed_fn
            start_ln = _pos_to_line(hdr_abs_start)
            name_ln = _pos_to_line(hdr_abs_start + tpl_off + name_off)
            end_ln = _pos_to_line(close_pos)
            # `code_text` preserves exact character offsets of `norm_text`, so slicing
            # `norm_text[hdr_abs_start:pos]` extracts the exact raw header up to the body `{`
            # without picking up enclosing single-line scopes or `{` inside default string args.
            sig_raw = strip_cpp_comments_only(norm_text[hdr_abs_start:pos])
            sig_raw, _ = _cpp_strip_leading_noise(sig_raw)
            sig_clean = re.sub(r"\s+", " ", sig_raw).strip()
            sig_clean = re.sub(r"\(\s+", "(", sig_clean)
            sig_clean = re.sub(r"\s+\)", ")", sig_clean)

            functions.append(
                {
                    "name": fn_name,
                    "owner_class": _cpp_join_owner(_current_owner(), extra_qual),
                    "is_static": is_static,
                    "line": start_ln,
                    "name_line": name_ln,
                    "end_line": end_ln,
                    "signature": sig_clean,
                }
            )

        stmt_start = close_pos + 1
        scan_pos = close_pos + 1

    # Close any unclosed scopes gracefully at EOF
    while scope_stack:
        frame = scope_stack.pop()
        if frame["record"] is not None:
            frame["record"]["end_line"] = line_count

    consts.sort(key=lambda c: c["line"])
    functions.sort(key=lambda f: f["line"])
    classes.sort(key=lambda c: c["start_line"])
    enums.sort(key=lambda e: e["line"])
    namespaces.sort(key=lambda ns: ns["start_line"])

    code_idents = set(_IDENT_RE.findall(stripped_text)) if collect_idents else set()

    entry: dict[str, Any] = {
        "language": "cpp",
        "scope": classify_scope(rel_path),
        "line_count": line_count,
        "namespaces": namespaces,
        "classes": classes,
        "functions": functions,
        "enums": enums,
        "consts": consts,
        "includes": includes,
    }
    return entry, code_idents


# ---------------------------------------------------------------------------
# Fast repo scanner & incremental disk cache
# ---------------------------------------------------------------------------


def _scan_dir_fast(
    base_dir: str,
    rel_prefix: str,
    *,
    collect_gd: bool,
    collect_tscn: bool,
    gd_out: dict[str, tuple[int, int]],
    tscn_out: dict[str, tuple[int, int]],
) -> None:
    """Recursively scan directory with os.scandir (reusing WIN32_FIND_DATA stat with zero extra syscalls)."""
    try:
        with os.scandir(base_dir) as it:
            for entry in it:
                name = entry.name
                if entry.is_dir(follow_symlinks=False):
                    if name in NESTED_EXCLUDED_DIRS:
                        continue
                    sub_rel = f"{rel_prefix}/{name}" if rel_prefix else name
                    _scan_dir_fast(
                        entry.path,
                        sub_rel,
                        collect_gd=collect_gd,
                        collect_tscn=collect_tscn,
                        gd_out=gd_out,
                        tscn_out=tscn_out,
                    )
                elif entry.is_file(follow_symlinks=False):
                    if collect_gd and name.endswith(".gd"):
                        st = entry.stat(follow_symlinks=False)
                        rel = f"{rel_prefix}/{name}" if rel_prefix else name
                        gd_out[rel] = (st.st_mtime_ns, st.st_size)
                    elif collect_tscn and name.endswith(".tscn"):
                        st = entry.stat(follow_symlinks=False)
                        rel = f"{rel_prefix}/{name}" if rel_prefix else name
                        tscn_out[rel] = (st.st_mtime_ns, st.st_size)
    except OSError:
        return


def discover_files(root: Path) -> tuple[dict[str, tuple[int, int]], dict[str, tuple[int, int]]]:
    """Discover all indexed .gd (src/, tests/, tools/) and .tscn files with (mtime_ns, size)."""
    gd_stats: dict[str, tuple[int, int]] = {}
    tscn_stats: dict[str, tuple[int, int]] = {}
    root_str = str(root)
    try:
        with os.scandir(root_str) as it:
            for entry in it:
                name = entry.name
                if entry.is_dir(follow_symlinks=False):
                    if name in TOP_LEVEL_EXCLUDED_DIRS:
                        continue
                    _scan_dir_fast(
                        entry.path,
                        name,
                        collect_gd=(name in GD_SCOPES),
                        collect_tscn=True,
                        gd_out=gd_stats,
                        tscn_out=tscn_stats,
                    )
                elif entry.is_file(follow_symlinks=False) and name.endswith(".tscn"):
                    st = entry.stat(follow_symlinks=False)
                    tscn_stats[name] = (st.st_mtime_ns, st.st_size)
    except OSError:
        pass
    return gd_stats, tscn_stats


def _scan_cpp_dir_fast(
    base_dir: str,
    rel_prefix: str,
    cpp_out: dict[str, tuple[int, int]],
) -> None:
    """Recursively scan an allowed native C++ subdirectory skipping build/vendor dirs."""
    try:
        with os.scandir(base_dir) as it:
            for entry in it:
                name = entry.name
                if entry.is_dir(follow_symlinks=False):
                    if name in NATIVE_EXCLUDED_DIRS:
                        continue
                    sub_rel = f"{rel_prefix}/{name}" if rel_prefix else name
                    _scan_cpp_dir_fast(entry.path, sub_rel, cpp_out)
                elif entry.is_file(follow_symlinks=False):
                    if name.lower().endswith(CPP_EXTENSIONS):
                        st = entry.stat(follow_symlinks=False)
                        rel = f"{rel_prefix}/{name}" if rel_prefix else name
                        cpp_out[rel] = (st.st_mtime_ns, st.st_size)
    except OSError:
        return


def discover_cpp_files(root: Path) -> dict[str, tuple[int, int]]:
    """Discover indexed C/C++ files under native/{world_core,fight_core,sim_cli}/ only (strictly skips native/godot-cpp/)."""
    cpp_stats: dict[str, tuple[int, int]] = {}
    native_dir = root / "native"
    if not native_dir.is_dir():
        return cpp_stats
    for sub in NATIVE_INDEXED_SUBDIRS:
        sub_dir = native_dir / sub
        if sub_dir.is_dir():
            _scan_cpp_dir_fast(str(sub_dir), f"native/{sub}", cpp_stats)
    return cpp_stats


def _read_cache_file(cache_path: Path) -> dict[str, Any] | None:
    if not cache_path.is_file():
        return None
    try:
        with cache_path.open("r", encoding="utf-8") as fp:
            data = json.load(fp)
    except (OSError, json.JSONDecodeError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("schema_version") != SCHEMA_VERSION:
        return None
    if (
        not isinstance(data.get("gd_files"), dict)
        or not isinstance(data.get("tscn_files"), dict)
        or not isinstance(data.get("cpp_files"), dict)
    ):
        return None
    return data


def _write_cache_atomic(cache_path: Path, payload: dict[str, Any]) -> None:
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = cache_path.with_name(f"{cache_path.name}.{os.getpid()}.tmp")
    try:
        with tmp_path.open("w", encoding="utf-8") as fp:
            json.dump(payload, fp, separators=(",", ":"), ensure_ascii=False)
        os.replace(tmp_path, cache_path)
    finally:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass


def _scan_file_for_added_class_names(abs_path: Path, added_names: set[str], own_class: str | None) -> list[str]:
    """Scan a single unchanged .gd file for references to newly introduced class_name symbols."""
    target_names = [n for n in added_names if n != own_class]
    if not target_names:
        return []
    try:
        raw_bytes = abs_path.read_bytes()
    except OSError:
        return []
    candidates = [n for n in target_names if n.encode("utf-8") in raw_bytes]
    if not candidates:
        return []
    text = _normalize_newlines(raw_bytes.decode("utf-8", errors="replace"))
    stripped_text, _ = strip_strings_and_comments(text)
    idents = set(_IDENT_RE.findall(stripped_text))
    return [n for n in candidates if n in idents]


def load_or_build_index(
    root: Path,
    *,
    use_cache: bool = True,
    rebuild: bool = False,
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Load the incremental index from disk cache, re-parsing only added/modified files."""
    t0 = time.perf_counter()
    cache_path = root / CACHE_REL_PATH

    cached: dict[str, Any] | None = None
    if use_cache and not rebuild:
        cached = _read_cache_file(cache_path)

    gd_stats, tscn_stats = discover_files(root)
    cpp_stats = discover_cpp_files(root)

    cached_gd: dict[str, Any] = cached["gd_files"] if cached is not None else {}
    cached_tscn: dict[str, Any] = cached["tscn_files"] if cached is not None else {}
    cached_cpp: dict[str, Any] = cached["cpp_files"] if cached is not None else {}
    prev_known_classes: set[str] = set(cached.get("known_class_names", [])) if cached is not None else set()

    new_gd: dict[str, Any] = {}
    new_tscn: dict[str, Any] = {}
    new_cpp: dict[str, Any] = {}
    parsed_idents: dict[str, set[str]] = {}

    parsed_gd_count = 0
    parsed_tscn_count = 0
    parsed_cpp_count = 0

    for rel, (mtime_ns, size) in gd_stats.items():
        prev = cached_gd.get(rel)
        if prev is not None and prev.get("mtime_ns") == mtime_ns and prev.get("size") == size:
            new_gd[rel] = prev
            continue
        abs_path = root / rel
        try:
            text = abs_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        entry, idents = parse_gd_source(text, rel)
        entry["mtime_ns"] = mtime_ns
        entry["size"] = size
        new_gd[rel] = entry
        parsed_idents[rel] = idents
        parsed_gd_count += 1

    for rel, (mtime_ns, size) in tscn_stats.items():
        prev = cached_tscn.get(rel)
        if prev is not None and prev.get("mtime_ns") == mtime_ns and prev.get("size") == size:
            new_tscn[rel] = prev
            continue
        abs_path = root / rel
        try:
            text = abs_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        entry = parse_tscn_source(text)
        entry["mtime_ns"] = mtime_ns
        entry["size"] = size
        new_tscn[rel] = entry
        parsed_tscn_count += 1

    for rel, (mtime_ns, size) in cpp_stats.items():
        prev = cached_cpp.get(rel)
        if prev is not None and prev.get("mtime_ns") == mtime_ns and prev.get("size") == size:
            new_cpp[rel] = prev
            continue
        abs_path = root / rel
        try:
            text = abs_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        entry, _idents = parse_cpp_source(text, rel, collect_idents=False)
        entry["mtime_ns"] = mtime_ns
        entry["size"] = size
        new_cpp[rel] = entry
        parsed_cpp_count += 1

    pruned_gd = len(set(cached_gd.keys()) - set(new_gd.keys())) if cached is not None else 0
    pruned_tscn = len(set(cached_tscn.keys()) - set(new_tscn.keys())) if cached is not None else 0
    pruned_cpp = len(set(cached_cpp.keys()) - set(new_cpp.keys())) if cached is not None else 0

    # Compute exact class_name set and synchronize class_refs across newly parsed & unchanged files
    all_class_names: set[str] = {
        entry["class_name"] for entry in new_gd.values() if entry.get("class_name")
    }
    added_classes = all_class_names - prev_known_classes if cached is not None else set()
    removed_classes = prev_known_classes - all_class_names if cached is not None else set()

    for rel, idents in parsed_idents.items():
        own = new_gd[rel].get("class_name")
        refs = (idents & all_class_names) - ({own} if own else set())
        new_gd[rel]["class_refs"] = sorted(refs)

    if cached is not None and (added_classes or removed_classes):
        for rel, entry in new_gd.items():
            if rel in parsed_idents:
                continue
            cur_refs = set(entry.get("class_refs", []))
            if removed_classes:
                cur_refs -= removed_classes
            if added_classes:
                found = _scan_file_for_added_class_names(root / rel, added_classes, entry.get("class_name"))
                cur_refs.update(found)
            entry["class_refs"] = sorted(cur_refs)

    dirty = (
        cached is None
        or parsed_gd_count > 0
        or parsed_tscn_count > 0
        or parsed_cpp_count > 0
        or pruned_gd > 0
        or pruned_tscn > 0
        or pruned_cpp > 0
        or bool(added_classes)
        or bool(removed_classes)
    )

    index: dict[str, Any] = {
        "schema_version": SCHEMA_VERSION,
        "generated_at": time.time(),
        "known_class_names": sorted(all_class_names),
        "gd_files": new_gd,
        "tscn_files": new_tscn,
        "cpp_files": new_cpp,
    }

    if not use_cache:
        cache_status = "no-cache"
    elif rebuild or cached is None:
        _write_cache_atomic(cache_path, index)
        cache_status = "rebuilt"
    elif dirty:
        _write_cache_atomic(cache_path, index)
        cache_status = "incremental"
    else:
        cache_status = "hit"

    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    meta = {
        "cache_path": cache_path.as_posix(),
        "cache_status": cache_status,
        "elapsed_ms": round(elapsed_ms, 2),
        "parsed_gd": parsed_gd_count,
        "parsed_tscn": parsed_tscn_count,
        "parsed_cpp": parsed_cpp_count,
        "pruned_gd": pruned_gd,
        "pruned_tscn": pruned_tscn,
        "pruned_cpp": pruned_cpp,
    }
    return index, meta


def load_single_entry(
    root: Path,
    rel_path: str,
    *,
    use_cache: bool = True,
    rebuild: bool = False,
) -> tuple[dict[str, Any] | None, dict[str, Any]]:
    """Fast path for single-file `outline` / `slice` on `.gd` or C++ files without full-repo walk."""
    t0 = time.perf_counter()
    abs_path = root / rel_path
    if not abs_path.is_file():
        return None, {"elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2), "cache_status": "missing"}

    cpp = is_cpp_path(rel_path)
    bucket_key = "cpp_files" if cpp else "gd_files"
    st = abs_path.stat()
    mtime_ns, size = st.st_mtime_ns, st.st_size
    cache_path = root / CACHE_REL_PATH

    if use_cache and not rebuild:
        cached = _read_cache_file(cache_path)
        if cached is not None:
            entry = cached.get(bucket_key, {}).get(rel_path)
            if entry is not None and entry.get("mtime_ns") == mtime_ns and entry.get("size") == size:
                return entry, {
                    "cache_path": cache_path.as_posix(),
                    "cache_status": "hit",
                    "elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2),
                }

    if rebuild and use_cache:
        index, meta = load_or_build_index(root, use_cache=True, rebuild=True)
        entry = index.get(bucket_key, {}).get(rel_path)
        if entry is not None:
            return entry, meta

    text = abs_path.read_text(encoding="utf-8", errors="replace")
    entry, _ = parse_cpp_source(text, rel_path, collect_idents=False) if cpp else parse_gd_source(text, rel_path)
    entry["mtime_ns"] = mtime_ns
    entry["size"] = size
    return entry, {
        "cache_path": cache_path.as_posix(),
        "cache_status": "no-cache" if not use_cache else "parsed-single",
        "elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2),
    }


def load_single_gd_entry(
    root: Path,
    rel_path: str,
    *,
    use_cache: bool = True,
    rebuild: bool = False,
) -> tuple[dict[str, Any] | None, dict[str, Any]]:
    """Backwards-compatible alias for single-file entry loading."""
    return load_single_entry(root, rel_path, use_cache=use_cache, rebuild=rebuild)


# ---------------------------------------------------------------------------
# Dependency graph & query implementations
# ---------------------------------------------------------------------------


def _native_module_of(rel_path: str) -> str | None:
    parts = rel_path.split("/")
    if len(parts) >= 2 and parts[0] == "native":
        return parts[1]
    return None


def _resolve_cpp_include(
    src_rel: str,
    inc_str: str,
    cpp_files: dict[str, Any],
    preferred_mods: set[str],
) -> str | None:
    """Resolve `#include "..."` relative to `src_rel`, its module `src/`/`c_api/`, or other indexed native modules."""
    src_dir = posixpath.dirname(src_rel)
    rel_cand = posixpath.normpath(posixpath.join(src_dir, inc_str)) if src_dir else posixpath.normpath(inc_str)
    if rel_cand in cpp_files:
        return rel_cand

    mod = _native_module_of(src_rel)
    if mod:
        for base in (f"native/{mod}/src", f"native/{mod}/c_api", f"native/{mod}"):
            cand = posixpath.normpath(posixpath.join(base, inc_str))
            if cand in cpp_files:
                return cand

    hits: list[tuple[str, str]] = []
    for other_mod in NATIVE_INDEXED_SUBDIRS:
        if other_mod == mod:
            continue
        for base in (f"native/{other_mod}/src", f"native/{other_mod}/c_api", f"native/{other_mod}"):
            cand = posixpath.normpath(posixpath.join(base, inc_str))
            if cand in cpp_files:
                hits.append((other_mod, cand))
                break
    if len(hits) == 1:
        return hits[0][1]
    if len(hits) > 1 and preferred_mods:
        pref_hits = [cand for m, cand in hits if m in preferred_mods]
        if len(pref_hits) == 1:
            return pref_hits[0]
    return None


def build_dependency_graph(
    index: dict[str, Any],
) -> tuple[dict[str, dict[str, list[str]]], dict[str, dict[str, list[str]]]]:
    """Build outgoing (`deps`) and incoming (`rdeps`) adjacency maps with edge reasons."""
    gd_files: dict[str, Any] = index["gd_files"]
    tscn_files: dict[str, Any] = index["tscn_files"]
    cpp_files: dict[str, Any] = index.get("cpp_files", {})

    class_to_files: dict[str, list[str]] = {}
    for rel, entry in gd_files.items():
        cn = entry.get("class_name")
        if cn:
            class_to_files.setdefault(cn, []).append(rel)

    outgoing_sets: dict[str, dict[str, set[str]]] = {}
    incoming_sets: dict[str, dict[str, set[str]]] = {}

    def _add_edge(src: str, dst: str, reason: str) -> None:
        if src == dst:
            return
        outgoing_sets.setdefault(src, {}).setdefault(dst, set()).add(reason)
        incoming_sets.setdefault(dst, {}).setdefault(src, set()).add(reason)

    for rel, entry in gd_files.items():
        # 1. preload / load
        for res_path in entry.get("preloads", []):
            dst = normalize_rel_path(res_path)
            if dst in gd_files or dst in tscn_files:
                _add_edge(rel, dst, "preload")

        # 2. extends (top-level & inner classes)
        ext_list: list[str] = []
        if entry.get("extends"):
            ext_list.append(entry["extends"])
        for ic in entry.get("inner_classes", []):
            if ic.get("extends"):
                ext_list.append(ic["extends"])
        for ext in ext_list:
            if ext.startswith("res://"):
                dst = normalize_rel_path(ext)
                if dst in gd_files:
                    _add_edge(rel, dst, "extends")
            else:
                base_name = ext.split(".", 1)[0]
                for dst in class_to_files.get(base_name, []):
                    _add_edge(rel, dst, f"extends:{base_name}")

        # 3. class_name references
        for cname in entry.get("class_refs", []):
            for dst in class_to_files.get(cname, []):
                _add_edge(rel, dst, f"class_ref:{cname}")

    for rel, entry in tscn_files.items():
        for ext_res in entry.get("ext_resources", []):
            dst = normalize_rel_path(ext_res["path"])
            if dst in gd_files or dst in tscn_files:
                _add_edge(rel, dst, "ext_resource")

    for rel, entry in cpp_files.items():
        incs = entry.get("includes", [])
        if not incs:
            continue
        own_mod = _native_module_of(rel)
        resolved: dict[str, str] = {}
        unresolved: list[str] = []
        preferred_mods: set[str] = set()
        for inc in incs:
            dst = _resolve_cpp_include(rel, inc, cpp_files, set())
            if dst is not None:
                resolved[inc] = dst
                dmod = _native_module_of(dst)
                if dmod and dmod != own_mod:
                    preferred_mods.add(dmod)
            else:
                unresolved.append(inc)
        for inc in unresolved:
            dst = _resolve_cpp_include(rel, inc, cpp_files, preferred_mods)
            if dst is not None:
                resolved[inc] = dst
        for dst in resolved.values():
            _add_edge(rel, dst, "include")

    outgoing = {src: {dst: sorted(reasons) for dst, reasons in dsts.items()} for src, dsts in outgoing_sets.items()}
    incoming = {dst: {src: sorted(reasons) for src, reasons in srcs.items()} for dst, srcs in incoming_sets.items()}
    return outgoing, incoming


def traverse_graph(
    adj: dict[str, dict[str, list[str]]],
    start_nodes: list[str],
    max_depth: int,
) -> list[dict[str, Any]]:
    """BFS over `adj` starting at `start_nodes` up to `max_depth` (0 = unlimited)."""
    visited: dict[str, dict[str, Any]] = {}
    start_set = set(start_nodes)
    queue: deque[tuple[str, int]] = deque((n, 0) for n in start_nodes)

    while queue:
        node, depth = queue.popleft()
        if max_depth > 0 and depth >= max_depth:
            continue
        for nxt, reasons in sorted(adj.get(node, {}).items()):
            if nxt in start_set:
                continue
            next_depth = depth + 1
            if nxt not in visited:
                visited[nxt] = {
                    "file": nxt,
                    "depth": next_depth,
                    "via": node,
                    "reasons": list(reasons),
                }
                queue.append((nxt, next_depth))
            elif visited[nxt]["depth"] == next_depth:
                # Merge additional direct reasons at the same shortest depth
                merged = sorted(set(visited[nxt]["reasons"]) | set(reasons))
                visited[nxt]["reasons"] = merged

    return sorted(visited.values(), key=lambda r: (r["depth"], r["file"]))


def query_outline(
    root: Path,
    raw_file: str,
    *,
    funcs_only: bool = False,
    filter_substr: str | None = None,
    use_cache: bool = True,
    rebuild: bool = False,
) -> dict[str, Any]:
    """Return structured outline for a single `.gd` or C++ file."""
    rel = normalize_rel_path(raw_file, root)
    entry, meta = load_single_entry(root, rel, use_cache=use_cache, rebuild=rebuild)
    if entry is None:
        return {"ok": False, "error": f"File not found: {rel}", "file": rel}

    flt = filter_substr.lower() if filter_substr else None

    def _keep(name: str) -> bool:
        return flt is None or flt in name.lower()

    if entry.get("language") == "cpp" or is_cpp_path(rel):
        functions = [f for f in entry.get("functions", []) if _keep(f["name"])]
        classes = [] if funcs_only else [c for c in entry.get("classes", []) if _keep(c["name"])]
        namespaces = [] if funcs_only else [ns for ns in entry.get("namespaces", []) if _keep(ns["name"])]
        enums = [] if funcs_only else [e for e in entry.get("enums", []) if _keep(e["name"])]
        consts = [] if funcs_only else [c for c in entry.get("consts", []) if _keep(c["name"])]
        includes = [] if funcs_only else list(entry.get("includes", []))
        all_classes = entry.get("classes", [])
        n_struct = sum(1 for c in classes if c.get("kind") == "struct")
        n_class = sum(1 for c in classes if c.get("kind") == "class")
        tot_struct = sum(1 for c in all_classes if c.get("kind") == "struct")
        tot_class = sum(1 for c in all_classes if c.get("kind") == "class")
        return {
            "ok": True,
            "file": rel,
            "language": "cpp",
            "line_count": entry["line_count"],
            "class_name": None,
            "extends": None,
            "funcs_only": funcs_only,
            "filter": filter_substr,
            "counts": {
                "functions": len(functions),
                "classes": n_class,
                "structs": n_struct,
                "namespaces": len(namespaces),
                "enums": len(enums),
                "consts": len(consts),
                "includes": len(includes),
                "signals": 0,
                "vars": 0,
                "inner_classes": len(classes),
                "preloads": 0,
            },
            "total_counts": {
                "functions": len(entry.get("functions", [])),
                "classes": tot_class,
                "structs": tot_struct,
                "namespaces": len(entry.get("namespaces", [])),
                "enums": len(entry.get("enums", [])),
                "consts": len(entry.get("consts", [])),
                "includes": len(entry.get("includes", [])),
                "signals": 0,
                "vars": 0,
                "inner_classes": len(all_classes),
                "preloads": 0,
            },
            "namespaces": namespaces,
            "classes": classes,
            "enums": enums,
            "consts": consts,
            "functions": functions,
            "includes": includes,
            "signals": [],
            "vars": [],
            "inner_classes": classes,
            "preloads": [],
            "meta": meta,
        }

    functions = [f for f in entry["functions"] if _keep(f["name"])]
    signals = [] if funcs_only else [s for s in entry["signals"] if _keep(s["name"])]
    consts = [] if funcs_only else [c for c in entry["consts"] if _keep(c["name"])]
    enums = [] if funcs_only else [e for e in entry["enums"] if _keep(e["name"])]
    vars_list = [] if funcs_only else [v for v in entry["vars"] if _keep(v["name"])]
    inner_classes = [] if funcs_only else [c for c in entry["inner_classes"] if _keep(c["name"])]

    return {
        "ok": True,
        "file": rel,
        "language": "gd",
        "line_count": entry["line_count"],
        "class_name": entry["class_name"],
        "extends": entry["extends"],
        "funcs_only": funcs_only,
        "filter": filter_substr,
        "counts": {
            "functions": len(functions),
            "signals": len(signals),
            "consts": len(consts),
            "enums": len(enums),
            "vars": len(vars_list),
            "inner_classes": len(inner_classes),
            "preloads": len(entry["preloads"]),
        },
        "total_counts": {
            "functions": len(entry["functions"]),
            "signals": len(entry["signals"]),
            "consts": len(entry["consts"]),
            "enums": len(entry["enums"]),
            "vars": len(entry["vars"]),
            "inner_classes": len(entry["inner_classes"]),
            "preloads": len(entry["preloads"]),
        },
        "signals": signals,
        "enums": enums,
        "consts": consts,
        "vars": vars_list,
        "inner_classes": inner_classes,
        "functions": functions,
        "preloads": [] if funcs_only else entry["preloads"],
        "meta": meta,
    }


def _gd_symbol_end_line(
    stripped_lines: list[str],
    start_line: int,
    kind: str,
    tq_cont: set[int] | None = None,
) -> int:
    """Compute exact end line for single-line or multiline GDScript enum/const/var/signal declarations."""
    n = len(stripped_lines)
    if start_line < 1 or start_line > n:
        return start_line
    tq = tq_cont or set()
    first = stripped_lines[start_line - 1]
    base_indent = _indent_width(first)
    depth = max(0, _paren_delta(first))
    end_ln = start_line
    while end_ln < n and (
        depth > 0
        or stripped_lines[end_ln - 1].rstrip().endswith("\\")
        or (end_ln + 1) in tq
    ):
        end_ln += 1
        depth = max(0, depth + _paren_delta(stripped_lines[end_ln - 1]))
    if kind == "var" and stripped_lines[end_ln - 1].rstrip().endswith(":"):
        idx = end_ln
        last_code = end_ln
        while idx < n:
            ln_no = idx + 1
            sline = stripped_lines[idx]
            if ln_no in tq:
                last_code = ln_no
                idx += 1
                continue
            if not sline.strip():
                idx += 1
                continue
            if _indent_width(sline) <= base_indent:
                break
            last_code = ln_no
            idx += 1
        return last_code
    return end_ln


def _split_symbol_parts(sym: str) -> list[str]:
    return [p for p in re.split(r"::|\.", sym.strip()) if p]


def _kind_matches(cand_kind: str, requested_kind: str) -> bool:
    if requested_kind == "all":
        return True
    if requested_kind == "struct":
        return cand_kind in ("struct", "union")
    return cand_kind == requested_kind


def _collect_slice_candidates(
    entry: dict[str, Any],
    stripped_lines: list[str] | None,
    tq_cont: set[int] | None = None,
) -> list[dict[str, Any]]:
    """Collect every sliceable symbol from a `.gd` or C++ file entry."""
    cands: list[dict[str, Any]] = []
    if entry.get("language") == "cpp":
        for ns in entry.get("namespaces", []):
            cands.append(
                {
                    "name": ns["name"],
                    "kind": "namespace",
                    "owner_class": ns.get("owner_class"),
                    "start_line": ns["start_line"],
                    "end_line": ns["end_line"],
                    "signature": ns["signature"],
                }
            )
        for cls in entry.get("classes", []):
            cands.append(
                {
                    "name": cls["name"],
                    "kind": cls.get("kind", "class"),
                    "owner_class": cls.get("owner_class"),
                    "start_line": cls["start_line"],
                    "end_line": cls["end_line"],
                    "signature": cls["signature"],
                }
            )
        for fn in entry.get("functions", []):
            cands.append(
                {
                    "name": fn["name"],
                    "kind": "func",
                    "owner_class": fn.get("owner_class"),
                    "start_line": fn["line"],
                    "end_line": fn["end_line"],
                    "signature": fn["signature"],
                }
            )
        for en in entry.get("enums", []):
            cands.append(
                {
                    "name": en["name"],
                    "kind": "enum",
                    "owner_class": en.get("owner_class"),
                    "start_line": en["line"],
                    "end_line": en["end_line"],
                    "signature": en["signature"],
                }
            )
        for co in entry.get("consts", []):
            cands.append(
                {
                    "name": co["name"],
                    "kind": "const",
                    "owner_class": co.get("owner_class"),
                    "start_line": co["line"],
                    "end_line": co["end_line"],
                    "signature": co.get("signature", f"const {co['name']}"),
                }
            )
        cands.sort(key=lambda c: (c["start_line"], c["name"]))
        return cands

    cn = entry.get("class_name")
    if cn:
        ext = f" extends {entry['extends']}" if entry.get("extends") else ""
        cands.append(
            {
                "name": cn,
                "kind": "class",
                "owner_class": None,
                "start_line": entry.get("class_name_line") or 1,
                "end_line": entry.get("line_count") or 1,
                "signature": f"class_name {cn}{ext}",
            }
        )
    for ic in entry.get("inner_classes", []):
        ext = f" extends {ic['extends']}" if ic.get("extends") else ""
        cands.append(
            {
                "name": ic["name"],
                "kind": "class",
                "owner_class": cn,
                "start_line": ic["start_line"],
                "end_line": ic["end_line"],
                "signature": f"class {ic['name']}{ext}",
            }
        )
    for fn in entry.get("functions", []):
        cands.append(
            {
                "name": fn["name"],
                "kind": "func",
                "owner_class": fn.get("owner_class"),
                "start_line": fn["line"],
                "end_line": fn["end_line"],
                "signature": fn["signature"],
            }
        )
    for sg in entry.get("signals", []):
        end_ln = _gd_symbol_end_line(stripped_lines, sg["line"], "signal", tq_cont) if stripped_lines is not None else sg["line"]
        cands.append(
            {
                "name": sg["name"],
                "kind": "signal",
                "owner_class": sg.get("owner_class"),
                "start_line": sg["line"],
                "end_line": end_ln,
                "signature": sg["signature"],
            }
        )
    for en in entry.get("enums", []):
        end_ln = _gd_symbol_end_line(stripped_lines, en["line"], "enum", tq_cont) if stripped_lines is not None else en["line"]
        cands.append(
            {
                "name": en["name"],
                "kind": "enum",
                "owner_class": en.get("owner_class"),
                "start_line": en["line"],
                "end_line": end_ln,
                "signature": f"enum {en['name']}",
            }
        )
    for co in entry.get("consts", []):
        end_ln = _gd_symbol_end_line(stripped_lines, co["line"], "const", tq_cont) if stripped_lines is not None else co["line"]
        cands.append(
            {
                "name": co["name"],
                "kind": "const",
                "owner_class": co.get("owner_class"),
                "start_line": co["line"],
                "end_line": end_ln,
                "signature": f"const {co['name']}",
            }
        )
    for v in entry.get("vars", []):
        end_ln = _gd_symbol_end_line(stripped_lines, v["line"], "var", tq_cont) if stripped_lines is not None else v["line"]
        pfx = "@export var " if v.get("exported") else "var "
        cands.append(
            {
                "name": v["name"],
                "kind": "var",
                "owner_class": v.get("owner_class"),
                "start_line": v["line"],
                "end_line": end_ln,
                "signature": f"{pfx}{v['name']}",
            }
        )
    cands.sort(key=lambda c: (c["start_line"], c["name"]))
    return cands


def query_slice(
    root: Path,
    raw_file: str,
    symbol: str,
    *,
    kind: str = "all",
    context: int = 0,
    max_lines: int = SLICE_DEFAULT_MAX_LINES,
    match_index: int | None = None,
    use_cache: bool = True,
    rebuild: bool = False,
) -> dict[str, Any]:
    """Return exact line-numbered source slice(s) of a symbol in a `.gd` or C++ file."""
    rel = normalize_rel_path(raw_file, root)
    entry, meta = load_single_entry(root, rel, use_cache=use_cache, rebuild=rebuild)
    if entry is None:
        return {"ok": False, "error": f"File not found: {rel}", "file": rel, "symbol": symbol, "matches": []}

    abs_path = root / rel
    try:
        raw_text = _normalize_newlines(abs_path.read_text(encoding="utf-8", errors="replace"))
    except OSError as exc:
        return {"ok": False, "error": f"Failed to read {rel}: {exc}", "file": rel, "symbol": symbol, "matches": []}

    raw_lines = raw_text.split("\n")
    if len(raw_lines) > 1 and raw_lines[-1] == "":
        raw_lines.pop()
    total_file_lines = len(raw_lines)

    cpp = entry.get("language") == "cpp" or is_cpp_path(rel)
    stripped_lines: list[str] | None = None
    gd_tq_cont: set[int] | None = None
    if not cpp:
        gd_stripped, gd_tq_cont = strip_strings_and_comments(raw_text)
        stripped_lines = gd_stripped.split("\n")
        if len(stripped_lines) > 1 and stripped_lines[-1] == "":
            stripped_lines.pop()

    all_cands = _collect_slice_candidates(entry, stripped_lines, gd_tq_cont)
    kind_cands = [c for c in all_cands if _kind_matches(c["kind"], kind)]

    sep = "::" if cpp else "."
    is_qualified = "::" in symbol or "." in symbol
    q_parts = _split_symbol_parts(symbol)
    q_parts_lower = [p.lower() for p in q_parts]
    sym_lower = symbol.strip().lower()

    def _cand_parts(c: dict[str, Any]) -> list[str]:
        parts: list[str] = []
        if c.get("owner_class"):
            parts.extend(_split_symbol_parts(c["owner_class"]))
        parts.append(c["name"])
        return parts

    matched: list[dict[str, Any]] = []
    if is_qualified and q_parts:
        exact_full = [c for c in kind_cands if _cand_parts(c) == q_parts]
        exact_suffix = [
            c for c in kind_cands if len(_cand_parts(c)) >= len(q_parts) and _cand_parts(c)[-len(q_parts) :] == q_parts
        ]
        if exact_full:
            matched = exact_full
        elif exact_suffix:
            matched = exact_suffix
        else:
            matched = [
                c
                for c in kind_cands
                if len(_cand_parts(c)) >= len(q_parts)
                and [p.lower() for p in _cand_parts(c)[-len(q_parts) :]] == q_parts_lower
            ]
    else:
        exact_bare = [c for c in kind_cands if c["name"] == symbol]
        if exact_bare:
            matched = exact_bare
        else:
            matched = [c for c in kind_cands if c["name"].lower() == sym_lower]

    if not matched:
        pool = kind_cands if kind_cands else all_cands
        cand_labels: list[str] = []
        seen_lbl: set[str] = set()
        for c in pool:
            lbl = f"{c['owner_class']}{sep}{c['name']}" if c.get("owner_class") else c["name"]
            if lbl not in seen_lbl:
                seen_lbl.add(lbl)
                cand_labels.append(lbl)
        sub_hits = [lbl for lbl in cand_labels if sym_lower in lbl.lower()][:10]
        if not sub_hits:
            bare_map: dict[str, str] = {}
            for c in pool:
                lbl = f"{c['owner_class']}{sep}{c['name']}" if c.get("owner_class") else c["name"]
                bare_map.setdefault(c["name"], lbl)
            close = difflib.get_close_matches(symbol, list(bare_map.keys()), n=8, cutoff=0.5)
            sub_hits = [bare_map[k] for k in close]
        kind_note = f" (kind={kind})" if kind != "all" else ""
        return {
            "ok": False,
            "error": f"Symbol '{symbol}' not found in {rel}{kind_note}",
            "file": rel,
            "symbol": symbol,
            "kind": kind,
            "candidates": sub_hits,
            "matches": [],
            "meta": meta,
        }

    total_matches = len(matched)
    matches_truncated = False

    if match_index is not None:
        if match_index < 1 or match_index > total_matches:
            avail = [
                f"[{i + 1}] {c['kind']} {(c['owner_class'] + sep) if c.get('owner_class') else ''}{c['name']} (L{c['start_line']}-L{c['end_line']})"
                for i, c in enumerate(matched)
            ]
            return {
                "ok": False,
                "error": f"--index {match_index} out of range (1..{total_matches}) for '{symbol}' in {rel}",
                "file": rel,
                "symbol": symbol,
                "kind": kind,
                "candidates": avail,
                "matches": [],
                "meta": meta,
            }
        selected = [matched[match_index - 1]]
    elif total_matches > SLICE_MAX_MATCHES:
        selected = matched[:SLICE_MAX_MATCHES]
        matches_truncated = True
    else:
        selected = matched

    ctx = max(0, int(context))
    cap = max(0, int(max_lines))

    out_matches: list[dict[str, Any]] = []
    for c in selected:
        sym_start = max(1, min(total_file_lines, int(c["start_line"])))
        sym_end = max(sym_start, min(total_file_lines, int(c["end_line"])))
        slice_start = max(1, sym_start - ctx)
        slice_end = min(total_file_lines, sym_end + ctx)

        full_slice = raw_lines[slice_start - 1 : slice_end]
        if cap > 0 and len(full_slice) > cap:
            emitted = full_slice[:cap]
            truncated = True
            omitted = len(full_slice) - cap
        else:
            emitted = full_slice
            truncated = False
            omitted = 0

        numbered_text = "\n".join(f"L{slice_start + i}: {ln}" for i, ln in enumerate(emitted))
        out_matches.append(
            {
                "name": c["name"],
                "kind": c["kind"],
                "owner_class": c.get("owner_class"),
                "start_line": slice_start,
                "end_line": slice_end,
                "symbol_start_line": sym_start,
                "symbol_end_line": sym_end,
                "signature": c["signature"],
                "line_count": len(emitted),
                "text": numbered_text,
                "truncated": truncated,
                "omitted_lines": omitted,
            }
        )

    return {
        "ok": True,
        "file": rel,
        "symbol": symbol,
        "kind": kind,
        "context": ctx,
        "max_lines": cap,
        "count": len(out_matches),
        "total_matches": total_matches,
        "matches_truncated": matches_truncated,
        "matches": out_matches,
        "meta": meta,
    }


def query_def(
    index: dict[str, Any],
    symbol: str,
    *,
    kind: str = "all",
    scope: str = "all",
    exact: bool = False,
) -> dict[str, Any]:
    """Find every declaration matching `symbol` across indexed `.gd` and native C++ files."""
    sym_lower = symbol.lower()
    is_qualified = "::" in symbol or "." in symbol
    q_parts = _split_symbol_parts(symbol) if is_qualified else []
    q_parts_lower = [p.lower() for p in q_parts]
    scope_order = {"src": 0, "native": 1, "tools": 2, "tests": 3, "other": 4}

    def _match_rank(name: str, owner: str | None = None) -> int | None:
        if is_qualified and q_parts:
            c_parts = (_split_symbol_parts(owner) if owner else []) + [name]
            if len(c_parts) >= len(q_parts):
                if c_parts[-len(q_parts) :] == q_parts:
                    return 0
                if not exact and [p.lower() for p in c_parts[-len(q_parts) :]] == q_parts_lower:
                    return 1
            if exact:
                return None
            full_str = ("::".join(c_parts)).lower()
            q_joined = "::".join(q_parts_lower)
            if q_joined in full_str:
                return 3
            return None
        if exact:
            return 0 if name == symbol else None
        if name == symbol:
            return 0
        nl = name.lower()
        if nl == sym_lower:
            return 1
        if nl.startswith(sym_lower):
            return 2
        if sym_lower in nl:
            return 3
        return None

    matches: list[tuple[tuple[int, int, str, int], dict[str, Any]]] = []

    if scope != "native":
        for rel, entry in index["gd_files"].items():
            file_scope = entry.get("scope", classify_scope(rel))
            if scope != "all" and file_scope != scope:
                continue

            s_ord = scope_order.get(file_scope, 4)

            if kind in ("all", "class"):
                cn = entry.get("class_name")
                if cn:
                    rank = _match_rank(cn, None)
                    if rank is not None:
                        ext = f" extends {entry['extends']}" if entry.get("extends") else ""
                        line = entry.get("class_name_line") or 1
                        end_line = entry.get("line_count") or line
                        matches.append(
                            (
                                (rank, s_ord, rel, line),
                                {
                                    "kind": "class",
                                    "name": cn,
                                    "owner_class": None,
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": line,
                                    "end_line": end_line,
                                    "signature": f"class_name {cn}{ext}",
                                },
                            )
                        )
                for ic in entry.get("inner_classes", []):
                    rank = _match_rank(ic["name"], entry.get("class_name"))
                    if rank is not None:
                        ext = f" extends {ic['extends']}" if ic.get("extends") else ""
                        matches.append(
                            (
                                (rank, s_ord, rel, ic["start_line"]),
                                {
                                    "kind": "class",
                                    "name": ic["name"],
                                    "owner_class": entry.get("class_name"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": ic["start_line"],
                                    "end_line": ic["end_line"],
                                    "signature": f"class {ic['name']}{ext}",
                                },
                            )
                        )

            if kind in ("all", "func"):
                for fn in entry.get("functions", []):
                    rank = _match_rank(fn["name"], fn.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, fn["line"]),
                                {
                                    "kind": "func",
                                    "name": fn["name"],
                                    "owner_class": fn.get("owner_class"),
                                    "is_static": fn.get("is_static", False),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": fn["line"],
                                    "end_line": fn["end_line"],
                                    "signature": fn["signature"],
                                },
                            )
                        )

            if kind in ("all", "signal"):
                for sg in entry.get("signals", []):
                    rank = _match_rank(sg["name"], sg.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, sg["line"]),
                                {
                                    "kind": "signal",
                                    "name": sg["name"],
                                    "owner_class": sg.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": sg["line"],
                                    "end_line": sg["line"],
                                    "signature": sg["signature"],
                                },
                            )
                        )

            if kind in ("all", "const"):
                for c in entry.get("consts", []):
                    rank = _match_rank(c["name"], c.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, c["line"]),
                                {
                                    "kind": "const",
                                    "name": c["name"],
                                    "owner_class": c.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": c["line"],
                                    "end_line": c["line"],
                                    "signature": f"const {c['name']}",
                                },
                            )
                        )

            if kind in ("all", "enum"):
                for e in entry.get("enums", []):
                    rank = _match_rank(e["name"], e.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, e["line"]),
                                {
                                    "kind": "enum",
                                    "name": e["name"],
                                    "owner_class": e.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": e["line"],
                                    "end_line": e["line"],
                                    "signature": f"enum {e['name']}",
                                },
                            )
                        )

            if kind in ("all", "var"):
                for v in entry.get("vars", []):
                    rank = _match_rank(v["name"], v.get("owner_class"))
                    if rank is not None:
                        prefix = "@export var " if v.get("exported") else "var "
                        matches.append(
                            (
                                (rank, s_ord, rel, v["line"]),
                                {
                                    "kind": "var",
                                    "name": v["name"],
                                    "owner_class": v.get("owner_class"),
                                    "exported": v.get("exported", False),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": v["line"],
                                    "end_line": v["line"],
                                    "signature": f"{prefix}{v['name']}",
                                },
                            )
                        )

    if scope in ("all", "native"):
        for rel, entry in index.get("cpp_files", {}).items():
            file_scope = entry.get("scope", classify_scope(rel))
            if scope != "all" and file_scope != scope:
                continue
            s_ord = scope_order.get(file_scope, 4)

            if kind in ("all", "class", "struct"):
                for cls in entry.get("classes", []):
                    ckind = cls.get("kind", "class")
                    if not _kind_matches(ckind, kind):
                        continue
                    rank = _match_rank(cls["name"], cls.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, cls["start_line"]),
                                {
                                    "kind": ckind,
                                    "name": cls["name"],
                                    "owner_class": cls.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": cls["start_line"],
                                    "end_line": cls["end_line"],
                                    "signature": cls["signature"],
                                },
                            )
                        )

            if kind == "all":
                for ns in entry.get("namespaces", []):
                    rank = _match_rank(ns["name"], ns.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, ns["start_line"]),
                                {
                                    "kind": "namespace",
                                    "name": ns["name"],
                                    "owner_class": ns.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": ns["start_line"],
                                    "end_line": ns["end_line"],
                                    "signature": ns["signature"],
                                },
                            )
                        )

            if kind in ("all", "func"):
                for fn in entry.get("functions", []):
                    rank = _match_rank(fn["name"], fn.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, fn["line"]),
                                {
                                    "kind": "func",
                                    "name": fn["name"],
                                    "owner_class": fn.get("owner_class"),
                                    "is_static": fn.get("is_static", False),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": fn["line"],
                                    "end_line": fn["end_line"],
                                    "signature": fn["signature"],
                                },
                            )
                        )

            if kind in ("all", "enum"):
                for e in entry.get("enums", []):
                    rank = _match_rank(e["name"], e.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, e["line"]),
                                {
                                    "kind": "enum",
                                    "name": e["name"],
                                    "owner_class": e.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": e["line"],
                                    "end_line": e["end_line"],
                                    "signature": e.get("signature", f"enum {e['name']}"),
                                },
                            )
                        )

            if kind in ("all", "const"):
                for c in entry.get("consts", []):
                    rank = _match_rank(c["name"], c.get("owner_class"))
                    if rank is not None:
                        matches.append(
                            (
                                (rank, s_ord, rel, c["line"]),
                                {
                                    "kind": "const",
                                    "name": c["name"],
                                    "owner_class": c.get("owner_class"),
                                    "file": rel,
                                    "scope": file_scope,
                                    "line": c["line"],
                                    "end_line": c["end_line"],
                                    "signature": c.get("signature", f"const {c['name']}"),
                                },
                            )
                        )

    matches.sort(key=lambda pair: pair[0])
    results = [item for _, item in matches]
    return {
        "ok": True,
        "symbol": symbol,
        "kind": kind,
        "scope": scope,
        "exact": exact,
        "count": len(results),
        "matches": results,
    }


def query_refs(
    root: Path,
    index: dict[str, Any],
    symbol: str,
    *,
    scope: str = "all",
    limit: int = 0,
) -> dict[str, Any]:
    """Lexical token scan for `symbol` across `.gd` and C++ files ignoring comments & strings."""
    sym_bytes = symbol.encode("utf-8")
    tok_re = re.compile(rf"\b{re.escape(symbol)}\b")
    scope_order = {"src": 0, "native": 1, "tools": 2, "tests": 3, "other": 4}

    candidates: list[tuple[str, dict[str, Any], bool]] = []
    if scope != "native":
        for rel, entry in index["gd_files"].items():
            if scope == "all" or entry.get("scope", classify_scope(rel)) == scope:
                candidates.append((rel, entry, False))
    if scope in ("all", "native"):
        for rel, entry in index.get("cpp_files", {}).items():
            if scope == "all" or entry.get("scope", classify_scope(rel)) == scope:
                candidates.append((rel, entry, True))

    candidates.sort(key=lambda item: (scope_order.get(item[1].get("scope", "other"), 4), item[0]))

    all_hits: list[dict[str, Any]] = []
    files_matched = 0

    for rel, entry, is_cpp in candidates:
        abs_path = root / rel
        try:
            raw_bytes = abs_path.read_bytes()
        except OSError:
            continue
        if sym_bytes not in raw_bytes:
            continue

        text = _normalize_newlines(raw_bytes.decode("utf-8", errors="replace"))
        if is_cpp:
            stripped_text = strip_cpp_strings_and_comments(text)
        else:
            stripped_text, _ = strip_strings_and_comments(text)
        raw_lines = text.split("\n")
        stripped_lines = stripped_text.split("\n")

        functions = entry.get("functions", [])
        func_starts = [fn["line"] for fn in functions]
        top_cn = entry.get("class_name")

        def_lines: set[int] = set()
        if is_cpp:
            for cls in entry.get("classes", []):
                if cls["name"] == symbol:
                    def_lines.add(cls["start_line"])
                    if cls.get("name_line"):
                        def_lines.add(cls["name_line"])
            for ns in entry.get("namespaces", []):
                if ns["name"] == symbol:
                    def_lines.add(ns["start_line"])
            for coll_key in ("functions", "consts", "enums"):
                for item in entry.get(coll_key, []):
                    if item["name"] == symbol:
                        def_lines.add(item["line"])
                        if item.get("name_line"):
                            def_lines.add(item["name_line"])
        else:
            if top_cn == symbol and entry.get("class_name_line"):
                def_lines.add(entry["class_name_line"])
            for ic in entry.get("inner_classes", []):
                if ic["name"] == symbol:
                    def_lines.add(ic["start_line"])
            for coll_key in ("functions", "signals", "consts", "enums", "vars"):
                for item in entry.get(coll_key, []):
                    if item["name"] == symbol:
                        def_lines.add(item["line"])

        file_hit = False
        for idx, sline in enumerate(stripped_lines):
            if symbol not in sline:
                continue
            if not tok_re.search(sline):
                continue
            lineno = idx + 1
            file_hit = True
            enclosing = (
                _find_enclosing_cpp_func(functions, func_starts, lineno)
                if is_cpp
                else _find_enclosing_func(functions, func_starts, lineno, top_cn)
            )
            all_hits.append(
                {
                    "file": rel,
                    "scope": entry.get("scope", classify_scope(rel)),
                    "line": lineno,
                    "enclosing_func": enclosing,
                    "is_def": lineno in def_lines,
                    "snippet": raw_lines[idx].strip(),
                }
            )
        if file_hit:
            files_matched += 1

    total = len(all_hits)
    truncated = limit > 0 and total > limit
    returned = all_hits[:limit] if truncated else all_hits

    return {
        "ok": True,
        "symbol": symbol,
        "scope": scope,
        "total": total,
        "files_matched": files_matched,
        "truncated": truncated,
        "limit": limit,
        "refs": returned,
    }


def query_signals(root: Path, index: dict[str, Any], target: str) -> dict[str, Any]:
    """List matching signal declarations and every .emit / emit_signal / .connect site."""
    gd_files: dict[str, Any] = index["gd_files"]
    norm_target = normalize_rel_path(target, root)

    declarations: list[dict[str, Any]] = []
    target_signal_names: set[str] = set()
    resolved_as = "signal"

    # 1. File path match
    if norm_target in gd_files:
        resolved_as = "file"
        entry = gd_files[norm_target]
        for sg in entry.get("signals", []):
            declarations.append({"file": norm_target, **sg})
            target_signal_names.add(sg["name"])
    else:
        # 2. Class name (top-level or inner class) match
        class_decls: list[dict[str, Any]] = []
        for rel, entry in sorted(gd_files.items()):
            cn = entry.get("class_name")
            if cn == target:
                for sg in entry.get("signals", []):
                    class_decls.append({"file": rel, **sg})
            else:
                for sg in entry.get("signals", []):
                    owner = sg.get("owner_class") or ""
                    if owner == target or owner.endswith(f".{target}"):
                        class_decls.append({"file": rel, **sg})
        if class_decls:
            resolved_as = "class"
            declarations = class_decls
            target_signal_names = {d["name"] for d in declarations}
        else:
            # 3. Signal name match (exact first; fallback to substring)
            exact_decls: list[dict[str, Any]] = []
            sub_decls: list[dict[str, Any]] = []
            tl = target.lower()
            for rel, entry in sorted(gd_files.items()):
                for sg in entry.get("signals", []):
                    if sg["name"] == target:
                        exact_decls.append({"file": rel, **sg})
                    elif tl in sg["name"].lower():
                        sub_decls.append({"file": rel, **sg})
            declarations = exact_decls if exact_decls else sub_decls
            if declarations:
                target_signal_names = {d["name"] for d in declarations}
            else:
                # Built-in / undeclared signal name: still search emit & connect sites verbatim
                target_signal_names = {target}

    emit_sites: list[dict[str, Any]] = []
    connect_sites: list[dict[str, Any]] = []

    if target_signal_names:
        for rel, entry in sorted(gd_files.items()):
            for site in entry.get("signal_sites", []):
                if site["signal"] not in target_signal_names:
                    continue
                rec = {"file": rel, **site}
                if site["kind"] == "emit":
                    emit_sites.append(rec)
                else:
                    connect_sites.append(rec)

    return {
        "ok": True,
        "target": target,
        "resolved_as": resolved_as,
        "signal_names": sorted(target_signal_names),
        "declarations": declarations,
        "emit_sites": emit_sites,
        "connect_sites": connect_sites,
    }


def query_deps(
    root: Path,
    index: dict[str, Any],
    raw_file: str,
    *,
    reverse: bool = False,
    depth: int = 1,
) -> dict[str, Any]:
    """Query outgoing (`deps`) or incoming (`rdeps`) dependencies for a `.gd`, `.tscn`, or C++ file."""
    rel = normalize_rel_path(raw_file, root)
    cpp_files = index.get("cpp_files", {})
    if rel not in index["gd_files"] and rel not in index["tscn_files"] and rel not in cpp_files:
        return {"ok": False, "error": f"File not in index: {rel}", "file": rel}

    outgoing, incoming = build_dependency_graph(index)
    adj = incoming if reverse else outgoing
    nodes = traverse_graph(adj, [rel], depth)
    for item in nodes:
        if item["file"].endswith(".tscn"):
            item["type"] = "tscn"
        elif is_cpp_path(item["file"]):
            item["type"] = "cpp"
        else:
            item["type"] = "gd"
        item["scope"] = classify_scope(item["file"])

    return {
        "ok": True,
        "file": rel,
        "direction": "rdeps" if reverse else "deps",
        "depth": depth,
        "count": len(nodes),
        "dependencies": nodes,
    }


def _git_changed_files(root: Path, since_ref: str | None) -> tuple[list[str], str | None]:
    """Return normalized repo-relative paths changed since `since_ref` (or HEAD) plus untracked files."""
    ref = since_ref if since_ref else "HEAD"
    try:
        diff_proc = subprocess.run(
            ["git", "-C", str(root), "diff", "--name-only", ref],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as exc:
        return [], f"Failed to execute git: {exc}"
    if diff_proc.returncode != 0:
        err = diff_proc.stderr.strip() or f"git diff exited {diff_proc.returncode}"
        return [], err

    untracked_proc = subprocess.run(
        ["git", "-C", str(root), "ls-files", "--others", "--exclude-standard"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )

    paths: list[str] = []
    seen: set[str] = set()
    for raw in diff_proc.stdout.splitlines() + untracked_proc.stdout.splitlines():
        norm = normalize_rel_path(raw)
        if norm and norm not in seen:
            seen.add(norm)
            paths.append(norm)
    return paths, None


def query_affected(
    root: Path,
    index: dict[str, Any],
    *,
    since_ref: str | None = None,
    files: list[str] | None = None,
    depth: int = 0,
) -> dict[str, Any]:
    """Compute transitively affected .gd files, .tscn scenes, and *_test.gd suites."""
    changed: list[str] = []
    seen_changed: set[str] = set()

    if since_ref is not None or not files:
        git_paths, err = _git_changed_files(root, since_ref)
        if err is not None:
            return {"ok": False, "error": err}
        for p in git_paths:
            if p not in seen_changed:
                seen_changed.add(p)
                changed.append(p)

    if files:
        for raw in files:
            p = normalize_rel_path(raw, root)
            if p and p not in seen_changed:
                seen_changed.add(p)
                changed.append(p)

    gd_files = index["gd_files"]
    tscn_files = index["tscn_files"]
    cpp_files = index.get("cpp_files", {})
    indexed_changed = [p for p in changed if p in gd_files or p in tscn_files or p in cpp_files]

    _, incoming = build_dependency_graph(index)
    rdep_nodes = traverse_graph(incoming, indexed_changed, depth)

    affected_map: dict[str, dict[str, Any]] = {}
    for p in indexed_changed:
        affected_map[p] = {"file": p, "depth": 0, "via": p, "reasons": ["changed"]}
    for item in rdep_nodes:
        affected_map[item["file"]] = item

    # Secondary stem-based test match (catches tests loading scripts dynamically by path)
    target_stems: set[str] = set()
    for p in affected_map:
        if p.endswith(".gd") and classify_scope(p) == "src":
            target_stems.add(Path(p).stem)
    if target_stems:
        for rel in gd_files:
            if rel in affected_map or classify_scope(rel) != "tests":
                continue
            stem = Path(rel).stem
            matched_stem: str | None = None
            if stem.endswith("_test") and stem[:-5] in target_stems:
                matched_stem = stem[:-5]
            elif stem.startswith("test_") and stem[5:] in target_stems:
                matched_stem = stem[5:]
            if matched_stem is not None:
                affected_map[rel] = {
                    "file": rel,
                    "depth": 1,
                    "via": matched_stem,
                    "reasons": ["name_match"],
                }

    affected_src: list[dict[str, Any]] = []
    affected_tools: list[dict[str, Any]] = []
    affected_scenes: list[dict[str, Any]] = []
    affected_tests: list[dict[str, Any]] = []
    affected_test_helpers: list[dict[str, Any]] = []
    affected_native: list[dict[str, Any]] = []

    for item in sorted(affected_map.values(), key=lambda r: (r["depth"], r["file"])):
        rel = item["file"]
        if rel.endswith(".tscn"):
            affected_scenes.append(item)
            continue
        if rel in cpp_files or is_cpp_path(rel) or classify_scope(rel) == "native":
            affected_native.append(item)
            continue
        sc = classify_scope(rel)
        if sc == "src":
            affected_src.append(item)
        elif sc == "tools":
            affected_tools.append(item)
        elif sc == "tests":
            name = Path(rel).name
            if name.endswith("_test.gd") or name.startswith("test_"):
                affected_tests.append(item)
            else:
                affected_test_helpers.append(item)

    return {
        "ok": True,
        "since": since_ref,
        "depth": depth,
        "changed_files": changed,
        "indexed_changed_files": indexed_changed,
        "counts": {
            "changed": len(changed),
            "affected_src": len(affected_src),
            "affected_tools": len(affected_tools),
            "affected_scenes": len(affected_scenes),
            "affected_tests": len(affected_tests),
            "affected_test_helpers": len(affected_test_helpers),
            "affected_native": len(affected_native),
        },
        "affected_src": affected_src,
        "affected_tools": affected_tools,
        "affected_scenes": affected_scenes,
        "affected_tests": affected_tests,
        "affected_test_helpers": affected_test_helpers,
        "affected_native": affected_native,
    }


def query_stats(root: Path, index: dict[str, Any], meta: dict[str, Any]) -> dict[str, Any]:
    """Compute summary counts and cache diagnostics for the index."""
    gd_files = index["gd_files"]
    tscn_files = index["tscn_files"]
    cpp_files = index.get("cpp_files", {})

    scope_counts = {"src": 0, "tests": 0, "tools": 0, "other": 0}
    total_lines = 0
    class_names = 0
    inner_classes = 0
    functions = 0
    signals = 0
    consts = 0
    enums = 0
    vars_count = 0
    preloads = 0
    signal_sites = 0

    for entry in gd_files.values():
        sc = entry.get("scope", "other")
        scope_counts[sc] = scope_counts.get(sc, 0) + 1
        total_lines += entry.get("line_count", 0)
        if entry.get("class_name"):
            class_names += 1
        inner_classes += len(entry.get("inner_classes", []))
        functions += len(entry.get("functions", []))
        signals += len(entry.get("signals", []))
        consts += len(entry.get("consts", []))
        enums += len(entry.get("enums", []))
        vars_count += len(entry.get("vars", []))
        preloads += len(entry.get("preloads", []))
        signal_sites += len(entry.get("signal_sites", []))

    total_cpp_lines = 0
    cpp_classes = 0
    cpp_structs = 0
    cpp_namespaces = 0
    cpp_functions = 0
    cpp_enums = 0
    cpp_consts = 0
    cpp_includes = 0
    for entry in cpp_files.values():
        total_cpp_lines += entry.get("line_count", 0)
        for c in entry.get("classes", []):
            if c.get("kind") == "class":
                cpp_classes += 1
            else:
                cpp_structs += 1
        cpp_namespaces += len(entry.get("namespaces", []))
        cpp_functions += len(entry.get("functions", []))
        cpp_enums += len(entry.get("enums", []))
        cpp_consts += len(entry.get("consts", []))
        cpp_includes += len(entry.get("includes", []))

    cache_path = root / CACHE_REL_PATH
    cache_size_kb = round(cache_path.stat().st_size / 1024.0, 1) if cache_path.is_file() else 0.0

    return {
        "ok": True,
        "root": root.as_posix(),
        "schema_version": index["schema_version"],
        "cache_path": cache_path.as_posix(),
        "cache_status": meta["cache_status"],
        "cache_size_kb": cache_size_kb,
        "elapsed_ms": meta["elapsed_ms"],
        "incremental": {
            "parsed_gd": meta["parsed_gd"],
            "parsed_tscn": meta["parsed_tscn"],
            "parsed_cpp": meta.get("parsed_cpp", 0),
            "pruned_gd": meta["pruned_gd"],
            "pruned_tscn": meta["pruned_tscn"],
            "pruned_cpp": meta.get("pruned_cpp", 0),
        },
        "files": {
            "gd_total": len(gd_files),
            "gd_src": scope_counts["src"],
            "gd_tests": scope_counts["tests"],
            "gd_tools": scope_counts["tools"],
            "tscn_total": len(tscn_files),
            "total_gd_lines": total_lines,
            "cpp_total": len(cpp_files),
            "total_cpp_lines": total_cpp_lines,
        },
        "symbols": {
            "class_names": class_names,
            "inner_classes": inner_classes,
            "functions": functions,
            "signals": signals,
            "consts": consts,
            "enums": enums,
            "vars": vars_count,
            "preloads": preloads,
            "signal_sites": signal_sites,
        },
        "cpp_symbols": {
            "classes": cpp_classes,
            "structs": cpp_structs,
            "namespaces": cpp_namespaces,
            "functions": cpp_functions,
            "enums": cpp_enums,
            "consts": cpp_consts,
            "includes": cpp_includes,
        },
    }


# ---------------------------------------------------------------------------
# Human-readable formatters
# ---------------------------------------------------------------------------


_COMPACT_SIG_TAIL_RE = re.compile(
    r"^(?:\s+(?:const|noexcept(?:\([^)]*\))?|override|final|volatile|&|&&))*(?:\s*->\s*.+)?$"
)


def _compact_signature(sig: str, max_chars: int = DEFAULT_MAX_SIG_CHARS) -> str:
    """Compact an overlong declaration signature to at most `max_chars` for plain-text output."""
    if max_chars <= 0 or len(sig) <= max_chars:
        return sig
    if max_chars == 1:
        return "…"

    # Locate top-level (...) spans while ignoring string/char literals and C++ digit separators.
    spans: list[tuple[int, int]] = []
    in_str: str | None = None
    esc = False
    depth = 0
    open_pos = -1
    n = len(sig)
    for i, ch in enumerate(sig):
        if in_str is not None:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == in_str:
                in_str = None
            continue
        if (
            ch == "'"
            and 0 < i < n - 1
            and sig[i - 1] in "0123456789abcdefABCDEF"
            and sig[i + 1] in "0123456789abcdefABCDEF"
        ):
            continue
        if ch in ('"', "'"):
            in_str = ch
            continue
        if ch == "(":
            if depth == 0:
                open_pos = i
            depth += 1
        elif ch == ")" and depth > 0:
            depth -= 1
            if depth == 0 and open_pos >= 0:
                spans.append((open_pos, i))
                open_pos = -1

    if spans:
        open_idx, close_idx = spans[-1]
        if len(spans) >= 2 and sig[spans[-2][1] + 1 : open_idx].strip() == "noexcept":
            open_idx, close_idx = spans[-2]
        tail = sig[close_idx + 1 :]
        if len(tail) <= 28 and (not tail or _COMPACT_SIG_TAIL_RE.match(tail)):
            prefix = sig[: open_idx + 1]
            params = sig[open_idx + 1 : close_idx]
            closing = ")" + tail
            budget = max_chars - len(prefix) - len(closing)
            if budget >= 3:
                best_comma = -1
                if budget >= 5:
                    p_str: str | None = None
                    p_esc = False
                    p_depth = 0
                    p_angle = 0
                    pn = len(params)
                    limit = min(pn - 1, budget - 5)
                    for j in range(limit + 1):
                        c = params[j]
                        if p_str is not None:
                            if p_esc:
                                p_esc = False
                            elif c == "\\":
                                p_esc = True
                            elif c == p_str:
                                p_str = None
                            continue
                        if (
                            c == "'"
                            and 0 < j < pn - 1
                            and params[j - 1] in "0123456789abcdefABCDEF"
                            and params[j + 1] in "0123456789abcdefABCDEF"
                        ):
                            continue
                        if c in ('"', "'"):
                            p_str = c
                            continue
                        if c in "([{":
                            p_depth += 1
                        elif c in ")]}":
                            p_depth = max(0, p_depth - 1)
                        elif c == "<":
                            p_angle += 1
                        elif c == ">":
                            p_angle = max(0, p_angle - 1)
                        elif c == "," and p_depth == 0 and p_angle == 0:
                            best_comma = j
                if best_comma > 0:
                    return f"{prefix}{params[:best_comma].rstrip()}, ...{closing}"
                if budget > 3:
                    kept = params[: budget - 3].rstrip(" ,")
                    return f"{prefix}{kept}...{closing}"
                return f"{prefix}...{closing}"

    return sig[: max_chars - 1].rstrip() + "…"


def _format_outline_text(res: dict[str, Any], *, full_sigs: bool = False) -> str:
    if not res["ok"]:
        return f"ERROR: {res['error']}"
    fmt_sig = (lambda s: s) if full_sigs else _compact_signature
    if res.get("language") == "cpp":
        c = res["total_counts"] if res["funcs_only"] else res["counts"]
        lines = [
            f"{res['file']}  (C++)",
            (
                f"Lines: {res['line_count']} | funcs: {c['functions']} | classes: {c['classes']} | "
                f"structs: {c['structs']} | namespaces: {c['namespaces']} | enums: {c['enums']} | "
                f"consts: {c['consts']} | includes: {c['includes']}"
            ),
        ]
        if not res["funcs_only"]:
            if res.get("includes"):
                lines.append(f"\nINCLUDES ({len(res['includes'])}):")
                for inc in res["includes"]:
                    lines.append(f'  #include "{inc}"')
            if res.get("namespaces"):
                lines.append(f"\nNAMESPACES ({len(res['namespaces'])}):")
                for ns in res["namespaces"]:
                    owner_tag = f"[{ns['owner_class']}] " if ns.get("owner_class") else ""
                    rng = f"L{ns['start_line']}-L{ns['end_line']}"
                    lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(ns['signature'])}")
            if res.get("classes"):
                lines.append(f"\nCLASSES / STRUCTS ({len(res['classes'])}):")
                for cls in res["classes"]:
                    owner_tag = f"[{cls['owner_class']}] " if cls.get("owner_class") else ""
                    rng = f"L{cls['start_line']}-L{cls['end_line']}"
                    lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(cls['signature'])}")
            if res.get("enums"):
                lines.append(f"\nENUMS ({len(res['enums'])}):")
                for e in res["enums"]:
                    owner_tag = f"[{e['owner_class']}] " if e.get("owner_class") else ""
                    rng = f"L{e['line']}-L{e['end_line']}"
                    lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(e['signature'])}")
            if res.get("consts"):
                lines.append(f"\nCONSTS ({len(res['consts'])}):")
                for co in res["consts"]:
                    owner_tag = f"[{co['owner_class']}] " if co.get("owner_class") else ""
                    rng = f"L{co['line']}" if co["line"] == co["end_line"] else f"L{co['line']}-L{co['end_line']}"
                    lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(co['signature'])}")

        lines.append(f"\nFUNCTIONS ({len(res['functions'])}):")
        for fn in res["functions"]:
            owner_tag = f"[{fn['owner_class']}] " if fn.get("owner_class") else ""
            rng = f"L{fn['line']}-L{fn['end_line']}"
            lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(fn['signature'])}")
        return "\n".join(lines)

    header_parts: list[str] = []
    if res.get("class_name"):
        header_parts.append(f"class_name {res['class_name']}")
    if res.get("extends"):
        header_parts.append(f"extends {res['extends']}")
    hdr_suffix = f"  ({' '.join(header_parts)})" if header_parts else ""
    c = res["total_counts"] if res["funcs_only"] else res["counts"]
    lines = [
        f"{res['file']}{hdr_suffix}",
        (
            f"Lines: {res['line_count']} | funcs: {c['functions']} | signals: {c['signals']} | "
            f"consts: {c['consts']} | enums: {c['enums']} | vars: {c['vars']} | "
            f"inner_classes: {c['inner_classes']} | preloads: {c['preloads']}"
        ),
    ]
    top_cn = res.get("class_name")

    if not res["funcs_only"]:
        if res["signals"]:
            lines.append(f"\nSIGNALS ({len(res['signals'])}):")
            for sg in res["signals"]:
                owner_tag = f"[{sg['owner_class']}] " if sg["owner_class"] and sg["owner_class"] != top_cn else ""
                lines.append(f"  L{sg['line']:<6} {owner_tag}{fmt_sig(sg['signature'])}")
        if res["enums"]:
            lines.append(f"\nENUMS ({len(res['enums'])}):")
            for e in res["enums"]:
                owner_tag = f"[{e['owner_class']}] " if e["owner_class"] and e["owner_class"] != top_cn else ""
                lines.append(f"  L{e['line']:<6} {owner_tag}enum {e['name']}")
        if res["consts"]:
            lines.append(f"\nCONSTS ({len(res['consts'])}):")
            for co in res["consts"]:
                owner_tag = f"[{co['owner_class']}] " if co["owner_class"] and co["owner_class"] != top_cn else ""
                lines.append(f"  L{co['line']:<6} {owner_tag}const {co['name']}")
        if res["vars"]:
            lines.append(f"\nVARS ({len(res['vars'])}):")
            for v in res["vars"]:
                owner_tag = f"[{v['owner_class']}] " if v["owner_class"] and v["owner_class"] != top_cn else ""
                exp_tag = "@export " if v.get("exported") else ""
                lines.append(f"  L{v['line']:<6} {owner_tag}{exp_tag}var {v['name']}")
        if res["inner_classes"]:
            lines.append(f"\nINNER CLASSES ({len(res['inner_classes'])}):")
            for ic in res["inner_classes"]:
                ext = f" extends {ic['extends']}" if ic.get("extends") else ""
                rng = f"L{ic['start_line']}-L{ic['end_line']}"
                lines.append(f"  {rng:<14} class {ic['name']}{ext}")

    lines.append(f"\nFUNCTIONS ({len(res['functions'])}):")
    for fn in res["functions"]:
        owner_tag = f"[{fn['owner_class']}] " if fn["owner_class"] and fn["owner_class"] != top_cn else ""
        rng = f"L{fn['line']}-L{fn['end_line']}"
        lines.append(f"  {rng:<14} {owner_tag}{fmt_sig(fn['signature'])}")

    return "\n".join(lines)


def _format_slice_text(res: dict[str, Any]) -> str:
    if not res["ok"]:
        lines = [f"ERROR: {res['error']}"]
        cands = res.get("candidates") or []
        if cands:
            lines.append("Candidates:")
            for c in cands:
                lines.append(f"  {c}")
        return "\n".join(lines)

    out: list[str] = []
    total = res.get("total_matches", len(res["matches"]))
    for i, m in enumerate(res["matches"], 1):
        owner = f"[{m['owner_class']}] " if m.get("owner_class") else ""
        idx_tag = f" ({i}/{total})" if total > 1 else ""
        out.append(
            f"=== {res['file']}:L{m['start_line']}-L{m['end_line']} [{m['kind']}]{idx_tag} {owner}{m['signature']} ==="
        )
        out.append(m["text"])
        if m.get("truncated"):
            emitted_count = m.get("line_count", len(m["text"].splitlines()) if m["text"] else 0)
            out.append(
                f"... (truncated to {emitted_count} lines; {m['omitted_lines']} more lines through L{m['end_line']} — pass --max-lines 0 for full body)"
            )
    if res.get("matches_truncated"):
        out.append(
            f"\n(Showing first {len(res['matches'])} of {total} matches — qualify the name or pass --index 1..{total})"
        )
    return "\n".join(out)


def _format_def_text(res: dict[str, Any], *, full_sigs: bool = False) -> str:
    header = f"Definitions matching '{res['symbol']}' (kind={res['kind']}, scope={res['scope']}, exact={res['exact']}): {res['count']}"
    if not res["matches"]:
        return header
    fmt_sig = (lambda s: s) if full_sigs else _compact_signature
    lines = [header]
    for m in res["matches"]:
        loc = f"{m['file']}:{m['line']}-{m['end_line']}" if m["end_line"] != m["line"] else f"{m['file']}:{m['line']}"
        owner = f" [{m['owner_class']}]" if m.get("owner_class") and m["kind"] != "class" else ""
        lines.append(f"  [{m['kind']:6s}] {loc}{owner}  {fmt_sig(m['signature'])}")
    return "\n".join(lines)


def _format_refs_text(res: dict[str, Any]) -> str:
    trunc_note = f" (showing first {len(res['refs'])} of {res['total']})" if res["truncated"] else ""
    header = (
        f"References to '{res['symbol']}' (scope={res['scope']}): "
        f"{res['total']} hit(s) in {res['files_matched']} file(s){trunc_note}"
    )
    if not res["refs"]:
        return header
    lines = [header]
    for r in res["refs"]:
        fn_tag = r["enclosing_func"] or "<top-level>"
        def_tag = " [def]" if r["is_def"] else ""
        snip = r["snippet"]
        if len(snip) > 140:
            snip = snip[:137] + "..."
        lines.append(f"  {r['file']}:{r['line']}  ({fn_tag}){def_tag}  {snip}")
    return "\n".join(lines)


def _format_signals_text(res: dict[str, Any]) -> str:
    lines = [
        f"Signals for '{res['target']}' (resolved as {res['resolved_as']}): "
        f"{len(res['declarations'])} decl(s), {len(res['emit_sites'])} emit(s), {len(res['connect_sites'])} connect(s)"
    ]
    if res["declarations"]:
        lines.append("\nDECLARATIONS:")
        for d in res["declarations"]:
            owner = f" [{d['owner_class']}]" if d.get("owner_class") else ""
            lines.append(f"  {d['file']}:{d['line']}{owner}  {d['signature']}")
    if res["emit_sites"]:
        lines.append("\nEMIT SITES:")
        for s in res["emit_sites"]:
            fn_tag = s["enclosing_func"] or "<top-level>"
            lines.append(f"  {s['file']}:{s['line']}  ({fn_tag})  [{s['signal']}]  {s['snippet']}")
    if res["connect_sites"]:
        lines.append("\nCONNECT SITES:")
        for s in res["connect_sites"]:
            fn_tag = s["enclosing_func"] or "<top-level>"
            lines.append(f"  {s['file']}:{s['line']}  ({fn_tag})  [{s['signal']}]  {s['snippet']}")
    return "\n".join(lines)


def _format_deps_text(res: dict[str, Any]) -> str:
    if not res["ok"]:
        return f"ERROR: {res['error']}"
    label = "Reverse dependents (rdeps)" if res["direction"] == "rdeps" else "Dependencies (deps)"
    depth_str = "unlimited" if res["depth"] == 0 else str(res["depth"])
    lines = [f"{label} of {res['file']} (depth={depth_str}): {res['count']}"]
    for dep in res["dependencies"]:
        reasons = ", ".join(dep["reasons"])
        via_note = f" via {dep['via']}" if dep["depth"] > 1 else ""
        lines.append(f"  [d{dep['depth']}] {dep['file']}  ({reasons}{via_note})")
    return "\n".join(lines)


def _format_affected_text(res: dict[str, Any]) -> str:
    if not res["ok"]:
        return f"ERROR: {res['error']}"
    c = res["counts"]
    lines = [
        f"Affected analysis (changed={c['changed']}, src={c['affected_src']}, "
        f"native={c.get('affected_native', 0)}, tools={c['affected_tools']}, "
        f"scenes={c['affected_scenes']}, tests={c['affected_tests']}):"
    ]
    if res["changed_files"]:
        lines.append("\nCHANGED FILES:")
        for p in res["changed_files"]:
            lines.append(f"  {p}")
    if res["affected_src"]:
        lines.append(f"\nAFFECTED SRC ({len(res['affected_src'])}):")
        for item in res["affected_src"]:
            lines.append(f"  [d{item['depth']}] {item['file']}  ({', '.join(item['reasons'])})")
    if res.get("affected_native"):
        lines.append(f"\nAFFECTED NATIVE ({len(res['affected_native'])}):")
        for item in res["affected_native"]:
            lines.append(f"  [d{item['depth']}] {item['file']}  ({', '.join(item['reasons'])})")
    if res["affected_tools"]:
        lines.append(f"\nAFFECTED TOOLS ({len(res['affected_tools'])}):")
        for item in res["affected_tools"]:
            lines.append(f"  [d{item['depth']}] {item['file']}  ({', '.join(item['reasons'])})")
    if res["affected_scenes"]:
        lines.append(f"\nAFFECTED SCENES ({len(res['affected_scenes'])}):")
        for item in res["affected_scenes"]:
            lines.append(f"  [d{item['depth']}] {item['file']}  ({', '.join(item['reasons'])})")
    if res["affected_tests"]:
        lines.append(f"\nAFFECTED TESTS ({len(res['affected_tests'])}):")
        for item in res["affected_tests"]:
            lines.append(f"  [d{item['depth']}] {item['file']}  ({', '.join(item['reasons'])})")
        test_args = " ".join(item["file"] for item in res["affected_tests"])
        lines.append(f"\nRun tests:\n  python -I tools/run-tests-balanced.py {test_args}")
    if res["affected_src"]:
        src_args = " ".join(item["file"] for item in res["affected_src"])
        lines.append(f"\nCheck scripts:\n  python -I tools/check.py --scripts {src_args}")
    return "\n".join(lines)


def _format_stats_text(res: dict[str, Any]) -> str:
    f = res["files"]
    s = res["symbols"]
    cs = res.get("cpp_symbols", {})
    inc = res["incremental"]
    lines = [
        f"GD Index Stats ({res['cache_status']}, {res['elapsed_ms']:.1f} ms)",
        f"  Root:    {res['root']}",
        f"  Cache:   {res['cache_path']} ({res['cache_size_kb']:.1f} KB, schema v{res['schema_version']})",
        (
            f"  Updated: parsed_gd={inc['parsed_gd']}, parsed_tscn={inc['parsed_tscn']}, "
            f"parsed_cpp={inc.get('parsed_cpp', 0)}, pruned_gd={inc['pruned_gd']}, "
            f"pruned_tscn={inc['pruned_tscn']}, pruned_cpp={inc.get('pruned_cpp', 0)}"
        ),
        (
            f"  Files:   {f['gd_total']} .gd (src={f['gd_src']}, tests={f['gd_tests']}, tools={f['gd_tools']}), "
            f"{f['tscn_total']} .tscn, {f['total_gd_lines']:,} GD LOC | "
            f"{f.get('cpp_total', 0)} C++ ({f.get('total_cpp_lines', 0):,} LOC)"
        ),
        (
            f"  GD Sym:  {s['class_names']} class_names, {s['inner_classes']} inner_classes, "
            f"{s['functions']} funcs, {s['signals']} signals, {s['consts']} consts, "
            f"{s['enums']} enums, {s['vars']} vars, {s['preloads']} preloads, {s['signal_sites']} signal_sites"
        ),
    ]
    if f.get("cpp_total", 0) > 0:
        lines.append(
            f"  C++ Sym: {cs.get('classes', 0)} classes, {cs.get('structs', 0)} structs, "
            f"{cs.get('namespaces', 0)} namespaces, {cs.get('functions', 0)} funcs, "
            f"{cs.get('enums', 0)} enums, {cs.get('consts', 0)} consts, {cs.get('includes', 0)} includes"
        )
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# CLI wiring
# ---------------------------------------------------------------------------


def _add_shared_flags(parser: argparse.ArgumentParser, *, is_subparser: bool) -> None:
    """Attach global flags cleanly so they work both before and after the subcommand."""
    default_false: Any = argparse.SUPPRESS if is_subparser else False
    default_none: Any = argparse.SUPPRESS if is_subparser else None
    parser.add_argument("--json", action="store_true", default=default_false, help="Emit machine-readable JSON")
    parser.add_argument("--root", type=str, default=default_none, help="Override repository root directory")
    parser.add_argument("--no-cache", action="store_true", default=default_false, help="Bypass reading/writing cache")
    parser.add_argument("--rebuild", action="store_true", default=default_false, help="Force full cache rebuild")


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="gd_index.py",
        description="Zero-RAM Python GDScript symbol & dependency index (stdlib only).",
    )
    _add_shared_flags(parser, is_subparser=False)

    sub = parser.add_subparsers(dest="command", required=True)

    p_outline = sub.add_parser("outline", help="Print structured outline with exact line ranges for one .gd or C++ file")
    p_outline.add_argument("file", help="Path to .gd or C++ file (repo-relative, res://..., or absolute)")
    p_outline.add_argument("--funcs-only", action="store_true", help="Show functions only")
    p_outline.add_argument("--filter", type=str, default=None, help="Case-insensitive substring filter on symbol names")
    p_outline.add_argument("--full-sigs", action="store_true", help="Show full untruncated signatures in plain-text output")
    _add_shared_flags(p_outline, is_subparser=True)

    p_slice = sub.add_parser("slice", help="Print exact line-numbered source body of a symbol in a .gd or C++ file")
    p_slice.add_argument("file", help="Path to .gd or C++ file (repo-relative, res://..., or absolute)")
    p_slice.add_argument("symbol", help="Symbol name (bare or qualified: InnerClass.foo / ClassName::method)")
    p_slice.add_argument(
        "--kind",
        choices=("func", "class", "signal", "const", "enum", "var", "struct", "all"),
        default="all",
        help="Symbol kind filter (default: all)",
    )
    p_slice.add_argument("--context", type=int, default=0, help="Context lines before and after the symbol (default: 0)")
    p_slice.add_argument(
        "--max-lines",
        type=int,
        default=SLICE_DEFAULT_MAX_LINES,
        help=f"Maximum lines per match (default: {SLICE_DEFAULT_MAX_LINES}; 0 = unlimited)",
    )
    p_slice.add_argument("--index", type=int, default=None, help="1-based match index to select when multiple overloads match")
    _add_shared_flags(p_slice, is_subparser=True)

    p_def = sub.add_parser("def", help="Find matching symbol declarations across the repo (.gd + native C++)")
    p_def.add_argument("symbol", help="Symbol name or substring")
    p_def.add_argument(
        "--kind",
        choices=("func", "class", "struct", "signal", "const", "enum", "var", "all"),
        default="all",
        help="Symbol kind filter (default: all)",
    )
    p_def.add_argument(
        "--scope",
        choices=("src", "tests", "tools", "native", "all"),
        default="all",
        help="Directory scope filter (default: all)",
    )
    p_def.add_argument("--exact", action="store_true", help="Require exact case-sensitive name match")
    p_def.add_argument("--full-sigs", action="store_true", help="Show full untruncated signatures in plain-text output")
    _add_shared_flags(p_def, is_subparser=True)

    p_refs = sub.add_parser("refs", help="Fast lexical scan for references/call sites (ignoring comments & strings)")
    p_refs.add_argument("symbol", help="Exact identifier token to search for")
    p_refs.add_argument(
        "--scope",
        choices=("src", "tests", "tools", "native", "all"),
        default="all",
        help="Directory scope filter (default: all)",
    )
    p_refs.add_argument("--limit", type=int, default=0, help="Maximum number of matches to return (0 = unlimited)")
    _add_shared_flags(p_refs, is_subparser=True)

    p_sig = sub.add_parser("signals", help="List signal declarations and every .emit / emit_signal / .connect site")
    p_sig.add_argument("target", help="Class name, .gd file path, or signal name")
    _add_shared_flags(p_sig, is_subparser=True)

    p_deps = sub.add_parser("deps", help="Show outgoing dependencies of a .gd, .tscn, or C++ file")
    p_deps.add_argument("file", help="Path to .gd, .tscn, or C++ file")
    p_deps.add_argument("--depth", type=int, default=1, help="Traversal depth (default: 1; 0 = unlimited)")
    _add_shared_flags(p_deps, is_subparser=True)

    p_rdeps = sub.add_parser("rdeps", help="Show reverse dependents (.gd, .tscn, or C++) of a file")
    p_rdeps.add_argument("file", help="Path to .gd, .tscn, or C++ file")
    p_rdeps.add_argument("--depth", type=int, default=1, help="Traversal depth (default: 1; 0 = unlimited)")
    _add_shared_flags(p_rdeps, is_subparser=True)

    p_aff = sub.add_parser("affected", help="Compute transitively affected .gd files, .tscn scenes, native C++, and tests")
    p_aff.add_argument("--since", type=str, default=None, help="Git ref to diff against (plus untracked files)")
    p_aff.add_argument("--files", nargs="+", default=None, help="Explicit list of changed files")
    p_aff.add_argument("--depth", type=int, default=0, help="Reverse-dependency traversal depth (default: 0 = unlimited)")
    _add_shared_flags(p_aff, is_subparser=True)

    p_stats = sub.add_parser("stats", help="Show index summary and cache timings")
    _add_shared_flags(p_stats, is_subparser=True)

    return parser


def _emit(payload: dict[str, Any], text: str, *, as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
    else:
        print(text)


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    root = Path(args.root).resolve() if args.root else default_repo_root()
    use_cache = not bool(args.no_cache)
    rebuild = bool(args.rebuild)
    as_json = bool(args.json)

    cmd = args.command

    if cmd == "outline":
        res = query_outline(
            root,
            args.file,
            funcs_only=bool(args.funcs_only),
            filter_substr=args.filter,
            use_cache=use_cache,
            rebuild=rebuild,
        )
        _emit(res, _format_outline_text(res, full_sigs=bool(args.full_sigs)), as_json=as_json)
        return 0 if res["ok"] else 1

    if cmd == "slice":
        res = query_slice(
            root,
            args.file,
            args.symbol,
            kind=args.kind,
            context=args.context,
            max_lines=args.max_lines,
            match_index=args.index,
            use_cache=use_cache,
            rebuild=rebuild,
        )
        _emit(res, _format_slice_text(res), as_json=as_json)
        return 0 if res["ok"] else 1

    index, meta = load_or_build_index(root, use_cache=use_cache, rebuild=rebuild)

    if cmd == "stats":
        res = query_stats(root, index, meta)
        _emit(res, _format_stats_text(res), as_json=as_json)
        return 0

    if cmd == "def":
        res = query_def(index, args.symbol, kind=args.kind, scope=args.scope, exact=bool(args.exact))
        res["meta"] = meta
        _emit(res, _format_def_text(res, full_sigs=bool(args.full_sigs)), as_json=as_json)
        return 0

    if cmd == "refs":
        res = query_refs(root, index, args.symbol, scope=args.scope, limit=args.limit)
        res["meta"] = meta
        _emit(res, _format_refs_text(res), as_json=as_json)
        return 0

    if cmd == "signals":
        res = query_signals(root, index, args.target)
        res["meta"] = meta
        _emit(res, _format_signals_text(res), as_json=as_json)
        return 0

    if cmd == "deps":
        res = query_deps(root, index, args.file, reverse=False, depth=args.depth)
        res["meta"] = meta
        _emit(res, _format_deps_text(res), as_json=as_json)
        return 0 if res["ok"] else 1

    if cmd == "rdeps":
        res = query_deps(root, index, args.file, reverse=True, depth=args.depth)
        res["meta"] = meta
        _emit(res, _format_deps_text(res), as_json=as_json)
        return 0 if res["ok"] else 1

    if cmd == "affected":
        res = query_affected(root, index, since_ref=args.since, files=args.files, depth=args.depth)
        res["meta"] = meta
        _emit(res, _format_affected_text(res), as_json=as_json)
        return 0 if res["ok"] else 1

    parser.error(f"Unknown command: {cmd}")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
