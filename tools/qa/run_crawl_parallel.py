#!/usr/bin/env python3
"""Parallel suite orchestrator for `tools/qa/crawl_ui.gd`.

Fans out independent 1-worldgen UI crawl suites across 4-6 parallel workers with
isolated per-worker `APPDATA`/`LOCALAPPDATA`/`XDG_DATA_HOME`/`XDG_CONFIG_HOME`, merges
all visited screens, text/layout/runtime findings, locale-switch timings, and orphan
checkpoints into a single report matching `crawl_ui.gd`'s JSON schema, and cross-checks
Mortal Fog-of-War counts between `emergent_arcs_obs` and `emergent_arcs_mortal`.

Note: requires the Godot editor console executable (`--exe-mode editor`). The stripped
`headless_qa` export (`[preset.2] "Windows Headless QA"`) removes visual art assets
required by UI crawl and is rejected with exit code 2.

Usage:
  python -I tools/qa/run_crawl_parallel.py --out-json production/qa/reports/ui-crawl-parallel.json
  python -I tools/qa/run_crawl_parallel.py --jobs 6
  python -I tools/qa/run_crawl_parallel.py --suites early_mid_en,observer_god
"""

from __future__ import annotations

import argparse
import concurrent.futures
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
CRAWL_SCRIPT = "res://tools/qa/crawl_ui.gd"

# Every suite below executes exactly 1 worldgen/boot cycle and together covers 100% of `--suite all`.
DEFAULT_PARALLEL_SUITES: tuple[str, ...] = (
    "early_mid_en",
    "mid_vi_postload",
    "observer_god",
    "npc_agency_obs",
    "npc_agency_mortal",
    "emergent_arcs_obs",
    "emergent_arcs_mortal",
)


def _detect_exe_mode(godot_path: str, explicit: str) -> str:
    if explicit != "auto":
        return explicit
    return "editor" if "godot" in pathlib.Path(godot_path).name.lower() else "export"


def _run_suite(
    suite: str,
    godot_path: str,
    exe_mode: str,
    work_root: pathlib.Path,
    budget_ms: int,
    verbose: bool,
    timeout_s: int,
) -> dict[str, Any]:
    sdir = work_root / suite
    appdata = sdir / "appdata"
    localappdata = sdir / "localappdata"
    xdg_data = sdir / "xdg_data"
    xdg_config = sdir / "xdg_config"
    appdata.mkdir(parents=True, exist_ok=True)
    localappdata.mkdir(parents=True, exist_ok=True)
    xdg_data.mkdir(parents=True, exist_ok=True)
    xdg_config.mkdir(parents=True, exist_ok=True)
    report_path = sdir / f"{suite}.json"

    cmd = [godot_path, "--headless", "--path", str(REPO_ROOT), "-s", CRAWL_SCRIPT, "--"]
    cmd.extend([
        f"--suite={suite}",
        f"--budget-ms={budget_ms}",
        f"--report-json={report_path.as_posix()}",
    ])
    if verbose:
        cmd.append("--verbose")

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

    data: dict[str, Any] = {}
    parse_err = ""
    if report_path.is_file():
        try:
            data = json.loads(report_path.read_text(encoding="utf-8"))
        except Exception as exc:
            parse_err = str(exc)
    else:
        parse_err = f"missing report JSON: {report_path}"

    tail = [ln for ln in (stdout + "\n" + stderr).splitlines() if ln.strip()][-20:]
    return {
        "suite": suite,
        "exit_code": rc,
        "timed_out": timed_out,
        "wall_s": wall_s,
        "parse_error": parse_err,
        "report": data,
        "log_tail": tail if (rc != 0 or parse_err) else [],
    }


