#!/usr/bin/env python3
"""Wave 5 Lane 5B: Live v1 (my-game-oracle) vs v2 benchmark, parity, and visual comparison harness.

Measures real live v2 binaries against frozen v1 (../my-game-oracle + reports/rebench_w10_clean_800s.json),
aggregates machine-checked parity counts, captures 7 matched screens from BOTH live v1 Godot 4.7.1
and live v2 (built dist/ served via `vite preview --port 4175`), stitches labeled side-by-side contact
sheets (<screen>_v1_vs_v2.png), and generates a structured Markdown comparison report.

Guarantees:
- NEVER modifies any file inside ../my-game-oracle (sets FC_NO_AUTOBUILD=1, PYTHONDONTWRITEBYTECODE=1,
  passes -B to Python children, and writes all Godot capture outputs outside the oracle repo).
- Uses port 4175 by default for `vite preview` and terminates the server cleanly in `finally:`.
- Stdlib + Pillow (PIL.Image); invokes Node Playwright (`v2/apps/web/node_modules/@playwright/test`)
  for live v2 WebGL captures.

Usage:
  python -I v2/tools/compare_v1_v2.py --all --out production/qa/v2-vs-v1-comparison-report.md --evidence production/qa/evidence/v1-vs-v2/
  python -I v2/tools/compare_v1_v2.py --perf --parity
  python -I v2/tools/compare_v1_v2.py --visuals --port 4175
"""
from __future__ import annotations

import argparse
import http.server
import json
import mimetypes
import os
import pathlib
import re
import socketserver
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from typing import Any

