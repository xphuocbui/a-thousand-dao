#!/usr/bin/env python3
"""File size limit ratchet for GDScript source files under src/.

Enforces a maximum line budget per file while grandfathering existing oversized files
in tools/qa/file_size_baseline.json so monoliths cannot grow and new oversized files
cannot be introduced.

Usage:
  python -I tools/qa/check_file_sizes.py --check
  python -I tools/qa/check_file_sizes.py --check-monotonic [--base main]
  python -I tools/qa/check_file_sizes.py --tighten
  python -I tools/qa/check_file_sizes.py --update-baseline
  python -I tools/qa/check_file_sizes.py --report [--json]
"""

from __future__ import annotations

import argparse
import json
import posixpath
import subprocess
import sys
from pathlib import Path
from typing import Any

SCHEMA_VERSION = 1
DEFAULT_MAX_LINES = 1500
SHRINK_HINT_DELTA = 50
SIBLING_SUGGESTION_LIMIT = 5
GIT_TIMEOUT_SECONDS = 30
BASELINE_REL = "tools/qa/file_size_baseline.json"
SCOPE_LABEL = "src/**/*.gd"
EXCLUDED_DIR_NAMES = frozenset({"addons", "prototypes", ".godot", ".git"})


def count_file_lines(path: Path) -> int:
    """Count lines consistently across LF and CRLF line endings."""
    return len(path.read_text(encoding="utf-8").splitlines())


def discover_source_files(root: Path) -> dict[str, int]:
    """Scan src/**/*.gd (excluding addons/ and prototypes/) and return {rel_posix_path: lines}."""
    src_root = root / "src"
    if not src_root.is_dir():
        return {}
    counts: dict[str, int] = {}
    for gd in sorted(src_root.rglob("*.gd")):
        if not gd.is_file():
            continue
        rel = gd.relative_to(root)
        if any(part in EXCLUDED_DIR_NAMES for part in rel.parts):
            continue
        counts[rel.as_posix()] = count_file_lines(gd)
    return counts


def parse_baseline_data(raw: Any) -> dict[str, Any]:
    """Validate and normalize a parsed file_size_baseline.json object."""
    if not isinstance(raw, dict):
        raise ValueError("baseline root must be a JSON object")
    if raw.get("schema_version") != SCHEMA_VERSION:
        raise ValueError(
            f"baseline schema_version must be {SCHEMA_VERSION}, got {raw.get('schema_version')!r}"
        )
    max_lines = raw.get("max_lines")
    if not isinstance(max_lines, int) or isinstance(max_lines, bool) or max_lines <= 0:
        raise ValueError(f"baseline max_lines must be a positive integer, got {max_lines!r}")
    files = raw.get("files")
    if not isinstance(files, dict):
        raise ValueError("baseline 'files' must be a JSON object")
    normalized: dict[str, int] = {}
    waivers: dict[str, str] = {}
    for key, val in files.items():
        if not isinstance(key, str) or not key.strip():
            raise ValueError(f"invalid baseline file key: {key!r}")
        norm_key = key.replace("\\", "/")
        if isinstance(val, dict):
            lines_val = val.get("lines")
            if not isinstance(lines_val, int) or isinstance(lines_val, bool) or lines_val <= 0:
                raise ValueError(f"invalid baseline line count for {key}: {lines_val!r}")
            normalized[norm_key] = lines_val
            wr = val.get("waiver_reason")
            if wr is not None:
                if not isinstance(wr, str) or not wr.strip():
                    raise ValueError(f"invalid waiver_reason for {key}: {wr!r}")
                waivers[norm_key] = wr.strip()
        elif isinstance(val, int) and not isinstance(val, bool) and val > 0:
            normalized[norm_key] = val
        else:
            raise ValueError(f"invalid baseline line count for {key}: {val!r}")

    raw_waivers = raw.get("waivers")
    if raw_waivers is not None:
        if not isinstance(raw_waivers, dict):
            raise ValueError("baseline 'waivers' must be a JSON object")
        for key, reason in raw_waivers.items():
            if not isinstance(key, str) or not key.strip():
                raise ValueError(f"invalid waiver key: {key!r}")
            if not isinstance(reason, str) or not reason.strip():
                raise ValueError(f"invalid waiver_reason for {key}: {reason!r}")
            waivers[key.replace("\\", "/")] = reason.strip()

    top_waiver = raw.get("waiver_reason")
    if top_waiver is not None:
        if not isinstance(top_waiver, str) or not top_waiver.strip():
            raise ValueError(f"invalid top-level waiver_reason: {top_waiver!r}")
        top_waiver = top_waiver.strip()

    return {
        "schema_version": SCHEMA_VERSION,
        "max_lines": max_lines,
        "scope": str(raw.get("scope", SCOPE_LABEL)),
        "files": normalized,
        "waivers": waivers,
        "waiver_reason": top_waiver,
    }


