"""Gate validation, real-GPU RSS report verification, and Markdown report rendering
extracted from `compare_v1_v2.py`."""
from __future__ import annotations

import math
import pathlib
import re
import sys
from datetime import datetime, timezone
from typing import Any

REQUIRED_SOAK_KEYS = ("off", "compact", "full_6000", "live_2400")
SOAK_WALL_CEILINGS_S: dict[str, float] = {
    "off": 2.0,
    "compact": 5.0,
    "full_6000": 15.0,
}
RSS_BUDGET_MIB = 1400.0
_SKIP_SOURCE_DIRS = frozenset({
    ".targets",
    "target",
    "node_modules",
    "dist",
    "build",
    ".turbo",
    ".vite",
    "__pycache__",
    "pkg",
    "native",
})
# Mirrors pack-dir.mjs `shouldExcludeAsset` dirs (`icons/dao_do/_src`) never staged into packages.
_ASSET_SKIP_DIRS = frozenset({"_src"})
REQUIRED_RSS_PHASES = (
    "boot_empty",
    "game_menu_from_empty",
    "map_y200",
    "dao_do",
    "fight",
    "character",
    "sect",
    "sect_step1",
    "sect_step8",
    "fight_after8",
)
SOFTWARE_GPU_RE = re.compile(r"swiftshader|basic render driver|llvmpipe|software|^none$|^unknown$", re.I)


def _now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _parse_iso_ts(raw: Any) -> float | None:
    if not isinstance(raw, str) or not raw:
        return None
    try:
        return datetime.fromisoformat(raw.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def _resolve_platform_packed_paths(packed_dir: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path, pathlib.Path]:
    if sys.platform == "win32":
        unpacked = packed_dir / "win-unpacked"
        exe = unpacked / "Ten Thousand Daos.exe"
        resources = unpacked / "resources"
    elif sys.platform == "darwin":
        unpacked = packed_dir / "darwin-unpacked"
        app_bundle = unpacked / "Ten Thousand Daos.app"
        mac_electron = app_bundle / "Contents" / "MacOS" / "Electron"
        mac_named = app_bundle / "Contents" / "MacOS" / "Ten Thousand Daos"
        if mac_electron.is_file():
            exe = mac_electron
        elif mac_named.is_file():
            exe = mac_named
        else:
            exe = unpacked / "Ten Thousand Daos"
        resources = (
            app_bundle / "Contents" / "Resources"
            if app_bundle.is_dir()
            else unpacked / "resources"
        )
    else:
        unpacked = packed_dir / "linux-unpacked"
        exe = unpacked / "Ten Thousand Daos"
        resources = unpacked / "resources"
    return unpacked, exe, resources


def _is_finite_num(val: Any) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool) and math.isfinite(val)


def _is_finite_pos_num(val: Any) -> bool:
    return _is_finite_num(val) and val > 0


def _max_source_mtime(v2_root: pathlib.Path) -> float:
    latest = 0.0
    roots = [
        v2_root / rel
        for rel in (
            "apps/desktop/src",
            "apps/desktop/scripts",
            "apps/web/src",
            "apps/web/public",
            "packages/bridge-types/src",
            "crates",
            "edge",
            "tests",
        )
    ]
    # RC15-6-29: every packaged `assets/*` subdir (pack-dir.mjs stages all of `assets/`), not just data.
    assets_root = v2_root.parent / "assets"
    roots.append(assets_root)
    config_files = [
        v2_root / rel
        for rel in (
            "package.json",
            "pnpm-lock.yaml",
            "Cargo.toml",
            "Cargo.lock",
            "apps/desktop/package.json",
            "apps/desktop/tsconfig.json",
            "apps/desktop/electron-builder.yml",
            "apps/web/package.json",
            "apps/web/index.html",
            "apps/web/vite.config.ts",
            "apps/web/vite.config.mts",
            "apps/web/tsconfig.json",
        )
    ]
    for fp in config_files:
        try:
            if fp.is_file():
                latest = max(latest, fp.stat().st_mtime)
        except OSError:
            continue
    for root in roots:
        if not root.is_dir():
            continue
        for p in root.rglob("*"):
            # RC15-6-11: only path parts below the scan root; ancestors like `/build/` must not skip.
            rel_parts = p.relative_to(root).parts
            if any(part in _SKIP_SOURCE_DIRS for part in rel_parts):
                continue
            if root == assets_root and (
                p.suffix == ".import" or any(part in _ASSET_SKIP_DIRS for part in rel_parts)
            ):
                continue
            try:
                if p.is_file():
                    latest = max(latest, p.stat().st_mtime)
            except OSError:
                continue
    return latest


