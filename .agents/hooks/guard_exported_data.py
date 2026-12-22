#!/usr/bin/env python3
"""Antigravity PreToolUse hook: guard exported assets/data/*.json files.

Mirrors .claude/hooks/guard-exported-data.py for Antigravity sessions using the
canonical `guard_path()` classifier in `tools/qa/check_exported_data.py`:
  - status == "clean":     DENY (exit 0, {"decision": "deny", "reason": ...})
  - status == "drifted":   ALLOW with warning reason (exit 0, {"decision": "allow", "reason": ...})
  - status == "expensive": ALLOW with warning reason (exit 0, {"decision": "allow", "reason": ...})
  - not in manifest:       ALLOW (exit 0, {"decision": "allow"})

Reads the hook payload (JSON) on stdin, writes {"decision": ...} on stdout.
Fails open (allow) if stdin is unreadable or the manifest cannot be loaded.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
MANIFEST_REL = Path("tools/qa/exported_data_manifest.json")
GUARDED_TOOLS = frozenset({"edit_file", "write_file"})


def _iter_ancestors(path: Path):
    yield path
    yield from path.parents


def _resolve_root(payload: dict[str, Any]) -> Path:
    """Resolve the repository root holding tools/qa/exported_data_manifest.json."""
    raw_candidates: list[str] = []
    cwd_val = payload.get("cwd")
    if isinstance(cwd_val, str) and cwd_val.strip():
        raw_candidates.append(cwd_val.strip())
    ws_paths = payload.get("workspacePaths")
    if isinstance(ws_paths, list):
        for item in ws_paths:
            if isinstance(item, str) and item.strip():
                raw_candidates.append(item.strip())
    for env_key in ("ANTIGRAVITY_PROJECT_DIR", "CLAUDE_PROJECT_DIR"):
        env_val = os.environ.get(env_key)
        if env_val and env_val.strip():
            raw_candidates.append(env_val.strip())

    for raw in raw_candidates:
        try:
            for cand in _iter_ancestors(Path(raw)):
                if (cand / MANIFEST_REL).is_file():
                    return cand
        except OSError:
            continue

    for cand in _iter_ancestors(Path.cwd()):
        try:
            if (cand / MANIFEST_REL).is_file():
                return cand
        except OSError:
            continue

    return REPO_ROOT


def _resolve_cwd(payload: dict[str, Any], root: Path) -> Path:
    """Resolve the agent's working directory for relative path evaluation."""
    cwd_val = payload.get("cwd")
    if isinstance(cwd_val, str) and cwd_val.strip():
        return Path(cwd_val.strip())
    ws_paths = payload.get("workspacePaths")
    if isinstance(ws_paths, list):
        for item in ws_paths:
            if isinstance(item, str) and item.strip():
                return Path(item.strip())
    here = Path.cwd()
    # Antigravity invokes hooks with cwd = .agents/ (directory containing hooks.json).
    if here.name == ".agents" and here.parent.resolve() == root.resolve():
        return root
    return here


def _extract_raw_path(payload: dict[str, Any]) -> tuple[bool, str]:
    """Return (should_check, raw_path) from an Antigravity PreToolUse payload."""
    call = payload.get("toolCall")
    if isinstance(call, dict):
        tool_name = call.get("name")
        if isinstance(tool_name, str) and tool_name and tool_name not in GUARDED_TOOLS:
            return False, ""
        args = call.get("args")
        if isinstance(args, dict):
            for key in ("Path", "path", "file_path", "TargetFile"):
                val = args.get(key)
                if isinstance(val, str) and val.strip():
                    return True, val

    tool_input = payload.get("tool_input")
    if isinstance(tool_input, dict):
        for key in ("Path", "path", "file_path", "TargetFile"):
            val = tool_input.get(key)
            if isinstance(val, str) and val.strip():
                return True, val

    for key in ("Path", "path", "file_path"):
        val = payload.get(key)
        if isinstance(val, str) and val.strip():
            return True, val

    return True, ""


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


def evaluate_payload(payload: dict[str, Any], root_override: Path | None = None) -> dict[str, Any]:
    """Evaluate an Antigravity PreToolUse payload and return the decision object."""
    should_check, raw_path = _extract_raw_path(payload)
    if not should_check or not raw_path.strip():
        return {"decision": "allow"}

    root = root_override if root_override is not None else _resolve_root(payload)
    if not (root / MANIFEST_REL).is_file():
        return {"decision": "allow"}
    cwd = _resolve_cwd(payload, root)

    guard_fn = _load_canonical_guard(root)
    if guard_fn is None:
        return {"decision": "allow"}

    try:
        result = guard_fn(raw_path, root=root, cwd=cwd)
    except (OSError, ValueError):
        return {"decision": "allow"}

    if not isinstance(result, dict):
        return {"decision": "allow"}

    message = str(result.get("message") or "").strip()
    if result.get("blocked"):
        return {
            "decision": "deny",
            "reason": message or f"Blocked by .agents/hooks.json: '{raw_path}' is a clean exported file.",
        }
    if result.get("status") in ("drifted", "expensive") and message:
        return {"decision": "allow", "reason": message}
    return {"decision": "allow"}


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    try:
        raw = sys.stdin.read()
        payload = json.loads(raw) if raw and raw.strip() else {}
        out = evaluate_payload(payload) if isinstance(payload, dict) else {"decision": "allow"}
    except Exception:
        out = {"decision": "allow"}

    sys.stdout.write(json.dumps(out, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