from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
WEB_ROOT = V2_ROOT / "apps" / "web"
DESKTOP_PACKED_DIR = V2_ROOT / "apps" / "desktop" / "dist" / "packed"
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_GODOT_BIN = pathlib.Path(r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe")
DEFAULT_REPORT_OUT = REPO_ROOT / "production" / "qa" / "v2-vs-v1-comparison-report.md"
DEFAULT_EVIDENCE_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "v1-vs-v2"
DEFAULT_TARGET_DIR = V2_ROOT / ".targets" / "slot-0"
DEFAULT_PORT = 4175

# Exact 7 matched screens between v1 capture_screen.gd and v2 web shell.
MATCHED_SCREENS: list[dict[str, str]] = [
    {"id": "map", "title": "Map + Rosewood HUD", "v1_target": "map", "v1_file": "01_map.png"},
    {"id": "character", "title": "Character / StatSheet", "v1_target": "character", "v1_file": "02_character.png"},
    {"id": "dao_do", "title": "Dao Do (8,066-node Constellation)", "v1_target": "dao_do", "v1_file": "03_dao_do.png"},
    {"id": "combat", "title": "Combat / Fight P4a + Formation", "v1_target": "combat", "v1_file": "04_combat.png"},
    {"id": "sect", "title": "Sect Overview & Roster", "v1_target": "sect", "v1_file": "05_sect.png"},
    {"id": "market", "title": "Local Market", "v1_target": "market", "v1_file": "06_market.png"},
    {"id": "wiki", "title": "Wiki / Dao Codex (F1)", "v1_target": "wiki", "v1_file": "07_wiki.png"},
]

# Documented v1 baselines (source-cited explicitly in report).
V1_DOC_DESKTOP_RSS_MIB = 1637.93
V1_DOC_DESKTOP_RSS_SOURCE = "production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (Y1400 desktop tree)"
V1_DOC_FAST_SUITE_S = 458.4
V1_DOC_FAST_SUITE_SOURCE = "production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (471 GdUnit4 suites)"


def _now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _read_json(path: pathlib.Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _write_json(path: pathlib.Path, obj: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def _run(
    cmd: list[str],
    *,
    cwd: pathlib.Path | None = None,
    env: dict[str, str] | None = None,
    timeout: int | None = None,
    check: bool = True,
) -> tuple[subprocess.CompletedProcess[str], float]:
    t0 = time.perf_counter()
    proc = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    elapsed_s = time.perf_counter() - t0
    if check and proc.returncode != 0:
        raise RuntimeError(
            f"Command failed (rc={proc.returncode}): {' '.join(cmd)}\n"
            f"STDOUT:\n{proc.stdout[-2500:]}\nSTDERR:\n{proc.stderr[-2500:]}"
        )
    return proc, elapsed_s


def _sim_cli_path(target_dir: pathlib.Path) -> pathlib.Path:
    exe = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
    p = target_dir / "release" / exe
    if not p.is_file():
        raise FileNotFoundError(
            f"Release sim-cli not found at {p}. Build it with CARGO_TARGET_DIR={target_dir} cargo build --release -p sim-cli"
        )
    return p


def _base_env(target_dir: pathlib.Path) -> dict[str, str]:
    env = os.environ.copy()
    env["CARGO_TARGET_DIR"] = str(target_dir)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["FC_NO_AUTOBUILD"] = "1"
    return env


def _oracle_git_status(oracle_root: pathlib.Path) -> dict[str, Any]:
    head_p, _ = _run(["git", "-C", str(oracle_root), "rev-parse", "--short", "HEAD"], check=False)
    stat_p, _ = _run(["git", "-C", str(oracle_root), "status", "--porcelain"], check=False)
    porcelain = stat_p.stdout.strip()
    return {
        "path": str(oracle_root),
        "head": head_p.stdout.strip(),
        "clean": porcelain == "",
        "porcelain": porcelain,
    }


def _generate_200_fight_batch(data_dir: pathlib.Path, out_jsonl: pathlib.Path) -> list[dict[str, Any]]:
    """Build 200 deterministic real-fighter matchups from combat_reference_fighters.json."""
    ref_data = _read_json(data_dir / "combat_reference_fighters.json")
    fighters: list[dict[str, Any]] = []
    for group in ("typical", "top_end", "top_end_the_tu"):
        for rec in ref_data["fighters"][group]:
            fighters.append(rec)
    rows: list[dict[str, Any]] = []
    n = len(fighters)
    for i in range(200):
        idx_a = i % n
        idx_b = (i * 7 + 3 + (i // n)) % n
        if idx_a == idx_b:
            idx_b = (idx_b + 1) % n
        # Match same realm more often while still mixing cross-tier duels.
        seed = 20261224 + i * 9973
        rows.append(
            {
                "id": f"cmp_{i:03d}_{fighters[idx_a]['name']}_vs_{fighters[idx_b]['name']}",
                "fighter_a": fighters[idx_a],
                "fighter_b": fighters[idx_b],
                "seed": seed,
                "fixed_order": (i % 5 == 0),
            }
        )
    out_jsonl.parent.mkdir(parents=True, exist_ok=True)
    with out_jsonl.open("w", encoding="utf-8", newline="\n") as fh:
        for row in rows:
            fh.write(json.dumps(row, separators=(",", ":")) + "\n")
    return rows


def _bench_v1_fight_dll(oracle_root: pathlib.Path, batch_jsonl: pathlib.Path) -> dict[str, Any]:
    """Benchmark the exact same 200 matchups live against frozen v1 fight_core_py.dll."""
    helper = r"""
import ctypes, json, os, pathlib, sys, time
sys.dont_write_bytecode = True
os.environ["FC_NO_AUTOBUILD"] = "1"
oracle_root = pathlib.Path(sys.argv[1])
batch_jsonl = pathlib.Path(sys.argv[2])
sim_dir = oracle_root / "tools" / "design" / "combat_sim"
sys.path.insert(0, str(sim_dir))
import engine as E
import parity_export as P
import _native_pack as pack

dll_path = oracle_root / "bin" / "windows" / "fight_core_py.dll"
class FcSideSummary(ctypes.Structure):
    _fields_ = [
        ("hp", ctypes.c_double), ("hp_max", ctypes.c_double),
        ("qi", ctypes.c_double), ("qi_max", ctypes.c_double),
        ("qi_base", ctypes.c_double), ("dealt", ctypes.c_double),
        ("spent", ctypes.c_double), ("fat", ctypes.c_double),
        ("healed", ctypes.c_double), ("ward_paid", ctypes.c_double),
        ("dry_at", ctypes.c_int64), ("down", ctypes.c_int32),
        ("fled", ctypes.c_int32), ("crossed", ctypes.c_int32),
        ("pb_charges_used", ctypes.c_int32), ("pb_blood_hp_paid", ctypes.c_double),
    ]
class FcRunSummary(ctypes.Structure):
    _fields_ = [
        ("winner", ctypes.c_int32), ("ending", ctypes.c_int32),
        ("timed_out", ctypes.c_int32), ("fled_side", ctypes.c_int32),
        ("deciding_layer", ctypes.c_int32), ("t_ms", ctypes.c_int64),
        ("a", FcSideSummary), ("b", FcSideSummary),
    ]
lib = ctypes.CDLL(str(dll_path))
lib.fc_free_str.argtypes = [ctypes.c_void_p]
lib.fc_pack_constants_json.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
lib.fc_pack_constants_json.restype = ctypes.c_void_p
lib.fc_free_constants.argtypes = [ctypes.c_void_p]
lib.fc_pack_profile_json.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
lib.fc_pack_profile_json.restype = ctypes.c_void_p
lib.fc_free_profile.argtypes = [ctypes.c_void_p]
lib.fc_run_fast.argtypes = [
    ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
    ctypes.c_int64, ctypes.c_int32, ctypes.c_char_p,
    ctypes.POINTER(FcRunSummary), ctypes.POINTER(ctypes.c_void_p),
]
lib.fc_run_fast.restype = ctypes.c_int32

def consume(ptr):
    if not ptr: return None
    try: return ctypes.string_at(ptr).decode("utf-8")
    finally: lib.fc_free_str(ptr)

err = ctypes.c_void_p()
k_h = lib.fc_pack_constants_json(json.dumps(pack.constants_to_dict(E), separators=(",", ":")).encode("utf-8"), ctypes.byref(err))
if not k_h:
    raise RuntimeError(consume(err.value) or "fc_pack_constants_json failed")

rows = [json.loads(line) for line in batch_jsonl.read_text(encoding="utf-8").splitlines() if line.strip()]
t_pack0 = time.perf_counter()
cache = {}
packed = []
setup_bytes = b'{"no_heal":false,"tags":[],"start_health_share":1.0,"start_qi_share":1.0}'
for r in rows:
    for side_key in ("fighter_a", "fighter_b"):
        name = r[side_key]["name"]
        if name not in cache:
            b = P.to_build(r[side_key], side_key)
            pd = pack.profile_to_dict(b, E)
            ph = lib.fc_pack_profile_json(k_h, json.dumps(pd, separators=(",", ":")).encode("utf-8"), ctypes.byref(err))
            if not ph:
                raise RuntimeError(consume(err.value) or f"pack failed {name}")
            cache[name] = ph
    packed.append((cache[r["fighter_a"]["name"]], cache[r["fighter_b"]["name"]], int(r["seed"]), 1 if r.get("fixed_order") else 0))
pack_ms = (time.perf_counter() - t_pack0) * 1000.0

summary = FcRunSummary()
wins = {0: 0, 1: 0, 2: 0}
t_run0 = time.perf_counter()
for pa, pb, seed, fo in packed:
    rc = lib.fc_run_fast(pa, pb, k_h, seed, fo, setup_bytes, ctypes.byref(summary), ctypes.byref(err))
    if rc != 0:
        raise RuntimeError(consume(err.value) or "fc_run_fast failed")
    wins[int(summary.winner)] = wins.get(int(summary.winner), 0) + 1
run_ms = (time.perf_counter() - t_run0) * 1000.0

for ph in cache.values():
    lib.fc_free_profile(ph)
lib.fc_free_constants(k_h)

print(json.dumps({
    "ok": True,
    "dll": str(dll_path),
    "fights": len(rows),
    "unique_profiles_packed": len(cache),
    "pack_ms": round(pack_ms, 3),
    "run_ms": round(run_ms, 3),
    "total_ms": round(pack_ms + run_ms, 3),
    "fights_per_sec_run": round(len(rows) / max(run_ms / 1000.0, 1e-9), 1),
    "wins": wins,
}))
"""
    env = os.environ.copy()
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["FC_NO_AUTOBUILD"] = "1"
    proc, wall_s = _run([sys.executable, "-I", "-B", "-c", helper, str(oracle_root), str(batch_jsonl)], env=env)
    data = json.loads(proc.stdout.strip().splitlines()[-1])
    data["subprocess_wall_ms"] = round(wall_s * 1000.0, 3)
    return data


def _extract_v1_rebench(repo_root: pathlib.Path, oracle_root: pathlib.Path) -> dict[str, Any]:
    candidates = [
        repo_root / "reports" / "rebench_w10_clean_800s.json",
        oracle_root / "reports" / "rebench_w10_clean_800s.json",
    ]
    src = next((p for p in candidates if p.is_file()), None)
    if src is None:
        raise FileNotFoundError(f"Could not find rebench_w10_clean_800s.json in {candidates}")
    d = _read_json(src)
    g2 = d["grand_sim_v2_gates"]
    ck = d["save_checkpoints"]
    y200 = ck["Y200_s800"]
    y0 = ck["Y0_s0"]
    return {
        "source": str(src.relative_to(repo_root)) if src.is_relative_to(repo_root) else str(src),
        "godot_version": d.get("godot_version"),
        "build_kind": d.get("build_kind"),
        "backend": d.get("backend"),
        "git_short_commit": d.get("git_short_commit"),
        "seed": d.get("seed"),
        "seasons": d.get("seasons"),
        "ratings_on": d.get("ratings_on"),
        "ratings_bg": d.get("ratings_bg"),
        "world_ticker_mean_ms": g2["world_ticker_tick_ms"]["mean"],
        "world_ticker_p99_ms": g2["world_ticker_tick_ms"]["p99"],
        "observer_step_wall_mean_ms": d["performance"]["observer_step_wall_ms"]["mean"],
        "observer_step_wall_p99_ms": d["performance"]["observer_step_wall_ms"]["p99"],
        "wall_s": d["wall_s"],
        "worldgen_s": d["worldgen_s"],
        "ticker_s": d["ticker_s"],
        "ratings_other_s": d["ratings_other_s"],
        "save_ckpt_s": d["save_ckpt_s"],
        "harness_s": d["harness_s"],
        "money_gap_max_abs": d["money_gap_max_abs"],
        "pass_pool_cover_ge_2s": g2["pass_pool_cover_ge_2s"],
        "y0_save_s": y0["save_s"],
        "y0_load_ms": y0["load_ms"],
        "y0_ttdb_stored_mib": y0["ttdb_stored_mib"],
        "y200_save_s": y200["save_s"],
        "y200_load_ms": y200["load_ms"],
        "y200_ttdb_stored_mib": y200["ttdb_stored_mib"],
        "y200_ttdb_uncompressed_mib": y200["ttdb_uncompressed_mib"],
        "y200_utf8_mib": round(y200["store_utf8_bytes"] / (1024 * 1024), 3),
        "desktop_rss_mib_doc": V1_DOC_DESKTOP_RSS_MIB,
        "desktop_rss_source": V1_DOC_DESKTOP_RSS_SOURCE,
        "fast_suite_s_doc": V1_DOC_FAST_SUITE_S,
        "fast_suite_source": V1_DOC_FAST_SUITE_SOURCE,
    }


def _parse_perf_ratchet_stderr(text: str) -> dict[str, Any]:
    out: dict[str, Any] = {"raw_lines": []}
    for line in text.splitlines():
        if "[perf_ratchet]" in line:
            out["raw_lines"].append(line.strip())
    m = re.search(
        r"mean=([0-9.]+)ms\s+p50=([0-9.]+)ms\s+p99=([0-9.]+)ms\s+max=([0-9.]+)ms\s+\|\s+"
        r"TTD2\s+enc=([0-9.]+)ms\s+dec=([0-9.]+)ms\s+size=([0-9]+)B\s+\|\s+"
        r"RSS\(gd=([0-9.]+),imp=([0-9.]+),40s=([0-9.]+),end=([0-9.]+)\)MiB\s+\|\s+living=([0-9]+)",
        text,
    )
    if m:
        out.update(
            {
                "mean_ms": float(m.group(1)),
                "p50_ms": float(m.group(2)),
                "p99_ms": float(m.group(3)),
                "max_ms": float(m.group(4)),
                "ttd2_enc_ms": float(m.group(5)),
                "ttd2_dec_ms": float(m.group(6)),
                "ttd2_size_bytes": int(m.group(7)),
                "rss_gd_mib": float(m.group(8)),
                "rss_import_mib": float(m.group(9)),
                "rss_40s_mib": float(m.group(10)),
                "rss_end_mib": float(m.group(11)),
                "living_end": int(m.group(12)),
            }
        )
    hooks: list[dict[str, Any]] = []
    in_hooks = False
    for line in text.splitlines():
        if "per-hook mean ms" in line:
            in_hooks = True
            continue
        if in_hooks:
            hm = re.match(r"^\s+([A-Za-z0-9_]+)\s+([0-9.]+)\s+ms\s*$", line)
            if hm:
                hooks.append({"hook": hm.group(1), "mean_ms": float(hm.group(2))})
            elif hooks:
                break
    out["top_hooks"] = hooks
    return out


def _parse_nextest_summary(stdout: str, stderr: str) -> dict[str, Any]:
    combined = stdout + "\n" + stderr
    m = re.search(
        r"Summary\s+\[\s*([0-9.]+)s\]\s+([0-9]+)\s+tests?\s+run:\s+([0-9]+)\s+passed(?:,\s+([0-9]+)\s+failed)?(?:,\s+([0-9]+)\s+skipped)?",
        combined,
    )
    suite_counts: dict[str, dict[str, int]] = {}
    for line in combined.splitlines():
        pm = re.search(r"\b(PASS|FAIL)\s+\[\s*[0-9.]+s\]\s+\([0-9]+/[0-9]+\)\s+([A-Za-z0-9_:.-]+)::([A-Za-z0-9_]+)\s+([A-Za-z0-9_:-]+)", line)
        if pm:
            status, pkg, bin_name, _test_name = pm.group(1), pm.group(2), pm.group(3), pm.group(4)
            key = f"{pkg}::{bin_name}"
            bucket = suite_counts.setdefault(key, {"passed": 0, "failed": 0})
            if status == "PASS":
                bucket["passed"] += 1
            else:
                bucket["failed"] += 1
    return {
        "nextest_reported_s": float(m.group(1)) if m else None,
        "tests_run": int(m.group(2)) if m else None,
        "passed": int(m.group(3)) if m else None,
        "failed": int(m.group(4)) if (m and m.group(4)) else 0,
        "skipped": int(m.group(5)) if (m and m.group(5)) else 0,
        "suites": suite_counts,
    }


def _count_po_file(path: pathlib.Path) -> dict[str, Any]:
    txt = path.read_text(encoding="utf-8")
    blocks = txt.split("\n\n")
    non_empty = 0
    empty_msgstr = 0
    for b in blocks:
        m_id = re.search(r'^msgid\s+"(.*)"', b, re.M)
        if not m_id:
            continue
        if m_id.group(1) == "" and "msgstr[0]" not in b and '\n"' not in b.split("msgstr")[0]:
            continue
        non_empty += 1
        lines = b.splitlines()
        mi = next((i for i, ln in enumerate(lines) if ln.startswith("msgstr")), None)
        if mi is None:
            empty_msgstr += 1
            continue
        val = "".join(re.findall(r'"(.*)"', "\n".join(lines[mi:])))
        if not val:
            empty_msgstr += 1
    return {"path": str(path.relative_to(REPO_ROOT)), "entries": non_empty, "empty_msgstr": empty_msgstr}


def run_perf(evidence_dir: pathlib.Path, oracle_root: pathlib.Path, target_dir: pathlib.Path) -> dict[str, Any]:
    perf_dir = evidence_dir / "perf"
    perf_dir.mkdir(parents=True, exist_ok=True)
    sim_cli = _sim_cli_path(target_dir)
    env = _base_env(target_dir)
    data_dir = REPO_ROOT / "assets" / "data"
    y200_fixture = V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "y200_prestate.json"

    print("[perf] Loading v1 baseline from rebench_w10_clean_800s.json...")
    v1 = _extract_v1_rebench(REPO_ROOT, oracle_root)

    print("[perf] Running v2 sim-cli validate-data...")
    vd_proc, vd_wall_s = _run([str(sim_cli), "validate-data", "--data-dir", str(data_dir)], env=env)
    validate_data = json.loads(vd_proc.stdout.strip().splitlines()[-1])
    validate_data["wall_ms"] = round(vd_wall_s * 1000.0, 3)

    print("[perf] Running v2 sim-cli import-save --ttd2-bench...")
    imp_proc, imp_wall_s = _run([str(sim_cli), "import-save", "--in", str(y200_fixture), "--ttd2-bench"], env=env)
    ttd2_import = json.loads(imp_proc.stdout.strip().splitlines()[-1])
    ttd2_import["wall_ms"] = round(imp_wall_s * 1000.0, 3)

    print("[perf] Generating shared 200-fight batch & benchmarking v1 fight_core_py.dll vs v2 sim-cli fight-batch...")
    batch_jsonl = perf_dir / "fight_batch_200.jsonl"
    _generate_200_fight_batch(data_dir, batch_jsonl)
    v1_fight = _bench_v1_fight_dll(oracle_root, batch_jsonl)

    fb_ser_out = perf_dir / "fight_batch_200_serial_out.jsonl"
    fb_par_out = perf_dir / "fight_batch_200_parallel_out.jsonl"
    fb_ser_p, fb_ser_wall = _run(
        [str(sim_cli), "fight-batch", "--data-dir", str(data_dir), "--input", str(batch_jsonl), "--out", str(fb_ser_out)],
        env=env,
    )
    fb_ser = json.loads(fb_ser_p.stdout.strip().splitlines()[-1])
    fb_ser["cli_wall_ms"] = round(fb_ser_wall * 1000.0, 3)

    fb_par_p, fb_par_wall = _run(
        [
            str(sim_cli), "fight-batch", "--data-dir", str(data_dir),
            "--input", str(batch_jsonl), "--out", str(fb_par_out), "--parallel",
        ],
        env=env,
    )
    fb_par = json.loads(fb_par_p.stdout.strip().splitlines()[-1])
    fb_par["cli_wall_ms"] = round(fb_par_wall * 1000.0, 3)

    # Verify exact winner agreement across all 200 fights between serial and parallel v2.
    ser_lines = [json.loads(ln) for ln in fb_ser_out.read_text(encoding="utf-8").splitlines() if ln.strip()]
    par_lines = [json.loads(ln) for ln in fb_par_out.read_text(encoding="utf-8").splitlines() if ln.strip()]
    ser_par_matches = sum(
        1 for a, b in zip(ser_lines, par_lines)
        if a["winner"] == b["winner"] and a["ending"] == b["ending"] and abs(a["time_s"] - b["time_s"]) <= 1e-9
    )

    soaks: dict[str, Any] = {}
    for label, mode, budget in (
        ("off", "off", 2400),
        ("compact", "compact", 2400),
        ("full_6000", "full", 6000),
        ("live_2400", "full", 2400),
    ):
        print(f"[perf] Running v2 sim-cli soak 1x800s ({label})...")
        out_path = perf_dir / f"soak_800_{label}.json"
        sp, s_wall = _run(
            [
                str(sim_cli), "soak", "--data-dir", str(data_dir),
                "--seeds", "1", "--seasons", "800",
                "--ratings", mode, "--budget", str(budget),
                "--seed", "11", "--out", str(out_path),
            ],
            env=env,
            timeout=300,
        )
        s_json = json.loads(sp.stdout.strip().splitlines()[-1])
        s_json["cli_wall_s"] = round(s_wall, 3)
        soaks[label] = s_json

    print("[perf] Running cargo nextest --release -p sim-session --test perf_ratchet --no-capture...")
    pr_proc, pr_wall_s = _run(
        ["cargo", "nextest", "run", "--release", "-p", "sim-session", "--test", "perf_ratchet", "--no-capture"],
        cwd=V2_ROOT,
        env=env,
        timeout=300,
        check=False,
    )
    pr_combined = pr_proc.stdout + "\n" + pr_proc.stderr
    (perf_dir / "perf_ratchet.log").write_text(pr_combined, encoding="utf-8")
    perf_ratchet = _parse_perf_ratchet_stderr(pr_combined)
    perf_ratchet["command_wall_s"] = round(pr_wall_s, 3)
    perf_ratchet["ok"] = pr_proc.returncode == 0
    perf_ratchet["returncode"] = pr_proc.returncode
    if pr_proc.returncode != 0:
        panic_m = re.search(r"panicked at [^\n]+:\n([^\n]+)", pr_combined)
        perf_ratchet["failure_reason"] = panic_m.group(1).strip() if panic_m else f"exit code {pr_proc.returncode}"

    print("[perf] Running warm cargo nextest run --workspace...")
    nx_proc, nx_wall_s = _run(
        ["cargo", "nextest", "run", "--workspace"],
        cwd=V2_ROOT,
        env=env,
        timeout=300,
        check=False,
    )
    nextest_ws = _parse_nextest_summary(nx_proc.stdout, nx_proc.stderr)
    nextest_ws["command_wall_s"] = round(nx_wall_s, 3)
    nextest_ws["ok"] = nx_proc.returncode == 0
    nextest_ws["returncode"] = nx_proc.returncode
    (perf_dir / "nextest_workspace.log").write_text(nx_proc.stdout + "\n" + nx_proc.stderr, encoding="utf-8")

    # Read real-GPU Desktop RSS report + build manifest + Web bundle budget.
    rss_path = DESKTOP_PACKED_DIR / "rss-report.json"
    rss_report = _read_json(rss_path) if rss_path.is_file() else None
    manifest_path = DESKTOP_PACKED_DIR / "build-manifest.json"
    build_manifest = _read_json(manifest_path) if manifest_path.is_file() else None

    bb_proc, _ = _run(["node", str(WEB_ROOT / "scripts" / "check_bundle_budget.mjs")], cwd=WEB_ROOT, check=False)
    bb_m = re.search(r"Core Total:\s+raw=([0-9.]+)\s+MiB\s+gzip=([0-9.]+)\s+MiB\s+budget=([0-9.]+)\s+MiB", bb_proc.stdout)
    bundle_budget = {
        "ok": bb_proc.returncode == 0,
        "core_raw_mib": float(bb_m.group(1)) if bb_m else None,
        "core_gzip_mib": float(bb_m.group(2)) if bb_m else None,
        "budget_gzip_mib": float(bb_m.group(3)) if bb_m else None,
        "stdout": bb_proc.stdout.strip(),
    }

    result = {
        "timestamp": _now_iso(),
        "v1_baseline": v1,
        "v1_fight_dll_200": v1_fight,
        "v2_validate_data": validate_data,
        "v2_ttd2_import": ttd2_import,
        "v2_fight_batch_200_serial": fb_ser,
        "v2_fight_batch_200_parallel": fb_par,
        "v2_fight_ser_par_exact_matches": ser_par_matches,
        "v2_soaks_800s": soaks,
        "v2_perf_ratchet_y200_40s": perf_ratchet,
        "v2_nextest_workspace": nextest_ws,
        "v2_desktop_rss_report": rss_report,
        "v2_desktop_build_manifest": build_manifest,
        "v2_web_bundle_budget": bundle_budget,
    }
    _write_json(perf_dir / "perf_results.json", result)
    print(f"[perf] Saved {perf_dir / 'perf_results.json'}")
    return result


def run_parity(evidence_dir: pathlib.Path, oracle_root: pathlib.Path, target_dir: pathlib.Path) -> dict[str, Any]:
    parity_dir = evidence_dir / "parity"
    parity_dir.mkdir(parents=True, exist_ok=True)
    env = _base_env(target_dir)
    sim_cli = _sim_cli_path(target_dir)
    data_dir = REPO_ROOT / "assets" / "data"

    oracle_manifest = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "oracle_manifest.json")
    oracle_deviations = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "oracle_deviations.json")
    coverage = _read_json(V2_ROOT / "parity" / "coverage_summary.json")
    query_map_v2 = _read_json(V2_ROOT / "parity" / "query_map_v2.json")
    actions_inv = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "actions_inventory.json")
    action_vecs = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "action_vectors.json")
    esc_truth = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "esc_router_truth.json")
    combat_vecs = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "combat_vectors.json")
    step_deltas = _read_json(V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "step_replay_deltas.json")
    fuzz_jsonl = V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "combat_dll_fuzz_200.jsonl"
    fuzz_count = sum(1 for ln in fuzz_jsonl.read_text(encoding="utf-8").splitlines() if ln.strip())

    # Validate data counts directly from sim-cli.
    vd_proc, _ = _run([str(sim_cli), "validate-data", "--data-dir", str(data_dir)], env=env)
    vd = json.loads(vd_proc.stdout.strip().splitlines()[-1])

    dao_do_map = _read_json(data_dir / "dao_do_map.json")
    dao_do_masteries = _read_json(data_dir / "dao_do_masteries.json")
    dao_do_stats = {
        "nodes": len(dao_do_map["nodes"]),
        "edges": len(dao_do_map["edges"]),
        "unique_clusters": len({n.get("cluster") for n in dao_do_map["nodes"] if n.get("cluster") is not None}),
        "areas": len({n.get("area") for n in dao_do_map["nodes"] if n.get("area") is not None}),
        "starts": sum(1 for n in dao_do_map["nodes"] if n.get("kind") == "start"),
        "keystones": sum(1 for n in dao_do_map["nodes"] if n.get("kind") == "keystone"),
        "notables": sum(1 for n in dao_do_map["nodes"] if n.get("kind") == "notable"),
        "mastery_groups": len(dao_do_masteries.get("groups", {})),
    }

    # Run EscRouter / shell unit test suite live.
    print("[parity] Running web shell unit tests (EscRouter 40,960/40,960)...")
    sh_proc, sh_wall = _run(["node", str(WEB_ROOT / "scripts" / "test-shell-units.mjs")], cwd=WEB_ROOT)
    esc_pass = "40960" in sh_proc.stdout or "40,960" in sh_proc.stdout

    # Run parallel determinism suite (1T==2T==16T) live.
    print("[parity] Running sim-session parallel determinism tests...")
    par_proc, par_wall = _run(
        ["cargo", "nextest", "run", "-p", "sim-session", "--features", "parallel"],
        cwd=V2_ROOT,
        env=env,
        timeout=300,
        check=False,
    )
    par_summary = _parse_nextest_summary(par_proc.stdout, par_proc.stderr)
    par_summary["command_wall_s"] = round(par_wall, 3)
    par_summary["ok"] = par_proc.returncode == 0
    par_summary["returncode"] = par_proc.returncode

    # Reuse nextest_workspace.log if run_perf already ran, else run workspace nextest once.
    ws_log = evidence_dir / "perf" / "nextest_workspace.log"
    if ws_log.is_file():
        ws_summary = _parse_nextest_summary(ws_log.read_text(encoding="utf-8"), "")
    else:
        print("[parity] Running cargo nextest run --workspace...")
        nx_proc, nx_wall = _run(
            ["cargo", "nextest", "run", "--workspace"],
            cwd=V2_ROOT,
            env=env,
            timeout=300,
            check=False,
        )
        ws_log.parent.mkdir(parents=True, exist_ok=True)
        ws_log.write_text(nx_proc.stdout + "\n" + nx_proc.stderr, encoding="utf-8")
        ws_summary = _parse_nextest_summary(nx_proc.stdout, nx_proc.stderr)
        ws_summary["command_wall_s"] = round(nx_wall, 3)
        ws_summary["ok"] = nx_proc.returncode == 0
        ws_summary["returncode"] = nx_proc.returncode

    # Parse PO counts live.
    l10n = {
        loc: _count_po_file(REPO_ROOT / "assets" / "l10n" / "ui" / f"{loc}.po")
        for loc in ("en", "vi", "zh_CN")
    }

    # Extract action/combat/step fixture counts safely regardless of container shape.
    def _len_of(obj: Any, *keys: str) -> int:
        if isinstance(obj, list):
            return len(obj)
        if isinstance(obj, dict):
            for k in keys:
                if k in obj and isinstance(obj[k], (list, dict)):
                    return len(obj[k])
        return 0

    result = {
        "timestamp": _now_iso(),
        "oracle": {
            "tag": oracle_manifest.get("tag"),
            "commit": oracle_manifest.get("commit"),
            "deviations_count": len(oracle_deviations.get("deviations", [])),
            "oracle_git": _oracle_git_status(oracle_root),
        },
        "data_counts": vd["counts"],
        "dao_do_stats": dao_do_stats,
        "active_json_count": vd["active_json_count"],
        "w_meta": vd["w_meta"],
        "fixtures": {
            "combat_dll_fuzz_200": fuzz_count,
            "combat_vectors_top_keys": list(combat_vecs.keys()) if isinstance(combat_vecs, dict) else [],
            "combat_vectors_counts": (
                {k: len(v) for k, v in combat_vecs.items() if isinstance(v, (list, dict))}
                if isinstance(combat_vecs, dict) else {}
            ),
            "actions_inventory_count": (
                len(actions_inv.get("router_actions", []))
                + len(actions_inv.get("turn_verbs", []))
                + len(actions_inv.get("god_mode_ops", []))
            ) if isinstance(actions_inv, dict) else 0,
            "actions_inventory_breakdown": (
                {
                    "router_actions": len(actions_inv.get("router_actions", [])),
                    "turn_verbs": len(actions_inv.get("turn_verbs", [])),
                    "god_mode_ops": len(actions_inv.get("god_mode_ops", [])),
                    "god_mode_story_seeds": len(actions_inv.get("god_mode_story_seeds", [])),
                }
                if isinstance(actions_inv, dict)
                else {}
            ),
            "action_vectors_count": _len_of(action_vecs, "vectors", "cases", "entries"),
            "step_replay_deltas_keys": (
                {k: len(v) for k, v in step_deltas.items() if isinstance(v, (list, dict))}
                if isinstance(step_deltas, dict) else {}
            ),
            "esc_router_truth_count": _len_of(esc_truth, "vectors", "cases", "rows", "entries"),
        },
        "coverage_summary_counts": coverage["counts"],
        "query_map_v2_counts": query_map_v2["counts"],
        "l10n_po": l10n,
        "esc_router_live_test": {
            "ok": sh_proc.returncode == 0,
            "wall_s": round(sh_wall, 3),
            "mentions_40960": esc_pass,
            "stdout_tail": sh_proc.stdout.strip().splitlines()[-10:],
        },
        "nextest_workspace": ws_summary,
        "nextest_sim_session_parallel": par_summary,
    }
    _write_json(parity_dir / "parity_results.json", result)
    print(f"[parity] Saved {parity_dir / 'parity_results.json'}")
    return result