def validate_desktop_rss_report(
    rss_report: dict[str, Any],
    packed_dir: pathlib.Path,
) -> tuple[bool, list[str]]:
    """Validates `rss-report.json` freshness (`writtenAt` vs all artifacts + source mtimes
    + `exeBuildTime`), numeric RSS ceilings, and real-GPU phase/render completeness."""
    reasons: list[str] = []
    _unpacked_dir, exe_path, resources_dir = _resolve_platform_packed_paths(packed_dir)
    asar_path = resources_dir / "app.asar"
    resolved_parents = packed_dir.resolve().parents
    v2_root = resolved_parents[3] if len(resolved_parents) >= 4 else None

    if not exe_path.is_file():
        reasons.append(f"missing packaged executable: {exe_path}")
    else:
        exe_mtime = exe_path.stat().st_mtime
        latest_mtime = exe_mtime
        if asar_path.is_file():
            latest_mtime = max(latest_mtime, asar_path.stat().st_mtime)
        for sub_name in ("native", "fixtures"):
            sub_dir = resources_dir / sub_name
            if sub_dir.is_dir():
                for child in sub_dir.iterdir():
                    if child.is_file():
                        latest_mtime = max(latest_mtime, child.stat().st_mtime)

        written_ts = _parse_iso_ts(rss_report.get("writtenAt"))
        if written_ts is None:
            reasons.append("missing or invalid writtenAt")
        elif written_ts + 1.0 < latest_mtime:
            reasons.append("writtenAt predates packed artifacts")

        if v2_root is None or not (v2_root / "Cargo.toml").is_file():
            reasons.append(f"unable to locate v2 root (Cargo.toml missing under {v2_root})")
        else:
            max_src_mtime = _max_source_mtime(v2_root)
            if max_src_mtime <= 0.0:
                reasons.append("unable to compute v2 source mtime (max_src_mtime <= 0)")
            elif exe_mtime + 1.0 < max_src_mtime:
                reasons.append("packaged executable predates v2 source files")
            elif written_ts is not None and written_ts + 1.0 < max_src_mtime:
                reasons.append("writtenAt predates v2 source files")

        exe_bt_ts = _parse_iso_ts(rss_report.get("exeBuildTime"))
        if exe_bt_ts is None:
            reasons.append("missing or invalid exeBuildTime")
        elif abs(exe_bt_ts - exe_mtime) > 1.0:
            reasons.append("exeBuildTime does not match packaged executable mtime")

    budget_mib = rss_report.get("budgetMiB")
    if not _is_finite_pos_num(budget_mib) or budget_mib > RSS_BUDGET_MIB:
        reasons.append(f"budgetMiB={budget_mib!r} invalid or exceeds {RSS_BUDGET_MIB}")
    peak_mib = rss_report.get("peakTotalMiB")
    if not _is_finite_pos_num(peak_mib) or peak_mib > RSS_BUDGET_MIB:
        reasons.append(f"peakTotalMiB={peak_mib!r} invalid or exceeds {RSS_BUDGET_MIB}")
    # RC15-6-24: measure_desktop_rss.mjs always emits it; absent/null fails closed.
    max_tree_peak = rss_report.get("maxProcessTreePeakMiB")
    if not _is_finite_pos_num(max_tree_peak) or max_tree_peak > RSS_BUDGET_MIB:
        reasons.append(f"maxProcessTreePeakMiB={max_tree_peak!r} invalid or exceeds {RSS_BUDGET_MIB}")

    if isinstance(rss_report.get("error"), str) and rss_report["error"]:
        reasons.append(f"error={rss_report['error']}")

    seasons_ticked = rss_report.get("seasonsTicked")
    if not _is_finite_num(seasons_ticked) or seasons_ticked < 8:
        reasons.append(f"seasonsTicked={seasons_ticked!r} < 8")

    gpu_info = rss_report.get("gpuInfo")
    renderer = str(gpu_info.get("renderer", "")).strip() if isinstance(gpu_info, dict) else ""
    if rss_report.get("isRealGpu") is not True or not renderer or SOFTWARE_GPU_RE.search(renderer):
        reasons.append(f"non-hardware GPU renderer={renderer!r}")

    sample_phases = {
        s.get("phase") for s in (rss_report.get("samples") or []) if isinstance(s, dict)
    }
    missing_phases = [p for p in REQUIRED_RSS_PHASES if p not in sample_phases]
    if missing_phases:
        reasons.append(f"missing phases: {', '.join(missing_phases)}")

    living_after_menu = rss_report.get("livingAfterMenuFromEmpty")
    if living_after_menu not in ("—", "0"):
        reasons.append(f"livingAfterMenuFromEmpty={living_after_menu!r}")

    rc = rss_report.get("renderChecks")
    if not isinstance(rc, dict) or not all(
        rc.get(k) is True for k in ("daoDo", "fight", "fightAfter8", "sect")
    ):
        reasons.append(f"incomplete renderChecks={rc!r}")

    disp = rss_report.get("displayInfo")
    if not isinstance(disp, dict) or not all(
        _is_finite_pos_num(disp.get(k))
        for k in ("innerWidth", "innerHeight", "canvasWidth", "canvasHeight")
    ):
        reasons.append("missing or zero displayInfo dimensions")

    console_errors = rss_report.get("consoleErrors")
    if not isinstance(console_errors, list) or len(console_errors) != 0:
        reasons.append(f"consoleErrors must be empty list ({console_errors!r})")
    page_errors = rss_report.get("pageErrors")
    if not isinstance(page_errors, list) or len(page_errors) != 0:
        reasons.append(f"pageErrors must be empty list ({page_errors!r})")

    if rss_report.get("ok") is not True:
        reasons.append(f"report ok !== true ({rss_report.get('failReasons')!r})")

    return (len(reasons) == 0), reasons