def load_baseline(baseline_path: Path) -> dict[str, Any]:
    """Load and validate tools/qa/file_size_baseline.json."""
    raw = json.loads(baseline_path.read_text(encoding="utf-8"))
    return parse_baseline_data(raw)


def find_under_budget_siblings(
    rel_path: str,
    counts: dict[str, int],
    max_lines: int,
    limit: int = SIBLING_SUGGESTION_LIMIT,
) -> list[dict[str, Any]]:
    """Return up to `limit` existing under-budget sibling *.gd files in the same directory."""
    parent_dir = posixpath.dirname(rel_path)
    target_stem = Path(rel_path).stem
    target_tokens = {tok for tok in target_stem.split("_") if len(tok) >= 3}

    candidates: list[tuple[int, int, str, str]] = []
    for other_path, other_lines in counts.items():
        if other_path == rel_path or other_lines > max_lines:
            continue
        if posixpath.dirname(other_path) != parent_dir:
            continue
        name = posixpath.basename(other_path)
        other_tokens = {tok for tok in Path(name).stem.split("_") if len(tok) >= 3}
        shared = len(target_tokens & other_tokens)
        # Prefer siblings sharing a naming prefix/token (e.g. query_*.gd next to game_query.gd),
        # then smallest files (most headroom), then alphabetical order.
        candidates.append((0 if shared > 0 else 1, other_lines, name, other_path))

    candidates.sort()
    return [
        {"path": other_path, "name": name, "lines": other_lines}
        for _, other_lines, name, other_path in candidates[:limit]
    ]


def evaluate_monotonicity(
    base_doc: dict[str, Any],
    current_doc: dict[str, Any],
    cli_waiver_reason: str | None = None,
) -> dict[str, Any]:
    """Verify baseline ratchet did not weaken compared to a base revision."""
    violations: list[dict[str, Any]] = []
    waived_additions: list[dict[str, Any]] = []

    base_max = base_doc["max_lines"]
    cur_max = current_doc["max_lines"]
    if cur_max > base_max:
        violations.append(
            {
                "kind": "max_lines_raised",
                "old": base_max,
                "new": cur_max,
                "delta": cur_max - base_max,
                "message": (
                    f"FAIL: baseline max_lines was raised from {base_max} to {cur_max} "
                    f"(+{cur_max - base_max}); the file-size budget must be monotonic"
                ),
            }
        )

    base_files: dict[str, int] = base_doc["files"]
    cur_files: dict[str, int] = current_doc["files"]
    cur_waivers: dict[str, str] = current_doc.get("waivers") or {}
    top_waiver: str | None = current_doc.get("waiver_reason")
    cli_waiver = cli_waiver_reason.strip() if isinstance(cli_waiver_reason, str) and cli_waiver_reason.strip() else None

    for rel_path, cur_limit in sorted(cur_files.items()):
        if rel_path in base_files:
            base_limit = base_files[rel_path]
            if cur_limit > base_limit:
                delta = cur_limit - base_limit
                violations.append(
                    {
                        "kind": "limit_raised",
                        "path": rel_path,
                        "old": base_limit,
                        "new": cur_limit,
                        "delta": delta,
                        "message": (
                            f"FAIL: baseline limit for {rel_path} was raised from {base_limit} to "
                            f"{cur_limit} (+{delta}); extract code instead of loosening the baseline"
                        ),
                    }
                )
        else:
            reason = cur_waivers.get(rel_path) or top_waiver or cli_waiver
            if reason:
                waived_additions.append(
                    {"path": rel_path, "lines": cur_limit, "waiver_reason": reason}
                )
            else:
                violations.append(
                    {
                        "kind": "new_file_added",
                        "path": rel_path,
                        "lines": cur_limit,
                        "message": (
                            f"FAIL: {rel_path} ({cur_limit} lines) was newly added to baseline 'files' "
                            "without an explicit 'waiver_reason'"
                        ),
                    }
                )

    return {
        "ok": len(violations) == 0,
        "skipped": False,
        "base_max_lines": base_max,
        "current_max_lines": cur_max,
        "violations": violations,
        "waived_additions": waived_additions,
    }


