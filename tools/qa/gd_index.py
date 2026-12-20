#!/usr/bin/env python3
"""Zero-RAM Python GDScript symbol & dependency index (`tools/qa/gd_index.py`).

Fast disk-cached static analysis and navigation for large Godot 4 GDScript codebases
using Python stdlib only — zero external dependencies, zero resident daemon.

Usage:
  python -I tools/qa/gd_index.py stats [--json]
  python -I tools/qa/gd_index.py outline <file.gd> [--funcs-only] [--filter <substr>] [--json]
  python -I tools/qa/gd_index.py def <symbol> [--kind func|class|signal|const|enum|var|all] [--scope src|tests|tools|all] [--exact] [--json]
  python -I tools/qa/gd_index.py refs <symbol> [--scope src|tests|tools|all] [--limit N] [--json]
  python -I tools/qa/gd_index.py signals <class_or_file_or_signal> [--json]
  python -I tools/qa/gd_index.py deps <file.gd> [--depth N] [--json]
  python -I tools/qa/gd_index.py rdeps <file.gd> [--depth N] [--json]
  python -I tools/qa/gd_index.py affected [--since REF] [--files path1 ...] [--depth N] [--json]
"""

from __future__ import annotations

import argparse
import bisect
from collections import deque
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from typing import Any

SCHEMA_VERSION = 1
CACHE_REL_PATH = "reports/cache/gd_index.json"
GD_SCOPES: tuple[str, ...] = ("src", "tests", "tools")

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
    """Return top-level scope ('src', 'tests', 'tools', or 'other') for a repo-relative POSIX path."""
    head = rel_path.split("/", 1)[0] if "/" in rel_path else ""
    if head in GD_SCOPES:
        return head
    return "other"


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
    if not isinstance(data.get("gd_files"), dict) or not isinstance(data.get("tscn_files"), dict):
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

    cached_gd: dict[str, Any] = cached["gd_files"] if cached is not None else {}
    cached_tscn: dict[str, Any] = cached["tscn_files"] if cached is not None else {}
    prev_known_classes: set[str] = set(cached.get("known_class_names", [])) if cached is not None else set()

    new_gd: dict[str, Any] = {}
    new_tscn: dict[str, Any] = {}
    parsed_idents: dict[str, set[str]] = {}

    parsed_gd_count = 0
    parsed_tscn_count = 0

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

    pruned_gd = len(set(cached_gd.keys()) - set(new_gd.keys())) if cached is not None else 0
    pruned_tscn = len(set(cached_tscn.keys()) - set(new_tscn.keys())) if cached is not None else 0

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
        or pruned_gd > 0
        or pruned_tscn > 0
        or bool(added_classes)
        or bool(removed_classes)
    )

    index: dict[str, Any] = {
        "schema_version": SCHEMA_VERSION,
        "generated_at": time.time(),
        "known_class_names": sorted(all_class_names),
        "gd_files": new_gd,
        "tscn_files": new_tscn,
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
        "pruned_gd": pruned_gd,
        "pruned_tscn": pruned_tscn,
    }
    return index, meta


