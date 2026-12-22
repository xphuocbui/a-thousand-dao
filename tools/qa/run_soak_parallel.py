#!/usr/bin/env python3
"""Parallel multi-seed / multi-mode soak orchestrator for `tools/qa/phase4_gate2_soak.gd`.

Stdlib-only (`python -I` safe). Supports presets (`gate2`, `pr-fast`) or custom
seed/mode matrices, caps `TTD_RATING_THREADS` cleanly across concurrent workers,
isolates per-worker `APPDATA`/`LOCALAPPDATA` and `--keep-save-dir`, prints a
consolidated side-by-side summary table, and writes merged JSON when requested.

Usage:
  python -I tools/qa/run_soak_parallel.py --preset gate2 --out-json reports/soak/gate2.json
  python -I tools/qa/run_soak_parallel.py --preset pr-fast --godot build/qa/TenThousandDaosQA.exe
  python -I tools/qa/run_soak_parallel.py --seeds 11,23 --modes observer,mortal --seasons 800 --ratings off
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DEFAULT_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
SOAK_SCRIPT = "res://tools/qa/phase4_gate2_soak.gd"
DEFAULT_KEEP_SAVE_DIR = (REPO_ROOT / "reports" / "soak" / "kept_saves").as_posix()


@dataclasses.dataclass(frozen=True)
class SoakJob:
    name: str
    seed: int
    start_mode: str
    seasons: int
    ratings: str
    save_checkpoints: str
    release_smoke: bool = False
    smoke_mode: str = ""
    warmup: int = 0
    keep_save_at: int = -1
    section_breakdown: bool = False


def _detect_exe_mode(godot_path: str, explicit: str) -> str:
    if explicit != "auto":
        return explicit
    low = pathlib.Path(godot_path).name.lower()
    if "godot" in low:
        return "editor"
    return "export"


def _build_jobs(args: argparse.Namespace) -> list[SoakJob]:
    if args.preset == "gate2":
        ckpts = args.save_checkpoints if args.save_checkpoints is not None else "0,240,400,800"
        seasons = args.seasons if args.seasons is not None else 800
        ratings = args.ratings if args.ratings is not None else "on"
        return [
            SoakJob("obs_s11", 11, "observer", seasons, ratings, ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("obs_s23", 23, "observer", seasons, ratings, ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("mortal_s11", 11, "mortal", seasons, ratings, ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("mortal_s23", 23, "mortal", seasons, ratings, ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
        ]
    if args.preset == "pr-fast":
        ckpts = args.save_checkpoints if args.save_checkpoints is not None else "0,800"
        seasons = args.seasons if args.seasons is not None else 800
        return [
            SoakJob("obs_s11_off", 11, "observer", seasons, "off", ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("obs_s23_off", 23, "observer", seasons, "off", ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("mortal_s11_off", 11, "mortal", seasons, "off", ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("mortal_s23_off", 23, "mortal", seasons, "off", ckpts, keep_save_at=args.keep_save_at, section_breakdown=args.section_breakdown),
            SoakJob("ac_og_25_s11", 11, "observer", 40, "on", "none", release_smoke=True, smoke_mode="ac_og_25", warmup=0),
        ]

    seeds = [int(s.strip()) for s in args.seeds.split(",") if s.strip()]
    modes = [m.strip().lower() for m in args.modes.split(",") if m.strip()]
    seasons = args.seasons if args.seasons is not None else 800
    ratings = args.ratings if args.ratings is not None else "on"
    ckpts = args.save_checkpoints if args.save_checkpoints is not None else "0,240,400,800"
    jobs: list[SoakJob] = []
    for mode in modes:
        for seed in seeds:
            name = f"{mode}_s{seed}"
            jobs.append(
                SoakJob(
                    name=name,
                    seed=seed,
                    start_mode=mode,
                    seasons=seasons,
                    ratings=ratings,
                    save_checkpoints=ckpts,
                    keep_save_at=args.keep_save_at,
                    section_breakdown=args.section_breakdown,
                )
            )
    return jobs


def _build_cmd(
    godot_path: str,
    exe_mode: str,
    job: SoakJob,
    out_json_path: pathlib.Path,
    keep_save_dir: str,
    data_dir: str,
) -> list[str]:
    if exe_mode == "editor":
        cmd = [godot_path, "--headless", "--quit", "--path", str(REPO_ROOT), "-s", SOAK_SCRIPT, "--"]
    else:
        cmd = [godot_path, "--headless", "--", "--headless-qa=phase4_soak"]

    if job.release_smoke:
        cmd.extend([
            "--release-smoke",
            "--smoke-mode", job.smoke_mode or "ac_og_25",
            "--seed", str(job.seed),
            "--seasons", str(job.seasons),
            "--warmup", str(job.warmup),
            "--out-json", out_json_path.as_posix(),
            "--data-dir", data_dir,
        ])
        return cmd

    cmd.extend([
        "--seed", str(job.seed),
        "--start-mode", job.start_mode,
        "--seasons", str(job.seasons),
        "--ratings", job.ratings,
        "--save-checkpoints", job.save_checkpoints,
        "--keep-save-at", str(job.keep_save_at),
        "--keep-save-dir", keep_save_dir,
        "--out-json", out_json_path.as_posix(),
        "--data-dir", data_dir,
    ])
    if job.section_breakdown:
        cmd.append("--section-breakdown")
    return cmd


def _run_one_job(
    job: SoakJob,
    godot_path: str,
    exe_mode: str,
    work_root: pathlib.Path,
    keep_save_base: str,
    rating_threads: int,
    data_dir: str,
    timeout_s: int,
) -> dict[str, Any]:
    job_dir = work_root / job.name
    appdata = job_dir / "appdata"
    localappdata = job_dir / "localappdata"
    xdg_data = job_dir / "xdg_data"
    xdg_config = job_dir / "xdg_config"
    appdata.mkdir(parents=True, exist_ok=True)
    localappdata.mkdir(parents=True, exist_ok=True)
    xdg_data.mkdir(parents=True, exist_ok=True)
    xdg_config.mkdir(parents=True, exist_ok=True)
    out_json_path = job_dir / f"{job.name}.json"

    effective_keep_base = keep_save_base or DEFAULT_KEEP_SAVE_DIR
    if effective_keep_base.startswith("user://"):
        keep_save_dir = f"{effective_keep_base.rstrip('/')}/{job.name}"
    else:
        base_path = pathlib.Path(effective_keep_base)
        if not base_path.is_absolute():
            base_path = (REPO_ROOT / base_path).resolve()
        keep_path = base_path / job.name
        if job.keep_save_at >= 0:
            keep_path.mkdir(parents=True, exist_ok=True)
        keep_save_dir = keep_path.as_posix()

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

    cmd = _build_cmd(godot_path, exe_mode, job, out_json_path, keep_save_dir, data_dir)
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

    tail_lines = [ln for ln in (stdout + "\n" + stderr).splitlines() if ln.strip()][-15:]
    return {
        "name": job.name,
        "seed": job.seed,
        "start_mode": job.start_mode,
        "ratings": job.ratings,
        "seasons": job.seasons,
        "release_smoke": job.release_smoke,
        "smoke_mode": job.smoke_mode,
        "exit_code": rc,
        "timed_out": timed_out,
        "proc_wall_s": wall_s,
        "rating_threads_env": rating_threads,
        "parse_error": parse_err,
        "report": data,
        "log_tail": tail_lines if (rc != 0 or parse_err) else [],
    }


def _last_ckpt(report: dict[str, Any]) -> dict[str, Any]:
    ckpts = report.get("save_checkpoints") or {}
    if not isinstance(ckpts, dict) or not ckpts:
        return {}
    best_k = max(ckpts.keys(), key=lambda k: int((ckpts[k] or {}).get("season", -1)))
    val = ckpts.get(best_k)
    return val if isinstance(val, dict) else {}


def _print_summary(results: list[dict[str, Any]], total_wall_s: float, rating_threads: int) -> None:
    soak_rows = [r for r in results if not r["release_smoke"]]
    smoke_rows = [r for r in results if r["release_smoke"]]

    print(f"\n=== Parallel Soak Summary (jobs={len(results)}, total_wall={total_wall_s:.2f}s, TTD_RATING_THREADS={rating_threads}) ===")
    if soak_rows:
        hdr = (
            f"{'Job':<15} {'Mode/Seed':<11} {'Rat':<4} {'RC':>3} {'Wall':>7} "
            f"{'WG':>6} {'Tick':>7} {'RatOth':>7} {'Ckpt':>6} {'Harn':>6} "
            f"{'TickMs':>7} {'S8.3':>6} {'Arcs':>9} {'Gh':>3} {'Inv':>3} "
            f"{'GapMax':>9} {'SaveMiB':>8} {'LoadS':>6}"
        )
        print(hdr)
        print("-" * len(hdr))
        for r in soak_rows:
            rep = r["report"] or {}
            wb = rep.get("wall_breakdown_s") or {}
            perf = rep.get("performance") or {}
            arcs = rep.get("arcs_concurrency") or {}
            ast = arcs.get("active_stats") or {}
            cen = rep.get("census") or {}
            gt = cen.get("ghost_text") or {}
            ckpt = _last_ckpt(rep)
            arc_rng = f"{ast.get('min', '-')}/{ast.get('max', '-')}"
            print(
                f"{r['name']:<15} {r['start_mode'][:3]}/{r['seed']:<7} {r['ratings']:<4} "
                f"{r['exit_code']:>3} {r['proc_wall_s']:>6.1f}s "
                f"{float(wb.get('worldgen_s', rep.get('worldgen_s', 0.0))):>5.1f}s "
                f"{float(wb.get('ticker_s', rep.get('ticker_s', 0.0))):>6.1f}s "
                f"{float(wb.get('ratings_other_s', rep.get('ratings_other_s', 0.0))):>6.1f}s "
                f"{float(wb.get('save_ckpt_s', rep.get('save_ckpt_s', 0.0))):>5.1f}s "
                f"{float(wb.get('harness_s', rep.get('harness_s', 0.0))):>5.1f}s "
                f"{float((perf.get('world_ticker_total_ms') or {}).get('mean', 0.0)):>7.1f} "
                f"{float((perf.get('s8_3_agency_ms') or {}).get('mean', 0.0)):>6.2f} "
                f"{arc_rng:>9} "
                f"{int(gt.get('violations', -1)):>3} "
                f"{int(arcs.get('invariant_violations', -1)):>3} "
                f"{float(cen.get('money_gap_max_abs', -1.0)):>9.2e} "
                f"{float(ckpt.get('utf8_mib', 0.0)):>8.2f} "
                f"{float(ckpt.get('load_s', 0.0)):>6.3f}"
            )

    for r in smoke_rows:
        rep = r["report"] or {}
        ac = rep.get("ac_og_25") or {}
        print(
            f"\n[AC-OG-25] {r['name']} rc={r['exit_code']} wall={r['proc_wall_s']:.1f}s "
            f"throughput={ac.get('observer_seasons_per_s', '?')} s/s "
            f"(pass>=4.5: {ac.get('pass_throughput_ge_4_5', '?')}) | "
            f"overlap={ac.get('top50_overlap', '?')}/{ac.get('top50_size', 50)} "
            f"(pass>=42: {ac.get('pass_overlap_ge_42', '?')}) | "
            f"contender_strides={ac.get('contender_entered_strides', '?')} "
            f"(pass<=2: {ac.get('pass_contender_le_2_strides', '?')})"
        )

    for r in results:
        if r["log_tail"]:
            print(f"\n--- Error tail for {r['name']} (rc={r['exit_code']}, err={r['parse_error']}) ---")
            for ln in r["log_tail"]:
                print("  " + ln)


def _has_strict_violation(results: list[dict[str, Any]]) -> bool:
    for r in results:
        rep = r["report"] or {}
        if r["release_smoke"]:
            ac = rep.get("ac_og_25") or {}
            if not (ac.get("pass_throughput_ge_4_5") and ac.get("pass_overlap_ge_42") and ac.get("pass_contender_le_2_strides")):
                return True
        else:
            arcs = rep.get("arcs_concurrency") or {}
            cen = rep.get("census") or {}
            gt = cen.get("ghost_text") or {}
            if int(arcs.get("invariant_violations", 0)) > 0:
                return True
            if int(gt.get("violations", 0)) > 0:
                return True
            if int(cen.get("money_gap_gt_1e5_seasons", 0)) > 0:
                return True
            ckpt = _last_ckpt(rep)
            if ckpt and (not ckpt.get("write_ok", True) or not ckpt.get("load_ok", True)):
                return True
    return False


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run multiple phase4_gate2_soak.gd jobs in parallel.")
    parser.add_argument("--preset", choices=["gate2", "pr-fast", "custom"], default="gate2")
    parser.add_argument("--seeds", default="11,23", help="Comma-separated seeds for --preset custom")
    parser.add_argument("--modes", default="observer,mortal", help="Comma-separated start modes (observer,mortal) for --preset custom")
    parser.add_argument("--seasons", type=int, default=None, help="Seasons per soak (default: 800)")
    parser.add_argument("--ratings", choices=["on", "off"], default=None, help="Ratings toggle (preset default if omitted)")
    parser.add_argument("--save-checkpoints", default=None, help="Comma-separated checkpoint seasons or 'none'")
    parser.add_argument("--keep-save-at", type=int, default=-1, help="Keep save created at exact season index")
    parser.add_argument(
        "--keep-save-dir",
        default=DEFAULT_KEEP_SAVE_DIR,
        help="Base directory for per-job kept saves (default: absolute path under reports/soak/kept_saves)",
    )
    parser.add_argument("--section-breakdown", action="store_true", help="Compute section JSON byte breakdowns at every checkpoint")
    parser.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable or exported QA exe")
    parser.add_argument("--exe-mode", choices=["auto", "editor", "export"], default="auto")
    parser.add_argument("--jobs", type=int, default=0, help="Max concurrent workers (0 = all jobs up to min(6, cpu_count))")
    parser.add_argument("--rating-threads", type=int, default=0, help="Cap TTD_RATING_THREADS per worker (0 = auto cpu // workers)")
    parser.add_argument("--data-dir", default="res://assets/data")
    parser.add_argument("--timeout-s", type=int, default=1800, help="Per-job timeout in seconds")
    parser.add_argument("--out-json", default="", help="Optional path to write merged JSON report")
    strict_grp = parser.add_mutually_exclusive_group()
    strict_grp.add_argument(
        "--strict",
        dest="strict",
        action="store_true",
        default=None,
        help="Exit 1 if any soak/AC-OG-25 check reports violations (default: True for gate2/pr-fast, False for custom)",
    )
    strict_grp.add_argument(
        "--no-strict",
        dest="strict",
        action="store_false",
        help="Do not fail on strict soak/AC-OG-25 threshold violations",
    )
    args = parser.parse_args(argv)
    strict = args.strict if args.strict is not None else (args.preset in ("gate2", "pr-fast"))

    jobs = _build_jobs(args)
    if not jobs:
        print("ERROR: no soak jobs configured", file=sys.stderr)
        return 2

    parallel_jobs = [j for j in jobs if not j.release_smoke]
    sequential_jobs = [j for j in jobs if j.release_smoke]

    cpu_n = max(1, os.cpu_count() or 4)
    par_count = max(1, len(parallel_jobs))
    max_workers = args.jobs if args.jobs > 0 else min(par_count, min(6, cpu_n))
    max_workers = max(1, min(par_count, max_workers))
    rating_threads = args.rating_threads if args.rating_threads > 0 else max(1, cpu_n // max_workers)
    exe_mode = _detect_exe_mode(args.godot, args.exe_mode)

    t0 = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="ttd_soak_par_") as td:
        work_root = pathlib.Path(td)
        results_by_name: dict[str, dict[str, Any]] = {}
        if parallel_jobs:
            with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
                futs = {
                    pool.submit(
                        _run_one_job,
                        job,
                        args.godot,
                        exe_mode,
                        work_root,
                        args.keep_save_dir,
                        rating_threads,
                        args.data_dir,
                        args.timeout_s,
                    ): job
                    for job in parallel_jobs
                }
                for fut in concurrent.futures.as_completed(futs):
                    res = fut.result()
                    results_by_name[res["name"]] = res
                    print(
                        f"[soak-par] finished {res['name']} rc={res['exit_code']} "
                        f"wall={res['proc_wall_s']:.1f}s err={res['parse_error'] or 'none'}",
                        flush=True,
                    )

        # Run release-smoke / AC-OG-25 probes sequentially after parallel soaks so throughput isn't contended.
        seq_rating_threads = args.rating_threads if args.rating_threads > 0 else 0
        for job in sequential_jobs:
            print(f"[soak-par] running sequential uncontended probe {job.name}...", flush=True)
            res = _run_one_job(
                job,
                args.godot,
                exe_mode,
                work_root,
                args.keep_save_dir,
                seq_rating_threads,
                args.data_dir,
                args.timeout_s,
            )
            results_by_name[res["name"]] = res
            print(
                f"[soak-par] finished {res['name']} rc={res['exit_code']} "
                f"wall={res['proc_wall_s']:.1f}s err={res['parse_error'] or 'none'}",
                flush=True,
            )

    results = [results_by_name[j.name] for j in jobs]
    total_wall_s = round(time.monotonic() - t0, 2)
    _print_summary(results, total_wall_s, rating_threads)

    merged = {
        "probe": "run_soak_parallel",
        "preset": args.preset,
        "strict": strict,
        "godot": args.godot,
        "exe_mode": exe_mode,
        "max_workers": max_workers,
        "rating_threads_per_worker": rating_threads,
        "total_wall_s": total_wall_s,
        "jobs_count": len(results),
        "failed_jobs": [r["name"] for r in results if r["exit_code"] != 0 or r["parse_error"]],
        "results": results,
    }
    if args.out_json:
        out_p = pathlib.Path(args.out_json)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(json.dumps(merged, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[soak-par] merged JSON written to {out_p}")

    if merged["failed_jobs"]:
        return 1
    if strict and _has_strict_violation(results):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
