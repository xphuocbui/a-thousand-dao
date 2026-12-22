#!/usr/bin/env python3
"""Parallel seed-sharded orchestrator for `tools/qa/fuzz_session.gd`.

Splits `[0 .. seeds - 1]` evenly across 4-8 concurrent workers via `--seed-start`
and `--seed-count` (with isolated per-worker `APPDATA`/`LOCALAPPDATA`), aggregates
all `FUZZ_DONE` stats, action distributions, and anomalies, prints a consolidated
summary, and optionally writes merged JSON.

Usage:
  python -I tools/qa/run_fuzz_parallel.py --seeds 20 --turns 130 --jobs 4
  python -I tools/qa/run_fuzz_parallel.py --godot build/qa/TenThousandDaosQA.exe --seeds 20 --jobs 6 --out-json reports/fuzz.json
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFAULT_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
FUZZ_SCRIPT = "res://tools/qa/fuzz_session.gd"

RE_FUZZ_DONE = re.compile(
    r"FUZZ_DONE\s+elapsed_ms=(\d+)\s+seeds=(\d+)\s+turns=(\d+)\s+"
    r"roundtrips_dict=(\d+)\s+roundtrips_disk=(\d+)\s+followups=(\d+)\s+"
    r"successions=(\d+)\s+deaths=(\d+)\s+bt=(\d+)/(\d+)\s+"
    r"max_money_gap=([0-9eE+\-.]+)\s+anomalies=(\d+)"
)
RE_FUZZ_DIAG = re.compile(
    r"FUZZ_DIAG\s+seed_start=(\d+)\s+seed_count=(\d+)\s+"
    r"money_checks_run=(\d+)\s+money_checks_skipped=(\d+)"
)
RE_FUZZ_ACTIONS = re.compile(r"FUZZ_ACTIONS\s+(.*)")
RE_FUZZ_ANOMALY = re.compile(r"FUZZ_ANOMALY\s+(.*)")


def _detect_exe_mode(godot_path: str, explicit: str) -> str:
    if explicit != "auto":
        return explicit
    return "editor" if "godot" in pathlib.Path(godot_path).name.lower() else "export"


def _compute_shards(total_seeds: int, jobs: int) -> list[tuple[int, int]]:
    n_workers = max(1, min(total_seeds, jobs))
    base, rem = divmod(total_seeds, n_workers)
    shards: list[tuple[int, int]] = []
    cur = 0
    for idx in range(n_workers):
        cnt = base + (1 if idx < rem else 0)
        if cnt > 0:
            shards.append((cur, cnt))
            cur += cnt
    return shards


def _run_shard(
    shard_idx: int,
    seed_start: int,
    seed_count: int,
    turns: int,
    succession_count: int,
    fast_money_check: bool,
    godot_path: str,
    exe_mode: str,
    work_root: pathlib.Path,
    timeout_s: int,
) -> dict[str, Any]:
    sdir = work_root / f"shard_{shard_idx}"
    appdata = sdir / "appdata"
    localappdata = sdir / "localappdata"
    xdg_data = sdir / "xdg_data"
    xdg_config = sdir / "xdg_config"
    appdata.mkdir(parents=True, exist_ok=True)
    localappdata.mkdir(parents=True, exist_ok=True)
    xdg_data.mkdir(parents=True, exist_ok=True)
    xdg_config.mkdir(parents=True, exist_ok=True)

    if exe_mode == "editor":
        cmd = [godot_path, "--headless", "--path", str(REPO_ROOT), "-s", FUZZ_SCRIPT, "--"]
    else:
        cmd = [godot_path, "--headless", "--", "--headless-qa=fuzz_session"]
    cmd.extend([
        "--seed-start", str(seed_start),
        "--seed-count", str(seed_count),
        "--turns", str(turns),
        "--succession-count", str(succession_count),
    ])
    if fast_money_check:
        cmd.append("--fast-money-check")

    env = os.environ.copy()
    env["APPDATA"] = str(appdata)
    env["LOCALAPPDATA"] = str(localappdata)
    env["XDG_DATA_HOME"] = str(xdg_data)
    env["XDG_CONFIG_HOME"] = str(xdg_config)

    t0 = time.monotonic()
    timed_out = False
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(REPO_ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout_s,
        )
        rc = proc.returncode
        stdout = proc.stdout
        stderr = proc.stderr
    except subprocess.TimeoutExpired as exc:
        timed_out = True
        rc = 124
        stdout = (exc.stdout or "") if isinstance(exc.stdout, str) else (exc.stdout or b"").decode("utf-8", errors="replace")
        stderr = (exc.stderr or "") if isinstance(exc.stderr, str) else (exc.stderr or b"").decode("utf-8", errors="replace")
    wall_s = round(time.monotonic() - t0, 2)

    combined = stdout + "\n" + stderr
    m_done = RE_FUZZ_DONE.search(combined)
    m_diag = RE_FUZZ_DIAG.search(combined)
    m_acts = RE_FUZZ_ACTIONS.search(combined)

    parsed: dict[str, Any] = {}
    if m_done:
        parsed = {
            "elapsed_ms": int(m_done.group(1)),
            "seeds_run": int(m_done.group(2)),
            "turns_executed": int(m_done.group(3)),
            "roundtrips_dict": int(m_done.group(4)),
            "roundtrips_disk": int(m_done.group(5)),
            "deterministic_followups": int(m_done.group(6)),
            "successions_tested": int(m_done.group(7)),
            "deaths_observed": int(m_done.group(8)),
            "breakthroughs_succeeded": int(m_done.group(9)),
            "breakthroughs_attempted": int(m_done.group(10)),
            "max_money_gap": float(m_done.group(11)),
            "anomalies_count": int(m_done.group(12)),
        }
    if m_diag:
        parsed["money_checks_run"] = int(m_diag.group(3))
        parsed["money_checks_skipped"] = int(m_diag.group(4))

    actions: dict[str, int] = {}
    if m_acts:
        for tok in m_acts.group(1).split(","):
            tok = tok.strip()
            if "=" in tok:
                k, v = tok.split("=", 1)
                if v.strip().isdigit():
                    actions[k.strip()] = int(v.strip())

    anomalies: list[str] = []
    lines = combined.splitlines()
    for i, ln in enumerate(lines):
        m_a = RE_FUZZ_ANOMALY.search(ln)
        if m_a:
            entry = m_a.group(1).strip()
            if i + 1 < len(lines) and lines[i + 1].strip().startswith("REPRO_TAIL:"):
                entry += " | " + lines[i + 1].strip()
            anomalies.append(entry)

    parse_err = "" if m_done else "missing FUZZ_DONE summary line"
    tail = [ln for ln in lines if ln.strip()][-20:] if (rc != 0 or parse_err) else []
    return {
        "shard_idx": shard_idx,
        "seed_start": seed_start,
        "seed_count": seed_count,
        "exit_code": rc,
        "timed_out": timed_out,
        "wall_s": wall_s,
        "parse_error": parse_err,
        "stats": parsed,
        "actions": actions,
        "anomalies": anomalies,
        "log_tail": tail,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Shard fuzz_session.gd across parallel workers.")
    parser.add_argument("--seeds", type=int, default=20, help="Total seeds to fuzz (default: 20)")
    parser.add_argument("--turns", type=int, default=130, help="Turns per seed (default: 130)")
    parser.add_argument("--jobs", type=int, default=4, help="Max concurrent workers (1..8, default: 4)")
    parser.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable or exported QA exe")
    parser.add_argument("--exe-mode", choices=["auto", "editor", "export"], default="auto")
    parser.add_argument("--fast-money-check", action="store_true", help="Opt-in: skip redundant MoneyLedger checks on unchanged turns")
    parser.add_argument("--timeout-s", type=int, default=900, help="Per-shard timeout in seconds")
    parser.add_argument("--out-json", default="", help="Optional path to write merged JSON summary")
    args = parser.parse_args(argv)

    total_seeds = max(1, args.seeds)
    turns = max(10, args.turns)
    max_workers = max(1, min(8, args.jobs))
    shards = _compute_shards(total_seeds, max_workers)
    exe_mode = _detect_exe_mode(args.godot, args.exe_mode)
    shard0_successions = 1 if total_seeds <= 3 else 3

    t0 = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="ttd_fuzz_par_") as td:
        work_root = pathlib.Path(td)
        by_idx: dict[int, dict[str, Any]] = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(shards)) as pool:
            futs = {
                pool.submit(
                    _run_shard,
                    idx,
                    s_start,
                    s_count,
                    turns,
                    shard0_successions if idx == 0 else 0,
                    args.fast_money_check,
                    args.godot,
                    exe_mode,
                    work_root,
                    args.timeout_s,
                ): idx
                for idx, (s_start, s_count) in enumerate(shards)
            }
            for fut in concurrent.futures.as_completed(futs):
                res = fut.result()
                by_idx[res["shard_idx"]] = res
                st = res["stats"]
                print(
                    f"[fuzz-par] shard {res['shard_idx']} [{res['seed_start']}..{res['seed_start'] + res['seed_count'] - 1}] "
                    f"rc={res['exit_code']} wall={res['wall_s']:>5.1f}s turns={st.get('turns_executed', 0)} "
                    f"anomalies={st.get('anomalies_count', '?')}",
                    flush=True,
                )

    results = [by_idx[i] for i in range(len(shards))]
    total_wall_s = round(time.monotonic() - t0, 2)

    agg_int_keys = (
        "seeds_run",
        "turns_executed",
        "roundtrips_dict",
        "roundtrips_disk",
        "deterministic_followups",
        "successions_tested",
        "deaths_observed",
        "breakthroughs_succeeded",
        "breakthroughs_attempted",
        "anomalies_count",
        "money_checks_run",
        "money_checks_skipped",
    )
    totals = {k: sum(int((r["stats"] or {}).get(k, 0)) for r in results) for k in agg_int_keys}
    max_money_gap = max((float((r["stats"] or {}).get("max_money_gap", 0.0)) for r in results), default=0.0)
    merged_actions: dict[str, int] = {}
    all_anomalies: list[str] = []
    for r in results:
        for k, v in (r["actions"] or {}).items():
            merged_actions[k] = merged_actions.get(k, 0) + int(v)
        all_anomalies.extend(r["anomalies"] or [])

    print(
        f"\nFUZZ_PARALLEL_DONE wall_s={total_wall_s:.2f} shards={len(results)} "
        f"seeds={totals['seeds_run']} turns={totals['turns_executed']} "
        f"roundtrips_dict={totals['roundtrips_dict']} roundtrips_disk={totals['roundtrips_disk']} "
        f"followups={totals['deterministic_followups']} successions={totals['successions_tested']} "
        f"deaths={totals['deaths_observed']} bt={totals['breakthroughs_succeeded']}/{totals['breakthroughs_attempted']} "
        f"max_money_gap={max_money_gap:.6f} money_checks={totals['money_checks_run']}/{totals['money_checks_run'] + totals['money_checks_skipped']} "
        f"anomalies={len(all_anomalies)}"
    )
    if merged_actions:
        act_str = ", ".join(f"{k}={merged_actions[k]}" for k in sorted(merged_actions))
        print(f"FUZZ_PARALLEL_ACTIONS {act_str}")
    for i, a in enumerate(all_anomalies, 1):
        print(f"  [ANOMALY #{i}] {a}")
    for r in results:
        if r["log_tail"]:
            print(f"\n--- Error tail for shard {r['shard_idx']} (rc={r['exit_code']}, err={r['parse_error']}) ---")
            for ln in r["log_tail"]:
                print("  " + ln)

    merged = {
        "probe": "run_fuzz_parallel",
        "godot": args.godot,
        "exe_mode": exe_mode,
        "total_wall_s": total_wall_s,
        "shards_count": len(results),
        "totals": totals,
        "max_money_gap": max_money_gap,
        "actions": merged_actions,
        "anomalies": all_anomalies,
        "shards": results,
    }
    if args.out_json:
        out_p = pathlib.Path(args.out_json)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(json.dumps(merged, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[fuzz-par] merged JSON written to {out_p}")

    failed_shards = [r["shard_idx"] for r in results if r["exit_code"] != 0 or r["parse_error"]]
    return 0 if (not failed_shards and not all_anomalies and totals["anomalies_count"] == 0) else 1


if __name__ == "__main__":
    raise SystemExit(main())