def load_single_gd_entry(
    root: Path,
    rel_path: str,
    *,
    use_cache: bool = True,
    rebuild: bool = False,
) -> tuple[dict[str, Any] | None, dict[str, Any]]:
    """Fast path for `outline <file.gd>`: stat one file and reuse its cached entry without full-repo walk."""
    t0 = time.perf_counter()
    abs_path = root / rel_path
    if not abs_path.is_file():
        return None, {"elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2), "cache_status": "missing"}

    st = abs_path.stat()
    mtime_ns, size = st.st_mtime_ns, st.st_size
    cache_path = root / CACHE_REL_PATH

    if use_cache and not rebuild:
        cached = _read_cache_file(cache_path)
        if cached is not None:
            entry = cached["gd_files"].get(rel_path)
            if entry is not None and entry.get("mtime_ns") == mtime_ns and entry.get("size") == size:
                return entry, {
                    "cache_path": cache_path.as_posix(),
                    "cache_status": "hit",
                    "elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2),
                }

    if rebuild and use_cache:
        index, meta = load_or_build_index(root, use_cache=True, rebuild=True)
        entry = index["gd_files"].get(rel_path)
        if entry is not None:
            return entry, meta

    text = abs_path.read_text(encoding="utf-8", errors="replace")
    entry, _ = parse_gd_source(text, rel_path)
    entry["mtime_ns"] = mtime_ns
    entry["size"] = size
    return entry, {
        "cache_path": cache_path.as_posix(),
        "cache_status": "no-cache" if not use_cache else "parsed-single",
        "elapsed_ms": round((time.perf_counter() - t0) * 1000.0, 2),
    }


# ---------------------------------------------------------------------------
# Dependency graph & query implementations
# ---------------------------------------------------------------------------


def build_dependency_graph(
    index: dict[str, Any],
) -> tuple[dict[str, dict[str, list[str]]], dict[str, dict[str, list[str]]]]:
    """Build outgoing (`deps`) and incoming (`rdeps`) adjacency maps with edge reasons."""
    gd_files: dict[str, Any] = index["gd_files"]
    tscn_files: dict[str, Any] = index["tscn_files"]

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
    """Return structured outline for a single `.gd` file."""
    rel = normalize_rel_path(raw_file, root)
    entry, meta = load_single_gd_entry(root, rel, use_cache=use_cache, rebuild=rebuild)
    if entry is None:
        return {"ok": False, "error": f"File not found: {rel}", "file": rel}

    flt = filter_substr.lower() if filter_substr else None

    def _keep(name: str) -> bool:
        return flt is None or flt in name.lower()

    functions = [f for f in entry["functions"] if _keep(f["name"])]
    signals = [] if funcs_only else [s for s in entry["signals"] if _keep(s["name"])]
    consts = [] if funcs_only else [c for c in entry["consts"] if _keep(c["name"])]
    enums = [] if funcs_only else [e for e in entry["enums"] if _keep(e["name"])]
    vars_list = [] if funcs_only else [v for v in entry["vars"] if _keep(v["name"])]
    inner_classes = [] if funcs_only else [c for c in entry["inner_classes"] if _keep(c["name"])]

    return {
        "ok": True,
        "file": rel,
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


def query_def(
    index: dict[str, Any],
    symbol: str,
    *,
    kind: str = "all",
    scope: str = "all",
    exact: bool = False,
) -> dict[str, Any]:
    """Find every declaration matching `symbol` across indexed `.gd` files."""
    sym_lower = symbol.lower()
    scope_order = {"src": 0, "tools": 1, "tests": 2, "other": 3}

    def _match_rank(name: str) -> int | None:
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

    for rel, entry in index["gd_files"].items():
        file_scope = entry.get("scope", classify_scope(rel))
        if scope != "all" and file_scope != scope:
            continue

        s_ord = scope_order.get(file_scope, 3)

        if kind in ("all", "class"):
            cn = entry.get("class_name")
            if cn:
                rank = _match_rank(cn)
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
                rank = _match_rank(ic["name"])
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
                rank = _match_rank(fn["name"])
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
                rank = _match_rank(sg["name"])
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
                rank = _match_rank(c["name"])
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
                rank = _match_rank(e["name"])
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
                rank = _match_rank(v["name"])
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
    """Lexical token scan for `symbol` ignoring comments & string literals, with enclosing function."""
    sym_bytes = symbol.encode("utf-8")
    tok_re = re.compile(rf"\b{re.escape(symbol)}\b")
    scope_order = {"src": 0, "tools": 1, "tests": 2, "other": 3}

    candidates = [
        (rel, entry)
        for rel, entry in index["gd_files"].items()
        if scope == "all" or entry.get("scope", classify_scope(rel)) == scope
    ]
    candidates.sort(key=lambda item: (scope_order.get(item[1].get("scope", "other"), 3), item[0]))

    all_hits: list[dict[str, Any]] = []
    files_matched = 0

    for rel, entry in candidates:
        abs_path = root / rel
        try:
            raw_bytes = abs_path.read_bytes()
        except OSError:
            continue
        if sym_bytes not in raw_bytes:
            continue

        text = _normalize_newlines(raw_bytes.decode("utf-8", errors="replace"))
        stripped_text, _ = strip_strings_and_comments(text)
        raw_lines = text.split("\n")
        stripped_lines = stripped_text.split("\n")

        functions = entry.get("functions", [])
        func_starts = [fn["line"] for fn in functions]
        top_cn = entry.get("class_name")

        # Build set of declaration lines for `symbol` in this file so callers can tell defs vs refs
        def_lines: set[int] = set()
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
            enclosing = _find_enclosing_func(functions, func_starts, lineno, top_cn)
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
    """Query outgoing (`deps`) or incoming (`rdeps`) dependencies for a `.gd` or `.tscn` file."""
    rel = normalize_rel_path(raw_file, root)
    if rel not in index["gd_files"] and rel not in index["tscn_files"]:
        return {"ok": False, "error": f"File not in index: {rel}", "file": rel}

    outgoing, incoming = build_dependency_graph(index)
    adj = incoming if reverse else outgoing
    nodes = traverse_graph(adj, [rel], depth)
    for item in nodes:
        item["type"] = "tscn" if item["file"].endswith(".tscn") else "gd"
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
    indexed_changed = [p for p in changed if p in gd_files or p in tscn_files]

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

    for item in sorted(affected_map.values(), key=lambda r: (r["depth"], r["file"])):
        rel = item["file"]
        if rel.endswith(".tscn"):
            affected_scenes.append(item)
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
        },
        "affected_src": affected_src,
        "affected_tools": affected_tools,
        "affected_scenes": affected_scenes,
        "affected_tests": affected_tests,
        "affected_test_helpers": affected_test_helpers,
    }