def collect_failed_gates(
    perf: dict[str, Any] | None,
    parity: dict[str, Any] | None,
    visuals: dict[str, Any] | None,
) -> list[str]:
    failed: list[str] = []
    if perf is not None:
        if (perf.get("v2_validate_data") or {}).get("ok") is not True:
            failed.append("v2_validate_data")
        ttd2_import = perf.get("v2_ttd2_import") or {}
        if ttd2_import.get("ok") is not True:
            failed.append("v2_ttd2_import")
        tb = ttd2_import.get("ttd2_bench") or {}
        if tb.get("under_100ms_encode") is not True:
            failed.append("ttd2_encode_budget")
        if tb.get("under_100ms_decode") is not True:
            failed.append("ttd2_decode_budget")
        if not (perf.get("v2_perf_ratchet_y200_40s") or {}).get("ok"):
            failed.append("perf_ratchet")
        if not (perf.get("v2_nextest_workspace") or {}).get("ok"):
            failed.append("perf.nextest_workspace")
        if not (perf.get("v2_web_bundle_budget") or {}).get("ok"):
            failed.append("web_bundle_budget")
        rss = perf.get("v2_desktop_rss_report")
        if not isinstance(rss, dict) or rss.get("stale") is True or rss.get("ok") is not True:
            failed.append("desktop_rss")
        soaks = perf.get("v2_soaks_800s") or {}
        for label in REQUIRED_SOAK_KEYS:
            s = soaks.get(label)
            if not isinstance(s, dict) or s.get("ok") is not True:
                failed.append(f"soak_{label}")
            elif label in SOAK_WALL_CEILINGS_S:
                wall_s = s.get("wall_s")
                if not _is_finite_pos_num(wall_s) or wall_s > SOAK_WALL_CEILINGS_S[label]:
                    failed.append(f"soak_{label}_wall_budget")
        if perf.get("v2_fight_ser_par_exact_matches") != 200:
            failed.append("fight_ser_par_determinism")
    if parity is not None:
        if parity.get("validate_data_ok") is not True:
            failed.append("parity.validate_data")
        esc = parity.get("esc_router_live_test") or {}
        if not esc.get("ok"):
            failed.append("esc_router_live_test")
        if esc.get("mentions_40960") is not True:
            failed.append("esc_router_40960")
        if not (parity.get("nextest_sim_session_parallel") or {}).get("ok"):
            failed.append("nextest_sim_session_parallel")
        ws = parity.get("nextest_workspace") or {}
        if ws.get("ok") is not True or (ws.get("failed") or 0) > 0:
            failed.append("parity.nextest_workspace")
        cov = parity.get("coverage_summary_counts") or {}
        if cov.get("v2_pending_suites") != 0:
            failed.append("coverage_pending_suites")
        qm = parity.get("query_map_v2_counts") or {}
        if qm.get("pending") != 0:
            failed.append("query_map_pending")
        l10n = parity.get("l10n_po") or {}
        for loc in ("en", "vi"):
            if (l10n.get(loc) or {}).get("empty_msgstr") != 0:
                failed.append(f"l10n_empty_{loc}")
    if visuals is not None:
        if not (visuals.get("v1") or {}).get("ok"):
            failed.append("visuals_v1")
        v2 = visuals.get("v2") or {}
        if not v2.get("ok"):
            failed.append("visuals_v2")
        if v2.get("consoleErrors"):
            failed.append("visuals_v2_console_errors")
        if v2.get("pageErrors"):
            failed.append("visuals_v2_page_errors")
        if v2.get("webglWarnings"):
            failed.append("visuals_v2_webgl_warnings")
        shots = v2.get("shots") or {}
        for sid, shot in shots.items():
            if isinstance(shot, dict) and shot.get("overflowX") is True:
                failed.append(f"visuals_v2_overflow_{sid}")
        dao_shot = shots.get("dao_do") or {}
        if dao_shot.get("escClosed") is not True:
            failed.append("visuals_v2_dao_do_esc_close")
        combat_shot = shots.get("combat") or {}
        # Escape in Fight opens Settings instead of closing Fight (v1 esc_router.gd:22-23).
        if combat_shot.get("escClosed") is not False:
            failed.append("visuals_v2_combat_esc_must_not_close")
        if combat_shot.get("hasLegacyFightBackOverlap") is True:
            failed.append("visuals_v2_combat_legacy_back_overlap")
    return failed


