#!/usr/bin/env python3
"""Boot-aware LPT load-balanced GdUnit4 test runner.

Accepts any mix of test files, directories, or --all, reads historical timings
from reports/test-times.tsv, and bin-packs tests into balanced parallel Godot
worker buckets to minimize wall-clock time while amortizing Godot boot overhead.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path
from typing import Iterable, Optional

DEFAULT_JOBS = 8
MAX_JOBS = 8
DEFAULT_TIMEOUT = 600
DEFAULT_BOOT_SECS = 3.5
DEFAULT_UNKNOWN_BODY = 12.0
DEFAULT_UNKNOWN_INTEGRATION_BODY = 45.0
DEFAULT_MAX_UNKNOWN_PER_BUCKET = 1
DEFAULT_MAX_PER_BUCKET = 12
DEFAULT_SCAN_DIRS = ("tests/unit", "tests/integration", "tests/parity")
TIMES_REL_PATH = "reports/test-times.tsv"
DEFAULT_WIN_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
MIN_BODY_SECS = 0.5
BOOT_PENALTY_FACTOR = 0.45

SHARD_RE = re.compile(r"^##\s*test-shards:\s*(\d+)", re.MULTILINE)
ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]")
RUN_SUITE_RE = re.compile(r"Run Test Suite:\s*(res://\S+)")
SUITE_STATS_RE = re.compile(
    r"Statistics:\s*(\d+)\s+test cases\s*\|\s*(\d+)\s+errors\s*\|\s*(\d+)\s+failures\s*\|"
    r"\s*(\d+)\s+flaky\s*\|\s*(\d+)\s+skipped\s*\|\s*(\d+)\s+orphans\s*\|\s*"
    r"([A-Z]+(?:\s*\([^)]*\))?)\s*(.*)"
)
OVERALL_SUMMARY_RE = re.compile(
    r"Overall Summary:\s*(\d+)\s+test cases\s*\|\s*(\d+)\s+errors\s*\|\s*(\d+)\s+failures\s*\|"
    r"\s*(\d+)\s+flaky\s*\|\s*(\d+)\s+skipped\s*\|\s*(\d+)\s+orphans"
)
ELAPSED_TOKEN_RE = re.compile(r"(\d+)\s*(h|min|ms|s)\b")
MSYS_DRIVE_RE = re.compile(r"^/([a-zA-Z])/(.*)$")
NOISE_LINE_RE = re.compile(r"remote port number must be|Remote Debugger: Unable to connect")
FAILURE_DETAIL_RE = re.compile(
    r"\bFAILED\b|SCRIPT ERROR|Parse Error|Abnormal exit|\bERROR:|USER ERROR:|"
    r"Expecting:|expected|at '.*\.gd:|Script errors were detected"
)


@dataclasses.dataclass(frozen=True)
class TestUnit:
    key: str
    path: str
    shard: Optional[str]
    recorded_secs: Optional[float]
    body_secs: float
    is_known: bool


@dataclasses.dataclass
class Bucket:
    index: int
    units: list[TestUnit]
    est_secs: float
    pinned: bool = False
    shard: Optional[str] = None


@dataclasses.dataclass(frozen=True)
class SuiteResult:
    path: str
    cases: int
    errors: int
    failures: int
    flaky: int
    skipped: int
    orphans: int
    status: str
    elapsed_secs: Optional[float]


@dataclasses.dataclass
class BucketResult:
    bucket: Bucket
    returncode: int
    timed_out: bool
    wall_secs: float
    cases: int
    errors: int
    failures: int
    flaky: int
    skipped: int
    orphans: int
    has_summary: bool
    no_tests_found: bool
    summary_line: str
    suite_results: dict[str, SuiteResult]
    failure_lines: list[str]
    log_path: str
    passed: bool


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def normalize_godot_path(raw: str, is_windows: Optional[bool] = None) -> str:
    if is_windows is None:
        is_windows = os.name == "nt"
    if is_windows:
        m = MSYS_DRIVE_RE.match(raw)
        if m:
            return f"{m.group(1).upper()}:/{m.group(2)}"
    return raw


def resolve_godot_console(cli_override: Optional[str]) -> str:
    if cli_override:
        return normalize_godot_path(cli_override)
    env_val = os.environ.get("GODOT_CONSOLE", "").strip()
    if env_val:
        return normalize_godot_path(env_val)
    if os.name == "nt":
        return DEFAULT_WIN_GODOT
    return "godot"


def normalize_rel_path(raw: str, root: Path) -> str:
    s = raw.strip().replace("\\", "/")
    if s.startswith("res://"):
        s = s[len("res://") :]
    while s.startswith("./"):
        s = s[2:]
    s = s.rstrip("/")
    p = Path(s)
    if p.is_absolute():
        try:
            s = p.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            pass
    return s


def load_test_times(times_path: Path) -> dict[str, float]:
    times: dict[str, float] = {}
    if not times_path.is_file():
        return times
    for line in times_path.read_text(encoding="utf-8", errors="replace").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        parts = stripped.split("\t")
        if len(parts) < 2:
            continue
        key = parts[0].strip().replace("\\", "/")
        try:
            val = float(parts[1].strip())
        except ValueError:
            continue
        if val >= 0.0:
            times[key] = val
    return times


def prune_stale_entries(
    ordered: list[tuple[str, str]],
    root: Optional[Path] = None,
    prune_missing: bool = False,
) -> tuple[list[tuple[str, str]], list[str]]:
    sharded_bases = {k.split("@", 1)[0] for k, _ in ordered if "@" in k}
    kept: list[tuple[str, str]] = []
    pruned: list[str] = []
    shard_counts: dict[str, int] = {}
    for k, v in ordered:
        if "@" not in k and k in sharded_bases:
            pruned.append(k)
            continue
        if prune_missing and root is not None:
            if "@" in k:
                base, spec = k.split("@", 1)
                full = root / base
                if not full.is_file():
                    pruned.append(k)
                    continue
                if base not in shard_counts:
                    shard_counts[base] = detect_shards(full)
                expected_n = shard_counts[base]
                valid_spec = False
                if "/" in spec:
                    parts = spec.split("/", 1)
                    if parts[0].isdigit() and parts[1].isdigit():
                        idx_v, total_v = int(parts[0]), int(parts[1])
                        valid_spec = (total_v == expected_n and expected_n > 1 and 0 <= idx_v < total_v)
                if not valid_spec:
                    pruned.append(k)
                    continue
            else:
                full = root / k
                if not full.is_file():
                    pruned.append(k)
                    continue
                if k not in shard_counts:
                    shard_counts[k] = detect_shards(full)
                if shard_counts[k] > 1:
                    pruned.append(k)
                    continue
        kept.append((k, v))
    return kept, pruned


def save_test_times_atomic(
    times_path: Path,
    updates: dict[str, int],
    prune_superseded: bool = True,
    root: Optional[Path] = None,
    prune_missing: bool = False,
) -> list[str]:
    if not updates and not prune_missing:
        return []
    times_path.parent.mkdir(parents=True, exist_ok=True)
    ordered: list[tuple[str, str]] = []
    seen: dict[str, int] = {}
    if times_path.is_file():
        for line in times_path.read_text(encoding="utf-8", errors="replace").splitlines():
            parts = line.rstrip("\r\n").split("\t")
            if len(parts) >= 2:
                k = parts[0]
                v = parts[1]
                if k in seen:
                    ordered[seen[k]] = (k, v)
                else:
                    seen[k] = len(ordered)
                    ordered.append((k, v))
    for k, secs in updates.items():
        val_str = str(max(1, int(secs)))
        if k in seen:
            ordered[seen[k]] = (k, val_str)
        else:
            seen[k] = len(ordered)
            ordered.append((k, val_str))
    pruned: list[str] = []
    if prune_superseded or prune_missing:
        ordered, pruned = prune_stale_entries(ordered, root=root, prune_missing=prune_missing)
    if not updates and not pruned:
        return []
    tmp_name = f".{times_path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
    tmp_path = times_path.parent / tmp_name
    content = "".join(f"{k}\t{v}\n" for k, v in ordered)
    tmp_path.write_text(content, encoding="utf-8", newline="\n")
    try:
        os.replace(tmp_path, times_path)
    except Exception:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        raise
    return pruned


def detect_shards(file_path: Path) -> int:
    try:
        text = file_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return 1
    m = SHARD_RE.search(text)
    if not m:
        return 1
    n = int(m.group(1))
    return n if n > 1 else 1


def discover_test_files(
    root: Path,
    targets: list[str],
    run_all: bool,
    scan_dirs: Iterable[str] = DEFAULT_SCAN_DIRS,
) -> list[str]:
    discovered: list[str] = []
    seen: set[str] = set()

    def add_path(rel: str) -> None:
        if rel not in seen:
            seen.add(rel)
            discovered.append(rel)

    if run_all:
        for base in scan_dirs:
            base_dir = root / base
            if base_dir.is_dir():
                for f in sorted(base_dir.rglob("*_test.gd")):
                    if f.is_file():
                        add_path(f.relative_to(root).as_posix())

    for raw in targets:
        rel = normalize_rel_path(raw, root)
        if not rel:
            raise FileNotFoundError(f"Empty test path argument: {raw!r}")
        full = root / rel
        if not full.exists():
            raise FileNotFoundError(f"Test path not found: {raw} (resolved to {full})")
        if full.is_dir():
            for f in sorted(full.rglob("*_test.gd")):
                if f.is_file():
                    add_path(f.relative_to(root).as_posix())
        elif full.is_file():
            add_path(full.relative_to(root).as_posix())
        else:
            raise FileNotFoundError(f"Unsupported test path: {raw}")

    return discovered


def default_unknown_body_for(
    rel: str,
    unknown_body: float = DEFAULT_UNKNOWN_BODY,
    unknown_integration_body: float = DEFAULT_UNKNOWN_INTEGRATION_BODY,
) -> float:
    norm = rel.replace("\\", "/")
    if norm.startswith("tests/integration/") or "/tests/integration/" in norm:
        return unknown_integration_body
    return unknown_body


def build_units(
    root: Path,
    files: list[str],
    times: dict[str, float],
    honor_shards: bool = True,
    boot_secs: float = DEFAULT_BOOT_SECS,
    unknown_body: float = DEFAULT_UNKNOWN_BODY,
    unknown_integration_body: float = DEFAULT_UNKNOWN_INTEGRATION_BODY,
) -> list[TestUnit]:
    units: list[TestUnit] = []
    for rel in files:
        default_body = default_unknown_body_for(rel, unknown_body, unknown_integration_body)
        n_shards = detect_shards(root / rel) if honor_shards else 1
        if n_shards > 1:
            base_rec = times.get(rel)
            for i in range(n_shards):
                shard_spec = f"{i}/{n_shards}"
                key = f"{rel}@{shard_spec}"
                rec = times.get(key)
                if rec is not None:
                    body = max(MIN_BODY_SECS, rec - boot_secs)
                    is_known = True
                elif base_rec is not None:
                    body = max(MIN_BODY_SECS, (base_rec - boot_secs) / n_shards)
                    is_known = True
                else:
                    body = default_body
                    is_known = False
                units.append(
                    TestUnit(
                        key=key,
                        path=rel,
                        shard=shard_spec,
                        recorded_secs=rec,
                        body_secs=body,
                        is_known=is_known,
                    )
                )
        else:
            rec = times.get(rel)
            if rec is not None:
                body = max(MIN_BODY_SECS, rec - boot_secs)
                is_known = True
            else:
                body = default_body
                is_known = False
            units.append(
                TestUnit(
                    key=rel,
                    path=rel,
                    shard=None,
                    recorded_secs=rec,
                    body_secs=body,
                    is_known=is_known,
                )
            )
    return units


def simulate_makespan(buckets: list[Bucket], jobs: int) -> tuple[float, float]:
    if not buckets:
        return (0.0, 0.0)
    n_workers = max(1, min(jobs, len(buckets)))
    workers = [0.0] * n_workers
    for b in sorted(buckets, key=lambda x: x.est_secs, reverse=True):
        idx = min(range(n_workers), key=workers.__getitem__)
        workers[idx] += b.est_secs
    return (max(workers), min(workers))


def _pack_into_m(
    items: list[TestUnit],
    m: int,
    max_per_bucket: int,
    boot_secs: float,
    max_unknown_per_bucket: int = DEFAULT_MAX_UNKNOWN_PER_BUCKET,
) -> list[Bucket]:
    slots: list[list[TestUnit]] = [[] for _ in range(m)]
    loads: list[float] = [boot_secs] * m
    unknowns: list[int] = [0] * m
    for u in items:
        best_idx = -1
        best_key: Optional[tuple[float, int, int]] = None
        for i in range(len(slots)):
            if len(slots[i]) >= max_per_bucket:
                continue
            if not u.is_known and max_unknown_per_bucket > 0 and unknowns[i] >= max_unknown_per_bucket:
                continue
            cand_key = (loads[i], len(slots[i]), i)
            if best_key is None or cand_key < best_key:
                best_key = cand_key
                best_idx = i
        if best_idx < 0:
            # Defensively open a new slot when capacity or unknown-per-bucket cap requires it.
            best_idx = len(slots)
            slots.append([])
            loads.append(boot_secs)
            unknowns.append(0)
        slots[best_idx].append(u)
        loads[best_idx] += u.body_secs
        if not u.is_known:
            unknowns[best_idx] += 1
    result: list[Bucket] = []
    for slot, load in zip(slots, loads):
        if slot:
            result.append(Bucket(index=0, units=slot, est_secs=load, pinned=False, shard=None))
    return result


def _pack_with_cap(
    items: list[TestUnit],
    cap: float,
    max_per_bucket: int,
    boot_secs: float,
    max_unknown_per_bucket: int = DEFAULT_MAX_UNKNOWN_PER_BUCKET,
) -> list[Bucket]:
    buckets: list[Bucket] = []
    unknowns: list[int] = []
    for u in items:
        unit_total = boot_secs + u.body_secs
        if unit_total >= cap:
            buckets.append(Bucket(index=0, units=[u], est_secs=unit_total, pinned=False, shard=None))
            unknowns.append(0 if u.is_known else 1)
            continue
        best_idx = -1
        for i, b in enumerate(buckets):
            if len(b.units) >= max_per_bucket:
                continue
            if not u.is_known and max_unknown_per_bucket > 0 and unknowns[i] >= max_unknown_per_bucket:
                continue
            if b.est_secs + u.body_secs <= cap:
                if best_idx < 0 or (b.est_secs, len(b.units)) < (buckets[best_idx].est_secs, len(buckets[best_idx].units)):
                    best_idx = i
        if best_idx >= 0:
            buckets[best_idx].units.append(u)
            buckets[best_idx].est_secs += u.body_secs
            if not u.is_known:
                unknowns[best_idx] += 1
        else:
            buckets.append(Bucket(index=0, units=[u], est_secs=unit_total, pinned=False, shard=None))
            unknowns.append(0 if u.is_known else 1)
    return buckets


def _finalize_buckets(buckets: list[Bucket]) -> list[Bucket]:
    buckets.sort(key=lambda b: (-b.est_secs, b.units[0].key))
    for idx, b in enumerate(buckets, start=1):
        b.index = idx
    return buckets


def clamp_jobs(requested: int, max_jobs: int = MAX_JOBS) -> int:
    """Clamp requested concurrent worker count into [1, max_jobs]."""
    return max(1, min(requested, max_jobs))


def plan_buckets(
    units: list[TestUnit],
    jobs: int = DEFAULT_JOBS,
    boot_secs: float = DEFAULT_BOOT_SECS,
    max_per_bucket: int = DEFAULT_MAX_PER_BUCKET,
    isolate: bool = False,
    timeout_secs: int = DEFAULT_TIMEOUT,
    max_unknown_per_bucket: int = DEFAULT_MAX_UNKNOWN_PER_BUCKET,
) -> list[Bucket]:
    if not units:
        return []
    jobs = clamp_jobs(jobs)
    max_per_bucket = max(1, max_per_bucket)

    if isolate:
        iso = [
            Bucket(index=0, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
            for u in units
        ]
        return _finalize_buckets(iso)

    sharded = [u for u in units if u.shard is not None]
    packable = [u for u in units if u.shard is None]

    pinned: list[Bucket] = [
        Bucket(index=0, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
        for u in sharded
    ]
    if not packable:
        return _finalize_buckets(pinned)

    k_max = max(1, min(jobs, len(units)))
    total_body = sum(u.body_secs for u in units)
    max_unit_total = max(boot_secs + u.body_secs for u in units)
    ideal_avg = (total_body + k_max * boot_secs) / k_max
    target_makespan = max(max_unit_total, ideal_avg)

    # Pin single packable units that already dominate a worker slot (strictly heavier
    # than the ideal equal-split average and meaningfully above boot overhead).
    remaining: list[TestUnit] = []
    for u in packable:
        unit_total = boot_secs + u.body_secs
        if unit_total >= target_makespan and unit_total > ideal_avg and u.body_secs > boot_secs:
            pinned.append(
                Bucket(index=0, units=[u], est_secs=unit_total, pinned=True, shard=None)
            )
        else:
            remaining.append(u)

    if not remaining:
        return _finalize_buckets(pinned)

    remaining.sort(key=lambda u: (-u.body_secs, u.key))
    unknown_remaining = sum(1 for u in remaining if not u.is_known)
    min_unknown_buckets = (
        math.ceil(unknown_remaining / max_unknown_per_bucket)
        if (max_unknown_per_bucket > 0 and unknown_remaining > 0)
        else 0
    )
    min_needed = max(math.ceil(len(remaining) / max_per_bucket), min_unknown_buckets)
    avail_slots = jobs - len(pinned)
    safe_multi_cap = max(30.0, timeout_secs * 0.75)

    if avail_slots >= min_needed:
        # Regime 1: Single-wave execution (total buckets <= jobs).
        # Evaluate bucket counts m in [min_needed .. min(avail_slots, len(remaining))],
        # penalizing extra boots so tiny files stay packed rather than wasting Godot boots.
        max_m = min(avail_slots, len(remaining))
        boot_penalty = BOOT_PENALTY_FACTOR * boot_secs
        best_tuple: Optional[tuple[float, float, int]] = None
        best_all: list[Bucket] = []
        for m in range(min_needed, max_m + 1):
            cand_pack = _pack_into_m(
                remaining, m, max_per_bucket, boot_secs, max_unknown_per_bucket=max_unknown_per_bucket
            )
            # Reject single-wave plans that create a multi-file bucket near timeout.
            if any(len(b.units) > 1 and b.est_secs > safe_multi_cap for b in cand_pack):
                continue
            cand_all = pinned + cand_pack
            ms, _ = simulate_makespan(cand_all, jobs)
            score = ms + boot_penalty * len(cand_pack)
            key = (round(score, 6), round(ms, 6), len(cand_all))
            if best_tuple is None or key < best_tuple:
                best_tuple = key
                best_all = cand_all
        if best_all:
            return _finalize_buckets(best_all)

    # Regime 2: Multi-wave execution (more buckets than worker slots).
    # Keep multi-file buckets compact (below max_cap) so heavy suites start first as
    # dedicated runs, no multi-file bucket approaches the per-bucket timeout, and small
    # suites amortize boot overhead without creating harmonic tail stragglers.
    if jobs == 1:
        max_cap = safe_multi_cap
    else:
        max_cap = min(timeout_secs * 0.5, max(90.0, target_makespan * 0.25))

    cap_candidates: list[float] = [
        c for c in (15.0, 20.0, 30.0, 40.0, 50.0, 60.0, 75.0, 90.0, 120.0, 150.0, 180.0)
        if c <= max_cap
    ]
    cap_candidates.append(max_cap)
    for div in (4.0, 6.0, 8.0, 12.0):
        c = target_makespan / div
        if boot_secs + MIN_BODY_SECS < c <= max_cap:
            cap_candidates.append(c)

    candidate_plans: list[list[Bucket]] = []
    seen_caps: set[float] = set()
    for cap in cap_candidates:
        r = round(cap, 2)
        if r in seen_caps:
            continue
        seen_caps.add(r)
        candidate_plans.append(
            _pack_with_cap(
                remaining, cap, max_per_bucket, boot_secs, max_unknown_per_bucket=max_unknown_per_bucket
            )
        )

    best_r2_key: Optional[tuple[float, float, int]] = None
    best_r2_all: list[Bucket] = []
    for cand_pack in candidate_plans:
        cand_all = pinned + cand_pack
        ms, _ = simulate_makespan(cand_all, jobs)
        total_cpu = sum(b.est_secs for b in cand_all)
        score = ms + 0.005 * total_cpu
        key = (round(score, 6), round(ms, 6), len(cand_all))
        if best_r2_key is None or key < best_r2_key:
            best_r2_key = key
            best_r2_all = cand_all

    return _finalize_buckets(best_r2_all)


def parse_elapsed_secs(text: str) -> Optional[float]:
    matches = ELAPSED_TOKEN_RE.findall(text)
    if not matches:
        return None
    total = 0.0
    for num_str, unit in matches:
        n = int(num_str)
        if unit == "h":
            total += n * 3600.0
        elif unit == "min":
            total += n * 60.0
        elif unit == "s":
            total += float(n)
        elif unit == "ms":
            total += n / 1000.0
    return total


def parse_gdunit_output(
    raw_output: str,
    bucket: Bucket,
    returncode: int,
    timed_out: bool,
    wall_secs: float,
    log_path: str,
) -> BucketResult:
    clean = strip_ansi(raw_output)
    lines = clean.splitlines()

    suite_results: dict[str, SuiteResult] = {}
    current_suite: Optional[str] = None
    summary_match: Optional[re.Match[str]] = None
    summary_line = ""
    no_tests_found = False

    for line in lines:
        if "No test cases found" in line:
            no_tests_found = True

        m_suite = RUN_SUITE_RE.search(line)
        if m_suite:
            s = m_suite.group(1)
            if s.startswith("res://"):
                s = s[len("res://") :]
            current_suite = s.replace("\\", "/")
            continue

        m_stats = SUITE_STATS_RE.search(line)
        if m_stats and current_suite is not None:
            suite_results[current_suite] = SuiteResult(
                path=current_suite,
                cases=int(m_stats.group(1)),
                errors=int(m_stats.group(2)),
                failures=int(m_stats.group(3)),
                flaky=int(m_stats.group(4)),
                skipped=int(m_stats.group(5)),
                orphans=int(m_stats.group(6)),
                status=m_stats.group(7).strip(),
                elapsed_secs=parse_elapsed_secs(m_stats.group(8)),
            )
            continue

        m_sum = OVERALL_SUMMARY_RE.search(line)
        if m_sum:
            summary_match = m_sum
            summary_line = line.strip()

    has_summary = summary_match is not None
    if summary_match:
        cases = int(summary_match.group(1))
        errors = int(summary_match.group(2))
        failures = int(summary_match.group(3))
        flaky = int(summary_match.group(4))
        skipped = int(summary_match.group(5))
        orphans = int(summary_match.group(6))
    else:
        cases = sum(sr.cases for sr in suite_results.values())
        errors = sum(sr.errors for sr in suite_results.values())
        failures = sum(sr.failures for sr in suite_results.values())
        flaky = sum(sr.flaky for sr in suite_results.values())
        skipped = sum(sr.skipped for sr in suite_results.values())
        orphans = sum(sr.orphans for sr in suite_results.values())

    if timed_out:
        passed = False
    elif no_tests_found and returncode == 0 and not has_summary:
        passed = True
    else:
        passed = returncode == 0 and has_summary and errors == 0 and failures == 0

    failure_lines: list[str] = []
    if not passed:
        for line in lines:
            if NOISE_LINE_RE.search(line):
                continue
            if FAILURE_DETAIL_RE.search(line):
                failure_lines.append(line.rstrip())
                if len(failure_lines) >= 30:
                    break
        if not failure_lines:
            tail = [ln.rstrip() for ln in lines if ln.strip() and not NOISE_LINE_RE.search(ln)]
            failure_lines = tail[-15:]

    return BucketResult(
        bucket=bucket,
        returncode=returncode,
        timed_out=timed_out,
        wall_secs=wall_secs,
        cases=cases,
        errors=errors,
        failures=failures,
        flaky=flaky,
        skipped=skipped,
        orphans=orphans,
        has_summary=has_summary,
        no_tests_found=no_tests_found,
        summary_line=summary_line,
        suite_results=suite_results,
        failure_lines=failure_lines,
        log_path=log_path,
        passed=passed,
    )


def format_bucket_files(bucket: Bucket, max_names: int = 3) -> str:
    keys = [u.key for u in bucket.units]
    if len(keys) <= max_names:
        return ", ".join(keys)
    shown = ", ".join(keys[:max_names])
    return f"{shown} (+{len(keys) - max_names} more)"


def print_plan(
    units: list[TestUnit],
    buckets: list[Bucket],
    jobs: int,
    boot_secs: float,
    max_per_bucket: int,
    isolate: bool,
) -> None:
    eff_jobs = max(1, min(jobs, len(buckets)))
    packed_ms, packed_min = simulate_makespan(buckets, eff_jobs)
    iso_buckets = [
        Bucket(index=i + 1, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
        for i, u in enumerate(units)
    ]
    iso_ms, _ = simulate_makespan(iso_buckets, max(1, min(jobs, len(iso_buckets))))
    packed_cpu = sum(b.est_secs for b in buckets)
    iso_cpu = sum(b.est_secs for b in iso_buckets)
    serial_single_proc = boot_secs + sum(u.body_secs for u in units)
    known_count = sum(1 for u in units if u.is_known)
    unknown_count = len(units) - known_count

    mode = "isolate (1 unit/process)" if isolate else f"balanced (max {max_per_bucket}/bucket)"
    print(f"== Plan: {len(units)} units -> {len(buckets)} buckets | jobs={eff_jobs} | {mode} ==")
    print(
        f"   timings: {known_count} known, {unknown_count} unrecorded | "
        f"boot={boot_secs:.1f}s | est makespan={packed_ms:.1f}s (min worker {packed_min:.1f}s)"
    )
    print(
        f"   vs 1-per-file: est makespan={iso_ms:.1f}s (wall saved {iso_ms - packed_ms:+.1f}s, "
        f"boot CPU saved {iso_cpu - packed_cpu:+.1f}s, {len(units) - len(buckets)} fewer Godot boots)"
    )
    print(
        f"   vs serial (1 proc): {serial_single_proc:.1f}s "
        f"(est speedup {serial_single_proc / packed_ms:.2f}x)"
        if packed_ms > 0
        else "   vs serial: 0.0s"
    )
    for b in buckets:
        tag = "[shard]" if b.shard else ("[pinned]" if b.pinned else "        ")
        count_lbl = f"{len(b.units):2d} file " if len(b.units) == 1 else f"{len(b.units):2d} files"
        print(f"  B{b.index:02d}  est {b.est_secs:6.1f}s  ({count_lbl})  {tag}  {format_bucket_files(b, max_names=2)}")
        if len(buckets) <= 20 and len(b.units) > 2:
            for u in b.units:
                known_mark = "" if u.is_known else " [new]"
                print(f"        - {u.key} (body {u.body_secs:.1f}s{known_mark})")


def build_godot_command(
    godot_console: str,
    bucket: Bucket,
    report_dir_arg: str,
) -> list[str]:
    cmd = [
        godot_console,
        "--headless",
        "--path",
        ".",
        "-s",
        "-d",
        "--remote-debug",
        "tcp://127.0.0.1:0",
        "res://addons/gdUnit4/bin/GdUnitCmdTool.gd",
    ]
    for u in bucket.units:
        cmd.extend(["-a", f"res://{u.path}"])
    cmd.extend(["-rd", report_dir_arg, "--ignoreHeadlessMode"])
    return cmd


def run_bucket(
    bucket: Bucket,
    root: Path,
    godot_console: str,
    log_dir: Path,
    report_base_arg: str,
    timeout_secs: int,
) -> BucketResult:
    log_path = log_dir / f"bucket_{bucket.index:02d}.log"
    report_dir_arg = f"{report_base_arg}/b{bucket.index:02d}"
    cmd = build_godot_command(godot_console, bucket, report_dir_arg)

    env = os.environ.copy()
    if bucket.shard is not None:
        env["TEST_SHARD"] = bucket.shard
    else:
        env.pop("TEST_SHARD", None)

    t0 = time.monotonic()
    timed_out = False
    returncode = 0
    with log_path.open("wb") as log_fh:
        proc = subprocess.Popen(
            cmd,
            cwd=str(root),
            env=env,
            stdout=log_fh,
            stderr=subprocess.STDOUT,
        )
        try:
            returncode = proc.wait(timeout=timeout_secs)
        except subprocess.TimeoutExpired:
            timed_out = True
            returncode = 124
            proc.kill()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
    wall_secs = time.monotonic() - t0
    raw_output = log_path.read_text(encoding="utf-8", errors="replace")
    return parse_gdunit_output(
        raw_output=raw_output,
        bucket=bucket,
        returncode=returncode,
        timed_out=timed_out,
        wall_secs=wall_secs,
        log_path=str(log_path),
    )


def run_import_step(root: Path, godot_console: str, timeout_secs: int) -> int:
    print("== running godot --headless --path . --import ==", flush=True)
    t0 = time.monotonic()
    res = subprocess.run(
        [godot_console, "--headless", "--path", ".", "--import"],
        cwd=str(root),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.STDOUT,
        timeout=min(timeout_secs, 300),
    )
    print(f"   import finished in {time.monotonic() - t0:.1f}s (exit {res.returncode})", flush=True)
    return res.returncode


def run_selftest() -> int:
    failures: list[str] = []

    def check(cond: bool, msg: str) -> None:
        if not cond:
            failures.append(msg)

    # 1. Discovery, path normalization, deduplication, and shard expansion
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_selftest_") as td:
        root = Path(td)
        (root / "tests/unit/a").mkdir(parents=True)
        (root / "tests/unit/b").mkdir(parents=True)
        (root / "tests/parity").mkdir(parents=True)
        (root / "tests/unit/a/alpha_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        (root / "tests/unit/a/helper.gd").write_text("extends RefCounted\n", encoding="utf-8")
        (root / "tests/unit/b/beta_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        (root / "tests/parity/shard_test.gd").write_text(
            "extends GdUnitTestSuite\n## test-shards: 3\n", encoding="utf-8"
        )

        # Normalize res://, backslashes, duplicates
        files = discover_test_files(
            root,
            ["res://tests/unit/a/", r"tests\unit\a\alpha_test.gd", "tests/parity/shard_test.gd"],
            run_all=False,
        )
        check(
            files == ["tests/unit/a/alpha_test.gd", "tests/parity/shard_test.gd"],
            f"discovery/dedup failed: {files}",
        )

        all_files = discover_test_files(root, [], run_all=True)
        check(
            all_files
            == [
                "tests/unit/a/alpha_test.gd",
                "tests/unit/b/beta_test.gd",
                "tests/parity/shard_test.gd",
            ],
            f"--all discovery failed: {all_files}",
        )

        # Shard expansion ON vs OFF
        times_map = {
            "tests/unit/a/alpha_test.gd": 5.0,
            "tests/parity/shard_test.gd@0/3": 30.0,
            "tests/parity/shard_test.gd@1/3": 25.0,
            "tests/parity/shard_test.gd@2/3": 20.0,
        }
        units_sharded = build_units(root, all_files, times_map, honor_shards=True, boot_secs=3.5, unknown_body=15.0)
        check(len(units_sharded) == 5, f"expected 5 units with shards, got {len(units_sharded)}")
        beta_u = [u for u in units_sharded if u.path.endswith("beta_test.gd")][0]
        check(not beta_u.is_known and beta_u.body_secs == 15.0, f"unknown file handling failed: {beta_u}")

        units_noshard = build_units(root, all_files, times_map, honor_shards=False)
        check(len(units_noshard) == 3, f"expected 3 units with --no-shards, got {len(units_noshard)}")

        # Sharded units must stay dedicated (never merged with other files)
        plan_sharded = plan_buckets(units_sharded, jobs=4, boot_secs=3.5)
        for b in plan_sharded:
            if any(u.shard is not None for u in b.units):
                check(len(b.units) == 1 and b.shard is not None, f"sharded unit merged: {b}")

        # Atomic save/load round-trip
        tsv = root / "reports/test-times.tsv"
        save_test_times_atomic(tsv, {"tests/unit/a/alpha_test.gd": 7, "tests/unit/b/beta_test.gd": 12})
        save_test_times_atomic(tsv, {"tests/unit/a/alpha_test.gd": 9})
        reloaded = load_test_times(tsv)
        check(
            reloaded == {"tests/unit/a/alpha_test.gd": 9.0, "tests/unit/b/beta_test.gd": 12.0},
            f"atomic save/reload failed: {reloaded}",
        )

    # 2. Boot-overhead amortization: 3 tiny files should stay in 1 bucket (not waste 3 boots)
    tiny_units = [
        TestUnit(f"t{i}.gd", f"t{i}.gd", None, 4.0, 0.5, True)
        for i in range(3)
    ]
    tiny_buckets = plan_buckets(tiny_units, jobs=4, boot_secs=3.5)
    check(len(tiny_buckets) == 1, f"expected 1 bucket for 3 tiny files, got {len(tiny_buckets)}")

    # 3. Medium files: 20 x 4.0s-body files at jobs=8 should spread cleanly across buckets
    med_units = [
        TestUnit(f"m{i:02d}.gd", f"m{i:02d}.gd", None, 7.5, 4.0, True)
        for i in range(20)
    ]
    med_buckets = plan_buckets(med_units, jobs=8, boot_secs=3.5)
    check(6 <= len(med_buckets) <= 8, f"expected 6..8 buckets for 20x4s files, got {len(med_buckets)}")
    med_ms, _ = simulate_makespan(med_buckets, 8)
    check(med_ms <= 16.0, f"expected <=16s makespan for 20x4s @8 jobs, got {med_ms}")

    # 4. Heavy outlier + small files: outlier pinned, small files packed without wasting boots
    skewed = [TestUnit("heavy.gd", "heavy.gd", None, 103.5, 100.0, True)] + [
        TestUnit(f"small{i}.gd", f"small{i}.gd", None, 5.5, 2.0, True) for i in range(5)
    ]
    skew_buckets = plan_buckets(skewed, jobs=4, boot_secs=3.5)
    check(len(skew_buckets) == 2, f"expected 2 buckets for 1 heavy + 5 tiny, got {len(skew_buckets)}")
    check(skew_buckets[0].units[0].key == "heavy.gd", "heaviest bucket must launch first (LPT)")

    # 5. Isolate mode: 1 unit per bucket, LPT ordered
    iso_buckets = plan_buckets(skewed, jobs=4, boot_secs=3.5, isolate=True)
    check(len(iso_buckets) == 6, f"isolate expected 6 buckets, got {len(iso_buckets)}")
    check(iso_buckets[0].units[0].key == "heavy.gd", "isolate must still be LPT-ordered")

    # 6. Multi-wave packing (max_per_bucket respected, beats 1-per-file makespan)
    many_units = [TestUnit(f"big{i}.gd", f"big{i}.gd", None, 80.0 - i * 5, 76.5 - i * 5, True) for i in range(10)] + [
        TestUnit(f"fast{i:03d}.gd", f"fast{i:03d}.gd", None, 5.0, 1.5, True) for i in range(100)
    ]
    many_buckets = plan_buckets(many_units, jobs=6, boot_secs=3.5, max_per_bucket=12, timeout_secs=600)
    check(all(len(b.units) <= 12 for b in many_buckets), "max_per_bucket=12 violated")
    check(
        all(len(b.units) == 1 or b.est_secs <= 450.0 for b in many_buckets),
        "multi-file bucket approached timeout cap",
    )
    many_ms, _ = simulate_makespan(many_buckets, 6)
    iso_many_ms, _ = simulate_makespan(plan_buckets(many_units, jobs=6, boot_secs=3.5, isolate=True), 6)
    check(many_ms < iso_many_ms, f"packed ({many_ms:.1f}s) should beat 1-per-file ({iso_many_ms:.1f}s)")

    # 7. Unknown file starts early relative to fast known files
    mix = [
        TestUnit("fast.gd", "fast.gd", None, 4.0, 0.5, True),
        TestUnit("unknown.gd", "unknown.gd", None, None, 15.0, False),
    ]
    mix_buckets = plan_buckets(mix, jobs=2, boot_secs=3.5, isolate=True)
    check(mix_buckets[0].units[0].key == "unknown.gd", "unknown file should start before fast known file")

    # 8. Elapsed time parsing
    check(abs((parse_elapsed_secs("456ms") or 0) - 0.456) < 1e-6, "ms parse failed")
    check(abs((parse_elapsed_secs("12s 345ms") or 0) - 12.345) < 1e-6, "s ms parse failed")
    check(abs((parse_elapsed_secs("2min 3s 4ms") or 0) - 123.004) < 1e-6, "min s ms parse failed")
    check(abs((parse_elapsed_secs("1h 1min 1s 500ms") or 0) - 3661.5) < 1e-6, "h min s ms parse failed")

    # 9. GdUnit4 log parsing: passing multi-suite, failing suite, orphans exit 101, no tests found
    sample_pass = (
        "\x1b[36mRun Test Suite: res://tests/unit/a/alpha_test.gd\x1b[0m\n"
        "Statistics: 4 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 1s 250ms\n"
        "Run Test Suite: res://tests/unit/b/beta_test.gd\n"
        "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 500ms\n"
        "\x1b[34mOverall Summary:\x1b[0m 7 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
    )
    b_dummy = Bucket(1, [TestUnit("tests/unit/a/alpha_test.gd", "tests/unit/a/alpha_test.gd", None, 5.0, 1.5, True)], 5.0)
    res_pass = parse_gdunit_output(sample_pass, b_dummy, 0, False, 5.2, "dummy.log")
    check(res_pass.passed and res_pass.cases == 7, f"pass parse failed: {res_pass}")
    check(
        "tests/unit/a/alpha_test.gd" in res_pass.suite_results
        and abs((res_pass.suite_results["tests/unit/a/alpha_test.gd"].elapsed_secs or 0) - 1.25) < 1e-6,
        f"per-suite timing parse failed: {res_pass.suite_results}",
    )

    sample_fail = (
        "ERROR: remote port number must be between 1 and 65535\n"
        "Run Test Suite: res://tests/unit/a/alpha_test.gd\n"
        "    res://tests/unit/a/alpha_test.gd > test_math FAILED 12ms\n"
        "    Expecting: '4' but was '5'\n"
        "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 20ms\n"
        "Overall Summary: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
    )
    res_fail = parse_gdunit_output(sample_fail, b_dummy, 100, False, 4.1, "dummy.log")
    check(not res_fail.passed and res_fail.failures == 1, f"fail parse failed: {res_fail}")
    check(
        any("test_math FAILED" in ln for ln in res_fail.failure_lines)
        and not any("remote port number" in ln for ln in res_fail.failure_lines),
        f"failure detail filtering failed: {res_fail.failure_lines}",
    )

    res_orphan = parse_gdunit_output(sample_pass, b_dummy, 101, False, 5.0, "dummy.log")
    check(not res_orphan.passed, "non-zero exit code (101 orphans) must fail bucket")

    res_notests = parse_gdunit_output("No test cases found, abort test run!\nExit code: 0\n", b_dummy, 0, False, 3.0, "dummy.log")
    check(res_notests.no_tests_found and res_notests.passed and res_notests.cases == 0, f"no-tests parse failed: {res_notests}")

    # 10. MSYS path normalization
    check(
        normalize_godot_path("/c/Godot/Godot_v4.7.1-stable_win64_console.exe", is_windows=True)
        == "C:/Godot/Godot_v4.7.1-stable_win64_console.exe",
        "MSYS drive path conversion failed",
    )

    # 11. Unrecorded integration files get higher default body and cap at max_unknown_per_bucket=1
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_int_") as td2:
        root2 = Path(td2)
        (root2 / "tests/unit/u").mkdir(parents=True)
        (root2 / "tests/integration/i").mkdir(parents=True)
        (root2 / "tests/unit/u/u_new_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        for idx_i in range(3):
            (root2 / f"tests/integration/i/int_{idx_i}_test.gd").write_text(
                "extends GdUnitTestSuite\n", encoding="utf-8"
            )
        int_files = discover_test_files(root2, [], run_all=True)
        int_units = build_units(root2, int_files, {}, honor_shards=True, boot_secs=3.5)
        u_unit = [u for u in int_units if u.path.startswith("tests/unit/")][0]
        i_units = [u for u in int_units if u.path.startswith("tests/integration/")]
        check(
            u_unit.body_secs == DEFAULT_UNKNOWN_BODY,
            f"unrecorded unit body expected {DEFAULT_UNKNOWN_BODY}, got {u_unit.body_secs}",
        )
        check(
            all(u.body_secs == DEFAULT_UNKNOWN_INTEGRATION_BODY for u in i_units),
            f"unrecorded integration body expected {DEFAULT_UNKNOWN_INTEGRATION_BODY}, got {[u.body_secs for u in i_units]}",
        )
        # Regime 1 (jobs=4): 3 unknown integration + 1 unknown unit -> at most 1 unknown per bucket
        b_r1 = plan_buckets(int_units, jobs=4, boot_secs=3.5, max_unknown_per_bucket=1)
        check(
            all(sum(1 for u in b.units if not u.is_known) <= 1 for b in b_r1),
            f"Regime 1 co-packed >1 unrecorded unit in one bucket: {b_r1}",
        )
        # Regime 2 (jobs=2, multi-wave with known fast units): still at most 1 unknown per bucket
        known_fast = [
            TestUnit(f"tests/unit/u/k{k}.gd", f"tests/unit/u/k{k}.gd", None, 5.0, 1.5, True)
            for k in range(10)
        ]
        b_r2 = plan_buckets(i_units + known_fast, jobs=2, boot_secs=3.5, max_unknown_per_bucket=1)
        check(
            all(sum(1 for u in b.units if not u.is_known) <= 1 for b in b_r2),
            f"Regime 2 co-packed >1 unrecorded unit in one bucket: {b_r2}",
        )

        # 12. Auto-prune superseded unsharded entries + --prune-stale missing/mismatched shards
        (root2 / "tests/parity").mkdir(parents=True)
        (root2 / "tests/parity/sharded_test.gd").write_text(
            "extends GdUnitTestSuite\n## test-shards: 2\n", encoding="utf-8"
        )
        tsv2 = root2 / "reports/test-times.tsv"
        save_test_times_atomic(
            tsv2,
            {
                "tests/parity/sharded_test.gd": 100,
                "tests/unit/u/u_new_test.gd": 10,
                "tests/unit/u/deleted_test.gd": 15,
            },
            prune_superseded=False,
        )
        pruned_auto = save_test_times_atomic(
            tsv2,
            {
                "tests/parity/sharded_test.gd@0/2": 45,
                "tests/parity/sharded_test.gd@1/2": 40,
            },
            prune_superseded=True,
        )
        check(
            pruned_auto == ["tests/parity/sharded_test.gd"],
            f"auto-prune superseded failed: {pruned_auto}",
        )
        after_auto = load_test_times(tsv2)
        check(
            "tests/parity/sharded_test.gd" not in after_auto
            and "tests/parity/sharded_test.gd@0/2" in after_auto
            and "tests/unit/u/deleted_test.gd" in after_auto,
            f"unexpected keys after auto-prune: {after_auto}",
        )
        pruned_stale = save_test_times_atomic(tsv2, {}, prune_superseded=True, root=root2, prune_missing=True)
        check(
            "tests/unit/u/deleted_test.gd" in pruned_stale,
            f"prune_missing failed to remove deleted file: {pruned_stale}",
        )
        after_stale = load_test_times(tsv2)
        check(
            "tests/unit/u/deleted_test.gd" not in after_stale
            and "tests/unit/u/u_new_test.gd" in after_stale
            and "tests/parity/sharded_test.gd@0/2" in after_stale,
            f"unexpected keys after --prune-stale: {after_stale}",
        )

    # 13. Hard concurrency cap (MAX_JOBS = 8)
    check(DEFAULT_JOBS == 8, f"expected DEFAULT_JOBS == 8, got {DEFAULT_JOBS}")
    check(MAX_JOBS == 8, f"expected MAX_JOBS == 8, got {MAX_JOBS}")
    check(clamp_jobs(10) == 8, f"expected clamp_jobs(10) == 8, got {clamp_jobs(10)}")
    check(clamp_jobs(0) == 1, f"expected clamp_jobs(0) == 1, got {clamp_jobs(0)}")
    clamped_buckets = plan_buckets(med_units, jobs=16, boot_secs=3.5)
    check(
        1 <= len(clamped_buckets) <= MAX_JOBS,
        f"expected plan_buckets(jobs=16) to clamp to <= {MAX_JOBS} buckets, got {len(clamped_buckets)}",
    )

    if failures:
        print(f"SELFTEST FAILED ({len(failures)} failures):")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("SELFTEST PASSED (all checks ok)")
    return 0


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Boot-aware LPT load-balanced GdUnit4 test runner.",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Test files or directories (relative or res:// prefixed).",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Discover all *_test.gd under tests/unit, tests/integration, and tests/parity.",
    )
    parser.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=DEFAULT_JOBS,
        help="Maximum concurrent Godot worker processes (max: 8).",
    )
    parser.add_argument(
        "--isolate",
        action="store_true",
        help="Disable multi-file packing (1 unit per Godot process, LPT-ordered).",
    )
    parser.add_argument(
        "--no-shards",
        action="store_true",
        help="Ignore '## test-shards: N' annotations.",
    )
    parser.add_argument(
        "--import",
        dest="run_import",
        action="store_true",
        help="Run 'godot --headless --path . --import' before tests (auto-enabled if .godot/ is missing).",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=DEFAULT_TIMEOUT,
        help="Per-bucket timeout in seconds.",
    )
    parser.add_argument(
        "--godot",
        default=None,
        help="Path to Godot console executable (overrides GODOT_CONSOLE env).",
    )
    parser.add_argument(
        "--plan",
        "--dry-run",
        dest="dry_run",
        action="store_true",
        help="Print balanced worker bucket plan and exit 0 without running Godot.",
    )
    parser.add_argument(
        "--record-times",
        action="store_true",
        help="Atomically update reports/test-times.tsv with measured suite timings (auto-prunes superseded unsharded keys).",
    )
    parser.add_argument(
        "--prune-stale",
        action="store_true",
        help="Prune stale entries (missing files, outdated shard counts, and unsharded keys superseded by @i/N shards) from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--max-per-bucket",
        type=int,
        default=DEFAULT_MAX_PER_BUCKET,
        help="Maximum test files packed into a single bucket.",
    )
    parser.add_argument(
        "--max-unknown-per-bucket",
        type=int,
        default=DEFAULT_MAX_UNKNOWN_PER_BUCKET,
        help="Maximum unrecorded test files allowed in a single bucket (<=0 disables cap).",
    )
    parser.add_argument(
        "--boot-secs",
        type=float,
        default=DEFAULT_BOOT_SECS,
        help="Estimated Godot process boot overhead in seconds.",
    )
    parser.add_argument(
        "--unknown-secs",
        type=float,
        default=DEFAULT_UNKNOWN_BODY,
        help="Conservative body time estimate (s) for non-integration files missing from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--unknown-integration-secs",
        type=float,
        default=DEFAULT_UNKNOWN_INTEGRATION_BODY,
        help="Conservative body time estimate (s) for tests/integration/ files missing from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--keep-logs",
        action="store_true",
        help="Retain temporary bucket logs and GdUnit4 report directories after exit.",
    )
    parser.add_argument(
        "--selftest",
        action="store_true",
        help="Run built-in pure-Python unit tests and exit.",
    )
    return parser.parse_args(argv)


def main(argv: Optional[list[str]] = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)

    if args.selftest:
        return run_selftest()

    root = Path(__file__).resolve().parent.parent
    times_path = root / TIMES_REL_PATH

    if args.prune_stale and not args.all and not args.paths:
        pruned = save_test_times_atomic(times_path, {}, prune_superseded=True, root=root, prune_missing=True)
        print(f"Pruned {len(pruned)} stale timing entry(s) from {TIMES_REL_PATH}.")
        for k in pruned:
            print(f"  - {k}")
        return 0

    if not args.all and not args.paths:
        print("Error: specify one or more test paths, --all, --prune-stale, or --selftest.", file=sys.stderr)
        return 2

    try:
        files = discover_test_files(root, args.paths, run_all=args.all)
    except FileNotFoundError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 2

    if not files:
        print("Error: no *_test.gd files matched the given targets.", file=sys.stderr)
        return 2

    times = load_test_times(times_path)
    units = build_units(
        root=root,
        files=files,
        times=times,
        honor_shards=not args.no_shards,
        boot_secs=args.boot_secs,
        unknown_body=args.unknown_secs,
        unknown_integration_body=args.unknown_integration_secs,
    )
    if args.jobs > MAX_JOBS:
        print(f"Notice: clamping --jobs {args.jobs} to maximum {MAX_JOBS}.", file=sys.stderr)
    requested_jobs = clamp_jobs(args.jobs)
    eff_jobs = max(1, min(requested_jobs, len(units)))
    buckets = plan_buckets(
        units=units,
        jobs=eff_jobs,
        boot_secs=args.boot_secs,
        max_per_bucket=args.max_per_bucket,
        isolate=args.isolate,
        timeout_secs=args.timeout,
        max_unknown_per_bucket=args.max_unknown_per_bucket,
    )
    eff_jobs = max(1, min(eff_jobs, len(buckets)))

    if args.dry_run:
        print_plan(units, buckets, eff_jobs, args.boot_secs, args.max_per_bucket, args.isolate)
        return 0

    godot_console = resolve_godot_console(args.godot)
    if args.run_import or not (root / ".godot").is_dir():
        rc = run_import_step(root, godot_console, args.timeout)
        if rc != 0:
            print(f"Error: godot --import failed with exit code {rc}", file=sys.stderr)
            return rc

    run_id = f"{os.getpid()}_{uuid.uuid4().hex[:8]}"
    tmp_dir = Path(tempfile.mkdtemp(prefix="gdunit_bal_"))
    tmp_posix = tmp_dir.as_posix()
    repo_report_dir: Optional[Path] = None
    if tmp_posix.startswith("/"):
        # GdUnitFileAccess.make_qualified_path rewrites leading '/' into 'res:/', so on
        # POSIX pass a unique relative path under gitignored reports/ and remove on exit.
        report_base_arg = f"reports/.bal_{run_id}"
        repo_report_dir = root / report_base_arg
    else:
        report_base_arg = f"{tmp_posix}/rd"

    est_ms, _ = simulate_makespan(buckets, eff_jobs)
    mode_lbl = "isolate" if args.isolate else f"balanced(max={args.max_per_bucket})"
    print(
        f"== Running {len(units)} units in {len(buckets)} buckets "
        f"(jobs={eff_jobs}, {mode_lbl}, est {est_ms:.1f}s) ==",
        flush=True,
    )

    t_start = time.monotonic()
    results: list[BucketResult] = []
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=eff_jobs) as pool:
            futures = [
                pool.submit(
                    run_bucket,
                    bucket,
                    root,
                    godot_console,
                    tmp_dir,
                    report_base_arg,
                    args.timeout,
                )
                for bucket in buckets
            ]
            for fut in concurrent.futures.as_completed(futures):
                res = fut.result()
                results.append(res)
                b = res.bucket
                n_files = len(b.units)
                file_lbl = "1 file" if n_files == 1 else f"{n_files} files"
                if res.no_tests_found and res.passed and not res.has_summary:
                    print(
                        f"skip    B{b.index:02d}  ({file_lbl}, 0 cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s)  "
                        f"[{format_bucket_files(b)}] (no gdUnit tests)",
                        flush=True,
                    )
                elif res.passed:
                    print(
                        f"ok      B{b.index:02d}  ({file_lbl}, {res.cases} cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s)  "
                        f"[{format_bucket_files(b)}]",
                        flush=True,
                    )
                else:
                    reason_parts: list[str] = []
                    if res.timed_out:
                        reason_parts.append(f"TIMEOUT>{args.timeout}s")
                    else:
                        reason_parts.append(f"exit={res.returncode}")
                    if res.has_summary:
                        reason_parts.append(f"{res.errors} err | {res.failures} fail")
                        if res.orphans > 0:
                            reason_parts.append(f"{res.orphans} orphans")
                    else:
                        reason_parts.append("no summary")
                    reason = ", ".join(reason_parts)
                    print(
                        f"FAILED  B{b.index:02d}  ({file_lbl}, {res.cases} cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s, {reason})  "
                        f"[{format_bucket_files(b)}]",
                        flush=True,
                    )
                    for fl in res.failure_lines:
                        print(f"        {fl}", flush=True)
                    if n_files > 1:
                        failing_paths = [
                            p
                            for p, sr in res.suite_results.items()
                            if sr.errors > 0 or sr.failures > 0 or sr.orphans > 0
                        ]
                        repro_paths = failing_paths if failing_paths else [u.path for u in b.units]
                        print(
                            f"        hint: re-run isolated with: python -I tools/run-tests-balanced.py "
                            f"--isolate {' '.join(repro_paths)}",
                            flush=True,
                        )
    finally:
        if args.keep_logs:
            print(f"   logs kept at: {tmp_dir}", flush=True)
            if repo_report_dir is not None and repo_report_dir.exists():
                print(f"   reports kept at: {repo_report_dir}", flush=True)
        else:
            shutil.rmtree(tmp_dir, ignore_errors=True)
            if repo_report_dir is not None and repo_report_dir.exists():
                shutil.rmtree(repo_report_dir, ignore_errors=True)

    wall_total = time.monotonic() - t_start
    total_cases = sum(r.cases for r in results)
    total_errors = sum(r.errors for r in results)
    total_failures = sum(r.failures for r in results)
    bucket_sum = sum(r.wall_secs for r in results)
    speedup = (bucket_sum / wall_total) if wall_total > 0 else 1.0
    slowest = max(results, key=lambda r: r.wall_secs) if results else None
    failed_buckets = [r for r in results if not r.passed]

    all_skipped = len(results) > 0 and total_cases == 0 and all(r.no_tests_found for r in results)
    overall_ok = (len(failed_buckets) == 0) and (len(results) == len(buckets)) and not all_skipped

    if args.record_times or args.prune_stale:
        updates: dict[str, int] = {}
        if args.record_times:
            for res in results:
                if res.timed_out:
                    continue
                b = res.bucket
                if len(b.units) == 1:
                    if res.has_summary or res.passed:
                        updates[b.units[0].key] = max(1, round(res.wall_secs))
                else:
                    for u in b.units:
                        sr = res.suite_results.get(u.path)
                        if sr is not None and sr.elapsed_secs is not None:
                            updates[u.key] = max(1, round(args.boot_secs + sr.elapsed_secs))
        if updates or args.prune_stale:
            pruned = save_test_times_atomic(
                times_path,
                updates,
                prune_superseded=True,
                root=root,
                prune_missing=args.prune_stale,
            )
            if updates:
                print(f"   recorded {len(updates)} suite timing(s) to {TIMES_REL_PATH}", flush=True)
            if pruned:
                print(f"   pruned {len(pruned)} stale timing entry(s) from {TIMES_REL_PATH}", flush=True)

    status_word = "PASS" if overall_ok else "FAIL"
    slowest_desc = (
        f"B{slowest.bucket.index:02d} {slowest.wall_secs:.1f}s ({format_bucket_files(slowest.bucket, max_names=1)})"
        if slowest
        else "n/a"
    )
    extra = ""
    if all_skipped:
        extra = " | ERROR: 0 test cases executed across all buckets"
    elif failed_buckets:
        extra = f" | {len(failed_buckets)}/{len(buckets)} buckets failed ({total_errors} err, {total_failures} fail)"
    print(
        f"== {status_word}: {total_cases} cases across {len(units)} units in {len(buckets)} buckets "
        f"(jobs={eff_jobs}) | wall {wall_total:.1f}s | serial-sum {bucket_sum:.1f}s | "
        f"speedup {speedup:.2f}x | slowest {slowest_desc}{extra} ==",
        flush=True,
    )
    return 0 if overall_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
