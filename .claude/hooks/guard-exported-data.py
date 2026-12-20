#!/usr/bin/env python3
"""Claude Code PreToolUse hook: guard exported assets/data/*.json files.

Delegates path normalization and manifest lookup to `guard_path()` in
`tools/qa/check_exported_data.py`:
  - status == "clean":     BLOCK (exit 2, message on stderr naming exporter & --check cmd)
  - status == "drifted":   ALLOW with warning (exit 0, PreToolUse additionalContext JSON)
  - status == "expensive": ALLOW with warning (exit 0, PreToolUse additionalContext JSON)
  - not in manifest:       ALLOW silently (exit 0)

Fails open on unreadable/empty stdin or missing manifest so unrelated edits are
never bricked.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_REL = Path("tools/qa/exported_data_manifest.json")


def _iter_ancestors(path: Path):
    yield path
    yield from path.parents


def _resolve_root(payload_cwd: str | None) -> Path:
    """Resolve the repository root holding tools/qa/exported_data_manifest.json."""
    candidates: list[Path] = []
    if payload_cwd:
        candidates.append(Path(payload_cwd))
    candidates.append(Path.cwd())
    env_dir = os.environ.get("CLAUDE_PROJECT_DIR")
    if env_dir:
        candidates.append(Path(env_dir))
    candidates.append(REPO_ROOT)

    for base in candidates:
        try:
            for cand in _iter_ancestors(base):
                if (cand / MANIFEST_REL).is_file():
                    return cand
        except OSError:
            continue
    return REPO_ROOT


def _load_canonical_guard(root: Path):
    """Import guard_path from tools/qa/check_exported_data.py."""
    for base in (root, REPO_ROOT):
        qa_dir = base / "tools" / "qa"
        if (qa_dir / "check_exported_data.py").is_file():
            qa_str = str(qa_dir)
            if qa_str not in sys.path:
                sys.path.insert(0, qa_str)
            try:
                import check_exported_data  # type: ignore[import-not-found]

                fn = getattr(check_exported_data, "guard_path", None)
                if callable(fn):
                    return fn
            except Exception:
                continue
    return None


def evaluate_payload(payload: dict[str, Any], root_override: Path | None = None) -> tuple[int, str, str]:
    """Evaluate a PreToolUse payload and return (exit_code, stdout_text, stderr_text)."""
    tool_input = payload.get("tool_input")
    if not isinstance(tool_input, dict):
        return 0, "", ""

    raw_path = tool_input.get("file_path") or tool_input.get("path") or ""
    if not isinstance(raw_path, str) or not raw_path.strip():
        return 0, "", ""

    payload_cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) else None
    root = root_override if root_override is not None else _resolve_root(payload_cwd)
    if not (root / MANIFEST_REL).is_file():
        return 0, "", ""
    cwd = Path(payload_cwd) if payload_cwd and payload_cwd.strip() else Path.cwd()

    guard_fn = _load_canonical_guard(root)
    if guard_fn is None:
        return 0, "", ""

    try:
        result = guard_fn(raw_path, root=root, cwd=cwd)
    except (OSError, ValueError):
        return 0, "", ""

    if not isinstance(result, dict):
        return 0, "", ""

    msg = str(result.get("message") or "").strip()
    if result.get("blocked"):
        return 2, "", (msg or f"BLOCKED: '{raw_path}' is a clean exported file.") + "\n"

    if result.get("status") in ("drifted", "expensive") and msg:
        out = json.dumps(
            {
                "systemMessage": msg,
                "hookSpecificOutput": {
                    "hookEventName": "PreToolUse",
                    "additionalContext": msg,
                },
            },
            ensure_ascii=False,
        )
        return 0, out + "\n", ""

    return 0, "", ""


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    raw = sys.stdin.read()
    if not raw or not raw.strip():
        return 0
    try:
        payload = json.loads(raw)
    except ValueError:
        return 0
    if not isinstance(payload, dict):
        return 0

    rc, stdout_text, stderr_text = evaluate_payload(payload)
    if stdout_text:
        sys.stdout.write(stdout_text)
    if stderr_text:
        sys.stderr.write(stderr_text)
    return rc


if __name__ == "__main__":
    sys.exit(main())