def _fmt_opt_num(val: Any, fmt: str, suffix: str = "") -> str:
    if isinstance(val, (int, float)) and not isinstance(val, bool):
        return f"{val:{fmt}}{suffix}"
    return "n/a"


def _fmt_soak_row(label_md: str, v1_cell: str, v1_src: str, s: dict[str, Any] | None, speedup: str) -> str:
    if not isinstance(s, dict):
        return f"| {label_md} | {v1_cell} | {v1_src} | `MISSING` | — |"
    wall_s = _fmt_opt_num(s.get("wall_s"), ".3f", " s")
    mean_ms = _fmt_opt_num(s.get("mean_ms_per_season"), ".3f", " ms/s")
    rss_txt = _fmt_opt_num(s.get("peak_rss_mib"), ".1f", " MiB")
    checks = ""
    if s.get("passed_checks") is not None and s.get("total_checks") is not None:
        checks = f", checks `{s['passed_checks']}/{s['total_checks']}`"
    return f"| {label_md} | {v1_cell} | {v1_src} | `{wall_s}` (mean `{mean_ms}`, RSS `{rss_txt}`{checks}, ok=`{s.get('ok')}`) | {speedup} |"


def _fmt_desktop_rss_cell(rss: dict[str, Any] | None, v1_rss_doc: float) -> tuple[str, str]:
    if not isinstance(rss, dict):
        return "`MISSING (no rss-report.json)`", "—"
    peak = rss.get("peakTotalMiB")
    phase = rss.get("peakPhase") or "unknown"
    gpu_info = rss.get("gpuInfo")
    renderer = gpu_info.get("renderer") if isinstance(gpu_info, dict) else "unknown"
    is_stale = rss.get("stale") is True
    is_ok = rss.get("ok") is True and not is_stale
    if is_stale:
        reasons = ", ".join(str(r) for r in (rss.get("staleReasons") or ["stale"]))
        peak_s = _fmt_opt_num(peak, ".2f", " MiB")
        return f"**STALE** (last `{peak_s}` at `{phase}`; {reasons})", "STALE"
    if not isinstance(peak, (int, float)):
        return f"**FAIL** (`peakTotalMiB` missing, error=`{rss.get('error')}`)", "FAIL"
    status_tag = "PASS" if is_ok else "**FAIL**"
    return f"{status_tag} `{peak:.2f} MiB` (peak `{phase}`, `{renderer}`)", f"`{(peak - v1_rss_doc):+.2f} MiB`"