def query_stats(root: Path, index: dict[str, Any], meta: dict[str, Any]) -> dict[str, Any]:
    """Compute summary counts and cache diagnostics for the index."""
    gd_files = index["gd_files"]
    tscn_files = index["tscn_files"]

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
            "pruned_gd": meta["pruned_gd"],
            "pruned_tscn": meta["pruned_tscn"],
        },
        "files": {
            "gd_total": len(gd_files),
            "gd_src": scope_counts["src"],
            "gd_tests": scope_counts["tests"],
            "gd_tools": scope_counts["tools"],
            "tscn_total": len(tscn_files),
            "total_gd_lines": total_lines,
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
    }


# ---------------------------------------------------------------------------
# Human-readable formatters
# ---------------------------------------------------------------------------


def _format_outline_text(res: dict[str, Any]) -> str:
    if not res["ok"]:
        return f"ERROR: {res['error']}"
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
                lines.append(f"  L{sg['line']:<6} {owner_tag}{sg['signature']}")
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
        lines.append(f"  {rng:<14} {owner_tag}{fn['signature']}")

    return "\n".join(lines)


def _format_def_text(res: dict[str, Any]) -> str:
    header = f"Definitions matching '{res['symbol']}' (kind={res['kind']}, scope={res['scope']}, exact={res['exact']}): {res['count']}"
    if not res["matches"]:
        return header
    lines = [header]
    for m in res["matches"]:
        loc = f"{m['file']}:{m['line']}-{m['end_line']}" if m["end_line"] != m["line"] else f"{m['file']}:{m['line']}"
        owner = f" [{m['owner_class']}]" if m.get("owner_class") and m["kind"] != "class" else ""
        lines.append(f"  [{m['kind']:6s}] {loc}{owner}  {m['signature']}")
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
        f"tools={c['affected_tools']}, scenes={c['affected_scenes']}, tests={c['affected_tests']}):"
    ]
    if res["changed_files"]:
        lines.append("\nCHANGED FILES:")
        for p in res["changed_files"]:
            lines.append(f"  {p}")
    if res["affected_src"]:
        lines.append(f"\nAFFECTED SRC ({len(res['affected_src'])}):")
        for item in res["affected_src"]:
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
    inc = res["incremental"]
    return "\n".join(
        [
            f"GD Index Stats ({res['cache_status']}, {res['elapsed_ms']:.1f} ms)",
            f"  Root:    {res['root']}",
            f"  Cache:   {res['cache_path']} ({res['cache_size_kb']:.1f} KB, schema v{res['schema_version']})",
            f"  Updated: parsed_gd={inc['parsed_gd']}, parsed_tscn={inc['parsed_tscn']}, pruned_gd={inc['pruned_gd']}, pruned_tscn={inc['pruned_tscn']}",
            f"  Files:   {f['gd_total']} .gd (src={f['gd_src']}, tests={f['gd_tests']}, tools={f['gd_tools']}), {f['tscn_total']} .tscn, {f['total_gd_lines']:,} LOC",
            (
                f"  Symbols: {s['class_names']} class_names, {s['inner_classes']} inner_classes, "
                f"{s['functions']} funcs, {s['signals']} signals, {s['consts']} consts, "
                f"{s['enums']} enums, {s['vars']} vars, {s['preloads']} preloads, {s['signal_sites']} signal_sites"
            ),
        ]
    )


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

    p_outline = sub.add_parser("outline", help="Print structured outline with exact line ranges for one .gd file")
    p_outline.add_argument("file", help="Path to .gd file (repo-relative, res://..., or absolute)")
    p_outline.add_argument("--funcs-only", action="store_true", help="Show functions only")
    p_outline.add_argument("--filter", type=str, default=None, help="Case-insensitive substring filter on symbol names")
    _add_shared_flags(p_outline, is_subparser=True)

    p_def = sub.add_parser("def", help="Find matching symbol declarations across the repo")
    p_def.add_argument("symbol", help="Symbol name or substring")
    p_def.add_argument(
        "--kind",
        choices=("func", "class", "signal", "const", "enum", "var", "all"),
        default="all",
        help="Symbol kind filter (default: all)",
    )
    p_def.add_argument(
        "--scope",
        choices=("src", "tests", "tools", "all"),
        default="all",
        help="Directory scope filter (default: all)",
    )
    p_def.add_argument("--exact", action="store_true", help="Require exact case-sensitive name match")
    _add_shared_flags(p_def, is_subparser=True)

    p_refs = sub.add_parser("refs", help="Fast lexical scan for references/call sites (ignoring comments & strings)")
    p_refs.add_argument("symbol", help="Exact identifier token to search for")
    p_refs.add_argument(
        "--scope",
        choices=("src", "tests", "tools", "all"),
        default="all",
        help="Directory scope filter (default: all)",
    )
    p_refs.add_argument("--limit", type=int, default=0, help="Maximum number of matches to return (0 = unlimited)")
    _add_shared_flags(p_refs, is_subparser=True)

    p_sig = sub.add_parser("signals", help="List signal declarations and every .emit / emit_signal / .connect site")
    p_sig.add_argument("target", help="Class name, .gd file path, or signal name")
    _add_shared_flags(p_sig, is_subparser=True)

    p_deps = sub.add_parser("deps", help="Show outgoing dependencies of a .gd or .tscn file")
    p_deps.add_argument("file", help="Path to .gd or .tscn file")
    p_deps.add_argument("--depth", type=int, default=1, help="Traversal depth (default: 1; 0 = unlimited)")
    _add_shared_flags(p_deps, is_subparser=True)

    p_rdeps = sub.add_parser("rdeps", help="Show reverse dependents (.gd and .tscn) of a file")
    p_rdeps.add_argument("file", help="Path to .gd or .tscn file")
    p_rdeps.add_argument("--depth", type=int, default=1, help="Traversal depth (default: 1; 0 = unlimited)")
    _add_shared_flags(p_rdeps, is_subparser=True)

    p_aff = sub.add_parser("affected", help="Compute transitively affected .gd files, .tscn scenes, and tests")
    p_aff.add_argument("--since", type=str, default=None, help="Git ref to diff against (plus untracked files)")
    p_aff.add_argument("--files", nargs="+", default=None, help="Explicit list of changed files")
    p_aff.add_argument("--depth", type=int, default=0, help="Reverse-dependency traversal depth (default: 0 = unlimited)")
    _add_shared_flags(p_aff, is_subparser=True)

    p_stats = sub.add_parser("stats", help="Show index summary and cache timings")
    _add_shared_flags(p_stats, is_subparser=True)

    return parser


def _emit(payload: dict[str, Any], text: str, *, as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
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
        _emit(res, _format_outline_text(res), as_json=as_json)
        return 0 if res["ok"] else 1

    index, meta = load_or_build_index(root, use_cache=use_cache, rebuild=rebuild)

    if cmd == "stats":
        res = query_stats(root, index, meta)
        _emit(res, _format_stats_text(res), as_json=as_json)
        return 0

    if cmd == "def":
        res = query_def(index, args.symbol, kind=args.kind, scope=args.scope, exact=bool(args.exact))
        res["meta"] = meta
        _emit(res, _format_def_text(res), as_json=as_json)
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
