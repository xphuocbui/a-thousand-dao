#!/usr/bin/env python3
"""4-way parallel launcher for `tools/qa/phase4_gate2_soak.gd --god-rollback-soak`.

Stdlib-only (`python -I` safe). Runs the 4 rollback sweeps in parallel across
distinct processes with isolated `APPDATA`/`LOCALAPPDATA`/`XDG_*` and distinct
`--cp-dir` per worker, then merges them cleanly into the exact
`cycle12-god-rollback-soak.json` schema.

Default sweeps:
  1. early_s11      (seed=11, warmup=8,   replay=8)
  2. early_s23      (seed=23, warmup=8,   replay=8)
  3. early_s37      (seed=37, warmup=8,   replay=8)
  4. late_y1380_s11 (seed=11, warmup=720, replay=8)

Usage:
  python -I tools/qa/run_god_rollback_parallel.py
  python -I tools/qa/run_god_rollback_parallel.py --out-json production/qa/reports/cycle12-god-rollback-soak.json
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFAULT_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
SOAK_SCRIPT = "res://tools/qa/phase4_gate2_soak.gd"
DEFAULT_OUT_JSON = "production/qa/reports/cycle12-god-rollback-soak.json"
DEFAULT_CP_DIR = "user://phase4_gate2_god_rb_tmp"


@dataclasses.dataclass(frozen=True)
class SweepJob:
    tag: str
    seed: int
    warmup_seasons: int
    replay_seasons: int
    cp_dir: str


def _git_output(args: list[str], fallback: str) -> str:
    try:
        proc = subprocess.run(
            ["git", *args],
            cwd=str(REPO_ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
        )
        if proc.returncode == 0:
            val = proc.stdout.strip()
            if val:
                return val
    except Exception:
        pass
    return fallback


def _detect_exe_mode(godot_path: str, explicit: str) -> str:
    if explicit != "auto":
        return explicit
    return "editor" if "godot" in pathlib.Path(godot_path).name.lower() else "export"


def _build_jobs(args: argparse.Namespace) -> list[SweepJob]:
    seeds = [int(s.strip()) for s in args.seeds.split(",") if s.strip()]
    if not seeds:
        seeds = [11, 23, 37]
    base_cp = args.cp_dir.rstrip("/")
    jobs: list[SweepJob] = []
    for sv in seeds:
        tag = f"early_s{sv}"
        jobs.append(
            SweepJob(
                tag=tag,
                seed=sv,
                warmup_seasons=args.warmup_seasons,
                replay_seasons=args.replay_seasons,
                cp_dir=f"{base_cp}_{tag}",
            )
        )
    if args.late_seasons > 0:
        late_tag = f"late_y1380_s{args.late_seed}"
        jobs.append(
            SweepJob(
                tag=late_tag,
                seed=args.late_seed,
                warmup_seasons=args.late_seasons,
                replay_seasons=args.replay_seasons,
                cp_dir=f"{base_cp}_{late_tag}",
            )
        )
    return jobs


def _build_cmd(
    godot_path: str,
    exe_mode: str,
    job: SweepJob,
    out_json_path: pathlib.Path,
    data_dir: str,
) -> list[str]:
    if exe_mode == "editor":
        cmd = [godot_path, "--headless", "--quit", "--path", str(REPO_ROOT), "-s", SOAK_SCRIPT, "--"]
    else:
        cmd = [godot_path, "--headless", "--", "--headless-qa=phase4_soak"]
    cmd.extend(
        [
            "--god-rollback-soak",
            "--god-rollback-seeds",
            str(job.seed),
            "--god-rollback-warmup-seasons",
            str(job.warmup_seasons),
            "--god-rollback-late-seasons",
            "0",
            "--god-rollback-replay-seasons",
            str(job.replay_seasons),
            "--god-rollback-tag",
            job.tag,
            "--cp-dir",
            job.cp_dir,
            "--out-json",
            out_json_path.as_posix(),
            "--data-dir",
            data_dir,
        ]
    )
    return cmd


def _run_one_sweep(
    job: SweepJob,
    godot_path: str,
    exe_mode: str,
    work_root: pathlib.Path,
    rating_threads: int,
    data_dir: str,
    timeout_s: int,
) -> dict[str, Any]:
    job_dir = work_root / job.tag
    appdata = job_dir / "appdata"
    localappdata = job_dir / "localappdata"
    xdg_data = job_dir / "xdg_data"
    xdg_config = job_dir / "xdg_config"
    for d in (appdata, localappdata, xdg_data, xdg_config):
        d.mkdir(parents=True, exist_ok=True)
    out_json_path = job_dir / f"{job.tag}.json"

    env = os.environ.copy()
    env["APPDATA"] = str(appdata)
    env["LOCALAPPDATA"] = str(localappdata)
    env["XDG_DATA_HOME"] = str(xdg_data)
    env["XDG_CONFIG_HOME"] = str(xdg_config)
    if rating_threads > 0:
        env["TTD_RATING_THREADS"] = str(rating_threads)
    else:
        env.pop("TTD_RATING_THREADS", None)
    env["OMP_NUM_THREADS"] = "1"

    cmd = _build_cmd(godot_path, exe_mode, job, out_json_path, data_dir)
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

    data: dict[str, Any] = {}
    parse_err = ""
    if out_json_path.is_file():
        try:
            data = json.loads(out_json_path.read_text(encoding="utf-8"))
        except Exception as exc:
            parse_err = str(exc)
    else:
        parse_err = f"missing output JSON: {out_json_path}"

    tail_lines = [ln for ln in (stdout + "\n" + stderr).splitlines() if ln.strip()][-20:]
    return {
        "tag": job.tag,
        "seed": job.seed,
        "warmup_seasons": job.warmup_seasons,
        "exit_code": rc,
        "timed_out": timed_out,
        "proc_wall_s": wall_s,
        "parse_error": parse_err,
        "report": data,
        "log_tail": tail_lines if (rc != 0 or parse_err) else [],
    }


def _extract_sweep_dict(worker_res: dict[str, Any]) -> dict[str, Any]:
    rep = worker_res.get("report") or {}
    sweeps = rep.get("sweeps")
    if isinstance(sweeps, list) and sweeps and isinstance(sweeps[0], dict):
        sw = dict(sweeps[0])
    elif isinstance(rep, dict) and rep:
        sw = dict(rep)
    else:
        sw = {
            "seed": worker_res["seed"],
            "warmup_seasons": worker_res["warmup_seasons"],
            "all_ok": False,
            "decrees_count": 0,
            "expected_decrees_count": 25,
            "missing_ops": [],
            "story_seeds_count": 0,
            "expected_story_seeds_count": 10,
            "total_entries_count": 0,
            "max_money_gap_abs": 0.0,
            "money_gap_max_abs": 0.0,
            "max_orphaned_ripples": 0,
            "wall_s": worker_res["proc_wall_s"],
            "per_decree": [],
            "per_story_seed": [],
            "batch_sequence": {},
            "slot_eviction": {},
            "error": worker_res["parse_error"] or f"exit_code={worker_res['exit_code']}",
        }
    sw["tag"] = worker_res["tag"]
    if worker_res["exit_code"] != 0 or worker_res["parse_error"]:
        sw["all_ok"] = False
    return sw


_GAP_FIELDS = (
    "money_gap_abs",
    "money_gap_max_abs",
    "money_gap_after_replay",
    "money_gap_after_rollback",
    "money_gap_after_run1",
    "explicit_rollback_money_gap_abs",
)


def _scan_dict_max_gap(d: Any) -> float:
    if not isinstance(d, dict):
        return 0.0
    mx = 0.0
    for k in _GAP_FIELDS:
        v = d.get(k)
        if isinstance(v, (int, float)) and not isinstance(v, bool):
            mx = max(mx, abs(float(v)))
    return mx


def _scan_sweep_max_money_gap(sw: dict[str, Any]) -> float:
    mx = 0.0
    for k in ("max_money_gap_abs", "money_gap_max_abs"):
        v = sw.get(k)
        if isinstance(v, (int, float)) and not isinstance(v, bool):
            mx = max(mx, abs(float(v)))
    for arr_key in ("per_decree", "per_story_seed"):
        arr = sw.get(arr_key)
        if isinstance(arr, list):
            for entry in arr:
                mx = max(mx, _scan_dict_max_gap(entry))
    for dict_key in ("batch_sequence", "slot_eviction"):
        mx = max(mx, _scan_dict_max_gap(sw.get(dict_key)))
    return mx


def merge_sweep_reports(
    ordered_worker_results: list[dict[str, Any]],
    seeds_tested: list[int],
    late_seasons: int,
    late_seed: int,
    replay_seasons: int,
    total_wall_s: float,
) -> dict[str, Any]:
    sweeps: list[dict[str, Any]] = []
    all_ok = True
    max_gap = 0.0
    max_orphans = 0
    for wr in ordered_worker_results:
        sw = _extract_sweep_dict(wr)
        sw_gap = _scan_sweep_max_money_gap(sw)
        sw["max_money_gap_abs"] = sw_gap
        sw["money_gap_max_abs"] = sw_gap
        sweeps.append(sw)
        if not bool(sw.get("all_ok", False)):
            all_ok = False
        max_gap = max(max_gap, sw_gap)
        max_orphans = max(max_orphans, int(sw.get("max_orphaned_ripples", 0)))

    primary: dict[str, Any] = sweeps[0] if sweeps else {}
    return {
        "probe": "god_rollback_soak",
        "git_branch": _git_output(["rev-parse", "--abbrev-ref", "HEAD"], "unknown"),
        "git_head": _git_output(["rev-parse", "HEAD"], "unknown"),
        "git_write_tree": _git_output(["write-tree"], "unknown"),
        "git_short_commit": _git_output(["rev-parse", "--short", "HEAD"], "working-tree"),
        "seed": int(primary.get("seed", seeds_tested[0] if seeds_tested else 11)),
        "seeds_tested": list(seeds_tested),
        "late_game_warmup_seasons": late_seasons,
        "late_game_seed": late_seed,
        "sweeps_count": len(sweeps),
        "replay_seasons": replay_seasons,
        "all_ok": all_ok,
        "decrees_count": int(primary.get("decrees_count", 0)),
        "expected_decrees_count": int(primary.get("expected_decrees_count", 0)),
        "missing_ops": list(primary.get("missing_ops", [])),
        "story_seeds_count": int(primary.get("story_seeds_count", 0)),
        "expected_story_seeds_count": int(primary.get("expected_story_seeds_count", 0)),
        "total_entries_count": int(primary.get("total_entries_count", 0)),
        "max_money_gap_abs": max_gap,
        "money_gap_max_abs": max_gap,
        "max_orphaned_ripples": max_orphans,
        "wall_s": round(total_wall_s, 2),
        "per_decree": list(primary.get("per_decree", [])),
        "per_story_seed": list(primary.get("per_story_seed", [])),
        "batch_sequence": dict(primary.get("batch_sequence", {})),
        "slot_eviction": dict(primary.get("slot_eviction", {})),
        "sweeps": sweeps,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run all 4 God Mode rollback soak sweeps in parallel.")
    parser.add_argument("--seeds", default="11,23,37", help="Comma-separated early seeds (default: 11,23,37)")
    parser.add_argument("--warmup-seasons", type=int, default=8, help="Early sweep warmup seasons (default: 8)")
    parser.add_argument("--late-seasons", type=int, default=720, help="Late-game warmup seasons (0 to disable; default: 720)")
    parser.add_argument("--late-seed", type=int, default=11, help="Late-game seed (default: 11)")
    parser.add_argument("--replay-seasons", type=int, default=8, help="Replay seasons per decree/seed (default: 8)")
    parser.add_argument("--cp-dir", default=DEFAULT_CP_DIR, help="Base user:// checkpoint dir prefix (isolated per worker)")
    parser.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable or exported QA exe")
    parser.add_argument("--exe-mode", choices=["auto", "editor", "export"], default="auto")
    parser.add_argument("--jobs", type=int, default=4, help="Max concurrent processes (default: 4)")
    parser.add_argument("--rating-threads", type=int, default=0, help="Cap TTD_RATING_THREADS per worker (0 = auto cpu // workers)")
    parser.add_argument("--data-dir", default="res://assets/data")
    parser.add_argument("--timeout-s", type=int, default=3600, help="Per-worker timeout in seconds (default: 3600)")
    parser.add_argument("--out-json", default=DEFAULT_OUT_JSON, help=f"Merged output JSON path (default: {DEFAULT_OUT_JSON})")
    args = parser.parse_args(argv)

    jobs = _build_jobs(args)
    if not jobs:
        print("ERROR: no rollback sweep jobs configured", file=sys.stderr)
        return 2

    seeds_tested = [int(s.strip()) for s in args.seeds.split(",") if s.strip()] or [11, 23, 37]
    cpu_n = max(1, os.cpu_count() or 4)
    max_workers = max(1, min(len(jobs), args.jobs if args.jobs > 0 else len(jobs)))
    rating_threads = args.rating_threads if args.rating_threads > 0 else max(1, cpu_n // max_workers)
    exe_mode = _detect_exe_mode(args.godot, args.exe_mode)

    t0 = time.monotonic()
    print(
        f"[god-rb-par] launching {len(jobs)} sweeps (max_workers={max_workers}, TTD_RATING_THREADS={rating_threads}, exe_mode={exe_mode})",
        flush=True,
    )
    results_by_tag: dict[str, dict[str, Any]] = {}
    with tempfile.TemporaryDirectory(prefix="ttd_god_rb_par_") as td:
        work_root = pathlib.Path(td)
        with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
            futs = {
                pool.submit(
                    _run_one_sweep,
                    job,
                    args.godot,
                    exe_mode,
                    work_root,
                    rating_threads,
                    args.data_dir,
                    args.timeout_s,
                ): job
                for job in jobs
            }
            for fut in concurrent.futures.as_completed(futs):
                res = fut.result()
                results_by_tag[res["tag"]] = res
                sw_ok = bool((res.get("report") or {}).get("all_ok", False)) and res["exit_code"] == 0 and not res["parse_error"]
                print(
                    f"[god-rb-par] finished {res['tag']} rc={res['exit_code']} all_ok={sw_ok} "
                    f"wall={res['proc_wall_s']:.2f}s err={res['parse_error'] or 'none'}",
                    flush=True,
                )

    ordered = [results_by_tag[j.tag] for j in jobs]
    total_wall_s = time.monotonic() - t0
    merged = merge_sweep_reports(
        ordered_worker_results=ordered,
        seeds_tested=seeds_tested,
        late_seasons=args.late_seasons,
        late_seed=args.late_seed,
        replay_seasons=args.replay_seasons,
        total_wall_s=total_wall_s,
    )

    out_p = pathlib.Path(args.out_json)
    if not out_p.is_absolute():
        out_p = (REPO_ROOT / out_p).resolve()
    out_p.parent.mkdir(parents=True, exist_ok=True)
    out_p.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(
        f"\n=== God Rollback Parallel Summary (branch={merged['git_branch']}, sweeps={merged['sweeps_count']}, all_ok={merged['all_ok']}, max_gap={merged['max_money_gap_abs']:.2e}, wall={merged['wall_s']:.2f}s) ==="
    )
    for sw in merged["sweeps"]:
        failed = [
            f"{e.get('kind')}:{e.get('label')}({e.get('apply_reason') or e.get('replay_reason') or 'fail'})"
            for e in (list(sw.get("per_decree", [])) + list(sw.get("per_story_seed", [])))
            if not bool(e.get("ok", False))
        ]
        print(
            f"  {sw['tag']:<16} seed={sw.get('seed')} warmup={sw.get('warmup_seasons')} "
            f"all_ok={sw.get('all_ok')} decrees={sw.get('decrees_count')}/{sw.get('expected_decrees_count')} "
            f"seeds={sw.get('story_seeds_count')}/{sw.get('expected_story_seeds_count')} "
            f"wall={sw.get('wall_s')}s" + (f" FAILED={failed}" if failed else "")
        )
    for r in ordered:
        if r["log_tail"]:
            print(f"\n--- Error tail for {r['tag']} (rc={r['exit_code']}) ---")
            for ln in r["log_tail"]:
                print("  " + ln)
    print(f"[god-rb-par] merged JSON written to {out_p}")
    return 0 if bool(merged["all_ok"]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