def _merge_reports(results: list[dict[str, Any]], total_wall_s: float) -> dict[str, Any]:
    screens: list[str] = []
    seen_screens: set[str] = set()
    text_findings: list[dict[str, Any]] = []
    layout_findings: list[dict[str, Any]] = []
    runtime_findings: list[dict[str, Any]] = []
    seen_text: set[tuple[str, str, str, str]] = set()
    seen_layout: set[tuple[str, str, str, str]] = set()
    seen_runtime: set[tuple[str, str]] = set()
    locale_timings: list[dict[str, Any]] = []
    orphan_checkpoints: list[dict[str, Any]] = []
    orphan_deltas: dict[str, int] = {}
    suite_stats: list[dict[str, Any]] = []
    obs_live_total = -1
    mortal_totals: list[int] = []

    for r in results:
        suite = r["suite"]
        rep = r["report"] or {}
        suite_stats.append({
            "suite": suite,
            "exit_code": r["exit_code"],
            "wall_s": r["wall_s"],
            "screens_visited_count": int(rep.get("screens_visited_count", 0)),
            "text_findings_count": int(rep.get("text_findings_count", 0)),
            "layout_findings_count": int(rep.get("layout_findings_count", 0)),
            "runtime_findings_count": int(rep.get("runtime_findings_count", 0)),
            "orphan_delta": int(rep.get("orphan_delta", 0)),
            "parse_error": r["parse_error"],
        })
        for sc in rep.get("screens_visited") or []:
            s = str(sc)
            if s not in seen_screens:
                seen_screens.add(s)
                screens.append(s)
        for tf in rep.get("text_findings") or []:
            key = (str(tf.get("context", "")), str(tf.get("node", "")), str(tf.get("kind", "")), str(tf.get("snippet", ""))[:80])
            if key not in seen_text:
                seen_text.add(key)
                text_findings.append(tf)
        for lf in rep.get("layout_findings") or []:
            key = (str(lf.get("context", "")), str(lf.get("node", "")), str(lf.get("kind", "")), str(lf.get("detail", "")))
            if key not in seen_layout:
                seen_layout.add(key)
                layout_findings.append(lf)
        for rf in rep.get("runtime_findings") or []:
            key = (str(rf.get("context", "")), str(rf.get("detail", "")))
            if key not in seen_runtime:
                seen_runtime.add(key)
                runtime_findings.append(rf)
        for lt in rep.get("locale_switch_timings") or []:
            entry = dict(lt)
            entry.setdefault("suite", suite)
            locale_timings.append(entry)
        for oc in rep.get("orphan_checkpoints") or []:
            orphan_checkpoints.append({"suite": suite, "label": f"{suite}:{oc.get('label', '')}", "count": int(oc.get("count", 0))})
        orphan_deltas[suite] = int(rep.get("orphan_delta", 0))
        if int(rep.get("emergent_arcs_live_total", -1)) > obs_live_total:
            obs_live_total = int(rep["emergent_arcs_live_total"])
        for mt in rep.get("emergent_arcs_mortal_totals") or []:
            mortal_totals.append(int(mt))

    # Cross-suite Mortal Fog-of-War check when emergent_arcs_obs and emergent_arcs_mortal ran separately.
    if obs_live_total > 10:
        for mt in mortal_totals:
            if mt >= obs_live_total:
                rf = {
                    "context": "emergent_arcs/MortalFog(cross_suite)",
                    "detail": f"Mortal Fog-of-War did not filter world arcs (mortal={mt} vs observer={obs_live_total})",
                }
                key = (rf["context"], rf["detail"])
                if key not in seen_runtime:
                    seen_runtime.add(key)
                    runtime_findings.append(rf)

    max_orphan_delta = max(orphan_deltas.values()) if orphan_deltas else 0
    return {
        "screens_visited_count": len(screens),
        "screens_visited": screens,
        "text_findings_count": len(text_findings),
        "text_findings": text_findings,
        "layout_findings_count": len(layout_findings),
        "layout_findings": layout_findings,
        "runtime_findings_count": len(runtime_findings),
        "runtime_findings": runtime_findings,
        "locale_switch_timings": locale_timings,
        "orphan_checkpoints": orphan_checkpoints,
        "orphan_delta": max_orphan_delta,
        "orphan_deltas_by_suite": orphan_deltas,
        "emergent_arcs_live_total": obs_live_total,
        "emergent_arcs_mortal_totals": mortal_totals,
        "parallel_meta": {
            "total_wall_s": total_wall_s,
            "suites": suite_stats,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run independent crawl_ui.gd suites in parallel and merge reports.")
    parser.add_argument("--suites", default=",".join(DEFAULT_PARALLEL_SUITES), help="Comma-separated crawl_ui.gd --suite names")
    parser.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable or exported QA exe")
    parser.add_argument("--exe-mode", choices=["auto", "editor", "export"], default="auto")
    parser.add_argument("--jobs", type=int, default=6, help="Max concurrent workers (1..8)")
    parser.add_argument("--budget-ms", type=int, default=300000, help="Per-suite watchdog budget in ms")
    parser.add_argument("--timeout-s", type=int, default=360, help="Per-suite subprocess timeout in seconds")
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--out-json", "--report-json", dest="out_json", default="", help="Path for merged JSON report")
    parser.add_argument("--strict", action="store_true", help="Exit 1 if merged report has any text/layout/runtime findings")
    args = parser.parse_args(argv)

    suites = [s.strip().lower() for s in args.suites.split(",") if s.strip()]
    if not suites:
        print("ERROR: no suites specified", file=sys.stderr)
        return 2
    max_workers = max(1, min(len(suites), min(8, args.jobs)))
    exe_mode = _detect_exe_mode(args.godot, args.exe_mode)
    if exe_mode == "export":
        print(
            "ERROR: run_crawl_parallel.py rejects headless_qa / export mode "
            f"({args.godot!r}): export preset [preset.2] 'Windows Headless QA' strips "
            "visual art assets (*.ctex, *.png, *.webp, assets/art/*, assets/portraits/*) "
            "required by UI crawl. Pass the Godot editor console executable (--exe-mode editor).",
            file=sys.stderr,
        )
        return 2

    t0 = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="ttd_crawl_par_") as td:
        work_root = pathlib.Path(td)
        by_suite: dict[str, dict[str, Any]] = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
            futs = {
                pool.submit(_run_suite, s, args.godot, exe_mode, work_root, args.budget_ms, args.verbose, args.timeout_s): s
                for s in suites
            }
            for fut in concurrent.futures.as_completed(futs):
                res = fut.result()
                by_suite[res["suite"]] = res
                rep = res["report"] or {}
                print(
                    f"[crawl-par] finished {res['suite']:<22} rc={res['exit_code']} "
                    f"wall={res['wall_s']:>5.1f}s screens={int(rep.get('screens_visited_count', 0)):>3} "
                    f"text={int(rep.get('text_findings_count', 0)):>2} layout={int(rep.get('layout_findings_count', 0)):>2} "
                    f"runtime={int(rep.get('runtime_findings_count', 0)):>2}",
                    flush=True,
                )

    results = [by_suite[s] for s in suites]
    total_wall_s = round(time.monotonic() - t0, 2)
    merged = _merge_reports(results, total_wall_s)

    print(
        f"\nUI_CRAWL_PARALLEL_SUMMARY suites={len(results)} workers={max_workers} wall_s={total_wall_s:.2f} "
        f"screens={merged['screens_visited_count']} text_findings={merged['text_findings_count']} "
        f"layout_findings={merged['layout_findings_count']} runtime_findings={merged['runtime_findings_count']} "
        f"max_orphan_delta={merged['orphan_delta']}"
    )
    for r in results:
        if r["log_tail"]:
            print(f"\n--- Error tail for {r['suite']} (rc={r['exit_code']}, err={r['parse_error']}) ---")
            for ln in r["log_tail"]:
                print("  " + ln)

    if args.out_json:
        out_p = pathlib.Path(args.out_json)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(json.dumps(merged, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[crawl-par] merged JSON written to {out_p}")

    failed_workers = [r["suite"] for r in results if r["exit_code"] != 0 or r["parse_error"]]
    if failed_workers:
        return 1
    if args.strict and (
        merged["text_findings_count"] > 0
        or merged["layout_findings_count"] > 0
        or merged["runtime_findings_count"] > 0
    ):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
