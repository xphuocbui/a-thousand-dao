#!/usr/bin/env python3
"""Wave 5 Lane 5B: Live v1 (my-game-oracle) vs v2 benchmark, parity, and visual comparison harness.

Measures real live v2 binaries against frozen v1 (../my-game-oracle + reports/rebench_w10_clean_800s.json),
aggregates machine-checked parity counts, captures 7 matched screens from BOTH live v1 Godot 4.7.1
and live v2 (built dist/ served via `vite preview --port 4175`), stitches labeled side-by-side contact
sheets (<screen>_v1_vs_v2.png), and generates a structured Markdown comparison report.

Split modules:
  - `compare_preview.py`: preview server, v1 Godot capture, v2 Playwright capture, sheet stitching
  - `compare_gates.py`: RSS freshness/completeness checks, gate collection, Markdown report rendering

Usage:
  python -I v2/tools/compare_v1_v2.py --all --out production/qa/v2-vs-v1-comparison-report.md --evidence production/qa/evidence/v1-vs-v2/
  python -I v2/tools/compare_v1_v2.py --perf --parity
  python -I v2/tools/compare_v1_v2.py --visuals --port 4175
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import shutil
import sys
from datetime import datetime, timezone
from typing import Any

_TOOLS_DIR = pathlib.Path(__file__).resolve().parent
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from compare_gates import (
    _max_source_mtime,
    collect_failed_gates,
    validate_desktop_rss_report,
    write_report,
)
from compare_preview import _read_json, _run, _write_json, oracle_git_status, run_visuals
from export_inventories import parse_po_file

sys.dont_write_bytecode = True

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
WEB_ROOT = V2_ROOT / "apps" / "web"
DESKTOP_PACKED_DIR = V2_ROOT / "apps" / "desktop" / "dist" / "packed"
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_GODOT_BIN = pathlib.Path(r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe")


def _resolve_godot_bin() -> pathlib.Path:
    env_godot = os.environ.get("GODOT")
    if env_godot:
        return pathlib.Path(env_godot)
    for candidate in ("godot", "godot4", "Godot_v4.7.1-stable_win64_console.exe"):
        found = shutil.which(candidate)
        if found:
            return pathlib.Path(found)
    return DEFAULT_GODOT_BIN
DEFAULT_REPORT_OUT = REPO_ROOT / "production" / "qa" / "v2-vs-v1-comparison-report.md"
DEFAULT_EVIDENCE_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "v1-vs-v2"
DEFAULT_TARGET_DIR = V2_ROOT / ".targets" / "slot-0"
DEFAULT_PORT = 4175

V1_DOC_DESKTOP_RSS_MIB = 1637.93
V1_DOC_DESKTOP_RSS_SOURCE = "production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (Y1400 desktop tree)"
V1_DOC_FAST_SUITE_S = 458.4
V1_DOC_FAST_SUITE_SOURCE = "production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md §7 (471 GdUnit4 suites)"


def _now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _max_rust_sim_cli_source_mtime(v2_root: pathlib.Path = V2_ROOT) -> tuple[float, pathlib.Path | None]:
    """Return `(max_mtime, newest_path)` across explicit Rust compile inputs that feed `sim-cli`."""
    skip_dirs = {".targets", "target", "node_modules", "dist", "pkg", "__pycache__"}
    latest_mtime = 0.0
    latest_path: pathlib.Path | None = None

    def _consider(fp: pathlib.Path) -> None:
        nonlocal latest_mtime, latest_path
        try:
            if fp.is_file():
                mt = fp.stat().st_mtime
                if mt > latest_mtime:
                    latest_mtime, latest_path = mt, fp
        except OSError:
            pass

    for cfg in (v2_root / "Cargo.toml", v2_root / "Cargo.lock", v2_root.parent / "assets" / "portraits" / "portraits.json"):
        _consider(cfg)

    members: list[pathlib.Path] = []
    crates_dir = v2_root / "crates"
    if crates_dir.is_dir():
        members.extend(sorted(p for p in crates_dir.iterdir() if p.is_dir() and p.name not in skip_dirs))
    cli_dir = v2_root / "edge" / "sim-cli"
    if cli_dir.is_dir():
        members.append(cli_dir)

    for member in members:
        _consider(member / "Cargo.toml")
        _consider(member / "build.rs")
        src_dir = member / "src"
        if not src_dir.is_dir():
            continue
        for p in src_dir.rglob("*"):
            if any(part in skip_dirs for part in p.relative_to(src_dir).parts):
                continue
            if p.suffix in {".rs", ".toml"}:
                _consider(p)
    return latest_mtime, latest_path


def _sim_cli_path(
    target_dir: pathlib.Path,
    *,
    v2_root: pathlib.Path = V2_ROOT,
    check_freshness: bool = True,
) -> pathlib.Path:
    exe = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
    p = target_dir / "release" / exe
    if not p.is_file():
        raise FileNotFoundError(
            f"Release sim-cli not found at {p}. Build it with CARGO_TARGET_DIR={target_dir} cargo build --release -p sim-cli"
        )
    if check_freshness:
        max_src, newest = _max_rust_sim_cli_source_mtime(v2_root)
        if max_src > 0.0 and p.stat().st_mtime + 1.0 < max_src:
            newest_rel = newest.relative_to(v2_root.parent).as_posix() if newest and newest.is_relative_to(v2_root.parent) else str(newest)
            raise RuntimeError(
                f"Stale release sim-cli at {p} predates Rust source {newest_rel}. "
                f"Rebuild with: CARGO_TARGET_DIR={target_dir} cargo build --release -p sim-cli"
            )
    return p


def _base_env(target_dir: pathlib.Path) -> dict[str, str]:
    env = os.environ.copy()
    env["CARGO_TARGET_DIR"] = str(target_dir)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["FC_NO_AUTOBUILD"] = "1"
    return env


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

if sys.platform == "win32":
    dll_path = oracle_root / "bin" / "windows" / "fight_core_py.dll"
elif sys.platform == "darwin":
    dll_path = oracle_root / "bin" / "macos" / "libfight_core_py.dylib"
else:
    dll_path = oracle_root / "bin" / "linux" / "libfight_core_py.so"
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
    proc, wall_s = _run(
        [sys.executable, "-I", "-B", "-c", helper, str(oracle_root), str(batch_jsonl)],
        env=env,
        timeout=180,
    )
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
    m_peak = re.search(
        r"mean=([0-9.]+)ms\s+p50=([0-9.]+)ms\s+p99=([0-9.]+)ms\s+max=([0-9.]+)ms\s+\|\s+"
        r"TTD2\s+enc=([0-9.]+)ms\s+dec=([0-9.]+)ms\s+size=([0-9]+)B\s+\|\s+"
        r"PeakRSS=([+-]?[0-9.]+)MiB\s+\|\s+living=([0-9]+)",
        text,
    )
    if m_peak:
        raw_peak = float(m_peak.group(8))
        peak_val = raw_peak if raw_peak >= 0.0 else None
        out.update(
            {
                "mean_ms": float(m_peak.group(1)),
                "p50_ms": float(m_peak.group(2)),
                "p99_ms": float(m_peak.group(3)),
                "max_ms": float(m_peak.group(4)),
                "ttd2_enc_ms": float(m_peak.group(5)),
                "ttd2_dec_ms": float(m_peak.group(6)),
                "ttd2_size_bytes": int(m_peak.group(7)),
                "peak_rss_mib": peak_val,
                "rss_end_mib": peak_val,
                "living_end": int(m_peak.group(9)),
            }
        )
    else:
        m = re.search(
            r"mean=([0-9.]+)ms\s+p50=([0-9.]+)ms\s+p99=([0-9.]+)ms\s+max=([0-9.]+)ms\s+\|\s+"
            r"TTD2\s+enc=([0-9.]+)ms\s+dec=([0-9.]+)ms\s+size=([0-9]+)B\s+\|\s+"
            r"RSS\(gd=([0-9.]+),imp=([0-9.]+),40s=([0-9.]+),end=([0-9.]+)\)MiB\s+\|\s+living=([0-9]+)",
            text,
        )
        if m:
            gd, imp, s40, end = (
                float(m.group(8)),
                float(m.group(9)),
                float(m.group(10)),
                float(m.group(11)),
            )
            out.update(
                {
                    "mean_ms": float(m.group(1)),
                    "p50_ms": float(m.group(2)),
                    "p99_ms": float(m.group(3)),
                    "max_ms": float(m.group(4)),
                    "ttd2_enc_ms": float(m.group(5)),
                    "ttd2_dec_ms": float(m.group(6)),
                    "ttd2_size_bytes": int(m.group(7)),
                    "rss_gd_mib": gd,
                    "rss_import_mib": imp,
                    "rss_40s_mib": s40,
                    "rss_end_mib": end,
                    "peak_rss_mib": max(gd, imp, s40, end),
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


def _parse_cli_json(
    proc: Any, wall_s: float, *, wall_key: str = "wall_ms", wall_scale: float = 1000.0
) -> dict[str, Any]:
    lines = [ln.strip() for ln in proc.stdout.splitlines() if ln.strip()]
    data: dict[str, Any]
    if lines:
        try:
            parsed = json.loads(lines[-1])
            data = parsed if isinstance(parsed, dict) else {"ok": False, "raw": parsed}
        except json.JSONDecodeError:
            data = {
                "ok": False,
                "returncode": proc.returncode,
                "stdout_tail": proc.stdout[-1000:],
                "stderr_tail": proc.stderr[-1000:],
            }
    else:
        data = {
            "ok": False,
            "returncode": proc.returncode,
            "stderr_tail": proc.stderr[-1000:],
        }
    if proc.returncode != 0:
        data["ok"] = False
        data.setdefault("returncode", proc.returncode)
        if proc.stderr.strip():
            data.setdefault("stderr_tail", proc.stderr[-1000:])
    data[wall_key] = round(wall_s * wall_scale, 3)
    return data


def _parse_nextest_summary(stdout: str, stderr: str) -> dict[str, Any]:
    combined = stdout + "\n" + stderr
    header = re.search(
        r"Summary\s+\[\s*([0-9.]+)s\]\s+([0-9]+)\s+tests?\s+run:\s*([^\r\n]+)",
        combined,
    )
    tail = header.group(3) if header else ""
    m_passed = re.search(r"\b([0-9]+)\s+passed\b", tail)
    m_failed = re.search(r"\b([0-9]+)\s+failed\b", tail)
    m_skipped = re.search(r"\b([0-9]+)\s+skipped\b", tail)
    suite_counts: dict[str, dict[str, int]] = {}
    for line in combined.splitlines():
        pm = re.search(
            r"\b(PASS|FAIL)\s+\[\s*[0-9.]+s\]\s+\([0-9]+/[0-9]+\)\s+([A-Za-z0-9_:.-]+)::([A-Za-z0-9_]+)\s+([A-Za-z0-9_:-]+)",
            line,
        )
        if pm:
            status, pkg, bin_name, _test_name = pm.group(1), pm.group(2), pm.group(3), pm.group(4)
            key = f"{pkg}::{bin_name}"
            bucket = suite_counts.setdefault(key, {"passed": 0, "failed": 0})
            if status == "PASS":
                bucket["passed"] += 1
            else:
                bucket["failed"] += 1
    return {
        "nextest_reported_s": float(header.group(1)) if header else None,
        "tests_run": int(header.group(2)) if header else None,
        "passed": int(m_passed.group(1)) if m_passed else None,
        "failed": int(m_failed.group(1)) if m_failed else 0,
        "skipped": int(m_skipped.group(1)) if m_skipped else 0,
        "suites": suite_counts,
    }


def _count_po_file(path: pathlib.Path) -> dict[str, Any]:
    parsed = parse_po_file(path)
    try:
        rel = str(path.relative_to(REPO_ROOT))
    except ValueError:
        rel = str(path)
    return {
        "path": rel,
        "entries": int(parsed["total_entries"]),
        "empty_msgstr": int(parsed["missing_translations"]),
    }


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
    vd_proc, vd_wall_s = _run(
        [str(sim_cli), "validate-data", "--data-dir", str(data_dir)],
        env=env,
        timeout=60,
        check=False,
    )
    validate_data = _parse_cli_json(vd_proc, vd_wall_s, wall_key="wall_ms")

    print("[perf] Running v2 sim-cli import-save --ttd2-bench...")
    imp_proc, imp_wall_s = _run(
        [str(sim_cli), "import-save", "--in", str(y200_fixture), "--ttd2-bench"],
        env=env,
        timeout=120,
        check=False,
    )
    ttd2_import = _parse_cli_json(imp_proc, imp_wall_s, wall_key="wall_ms")

    print("[perf] Generating shared 200-fight batch & benchmarking v1 fight_core_py.dll vs v2 sim-cli fight-batch...")
    batch_jsonl = perf_dir / "fight_batch_200.jsonl"
    _generate_200_fight_batch(data_dir, batch_jsonl)
    v1_fight = _bench_v1_fight_dll(oracle_root, batch_jsonl)

    fb_ser_out = perf_dir / "fight_batch_200_serial_out.jsonl"
    fb_par_out = perf_dir / "fight_batch_200_parallel_out.jsonl"
    fb_ser_p, fb_ser_wall = _run(
        [str(sim_cli), "fight-batch", "--data-dir", str(data_dir), "--input", str(batch_jsonl), "--out", str(fb_ser_out)],
        env=env,
        timeout=180,
        check=False,
    )
    fb_ser = _parse_cli_json(fb_ser_p, fb_ser_wall, wall_key="cli_wall_ms")

    fb_par_p, fb_par_wall = _run(
        [
            str(sim_cli), "fight-batch", "--data-dir", str(data_dir),
            "--input", str(batch_jsonl), "--out", str(fb_par_out), "--parallel",
        ],
        env=env,
        timeout=180,
        check=False,
    )
    fb_par = _parse_cli_json(fb_par_p, fb_par_wall, wall_key="cli_wall_ms")

    if fb_ser.get("ok") is True and fb_par.get("ok") is True and fb_ser_out.is_file() and fb_par_out.is_file():
        ser_lines = [json.loads(ln) for ln in fb_ser_out.read_text(encoding="utf-8").splitlines() if ln.strip()]
        par_lines = [json.loads(ln) for ln in fb_par_out.read_text(encoding="utf-8").splitlines() if ln.strip()]
        ser_par_len_ok = len(ser_lines) == 200 and len(par_lines) == 200
        ser_par_matches = sum(1 for a, b in zip(ser_lines, par_lines) if a == b) if ser_par_len_ok else 0
    else:
        ser_par_matches = 0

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
            check=False,
        )
        soaks[label] = _parse_cli_json(sp, s_wall, wall_key="cli_wall_s", wall_scale=1.0)

    print("[perf] Running cargo nextest --release -p sim-session --test perf_ratchet --no-capture...")
    pr_proc, pr_wall_s = _run(
        ["cargo", "nextest", "run", "--release", "-p", "sim-session", "--test", "perf_ratchet", "--no-capture"],
        cwd=V2_ROOT,
        env=env,
        timeout=300,
        check=False,
    )
    pr_combined = pr_proc.stdout + "\n" + pr_proc.stderr
    (perf_dir / "perf_ratchet.log").write_text(pr_combined, encoding="utf-8", newline="\n")
    perf_ratchet = _parse_perf_ratchet_stderr(pr_combined)
    perf_ratchet["command_wall_s"] = round(pr_wall_s, 3)
    perf_ratchet["ok"] = pr_proc.returncode == 0
    perf_ratchet["returncode"] = pr_proc.returncode
    if pr_proc.returncode != 0:
        panic_m = re.search(r"panicked at [^\n]+:\n([^\n]+)", pr_combined)
        perf_ratchet["failure_reason"] = panic_m.group(1).strip() if panic_m else f"exit code {pr_proc.returncode}"

    print("[perf] Running warm cargo nextest run --workspace --exclude napi-sim --exclude napi-steam...")
    nx_proc, nx_wall_s = _run(
        ["cargo", "nextest", "run", "--workspace", "--exclude", "napi-sim", "--exclude", "napi-steam"],
        cwd=V2_ROOT,
        env=env,
        timeout=300,
        check=False,
    )
    nextest_ws = _parse_nextest_summary(nx_proc.stdout, nx_proc.stderr)
    nextest_ws["command_wall_s"] = round(nx_wall_s, 3)
    nextest_ws["ok"] = nx_proc.returncode == 0
    nextest_ws["returncode"] = nx_proc.returncode
    (perf_dir / "nextest_workspace.log").write_text(nx_proc.stdout + "\n" + nx_proc.stderr, encoding="utf-8", newline="\n")
    _write_json(perf_dir / "nextest_workspace.json", nextest_ws)

    rss_path = DESKTOP_PACKED_DIR / "rss-report.json"
    rss_report = _read_json(rss_path) if rss_path.is_file() else None
    if rss_report is not None:
        rss_ok, rss_reasons = validate_desktop_rss_report(rss_report, DESKTOP_PACKED_DIR)
        if not rss_ok:
            print(
                f"[perf] WARN: rss-report.json invalid/stale ({', '.join(rss_reasons)}); marking stale",
                file=sys.stderr,
            )
            rss_report = {**rss_report, "ok": False, "stale": True, "staleReasons": rss_reasons}

    manifest_path = DESKTOP_PACKED_DIR / "build-manifest.json"
    build_manifest = _read_json(manifest_path) if manifest_path.is_file() else None

    bb_proc, _ = _run(
        ["node", str(WEB_ROOT / "scripts" / "check_bundle_budget.mjs")],
        cwd=WEB_ROOT,
        timeout=60,
        check=False,
    )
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


def _can_reuse_cached_nextest(
    ws_json: pathlib.Path,
    *,
    perf_ran_this_invocation: bool,
    v2_root: pathlib.Path = V2_ROOT,
) -> bool:
    if not ws_json.is_file():
        return False
    if perf_ran_this_invocation:
        return True
    max_src = _max_source_mtime(v2_root)
    if max_src <= 0.0:
        return False
    return ws_json.stat().st_mtime > max_src


def run_parity(
    evidence_dir: pathlib.Path,
    oracle_root: pathlib.Path,
    target_dir: pathlib.Path,
    *,
    perf_ran_this_invocation: bool = False,
) -> dict[str, Any]:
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

    vd_proc, vd_wall = _run(
        [str(sim_cli), "validate-data", "--data-dir", str(data_dir)],
        env=env,
        timeout=60,
        check=False,
    )
    vd = _parse_cli_json(vd_proc, vd_wall, wall_key="wall_ms")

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

    print("[parity] Running web shell unit tests (EscRouter 40,960/40,960)...")
    sh_proc, sh_wall = _run(
        ["node", str(WEB_ROOT / "scripts" / "test-shell-units.mjs")],
        cwd=WEB_ROOT,
        timeout=60,
        check=False,
    )
    esc_pass = bool(
        re.search(
            r"\[PASS\]\s+EscRouter truth table:\s*40,?960\s*/\s*40,?960\b",
            sh_proc.stdout,
        )
    )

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

    ws_log = evidence_dir / "perf" / "nextest_workspace.log"
    ws_json = evidence_dir / "perf" / "nextest_workspace.json"
    if _can_reuse_cached_nextest(ws_json, perf_ran_this_invocation=perf_ran_this_invocation):
        ws_summary = _read_json(ws_json)
    else:
        print("[parity] Running cargo nextest run --workspace --exclude napi-sim --exclude napi-steam...")
        nx_proc, nx_wall = _run(
            ["cargo", "nextest", "run", "--workspace", "--exclude", "napi-sim", "--exclude", "napi-steam"],
            cwd=V2_ROOT,
            env=env,
            timeout=300,
            check=False,
        )
        ws_log.parent.mkdir(parents=True, exist_ok=True)
        ws_log.write_text(nx_proc.stdout + "\n" + nx_proc.stderr, encoding="utf-8", newline="\n")
        ws_summary = _parse_nextest_summary(nx_proc.stdout, nx_proc.stderr)
        ws_summary["command_wall_s"] = round(nx_wall, 3)
        ws_summary["ok"] = nx_proc.returncode == 0
        ws_summary["returncode"] = nx_proc.returncode
        _write_json(ws_json, ws_summary)

    l10n = {
        loc: _count_po_file(REPO_ROOT / "assets" / "l10n" / "ui" / f"{loc}.po")
        for loc in ("en", "vi", "zh_CN")
    }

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
            "oracle_git": oracle_git_status(oracle_root),
        },
        "validate_data_ok": vd.get("ok") is True,
        "validate_data": vd,
        "data_counts": vd.get("counts") or {},
        "dao_do_stats": dao_do_stats,
        "active_json_count": vd.get("active_json_count"),
        "w_meta": vd.get("w_meta") or {},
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


def main() -> int:
    ap = argparse.ArgumentParser(description="Live v1 vs v2 benchmark, parity, and visual comparison harness.")
    ap.add_argument("--all", action="store_true", help="Run --perf, --parity, and --visuals.")
    ap.add_argument("--perf", action="store_true", help="Run performance benchmarks.")
    ap.add_argument("--parity", action="store_true", help="Collect live parity scorecard.")
    ap.add_argument("--visuals", action="store_true", help="Capture 7 matched v1/v2 screens & stitch contact sheets.")
    ap.add_argument("--out", type=pathlib.Path, default=DEFAULT_REPORT_OUT, help="Markdown report output path.")
    ap.add_argument("--evidence", type=pathlib.Path, default=DEFAULT_EVIDENCE_DIR, help="Evidence output directory.")
    ap.add_argument("--oracle-root", type=pathlib.Path, default=DEFAULT_ORACLE_ROOT, help="Frozen v1 oracle repo path.")
    ap.add_argument("--godot", type=pathlib.Path, default=_resolve_godot_bin(), help="Godot 4.7.1 console binary path.")
    ap.add_argument(
        "--target-dir",
        type=pathlib.Path,
        default=pathlib.Path(os.environ.get("CARGO_TARGET_DIR", str(DEFAULT_TARGET_DIR))),
        help="CARGO_TARGET_DIR containing release sim-cli.",
    )
    ap.add_argument("--port", type=int, default=DEFAULT_PORT, help="Port for v2 vite preview server (0=ephemeral).")
    ap.add_argument(
        "--res",
        choices=("1280x720", "1920x1080"),
        default="1280x720",
        help="Capture resolution for --visuals.",
    )
    ap.add_argument(
        "--electron",
        action="store_true",
        help="Capture v2 visuals against packaged Electron executable instead of WASM Playwright.",
    )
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
    parity_res = (
        run_parity(
            evidence_dir,
            oracle_root,
            target_dir,
            perf_ran_this_invocation=do_perf,
        )
        if do_parity
        else None
    )
    visuals_res = (
        run_visuals(
            evidence_dir,
            oracle_root,
            args.godot.resolve(),
            args.port,
            resolution=args.res,
            use_electron=args.electron,
        )
        if do_visuals
        else None
    )

    if perf_res is None and (evidence_dir / "perf" / "perf_results.json").is_file():
        perf_res = _read_json(evidence_dir / "perf" / "perf_results.json")
    if parity_res is None and (evidence_dir / "parity" / "parity_results.json").is_file():
        parity_res = _read_json(evidence_dir / "parity" / "parity_results.json")
    if visuals_res is None and (evidence_dir / "visuals_results.json").is_file():
        visuals_res = _read_json(evidence_dir / "visuals_results.json")

    write_report(out_path, evidence_dir, perf_res, parity_res, visuals_res)

    oracle_status = oracle_git_status(oracle_root)
    if not oracle_status["clean"]:
        print(f"ERROR: Oracle repo {oracle_root} is dirty!\n{oracle_status['porcelain']}", file=sys.stderr)
        return 2
    failed_gates = collect_failed_gates(
        perf_res if do_perf else None,
        parity_res if do_parity else None,
        visuals_res if do_visuals else None,
    )
    if failed_gates:
        print(
            f"ERROR: One or more comparison sub-gates failed: {', '.join(failed_gates)}",
            file=sys.stderr,
        )
        return 1
    print(f"[done] Oracle repo {oracle_root} clean (HEAD={oracle_status['head']}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