def _wait_http_ok(url: str, timeout_s: float = 25.0) -> None:
    deadline = time.time() + timeout_s
    last_err = ""
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(url, timeout=2.0) as resp:
                if 200 <= resp.status < 400:
                    return
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_err = str(exc)
        time.sleep(0.25)
    raise RuntimeError(f"Timed out waiting for {url}: {last_err}")


def _kill_proc_tree(proc: subprocess.Popen[str]) -> None:
    if proc.poll() is not None:
        return
    if sys.platform == "win32":
        subprocess.run(
            ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
            capture_output=True,
            check=False,
        )
    else:
        proc.terminate()
    try:
        proc.wait(timeout=8)
    except subprocess.TimeoutExpired:
        proc.kill()


def _capture_v1_godot(
    evidence_dir: pathlib.Path, oracle_root: pathlib.Path, godot_bin: pathlib.Path
) -> dict[str, Any]:
    v1_dir = evidence_dir / "v1"
    v1_dir.mkdir(parents=True, exist_ok=True)
    targets = ",".join(s["v1_target"] for s in MATCHED_SCREENS)
    log_path = v1_dir / "capture.jsonl"
    cmd = [
        str(godot_bin),
        "--windowed",
        "--resolution", "1280x720",
        "--path", str(oracle_root),
        "-s", "res://tools/qa/capture_screen.gd",
        "--",
        f"--targets={targets}",
        "--res=1280x720",
        "--locale=en",
        "--seed=7",
        "--wait-frames=10",
        f"--out={v1_dir}",
        f"--log={log_path}",
    ]
    print(f"[visuals] Launching ONE batched v1 Godot capture: targets={targets}...")
    proc, wall_s = _run(cmd, timeout=240, check=False)
    (v1_dir / "godot_stdout.log").write_text(proc.stdout + "\n" + proc.stderr, encoding="utf-8")
    if proc.returncode != 0:
        raise RuntimeError(
            f"v1 capture_screen.gd failed (rc={proc.returncode}). See {v1_dir / 'godot_stdout.log'}\n"
            f"TAIL:\n{(proc.stdout + proc.stderr)[-2000:]}"
        )

    shots: dict[str, Any] = {}
    for scr in MATCHED_SCREENS:
        p = v1_dir / scr["v1_file"]
        if not p.is_file() or p.stat().st_size == 0:
            raise RuntimeError(f"Missing or empty v1 screenshot: {p}")
        with Image.open(p) as im:
            shots[scr["id"]] = {
                "path": str(p),
                "width": im.width,
                "height": im.height,
                "bytes": p.stat().st_size,
            }

    audit_path = v1_dir / "audit-summary.json"
    audit_summary = _read_json(audit_path) if audit_path.is_file() else None
    return {
        "ok": True,
        "wall_s": round(wall_s, 3),
        "shots": shots,
        "audit_summary": audit_summary,
    }


