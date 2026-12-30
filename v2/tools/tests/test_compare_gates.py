"""Regression tests for `v2/tools/compare_gates.py` (Wave 13 RC606-P1-01)."""
from __future__ import annotations

import os
import pathlib
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone

TOOLS_DIR = pathlib.Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

from compare_gates import (
    REQUIRED_RSS_PHASES,
    _max_source_mtime,
    _resolve_platform_packed_paths,
    collect_failed_gates,
    validate_desktop_rss_report,
    write_report,
)
from compare_preview import _build_capture_mjs, _wait_cdp_ws_url, kill_proc_tree
from compare_v1_v2 import (
    _can_reuse_cached_nextest,
    _count_po_file,
    _parse_perf_ratchet_stderr,
    _sim_cli_path,
)


def _iso_from_ts(ts: float) -> str:
    return datetime.fromtimestamp(ts, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _make_passing_report(written_ts: float, exe_ts: float) -> dict[str, object]:
    return {
        "ok": True,
        "writtenAt": _iso_from_ts(written_ts),
        "exeBuildTime": _iso_from_ts(exe_ts),
        "budgetMiB": 1400.0,
        "peakTotalMiB": 950.0,
        "maxProcessTreePeakMiB": 1000.0,
        "seasonsTicked": 8,
        "isRealGpu": True,
        "gpuInfo": {"renderer": "ANGLE (NVIDIA GeForce RTX 4090)"},
        "samples": [{"phase": p, "totalMiB": 900.0} for p in REQUIRED_RSS_PHASES],
        "livingAfterMenuFromEmpty": "0",
        "consoleErrors": [],
        "pageErrors": [],
        "renderChecks": {"daoDo": True, "fight": True, "fightAfter8": True, "sect": True},
        "displayInfo": {
            "innerWidth": 1280,
            "innerHeight": 720,
            "canvasWidth": 1280,
            "canvasHeight": 720,
        },
    }


class CompareGatesTests(unittest.TestCase):
    def test_validate_desktop_rss_report_detects_stale_source_under_v2_root(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_cg_") as tmp:
            v2_root = pathlib.Path(tmp) / "v2"
            src_file = v2_root / "crates" / "sim-core" / "src" / "lib.rs"
            src_file.parent.mkdir(parents=True, exist_ok=True)
            src_file.write_text("pub fn ok() {}\n", encoding="utf-8", newline="\n")
            (v2_root / "Cargo.toml").write_text("[workspace]\n", encoding="utf-8", newline="\n")

            packed_dir = v2_root / "apps" / "desktop" / "dist" / "packed"
            if sys.platform == "win32":
                exe = packed_dir / "win-unpacked" / "Ten Thousand Daos.exe"
            elif sys.platform == "darwin":
                exe = (
                    packed_dir
                    / "darwin-unpacked"
                    / "Ten Thousand Daos.app"
                    / "Contents"
                    / "MacOS"
                    / "Electron"
                )
            else:
                exe = packed_dir / "linux-unpacked" / "Ten Thousand Daos"
            exe.parent.mkdir(parents=True, exist_ok=True)
            exe.write_bytes(b"exe")

            base_ts = 1_700_000_000.0
            os.utime(exe, (base_ts, base_ts))
            os.utime(src_file, (base_ts + 120.0, base_ts + 120.0))

            ok, reasons = validate_desktop_rss_report(
                _make_passing_report(base_ts + 5.0, base_ts),
                packed_dir,
            )
            self.assertFalse(ok)
            self.assertIn("packaged executable predates v2 source files", reasons)

            # Removing Cargo.toml must fail closed rather than silently skipping staleness.
            (v2_root / "Cargo.toml").unlink()
            ok_missing, reasons_missing = validate_desktop_rss_report(
                _make_passing_report(base_ts + 5.0, base_ts),
                packed_dir,
            )
            self.assertFalse(ok_missing)
            self.assertTrue(
                any("Cargo.toml" in r for r in reasons_missing),
                f"expected Cargo.toml fail-closed reason, got {reasons_missing}",
            )

    def test_validate_desktop_rss_report_passes_when_fresh_and_scans_extra_dirs(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_cg_fresh_") as tmp:
            v2_root = pathlib.Path(tmp) / "v2"
            extra_src = v2_root / "packages" / "bridge-types" / "src" / "index.ts"
            extra_src.parent.mkdir(parents=True, exist_ok=True)
            extra_src.write_text("export {};\n", encoding="utf-8", newline="\n")
            (v2_root / "Cargo.toml").write_text("[workspace]\n", encoding="utf-8", newline="\n")

            packed_dir = v2_root / "apps" / "desktop" / "dist" / "packed"
            if sys.platform == "win32":
                exe = packed_dir / "win-unpacked" / "Ten Thousand Daos.exe"
            elif sys.platform == "darwin":
                exe = (
                    packed_dir
                    / "darwin-unpacked"
                    / "Ten Thousand Daos.app"
                    / "Contents"
                    / "MacOS"
                    / "Electron"
                )
            else:
                exe = packed_dir / "linux-unpacked" / "Ten Thousand Daos"
            exe.parent.mkdir(parents=True, exist_ok=True)
            exe.write_bytes(b"exe")

            base_ts = 1_700_000_000.0
            os.utime(v2_root / "Cargo.toml", (base_ts - 60.0, base_ts - 60.0))
            os.utime(extra_src, (base_ts - 60.0, base_ts - 60.0))
            os.utime(exe, (base_ts, base_ts))

            ok, reasons = validate_desktop_rss_report(
                _make_passing_report(base_ts + 5.0, base_ts),
                packed_dir,
            )
            self.assertTrue(ok, f"expected pass, got reasons={reasons}")

            # Touching packages/bridge-types/src must mark the package stale (RC606-P3-06).
            os.utime(extra_src, (base_ts + 120.0, base_ts + 120.0))
            ok_stale, reasons_stale = validate_desktop_rss_report(
                _make_passing_report(base_ts + 5.0, base_ts),
                packed_dir,
            )
            self.assertFalse(ok_stale)
            self.assertIn("packaged executable predates v2 source files", reasons_stale)

    def test_capture_mjs_contains_no_fetch_data_uri(self) -> None:
        # RC14-6-04: packaged Electron strict `connect-src 'self' app:` CSP blocks fetch("data:...").
        mjs = _build_capture_mjs(
            "file:///pw/index.mjs",
            0,
            pathlib.Path("/tmp/v2-vis"),
            1280,
            720,
            cdp_url="ws://127.0.0.1:9222/devtools/browser/abc",
        )
        self.assertNotIn('fetch("data:', mjs)
        self.assertNotIn("fetch(`data:", mjs)
        self.assertIn("createImageBitmap(new Blob([bytes]", mjs)

    def test_rss_validator_rejects_bools_nonfinite_zero_errors_and_config_staleness(self) -> None:
        # RC14-6-20: finite positive numbers, non-bool, consoleErrors/pageErrors, config mtime.
        with tempfile.TemporaryDirectory(prefix="ttd_cg_w14_") as tmp:
            v2_root = pathlib.Path(tmp) / "v2"
            v2_root.mkdir(parents=True, exist_ok=True)
            (v2_root / "Cargo.toml").write_text("[workspace]\n", encoding="utf-8", newline="\n")
            cfg = v2_root / "apps" / "desktop" / "package.json"
            cfg.parent.mkdir(parents=True, exist_ok=True)
            cfg.write_text('{"name":"desktop"}\n', encoding="utf-8", newline="\n")
            packed_dir = v2_root / "apps" / "desktop" / "dist" / "packed"
            exe = (
                packed_dir / "win-unpacked" / "Ten Thousand Daos.exe"
                if sys.platform == "win32"
                else packed_dir / "linux-unpacked" / "Ten Thousand Daos"
            )
            exe.parent.mkdir(parents=True, exist_ok=True)
            exe.write_bytes(b"exe")
            base_ts = 1_700_000_000.0
            os.utime(v2_root / "Cargo.toml", (base_ts - 60.0, base_ts - 60.0))
            os.utime(cfg, (base_ts - 60.0, base_ts - 60.0))
            os.utime(exe, (base_ts, base_ts))

            bad_bool = _make_passing_report(base_ts + 5.0, base_ts)
            bad_bool["seasonsTicked"] = True
            bad_bool["peakTotalMiB"] = float("nan")
            bad_bool["consoleErrors"] = ["boom"]
            bad_bool["pageErrors"] = None
            ok_bad, reasons_bad = validate_desktop_rss_report(bad_bool, packed_dir)
            self.assertFalse(ok_bad)
            self.assertTrue(any("seasonsTicked" in r for r in reasons_bad))
            self.assertTrue(any("peakTotalMiB" in r for r in reasons_bad))
            self.assertTrue(any("consoleErrors" in r for r in reasons_bad))
            self.assertTrue(any("pageErrors" in r for r in reasons_bad))

            # Touching apps/desktop/package.json must mark package stale.
            os.utime(cfg, (base_ts + 120.0, base_ts + 120.0))
            ok_cfg, reasons_cfg = validate_desktop_rss_report(
                _make_passing_report(base_ts + 5.0, base_ts), packed_dir
            )
            self.assertFalse(ok_cfg)
            self.assertIn("packaged executable predates v2 source files", reasons_cfg)

    def test_parity_validate_data_gate_and_write_report_resilience(self) -> None:
        # RC14-6-13: failed validate-data must fail gate and never raise KeyError in write_report.
        parity_fail = {
            "oracle": {
                "tag": "oracle-ref-v1",
                "commit": "abcdef123456",
                "deviations_count": 0,
                "oracle_git": {"clean": True},
            },
            "validate_data_ok": False,
            "data_counts": {},
            "dao_do_stats": {},
            "coverage_summary_counts": {
                "total_files": 1,
                "v2_mapped_suites": 1,
                "v2_retired_suites": 0,
                "v2_pending_suites": 0,
            },
            "query_map_v2_counts": {
                "total_methods": 1,
                "mapped_to_sim_api": 1,
                "dropped": 0,
                "pending": 0,
            },
            "fixtures": {
                "combat_dll_fuzz_200": 200,
                "actions_inventory_count": 10,
                "action_vectors_count": 10,
            },
            "l10n_po": {
                "en": {"entries": 10, "empty_msgstr": 0},
                "vi": {"entries": 10, "empty_msgstr": 0},
                "zh_CN": {"entries": 10, "empty_msgstr": 0},
            },
            "esc_router_live_test": {"ok": True, "mentions_40960": True},
            "nextest_workspace": {"ok": True, "passed": 10, "tests_run": 10, "failed": 0},
            "nextest_sim_session_parallel": {"ok": True, "passed": 5, "tests_run": 5, "failed": 0},
        }
        failed = collect_failed_gates(None, parity_fail, None)
        self.assertIn("parity.validate_data", failed)
        with tempfile.TemporaryDirectory(prefix="ttd_cg_rep_") as tmp:
            out_md = pathlib.Path(tmp) / "report.md"
            write_report(out_md, pathlib.Path(tmp), None, parity_fail, None)
            self.assertIn("`?` nodes", out_md.read_text(encoding="utf-8"))

    def test_cached_nextest_freshness_and_plural_po_empty_detection(self) -> None:
        # RC14-6-12 + RC14-6-16: reject stale nextest_workspace.json & catch empty plural msgstr[0].
        with tempfile.TemporaryDirectory(prefix="ttd_cg_po_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            src = v2_root / "crates" / "sim-core" / "src" / "lib.rs"
            src.parent.mkdir(parents=True, exist_ok=True)
            src.write_text("pub fn x() {}\n", encoding="utf-8", newline="\n")
            ws_json = root / "nextest_workspace.json"
            ws_json.write_text('{"ok":true}\n', encoding="utf-8", newline="\n")
            base_ts = 1_700_000_000.0
            os.utime(ws_json, (base_ts, base_ts))
            os.utime(src, (base_ts + 30.0, base_ts + 30.0))
            self.assertFalse(
                _can_reuse_cached_nextest(ws_json, perf_ran_this_invocation=False, v2_root=v2_root)
            )
            self.assertTrue(
                _can_reuse_cached_nextest(ws_json, perf_ran_this_invocation=True, v2_root=v2_root)
            )
            os.utime(ws_json, (base_ts + 60.0, base_ts + 60.0))
            self.assertTrue(
                _can_reuse_cached_nextest(ws_json, perf_ran_this_invocation=False, v2_root=v2_root)
            )

            po = root / "sample.po"
            po.write_text(
                'msgid ""\nmsgstr ""\n\n'
                'msgid "one item"\nmsgid_plural "%d items"\n'
                'msgstr[0] ""\nmsgstr[1] "%d items"\n',
                encoding="utf-8",
                newline="\n",
            )
            counts = _count_po_file(po)
            self.assertEqual(counts["entries"], 1)
            self.assertEqual(counts["empty_msgstr"], 1)


_BASE_TS = 1_700_000_000.0


def _make_fresh_package(parent: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path]:
    """Creates `<parent>/v2` with Cargo.toml (old mtime) and a packed exe at `_BASE_TS`."""
    v2_root = parent / "v2"
    v2_root.mkdir(parents=True, exist_ok=True)
    cargo = v2_root / "Cargo.toml"
    cargo.write_text("[workspace]\n", encoding="utf-8", newline="\n")
    os.utime(cargo, (_BASE_TS - 60.0, _BASE_TS - 60.0))
    packed_dir = v2_root / "apps" / "desktop" / "dist" / "packed"
    _unpacked, exe, _resources = _resolve_platform_packed_paths(packed_dir)
    exe.parent.mkdir(parents=True, exist_ok=True)
    exe.write_bytes(b"exe")
    os.utime(exe, (_BASE_TS, _BASE_TS))
    return v2_root, packed_dir


def _touch(path: pathlib.Path, ts: float) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"x")
    os.utime(path, (ts, ts))


class CompareGatesWave15Tests(unittest.TestCase):
    def _validate(self, packed_dir: pathlib.Path, **overrides: object) -> tuple[bool, list[str]]:
        report = _make_passing_report(_BASE_TS + 5.0, _BASE_TS)
        for key, val in overrides.items():
            if val is _DROP:
                report.pop(key, None)
            else:
                report[key] = val
        return validate_desktop_rss_report(report, packed_dir)

    def test_skip_dirs_checked_relative_to_scan_root(self) -> None:
        # RC15-6-11: a CI workspace under an ancestor `build/` dir must not skip every source file.
        with tempfile.TemporaryDirectory(prefix="ttd_cg_rel_") as tmp:
            v2_root, packed_dir = _make_fresh_package(pathlib.Path(tmp) / "build" / "dist")
            src = v2_root / "crates" / "sim-core" / "src" / "lib.rs"
            _touch(src, _BASE_TS - 60.0)
            ok, reasons = self._validate(packed_dir)
            self.assertTrue(ok, f"expected pass, got {reasons}")
            # Skip dirs BELOW the scan root are still ignored.
            _touch(v2_root / "crates" / "sim-core" / "target" / "debug" / "x.rs", _BASE_TS + 120.0)
            ok_skip, reasons_skip = self._validate(packed_dir)
            self.assertTrue(ok_skip, f"target/ must stay skipped, got {reasons_skip}")
            os.utime(src, (_BASE_TS + 120.0, _BASE_TS + 120.0))
            ok_stale, reasons_stale = self._validate(packed_dir)
            self.assertFalse(ok_stale)
            self.assertIn("packaged executable predates v2 source files", reasons_stale)

    def test_max_process_tree_peak_required_finite_positive_within_budget(self) -> None:
        # RC15-6-24: null/omitted maxProcessTreePeakMiB must fail closed.
        with tempfile.TemporaryDirectory(prefix="ttd_cg_tree_") as tmp:
            _v2_root, packed_dir = _make_fresh_package(pathlib.Path(tmp))
            ok, reasons = self._validate(packed_dir)
            self.assertTrue(ok, f"expected pass, got {reasons}")
            for bad in (_DROP, None, 0, -5.0, float("inf"), float("nan"), True, "900", 1400.5):
                ok_bad, reasons_bad = self._validate(packed_dir, maxProcessTreePeakMiB=bad)
                self.assertFalse(ok_bad, f"maxProcessTreePeakMiB={bad!r} must fail")
                self.assertTrue(any("maxProcessTreePeakMiB" in r for r in reasons_bad), reasons_bad)
            ok_edge, reasons_edge = self._validate(packed_dir, maxProcessTreePeakMiB=1400.0)
            self.assertTrue(ok_edge, f"budget edge must pass, got {reasons_edge}")

    def test_packaged_asset_subdirs_scanned_and_is_real_gpu_strict(self) -> None:
        # RC15-6-29: non-data packaged assets mark staleness; `.import`/`_src` stay excluded.
        with tempfile.TemporaryDirectory(prefix="ttd_cg_assets_") as tmp:
            v2_root, packed_dir = _make_fresh_package(pathlib.Path(tmp))
            assets = v2_root.parent / "assets"
            _touch(assets / "data" / "items.json", _BASE_TS - 60.0)
            _touch(assets / "icons" / "a.png.import", _BASE_TS + 120.0)
            _touch(assets / "icons" / "dao_do" / "_src" / "big.psd", _BASE_TS + 120.0)
            ok, reasons = self._validate(packed_dir)
            self.assertTrue(ok, f"excluded assets must not mark stale, got {reasons}")
            for i, rel in enumerate(("l10n/ui/vi.po", "audio/sfx/hit.ogg", "portraits/cast/a.webp")):
                _touch(assets / rel, _BASE_TS + 120.0 + i)
                ok_stale, reasons_stale = self._validate(packed_dir)
                self.assertFalse(ok_stale, f"assets/{rel} must mark stale")
                self.assertIn("packaged executable predates v2 source files", reasons_stale)
                os.utime(assets / rel, (_BASE_TS - 60.0, _BASE_TS - 60.0))
            for truthy in ("false", "true", 1, [True]):
                ok_gpu, reasons_gpu = self._validate(packed_dir, isRealGpu=truthy)
                self.assertFalse(ok_gpu, f"isRealGpu={truthy!r} must fail")
                self.assertTrue(any("non-hardware GPU" in r for r in reasons_gpu), reasons_gpu)

    def test_wait_cdp_ws_url_fails_fast_when_electron_exited(self) -> None:
        # RC15-6-23: a crashed Electron must fail immediately with rc + stderr tail, not stall 30 s.
        class _DeadProc:
            returncode = 3

            def poll(self) -> int:
                return 3

        lines = ["boot failure: no display\n"]
        start = time.monotonic()
        with self.assertRaises(RuntimeError) as ctx:
            _wait_cdp_ws_url(lines, timeout_s=30.0, proc=_DeadProc())  # type: ignore[arg-type]
        self.assertLess(time.monotonic() - start, 5.0)
        self.assertIn("rc=3", str(ctx.exception))
        self.assertIn("no display", str(ctx.exception))

    def test_wait_cdp_ws_url_returns_logged_url(self) -> None:
        lines = ["noise\n", "DevTools listening on ws://127.0.0.1:9222/devtools/browser/abc\n"]
        self.assertEqual(
            _wait_cdp_ws_url(lines, timeout_s=1.0),
            "ws://127.0.0.1:9222/devtools/browser/abc",
        )

    def test_max_source_mtime_tracks_tests_and_web_public(self) -> None:
        # RC16-6-09: edits to v2/tests/ or v2/apps/web/public/ must invalidate stale reports.
        with tempfile.TemporaryDirectory(prefix="ttd_cg_w16_") as tmp:
            v2_root, packed_dir = _make_fresh_package(pathlib.Path(tmp))
            for rel in ("tests/sim-oracle-tests/fixtures/y200_prestate.json", "apps/web/public/logo.webp"):
                fp = v2_root / rel
                _touch(fp, _BASE_TS - 60.0)
            ok, reasons = self._validate(packed_dir)
            self.assertTrue(ok, f"expected pass, got {reasons}")
            for i, rel in enumerate(("tests/sim-oracle-tests/fixtures/y200_prestate.json", "apps/web/public/logo.webp")):
                bumped = _BASE_TS + 120.0 + i
                os.utime(v2_root / rel, (bumped, bumped))
                self.assertGreaterEqual(_max_source_mtime(v2_root), bumped)
                ok_stale, reasons_stale = self._validate(packed_dir)
                self.assertFalse(ok_stale, f"{rel} must mark package stale")
                self.assertIn("packaged executable predates v2 source files", reasons_stale)
                os.utime(v2_root / rel, (_BASE_TS - 60.0, _BASE_TS - 60.0))

    def test_kill_proc_tree_uses_process_group_on_posix(self) -> None:
        # RC16-6-15: POSIX branch must kill process group via os.killpg, and Popen uses start_new_session.
        preview_src = (TOOLS_DIR / "compare_preview.py").read_text(encoding="utf-8")
        self.assertGreaterEqual(preview_src.count("start_new_session=(sys.platform != \"win32\")"), 2)
        self.assertIn("os.killpg(os.getpgid(proc.pid), signal.SIGTERM)", preview_src)
        self.assertIn("os.killpg(os.getpgid(proc.pid), signal.SIGKILL)", preview_src)
        calls: list[tuple[int, int]] = []
        import unittest.mock as mock

        class _FakeProc:
            pid = 4242

            def poll(self) -> None:
                return None

            def wait(self, timeout: int = 8) -> int:
                return 0

            def kill(self) -> None:
                raise AssertionError("should terminate via killpg")

        with (
            mock.patch("compare_preview.sys.platform", "linux"),
            mock.patch("compare_preview.os.getpgid", create=True, return_value=4242),
            mock.patch("compare_preview.os.killpg", create=True, side_effect=lambda pg, sig: calls.append((pg, sig))),
        ):
            kill_proc_tree(_FakeProc())  # type: ignore[arg-type]
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][0], 4242)

    def test_parse_perf_ratchet_stderr_supports_peak_rss_and_legacy_formats(self) -> None:
        # T-137: perf_ratchet.rs emits PeakRSS={:.1}MiB (positive or -1.0 when unsupported).
        sample_peak = (
            "[perf_ratchet] Y200 x40 (observer): mean=4.125ms p50=3.900ms p99=7.250ms max=8.100ms | "
            "TTD2 enc=18.50ms dec=24.75ms size=2097152B | PeakRSS=184.2MiB | living=5112\n"
            "[perf_ratchet] per-hook mean ms (top 15):\n"
            "  S6_economy                  1.234 ms\n"
            "  S8_event_engine             0.456 ms\n"
        )
        parsed = _parse_perf_ratchet_stderr(sample_peak)
        self.assertAlmostEqual(parsed["mean_ms"], 4.125)
        self.assertAlmostEqual(parsed["p50_ms"], 3.900)
        self.assertAlmostEqual(parsed["p99_ms"], 7.250)
        self.assertAlmostEqual(parsed["max_ms"], 8.100)
        self.assertAlmostEqual(parsed["ttd2_enc_ms"], 18.50)
        self.assertAlmostEqual(parsed["ttd2_dec_ms"], 24.75)
        self.assertEqual(parsed["ttd2_size_bytes"], 2097152)
        self.assertAlmostEqual(parsed["peak_rss_mib"], 184.2)
        self.assertAlmostEqual(parsed["rss_end_mib"], 184.2)
        self.assertEqual(parsed["living_end"], 5112)
        self.assertEqual(len(parsed["top_hooks"]), 2)

        sample_unavail = (
            "[perf_ratchet] Y200 x40 (observer): mean=4.0ms p50=3.9ms p99=7.0ms max=8.0ms | "
            "TTD2 enc=18.0ms dec=24.0ms size=1000B | PeakRSS=-1.0MiB | living=5000\n"
        )
        parsed_unavail = _parse_perf_ratchet_stderr(sample_unavail)
        self.assertIsNone(parsed_unavail["peak_rss_mib"])
        self.assertEqual(parsed_unavail["living_end"], 5000)

        sample_legacy = (
            "[perf_ratchet] Y200 x40 (observer): mean=5.0ms p50=4.5ms p99=9.0ms max=10.0ms | "
            "TTD2 enc=20.0ms dec=25.0ms size=2000B | RSS(gd=100.0,imp=150.0,40s=210.5,end=195.0)MiB | living=5050\n"
        )
        parsed_legacy = _parse_perf_ratchet_stderr(sample_legacy)
        self.assertAlmostEqual(parsed_legacy["rss_40s_mib"], 210.5)
        self.assertAlmostEqual(parsed_legacy["peak_rss_mib"], 210.5)
        self.assertEqual(parsed_legacy["living_end"], 5050)

    def test_sim_cli_path_fails_fast_when_binary_is_stale(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_simcli_fresh_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            src = v2_root / "crates" / "sim-core" / "src" / "lib.rs"
            crate_toml = v2_root / "crates" / "sim-core" / "Cargo.toml"
            cli_build = v2_root / "edge" / "sim-cli" / "build.rs"
            lockfile = v2_root / "Cargo.lock"
            _touch(src, _BASE_TS - 30.0)
            _touch(crate_toml, _BASE_TS - 30.0)
            _touch(cli_build, _BASE_TS - 30.0)
            _touch(lockfile, _BASE_TS - 30.0)
            _touch(v2_root / "Cargo.toml", _BASE_TS - 30.0)
            target_dir = v2_root / ".targets" / "slot-8"
            exe = target_dir / "release" / ("sim-cli.exe" if sys.platform == "win32" else "sim-cli")
            _touch(exe, _BASE_TS)

            # Non-compile-input files touched after binary mtime must NOT cause false staleness.
            _touch(v2_root / "crates" / "sim-session" / "tests" / "foo.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-core" / "benches" / "b.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-core" / "examples" / "e.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-api" / "bindings" / "B.ts", _BASE_TS + 120.0)

            self.assertEqual(_sim_cli_path(target_dir, v2_root=v2_root), exe)

            for idx, inp in enumerate((src, crate_toml, cli_build, lockfile), start=1):
                os.utime(inp, (_BASE_TS + 60.0 * idx, _BASE_TS + 60.0 * idx))
                with self.assertRaises(RuntimeError) as ctx:
                    _sim_cli_path(target_dir, v2_root=v2_root)
                self.assertIn("Stale release sim-cli", str(ctx.exception))
                os.utime(inp, (_BASE_TS - 30.0, _BASE_TS - 30.0))

    def test_compare_v1_v2_nextest_excludes_napi_crates(self) -> None:
        src = (TOOLS_DIR / "compare_v1_v2.py").read_text(encoding="utf-8")
        self.assertNotIn('["cargo", "nextest", "run", "--workspace"]', src)
        self.assertGreaterEqual(
            src.count('["cargo", "nextest", "run", "--workspace", "--exclude", "napi-sim", "--exclude", "napi-steam"]'),
            2,
        )

    def test_coverage_summary_has_zero_broken_v2_targets(self) -> None:
        import json

        repo_root = TOOLS_DIR.parents[1]
        cov_path = repo_root / "v2" / "parity" / "coverage_summary.json"
        data = json.loads(cov_path.read_text(encoding="utf-8"))
        broken = [
            (s.get("path"), s.get("v2_target"))
            for s in data["suites"]
            if isinstance(s.get("v2_target"), str)
            and s["v2_target"]
            and not s["v2_target"].startswith("retired:")
            and not (repo_root / s["v2_target"]).is_file()
        ]
        self.assertEqual(broken, [], f"broken v2_target refs: {broken}")

_DROP = object()


if __name__ == "__main__":
    unittest.main()
