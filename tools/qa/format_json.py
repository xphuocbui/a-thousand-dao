#!/usr/bin/env python3
"""Deterministic compact-leaf JSON formatter for game data files.

Pretty-prints outer JSON structure with 2-space indentation while compacting
leaf dicts/arrays (containing only scalars, or shallow leaf collections whose
compact single-line JSON is <= ``--max-line`` characters, default 120) onto a
single line. Always enforces LF line endings, ``ensure_ascii=False``, trailing
newline, and strict semantic equality (``json.loads(before) == json.loads(after)``)
before writing any file to disk.

Usage:
  python -I tools/qa/format_json.py --write assets/data/dao.json assets/data/world_provinces.json
  python -I tools/qa/format_json.py --check assets/data/dao.json assets/data/world_provinces.json
  python -I tools/qa/format_json.py --check --max-line 120 --json <files...>

Exit codes:
  0  all files formatted / already canonically formatted
  1  one or more files need formatting (--check) or failed parsing / verification
  2  invalid CLI usage
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Callable, Optional, Sequence

DEFAULT_INDENT = 2
DEFAULT_MAX_LINE = 120


@dataclasses.dataclass
class FormatResult:
    """Outcome of checking or formatting one JSON file."""

    path: str
    ok: bool
    changed: bool
    before_bytes: int = 0
    after_bytes: int = 0
    before_lines: int = 0
    after_lines: int = 0
    error: str = ""


def _is_scalar(value: Any) -> bool:
    return value is None or isinstance(value, (bool, int, float, str))


def _is_leaf_collection(value: Any) -> bool:
    if isinstance(value, list):
        return all(_is_scalar(item) for item in value)
    if isinstance(value, dict):
        return all(_is_scalar(v) for v in value.values())
    return False


def _is_shallow_collection(value: Any) -> bool:
    if isinstance(value, list):
        return all(_is_scalar(item) or _is_leaf_collection(item) for item in value)
    if isinstance(value, dict):
        return all(_is_scalar(v) or _is_leaf_collection(v) for v in value.values())
    return False


def _dump_compact(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(", ", ": "), allow_nan=False)


def _format_value(value: Any, level: int, indent_unit: str, max_line: int) -> str:
    if _is_scalar(value):
        return json.dumps(value, ensure_ascii=False, allow_nan=False)

    if isinstance(value, list):
        if not value:
            return "[]"
        if _is_shallow_collection(value):
            compact = _dump_compact(value)
            if len(compact) <= max_line:
                return compact
        child_pad = indent_unit * (level + 1)
        close_pad = indent_unit * level
        items = [
            f"{child_pad}{_format_value(item, level + 1, indent_unit, max_line)}"
            for item in value
        ]
        return "[\n" + ",\n".join(items) + "\n" + close_pad + "]"

    if isinstance(value, dict):
        if not value:
            return "{}"
        if _is_shallow_collection(value):
            compact = _dump_compact(value)
            if len(compact) <= max_line:
                return compact
        child_pad = indent_unit * (level + 1)
        close_pad = indent_unit * level
        entries = []
        for k, v in value.items():
            key_json = json.dumps(str(k), ensure_ascii=False, allow_nan=False)
            val_json = _format_value(v, level + 1, indent_unit, max_line)
            entries.append(f"{child_pad}{key_json}: {val_json}")
        return "{\n" + ",\n".join(entries) + "\n" + close_pad + "}"

    raise TypeError(f"unsupported JSON value type: {type(value).__name__}")


def format_json_value(
    data: Any,
    indent: int = DEFAULT_INDENT,
    max_line: int = DEFAULT_MAX_LINE,
) -> str:
    """Format a parsed JSON value into deterministic compact-leaf LF text with trailing newline."""
    if indent < 0:
        raise ValueError(f"indent must be >= 0, got {indent}")
    if max_line < 1:
        raise ValueError(f"max_line must be >= 1, got {max_line}")
    indent_unit = " " * indent
    return _format_value(data, 0, indent_unit, max_line) + "\n"


def _strict_equal(left: Any, right: Any) -> bool:
    """Deep equality that also distinguishes bool from int (True != 1)."""
    if type(left) is not type(right):
        return False
    if isinstance(left, dict):
        if len(left) != len(right):
            return False
        for k, lv in left.items():
            if k not in right or not _strict_equal(lv, right[k]):
                return False
        return True
    if isinstance(left, list):
        if len(left) != len(right):
            return False
        return all(_strict_equal(a, b) for a, b in zip(left, right))
    return bool(left == right)


def verify_semantic_equality(before_text: str, after_text: str) -> tuple[bool, str]:
    """Verify ``json.loads(before) == json.loads(after)`` plus strict scalar type preservation."""
    try:
        before_obj = json.loads(before_text)
    except ValueError as exc:
        return False, f"before text is not valid JSON: {exc}"
    try:
        after_obj = json.loads(after_text)
    except ValueError as exc:
        return False, f"formatted output is not valid JSON: {exc}"
    if before_obj != after_obj or not _strict_equal(before_obj, after_obj):
        return False, "semantic equality check failed: json.loads(before) != json.loads(after)"
    return True, ""


def format_json_text(
    before_text: str,
    indent: int = DEFAULT_INDENT,
    max_line: int = DEFAULT_MAX_LINE,
) -> str:
    """Parse, format, and semantically verify a JSON string."""
    parsed = json.loads(before_text)
    after_text = format_json_value(parsed, indent=indent, max_line=max_line)
    ok, err = verify_semantic_equality(before_text, after_text)
    if not ok:
        raise ValueError(err)
    return after_text


def _atomic_write_bytes(path: Path, content: bytes) -> None:
    tmp_fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(tmp_fd, "wb") as fh:
            fh.write(content)
            fh.flush()
        last_exc: Optional[PermissionError] = None
        for attempt in range(6):
            try:
                os.replace(tmp_name, path)
                last_exc = None
                break
            except PermissionError as exc:
                last_exc = exc
                time.sleep(0.05 * (attempt + 1))
        if last_exc is not None:
            # Fallback when Windows indexer/AV transiently holds the directory replace lock:
            # semantic equality is already verified in-memory before writing.
            path.write_bytes(content)
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def process_file(
    path: Path,
    *,
    write: bool,
    indent: int = DEFAULT_INDENT,
    max_line: int = DEFAULT_MAX_LINE,
    formatter: Callable[[Any, int, int], str] = format_json_value,
) -> FormatResult:
    """Check or format a single JSON file, refusing to write if semantic equality fails."""
    path_str = path.as_posix()
    if not path.is_file():
        return FormatResult(path=path_str, ok=False, changed=False, error=f"file not found: {path_str}")

    try:
        before_raw = path.read_bytes()
        before_text = before_raw.decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        return FormatResult(path=path_str, ok=False, changed=False, error=f"read error: {exc}")

    before_lines = len(before_text.splitlines())
    try:
        before_obj = json.loads(before_text)
    except ValueError as exc:
        return FormatResult(
            path=path_str,
            ok=False,
            changed=False,
            before_bytes=len(before_raw),
            before_lines=before_lines,
            error=f"invalid JSON: {exc}",
        )

    try:
        after_text = formatter(before_obj, indent, max_line)
    except (TypeError, ValueError) as exc:
        return FormatResult(
            path=path_str,
            ok=False,
            changed=False,
            before_bytes=len(before_raw),
            before_lines=before_lines,
            error=f"format error: {exc}",
        )

    if "\r" in after_text or not after_text.endswith("\n"):
        return FormatResult(
            path=path_str,
            ok=False,
            changed=False,
            before_bytes=len(before_raw),
            before_lines=before_lines,
            error="formatter produced non-LF line endings or missing trailing newline",
        )

    sem_ok, sem_err = verify_semantic_equality(before_text, after_text)
    if not sem_ok:
        return FormatResult(
            path=path_str,
            ok=False,
            changed=False,
            before_bytes=len(before_raw),
            before_lines=before_lines,
            error=f"REFUSED TO WRITE: {sem_err}",
        )

    after_raw = after_text.encode("utf-8")
    after_lines = len(after_text.splitlines())
    changed = before_raw != after_raw

    if write:
        if changed:
            try:
                _atomic_write_bytes(path, after_raw)
            except OSError as exc:
                return FormatResult(
                    path=path_str,
                    ok=False,
                    changed=False,
                    before_bytes=len(before_raw),
                    after_bytes=len(after_raw),
                    before_lines=before_lines,
                    after_lines=after_lines,
                    error=f"write error: {exc}",
                )
        return FormatResult(
            path=path_str,
            ok=True,
            changed=changed,
            before_bytes=len(before_raw),
            after_bytes=len(after_raw),
            before_lines=before_lines,
            after_lines=after_lines,
        )

    # --check mode
    return FormatResult(
        path=path_str,
        ok=not changed,
        changed=changed,
        before_bytes=len(before_raw),
        after_bytes=len(after_raw),
        before_lines=before_lines,
        after_lines=after_lines,
        error="" if not changed else "needs formatting (run with --write)",
    )


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entry point for compact-leaf JSON formatting and checking."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument("--write", action="store_true", help="Format files in-place after semantic verification")
    mode_group.add_argument("--check", action="store_true", help="Verify files are already canonically formatted (default)")
    parser.add_argument(
        "--max-line",
        type=int,
        default=DEFAULT_MAX_LINE,
        help=f"Maximum compact leaf/shallow JSON length to place on one line (default: {DEFAULT_MAX_LINE})",
    )
    parser.add_argument(
        "--indent",
        type=int,
        default=DEFAULT_INDENT,
        help=f"Indentation spaces per nesting level (default: {DEFAULT_INDENT})",
    )
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")
    parser.add_argument("files", nargs="+", help="One or more JSON files to check or format")
    args = parser.parse_args(list(argv) if argv is not None else None)

    if args.max_line < 1:
        print(f"ERROR: --max-line must be >= 1, got {args.max_line}", file=sys.stderr)
        return 2
    if args.indent < 0:
        print(f"ERROR: --indent must be >= 0, got {args.indent}", file=sys.stderr)
        return 2

    write_mode = bool(args.write)
    results = [
        process_file(Path(raw), write=write_mode, indent=args.indent, max_line=args.max_line)
        for raw in args.files
    ]
    all_ok = all(r.ok for r in results)

    if args.json:
        print(
            json.dumps(
                {
                    "ok": all_ok,
                    "mode": "write" if write_mode else "check",
                    "max_line": args.max_line,
                    "indent": args.indent,
                    "results": [dataclasses.asdict(r) for r in results],
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 0 if all_ok else 1

    for r in results:
        if not r.ok:
            print(f"FAIL  {r.path}  ({r.error})", file=sys.stderr)
        elif write_mode and r.changed:
            print(
                f"FORMATTED  {r.path}  "
                f"lines {r.before_lines:,} -> {r.after_lines:,}, "
                f"bytes {r.before_bytes:,} -> {r.after_bytes:,}"
            )
        else:
            tag = "UNCHANGED" if write_mode else "OK"
            print(f"{tag}  {r.path}  ({r.after_lines:,} lines, {r.after_bytes:,} bytes)")

    return 0 if all_ok else 1


if __name__ == "__main__":
    sys.exit(main())
