#!/usr/bin/env python3
"""Parallel headless runner for tools/balance/autoplay.gd.

Fans out (seed, origin) lives across up to --jobs headless Godot processes
(one life per process, avoiding multi-life heap/RSS accumulation and scaling
linearly across CPU cores), then merges their --json outputs into the exact
summary and lives schema produced by autoplay.gd.

Usage:
  python -I tools/balance/run_autoplay_parallel.py \\
      --seeds 101,202,303 --origins gia_toc --world 300 --jobs 3 --json
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Optional

DEFAULT_WIN_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
DEFAULT_SEEDS = "101,202,303,404,505,606"
DEFAULT_ORIGINS = "tan_tu,gia_toc,tong_mon"
DEFAULT_TIMEOUT_SECS = 1800
VALID_POLICIES = ("competent", "bare", "ceiling")
LOOP_TOTAL_KEYS = (
    "perk_picks",
    "way_glimpses",
    "relocations",
    "mastery_picks",
    "way_nodes",
    "talismans_drawn",
    "gp_pledges",
    "gp_pledged_lt",
    "gp_accesses",
    "auctions_entered",
    "auction_bids",
    "auction_wins",
    "companions_bought",
    "beasts_hatched",
)
MSYS_DRIVE_RE = re.compile(r"^/([a-zA-Z])/(.*)$")


def _configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        reconf = getattr(stream, "reconfigure", None)
        if callable(reconf):
            try:
                reconf(encoding="utf-8", errors="replace")
            except Exception:
                pass


def normalize_godot_path(raw: str, is_windows: Optional[bool] = None) -> str:
    if is_windows is None:
        is_windows = os.name == "nt"
    if is_windows:
        m = MSYS_DRIVE_RE.match(raw)
        if m:
            return f"{m.group(1).upper()}:/{m.group(2)}"
    return raw


def resolve_godot_bin(explicit: str = "") -> str:
    candidates: list[str] = []
    if explicit:
        candidates.append(explicit)
    for env_key in ("GODOT_BIN", "GODOT", "GODOT_CONSOLE"):
        val = os.environ.get(env_key, "").strip()
        if val:
            candidates.append(val)
    if os.name == "nt":
        candidates.append(DEFAULT_WIN_GODOT)
    for name in ("godot4", "godot", "Godot_v4.7.1-stable_win64_console.exe"):
        found = shutil.which(name)
        if found:
            candidates.append(found)
    for raw in candidates:
        norm = normalize_godot_path(raw)
        if os.path.isfile(norm):
            return norm
    raise FileNotFoundError(
        "Could not locate Godot headless binary. Pass --godot <path> or set GODOT_BIN."
    )


def parse_csv_ints(raw: str, fallback: list[int]) -> list[int]:
    out: list[int] = []
    for part in raw.split(","):
        s = part.strip()
        if not s:
            continue
        try:
            out.append(int(s))
        except ValueError:
            continue
    return out if out else list(fallback)


def parse_csv_strings(raw: str, fallback: list[str]) -> list[str]:
    out = [p.strip() for p in raw.split(",") if p.strip()]
    return out if out else list(fallback)


def default_jobs() -> int:
    cpus = os.cpu_count() or 4
    return max(1, min(6, cpus))


def extract_json_payload(stdout_text: str) -> dict[str, Any]:
    lines = [ln.strip() for ln in stdout_text.splitlines() if ln.strip()]
    for ln in reversed(lines):
        if ln.startswith("{") and ln.endswith("}"):
            data = json.loads(ln)
            if isinstance(data, dict) and "summary" in data and "lives" in data:
                return data
    raise ValueError("No valid autoplay JSON payload found in worker stdout.")


def median_text(values: list[float]) -> str:
    if not values:
        return "—"
    arr = sorted(values)
    v = float(arr[len(arr) // 2])
    # Match Godot's "%.0f" half-away-from-zero rounding rather than Python banker's rounding.
    rounded = int(v + 0.5) if v >= 0.0 else -int(-v + 0.5)
    return str(rounded)


def load_realm_names(repo_root: Path, worker_summaries: list[dict[str, Any]]) -> list[str]:
    for ws in worker_summaries:
        per_gate = ws.get("per_gate", [])
        if isinstance(per_gate, list) and per_gate:
            names = [str(g.get("from_realm", "")) for g in per_gate]
            names.append(str(per_gate[-1].get("to_realm", "")))
            if all(names):
                return names
    realms_file = repo_root / "assets" / "data" / "cultivation_realms.json"
    if realms_file.is_file():
        data = json.loads(realms_file.read_text(encoding="utf-8"))
        realms = data.get("realms", [])
        if isinstance(realms, list) and realms:
            return [str(r.get("name", f"R{i}")) for i, r in enumerate(realms)]
    return ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]


def merge_results(
    lives: list[dict[str, Any]],
    worker_summaries: list[dict[str, Any]],
    origins: list[str],
    realm_names: list[str],
    elapsed_s: float,
    meta: dict[str, Any],
) -> dict[str, Any]:
    realms_n = len(realm_names)
    per_gate: list[dict[str, Any]] = []
    attempts_by_gate: list[dict[str, Any]] = []

    for ri in range(0, realms_n - 1):
        k_ri = str(ri)
        k_next = str(ri + 1)
        arrived = sum(1 for r in lives if k_ri in r.get("arrived", {}))
        crossed = sum(1 for r in lives if k_next in r.get("reached", {}))
        per_gate.append(
            {
                "gate": ri,
                "from_realm": realm_names[ri],
                "to_realm": realm_names[ri + 1],
                "arrived": arrived,
                "crossed": crossed,
                "rate": float(crossed) / max(float(arrived), 1.0),
            }
        )
        all_odds: list[float] = []
        gate_lives = 0
        for r in lives:
            odds_map = r.get("odds", {})
            if k_ri in odds_map:
                vals = [float(x) for x in odds_map[k_ri]]
                all_odds.extend(vals)
                gate_lives += 1
        mean_o = (sum(all_odds) / float(len(all_odds))) if all_odds else 0.0
        max_o = max(all_odds) if all_odds else 0.0
        attempts_by_gate.append(
            {
                "gate": ri,
                "realm": realm_names[ri],
                "attempts": len(all_odds),
                "lives": gate_lives,
                "mean_odds": mean_o,
                "max_odds": max_o,
            }
        )

    reached_counts = [0] * realms_n
    if realms_n > 0:
        reached_counts[0] = len(lives)
    for r in lives:
        rmap = r.get("reached", {})
        for ri in range(1, realms_n):
            if str(ri) in rmap:
                reached_counts[ri] += 1

    per_step: list[dict[str, Any]] = []
    for ri in range(1, realms_n):
        prev_c = reached_counts[ri - 1]
        cur_c = reached_counts[ri]
        per_step.append(
            {
                "realm_index": ri,
                "realm": realm_names[ri],
                "reached": cur_c,
                "from": prev_c,
                "rate": float(cur_c) / max(float(prev_c), 1.0),
            }
        )

    by_origin: dict[str, Any] = {}
    for o in list(origins) + ["all"]:
        sel = [r for r in lives if o == "all" or str(r.get("origin", "")) == o]
        realm_meds: dict[str, Any] = {}
        for ri in range(1, realms_n):
            k_ri = str(ri)
            got = [float(r["reached"][k_ri]) for r in sel if k_ri in r.get("reached", {})]
            realm_meds[k_ri] = {"count": len(got), "median_age": median_text(got)}
        by_origin[o] = {
            "n": len(sel),
            "realms": realm_meds,
            "death_median": median_text([float(r.get("death_age", 0.0)) for r in sel]),
            "max_lt_median": median_text([float(r.get("max_lt", 0)) for r in sel]),
        }

    loop_totals = {k: 0 for k in LOOP_TOTAL_KEYS}
    for r in lives:
        for lk in LOOP_TOTAL_KEYS:
            loop_totals[lk] += int(r.get(lk, 0))

    base_s = worker_summaries[0] if worker_summaries else {}
    summary: dict[str, Any] = {
        "probe": "autoplay",
        "policy": str(base_s.get("policy", meta["policy"])),
        "edge": bool(base_s.get("edge", meta["edge_on"])),
        "dao": str(base_s.get("dao", meta["dao"])),
        "tribulation": bool(base_s.get("tribulation", meta["tribulation_on"])),
        "ratings": bool(base_s.get("ratings", meta["ratings_on"])),
        "world_size": int(base_s.get("world_size", meta["world_size"])),
        "lives_count": len(lives),
        "elapsed_s": round(elapsed_s, 3),
        "per_gate": per_gate,
        "attempts_by_gate": attempts_by_gate,
        "per_step": per_step,
        "by_origin": by_origin,
        "loop_totals": loop_totals,
    }
    return {"summary": summary, "lives": lives}


def format_tsv(lives: list[dict[str, Any]], summary: dict[str, Any]) -> str:
    lines = [
        "seed\torigin\tpolicy\tedge\ttribulation\telements\tfinal_realm\tdeath_age\t"
        "lt\tmax_lt\tdan_dao\tevents\tmercy_events\tbt_attempts\tcrafts\ttrips\t"
        "cause\tr1_age\tr2_age\tr3_age\tr4_age"
    ]
    pol = str(summary.get("policy", "competent"))
    edge_s = "on" if bool(summary.get("edge", True)) else "off"
    trib_s = "on" if bool(summary.get("tribulation", True)) else "off"
    for r in lives:
        rmap = r.get("reached", {})
        r_ages = [f"{float(rmap[str(ri)]):.2f}" if str(ri) in rmap else "" for ri in (1, 2, 3, 4)]
        cause = str(r.get("cause", "")).replace("\t", " ")
        lines.append(
            f"{int(r.get('seed', 0))}\t{r.get('origin', '')}\t{pol}\t{edge_s}\t{trib_s}\t"
            f"{float(r.get('elements', 0.0)):.2f}\t{int(r.get('final_realm', 0))}\t"
            f"{float(r.get('death_age', 0.0)):.2f}\t{int(r.get('lt', 0))}\t"
            f"{int(r.get('max_lt', 0))}\t{int(r.get('dan_dao', 0))}\t"
            f"{int(r.get('events', 0))}\t{int(r.get('mercy_events', 0))}\t"
            f"{int(r.get('bt_attempts', 0))}\t{int(r.get('crafts', 0))}\t"
            f"{int(r.get('trips', 0))}\t{cause}\t"
            f"{r_ages[0]}\t{r_ages[1]}\t{r_ages[2]}\t{r_ages[3]}"
        )
    return "\n".join(lines)


def format_prose(merged: dict[str, Any], origins: list[str], realm_names: list[str], jobs: int) -> str:
    summary = merged["summary"]
    lives = merged["lives"]
    out: list[str] = []
    for r in lives:
        rmap = r.get("reached", {})
        ages = " · ".join(
            f"{realm_names[ri][:5]:<5} {(f'{float(rmap[str(ri)]):.0f}' if str(ri) in rmap else '—'):>5}"
            for ri in range(1, len(realm_names))
        )
        out.append(
            f"seed {int(r['seed']):4d} {str(r['origin']):<8} {str(r.get('root', ''))[:36]:<36} {ages} | "
            f"died {float(r['death_age']):3.0f} {str(r['final']):<22} | "
            f"LT now {int(r['lt']):6d} max {int(r['max_lt']):7d} | "
            f"Đan Đạo {int(r['dan_dao'])} | ev {int(r['events']):3d} mercy {int(r.get('mercy_events', 0))} "
            f"bt {int(r['bt_attempts'])} crafts {int(r['crafts']):3d} trips {int(r['trips'])} "
            f"home {r.get('home', '?')}"
        )
    out.append("")
    dao_suffix = f"; dao {summary['dao']}" if summary.get("dao") else ""
    out.append(
        f"Summary (median ages; n = lives; edge {'on' if summary['edge'] else 'off'}; "
        f"tribulation {'on' if summary['tribulation'] else 'off'}; policy {summary['policy']}; "
        f"world {summary['world_size']}{dao_suffix}):"
    )
    gates = " · ".join(
        f"{g['from_realm']}→{g['to_realm']} {g['crossed']}/{g['arrived']} = {100.0 * g['rate']:.0f}%"
        for g in summary["per_gate"]
    )
    out.append("  per gate (crossed / arrived at a full bar): " + gates)
    for a in summary["attempts_by_gate"]:
        if int(a["attempts"]) > 0:
            out.append(
                f"  attempts at {a['realm']}: {a['attempts']} in {a['lives']} lives, "
                f"mean odds {100.0 * a['mean_odds']:.2f}%, max {100.0 * a['max_odds']:.2f}%"
            )
    steps = " · ".join(
        f"{st['realm']} {st['reached']}/{st['from']} = {100.0 * st['rate']:.0f}%"
        for st in summary["per_step"]
    )
    out.append("  per step: " + steps)
    for o in list(origins) + ["all"]:
        bo = summary["by_origin"][o]
        line = f"  {o:<8} n {int(bo['n']):2d}"
        for ri in range(1, len(realm_names)):
            rm = bo["realms"][str(ri)]
            line += f" | {realm_names[ri]} {int(rm['count']):2d}/{int(bo['n'])} at {rm['median_age']}"
        line += f" | death {bo['death_median']} | max LT {bo['max_lt_median']}"
        out.append(line)
    out.append(f"({len(lives)} lives in {summary['elapsed_s']:.1f} s across {jobs} parallel worker(s))")
    return "\n".join(out)


def _run_worker(
    idx: int,
    seed_v: int,
    origin: str,
    godot_bin: str,
    repo_root: Path,
    extra_args: list[str],
    timeout_s: int,
) -> tuple[int, int, str, dict[str, Any], float]:
    cmd = [
        godot_bin,
        "--headless",
        "--path",
        str(repo_root),
        "-s",
        "res://tools/balance/autoplay.gd",
        "--",
        "--seeds",
        str(seed_v),
        "--origins",
        origin,
        "--json",
        *extra_args,
    ]
    t0 = time.monotonic()
    proc = subprocess.run(
        cmd,
        cwd=str(repo_root),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout_s,
    )
    dt = time.monotonic() - t0
    if proc.returncode != 0:
        err_tail = (proc.stderr or proc.stdout or "").strip()[-600:]
        raise RuntimeError(
            f"Worker (seed={seed_v}, origin={origin}) exited with code {proc.returncode}: {err_tail}"
        )
    payload = extract_json_payload(proc.stdout)
    return idx, seed_v, origin, payload, dt


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Run tools/balance/autoplay.gd in parallel (1 life per headless Godot process) and merge outputs."
    )
    p.add_argument("--seeds", "--seed", dest="seeds", default=DEFAULT_SEEDS, help="Comma-separated integer seeds.")
    p.add_argument("--origins", "--origin", dest="origins", default=DEFAULT_ORIGINS, help="Comma-separated origins.")
    p.add_argument("--elements", type=int, default=0, help="Fixed element count (0 = Thiên Định roll).")
    p.add_argument("--policy", choices=VALID_POLICIES, default="competent", help="Autoplay policy.")
    p.add_argument("--world", type=int, default=300, help="World cultivator target size.")
    p.add_argument("--max-turns", type=int, default=14000, help="Max turns per life.")
    p.add_argument("--edge", default="on", help="Main character edge (on|off).")
    p.add_argument("--perk", default="any", help="Destiny perk id or 'any'.")
    p.add_argument("--ratings", default="off", help="Power Rankings toggle (off|on).")
    p.add_argument("--tribulation", default="on", help="Heavenly Tribulation toggle (on|off).")
    p.add_argument("--dao", default="", help="Optional Way id to steer toward.")
    p.add_argument("--data-dir", default="res://assets/data", help="GameData directory.")
    p.add_argument("--jobs", "-j", type=int, default=default_jobs(), help="Max concurrent Godot worker processes.")
    p.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_SECS, help="Per-life worker timeout in seconds.")
    p.add_argument("--godot", default="", help="Path to headless Godot binary.")
    p.add_argument("--json", action="store_true", help="Emit merged JSON matching autoplay.gd --json.")
    p.add_argument("--tsv", action="store_true", help="Emit merged TSV matching autoplay.gd --tsv.")
    p.add_argument("--out", default="", help="Optional file path to write output in addition to stdout.")
    p.add_argument("--verbose", action="store_true", help="Log per-life worker completion to stderr.")
    return p


def main(argv: Optional[list[str]] = None) -> int:
    _configure_stdio()
    parser = build_parser()
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parents[2]
    try:
        godot_bin = resolve_godot_bin(args.godot)
    except FileNotFoundError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    seeds = parse_csv_ints(args.seeds, [101, 202, 303, 404, 505, 606])
    origins = parse_csv_strings(args.origins, ["tan_tu", "gia_toc", "tong_mon"])
    tasks: list[tuple[int, int, str]] = []
    for seed_v in seeds:
        for origin in origins:
            tasks.append((len(tasks), seed_v, origin))

    jobs = max(1, min(int(args.jobs), len(tasks)))
    extra_args = [
        "--elements",
        str(max(0, int(args.elements))),
        "--policy",
        str(args.policy),
        "--world",
        str(max(0, int(args.world))),
        "--max-turns",
        str(max(1, int(args.max_turns))),
        "--edge",
        str(args.edge),
        "--perk",
        str(args.perk),
        "--ratings",
        str(args.ratings),
        "--tribulation",
        str(args.tribulation),
        "--data-dir",
        str(args.data_dir),
    ]
    dao_clean = str(args.dao).strip()
    if dao_clean and dao_clean.lower() not in ("any", "none"):
        extra_args.extend(["--dao", dao_clean])

    t_start = time.monotonic()
    ordered_lives: list[Optional[dict[str, Any]]] = [None] * len(tasks)
    worker_summaries: list[dict[str, Any]] = []
    failures: list[str] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        future_map = {
            pool.submit(
                _run_worker, idx, seed_v, origin, godot_bin, repo_root, extra_args, int(args.timeout)
            ): (idx, seed_v, origin)
            for idx, seed_v, origin in tasks
        }
        for fut in concurrent.futures.as_completed(future_map):
            idx, seed_v, origin = future_map[fut]
            try:
                r_idx, r_seed, r_origin, payload, dt = fut.result()
                w_lives = payload.get("lives", [])
                if not isinstance(w_lives, list) or len(w_lives) != 1:
                    raise RuntimeError(
                        f"Worker (seed={r_seed}, origin={r_origin}) returned {len(w_lives) if isinstance(w_lives, list) else 'invalid'} lives."
                    )
                ordered_lives[r_idx] = w_lives[0]
                if isinstance(payload.get("summary"), dict):
                    worker_summaries.append(payload["summary"])
                if args.verbose:
                    row = w_lives[0]
                    print(
                        f"[done {sum(1 for x in ordered_lives if x is not None)}/{len(tasks)}] "
                        f"seed={r_seed} origin={r_origin} final={row.get('final', '?')} "
                        f"age={float(row.get('death_age', 0.0)):.0f} ({dt:.1f}s)",
                        file=sys.stderr,
                        flush=True,
                    )
            except Exception as exc:
                failures.append(f"seed={seed_v} origin={origin}: {exc}")

    if failures:
        for msg in failures:
            print(f"ERROR: {msg}", file=sys.stderr)
        return 1

    elapsed_s = time.monotonic() - t_start
    lives_clean = [row for row in ordered_lives if row is not None]
    realm_names = load_realm_names(repo_root, worker_summaries)
    raw_edge = str(args.edge).lower()
    raw_ratings = str(args.ratings).lower()
    raw_trib = str(args.tribulation).lower()
    meta = {
        "policy": str(args.policy),
        "edge_on": raw_edge not in ("off", "false"),
        "dao": "" if dao_clean.lower() in ("", "any", "none") else dao_clean,
        "tribulation_on": raw_trib not in ("off", "false"),
        "ratings_on": raw_ratings in ("on", "true"),
        "world_size": max(0, int(args.world)),
    }
    merged = merge_results(lives_clean, worker_summaries, origins, realm_names, elapsed_s, meta)

    if args.json:
        output_text = json.dumps(merged, ensure_ascii=False)
    elif args.tsv:
        output_text = format_tsv(merged["lives"], merged["summary"])
    else:
        output_text = format_prose(merged, origins, realm_names, jobs)

    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(output_text + "\n", encoding="utf-8")

    print(output_text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