def _fmt_speedup(v1_val: float | None, v2_val: float | None) -> str:
    if not isinstance(v1_val, (int, float)) or not isinstance(v2_val, (int, float)) or v2_val <= 0:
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
        "# Ten Thousand Daos — Live v1 vs v2 Comparison Report",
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
        pr = perf.get("v2_perf_ratchet_y200_40s") or {}
        tt = perf.get("v2_ttd2_import") or {}
        tb = tt.get("ttd2_bench") or {}
        vd = perf.get("v2_validate_data") or {}
        v1f = perf.get("v1_fight_dll_200") or {}
        fbs = perf.get("v2_fight_batch_200_serial") or {}
        fbp = perf.get("v2_fight_batch_200_parallel") or {}
        soaks = perf.get("v2_soaks_800s") or {}
        nx = perf.get("v2_nextest_workspace") or {}
        rss = perf.get("v2_desktop_rss_report")
        bb = perf.get("v2_web_bundle_budget") or {}
        nx_s = nx.get("nextest_reported_s")
        if nx_s is None:
            nx_s = nx.get("command_wall_s")
        rss_cell, rss_delta = _fmt_desktop_rss_cell(rss, v1["desktop_rss_mib_doc"])
        archive_bytes = tb.get("archive_bytes")
        raw_msgpack = tb.get("raw_msgpack_bytes")
        size_cell = (
            f"`{archive_bytes/(1024*1024):.3f} MiB` (`lz4_flex`, `{raw_msgpack/(1024*1024):.2f} MiB` msgpack)"
            if isinstance(archive_bytes, (int, float)) and isinstance(raw_msgpack, (int, float))
            else "`n/a`"
        )
        size_delta = (
            f"`{(archive_bytes/(1024*1024) - v1['y200_ttdb_stored_mib']):+.3f} MiB`"
            if isinstance(archive_bytes, (int, float))
            else "—"
        )
        bb_cell = (
            f"`{bb['core_gzip_mib']:.3f} MiB` (budget `{bb['budget_gzip_mib']:.3f} MiB`)"
            if isinstance(bb.get("core_gzip_mib"), (int, float)) and isinstance(bb.get("budget_gzip_mib"), (int, float))
            else "`n/a`"
        )

        fbp_run = fbp.get("run_ms")
        fbp_total = fbp.get("total_ms") if fbp.get("total_ms") is not None else fbp.get("elapsed_ms")
        fbp_cmp_ms = fbp_run if isinstance(fbp_run, (int, float)) else fbp_total
        fbp_cmp_lbl = "run" if isinstance(fbp_run, (int, float)) else "incl. compile"
        v1_cmp_ms = v1f.get("run_ms") if isinstance(fbp_run, (int, float)) else v1f.get("total_ms")
        v2_fight_cell = (
            f"Serial: `{_fmt_opt_num(fbs.get('elapsed_ms'), '.2f', ' ms')}` · "
            f"Parallel: `{_fmt_opt_num(fbp_total, '.2f', ' ms')}`"
            + (
                f" (run `{_fmt_opt_num(fbp_run, '.2f', ' ms')}`, compile `{_fmt_opt_num(fbp.get('compile_ms'), '.2f', ' ms')}`)"
                if isinstance(fbp_run, (int, float))
                else " (incl. compile)"
            )
            + f" (exact match `{perf.get('v2_fight_ser_par_exact_matches')}/200`)"
        )
        headless_rss_cell = (
            f"`{_fmt_opt_num(pr.get('peak_rss_mib'), '.1f', ' MiB')}` (peak)"
            if pr.get("rss_40s_mib") is None and pr.get("peak_rss_mib") is not None
            else f"`{_fmt_opt_num(pr.get('rss_40s_mib'), '.1f', ' MiB')}` (40s live) / `{_fmt_opt_num(pr.get('rss_end_mib'), '.1f', ' MiB')}` (end)"
        )
        lines += [
            "## 1. Measured Performance Comparison (v1 vs v2)",
            "",
            "| Metric | v1 Baseline | v1 Source | v2 Measured (Live) | Speedup / Delta |",
            "|---|---:|---|---:|---:|",
            f"| `WorldTicker` mean tick | `{v1['world_ticker_mean_ms']:.2f} ms` | `{v1['source']}` (Y1200–Y1400, seed 11) | `{_fmt_opt_num(pr.get('mean_ms'), '.3f', ' ms')}` (`perf_ratchet` Y1202×40s, ok=`{pr.get('ok')}`) | {_fmt_speedup(v1['world_ticker_mean_ms'], pr.get('mean_ms'))} |",
            f"| `WorldTicker` p99 tick | `{v1['world_ticker_p99_ms']:.2f} ms` | `{v1['source']}` | `{_fmt_opt_num(pr.get('p99_ms'), '.3f', ' ms')}` (`perf_ratchet` Y1202×40s, ok=`{pr.get('ok')}`) | {_fmt_speedup(v1['world_ticker_p99_ms'], pr.get('p99_ms'))} |",
            _fmt_soak_row("800-season soak (`ratings=off`)", "`—`", "Not run standalone in `rebench_w10_clean_800s.json`", soaks.get("off"), "—"),
            _fmt_soak_row("800-season soak (`ratings=compact`)", "`—`", "Not run standalone in `rebench_w10_clean_800s.json`", soaks.get("compact"), "—"),
            _fmt_soak_row("800-season soak (`ratings=full @ 2,400`)", "`—`", "Not run standalone in `rebench_w10_clean_800s.json`", soaks.get("live_2400"), "—"),
            _fmt_soak_row(
                "800-season soak (`ratings=full @ 6,000`)",
                f"`{v1['wall_s']:.2f} s`",
                f"`{v1['source']}` (`ticker={v1['ticker_s']:.1f}s`, `harness={v1['harness_s']:.1f}s`)",
                soaks.get("full_6000"),
                _fmt_speedup(v1["wall_s"], (soaks.get("full_6000") or {}).get("wall_s")),
            ),
            f"| Y200 save encode (`TTD2` vs `TTDB`) | `{v1['y200_save_s']*1000:.0f} ms` | `{v1['source']}` (`Y200_s800`) | `{_fmt_opt_num(tb.get('encode_ms'), '.2f', ' ms')}` (`sim-cli import-save --ttd2-bench`, Y1202) | {_fmt_speedup(v1['y200_save_s']*1000, tb.get('encode_ms'))} |",
            f"| Y200 save load (`TTD2` vs `TTDB`) | `{v1['y200_load_ms']:.1f} ms` | `{v1['source']}` (`Y200_s800`) | `{_fmt_opt_num(tb.get('decode_ms'), '.2f', ' ms')}` (`sim-cli import-save --ttd2-bench`, Y1202) | {_fmt_speedup(v1['y200_load_ms'], tb.get('decode_ms'))} |",
            f"| Y200 save size | `{v1['y200_ttdb_stored_mib']:.3f} MiB` (`zstd`) | `{v1['source']}` (`Y200_s800`, `{v1['y200_utf8_mib']:.1f} MiB` UTF-8) | {size_cell} | {size_delta} |",
            f"| 88-JSON data load (`validate-data`) | `{v1['worldgen_s']:.2f} s` (full worldgen) | `{v1['source']}` | `{_fmt_opt_num(vd.get('wall_ms'), '.1f', ' ms')}` (`{vd.get('active_json_count')}` stems, 0 dupes) | — |",
            f"| 200-fight batch (core engine, warm) | `{_fmt_opt_num(v1f.get('run_ms'), '.2f', ' ms')}` (`{_fmt_opt_num(v1f.get('fights_per_sec_run'), '.0f', ' f/s')}`, pack `{_fmt_opt_num(v1f.get('pack_ms'), '.1f', ' ms')}`, total `{_fmt_opt_num(v1f.get('total_ms'), '.2f', ' ms')}`) | Live `fight_core_py.dll` (`ctypes`, 1T) | {v2_fight_cell} | {_fmt_speedup(v1_cmp_ms, fbp_cmp_ms)} (par {fbp_cmp_lbl}) |",
            f"| Headless peak RSS (`sim-cli` / `perf_ratchet`) | `—` | Not logged in `rebench_w10_clean_800s.json` | {headless_rss_cell} | — |",
            f"| Desktop tree RSS (real GPU) | `{v1['desktop_rss_mib_doc']:.2f} MiB` | `{v1['desktop_rss_source']}` | {rss_cell} | {rss_delta} |",
            f"| Full test suite wall time | `{v1['fast_suite_s_doc']:.1f} s` | `{v1['fast_suite_source']}` | `{_fmt_opt_num(nx_s, '.2f', ' s')}` (`{nx.get('passed')}/{nx.get('tests_run')}` `cargo nextest` warm, ok=`{nx.get('ok')}`) | {_fmt_speedup(v1['fast_suite_s_doc'], nx_s)} |",
            f"| Web core bundle (gzip) | N/A (Godot desktop) | — | {bb_cell} | PASS={bb.get('ok')} |",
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
            f"| Dao Do constellation | `{dc.get('dao_do_nodes', '?')}` nodes / `{dc.get('dao_do_edges', '?')}` edges / `{dds.get('unique_clusters', '?')}` clusters / `{dds.get('areas', '?')}` areas / `{dds.get('keystones', '?')}` keystones + `{dds.get('starts', '?')}` starts / `{dds.get('mastery_groups', '?')}` mastery groups |",
            f"| 301-Way graphs | `{dc.get('dao_way_nodes', '?')}` nodes / `{dc.get('dao_way_edges', '?')}` edges / `{dc.get('dao_ways', '?')}` ways |",
            f"| World map dimensions | `{dc.get('provinces', '?')}` provinces / `{dc.get('places', '?')}` places / `{dc.get('sects', '?')}` sects / `{dc.get('regions', '?')}` regions |",
            f"| Actions inventory & vectors | `{fx['actions_inventory_count']}` actions / `{fx['action_vectors_count']}` vectors |",
            f"| `EscRouter` truth matrix (live Node run) | `ok={parity['esc_router_live_test']['ok']}`, mentions 40,960=`{parity['esc_router_live_test']['mentions_40960']}` |",
            f"| L10n `.po` (`assets/l10n/ui/`) | `en`: `{l10n['en']['entries']}` (`{l10n['en']['empty_msgstr']}` empty) · `vi`: `{l10n['vi']['entries']}` (`{l10n['vi']['empty_msgstr']}` empty) · `zh_CN`: `{l10n['zh_CN']['entries']}` (`{l10n['zh_CN']['empty_msgstr']}` empty) |",
            f"| `coverage_summary.json` | `{cov['total_files']}` total (`{cov['v2_mapped_suites']}` mapped, `{cov['v2_retired_suites']}` retired, `{cov['v2_pending_suites']}` pending) |",
            f"| `query_map_v2.json` | `{qm['total_methods']}` total (`{qm['mapped_to_sim_api']}` mapped, `{qm['dropped']}` dropped, `{qm['pending']}` pending) |",
            "",
        ]

    if visuals:
        res_label = str(visuals.get("resolution") or "1280x720").replace("x", "×")
        lines += [
            f"## 3. Side-by-Side Visual Contact Sheets ({res_label})",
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
    out_path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"[report] Wrote {out_path}")
