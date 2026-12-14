#!/usr/bin/env python3
"""On-demand test-density and ignored-return observation report (<1.5s).

Per AGENTS.md: helpers emit observations, never verdicts. This tool ALWAYS
exits 0 and is strictly an informational on-demand audit (not a blocking CI gate).

Computes per-``src/**/*.gd`` file:
  - Total LOC
  - Public ``func`` / ``static func`` count (excluding ``_*`` helpers)
  - Non-string-literal, non-comment test call sites across ``tests/**/*.gd``
    (resolved via direct ``class_name`` / ``res://`` references plus 1-hop
    ``src/`` preloader delegation for anonymous collaborator scripts like
    ``query_*.gd``)
  - Highlights ``>300 LOC`` gameplay/session/query modules with the lowest
    test call-site density
  - Lists ``MoneyLedger.*`` and ``charge_per_use_perk_fee`` calls in ``src/``
    whose return value appears unused on a bare statement line

Run: ``python -I tools/qa/audit_test_density.py``
"""

from __future__ import annotations

import argparse
import json
import re
import time
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SRC_ROOT = REPO_ROOT / "src"
TESTS_ROOT = REPO_ROOT / "tests"

# Fast unrolled regexes (avoid per-character alternation backtracking in Python's re engine).
_GD_STRIP_RE = re.compile(
    r'"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"[^"\\\n]*(?:\\.[^"\\\n]*)*"|\'[^\'\\\n]*(?:\\.[^\'\\\n]*)*\'|#[^\n]*'
)
_GD_COMMENT_ONLY_RE = re.compile(
    r'("""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"[^"\\\n]*(?:\\.[^"\\\n]*)*"|\'[^\'\\\n]*(?:\\.[^\'\\\n]*)*\')|#[^\n]*'
)
_CLASS_NAME_RE = re.compile(r"^class_name\s+([A-Za-z_][A-Za-z0-9_]*)\b", re.MULTILINE)
_PUBLIC_FUNC_RE = re.compile(r"^(?:static\s+)?func\s+([A-Za-z][A-Za-z0-9_]*)\s*\(", re.MULTILINE)
_PRELOAD_SRC_RE = re.compile(r'(?:preload|load)\s*\(\s*["\']res://(src/[^"\']+\.gd)["\']\s*\)')
_PASCAL_IDENT_RE = re.compile(r"\b[A-Z][A-Za-z0-9_]*\b")
_CALL_SITE_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(")
_FUNC_DECL_RE = re.compile(r"\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")

# Bare statement calls whose return value appears unused.
_BARE_MONEY_OR_PERK_RE = re.compile(
    r"^(?:MoneyLedger(?:\s*\.\s*new\s*\([^)]*\))?\s*\.\s*[A-Za-z_][A-Za-z0-9_]*|"
    r"(?:[A-Za-z_][A-Za-z0-9_]*\s*\.\s*)?charge_per_use_perk_fee)\s*\("
)
# Expression continuation at end of prior line (excluding ':' which ends GDScript block headers).
_CONTINUATION_END_RE = re.compile(r"(?:[=,+\-*/\\]|(?:\b(?:return|and|or|not)))$")

# Common generic method names excluded when summing 1-hop delegated collaborator calls
# so helper-only names don't inflate indirect collaborator counts.
_GENERIC_METHOD_NAMES = frozenset(
    {"new", "free", "call", "get", "set", "has", "size", "clear", "reset", "duplicate", "to_dict", "from_dict"}
)


@dataclass
class ModuleDensity:
    path: str
    class_name: str
    loc: int
    public_funcs: int
    direct_test_files: int
    scoped_test_files: int
    test_call_sites: int
    calls_per_func: float
    calls_per_100_loc: float


@dataclass
class IgnoredReturnObservation:
    path: str
    line: int
    code: str


def strip_gd_strings_and_comments(src: str) -> str:
    """Replace GDScript string literals and # comments with spaces, preserving line count."""
    return _GD_STRIP_RE.sub(lambda m: "\n" * m.group(0).count("\n") or " ", src)


def strip_gd_comments(src: str) -> str:
    """Strip # comments while preserving string literals and line count."""
    return _GD_COMMENT_ONLY_RE.sub(lambda m: m.group(1) if m.group(1) is not None else "", src)


def find_ignored_return_calls(rel_path: str, raw_src: str) -> list[IgnoredReturnObservation]:
    """Find MoneyLedger.* and charge_per_use_perk_fee calls on bare statement lines."""
    observations: list[IgnoredReturnObservation] = []
    no_comments = strip_gd_comments(raw_src)
    stripped_all = strip_gd_strings_and_comments(raw_src)

    raw_lines = raw_src.splitlines()
    code_lines = no_comments.splitlines()
    bal_lines = stripped_all.splitlines()

    paren_depth = 0
    prev_nonempty = ""

    for idx, line in enumerate(code_lines):
        trim = line.strip()
        bal_line = bal_lines[idx] if idx < len(bal_lines) else ""
        in_continuation = paren_depth > 0 or bool(prev_nonempty and _CONTINUATION_END_RE.search(prev_nonempty))

        if trim and not in_continuation and _BARE_MONEY_OR_PERK_RE.match(trim):
            raw_trim = raw_lines[idx].strip() if idx < len(raw_lines) else trim
            observations.append(IgnoredReturnObservation(path=rel_path, line=idx + 1, code=raw_trim))

        if trim:
            prev_nonempty = trim
        paren_depth += bal_line.count("(") + bal_line.count("[") + bal_line.count("{")
        paren_depth -= bal_line.count(")") + bal_line.count("]") + bal_line.count("}")
        if paren_depth < 0:
            paren_depth = 0

    return observations


def analyze_repository(
    repo_root: Path = REPO_ROOT,
) -> tuple[list[ModuleDensity], list[IgnoredReturnObservation], int]:
    src_root = repo_root / "src"
    tests_root = repo_root / "tests"

    # 1. Index all tests/**/*.gd once (non-string-literal, non-comment).
    test_files = sorted(tests_root.rglob("*.gd")) if tests_root.is_dir() else []
    test_by_class: dict[str, list[int]] = defaultdict(list)
    test_by_path: dict[str, list[int]] = defaultdict(list)
    test_call_counters: list[Counter[str]] = []

    for tf_idx, tf in enumerate(test_files):
        raw = tf.read_text(encoding="utf-8", errors="replace")
        # Collect preload/load("res://src/...") paths before stripping strings.
        if "res://src/" in raw:
            for pre_path in set(_PRELOAD_SRC_RE.findall(strip_gd_comments(raw))):
                test_by_path[pre_path].append(tf_idx)

        stripped = strip_gd_strings_and_comments(raw)
        for cls in set(_PASCAL_IDENT_RE.findall(stripped)):
            test_by_class[cls].append(tf_idx)

        # Count non-string-literal call sites, excluding function declarations (`func foo(`).
        decl_counts = Counter(_FUNC_DECL_RE.findall(stripped))
        call_counts = Counter(_CALL_SITE_RE.findall(stripped))
        for fn, cnt in decl_counts.items():
            if fn in call_counts:
                call_counts[fn] = max(0, call_counts[fn] - cnt)
        test_call_counters.append(call_counts)

    # 2. Scan all src/**/*.gd once for metadata, 1-hop preload graph, and ignored returns.
    src_files = sorted(src_root.rglob("*.gd")) if src_root.is_dir() else []
    src_meta: list[tuple[str, str, int, list[str]]] = []
    preloaded_by: dict[str, set[str]] = defaultdict(set)
    path_to_class: dict[str, str] = {}
    ignored_returns: list[IgnoredReturnObservation] = []

    for sf in src_files:
        rel = sf.relative_to(repo_root).as_posix()
        raw = sf.read_text(encoding="utf-8", errors="replace")
        loc = raw.count("\n") + (0 if not raw or raw.endswith("\n") else 1)
        stripped = strip_gd_strings_and_comments(raw)

        cls_m = _CLASS_NAME_RE.search(stripped)
        cls_name = cls_m.group(1) if cls_m else ""
        if cls_name:
            path_to_class[rel] = cls_name

        pub_funcs = [fn for fn in _PUBLIC_FUNC_RE.findall(stripped) if not fn.startswith("_")]
        src_meta.append((rel, cls_name, loc, pub_funcs))

        if "res://src/" in raw:
            for pre_path in set(_PRELOAD_SRC_RE.findall(strip_gd_comments(raw))):
                preloaded_by[pre_path].add(rel)

        if "MoneyLedger" in raw or "charge_per_use_perk_fee" in raw:
            ignored_returns.extend(find_ignored_return_calls(rel, raw))

    # 3. Compute per-module non-string-literal test call-site density.
    densities: list[ModuleDensity] = []
    for rel, cls_name, loc, pub_funcs in src_meta:
        direct_tfs: set[int] = set(test_by_path.get(rel, ()))
        if cls_name:
            direct_tfs.update(test_by_class.get(cls_name, ()))

        scoped_tfs: set[int] = set(direct_tfs)
        is_delegated = False
        if not cls_name and preloaded_by.get(rel):
            # Anonymous collaborator script (e.g. query_talismans.gd preloaded by game_query.gd):
            # include 1-hop parent callers in tests.
            is_delegated = True
            for parent_rel in preloaded_by[rel]:
                scoped_tfs.update(test_by_path.get(parent_rel, ()))
                parent_cls = path_to_class.get(parent_rel, "")
                if parent_cls:
                    scoped_tfs.update(test_by_class.get(parent_cls, ()))

        call_sites = 0
        if scoped_tfs and pub_funcs:
            unique_pub_funcs = set(pub_funcs)
            if is_delegated and not direct_tfs:
                unique_pub_funcs -= _GENERIC_METHOD_NAMES
            for tf_idx in scoped_tfs:
                cc = test_call_counters[tf_idx]
                for fn in unique_pub_funcs:
                    call_sites += cc.get(fn, 0)

        n_pub = len(pub_funcs)
        calls_per_func = round(call_sites / n_pub, 2) if n_pub > 0 else 0.0
        calls_per_100 = round((call_sites * 100.0) / loc, 2) if loc > 0 else 0.0

        densities.append(
            ModuleDensity(
                path=rel,
                class_name=cls_name,
                loc=loc,
                public_funcs=n_pub,
                direct_test_files=len(direct_tfs),
                scoped_test_files=len(scoped_tfs),
                test_call_sites=call_sites,
                calls_per_func=calls_per_func,
                calls_per_100_loc=calls_per_100,
            )
        )

    return densities, ignored_returns, len(test_files)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="On-demand observation report: test call-site density and unused MoneyLedger/perk-fee returns."
    )
    parser.add_argument("--min-loc", type=int, default=300, help="LOC threshold for large-module spotlight (default: 300)")
    parser.add_argument("--top", type=int, default=25, help="Rows to show in lowest-density spotlight (default: 25)")
    parser.add_argument(
        "--all-src",
        action="store_true",
        help="Include all src/**/*.gd in the >min-loc spotlight instead of gameplay/session/query modules only",
    )
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON observations")
    args = parser.parse_args(argv)

    t0 = time.monotonic()
    densities, ignored_returns, n_test_files = analyze_repository(REPO_ROOT)
    elapsed = time.monotonic() - t0

    if args.all_src:
        large_candidates = [d for d in densities if d.loc > args.min_loc]
    else:
        large_candidates = [
            d
            for d in densities
            if d.loc > args.min_loc
            and (d.path.startswith("src/gameplay/") or "/session/" in d.path or "/query_" in d.path)
        ]

    lowest_density = sorted(
        large_candidates,
        key=lambda d: (d.calls_per_100_loc, d.test_call_sites, -d.loc, d.path),
    )[: args.top]

    if args.json:
        payload = {
            "summary": {
                "src_files": len(densities),
                "test_files": n_test_files,
                "total_loc": sum(d.loc for d in densities),
                "total_public_funcs": sum(d.public_funcs for d in densities),
                "large_modules_scanned": len(large_candidates),
                "ignored_return_observations": len(ignored_returns),
                "elapsed_secs": round(elapsed, 3),
            },
            "lowest_density_large_modules": [asdict(d) for d in lowest_density],
            "ignored_return_calls": [asdict(obs) for obs in ignored_returns],
        }
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 0

    total_loc = sum(d.loc for d in densities)
    total_pub = sum(d.public_funcs for d in densities)
    scope_label = "all src/**/*.gd" if args.all_src else "gameplay/session/query modules"

    print("=== Test Density & Ignored-Return Observation Report (Informational, exit 0) ===")
    print(
        f"Scanned {len(densities)} src/*.gd files ({total_loc:,} LOC, {total_pub:,} public funcs) "
        f"against {n_test_files} tests/**/*.gd files in {elapsed:.3f}s."
    )
    print()
    print(
        f"--- Lowest Test Call-Site Density ({scope_label}, >{args.min_loc} LOC; "
        f"showing {len(lowest_density)} of {len(large_candidates)}) ---"
    )
    print(f"{'LOC':>6}  {'PubFn':>5}  {'DirTF':>5}  {'ScpTF':>5}  {'Calls':>6}  {'Calls/100L':>10}  Module")
    print(f"{'-' * 6}  {'-' * 5}  {'-' * 5}  {'-' * 5}  {'-' * 6}  {'-' * 10}  {'-' * 40}")
    for d in lowest_density:
        print(
            f"{d.loc:>6}  {d.public_funcs:>5}  {d.direct_test_files:>5}  {d.scoped_test_files:>5}  "
            f"{d.test_call_sites:>6}  {d.calls_per_100_loc:>10.2f}  {d.path}"
        )

    print()
    print(
        f"--- Bare MoneyLedger.* / charge_per_use_perk_fee Calls with Unused Return Value "
        f"({len(ignored_returns)} observed) ---"
    )
    if not ignored_returns:
        print("  (none observed)")
    else:
        for obs in ignored_returns:
            print(f"  {obs.path}:{obs.line}  {obs.code}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