def _start_dist_preview_server(port: int) -> tuple[socketserver.ThreadingTCPServer, threading.Thread]:
    """Serves built v2/apps/web/dist/ FIRST, falling back to repo assets/ and fixtures/y200_prestate.json.

    Needed because v2/apps/web/vite.config.ts `serveRepoAssetsPlugin` currently intercepts ALL
    `/assets/*` requests in `configurePreviewServer`, shadowing built `dist/assets/*.{js,css,wasm}`.
    """
    dist_root = (WEB_ROOT / "dist").resolve()
    assets_root = (REPO_ROOT / "assets").resolve()
    y200_path = (V2_ROOT / "tests" / "sim-oracle-tests" / "fixtures" / "y200_prestate.json").resolve()
    mime_map = {
        ".html": "text/html; charset=utf-8",
        ".js": "application/javascript; charset=utf-8",
        ".mjs": "application/javascript; charset=utf-8",
        ".css": "text/css; charset=utf-8",
        ".wasm": "application/wasm",
        ".json": "application/json; charset=utf-8",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".webp": "image/webp",
        ".svg": "image/svg+xml",
        ".ogg": "audio/ogg",
        ".mp3": "audio/mpeg",
        ".wav": "audio/wav",
        ".ttf": "font/ttf",
        ".otf": "font/otf",
        ".woff2": "font/woff2",
    }

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            return

        def _send_file(self, fp: pathlib.Path) -> None:
            size = fp.stat().st_size
            ctype = mime_map.get(fp.suffix.lower()) or mimetypes.guess_type(str(fp))[0] or "application/octet-stream"
            rng = self.headers.get("Range")
            if rng and rng.startswith("bytes="):
                m = re.match(r"^bytes=(\d*)-(\d*)$", rng.strip())
                if m:
                    start = int(m.group(1)) if m.group(1) else 0
                    end = min(int(m.group(2)), size - 1) if m.group(2) else size - 1
                    if 0 <= start <= end < size:
                        length = end - start + 1
                        self.send_response(206)
                        self.send_header("Content-Type", ctype)
                        self.send_header("Accept-Ranges", "bytes")
                        self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
                        self.send_header("Content-Length", str(length))
                        self.end_headers()
                        with fp.open("rb") as fh:
                            fh.seek(start)
                            self.wfile.write(fh.read(length))
                        return
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(size))
            self.end_headers()
            with fp.open("rb") as fh:
                while True:
                    chunk = fh.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)

        def do_GET(self) -> None:  # noqa: N802
            raw_path = urllib.parse.urlsplit(self.path).path
            decoded = urllib.parse.unquote(raw_path)
            if decoded == "/fixtures/y200_prestate.json" and y200_path.is_file():
                self._send_file(y200_path)
                return
            rel = decoded.lstrip("/") or "index.html"
            # 1. Serve built dist/ first (fixes shadowed /assets/index-*.{js,css,wasm}).
            cand_dist = (dist_root / rel).resolve()
            if (cand_dist == dist_root or str(cand_dist).startswith(str(dist_root) + os.sep)) and cand_dist.is_file():
                self._send_file(cand_dist)
                return
            # 2. Fallback to repo assets/ for /assets/* game data, art, and audio.
            if decoded.startswith("/assets/"):
                sub = decoded[len("/assets/"):].lstrip("/")
                cand_asset = (assets_root / sub).resolve()
                if (cand_asset == assets_root or str(cand_asset).startswith(str(assets_root) + os.sep)) and cand_asset.is_file():
                    self._send_file(cand_asset)
                    return
            # 3. SPA fallback for non-asset routes.
            if not decoded.startswith("/assets/") and (dist_root / "index.html").is_file():
                self._send_file(dist_root / "index.html")
                return
            self.send_response(404)
            self.end_headers()

    class ReusableServer(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    srv = ReusableServer(("127.0.0.1", port), Handler)
    th = threading.Thread(target=srv.serve_forever, daemon=True)
    th.start()
    return srv, th


def _probe_vite_preview_shadow_bug(port: int) -> dict[str, Any]:
    """Quickly checks whether stock `vite preview` shadows built `dist/assets/*.js`."""
    vite_js = WEB_ROOT / "node_modules" / "vite" / "bin" / "vite.js"
    dist_index = (WEB_ROOT / "dist" / "index.html").read_text(encoding="utf-8")
    m = re.search(r'src="(/assets/[^"]+\.js)"', dist_index)
    bundle_path = m.group(1) if m else None
    if not vite_js.is_file() or not bundle_path:
        return {"checked": False}
    proc = subprocess.Popen(
        ["node", str(vite_js), "preview", "--port", str(port), "--strictPort", "--host", "127.0.0.1"],
        cwd=str(WEB_ROOT),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    try:
        _wait_http_ok(f"http://127.0.0.1:{port}/", timeout_s=15.0)
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}{bundle_path}", timeout=3.0) as resp:
                status = resp.status
        except urllib.error.HTTPError as exc:
            status = exc.code
        return {"checked": True, "bundle_path": bundle_path, "http_status": status, "shadowed": status == 404}
    finally:
        _kill_proc_tree(proc)


def _capture_v2_playwright(evidence_dir: pathlib.Path, port: int) -> dict[str, Any]:
    v2_dir = evidence_dir / "v2"
    v2_dir.mkdir(parents=True, exist_ok=True)
    dist_index = WEB_ROOT / "dist" / "index.html"
    if not dist_index.is_file():
        raise FileNotFoundError(f"Built web dist missing: {dist_index}")

    vite_probe = _probe_vite_preview_shadow_bug(port)
    use_fallback = bool(vite_probe.get("shadowed", False))
    server_proc: subprocess.Popen[str] | None = None
    py_server: socketserver.ThreadingTCPServer | None = None
    if use_fallback:
        print(
            f"[visuals] DETECTED vite preview shadowing bug: {vite_probe['bundle_path']} returned HTTP {vite_probe['http_status']}. "
            f"Serving exact built dist/ on 127.0.0.1:{port} with dist-first precedence..."
        )
        py_server, _ = _start_dist_preview_server(port)
    else:
        vite_js = WEB_ROOT / "node_modules" / "vite" / "bin" / "vite.js"
        server_cmd = [
            "node", str(vite_js), "preview",
            "--port", str(port), "--strictPort", "--host", "127.0.0.1",
        ]
        print(f"[visuals] Starting v2 vite preview on http://127.0.0.1:{port} ...")
        server_proc = subprocess.Popen(
            server_cmd,
            cwd=str(WEB_ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    script_path = v2_dir / "_capture_v2.mjs"
    pw_entry = (WEB_ROOT / "node_modules" / "@playwright" / "test" / "index.mjs").as_uri()
    mjs = f"""
import fs from "node:fs";
import path from "node:path";
import {{ chromium }} from "{pw_entry}";

const baseUrl = "http://127.0.0.1:{port}";
const outDir = {json.dumps(str(v2_dir))};
const summaryPath = path.join(outDir, "capture_v2.json");

const WEBGL_ERR = /webgl|three\\.webgl|shader error|gl_invalid|context lost|could not compile shader/i;
const BENIGN_PERF = /GPU stall due to ReadPixels/i;

const browser = await chromium.launch({{
  headless: true,
  args: [
    "--headless=new",
    "--enable-unsafe-swiftshader",
    "--use-gl=angle",
    "--use-angle=swiftshader-webgl",
    "--js-flags=--expose-gc",
  ],
}});

const consoleErrors = [];
const webglWarnings = [];
const pageErrors = [];
const shots = {{}};

try {{
  const context = await browser.newContext({{ viewport: {{ width: 1280, height: 720 }} }});
  const page = await context.newPage();
  page.setDefaultTimeout(45000);
  page.on("console", (msg) => {{
    const text = msg.text();
    if (msg.type() === "error") consoleErrors.push(text);
    else if (msg.type() === "warning" && WEBGL_ERR.test(text) && !BENIGN_PERF.test(text)) webglWarnings.push(text);
  }});
  page.on("pageerror", (err) => pageErrors.push(err.message));

  const tBoot = Date.now();
  await page.goto(baseUrl, {{ waitUntil: "domcontentloaded" }});
  await page.getByTestId("stat-transport").waitFor({{ state: "visible" }});
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="stat-transport"]');
    return el && el.textContent && el.textContent.trim() === "wasm-worker";
  }}, {{ timeout: 30000 }});

  await page.getByTestId("btn-import-y200").click();
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="stat-living"]');
    return el && el.textContent && el.textContent.trim() === "5,112";
  }}, {{ timeout: 45000 }});
  await page.waitForTimeout(700);
  const bootMs = Date.now() - tBoot;

  const snap = async (id, extraMeta = {{}}) => {{
    const t0 = Date.now();
    const file = path.join(outDir, `${{id}}.png`);
    const buf = await page.screenshot({{ path: file, fullPage: false, timeout: 25000 }});
    const metrics = await page.evaluate(async (b64) => {{
      const res = await fetch(`data:image/png;base64,${{b64}}`);
      const bmp = await createImageBitmap(await res.blob());
      const c = document.createElement("canvas");
      c.width = bmp.width; c.height = bmp.height;
      const ctx = c.getContext("2d");
      ctx.drawImage(bmp, 0, 0);
      bmp.close();
      const {{ data, width, height }} = ctx.getImageData(0, 0, c.width, c.height);
      let sum = 0, sumSq = 0, n = 0;
      for (let i = 0; i < data.length; i += 64) {{
        const lum = 0.2126 * data[i] + 0.7152 * data[i+1] + 0.0722 * data[i+2];
        sum += lum; sumSq += lum * lum; n++;
      }}
      const mean = sum / Math.max(n, 1);
      const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(n, 1) - mean * mean));
      return {{ width, height, meanLum: Number(mean.toFixed(2)), stdDevLum: Number(stdDev.toFixed(2)) }};
    }}, buf.toString("base64"));
    const overflow = await page.evaluate(() => ({{
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }}));
    shots[id] = {{
      path: file,
      bytes: buf.byteLength,
      captureMs: Date.now() - t0,
      ...metrics,
      overflowX: overflow.scrollWidth > overflow.clientWidth + 1,
      ...extraMeta,
    }};
    console.log(`V2_SHOT ${{id}} -> ${{file}} (${{metrics.width}}x${{metrics.height}}, ${{buf.byteLength}} B, std=${{metrics.stdDevLum}})`);
  }};

  const openRail = async (id) => {{
    const btn = page.getByTestId(`btn-open-window-${{id}}`);
    if (await btn.isVisible().catch(() => false)) {{
      await btn.click();
      return;
    }}
    await page.getByTestId("btn-rail-more").click();
    await btn.waitFor({{ state: "visible", timeout: 5000 }});
    await btn.click();
  }};

  // 1. Map + Rosewood HUD
  await snap("map", {{ bootMs }});

  // 2. Character / StatSheet
  await openRail("character");
  await page.getByTestId("character-name").waitFor({{ state: "visible", timeout: 45000 }});
  await page.waitForTimeout(400);
  await snap("character");

  // 3. Sect Overview & Roster
  await openRail("sect");
  await page.getByTestId("sect-name").waitFor({{ state: "visible", timeout: 25000 }});
  await page.waitForTimeout(400);
  const sectRows = Number((await page.getByTestId("sect-roster-virtual").getAttribute("data-total-rows")) ?? "0");
  await snap("sect", {{ rosterRows: sectRows }});

  // 4. Local Market
  await openRail("market");
  await page.getByTestId("market-name").waitFor({{ state: "visible", timeout: 25000 }});
  await page.waitForTimeout(400);
  await snap("market");

  // 5. Wiki / Dao Codex (F1)
  await page.keyboard.press("F1");
  await page.waitForFunction(() => {{
    const el = document.querySelector('[data-testid="wiki-total"]');
    return el && Number((el.textContent ?? "0").replace(/,/g, "").trim()) > 0;
  }}, {{ timeout: 25000 }});
  await page.waitForTimeout(400);
  const wikiTotal = Number(((await page.getByTestId("wiki-total").textContent()) ?? "0").replace(/,/g, "").trim());
  await snap("wiki", {{ wikiTotal }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);

  // 6. Dao Do (8,066-node constellation — default zoomed-in Start Vortex view matching v1 03_dao_do.png)
  await openRail("dao_do");
  await page.getByTestId("dao-do-screen").waitFor({{ state: "visible", timeout: 20000 }});
  await page.waitForFunction(() => {{
    const fn = window.__ttdDaoDoStats;
    if (typeof fn !== "function") return false;
    const s = fn();
    return s.mode === "main" && s.nodeCount === 8066 && s.render.mounted;
  }}, {{ timeout: 60000 }});
  // Wait for painted medallion atlases & halos (sheets 0-3) to finish uploading (up to ~12s).
  let daoAtlasReady = false;
  try {{
    await page.waitForFunction(() => {{
      const s = window.__ttdDaoDoStats?.();
      return Boolean(s && s.atlasReady === true);
    }}, {{ timeout: 12000 }});
    daoAtlasReady = true;
  }} catch {{
    daoAtlasReady = false;
  }}
  if (daoAtlasReady) {{
    try {{
      await page.getByTestId("dao-loading").waitFor({{ state: "detached", timeout: 3000 }});
    }} catch {{
      // Proceed even if non-blocking corner badge remains visible.
    }}
  }}
  await page.waitForTimeout(300);
  const daoStats = await page.evaluate(() => window.__ttdDaoDoStats?.() ?? null);
  await snap("dao_do", {{ nodeCount: daoStats?.nodeCount, edgeCount: daoStats?.edgeCount, clusterCount: daoStats?.clusterCount, atlasReady: daoStats?.atlasReady ?? daoAtlasReady }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);
  const daoEscClosed = (await page.getByTestId("full-screen-host").count()) === 0;
  if (!daoEscClosed && (await page.getByTestId("btn-fullscreen-back").count()) > 0) {{
    await page.getByTestId("btn-fullscreen-back").click();
    await page.getByTestId("full-screen-host").waitFor({{ state: "detached", timeout: 10000 }});
  }}
  shots["dao_do"].escClosed = daoEscClosed;

  // 7. Combat / Fight P4a (captured last; also probes Esc & duplicate back-button overlap honestly)
  await openRail("fight");
  await page.getByTestId("fight-screen").waitFor({{ state: "visible", timeout: 20000 }});
  await page.getByTestId("fight-loading").waitFor({{ state: "detached", timeout: 60000 }});
  const fightStats = await page.waitForFunction(() => {{
    const fn = window.__ttdFightStats;
    if (typeof fn !== "function") return null;
    const s = fn();
    return s.render.mounted && s.info.durationMs > 0 ? s : null;
  }}, {{ timeout: 25000 }}).then((h) => h.jsonValue());
  const playBtn = page.getByTestId("btn-fight-play-pause");
  if (((await playBtn.textContent()) ?? "").trim() === "Pause") {{
    await playBtn.click();
  }}
  const captureMs = Math.min(fightStats.info.durationMs, Math.max(200, Math.round(fightStats.info.durationMs * 0.55)));
  await page.evaluate((ms) => window.__ttdFightControls?.setTimeMs(ms), captureMs);
  await page.getByTestId("input-fight-scrub").fill(String(captureMs));
  await page.waitForTimeout(500);
  await snap("combat", {{
    shaderCount: fightStats.info.shaderCount,
    durationMs: fightStats.info.durationMs,
    captureAtMs: captureMs,
  }});
  await page.keyboard.press("Escape");
  await page.waitForTimeout(300);
  shots["combat"].escClosed = (await page.getByTestId("full-screen-host").count()) === 0;
  shots["combat"].hasLegacyFightBackOverlap = (await page.getByTestId("btn-fight-back").count()) > 0;

  const payload = {{
    ok: true,
    baseUrl,
    bootMs,
    shots,
    consoleErrors,
    webglWarnings,
    pageErrors,
  }};
  fs.writeFileSync(summaryPath, JSON.stringify(payload, null, 2) + "\\n", "utf-8");
}} finally {{
  await browser.close();
}}
"""
    script_path.write_text(mjs, encoding="utf-8")

    try:
        _wait_http_ok(f"http://127.0.0.1:{port}/", timeout_s=25.0)
        proc, wall_s = _run(["node", str(script_path)], cwd=WEB_ROOT, timeout=240, check=False)
        (v2_dir / "playwright_stdout.log").write_text(proc.stdout + "\n" + proc.stderr, encoding="utf-8")
        if proc.returncode != 0:
            raise RuntimeError(
                f"v2 Playwright capture failed (rc={proc.returncode}). See {v2_dir / 'playwright_stdout.log'}\n"
                f"TAIL:\n{(proc.stdout + proc.stderr)[-2000:]}"
            )
        summary = _read_json(v2_dir / "capture_v2.json")
        summary["wall_s"] = round(wall_s, 3)
        summary["vite_preview_probe"] = vite_probe
        summary["served_via"] = "dist-first-preview-fallback" if use_fallback else "vite-preview"
        return summary
    finally:
        if server_proc is not None:
            print(f"[visuals] Stopping v2 vite preview (pid={server_proc.pid})...")
            _kill_proc_tree(server_proc)
        if py_server is not None:
            print(f"[visuals] Stopping dist-first preview server on port {port}...")
            py_server.shutdown()
            py_server.server_close()


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        REPO_ROOT / "assets" / "fonts" / "literata" / "literata_vf.ttf",
        pathlib.Path(r"C:\Windows\Fonts\segoeui.ttf"),
        pathlib.Path(r"C:\Windows\Fonts\arial.ttf"),
    ]
    for fp in candidates:
        if fp.is_file():
            try:
                return ImageFont.truetype(str(fp), size)
            except OSError:
                continue
    return ImageFont.load_default()


def _stitch_contact_sheets(
    evidence_dir: pathlib.Path, v1_res: dict[str, Any], v2_res: dict[str, Any]
) -> list[dict[str, Any]]:
    header_h = 56
    footer_h = 34
    gutter = 12
    pad = 10
    bg = (22, 16, 14)       # Deep rosewood
    bar_bg = (36, 24, 20)   # Elevated rosewood
    gilt = (182, 142, 74)   # Brass/gilt divider
    text_main = (242, 232, 212)
    text_muted = (190, 174, 148)

    font_title = _load_font(22)
    font_label = _load_font(15)
    font_foot = _load_font(13)

    sheets: list[dict[str, Any]] = []
    for scr in MATCHED_SCREENS:
        sid = scr["id"]
        left_p = pathlib.Path(v1_res["shots"][sid]["path"])
        right_p = pathlib.Path(v2_res["shots"][sid]["path"])
        out_p = evidence_dir / f"{sid}_v1_vs_v2.png"

        with Image.open(left_p) as im_l_raw, Image.open(right_p) as im_r_raw:
            im_l = im_l_raw.convert("RGB")
            im_r = im_r_raw.convert("RGB")
            h_img = max(im_l.height, im_r.height)
            total_w = pad + im_l.width + gutter + im_r.width + pad
            total_h = header_h + h_img + footer_h

            canvas = Image.new("RGB", (total_w, total_h), bg)
            draw = ImageDraw.Draw(canvas)

            # Header & footer bands.
            draw.rectangle([0, 0, total_w, header_h - 1], fill=bar_bg)
            draw.line([0, header_h - 1, total_w, header_h - 1], fill=gilt, width=2)
            draw.rectangle([0, header_h + h_img, total_w, total_h], fill=bar_bg)
            draw.line([0, header_h + h_img, total_w, header_h + h_img], fill=gilt, width=1)

            # Center screen title + side labels.
            draw.text((pad + 6, 16), "LEFT: v1 Godot 4.7.1 (oracle-ref-v1, 1280×720)", fill=gilt, font=font_label)
            title_txt = scr["title"]
            tb = draw.textbbox((0, 0), title_txt, font=font_title)
            tw = tb[2] - tb[0]
            draw.text(((total_w - tw) // 2, 13), title_txt, fill=text_main, font=font_title)
            right_lbl = "RIGHT: v2 Rust + WebGL/React (built dist/, 1280×720)"
            rb = draw.textbbox((0, 0), right_lbl, font=font_label)
            draw.text((total_w - pad - 6 - (rb[2] - rb[0]), 16), right_lbl, fill=gilt, font=font_label)

            # Paste screenshots + center gutter line.
            canvas.paste(im_l, (pad, header_h))
            canvas.paste(im_r, (pad + im_l.width + gutter, header_h))
            gx = pad + im_l.width + gutter // 2
            draw.line([gx, header_h, gx, header_h + h_img], fill=gilt, width=2)

            # Footer metadata.
            v1_kb = left_p.stat().st_size / 1024.0
            v2_kb = right_p.stat().st_size / 1024.0
            v2_std = v2_res["shots"][sid].get("stdDevLum", "?")
            foot_left = f"v1: {left_p.name} ({im_l.width}×{im_l.height}, {v1_kb:.1f} KiB)  |  seed=7, en"
            foot_right = f"v2: {right_p.name} ({im_r.width}×{im_r.height}, {v2_kb:.1f} KiB, lumσ={v2_std})  |  Y200 live, en"
            draw.text((pad + 6, header_h + h_img + 9), foot_left, fill=text_muted, font=font_foot)
            frb = draw.textbbox((0, 0), foot_right, font=font_foot)
            draw.text((total_w - pad - 6 - (frb[2] - frb[0]), header_h + h_img + 9), foot_right, fill=text_muted, font=font_foot)

            canvas.save(out_p, format="PNG", optimize=True)

        sheets.append(
            {
                "id": sid,
                "title": scr["title"],
                "path": str(out_p),
                "bytes": out_p.stat().st_size,
                "width": total_w,
                "height": total_h,
            }
        )
        print(f"[visuals] Stitched {out_p} ({total_w}x{total_h}, {out_p.stat().st_size} B)")
    return sheets


def run_visuals(
    evidence_dir: pathlib.Path,
    oracle_root: pathlib.Path,
    godot_bin: pathlib.Path,
    port: int,
) -> dict[str, Any]:
    evidence_dir.mkdir(parents=True, exist_ok=True)
    v1_res = _capture_v1_godot(evidence_dir, oracle_root, godot_bin)
    v2_res = _capture_v2_playwright(evidence_dir, port)
    sheets = _stitch_contact_sheets(evidence_dir, v1_res, v2_res)
    result = {
        "timestamp": _now_iso(),
        "resolution": "1280x720",
        "v1": v1_res,
        "v2": v2_res,
        "contact_sheets": sheets,
        "oracle_git": _oracle_git_status(oracle_root),
    }
    _write_json(evidence_dir / "visuals_results.json", result)
    print(f"[visuals] Saved {evidence_dir / 'visuals_results.json'}")
    return result


def _fmt_speedup(v1_val: float | None, v2_val: float | None) -> str:
    if v1_val is None or v2_val is None or v2_val <= 0:
        return "—"
    ratio = v1_val / v2_val
    return f"**{ratio:.1f}×**" if ratio >= 1.0 else f"{ratio:.2f}× (slower)"


def write_report(
    out_path: pathlib.Path,
    evidence_dir: pathlib.Path,
    perf: dict[str, Any] | None,
    parity: dict[str, Any] | None,
    visuals: dict[str, Any] | None,
) -> None:
    lines: list[str] = [
        "# Ten Thousand Daos — Live v1 vs v2 Comparison Report (Wave 6 Final Integration)",
        "",
        f"- **Generated:** `{_now_iso()}` by `v2/tools/compare_v1_v2.py`",
        f"- **Evidence Root:** `{evidence_dir}`",
    ]
    if parity:
        o = parity["oracle"]
        lines.append(
            f"- **Oracle:** `{o['tag']}` (`{str(o['commit'])[:9]}`) · clean=`{o['oracle_git']['clean']}` · deviations=`{o['deviations_count']}`"
        )
    lines += [
        "",
        "> **Note on visual audit:** Contact sheet metrics below are generated automatically. "
        "Qualitative per-screen visual review is added after manual inspection of all 7 stitched PNGs.",
        "",
    ]

    if perf:
        v1 = perf["v1_baseline"]
        pr = perf["v2_perf_ratchet_y200_40s"]
        tt = perf["v2_ttd2_import"]
        tb = tt["ttd2_bench"]
        vd = perf["v2_validate_data"]
        v1f = perf["v1_fight_dll_200"]
        fbs = perf["v2_fight_batch_200_serial"]
        fbp = perf["v2_fight_batch_200_parallel"]
        soaks = perf["v2_soaks_800s"]
        nx = perf["v2_nextest_workspace"]
        rss = perf["v2_desktop_rss_report"]
        bb = perf["v2_web_bundle_budget"]

        lines += [
            "## 1. Measured Performance Comparison (v1 vs v2)",
            "",
            "| Metric | v1 Baseline | v1 Source | v2 Measured (Live) | Speedup / Delta |",
            "|---|---:|---|---:|---:|",
            f"| `WorldTicker` mean tick | `{v1['world_ticker_mean_ms']:.2f} ms` | `{v1['source']}` (Y1200–Y1400, seed 11) | `{pr.get('mean_ms', 0):.3f} ms` (`perf_ratchet` Y1202×40s, ok=`{pr.get('ok')}`) | {_fmt_speedup(v1['world_ticker_mean_ms'], pr.get('mean_ms'))} |",
            f"| `WorldTicker` p99 tick | `{v1['world_ticker_p99_ms']:.2f} ms` | `{v1['source']}` | `{pr.get('p99_ms', 0):.3f} ms` (`perf_ratchet` Y1202×40s, ok=`{pr.get('ok')}`) | {_fmt_speedup(v1['world_ticker_p99_ms'], pr.get('p99_ms'))} |",
            f"| 800-season soak (`ratings=off`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `{soaks['off']['wall_s']:.3f} s` (mean `{soaks['off']['mean_ms_per_season']:.3f} ms/s`, RSS `{soaks['off']['peak_rss_mib']:.1f} MiB`) | — |",
            f"| 800-season soak (`ratings=compact`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `{soaks['compact']['wall_s']:.3f} s` (mean `{soaks['compact']['mean_ms_per_season']:.3f} ms/s`, RSS `{soaks['compact']['peak_rss_mib']:.1f} MiB`) | — |",
            f"| 800-season soak (`ratings=full @ 2,400`) | `—` | Not run standalone in `rebench_w10_clean_800s.json` | `{soaks['live_2400']['wall_s']:.3f} s` (mean `{soaks['live_2400']['mean_ms_per_season']:.3f} ms/s`, RSS `{soaks['live_2400']['peak_rss_mib']:.1f} MiB`) | — |",
            f"| 800-season soak (`ratings=full @ 6,000`) | `{v1['wall_s']:.2f} s` | `{v1['source']}` (`ticker={v1['ticker_s']:.1f}s`, `harness={v1['harness_s']:.1f}s`) | `{soaks['full_6000']['wall_s']:.3f} s` (mean `{soaks['full_6000']['mean_ms_per_season']:.3f} ms/s`, RSS `{soaks['full_6000']['peak_rss_mib']:.1f} MiB`, checks `{soaks['full_6000']['passed_checks']}/{soaks['full_6000']['total_checks']}`) | {_fmt_speedup(v1['wall_s'], soaks['full_6000']['wall_s'])} |",
            f"| Y200 save encode (`TTD2` vs `TTDB`) | `{v1['y200_save_s']*1000:.0f} ms` | `{v1['source']}` (`Y200_s800`) | `{tb['encode_ms']:.2f} ms` (`sim-cli import-save --ttd2-bench`, Y1202) | {_fmt_speedup(v1['y200_save_s']*1000, tb['encode_ms'])} |",
            f"| Y200 save load (`TTD2` vs `TTDB`) | `{v1['y200_load_ms']:.1f} ms` | `{v1['source']}` (`Y200_s800`) | `{tb['decode_ms']:.2f} ms` (`sim-cli import-save --ttd2-bench`, Y1202) | {_fmt_speedup(v1['y200_load_ms'], tb['decode_ms'])} |",
            f"| Y200 save size | `{v1['y200_ttdb_stored_mib']:.3f} MiB` (`zstd`) | `{v1['source']}` (`Y200_s800`, `{v1['y200_utf8_mib']:.1f} MiB` UTF-8) | `{tb['archive_bytes']/(1024*1024):.3f} MiB` (`lz4_flex`, `{tb['raw_msgpack_bytes']/(1024*1024):.2f} MiB` msgpack) | `{(tb['archive_bytes']/(1024*1024) - v1['y200_ttdb_stored_mib']):+.3f} MiB` |",
            f"| 88-JSON data load (`validate-data`) | `{v1['worldgen_s']:.2f} s` (full worldgen) | `{v1['source']}` | `{vd['wall_ms']:.1f} ms` (`{vd['active_json_count']}` stems, 0 dupes) | — |",
            f"| 200-fight batch (core engine, warm) | `{v1f['run_ms']:.2f} ms` (`{v1f['fights_per_sec_run']:.0f} f/s`, pack `{v1f['pack_ms']:.1f} ms`) | Live `fight_core_py.dll` (`ctypes`, 1T) | Serial: `{fbs['elapsed_ms']:.2f} ms` · Parallel: `{fbp['elapsed_ms']:.2f} ms` (exact match `{perf['v2_fight_ser_par_exact_matches']}/200`) | {_fmt_speedup(v1f['run_ms'], fbp['elapsed_ms'])} (par) |",
            f"| Headless peak RSS (`sim-cli` / `perf_ratchet`) | `—` | Not logged in `rebench_w10_clean_800s.json` | `{pr.get('rss_40s_mib', 0):.1f} MiB` (40s live) / `{pr.get('rss_end_mib', 0):.1f} MiB` (end) | — |",
            f"| Desktop tree RSS (real GPU) | `{v1['desktop_rss_mib_doc']:.2f} MiB` | `{v1['desktop_rss_source']}` | `{rss['peakTotalMiB']:.2f} MiB` (peak `{rss['peakPhase']}`, `{rss['gpuInfo']['renderer']}`) | `{(rss['peakTotalMiB'] - v1['desktop_rss_mib_doc']):+.2f} MiB` |",
            f"| Full test suite wall time | `{v1['fast_suite_s_doc']:.1f} s` | `{v1['fast_suite_source']}` | `{nx.get('nextest_reported_s', nx['command_wall_s']):.2f} s` (`{nx.get('passed')}/{nx.get('tests_run')}` `cargo nextest` warm) | {_fmt_speedup(v1['fast_suite_s_doc'], nx.get('nextest_reported_s', nx['command_wall_s']))} |",
            f"| Web core bundle (gzip) | N/A (Godot desktop) | — | `{bb['core_gzip_mib']:.3f} MiB` (budget `{bb['budget_gzip_mib']:.3f} MiB`) | PASS={bb['ok']} |",
            "",
        ]

    if parity:
        dc = parity["data_counts"]
        dds = parity.get("dao_do_stats", {})
        cov = parity["coverage_summary_counts"]
        qm = parity["query_map_v2_counts"]
        fx = parity["fixtures"]
        l10n = parity["l10n_po"]
        ws = parity["nextest_workspace"]
        par = parity["nextest_sim_session_parallel"]

        lines += [
            "## 2. Parity & Correctness Scorecard",
            "",
            "| Gate / Domain | Machine-Checked Count / Status |",
            "|---|---|",
            f"| Oracle anchor & deviations | `{parity['oracle']['tag']}` (`{str(parity['oracle']['commit'])[:9]}`), `{parity['oracle']['deviations_count']}` deviations, oracle clean=`{parity['oracle']['oracle_git']['clean']}` |",
            f"| Workspace Rust tests (`cargo nextest`) | `{ws.get('passed')}/{ws.get('tests_run')}` passed, `{ws.get('failed')}` failed (`{ws.get('nextest_reported_s')} s`) |",
            f"| Parallel determinism (`sim-session --features parallel`) | `{par.get('passed')}/{par.get('tests_run')}` passed, `{par.get('failed')}` failed |",
            f"| Combat DLL fuzz fixture | `{fx['combat_dll_fuzz_200']}` packed fights (`combat_dll_fuzz_200.jsonl`) |",
            f"| Dao Do constellation | `{dc['dao_do_nodes']}` nodes / `{dc['dao_do_edges']}` edges / `{dds.get('unique_clusters', '?')}` clusters / `{dds.get('areas', '?')}` areas / `{dds.get('keystones', '?')}` keystones + `{dds.get('starts', '?')}` starts / `{dds.get('mastery_groups', '?')}` mastery groups |",
            f"| 301-Way graphs | `{dc['dao_way_nodes']}` nodes / `{dc['dao_way_edges']}` edges / `{dc['dao_ways']}` ways |",
            f"| World map dimensions | `{dc['provinces']}` provinces / `{dc['places']}` places / `{dc['sects']}` sects / `{dc['regions']}` regions |",
            f"| Actions inventory & vectors | `{fx['actions_inventory_count']}` actions / `{fx['action_vectors_count']}` vectors |",
            f"| `EscRouter` truth matrix (live Node run) | `ok={parity['esc_router_live_test']['ok']}`, mentions 40,960=`{parity['esc_router_live_test']['mentions_40960']}` |",
            f"| L10n `.po` (`assets/l10n/ui/`) | `en`: `{l10n['en']['entries']}` (`{l10n['en']['empty_msgstr']}` empty) · `vi`: `{l10n['vi']['entries']}` (`{l10n['vi']['empty_msgstr']}` empty) · `zh_CN`: `{l10n['zh_CN']['entries']}` (`{l10n['zh_CN']['empty_msgstr']}` empty) |",
            f"| `coverage_summary.json` | `{cov['total_files']}` total (`{cov['v2_mapped_suites']}` mapped, `{cov['v2_retired_suites']}` retired, `{cov['v2_pending_suites']}` pending) |",
            f"| `query_map_v2.json` | `{qm['total_methods']}` total (`{qm['mapped_to_sim_api']}` mapped, `{qm['dropped']}` dropped, `{qm['pending']}` pending) |",
            "",
        ]

    if visuals:
        lines += [
            "## 3. Side-by-Side Visual Contact Sheets (1280×720)",
            "",
            "| Screen | Contact Sheet | v1 Bytes | v2 Bytes | v2 Lum σ | v2 Overflow X |",
            "|---|---|---:|---:|---:|---|",
        ]
        for sheet in visuals["contact_sheets"]:
            sid = sheet["id"]
            v1b = visuals["v1"]["shots"][sid]["bytes"]
            v2s = visuals["v2"]["shots"][sid]
            lines.append(
                f"| {sheet['title']} | [{pathlib.Path(sheet['path']).name}]({pathlib.Path(sheet['path']).as_posix()}) | "
                f"`{v1b:,}` | `{v2s['bytes']:,}` | `{v2s['stdDevLum']}` | `{v2s['overflowX']}` |"
            )
        lines += [
            "",
            f"- **v2 Console errors:** `{len(visuals['v2']['consoleErrors'])}` · **Page errors:** `{len(visuals['v2']['pageErrors'])}` · **WebGL warnings:** `{len(visuals['v2']['webglWarnings'])}`",
            f"- **v1 Godot clean after capture:** `{visuals['oracle_git']['clean']}`",
            "",
        ]

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines), encoding="utf-8")
    print(f"[report] Wrote {out_path}")


def main() -> int:
    ap = argparse.ArgumentParser(description="Live v1 vs v2 benchmark, parity, and visual comparison harness.")
    ap.add_argument("--all", action="store_true", help="Run --perf, --parity, and --visuals.")
    ap.add_argument("--perf", action="store_true", help="Run performance benchmarks.")
    ap.add_argument("--parity", action="store_true", help="Collect live parity scorecard.")
    ap.add_argument("--visuals", action="store_true", help="Capture 7 matched v1/v2 screens & stitch contact sheets.")
    ap.add_argument("--out", type=pathlib.Path, default=DEFAULT_REPORT_OUT, help="Markdown report output path.")
    ap.add_argument("--evidence", type=pathlib.Path, default=DEFAULT_EVIDENCE_DIR, help="Evidence output directory.")
    ap.add_argument("--oracle-root", type=pathlib.Path, default=DEFAULT_ORACLE_ROOT, help="Frozen v1 oracle repo path.")
    ap.add_argument("--godot", type=pathlib.Path, default=DEFAULT_GODOT_BIN, help="Godot 4.7.1 console binary path.")
    ap.add_argument(
        "--target-dir",
        type=pathlib.Path,
        default=pathlib.Path(os.environ.get("CARGO_TARGET_DIR", str(DEFAULT_TARGET_DIR))),
        help="CARGO_TARGET_DIR containing release sim-cli.",
    )
    ap.add_argument("--port", type=int, default=DEFAULT_PORT, help="Port for v2 vite preview server (default 4175).")
    args = ap.parse_args()

    do_perf = args.all or args.perf
    do_parity = args.all or args.parity
    do_visuals = args.all or args.visuals
    if not (do_perf or do_parity or do_visuals):
        ap.error("Specify at least one of --all, --perf, --parity, --visuals")

    evidence_dir = args.evidence.resolve()
    oracle_root = args.oracle_root.resolve()
    target_dir = args.target_dir.resolve()
    out_path = args.out.resolve()

    perf_res = run_perf(evidence_dir, oracle_root, target_dir) if do_perf else None
    parity_res = run_parity(evidence_dir, oracle_root, target_dir) if do_parity else None
    visuals_res = run_visuals(evidence_dir, oracle_root, args.godot.resolve(), args.port) if do_visuals else None

    # Load existing sidecar JSONs when running a partial mode so report stays complete.
    if perf_res is None and (evidence_dir / "perf" / "perf_results.json").is_file():
        perf_res = _read_json(evidence_dir / "perf" / "perf_results.json")
    if parity_res is None and (evidence_dir / "parity" / "parity_results.json").is_file():
        parity_res = _read_json(evidence_dir / "parity" / "parity_results.json")
    if visuals_res is None and (evidence_dir / "visuals_results.json").is_file():
        visuals_res = _read_json(evidence_dir / "visuals_results.json")

    write_report(out_path, evidence_dir, perf_res, parity_res, visuals_res)

    oracle_status = _oracle_git_status(oracle_root)
    if not oracle_status["clean"]:
        print(f"ERROR: Oracle repo {oracle_root} is dirty!\n{oracle_status['porcelain']}", file=sys.stderr)
        return 2
    print(f"[done] Oracle repo {oracle_root} clean (HEAD={oracle_status['head']}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
