#!/usr/bin/env python3
"""Dual guard for exported assets/data/*.json files (Item 6a).

Reads `tools/qa/exported_data_manifest.json` and enforces two protections:
  1. Clean exported files (`status == "clean"`): runs each exporter's read-only
     `--check` command in parallel and validates any recorded guards, catching
     unexported hand-edits before they drift from their generator.
  2. Drifted, retired-exporter SSOT, & expensive files
     (`status` in `{"drifted", "ssot_retired_exporter", "expensive"}`):
     validates JSON syntax and declarative non-regression guards (minimum item,
     node, quote, or set counts and tuned constants) so accidental corruption or
     blindly re-running a stale/retired exporter fails loudly instead of silently
     deleting live content.

Also exposes `--guard-path <path>` (alias `--is-exported <path>`) for PreToolUse
edit hooks: exits 1 when `<path>` is a `"clean"` exported file (naming its
owning exporter), exits 0 with a non-alarming info note for `"ssot_retired_exporter"`
canonical SSOT files, exits 0 with a warning for `"drifted"` / `"expensive"`
files (and exits 0 cleanly for non-exported paths).

Usage:
  python -I tools/qa/check_exported_data.py [--check] [--verbose] [--json]
  python -I tools/qa/check_exported_data.py --guard-path <path> [--json]
  python -I tools/qa/check_exported_data.py --is-exported <path> [--json]
  python -I tools/qa/check_exported_data.py --list [--json]

Exit codes:
  0  all checks passed, or --guard-path allows editing (non-exported / drifted / expensive)
  1  a check failed, or --guard-path blocked a clean exported file
  2  bad CLI usage or unreadable/invalid manifest
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import json
import os
import posixpath
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Optional, Sequence

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ROOT = ROOT
MANIFEST_REL = Path("tools/qa/exported_data_manifest.json")
VALID_STATUSES = ("clean", "drifted", "ssot_retired_exporter", "expensive")
MAX_WORKERS = 4
TAIL_LINES = 12
DEFAULT_SUBPROCESS_TIMEOUT = 60
_MSYS_DRIVE_RE = re.compile(r"^/([A-Za-z])(?:/(.*))?$")
_WIN_DRIVE_RE = re.compile(r"^[A-Za-z]:[/\\]")


@dataclasses.dataclass
class EntryResult:
    """Result of checking one manifest entry."""

    path: str
    status: str
    exporter: str
    ok: bool
    seconds: float
    errors: list[str]
    guards_checked: int = 0
    exporter_ran: bool = False
    exporter_output: str = ""


def load_manifest(manifest_path: Path) -> dict[str, Any]:
    """Load and validate the exported-data manifest JSON."""
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not isinstance(data.get("entries"), list):
        raise ValueError("manifest must be a JSON object with an 'entries' list")
    seen: set[str] = set()
    for idx, entry in enumerate(data["entries"]):
        if not isinstance(entry, dict):
            raise ValueError(f"manifest entries[{idx}] must be an object")
        rel = entry.get("path")
        status = entry.get("status")
        exporter = entry.get("exporter")
        if not isinstance(rel, str) or not rel.strip():
            raise ValueError(f"manifest entries[{idx}] missing non-empty 'path'")
        if status not in VALID_STATUSES:
            raise ValueError(f"manifest entry {rel!r} has invalid status {status!r}")
        if not isinstance(exporter, str) or not exporter.strip():
            raise ValueError(f"manifest entry {rel!r} missing non-empty 'exporter'")
        norm = normalize_repo_path(rel, None)
        if norm in seen:
            raise ValueError(f"duplicate manifest path {norm!r}")
        seen.add(norm)
        if status == "clean" and not entry.get("check_cmd"):
            raise ValueError(f"clean manifest entry {rel!r} must define 'check_cmd'")
    return data


def _relativize_to_root(p_resolved: Path, root_resolved: Path) -> Optional[str]:
    """Return POSIX path of p_resolved relative to root_resolved, or None if outside root."""
    try:
        rel = p_resolved.relative_to(root_resolved).as_posix()
        return "" if rel == "." else rel
    except ValueError:
        if os.name == "nt":
            root_s = str(root_resolved).rstrip("\\/")
            p_s = str(p_resolved)
            root_nc = os.path.normcase(root_s)
            p_nc = os.path.normcase(p_s)
            if p_nc == root_nc:
                return ""
            prefix = root_nc + os.sep
            if p_nc.startswith(prefix):
                return p_s[len(root_s) + 1 :].replace("\\", "/")
        return None


def normalize_repo_path(
    raw_path: str | Path,
    root: Optional[Path] = ROOT,
    cwd: Optional[Path] = None,
) -> str:
    """Normalize a repo-relative, `res://`, MSYS `/c/...`, Windows, `..`, or absolute path to POSIX repo-relative form."""
    cleaned = str(raw_path).strip().strip('"').strip("'")
    if not cleaned:
        return ""

    is_res = False
    if cleaned.startswith("res://"):
        cleaned = cleaned[len("res://") :]
        is_res = True

    if not is_res and (
        os.name == "nt" or (root is not None and bool(_WIN_DRIVE_RE.match(str(root))))
    ):
        msys_match = _MSYS_DRIVE_RE.match(cleaned)
        if msys_match:
            rest = msys_match.group(2) or ""
            cleaned = f"{msys_match.group(1).upper()}:/{rest}"

    if root is not None:
        root_resolved = Path(root).resolve()
        if is_res:
            p_resolved = (root_resolved / cleaned).resolve()
            rel = _relativize_to_root(p_resolved, root_resolved)
            if rel is not None:
                return rel
            return p_resolved.as_posix()

        p = Path(cleaned)
        if p.is_absolute() or bool(_WIN_DRIVE_RE.match(cleaned)):
            p_resolved = p.resolve()
            rel = _relativize_to_root(p_resolved, root_resolved)
            if rel is not None:
                return rel
            return p_resolved.as_posix()

        if cwd is not None:
            base = Path(cwd).resolve()
        else:
            proc_cwd = Path.cwd().resolve()
            if _relativize_to_root(proc_cwd, root_resolved) is not None:
                if proc_cwd == root_resolved:
                    base = root_resolved
                else:
                    cand_cwd = (proc_cwd / cleaned).resolve()
                    if cleaned.replace("\\", "/").startswith("..") or cand_cwd.exists():
                        base = proc_cwd
                    elif (root_resolved / cleaned).resolve().exists():
                        base = root_resolved
                    else:
                        base = proc_cwd
            else:
                base = root_resolved

        p_resolved = (base / cleaned).resolve()
        rel = _relativize_to_root(p_resolved, root_resolved)
        if rel is not None:
            return rel
        return p_resolved.as_posix()

    posix = cleaned.replace("\\", "/")
    while posix.startswith("./"):
        posix = posix[2:]
    norm = posixpath.normpath(posix)
    return "" if norm == "." else norm


def _format_path(segments: list[Any]) -> str:
    return ".".join(str(s) for s in segments)


def _resolve_path(doc: Any, segments: list[Any]) -> tuple[bool, Any, str]:
    """Traverse a JSON document along a list of dict keys / list indices."""
    cur = doc
    for idx, seg in enumerate(segments):
        if isinstance(cur, dict):
            key = str(seg)
            if key not in cur:
                return False, None, f"missing key '{key}' at '{_format_path(segments[: idx + 1])}'"
            cur = cur[key]
        elif isinstance(cur, list):
            if not isinstance(seg, int) or isinstance(seg, bool):
                return False, None, f"non-integer list index {seg!r} at '{_format_path(segments[: idx + 1])}'"
            if seg < 0 or seg >= len(cur):
                return False, None, f"index {seg} out of range (len {len(cur)}) at '{_format_path(segments[: idx + 1])}'"
            cur = cur[seg]
        else:
            return False, None, f"cannot descend into {type(cur).__name__} at '{_format_path(segments[: idx + 1])}'"
    return True, cur, ""


def evaluate_guard(doc: Any, guard: dict[str, Any]) -> tuple[bool, str]:
    """Evaluate a single declarative non-regression guard against a parsed JSON document."""
    kind = str(guard.get("kind", ""))
    segments = guard.get("path")
    if not isinstance(segments, list) or not segments:
        return False, f"invalid guard path {segments!r}"
    label = str(guard.get("label") or _format_path(segments))
    found, val, err = _resolve_path(doc, segments)
    if not found:
        return False, f"{label}: {err}"

    if kind == "min_len":
        minimum = guard.get("min")
        if not isinstance(val, (list, dict)):
            return False, f"{label}: expected list/dict at '{_format_path(segments)}', got {type(val).__name__}"
        if len(val) < minimum:
            return False, f"{label}: count {len(val)} < floor {minimum} (possible destructive re-export or truncation)"
        return True, f"{label}: {len(val)} >= {minimum}"

    if kind == "min_count_where":
        field = str(guard.get("field", ""))
        minimum = guard.get("min")
        if isinstance(val, dict):
            items = list(val.values())
        elif isinstance(val, list):
            items = val
        else:
            return False, f"{label}: expected list/dict at '{_format_path(segments)}', got {type(val).__name__}"
        count = 0
        for item in items:
            if not isinstance(item, dict):
                continue
            fv = item.get(field)
            if isinstance(fv, str):
                if fv.strip():
                    count += 1
            elif fv:
                count += 1
        if count < minimum:
            return False, (
                f"{label}: {count} entries with non-empty '{field}' < floor {minimum} "
                "(possible destructive re-export)"
            )
        return True, f"{label}: {count} >= {minimum}"

    if kind == "equals":
        expected = guard.get("expected")
        if isinstance(val, bool) != isinstance(expected, bool) or val != expected:
            return False, f"{label}: expected {expected!r} at '{_format_path(segments)}', got {val!r}"
        return True, f"{label}: {val!r} == {expected!r}"

    if kind == "exists":
        if val is None or (isinstance(val, (str, list, dict)) and len(val) == 0):
            return False, f"{label}: value at '{_format_path(segments)}' is empty/null"
        return True, f"{label}: present"

    if kind == "min_value":
        minimum = guard.get("min")
        if not isinstance(val, (int, float)) or isinstance(val, bool):
            return False, f"{label}: expected number at '{_format_path(segments)}', got {type(val).__name__}"
        if val < minimum:
            return False, f"{label}: value {val} < floor {minimum}"
        return True, f"{label}: {val} >= {minimum}"

    if kind == "min_total_str_len":
        field = str(guard.get("field", ""))
        minimum = guard.get("min")
        if isinstance(val, dict):
            items = list(val.values())
        elif isinstance(val, list):
            items = val
        else:
            return False, f"{label}: expected list/dict at '{_format_path(segments)}', got {type(val).__name__}"
        total = 0
        for item in items:
            if not isinstance(item, dict):
                continue
            fv = item.get(field)
            if isinstance(fv, str):
                total += len(fv.strip())
        if total < minimum:
            return False, (
                f"{label}: total '{field}' length {total} < floor {minimum} "
                "(possible destructive re-export reverting live prose)"
            )
        return True, f"{label}: {total} >= {minimum}"

    if kind == "contains":
        needle = guard.get("substring")
        if not isinstance(needle, str) or not needle:
            return False, f"{label}: invalid 'substring' {needle!r}"
        if not isinstance(val, str):
            return False, f"{label}: expected string at '{_format_path(segments)}', got {type(val).__name__}"
        if needle not in val:
            return False, (
                f"{label}: expected substring {needle!r} at '{_format_path(segments)}' "
                "(possible destructive re-export reverting live content)"
            )
        return True, f"{label}: contains {needle!r}"

    return False, f"{label}: unknown guard kind {kind!r}"


def _build_command(raw_cmd: list[str]) -> list[str]:
    if not raw_cmd:
        return []
    if raw_cmd[0] in ("python", "python3"):
        return [sys.executable, *raw_cmd[1:]]
    return list(raw_cmd)


def check_entry(
    entry: dict[str, Any],
    root: Path,
    timeout: float = DEFAULT_SUBPROCESS_TIMEOUT,
) -> EntryResult:
    """Validate one manifest entry (JSON validity, guards, and exporter --check if clean)."""
    started = time.monotonic()
    rel = normalize_repo_path(entry["path"], None)
    status = entry["status"]
    exporter = entry["exporter"]
    errors: list[str] = []
    guards_checked = 0
    exporter_ran = False
    exporter_output = ""

    file_path = root / rel
    doc: Any = None
    if not file_path.is_file():
        errors.append(f"missing file: {rel}")
    else:
        try:
            doc = json.loads(file_path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            errors.append(f"invalid JSON in {rel}: {exc}")

    if doc is not None:
        for guard in entry.get("guards") or []:
            guards_checked += 1
            ok, msg = evaluate_guard(doc, guard)
            if not ok:
                errors.append(msg)

    if status == "clean" and not errors:
        cmd = _build_command(entry.get("check_cmd") or [])
        exporter_ran = True
        env = {**os.environ, "FC_NO_AUTOBUILD": "1"}
        try:
            done = subprocess.run(
                cmd,
                cwd=root,
                env=env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=timeout,
            )
            exporter_output = done.stdout.decode("utf-8", "replace").replace("\r\n", "\n").strip()
            if done.returncode != 0:
                tail = " | ".join(exporter_output.splitlines()[-3:])[:240]
                errors.append(
                    f"exporter --check failed (exit {done.returncode}): run `{' '.join(entry['check_cmd'])}`"
                    + (f" [{tail}]" if tail else "")
                )
        except subprocess.TimeoutExpired as exc:
            raw_out = exc.stdout or b""
            if isinstance(raw_out, bytes):
                exporter_output = raw_out.decode("utf-8", "replace").replace("\r\n", "\n").strip()
            else:
                exporter_output = str(raw_out).replace("\r\n", "\n").strip()
            errors.append(
                f"exporter --check timed out after {timeout}s: run `{' '.join(entry['check_cmd'])}`"
            )
        except OSError as exc:
            errors.append(f"failed to run exporter check {' '.join(cmd)}: {exc}")

    return EntryResult(
        path=rel,
        status=status,
        exporter=exporter,
        ok=not errors,
        seconds=time.monotonic() - started,
        errors=errors,
        guards_checked=guards_checked,
        exporter_ran=exporter_ran,
        exporter_output=exporter_output,
    )


def run_all_checks(manifest: dict[str, Any], root: Path) -> list[EntryResult]:
    """Run all manifest checks (clean exporter checks in parallel, drifted/expensive inline)."""
    entries: list[dict[str, Any]] = manifest["entries"]
    clean_entries = [(i, e) for i, e in enumerate(entries) if e["status"] == "clean"]
    other_entries = [(i, e) for i, e in enumerate(entries) if e["status"] != "clean"]

    indexed_results: dict[int, EntryResult] = {}
    if clean_entries:
        workers = min(MAX_WORKERS, len(clean_entries))
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            futures = {pool.submit(check_entry, e, root): idx for idx, e in clean_entries}
            for fut in concurrent.futures.as_completed(futures):
                indexed_results[futures[fut]] = fut.result()

    for idx, entry in other_entries:
        indexed_results[idx] = check_entry(entry, root)

    return [indexed_results[i] for i in range(len(entries))]


def _lookup_manifest_entry(
    manifest: dict[str, Any], norm: str
) -> tuple[str, Optional[dict[str, Any]]]:
    """Look up a normalized repo-relative path in the manifest (case-insensitive on Windows)."""
    if os.name == "nt":
        by_path = {
            normalize_repo_path(e["path"], None).casefold(): (
                normalize_repo_path(e["path"], None),
                e,
            )
            for e in manifest["entries"]
        }
        hit = by_path.get(norm.casefold())
        return hit if hit is not None else (norm, None)
    by_path = {normalize_repo_path(e["path"], None): e for e in manifest["entries"]}
    entry = by_path.get(norm)
    return (norm, entry)


def _classify_manifest_path(
    manifest: dict[str, Any],
    raw_path: str,
    root: Path = ROOT,
    cwd: Optional[Path] = None,
) -> dict[str, Any]:
    """Classify a candidate path against a loaded manifest."""
    norm = normalize_repo_path(raw_path, root=root, cwd=cwd)
    canonical_path, entry = _lookup_manifest_entry(manifest, norm)
    if entry is None:
        return {
            "path": canonical_path,
            "known": False,
            "status": None,
            "blocked": False,
            "message": "",
            "entry": None,
        }

    status = entry["status"]
    exporter = entry["exporter"]
    check_cmd = " ".join(entry.get("check_cmd") or [])

    if status == "clean":
        msg = (
            f"BLOCKED: '{canonical_path}' is a clean exported file owned by '{exporter}'. "
            f"Do NOT hand-edit it; edit its upstream source and re-run '{exporter}'"
            + (f" (verify with: {check_cmd})." if check_cmd else ".")
        )
        return {
            "path": canonical_path,
            "known": True,
            "status": status,
            "blocked": True,
            "message": msg,
            "entry": entry,
        }

    if status == "drifted":
        reason = entry.get("drift_reason") or "live data has diverged from its exporter"
        msg = (
            f"WARNING: '{canonical_path}' is a drifted exported file (stale exporter: '{exporter}'). "
            f"Live edits are allowed here, but NEVER blindly re-run '{exporter}': {reason} "
            "Run `python -I tools/qa/check_exported_data.py --check` after editing."
        )
        return {
            "path": canonical_path,
            "known": True,
            "status": status,
            "blocked": False,
            "message": msg,
            "entry": entry,
        }

    if status == "ssot_retired_exporter":
        msg = (
            f"INFO: '{canonical_path}' is canonical SSOT JSON (legacy exporter retired); "
            f"safe to edit directly — do not run legacy exporter ('{exporter}'). "
            "Run `python -I tools/qa/check_exported_data.py --check` after editing."
        )
        return {
            "path": canonical_path,
            "known": True,
            "status": status,
            "blocked": False,
            "message": msg,
            "entry": entry,
        }

    # status == "expensive"
    notes = entry.get("notes") or "precomputed by an expensive exporter"
    msg = (
        f"WARNING: '{canonical_path}' is an expensive precomputed file owned by '{exporter}'. "
        f"Do not hand-edit precomputed/measured fields. {notes}"
    )
    return {
        "path": canonical_path,
        "known": True,
        "status": status,
        "blocked": False,
        "message": msg,
        "entry": entry,
    }


def guard_path(
    raw_path: str,
    root: Path = ROOT,
    manifest_path: Optional[Path] = None,
    cwd: Optional[Path] = None,
) -> dict[str, Any]:
    """Return {"path": str, "known": bool, "status": str | None, "blocked": bool, "message": str, "entry": dict | None}."""
    root_path = Path(root)
    mpath = Path(manifest_path) if manifest_path is not None else (root_path / MANIFEST_REL)
    manifest = load_manifest(mpath)
    return _classify_manifest_path(manifest, raw_path, root=root_path, cwd=cwd)


def refuse_if_drifted(
    out_path: str | Path,
    argv: Optional[Sequence[str]] = None,
    root: Path = ROOT,
) -> None:
    """Exit 1 with a clear message if out_path is 'drifted' or 'ssot_retired_exporter' without '--force' / '--legacy-force'."""
    args = list(sys.argv[1:] if argv is None else argv)
    if any(flag in args for flag in ("--force", "--legacy-force", "--check", "--dry-run")):
        return
    manifest_path = Path(root) / MANIFEST_REL
    if not manifest_path.is_file():
        return
    info = guard_path(str(out_path), root=Path(root), manifest_path=manifest_path)
    status = info["status"]
    if status == "ssot_retired_exporter":
        entry = info["entry"] or {}
        exporter = entry.get("exporter") or "this exporter"
        reason = entry.get("retired_reason") or entry.get("drift_reason") or "live JSON is canonical SSOT"
        print(
            f"RETIRED EXPORTER: '{info['path']}' is marked 'ssot_retired_exporter' in {MANIFEST_REL.as_posix()} "
            f"(legacy exporter '{exporter}' is permanently retired; do not overwrite canonical SSOT). "
            f"{reason} "
            "Pass --legacy-force (or --force) to overwrite intentionally, or --check / --dry-run to validate without writing.",
            file=sys.stderr,
        )
        raise SystemExit(1)
    if status == "drifted":
        entry = info["entry"] or {}
        reason = entry.get("drift_reason") or "live data has diverged from this exporter"
        print(
            f"REFUSED: '{info['path']}' is marked 'drifted' in {MANIFEST_REL.as_posix()}. "
            f"{reason} "
            "Pass --force (or --legacy-force) to overwrite intentionally, or --check / --dry-run to validate without writing.",
            file=sys.stderr,
        )
        raise SystemExit(1)


def lookup_guard_path(
    manifest: dict[str, Any],
    raw_path: str,
    root: Path,
    cwd: Optional[Path] = None,
) -> tuple[int, dict[str, Any], str]:
    """Classify a candidate edit path for PreToolUse hooks.

    Returns (exit_code, json_payload, human_message).
    """
    info = _classify_manifest_path(manifest, raw_path, root=root, cwd=cwd)
    if not info["known"]:
        payload = {
            "path": info["path"],
            "known": False,
            "exported": False,
            "status": "not_exported",
            "blocked": False,
            "message": "",
        }
        return 0, payload, ""

    entry = info["entry"]
    assert entry is not None
    status = info["status"]
    payload: dict[str, Any] = {
        "path": info["path"],
        "known": True,
        "exported": status != "ssot_retired_exporter",
        "status": status,
        "blocked": info["blocked"],
        "exporter": entry["exporter"],
        "message": info["message"],
    }
    if status == "clean":
        payload["check_cmd"] = entry.get("check_cmd")
        return 1, payload, info["message"]
    if status == "drifted":
        payload["drift_reason"] = entry.get("drift_reason") or "live data has diverged from its exporter"
        return 0, payload, info["message"]
    if status == "ssot_retired_exporter":
        payload["retired_reason"] = (
            entry.get("retired_reason")
            or entry.get("drift_reason")
            or "canonical SSOT JSON (legacy exporter retired)"
        )
        return 0, payload, info["message"]
    payload["notes"] = entry.get("notes") or "precomputed by an expensive exporter"
    return 0, payload, info["message"]


def _print_list(manifest: dict[str, Any], as_json: bool) -> int:
    entries = manifest["entries"]
    counts = {s: sum(1 for e in entries if e["status"] == s) for s in VALID_STATUSES}
    if as_json:
        print(
            json.dumps(
                {"schema_version": manifest.get("schema_version", 1), "counts": counts, "entries": entries},
                ensure_ascii=False,
                indent=2,
            )
        )
        return 0

    print(
        f"Exported data manifest ({len(entries)} files: "
        f"{counts['clean']} clean, {counts['drifted']} drifted, "
        f"{counts['ssot_retired_exporter']} ssot_retired_exporter, {counts['expensive']} expensive)"
    )
    print(f"{'STATUS':<22} {'GUARDS':>6}  {'PATH':<44} EXPORTER")
    print("-" * 124)
    for e in entries:
        ng = len(e.get("guards") or [])
        print(f"{e['status']:<22} {ng:>6}  {e['path']:<44} {e['exporter']}")
    return 0


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for exported-data verification and edit-path guarding."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--root", default=str(DEFAULT_ROOT), help="Repository root directory")
    parser.add_argument(
        "--manifest",
        default="",
        help="Path to exported_data_manifest.json (default: <root>/tools/qa/exported_data_manifest.json)",
    )
    parser.add_argument("--check", action="store_true", help="Run all clean exporter checks and non-regression guards (default)")
    parser.add_argument("--list", action="store_true", help="Print the exported-data manifest table")
    parser.add_argument(
        "--guard-path",
        "--is-exported",
        dest="guard_path",
        default="",
        metavar="PATH",
        help="Hook query: exit 1 if PATH is a clean exported file, 0 with warning if drifted/expensive, 0 if non-exported",
    )
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")
    parser.add_argument("--verbose", action="store_true", help="Show passing entries and details")
    args = parser.parse_args(argv)

    root = Path(args.root)
    manifest_path = Path(args.manifest) if args.manifest else (root / MANIFEST_REL)
    try:
        manifest = load_manifest(manifest_path)
    except (OSError, ValueError) as exc:
        if args.json:
            print(json.dumps({"ok": False, "error": f"manifest error: {exc}"}, ensure_ascii=False))
        else:
            print(f"ERROR: cannot load manifest {manifest_path}: {exc}", file=sys.stderr)
        return 2

    if args.guard_path:
        rc, payload, msg = lookup_guard_path(manifest, args.guard_path, root)
        if args.json:
            print(json.dumps(payload, ensure_ascii=False, indent=2))
        elif msg:
            print(msg, file=sys.stderr if rc != 0 else sys.stdout)
        return rc

    if args.list:
        return _print_list(manifest, args.json)

    # Default mode: --check
    started = time.monotonic()
    results = run_all_checks(manifest, root)
    elapsed = time.monotonic() - started
    failed = [r for r in results if not r.ok]
    counts = {s: sum(1 for r in results if r.status == s) for s in VALID_STATUSES}

    if args.json:
        print(
            json.dumps(
                {
                    "ok": not failed,
                    "seconds": round(elapsed, 2),
                    "counts": counts,
                    "passed": len(results) - len(failed),
                    "failed": len(failed),
                    "results": [
                        {
                            "path": r.path,
                            "status": r.status,
                            "exporter": r.exporter,
                            "ok": r.ok,
                            "seconds": round(r.seconds, 2),
                            "guards_checked": r.guards_checked,
                            "exporter_ran": r.exporter_ran,
                            "errors": r.errors,
                        }
                        for r in results
                    ],
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 1 if failed else 0

    for r in results:
        if not r.ok or args.verbose:
            tag = "PASS" if r.ok else "FAIL"
            extra = "exporter+guards" if r.exporter_ran else f"{r.guards_checked} guard(s)"
            print(f"{tag:<4}  {r.status:<21}  {r.seconds:4.2f}s  {r.path:<42} ({extra})")
            for err in r.errors:
                print(f"      - {err}")
            if not r.ok and r.exporter_output:
                tail = r.exporter_output.splitlines()[-TAIL_LINES:]
                for line in tail:
                    print(f"        | {line[:240]}")

    print(
        f"check_exported_data: {len(results) - len(failed)}/{len(results)} passed "
        f"({counts['clean']} clean, {counts['drifted']} drifted, "
        f"{counts['ssot_retired_exporter']} ssot_retired_exporter, {counts['expensive']} expensive), "
        f"{len(failed)} failed in {elapsed:.2f}s"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
