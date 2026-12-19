#!/usr/bin/env python3
"""Claude Code PreToolUse hook: guard exported assets/data/*.json files.

Checks the target file path of Edit / Write / MultiEdit calls against
`tools/qa/exported_data_manifest.json`:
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
import posixpath
import sys
from pathlib import Path
from typing import Any

MANIFEST_REL = Path("tools/qa/exported_data_manifest.json")


def _resolve_root(payload_cwd: str | None) -> Path:
    """Resolve the repository root holding tools/qa/exported_data_manifest.json."""
    candidates: list[Path] = []
    if payload_cwd:
        candidates.append(Path(payload_cwd))
    candidates.append(Path.cwd())
    env_dir = os.environ.get("CLAUDE_PROJECT_DIR")
    if env_dir:
        candidates.append(Path(env_dir))
    candidates.append(Path(__file__).resolve().parents[2])

    for cand in candidates:
        try:
            if (cand / MANIFEST_REL).is_file():
                return cand
        except OSError:
            continue
    return Path(__file__).resolve().parents[2]


def _normalize_repo_path(raw_path: str, root: Path) -> str:
    """Normalize an absolute or repo-relative path to clean POSIX relative form."""
    text = raw_path.strip().replace("\\", "/")
    if not text:
        return ""
    # Strip Windows drive-letter / root prefix cleanly (case-insensitive on Windows).
    try:
        p = Path(raw_path.strip())
        if p.is_absolute():
            root_resolved = root.resolve()
            try:
                rel = p.resolve().relative_to(root_resolved)
                text = rel.as_posix()
            except ValueError:
                # Fallback string prefix match (handles symlinks / mixed case / /c/... forms).
                root_posix = root_resolved.as_posix().rstrip("/")
                raw_norm = posixpath.normpath(text)
                if raw_norm.lower().startswith(root_posix.lower() + "/"):
                    text = raw_norm[len(root_posix) + 1 :]
                else:
                    text = raw_norm
    except OSError:
        pass

    norm = posixpath.normpath(text)
    while norm.startswith("./"):
        norm = norm[2:]
    return norm


def _emit_warn(message: str) -> None:
    """Emit a Claude Code PreToolUse warning visible to both Claude and the user."""
    out = {
        "systemMessage": message,
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "additionalContext": message,
        },
    }
    sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")


def evaluate_payload(payload: dict[str, Any], root_override: Path | None = None) -> tuple[int, str, str]:
    """Evaluate a PreToolUse payload and return (exit_code, stdout_text, stderr_text)."""
    tool_input = payload.get("tool_input")
    if not isinstance(tool_input, dict):
        return 0, "", ""

    raw_path = tool_input.get("file_path") or tool_input.get("path") or ""
    if not isinstance(raw_path, str) or not raw_path.strip():
        return 0, "", ""

    # Fast exit for files outside the manifest's directory when no custom manifest override is in play.
    root = root_override if root_override is not None else _resolve_root(
        payload.get("cwd") if isinstance(payload.get("cwd"), str) else None
    )
    manifest_path = root / MANIFEST_REL
    if not manifest_path.is_file():
        return 0, "", ""

    norm = _normalize_repo_path(raw_path, root)
    if not norm:
        return 0, "", ""

    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        entries = manifest.get("entries")
        if not isinstance(entries, list):
            return 0, "", ""
    except (OSError, ValueError):
        return 0, "", ""

    entry: dict[str, Any] | None = None
    norm_cmp = norm.lower() if os.name == "nt" else norm
    for item in entries:
        if not isinstance(item, dict):
            continue
        epath = item.get("path")
        if not isinstance(epath, str):
            continue
        epath_norm = posixpath.normpath(epath.replace("\\", "/")).lstrip("./")
        epath_cmp = epath_norm.lower() if os.name == "nt" else epath_norm
        if norm_cmp == epath_cmp:
            entry = item
            norm = epath_norm
            break

    if entry is None:
        return 0, "", ""

    status = str(entry.get("status") or "")
    exporter = str(entry.get("exporter") or "")
    check_cmd_list = entry.get("check_cmd") or []
    check_cmd = " ".join(str(x) for x in check_cmd_list) if isinstance(check_cmd_list, list) else ""

    if status == "clean":
        msg = (
            f"BLOCKED: '{norm}' is a clean exported file owned by '{exporter}'. "
            f"Do NOT hand-edit it; edit its upstream source and re-run '{exporter}'."
            + (f" Verify with: {check_cmd}" if check_cmd else "")
        )
        return 2, "", msg + "\n"

    if status == "drifted":
        reason = str(entry.get("drift_reason") or "live data has diverged from its exporter")
        msg = (
            f"WARNING: '{norm}' is a drifted exported file (stale exporter: '{exporter}'). "
            f"Live edits are allowed here, but NEVER blindly re-run '{exporter}': {reason} "
            "Run `python -I tools/qa/check_exported_data.py --check` after editing."
        )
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

    if status == "expensive":
        notes = str(entry.get("notes") or "precomputed by an expensive exporter")
        msg = (
            f"WARNING: '{norm}' is an expensive precomputed file owned by '{exporter}'. "
            f"Do not hand-edit precomputed/measured fields. {notes}"
        )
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