def check_monotonic_git(
    root: Path,
    baseline_path: Path,
    base_ref: str = "main",
    cli_waiver_reason: str | None = None,
) -> dict[str, Any]:
    """Compare current baseline against `git show <base_ref>:<baseline_rel>`."""
    current_doc = load_baseline(baseline_path)
    try:
        baseline_rel = baseline_path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        baseline_rel = BASELINE_REL

    try:
        verify = subprocess.run(
            ["git", "rev-parse", "--verify", "--quiet", f"{base_ref}^{{commit}}"],
            cwd=root,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=GIT_TIMEOUT_SECONDS,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {
            "ok": True,
            "skipped": True,
            "base": base_ref,
            "reason": f"unable to run git ({exc}); monotonicity check skipped",
            "violations": [],
            "waived_additions": [],
        }

    if verify.returncode != 0:
        return {
            "ok": True,
            "skipped": True,
            "base": base_ref,
            "reason": f"git ref '{base_ref}' not found (shallow clone or missing branch); monotonicity check skipped",
            "violations": [],
            "waived_additions": [],
        }

    try:
        show = subprocess.run(
            ["git", "show", f"{base_ref}:{baseline_rel}"],
            cwd=root,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=GIT_TIMEOUT_SECONDS,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {
            "ok": True,
            "skipped": True,
            "base": base_ref,
            "reason": f"unable to read {base_ref}:{baseline_rel} ({exc}); monotonicity check skipped",
            "violations": [],
            "waived_additions": [],
        }

    if show.returncode != 0:
        return {
            "ok": True,
            "skipped": True,
            "base": base_ref,
            "reason": f"{baseline_rel} does not exist at git ref '{base_ref}'; monotonicity check skipped",
            "violations": [],
            "waived_additions": [],
        }

    base_raw = json.loads(show.stdout.decode("utf-8"))
    base_doc = parse_baseline_data(base_raw)
    result = evaluate_monotonicity(base_doc, current_doc, cli_waiver_reason=cli_waiver_reason)
    result["base"] = base_ref
    return result


def write_baseline(baseline_path: Path, max_lines: int, files: dict[str, int]) -> None:
    """Write deterministic baseline JSON sorted alphabetically by path."""
    payload = {
        "schema_version": SCHEMA_VERSION,
        "max_lines": max_lines,
        "scope": SCOPE_LABEL,
        "files": {k: files[k] for k in sorted(files)},
    }
    baseline_path.parent.mkdir(parents=True, exist_ok=True)
    with baseline_path.open("w", encoding="utf-8", newline="\n") as fh:
        json.dump(payload, fh, indent=2)
        fh.write("\n")


def evaluate_ratchet(
    counts: dict[str, int],
    baseline_files: dict[str, int],
    max_lines: int,
    shrink_hint_delta: int = SHRINK_HINT_DELTA,
) -> dict[str, Any]:
    """Evaluate all scanned files against max_lines and the grandfathered baseline."""
    violations: list[dict[str, Any]] = []
    hints: list[dict[str, Any]] = []
    compliant_count = 0
    grandfathered_passing = 0

    for rel_path in sorted(counts):
        lines = counts[rel_path]
        base = baseline_files.get(rel_path)

        if lines <= max_lines:
            compliant_count += 1
            if base is not None:
                hints.append(
                    {
                        "kind": "now_compliant",
                        "path": rel_path,
                        "lines": lines,
                        "baseline_lines": base,
                        "max_lines": max_lines,
                        "message": (
                            f"HINT: {rel_path} is now {lines} lines (<= {max_lines}, baseline was {base}) "
                            "— run --tighten to remove it from the baseline"
                        ),
                    }
                )
            continue

        # File exceeds max_lines
        if base is None:
            violations.append(
                {
                    "kind": "new_oversized",
                    "path": rel_path,
                    "lines": lines,
                    "max_lines": max_lines,
                    "message": (
                        f"FAIL: {rel_path} has {lines} lines (limit {max_lines}) "
                        "— new oversized file; split it instead of adding to baseline"
                    ),
                }
            )
            continue

        if lines > base:
            delta = lines - base
            siblings = find_under_budget_siblings(rel_path, counts, max_lines)
            sibling_hint = ""
            if siblings:
                dir_label = posixpath.dirname(rel_path) or "."
                sib_str = ", ".join(f"{s['name']} ({s['lines']}L)" for s in siblings)
                sibling_hint = f"; under-budget siblings in {dir_label}/: {sib_str}"
            violations.append(
                {
                    "kind": "grew",
                    "path": rel_path,
                    "lines": lines,
                    "baseline_lines": base,
                    "delta": delta,
                    "max_lines": max_lines,
                    "suggested_siblings": siblings,
                    "message": (
                        f"FAIL: {rel_path} grew from {base} to {lines} lines (+{delta}) "
                        "— extract new code to a sibling module instead of growing this monolith"
                        + sibling_hint
                    ),
                }
            )
            continue

        grandfathered_passing += 1
        if lines < base - shrink_hint_delta:
            delta = base - lines
            hints.append(
                {
                    "kind": "shrunk",
                    "path": rel_path,
                    "lines": lines,
                    "baseline_lines": base,
                    "delta": delta,
                    "message": (
                        f"HINT: {rel_path} shrunk from {base} to {lines} lines (-{delta}) "
                        "— run --tighten to tighten the baseline"
                    ),
                }
            )

    for rel_path in sorted(baseline_files):
        if rel_path not in counts:
            hints.append(
                {
                    "kind": "missing_from_disk",
                    "path": rel_path,
                    "baseline_lines": baseline_files[rel_path],
                    "message": (
                        f"HINT: {rel_path} (baseline {baseline_files[rel_path]}) no longer exists "
                        "— run --tighten to remove it from the baseline"
                    ),
                }
            )

    return {
        "ok": len(violations) == 0,
        "max_lines": max_lines,
        "total_files": len(counts),
        "compliant_files": compliant_count,
        "grandfathered_files": grandfathered_passing,
        "baseline_entries": len(baseline_files),
        "violations": violations,
        "hints": hints,
    }


def compute_tighten(
    counts: dict[str, int],
    baseline_files: dict[str, int],
    max_lines: int,
) -> tuple[dict[str, int], dict[str, list[dict[str, Any]]]]:
    """Compute a tightened baseline that ONLY lowers limits and removes compliant/deleted files."""
    new_files: dict[str, int] = {}
    diff: dict[str, list[dict[str, Any]]] = {
        "lowered": [],
        "removed_compliant": [],
        "removed_missing": [],
    }
    for rel_path in sorted(baseline_files):
        base = baseline_files[rel_path]
        if rel_path not in counts:
            diff["removed_missing"].append({"path": rel_path, "old": base})
            continue
        lines = counts[rel_path]
        if lines <= max_lines:
            diff["removed_compliant"].append({"path": rel_path, "old": base, "lines": lines})
            continue
        if lines < base:
            new_files[rel_path] = lines
            diff["lowered"].append({"path": rel_path, "old": base, "new": lines, "delta": lines - base})
        else:
            # Never raise limits during --tighten!
            new_files[rel_path] = base
    return new_files, diff


def compute_update_baseline(
    counts: dict[str, int],
    old_baseline_files: dict[str, int],
    max_lines: int,
) -> tuple[dict[str, int], dict[str, list[dict[str, Any]]]]:
    """Compute a full baseline update for all files > max_lines and return diff."""
    new_files = {p: n for p, n in sorted(counts.items()) if n > max_lines}
    diff: dict[str, list[dict[str, Any]]] = {
        "added": [],
        "raised": [],
        "lowered": [],
        "removed": [],
    }
    for p, n in sorted(new_files.items()):
        if p not in old_baseline_files:
            diff["added"].append({"path": p, "new": n})
        elif n > old_baseline_files[p]:
            diff["raised"].append({"path": p, "old": old_baseline_files[p], "new": n, "delta": n - old_baseline_files[p]})
        elif n < old_baseline_files[p]:
            diff["lowered"].append({"path": p, "old": old_baseline_files[p], "new": n, "delta": n - old_baseline_files[p]})
    for p, old_n in sorted(old_baseline_files.items()):
        if p not in new_files:
            diff["removed"].append({"path": p, "old": old_n, "lines": counts.get(p)})
    return new_files, diff


def _percentile(sorted_vals: list[int], pct: float) -> int:
    if not sorted_vals:
        return 0
    idx = int(round((len(sorted_vals) - 1) * pct))
    return sorted_vals[max(0, min(idx, len(sorted_vals) - 1))]


def build_report(
    counts: dict[str, int],
    baseline_files: dict[str, int],
    max_lines: int,
    top_n: int = 20,
) -> dict[str, Any]:
    """Build summary statistics and top-N largest files report."""
    ev = evaluate_ratchet(counts, baseline_files, max_lines)
    sorted_vals = sorted(counts.values())
    ranked = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))
    top_files: list[dict[str, Any]] = []
    for rel_path, lines in ranked[:top_n]:
        base = baseline_files.get(rel_path)
        if lines <= max_lines:
            status = "OK"
        elif base is None:
            status = "NEW_OVERSIZED"
        elif lines > base:
            status = "GREW"
        else:
            status = "BASE"
        top_files.append(
            {
                "path": rel_path,
                "lines": lines,
                "baseline_lines": base,
                "status": status,
            }
        )
    return {
        "ok": ev["ok"],
        "scope": SCOPE_LABEL,
        "max_lines": max_lines,
        "total_files": len(counts),
        "total_lines": sum(sorted_vals),
        "compliant_files": ev["compliant_files"],
        "grandfathered_files": ev["grandfathered_files"],
        "violation_count": len(ev["violations"]),
        "hint_count": len(ev["hints"]),
        "median_lines": _percentile(sorted_vals, 0.5),
        "p90_lines": _percentile(sorted_vals, 0.9),
        "max_file_lines": sorted_vals[-1] if sorted_vals else 0,
        "top_files": top_files,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    ap.add_argument("--baseline", default=None, help="Override path to file_size_baseline.json")
    ap.add_argument("--max-lines", type=int, default=None, help="Override maximum allowed lines per file")
    ap.add_argument("--base", default="main", help="Git base ref for --check-monotonic (default: main)")
    ap.add_argument(
        "--waiver-reason",
        default=None,
        help="Explicit waiver reason allowing newly added baseline files during --check-monotonic",
    )
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Enforce ratchet against baseline (default)")
    mode.add_argument(
        "--check-monotonic",
        action="store_true",
        help="Verify baseline did not raise max_lines, raise existing limits, or add unwaived files vs --base",
    )
    mode.add_argument("--tighten", action="store_true", help="Lower baseline limits for shrunk files and prune compliant/deleted files")
    mode.add_argument("--update-baseline", action="store_true", help="Rewrite baseline to current oversized files and print diff")
    mode.add_argument("--report", action="store_true", help="Print top 20 largest files and summary statistics")
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")
    args = ap.parse_args(argv)

    root = Path(args.root)
    baseline_path = Path(args.baseline) if args.baseline else (root / BASELINE_REL)

    if args.check_monotonic:
        try:
            mono = check_monotonic_git(
                root,
                baseline_path,
                base_ref=args.base,
                cli_waiver_reason=args.waiver_reason,
            )
        except (OSError, ValueError) as exc:
            err = {"ok": False, "error": f"cannot verify monotonicity for {baseline_path}: {exc}"}
            if args.json:
                print(json.dumps(err, indent=2))
            else:
                print(f"ERROR: {err['error']}", file=sys.stderr)
            return 1
        if args.json:
            print(json.dumps(mono, indent=2))
        elif mono.get("skipped"):
            print(f"check_file_sizes --check-monotonic: SKIP ({mono['reason']})")
        else:
            for w in mono["waived_additions"]:
                print(f"NOTE: waived baseline addition {w['path']} ({w['lines']} lines): {w['waiver_reason']}")
            for v in mono["violations"]:
                print(v["message"])
            status = "PASS" if mono["ok"] else "FAIL"
            print(
                f"check_file_sizes --check-monotonic (vs {mono['base']}): {status} "
                f"({len(mono['violations'])} violation(s), {len(mono['waived_additions'])} waived)"
            )
        return 0 if mono["ok"] else 1

    counts = discover_source_files(root)

    if args.update_baseline:
        old_files: dict[str, int] = {}
        base_max = DEFAULT_MAX_LINES
        if baseline_path.is_file():
            try:
                old_doc = load_baseline(baseline_path)
                old_files = old_doc["files"]
                base_max = old_doc["max_lines"]
            except (OSError, ValueError) as exc:
                print(f"ERROR: cannot read existing baseline {baseline_path}: {exc}", file=sys.stderr)
                return 1
        max_lines = args.max_lines if args.max_lines is not None else base_max
        if max_lines <= 0:
            print("ERROR: --max-lines must be positive", file=sys.stderr)
            return 1
        new_files, diff = compute_update_baseline(counts, old_files, max_lines)
        write_baseline(baseline_path, max_lines, new_files)
        result = {
            "ok": True,
            "baseline": baseline_path.as_posix(),
            "max_lines": max_lines,
            "grandfathered_count": len(new_files),
            "diff": diff,
        }
        if args.json:
            print(json.dumps(result, indent=2))
        else:
            for item in diff["added"]:
                print(f"  + ADDED   {item['path']}: {item['new']} lines")
            for item in diff["raised"]:
                print(f"  ^ RAISED  {item['path']}: {item['old']} -> {item['new']} (+{item['delta']})")
            for item in diff["lowered"]:
                print(f"  v LOWERED {item['path']}: {item['old']} -> {item['new']} ({item['delta']})")
            for item in diff["removed"]:
                print(f"  - REMOVED {item['path']}: was {item['old']} (now {item['lines']})")
            print(
                f"check_file_sizes: updated baseline ({len(new_files)} grandfathered file(s) > {max_lines} lines)"
            )
        return 0

    try:
        baseline_doc = load_baseline(baseline_path)
    except (OSError, ValueError) as exc:
        err = {"ok": False, "error": f"cannot read baseline {baseline_path}: {exc}"}
        if args.json:
            print(json.dumps(err, indent=2))
        else:
            print(f"ERROR: {err['error']}", file=sys.stderr)
        return 1

    max_lines = args.max_lines if args.max_lines is not None else baseline_doc["max_lines"]
    if max_lines <= 0:
        print("ERROR: --max-lines must be positive", file=sys.stderr)
        return 1
    baseline_files = baseline_doc["files"]

    if args.tighten:
        new_files, diff = compute_tighten(counts, baseline_files, max_lines)
        changed = bool(diff["lowered"] or diff["removed_compliant"] or diff["removed_missing"])
        if changed:
            write_baseline(baseline_path, max_lines, new_files)
        ev = evaluate_ratchet(counts, new_files, max_lines)
        result = {
            "ok": True,
            "changed": changed,
            "max_lines": max_lines,
            "grandfathered_count": len(new_files),
            "diff": diff,
            "remaining_violations": len(ev["violations"]),
        }
        if args.json:
            print(json.dumps(result, indent=2))
        else:
            for item in diff["lowered"]:
                print(f"  v LOWERED {item['path']}: {item['old']} -> {item['new']} ({item['delta']})")
            for item in diff["removed_compliant"]:
                print(f"  - REMOVED {item['path']}: {item['lines']} <= {max_lines} (was {item['old']})")
            for item in diff["removed_missing"]:
                print(f"  - PRUNED  {item['path']}: file removed (was {item['old']})")
            if not changed:
                print("check_file_sizes: baseline already tight (0 changes)")
            else:
                print(
                    f"check_file_sizes: tightened baseline "
                    f"({len(diff['lowered'])} lowered, "
                    f"{len(diff['removed_compliant']) + len(diff['removed_missing'])} removed, "
                    f"{len(new_files)} remaining)"
                )
            if ev["violations"]:
                print(f"NOTE: {len(ev['violations'])} violation(s) remain (run --check for details)")
        return 0

    if args.report:
        rep = build_report(counts, baseline_files, max_lines)
        if args.json:
            print(json.dumps(rep, indent=2))
        else:
            print(
                f"File size report ({rep['scope']}, max_lines={rep['max_lines']}): "
                f"{rep['total_files']} files, {rep['total_lines']} total lines, "
                f"median={rep['median_lines']}, p90={rep['p90_lines']}, max={rep['max_file_lines']}"
            )
            print(
                f"  compliant={rep['compliant_files']}, grandfathered={rep['grandfathered_files']}, "
                f"violations={rep['violation_count']}, shrink_hints={rep['hint_count']}"
            )
            print("Top 20 largest files:")
            for idx, item in enumerate(rep["top_files"], 1):
                base_str = str(item["baseline_lines"]) if item["baseline_lines"] is not None else "-"
                print(
                    f"  {idx:2d}. {item['lines']:6d}  (base {base_str:>6s})  [{item['status']:<13s}]  {item['path']}"
                )
        return 0

    ev = evaluate_ratchet(counts, baseline_files, max_lines)
    if args.json:
        print(json.dumps(ev, indent=2))
    else:
        for h in ev["hints"]:
            print(h["message"])
        for v in ev["violations"]:
            print(v["message"])
        status = "PASS" if ev["ok"] else "FAIL"
        print(
            f"check_file_sizes: {status} "
            f"({ev['total_files']} files, {ev['compliant_files']} <= {max_lines}, "
            f"{ev['grandfathered_files']} grandfathered, {len(ev['violations'])} violation(s))"
        )
    return 0 if ev["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
