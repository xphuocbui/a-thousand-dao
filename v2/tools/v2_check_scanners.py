"""Source-code comment/string/regex-literal scanners extracted from `v2_check.py`."""
from __future__ import annotations

import re
from typing import Optional

_JS_REGEX_PREFIX_KEYWORDS = frozenset({
    "return",
    "case",
    "throw",
    "typeof",
    "void",
    "delete",
    "in",
    "instanceof",
    "new",
    "of",
    "yield",
    "await",
    "else",
    "do",
    "export",
    "default",
})
_JS_REGEX_PREFIX_CHARS = frozenset("(=:,!?[{;~^|&+-*%<>")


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


def scan_rust(text: str, blank_comments: bool = True, blank_strings: bool = False) -> str:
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
        if ch == '"' or (
            ch in ("b", "c")
            and nxt == '"'
            and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] == "_"))
        ):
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


def _is_js_regex_start(prev_char: str, prev_word: str) -> bool:
    if prev_char == "":
        return True
    if prev_word in _JS_REGEX_PREFIX_KEYWORDS:
        return True
    return prev_char in _JS_REGEX_PREFIX_CHARS


def strip_js_comments_and_strings(text: str, blank_strings: bool = True) -> str:
    """Return a same-length view of JS/TS source with comments, strings, and regex literals blanked.

    Template literals (`...${expr}...`) keep interpolated `${...}` expressions intact so
    banned patterns inside template expressions and nested backticks cannot evade scanning.
    """
    out = list(text)
    n = len(text)
    i = 0
    prev_sig = ""
    prev_word = ""
    template_brace_depths: list[int] = []

    def consume_template_text(start: int) -> int:
        nonlocal prev_sig, prev_word
        j = start
        while j < n:
            if text[j] == "\\":
                step = 2 if j + 1 < n else 1
                if blank_strings:
                    _blank_keeping_newlines(out, j, j + step)
                j += step
                continue
            if text[j] == "`":
                if blank_strings:
                    _blank_keeping_newlines(out, j, j + 1)
                prev_sig = "`"
                prev_word = ""
                return j + 1
            if text[j] == "$" and j + 1 < n and text[j + 1] == "{":
                if blank_strings:
                    _blank_keeping_newlines(out, j, j + 2)
                template_brace_depths.append(1)
                prev_sig = "{"
                prev_word = ""
                return j + 2
            if blank_strings and text[j] != "\n":
                out[j] = " "
            j += 1
        prev_sig = "`"
        prev_word = ""
        return n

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
        if ch == "/" and _is_js_regex_start(prev_sig, prev_word):
            j = i + 1
            in_class = False
            closed = False
            while j < n and text[j] != "\n":
                c = text[j]
                if c == "\\":
                    j += 2
                    continue
                if c == "[" and not in_class:
                    in_class = True
                elif c == "]" and in_class:
                    in_class = False
                elif c == "/" and not in_class:
                    j += 1
                    while j < n and text[j].isalpha():
                        j += 1
                    closed = True
                    break
                j += 1
            if closed:
                if blank_strings:
                    _blank_keeping_newlines(out, i, j)
                i = j
                prev_sig = "/"
                prev_word = ""
                continue
        if ch == "`":
            if blank_strings:
                _blank_keeping_newlines(out, i, i + 1)
            i = consume_template_text(i + 1)
            continue
        if ch in ('"', "'"):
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
            prev_sig = quote
            prev_word = ""
            continue
        if ch == "{" and template_brace_depths:
            template_brace_depths[-1] += 1
            prev_sig = "{"
            prev_word = ""
            i += 1
            continue
        if ch == "}" and template_brace_depths:
            template_brace_depths[-1] -= 1
            if template_brace_depths[-1] == 0:
                template_brace_depths.pop()
                if blank_strings:
                    _blank_keeping_newlines(out, i, i + 1)
                i = consume_template_text(i + 1)
                continue
            prev_sig = "}"
            prev_word = ""
            i += 1
            continue
        if ch.isalnum() or ch in ("_", "$"):
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] in ("_", "$")):
                j += 1
            prev_word = text[i:j]
            prev_sig = text[j - 1]
            i = j
            continue
        if not ch.isspace():
            prev_sig = ch
            prev_word = ""
        i += 1
    return "".join(out)


def strip_toml_comments(text: str) -> str:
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


def strip_rust_cfg_test(text: str) -> str:
    """Remove #[cfg(test)] items and #![cfg(test)] files from Rust source for LOC counting."""
    masked = scan_rust(text, blank_comments=True, blank_strings=True)
    if re.search(r"#!\[\s*cfg\s*\(\s*test\s*\)\s*\]", masked):
        return ""
    lines = text.splitlines()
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
        bracket_depth = 0
        paren_depth = 0
        entered_block = False
        end_pos = j
        while j < n:
            ch = masked[j]
            if ch == "[":
                bracket_depth += 1
            elif ch == "]" and bracket_depth > 0:
                bracket_depth -= 1
            elif ch == "(":
                paren_depth += 1
            elif ch == ")" and paren_depth > 0:
                paren_depth -= 1
            elif bracket_depth == 0 and paren_depth == 0:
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

    return "\n".join(line for idx, line in enumerate(lines) if not excluded[idx])
