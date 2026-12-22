#!/usr/bin/env python3
"""Fast pure-stdlib Markdown heading & section indexer CLI (`tools/qa/doc_index.py`).

Navigates large GDDs (`design/gdd/*.md`), UX specs (`design/ux/*.md`), and
technical docs (`docs/**/*.md`) by exact 1-based inclusive line spans (`L<start>-L<end>`)
with zero external dependencies and full UTF-8 / Unicode support.

Usage:
  python -I tools/qa/doc_index.py toc <file.md> [--max-depth N] [--filter <substr>] [--json]
  python -I tools/qa/doc_index.py section <file.md> <heading_query> [--exact] [--shallow] [--max-lines N] [--line-numbers|--no-line-numbers] [--index N] [--json]
  python -I tools/qa/doc_index.py search <query> [--scope gdd|ux|docs|design|all] [--headings-only] [--body] [--limit N] [--json]
  python -I tools/qa/doc_index.py stats [--scope gdd|ux|docs|design|all] [--top N] [--json]
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import sys
import unicodedata
from typing import Any

# Configure UTF-8 safe console output on Windows/POSIX.
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

# Code-fence & ATX heading patterns (CommonMark-compatible, up to 3 leading spaces).
_FENCE_OPEN_RE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
_FENCE_CLOSE_RE = re.compile(r"^ {0,3}(`{3,}|~{3,})[ \t]*$")
_ATX_HEADING_RE = re.compile(r"^ {0,3}(#{1,6})(?:[ \t]+(.*?))?[ \t]*$")
_TRAILING_HASHES_RE = re.compile(r"(?:^|[ \t]+)#+$")
_LEADING_NUM_RE = re.compile(r"^(?:\d+(?:\.\d+)*[.)]?|[A-Za-z][.)])\s+")
_SLUG_STRIP_RE = re.compile(r"[^\w\s-]", flags=re.UNICODE)
_SLUG_DASH_RE = re.compile(r"[\s_-]+")

SCOPES: tuple[str, ...] = ("gdd", "ux", "docs", "design", "all")
DEFAULT_SHORTHAND_DIRS: tuple[str, ...] = ("design/gdd", "design/ux", "docs")
DEFAULT_SECTION_MAX_LINES: int = 200
DEFAULT_SEARCH_LIMIT: int = 25
BODY_SNIPPET_MAX_CHARS: int = 140
BODY_HEADING_MAX_CHARS: int = 64
EXCLUDED_DIRS: frozenset[str] = frozenset(
    {".git", "__pycache__", "node_modules", ".godot", "reports", ".venv", "venv"}
)


@dataclass(frozen=True)
class Heading:
    """Single ATX heading with exact 1-based inclusive section spans."""

    level: int
    title: str
    breadcrumb: str
    slug: str
    start_line: int
    end_line: int
    own_end_line: int
    line_count: int
    own_line_count: int
    approx_bytes: int
    approx_tokens: int

    def to_dict(self) -> dict[str, Any]:
        return {
            "level": self.level,
            "title": self.title,
            "breadcrumb": self.breadcrumb,
            "slug": self.slug,
            "start_line": self.start_line,
            "end_line": self.end_line,
            "own_end_line": self.own_end_line,
            "line_count": self.line_count,
            "own_line_count": self.own_line_count,
            "approx_bytes": self.approx_bytes,
            "approx_tokens": self.approx_tokens,
        }


@dataclass(frozen=True)
class ParsedDoc:
    """Parsed Markdown document with lines and heading tree metadata."""

    rel_path: str
    lines: list[str]
    total_lines: int
    total_bytes: int
    approx_tokens: int
    headings: list[Heading]


def _normalize_rel(path_str: str) -> str:
    return path_str.replace("\\", "/")


def slugify(text: str) -> str:
    """Convert heading text to a Unicode-preserving lowercase anchor slug."""
    cleaned = _SLUG_STRIP_RE.sub("", text.strip().lower())
    return _SLUG_DASH_RE.sub("-", cleaned).strip("-")


def normalize_match(text: str) -> str:
    """Normalize text for forgiving matching (casefold, diacritic & punctuation fold)."""
    s = text.replace("đ", "d").replace("Đ", "D")
    decomposed = unicodedata.normalize("NFKD", s)
    no_marks = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    no_marks = no_marks.casefold()
    no_marks = re.sub(r"[^\w\s]+", " ", no_marks, flags=re.UNICODE)
    return " ".join(no_marks.split())


def _strip_heading_number(title: str) -> str:
    return _LEADING_NUM_RE.sub("", title.strip()).strip()


def _clean_atx_title(raw_title: str | None) -> str:
    if not raw_title:
        return ""
    title = raw_title.strip()
    if not title:
        return ""
    stripped = _TRAILING_HASHES_RE.sub("", title).strip()
    return stripped


def parse_markdown_text(text: str, rel_path: str = "<memory>", raw_bytes_len: int | None = None) -> ParsedDoc:
    """Parse Markdown text into clean lines and code-fence-aware ATX headings."""
    raw_lines = text.splitlines(keepends=True)
    clean_lines: list[str] = []
    byte_prefix: list[int] = [0]

    for raw in raw_lines:
        clean_lines.append(raw.rstrip("\r\n"))
        byte_prefix.append(byte_prefix[-1] + len(raw.encode("utf-8")))

    total_lines = len(clean_lines)
    total_bytes = raw_bytes_len if raw_bytes_len is not None else byte_prefix[-1]

    in_fence = False
    fence_char = ""
    fence_len = 0
    raw_headings: list[tuple[int, int, str]] = []  # (line_no, level, title)

    for idx, line in enumerate(clean_lines, start=1):
        if in_fence:
            close_m = _FENCE_CLOSE_RE.match(line)
            if close_m:
                marker = close_m.group(1)
                if marker[0] == fence_char and len(marker) >= fence_len:
                    in_fence = False
                    fence_char = ""
                    fence_len = 0
            continue

        open_m = _FENCE_OPEN_RE.match(line)
        if open_m:
            marker = open_m.group(1)
            info = open_m.group(2)
            # CommonMark: backtick fences cannot contain backticks in the info string.
            if marker[0] == "~" or "`" not in info:
                in_fence = True
                fence_char = marker[0]
                fence_len = len(marker)
                continue

        if "#" in line:
            h_m = _ATX_HEADING_RE.match(line)
            if h_m:
                level = len(h_m.group(1))
                title = _clean_atx_title(h_m.group(2))
                if title:
                    raw_headings.append((idx, level, title))

    headings: list[Heading] = []
    stack: list[tuple[int, str]] = []
    n_h = len(raw_headings)

    for i, (start_line, level, title) in enumerate(raw_headings):
        while stack and stack[-1][0] >= level:
            stack.pop()
        stack.append((level, title))
        breadcrumb = " > ".join(t for _, t in stack)

        own_end_line = raw_headings[i + 1][0] - 1 if i + 1 < n_h else total_lines
        end_line = total_lines
        for j in range(i + 1, n_h):
            if raw_headings[j][1] <= level:
                end_line = raw_headings[j][0] - 1
                break

        line_count = max(0, end_line - start_line + 1)
        own_line_count = max(0, own_end_line - start_line + 1)
        approx_bytes = max(0, byte_prefix[end_line] - byte_prefix[start_line - 1])
        headings.append(
            Heading(
                level=level,
                title=title,
                breadcrumb=breadcrumb,
                slug=slugify(title),
                start_line=start_line,
                end_line=end_line,
                own_end_line=own_end_line,
                line_count=line_count,
                own_line_count=own_line_count,
                approx_bytes=approx_bytes,
                approx_tokens=approx_bytes // 4,
            )
        )

    return ParsedDoc(
        rel_path=_normalize_rel(rel_path),
        lines=clean_lines,
        total_lines=total_lines,
        total_bytes=total_bytes,
        approx_tokens=total_bytes // 4,
        headings=headings,
    )


def parse_markdown_file(path: Path, root: Path) -> ParsedDoc:
    """Read and parse a Markdown file from disk (UTF-8 with BOM tolerance)."""
    raw_bytes = path.read_bytes()
    text = raw_bytes.decode("utf-8-sig", errors="replace")
    try:
        rel = _normalize_rel(str(path.resolve().relative_to(root.resolve())))
    except ValueError:
        rel = _normalize_rel(str(path))
    return parse_markdown_text(text, rel_path=rel, raw_bytes_len=len(raw_bytes))


def _walk_markdown(base: Path, *, exclude_reviews: bool = False) -> list[Path]:
    """Recursively list .md files under `base`, sorted by POSIX path."""
    if not base.is_dir():
        return []
    results: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames[:] = sorted(
            d
            for d in dirnames
            if d not in EXCLUDED_DIRS and not (exclude_reviews and d.lower() == "reviews")
        )
        dp = Path(dirpath)
        for fname in sorted(filenames):
            if fname.lower().endswith(".md"):
                results.append(dp / fname)
    return results


def collect_scope_files(root: Path, scope: str) -> list[tuple[str, Path]]:
    """Return sorted list of `(scope_label, Path)` for the given scope."""
    seen: set[Path] = set()
    items: list[tuple[str, Path]] = []

    def _add(label: str, base: Path, *, exclude_reviews: bool = False) -> None:
        for p in _walk_markdown(base, exclude_reviews=exclude_reviews):
            rp = p.resolve()
            if rp not in seen:
                seen.add(rp)
                items.append((label, p))

    if scope == "gdd":
        _add("gdd", root / "design" / "gdd")
    elif scope == "ux":
        _add("ux", root / "design" / "ux")
    elif scope == "docs":
        _add("docs", root / "docs")
    elif scope == "design":
        _add("design", root / "design", exclude_reviews=True)
    else:  # "all"
        _add("gdd", root / "design" / "gdd")
        _add("ux", root / "design" / "ux")
        _add("docs", root / "docs")

    items.sort(key=lambda pair: _normalize_rel(str(pair[1].relative_to(root))).lower())
    return items


def resolve_doc_path(root: Path, target: str) -> tuple[Path | None, list[str], str]:
    """Resolve a path or shorthand name under `design/gdd`, `design/ux`, `docs`.

    Returns `(resolved_path, candidate_rel_paths, error_message)`.
    """
    norm = _normalize_rel(target.strip())
    if not norm:
        return None, [], "Empty document path."

    # 1. Direct path check (absolute or relative to root).
    cand = Path(target)
    if cand.is_absolute() and cand.is_file():
        return cand, [], ""
    rel_cand = root / norm
    if rel_cand.is_file():
        return rel_cand, [], ""

    # Try adding .md directly if omitted.
    if not norm.lower().endswith(".md"):
        rel_md = root / (norm + ".md")
        if rel_md.is_file():
            return rel_md, [], ""

    # 2. Shorthand search under design/gdd, design/ux, docs.
    wanted_names = {norm.lower()}
    if not norm.lower().endswith(".md"):
        wanted_names.add((norm + ".md").lower())
    base_wanted = {Path(w).name.lower() for w in wanted_names}

    matches: list[Path] = []
    seen: set[Path] = set()
    for folder in DEFAULT_SHORTHAND_DIRS:
        for p in _walk_markdown(root / folder):
            rp = p.resolve()
            if rp in seen:
                continue
            rel_str = _normalize_rel(str(p.relative_to(root))).lower()
            if p.name.lower() in base_wanted or any(rel_str.endswith("/" + w) for w in wanted_names):
                seen.add(rp)
                matches.append(p)

    if len(matches) == 1:
        return matches[0], [], ""
    if len(matches) > 1:
        cands = sorted(_normalize_rel(str(m.relative_to(root))) for m in matches)
        return None, cands, f"Ambiguous document '{target}' ({len(cands)} matches): {', '.join(cands)}"
    return None, [], f"Document not found: '{target}'"


def _match_headings(headings: list[Heading], query: str, *, exact: bool = False) -> tuple[int, list[Heading]]:
    """Return `(best_tier, matching_headings)` ranked by match specificity.

    Tiers:
      1 = exact title (case-insensitive)
      2 = exact title without numbering prefix or exact normalized title
      3 = exact slug
      4 = title prefix (case-insensitive or normalized)
      5 = title substring (case-insensitive or normalized)
      6 = breadcrumb substring (case-insensitive or normalized)
    """
    q_raw = query.strip()
    q_cf = q_raw.casefold()
    q_norm = normalize_match(q_raw)
    q_slug = slugify(q_raw)

    if not q_raw:
        return 99, []

    buckets: dict[int, list[Heading]] = {t: [] for t in range(1, 7)}
    for h in headings:
        t_cf = h.title.casefold()
        t_stripped_cf = _strip_heading_number(h.title).casefold()
        t_norm = normalize_match(h.title)
        t_stripped_norm = normalize_match(_strip_heading_number(h.title))
        b_cf = h.breadcrumb.casefold()
        b_norm = normalize_match(h.breadcrumb)

        if t_cf == q_cf:
            buckets[1].append(h)
        elif t_stripped_cf == q_cf or (q_norm and (t_norm == q_norm or t_stripped_norm == q_norm)):
            buckets[2].append(h)
        elif q_slug and h.slug == q_slug:
            buckets[3].append(h)
        elif not exact:
            if t_cf.startswith(q_cf) or (q_norm and (t_norm.startswith(q_norm) or t_stripped_norm.startswith(q_norm))):
                buckets[4].append(h)
            elif q_cf in t_cf or (q_norm and q_norm in t_norm):
                buckets[5].append(h)
            elif q_cf in b_cf or (q_norm and q_norm in b_norm):
                buckets[6].append(h)

    max_tier = 3 if exact else 6
    for tier in range(1, max_tier + 1):
        if buckets[tier]:
            return tier, buckets[tier]
    return 99, []


def _format_tok(tokens: int) -> str:
    if tokens >= 1000:
        return f"~{tokens / 1000:.1f}k tok"
    return f"~{tokens} tok"


def _emit_json(payload: dict[str, Any]) -> None:
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))


def _emit_error(msg: str, *, as_json: bool, candidates: list[Any] | None = None) -> int:
    if as_json:
        payload: dict[str, Any] = {"ok": False, "error": msg}
        if candidates is not None:
            payload["candidates"] = candidates
        _emit_json(payload)
    else:
        print(f"Error: {msg}", file=sys.stderr)
        if candidates:
            for item in candidates:
                print(f"  - {item}", file=sys.stderr)
    return 1


def _find_match_span(text: str, q_cf: str, q_norm: str) -> tuple[int, int] | None:
    """Return `(start, end)` char indices of the first match in `text`, or None."""
    if q_cf:
        folded = text.casefold()
        if len(folded) == len(text):
            pos = folded.find(q_cf)
            if pos != -1:
                return pos, pos + len(q_cf)
    if q_norm:
        norm_chars: list[str] = []
        orig_indices: list[int] = []
        prev_space = True
        for i, ch in enumerate(text):
            replaced = "d" if ch in ("đ", "Đ") else ch
            for dch in unicodedata.normalize("NFKD", replaced):
                if unicodedata.combining(dch):
                    continue
                for fch in dch.casefold():
                    if fch.isalnum() or fch == "_":
                        norm_chars.append(fch)
                        orig_indices.append(i)
                        prev_space = False
                    elif not prev_space:
                        norm_chars.append(" ")
                        orig_indices.append(i)
                        prev_space = True
        while norm_chars and norm_chars[-1] == " ":
            norm_chars.pop()
            orig_indices.pop()
        pos = "".join(norm_chars).find(q_norm)
        if pos != -1:
            return orig_indices[pos], orig_indices[pos + len(q_norm) - 1] + 1
    return None


def _clip_snippet(
    line_text: str,
    q_cf: str,
    q_norm: str,
    max_chars: int = BODY_SNIPPET_MAX_CHARS,
) -> str:
    """Clip a line snippet to at most `max_chars`, centered on the first match."""
    text = line_text.strip()
    if len(text) <= max_chars:
        return text

    span = _find_match_span(text, q_cf, q_norm)
    if span is None:
        return text[: max(1, max_chars - 1)].rstrip() + "…"

    match_start, match_end = span
    match_len = max(1, match_end - match_start)
    if match_len >= max_chars:
        has_prefix = match_start > 0
        has_suffix = match_start + max_chars < len(text)
        body_cap = max(1, max_chars - int(has_prefix) - int(has_suffix))
        win_start = match_start
        win_end = min(len(text), win_start + body_cap)
        has_suffix = win_end < len(text)
        return ("…" if has_prefix else "") + text[win_start:win_end] + ("…" if has_suffix else "")

    center = (match_start + match_end) // 2
    win_start = max(0, center - max_chars // 2)
    win_end = min(len(text), win_start + max_chars)
    if win_end - win_start < max_chars:
        win_start = max(0, win_end - max_chars)

    for _ in range(2):
        need_prefix = win_start > 0
        need_suffix = win_end < len(text)
        excess = (win_end - win_start) + int(need_prefix) + int(need_suffix) - max_chars
        if excess <= 0:
            break
        if need_prefix and need_suffix:
            want_left = (excess + 1) // 2
        elif need_prefix:
            want_left = excess
        else:
            want_left = 0
        trim_left = min(want_left, max(0, match_start - win_start))
        if trim_left > 0:
            win_start += trim_left
            excess -= trim_left
        trim_right = min(excess, max(0, win_end - match_end))
        if excess > 0 and trim_right > 0:
            win_end -= trim_right
            excess -= trim_right
        if excess > 0 and win_start < match_start:
            win_start += min(excess, match_start - win_start)

    prefix = "…" if win_start > 0 else ""
    suffix = "…" if win_end < len(text) else ""
    return f"{prefix}{text[win_start:win_end].strip()}{suffix}"


def _enclosing_heading(headings: list[Heading], line_no: int) -> Heading | None:
    """Return the deepest heading enclosing 1-based `line_no`, or None."""
    best: Heading | None = None
    for h in headings:
        if h.start_line > line_no:
            break
        best = h
    return best


def _truncate_heading(title: str, max_chars: int = BODY_HEADING_MAX_CHARS) -> str:
    """Truncate a heading title to at most `max_chars` with `…`."""
    text = title.strip()
    if len(text) <= max_chars:
        return text
    return text[: max(1, max_chars - 1)].rstrip() + "…"


def cmd_toc(args: argparse.Namespace, root: Path, as_json: bool) -> int:
    path, cands, err = resolve_doc_path(root, args.file)
    if path is None:
        return _emit_error(err, as_json=as_json, candidates=cands or None)

    doc = parse_markdown_file(path, root)
    selected = doc.headings
    if args.max_depth is not None:
        selected = [h for h in selected if h.level <= args.max_depth]
    if args.filter:
        f_cf = args.filter.casefold()
        f_norm = normalize_match(args.filter)
        selected = [
            h
            for h in selected
            if f_cf in h.title.casefold()
            or f_cf in h.breadcrumb.casefold()
            or (f_norm and f_norm in normalize_match(h.breadcrumb))
        ]

    if as_json:
        _emit_json(
            {
                "ok": True,
                "file": doc.rel_path,
                "total_lines": doc.total_lines,
                "total_bytes": doc.total_bytes,
                "approx_tokens": doc.approx_tokens,
                "heading_count": len(doc.headings),
                "filtered_count": len(selected),
                "headings": [h.to_dict() for h in selected],
            }
        )
        return 0

    kb = doc.total_bytes / 1024.0
    print(
        f"{doc.rel_path} ({doc.total_lines} lines, {kb:.1f} KB, "
        f"{_format_tok(doc.approx_tokens)}, {len(selected)}/{len(doc.headings)} headings)"
    )
    for h in selected:
        indent = "  " * (h.level - 1)
        span = f"L{h.start_line}-L{h.end_line}"
        print(f"{indent}{span:<13} [H{h.level}] {h.title} ({h.line_count}L, {_format_tok(h.approx_tokens)})")
    return 0


def cmd_section(args: argparse.Namespace, root: Path, as_json: bool) -> int:
    path, cands, err = resolve_doc_path(root, args.file)
    if path is None:
        return _emit_error(err, as_json=as_json, candidates=cands or None)

    doc = parse_markdown_file(path, root)
    tier, matches = _match_headings(doc.headings, args.query, exact=args.exact)
    if not matches:
        return _emit_error(
            f"No heading matching '{args.query}' in {doc.rel_path}",
            as_json=as_json,
        )

    if args.index is not None:
        if args.index < 1 or args.index > len(matches):
            return _emit_error(
                f"--index {args.index} out of range (1..{len(matches)}) for '{args.query}' in {doc.rel_path}",
                as_json=as_json,
            )
        chosen = matches[args.index - 1]
    elif len(matches) == 1:
        chosen = matches[0]
    else:
        cand_dicts = [
            {
                "index": idx,
                "level": h.level,
                "breadcrumb": h.breadcrumb,
                "start_line": h.start_line,
                "end_line": h.end_line,
                "line_count": h.line_count,
            }
            for idx, h in enumerate(matches, start=1)
        ]
        if as_json:
            _emit_json(
                {
                    "ok": False,
                    "error": f"Ambiguous heading '{args.query}' ({len(matches)} matches at tier {tier}) in {doc.rel_path}; pass --index N or --exact.",
                    "file": doc.rel_path,
                    "query": args.query,
                    "candidates": cand_dicts,
                }
            )
        else:
            print(
                f"Error: Ambiguous heading '{args.query}' ({len(matches)} matches) in {doc.rel_path}. "
                f"Pass --index N or --exact:",
                file=sys.stderr,
            )
            for c in cand_dicts:
                print(
                    f"  [{c['index']}] L{c['start_line']}-L{c['end_line']}  [H{c['level']}] {c['breadcrumb']} ({c['line_count']}L)",
                    file=sys.stderr,
                )
        return 1

    start_line = chosen.start_line
    end_line = chosen.own_end_line if args.shallow else chosen.end_line
    total_section_lines = max(0, end_line - start_line + 1)

    max_lines = args.max_lines
    truncated = False
    shown_end = end_line
    if max_lines is not None and max_lines > 0 and total_section_lines > max_lines:
        truncated = True
        shown_end = start_line + max_lines - 1

    remaining_lines = max(0, end_line - shown_end)
    remaining_range = f"L{shown_end + 1}-L{end_line}" if truncated else None

    shown_lines = doc.lines[start_line - 1 : shown_end]

    if as_json:
        _emit_json(
            {
                "ok": True,
                "file": doc.rel_path,
                "query": args.query,
                "title": chosen.title,
                "breadcrumb": chosen.breadcrumb,
                "level": chosen.level,
                "start_line": start_line,
                "end_line": end_line,
                "shown_end_line": shown_end,
                "line_count": total_section_lines,
                "approx_tokens": chosen.approx_tokens,
                "truncated": truncated,
                "remaining_lines": remaining_lines,
                "remaining_range": remaining_range,
                "shallow": bool(args.shallow),
                "text": "\n".join(shown_lines),
            }
        )
        return 0

    mode_tag = " (shallow)" if args.shallow else ""
    print(
        f"# {doc.rel_path}:L{start_line}-L{end_line}{mode_tag}  "
        f"[H{chosen.level}] {chosen.breadcrumb} ({total_section_lines}L, {_format_tok(chosen.approx_tokens)})"
    )
    if args.line_numbers:
        for ln, text in enumerate(shown_lines, start=start_line):
            print(f"L{ln}: {text}")
    else:
        for text in shown_lines:
            print(text)
    if truncated:
        print(
            f"... truncated (showing L{start_line}-L{shown_end} of L{start_line}-L{end_line}; "
            f"{remaining_lines} more lines: {remaining_range}; "
            f"use --shallow, `toc` subheadings, or --max-lines 0)"
        )
    return 0


def cmd_search(args: argparse.Namespace, root: Path, as_json: bool) -> int:
    query = args.query.strip()
    if not query:
        return _emit_error("Search query cannot be empty.", as_json=as_json)

    scope = args.scope
    body_mode = bool(args.body) and not bool(args.headings_only)
    limit = args.limit
    q_cf = query.casefold()
    q_norm = normalize_match(query)

    files = collect_scope_files(root, scope)
    matches: list[dict[str, Any]] = []

    for _, path in files:
        doc = parse_markdown_file(path, root)
        for h in doc.headings:
            if (
                q_cf in h.title.casefold()
                or q_cf in h.breadcrumb.casefold()
                or (q_norm and q_norm in normalize_match(h.breadcrumb))
            ):
                matches.append(
                    {
                        "kind": "heading",
                        "file": doc.rel_path,
                        "level": h.level,
                        "title": h.title,
                        "breadcrumb": h.breadcrumb,
                        "start_line": h.start_line,
                        "end_line": h.end_line,
                        "line_count": h.line_count,
                        "approx_tokens": h.approx_tokens,
                    }
                )

        if body_mode:
            heading_lines = {h.start_line for h in doc.headings}
            for ln, line_text in enumerate(doc.lines, start=1):
                if ln in heading_lines:
                    continue
                if q_cf in line_text.casefold() or (q_norm and q_norm in normalize_match(line_text)):
                    enc = _enclosing_heading(doc.headings, ln)
                    snippet = _clip_snippet(line_text, q_cf, q_norm)
                    matches.append(
                        {
                            "kind": "body",
                            "file": doc.rel_path,
                            "line": ln,
                            "breadcrumb": enc.breadcrumb if enc else "(preamble)",
                            "start_line": enc.start_line if enc else 1,
                            "end_line": enc.end_line if enc else doc.total_lines,
                            "snippet": snippet,
                        }
                    )

    total = len(matches)
    truncated = limit is not None and limit > 0 and total > limit
    returned = matches[:limit] if (limit is not None and limit > 0) else matches

    if as_json:
        _emit_json(
            {
                "ok": True,
                "query": query,
                "scope": scope,
                "mode": "body" if body_mode else "headings",
                "files_scanned": len(files),
                "total": total,
                "returned": len(returned),
                "truncated": truncated,
                "matches": returned,
            }
        )
        return 0

    mode_label = "headings+body" if body_mode else "headings"
    print(f"Search '{query}' (scope={scope}, mode={mode_label}, {len(files)} docs, {total} hits):")
    for m in returned:
        if m["kind"] == "heading":
            print(
                f"  {m['file']}:L{m['start_line']}-L{m['end_line']}  "
                f"[H{m['level']}] {m['breadcrumb']} ({m['line_count']}L)"
            )
        else:
            leaf = m["breadcrumb"].rsplit(" > ", 1)[-1]
            print(
                f"  {m['file']}:L{m['line']}  "
                f"[in {_truncate_heading(leaf)} L{m['start_line']}-L{m['end_line']}]  {m['snippet']}"
            )
    if truncated:
        print(f"... showing first {len(returned)} of {total} hits (increase --limit to see more)")
    return 0


def cmd_stats(args: argparse.Namespace, root: Path, as_json: bool) -> int:
    scope = args.scope
    top_n = max(0, args.top)
    files = collect_scope_files(root, scope)

    doc_entries: list[dict[str, Any]] = []
    by_scope: dict[str, dict[str, int]] = {}
    total_bytes = 0
    total_lines = 0
    total_headings = 0

    for label, path in files:
        doc = parse_markdown_file(path, root)
        h_count = len(doc.headings)
        total_bytes += doc.total_bytes
        total_lines += doc.total_lines
        total_headings += h_count

        bucket = by_scope.setdefault(label, {"docs": 0, "bytes": 0, "lines": 0, "headings": 0})
        bucket["docs"] += 1
        bucket["bytes"] += doc.total_bytes
        bucket["lines"] += doc.total_lines
        bucket["headings"] += h_count

        doc_entries.append(
            {
                "file": doc.rel_path,
                "scope": label,
                "bytes": doc.total_bytes,
                "kb": round(doc.total_bytes / 1024.0, 1),
                "lines": doc.total_lines,
                "headings": h_count,
                "approx_tokens": doc.approx_tokens,
            }
        )

    doc_entries.sort(key=lambda d: (-d["bytes"], d["file"]))
    top_docs = doc_entries[:top_n] if top_n > 0 else []

    if as_json:
        _emit_json(
            {
                "ok": True,
                "scope": scope,
                "doc_count": len(doc_entries),
                "total_bytes": total_bytes,
                "total_kb": round(total_bytes / 1024.0, 1),
                "total_lines": total_lines,
                "total_headings": total_headings,
                "approx_tokens": total_bytes // 4,
                "by_scope": by_scope,
                "top_docs": top_docs,
            }
        )
        return 0

    total_kb = total_bytes / 1024.0
    print(
        f"Doc Index Stats (scope={scope}): {len(doc_entries)} docs, "
        f"{total_kb:.1f} KB, {total_lines} lines, {total_headings} headings, "
        f"{_format_tok(total_bytes // 4)}"
    )
    if len(by_scope) > 1:
        for sc in sorted(by_scope):
            b = by_scope[sc]
            print(
                f"  [{sc:<6}] {b['docs']:>4} docs  {b['bytes'] / 1024.0:>8.1f} KB  "
                f"{b['lines']:>7} lines  {b['headings']:>5} headings"
            )
    if top_docs:
        print(f"Top {len(top_docs)} largest docs:")
        for d in top_docs:
            print(
                f"  {d['kb']:>7.1f} KB  {d['lines']:>5}L  {d['headings']:>4}H  "
                f"{_format_tok(d['approx_tokens']):>9}  {d['file']}"
            )
    return 0


def build_parser() -> argparse.ArgumentParser:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--json", action="store_true", default=argparse.SUPPRESS, help="Emit machine-readable JSON")
    common.add_argument("--root", type=str, default=argparse.SUPPRESS, help="Override repository root directory")

    parser = argparse.ArgumentParser(
        prog="doc_index.py",
        description="Fast pure-stdlib Markdown heading & section indexer CLI.",
        parents=[common],
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_toc = sub.add_parser("toc", help="Print indented table of contents with line spans.", parents=[common])
    p_toc.add_argument("file", help="Markdown path or shorthand name under design/gdd, design/ux, docs.")
    p_toc.add_argument("--max-depth", type=int, default=None, help="Maximum heading depth (1-6).")
    p_toc.add_argument("--filter", type=str, default=None, help="Case-insensitive substring filter.")

    p_sec = sub.add_parser("section", help="Print the exact text of a matching section.", parents=[common])
    p_sec.add_argument("file", help="Markdown path or shorthand name.")
    p_sec.add_argument("query", help="Heading title, slug, or breadcrumb query.")
    p_sec.add_argument("--exact", action="store_true", help="Require exact title, normalized title, or slug match.")
    p_sec.add_argument("--shallow", action="store_true", help="Stop before the first child subheading.")
    p_sec.add_argument(
        "--max-lines",
        type=int,
        default=DEFAULT_SECTION_MAX_LINES,
        help=f"Truncate output after N lines (default: {DEFAULT_SECTION_MAX_LINES}; 0 = unlimited).",
    )
    p_sec.add_argument(
        "--line-numbers",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="Prefix lines with L<n>: (default: enabled).",
    )
    p_sec.add_argument("--index", type=int, default=None, help="1-based index to disambiguate multiple matches.")

    p_search = sub.add_parser("search", help="Search headings (or bodies with --body) across docs.", parents=[common])
    p_search.add_argument("query", help="Case-insensitive substring query.")
    p_search.add_argument("--scope", choices=SCOPES, default="all", help="Search scope (default: all).")
    p_search.add_argument("--headings-only", action="store_true", help="Search headings only (default behavior).")
    p_search.add_argument("--body", action="store_true", help="Also search section bodies with enclosing heading.")
    p_search.add_argument(
        "--limit",
        type=int,
        default=DEFAULT_SEARCH_LIMIT,
        help=f"Maximum results to return (default: {DEFAULT_SEARCH_LIMIT}; 0 = unlimited).",
    )

    p_stats = sub.add_parser("stats", help="Show doc counts, sizes, and top-N largest Markdown docs.", parents=[common])
    p_stats.add_argument("--scope", choices=SCOPES, default="all", help="Stats scope (default: all).")
    p_stats.add_argument("--top", type=int, default=15, help="Show top N largest docs (default: 15).")

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    as_json = bool(getattr(args, "json", False))
    root_arg = getattr(args, "root", None)
    root = Path(root_arg).resolve() if root_arg else Path(__file__).resolve().parents[2]

    if args.command == "toc":
        return cmd_toc(args, root, as_json)
    if args.command == "section":
        return cmd_section(args, root, as_json)
    if args.command == "search":
        return cmd_search(args, root, as_json)
    if args.command == "stats":
        return cmd_stats(args, root, as_json)
    return _emit_error(f"Unknown command: {args.command}", as_json=as_json)


if __name__ == "__main__":
    raise SystemExit(main())
