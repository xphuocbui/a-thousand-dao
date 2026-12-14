#!/usr/bin/env python3
"""Unit tests for tools/run-tests-balanced.py.

Run: ``python -I -m unittest tests/unit/tools/test_run_tests_balanced.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import pathlib
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
RUNNER_PATH = REPO_ROOT / "tools" / "run-tests-balanced.py"


def _load_runner():
    spec = importlib.util.spec_from_file_location("run_tests_balanced", RUNNER_PATH)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


rtb = _load_runner()


class _FakeProc:
    def __init__(self, alive: bool = True) -> None:
        self.alive = alive
        self.killed = False
        self.waited = False

    def poll(self) -> int | None:
        return None if self.alive else 0

    def kill(self) -> None:
        self.killed = True
        self.alive = False

    def wait(self, timeout: float | None = None) -> int:
        self.waited = True
        return 0


class RunTestsBalancedTest(unittest.TestCase):
    def test_builtin_selftest_passes(self) -> None:
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = rtb.run_selftest()
        self.assertEqual(rc, 0, buf.getvalue())
        self.assertIn("SELFTEST PASSED", buf.getvalue())

    def test_float_timings_roundtrip_and_min_body_secs(self) -> None:
        self.assertAlmostEqual(rtb.MIN_BODY_SECS, 0.15, places=6)
        with tempfile.TemporaryDirectory(prefix="rtb_float_") as td:
            root = pathlib.Path(td)
            (root / "tests/unit/a").mkdir(parents=True)
            (root / "tests/unit/a/fast_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            (root / "tests/unit/a/tiny_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            tsv = root / "reports/test-times.tsv"

            rtb.save_test_times_atomic(
                tsv,
                {
                    "tests/unit/a/fast_test.gd": 3.75,
                    "tests/unit/a/tiny_test.gd": 0.25,
                    "tests/unit/a/int_val_test.gd": 7,
                },
            )
            raw = tsv.read_text(encoding="utf-8")
            self.assertIn("tests/unit/a/fast_test.gd\t3.75\n", raw)
            self.assertIn("tests/unit/a/tiny_test.gd\t0.25\n", raw)
            self.assertIn("tests/unit/a/int_val_test.gd\t7.00\n", raw)

            reloaded = rtb.load_test_times(tsv)
            self.assertAlmostEqual(reloaded["tests/unit/a/fast_test.gd"], 3.75, places=6)
            self.assertAlmostEqual(reloaded["tests/unit/a/tiny_test.gd"], 0.25, places=6)
            self.assertAlmostEqual(reloaded["tests/unit/a/int_val_test.gd"], 7.0, places=6)

            units = rtb.build_units(
                root,
                ["tests/unit/a/fast_test.gd", "tests/unit/a/tiny_test.gd"],
                reloaded,
                boot_secs=3.5,
            )
            by_key = {u.key: u for u in units}
            self.assertAlmostEqual(by_key["tests/unit/a/fast_test.gd"].body_secs, 0.25, places=6)
            self.assertAlmostEqual(by_key["tests/unit/a/tiny_test.gd"].body_secs, 0.15, places=6)

    def test_failed_run_timing_protection(self) -> None:
        u_pass = rtb.TestUnit("tests/unit/a/pass_test.gd", "tests/unit/a/pass_test.gd", None, 10.0, 6.5, True)
        u_fail = rtb.TestUnit("tests/unit/a/fail_test.gd", "tests/unit/a/fail_test.gd", None, 10.0, 6.5, True)
        u_orphan = rtb.TestUnit("tests/unit/a/orphan_test.gd", "tests/unit/a/orphan_test.gd", None, 10.0, 6.5, True)
        u_skip = rtb.TestUnit("tests/unit/a/skip_test.gd", "tests/unit/a/skip_test.gd", None, 10.0, 6.5, True)
        u_single_ok = rtb.TestUnit("tests/unit/a/ok_test.gd", "tests/unit/a/ok_test.gd", None, 10.0, 6.5, True)
        u_single_fail = rtb.TestUnit("tests/unit/a/bad_test.gd", "tests/unit/a/bad_test.gd", None, 10.0, 6.5, True)

        ok_log = (
            "Run Test Suite: res://tests/unit/a/ok_test.gd\n"
            "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 1s 200ms\n"
            "Overall Summary: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
        )
        bad_log = (
            "Run Test Suite: res://tests/unit/a/bad_test.gd\n"
            "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 20ms\n"
            "Overall Summary: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
        )
        multi_log = (
            "Run Test Suite: res://tests/unit/a/pass_test.gd\n"
            "Statistics: 4 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 2s 250ms\n"
            "Run Test Suite: res://tests/unit/a/fail_test.gd\n"
            "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 50ms\n"
            "Run Test Suite: res://tests/unit/a/orphan_test.gd\n"
            "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 3 orphans | PASSED 40ms\n"
            "Overall Summary: 7 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 3 orphans |\n"
        )

        r_single_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [u_single_ok], 10.0), 0, False, 4.73, "1.log")
        r_single_fail = rtb.parse_gdunit_output(bad_log, rtb.Bucket(2, [u_single_fail], 10.0), 100, False, 1.10, "2.log")
        r_single_skip = rtb.parse_gdunit_output(
            "No test cases found, abort test run!\n", rtb.Bucket(3, [u_skip], 10.0), 0, False, 2.0, "3.log"
        )
        r_multi = rtb.parse_gdunit_output(
            multi_log, rtb.Bucket(4, [u_pass, u_fail, u_orphan], 20.0), 100, False, 7.0, "4.log"
        )

        updates = rtb.collect_timing_updates([r_single_ok, r_single_fail, r_single_skip, r_multi], boot_secs=3.5)
        self.assertEqual(set(updates.keys()), {"tests/unit/a/ok_test.gd", "tests/unit/a/pass_test.gd"})
        self.assertAlmostEqual(updates["tests/unit/a/ok_test.gd"], 4.73, places=2)
        self.assertAlmostEqual(updates["tests/unit/a/pass_test.gd"], 5.75, places=2)

    def test_orphan_defensive_gate_detail_extraction_and_summary(self) -> None:
        unit = rtb.TestUnit("tests/unit/a/leak_test.gd", "tests/unit/a/leak_test.gd", None, 5.0, 1.5, True)
        bucket = rtb.Bucket(1, [unit], 5.0)
        orphan_log = (
            "Run Test Suite: res://tests/unit/a/leak_test.gd\n"
            "WARNING:\n"
            " Detected 3 orphan nodes during test execution!\n"
            "    res://tests/unit/a/leak_test.gd > test_widget_leak (orphan)\n"
            "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 3 orphans | PASSED 100ms\n"
            "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 3 orphans |\n"
        )
        # Even if Godot exited 0, orphans > 0 must fail defensively.
        res = rtb.parse_gdunit_output(orphan_log, bucket, 0, False, 4.2, "o.log")
        self.assertFalse(res.passed)
        self.assertEqual(res.orphans, 3)
        self.assertTrue(any("WARNING:" in ln for ln in res.failure_lines), res.failure_lines)
        self.assertTrue(any("Detected 3 orphan" in ln for ln in res.failure_lines), res.failure_lines)
        self.assertTrue(any("test_widget_leak" in ln for ln in res.failure_lines), res.failure_lines)

        summary = rtb.format_final_summary([unit], [bucket], [res], 1, 4.2, False, False)
        self.assertIn("3 orphans", summary)

    def test_packing_tier_split_cold_cache_and_wave_alignment(self) -> None:
        self.assertEqual(rtb.DEFAULT_MAX_PER_BUCKET, 24)

        # Warm cache: unknown integration capped at 1/bucket, unknown unit allowed up to 4/bucket.
        known = [
            rtb.TestUnit(f"tests/unit/k/k{i:02d}_test.gd", f"tests/unit/k/k{i:02d}_test.gd", None, 4.5, 1.0, True)
            for i in range(16)
        ]
        unk_int = [
            rtb.TestUnit(
                f"tests/integration/i/i{i}_test.gd",
                f"tests/integration/i/i{i}_test.gd",
                None,
                None,
                rtb.DEFAULT_UNKNOWN_INTEGRATION_BODY,
                False,
            )
            for i in range(2)
        ]
        unk_unit = [
            rtb.TestUnit(
                f"tests/unit/u/u{i}_test.gd",
                f"tests/unit/u/u{i}_test.gd",
                None,
                None,
                rtb.DEFAULT_UNKNOWN_BODY,
                False,
            )
            for i in range(8)
        ]
        warm_buckets = rtb.plan_buckets(known + unk_int + unk_unit, jobs=4, boot_secs=3.5)
        for b in warm_buckets:
            n_unk_int = sum(1 for u in b.units if not u.is_known and rtb.is_integration_path(u.path))
            n_unk_unit = sum(1 for u in b.units if not u.is_known and not rtb.is_integration_path(u.path))
            self.assertLessEqual(n_unk_int, 1)
            self.assertLessEqual(n_unk_unit, 4)

        # Cold cache (known_count == 0): 120 unknown unit tests pack cleanly instead of 120 single-file boots.
        cold_unit = [
            rtb.TestUnit(
                f"tests/unit/u/c{i:03d}_test.gd",
                f"tests/unit/u/c{i:03d}_test.gd",
                None,
                None,
                rtb.DEFAULT_UNKNOWN_BODY,
                False,
            )
            for i in range(120)
        ]
        cold_buckets = rtb.plan_buckets(cold_unit, jobs=4, boot_secs=3.5)
        self.assertLessEqual(len(cold_buckets), 12)
        self.assertTrue(all(len(b.units) <= rtb.DEFAULT_MAX_PER_BUCKET for b in cold_buckets))

        # Cold cache mixed with integration: integration unknowns still capped at 1/bucket.
        cold_mixed = unk_int + cold_unit[:48]
        cold_mixed_buckets = rtb.plan_buckets(cold_mixed, jobs=4, boot_secs=3.5)
        self.assertLessEqual(len(cold_mixed_buckets), 10)
        for b in cold_mixed_buckets:
            n_unk_int = sum(1 for u in b.units if not u.is_known and rtb.is_integration_path(u.path))
            self.assertLessEqual(n_unk_int, 1)

        # Wave-aligned Regime 2: 200 x 2.0s suites across 8 workers should align tightly with minimal spread.
        wave_units = [
            rtb.TestUnit(f"tests/unit/w/w{i:03d}_test.gd", f"tests/unit/w/w{i:03d}_test.gd", None, 5.5, 2.0, True)
            for i in range(200)
        ]
        wave_buckets = rtb.plan_buckets(wave_units, jobs=8, boot_secs=3.5)
        self.assertEqual(len(wave_buckets) % 8, 0, f"expected wave-aligned bucket count, got {len(wave_buckets)}")
        ms, min_w = rtb.simulate_makespan(wave_buckets, 8)
        self.assertLessEqual(ms - min_w, 5.0)

    def test_tier_domain_max_secs_and_changed_mapping(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_filters_") as td:
            root = pathlib.Path(td)
            for d in (
                "tests/unit/combat",
                "tests/unit/ui",
                "tests/unit/core",
                "tests/integration/combat",
                "tests/parity",
            ):
                (root / d).mkdir(parents=True)
            files_to_make = [
                "tests/unit/combat/fast_test.gd",
                "tests/unit/combat/slow_test.gd",
                "tests/unit/combat/unrec_test.gd",
                "tests/unit/ui/hud_test.gd",
                "tests/unit/core/rng_test.gd",
                "tests/integration/combat/soak_test.gd",
                "tests/parity/quick_parity_test.gd",
                "tests/parity/slow_parity_test.gd",
                "tests/parity/unrec_parity_test.gd",
            ]
            for rel in files_to_make:
                (root / rel).write_text("extends GdUnitTestSuite\n", encoding="utf-8")

            times = {
                "tests/unit/combat/fast_test.gd": 4.0,
                "tests/unit/combat/slow_test.gd": 22.0,
                "tests/unit/ui/hud_test.gd": 10.0,
                "tests/unit/core/rng_test.gd": 3.5,
                "tests/integration/combat/soak_test.gd": 75.0,
                "tests/parity/quick_parity_test.gd": 9.5,
                "tests/parity/slow_parity_test.gd": 35.0,
            }

            # --tier unit / integration / parity / fast
            unit_files = rtb.discover_test_files(root, [], run_all=True, scan_dirs=rtb.TIER_SCAN_DIRS["unit"])
            self.assertEqual(len(unit_files), 5)
            int_files = rtb.discover_test_files(root, [], run_all=True, scan_dirs=rtb.TIER_SCAN_DIRS["integration"])
            self.assertEqual(int_files, ["tests/integration/combat/soak_test.gd"])
            par_files = rtb.discover_test_files(root, [], run_all=True, scan_dirs=rtb.TIER_SCAN_DIRS["parity"])
            self.assertEqual(len(par_files), 3)

            fast_raw = rtb.discover_test_files(root, [], run_all=True, scan_dirs=rtb.TIER_SCAN_DIRS["fast"])
            fast_kept = rtb.filter_fast_tier(fast_raw, times)
            self.assertEqual(
                set(fast_kept),
                {
                    "tests/unit/combat/fast_test.gd",
                    "tests/unit/combat/unrec_test.gd",
                    "tests/unit/ui/hud_test.gd",
                    "tests/unit/core/rng_test.gd",
                    "tests/parity/quick_parity_test.gd",
                },
            )

            # --domain combat,ui and --domain parity
            dom_cu = rtb.resolve_domain_targets(root, "combat,ui")
            self.assertEqual(dom_cu, ["tests/unit/combat", "tests/integration/combat", "tests/unit/ui"])
            dom_par = rtb.resolve_domain_targets(root, "parity")
            self.assertEqual(dom_par, ["tests/parity"])
            with self.assertRaises(FileNotFoundError):
                rtb.resolve_domain_targets(root, "nonexistent_domain")

            # --max-secs
            all_files = rtb.discover_test_files(root, [], run_all=True)
            under_10 = rtb.filter_by_max_secs(all_files, times, max_secs=10.0)
            self.assertNotIn("tests/integration/combat/soak_test.gd", under_10)
            self.assertNotIn("tests/unit/combat/slow_test.gd", under_10)
            self.assertNotIn("tests/parity/slow_parity_test.gd", under_10)
            self.assertIn("tests/unit/combat/fast_test.gd", under_10)
            self.assertIn("tests/unit/ui/hud_test.gd", under_10)

            # --changed path mapping
            mapped = rtb.map_changed_files_to_tests(
                root,
                [
                    "tests/parity/quick_parity_test.gd",
                    "src/gameplay/combat/damage.gd",
                    "src/ui/screens/hud.gd",
                    "src/core/rng.gd",
                    "README.md",
                ],
            )
            self.assertIn("tests/parity/quick_parity_test.gd", mapped)
            self.assertIn("tests/unit/combat/fast_test.gd", mapped)
            self.assertIn("tests/unit/ui/hud_test.gd", mapped)
            self.assertIn("tests/unit/core/rng_test.gd", mapped)
            self.assertIn("tests/integration/combat/soak_test.gd", mapped)

    def test_changed_dependency_manifest_and_blind_spot_warning(self) -> None:
        # 1. Every explicit manifest target in the runner must exist in the real repository.
        all_manifest_targets: list[str] = list(rtb.CHANGED_FRAMEWORK_SMOKE_TARGETS)
        for targets in rtb.CHANGED_NATIVE_TARGETS.values():
            all_manifest_targets.extend(targets)
        for targets in rtb.CHANGED_DATA_FILE_TARGETS.values():
            all_manifest_targets.extend(targets)
        missing = [t for t in sorted(set(all_manifest_targets)) if not (REPO_ROOT / t).exists()]
        self.assertEqual(missing, [], f"Dead paths in --changed dependency manifest: {missing}")

        # 2. Verify manifest mappings against the real repository tree.
        fw_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["tests/framework/dao_test_suite.gd"])
        self.assertGreaterEqual(len(fw_mapped), 3, fw_mapped)
        self.assertIn("tests/unit/core/game_data_test.gd", fw_mapped)
        self.assertIn("tests/unit/session/game_session_flow_test.gd", fw_mapped)
        self.assertIn("tests/unit/ui/ui_hud_readouts_test.gd", fw_mapped)

        fc_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["native/fight_core/src/fight_engine.hpp"])
        self.assertTrue(any(p.startswith("tests/parity/") for p in fc_mapped), fc_mapped)
        self.assertIn("tests/unit/combat/fight_native_parity_test.gd", fc_mapped)
        self.assertIn("tests/unit/ranking/rating_native_batch_test.gd", fc_mapped)
        self.assertIn("tests/unit/build/dao_do_allocator_native_parity_test.gd", fc_mapped)

        wc_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["native/world_core/src/world_sim.cpp"])
        self.assertIn("tests/unit/world/world_core_native_parity_test.gd", wc_mapped)
        self.assertIn("tests/unit/world/world_core_bounds_and_safety_test.gd", wc_mapped)
        self.assertIn("tests/integration/world/world_core_s2_parity_test.gd", wc_mapped)

        hud_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["assets/data/ui_hud.json"])
        self.assertIn("tests/unit/ui/ui_hud_readouts_test.gd", hud_mapped)
        self.assertTrue(any(p.startswith("tests/integration/ui/") for p in hud_mapped), hud_mapped)

        for data_file in (
            "assets/data/combat_effects.json",
            "assets/data/vfx_recipes.json",
            "assets/data/world_history.json",
            "assets/data/cast_ratings.json",
            "assets/data/talismans.json",
            "assets/data/crafting_talismans.json",
            "assets/data/great_projects.json",
            "assets/data/economy.json",
        ):
            dm = rtb.map_changed_files_to_tests(REPO_ROOT, [data_file])
            self.assertTrue(dm, f"{data_file} unexpectedly mapped to 0 suites")

        ah_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["src/ui/windows/auction_house.gd"])
        self.assertTrue(any(p.startswith("tests/unit/ui/") for p in ah_mapped), ah_mapped)
        self.assertIn("tests/integration/ui/ui_barter_and_auction_house_test.gd", ah_mapped)

        l10n_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["src/ui/l10n/l10n.gd"])
        self.assertTrue(any(p.startswith("tests/unit/l10n/") for p in l10n_mapped), l10n_mapped)
        self.assertTrue(any(p.startswith("tests/integration/l10n/") for p in l10n_mapped), l10n_mapped)

        # 3. Verify [WARN] fires for unmapped runtime/data changes, and stays silent for doc-only diffs.
        with tempfile.TemporaryDirectory(prefix="rtb_changed_warn_") as td:
            root = pathlib.Path(td)
            (root / "tests/unit/core").mkdir(parents=True)

            out_rt = io.StringIO()
            err_rt = io.StringIO()
            with (
                mock.patch.object(
                    rtb,
                    "get_git_changed_files",
                    return_value=["src/unmapped_domain/foo.gd", "assets/data/unmapped_mystery.json"],
                ),
                contextlib.redirect_stdout(out_rt),
                contextlib.redirect_stderr(err_rt),
            ):
                rc_rt = rtb.main(["--changed", "HEAD", "--dry-run"], root=root)
            self.assertEqual(rc_rt, 0)
            self.assertIn("[WARN] --changed: runtime/data changes mapped to 0 GdUnit4 suites", err_rt.getvalue())
            self.assertIn("src/unmapped_domain/foo.gd", err_rt.getvalue())

            out_doc = io.StringIO()
            err_doc = io.StringIO()
            with (
                mock.patch.object(
                    rtb,
                    "get_git_changed_files",
                    return_value=["README.md", "design/gdd/combat.md"],
                ),
                contextlib.redirect_stdout(out_doc),
                contextlib.redirect_stderr(err_doc),
            ):
                rc_doc = rtb.main(["--changed", "HEAD", "--dry-run"], root=root)
            self.assertEqual(rc_doc, 0)
            self.assertEqual(err_doc.getvalue(), "", f"Doc-only diff should not emit WARN: {err_doc.getvalue()}")

    def test_failed_only_write_read_and_clear_cycle(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_failonly_") as td:
            root = pathlib.Path(td)
            (root / "tests/unit/a").mkdir(parents=True)
            f1 = "tests/unit/a/one_test.gd"
            f2 = "tests/unit/a/two_test.gd"
            (root / f1).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            (root / f2).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            lf_path = root / rtb.LAST_FAILURES_REL_PATH

            u1 = rtb.TestUnit(f1, f1, None, 5.0, 1.5, True)
            u2 = rtb.TestUnit(f2, f2, None, 5.0, 1.5, True)
            fail_log = (
                f"Run Test Suite: res://{f1}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 10ms\n"
                f"Run Test Suite: res://{f2}\n"
                "Statistics: 1 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 10ms\n"
                "Overall Summary: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_fail = rtb.parse_gdunit_output(fail_log, rtb.Bucket(1, [u1, u2], 8.0), 100, False, 4.0, "b1.log")
            saved = rtb.update_last_failures(lf_path, root, [res_fail], overall_ok=False, is_full_run=True)
            self.assertEqual(saved, [f2])
            self.assertEqual(rtb.load_last_failures(lf_path, root), [f2])

            # Passing retry of f2 clears .last-failures.txt completely.
            pass_log = (
                f"Run Test Suite: res://{f2}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 10ms\n"
                "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_pass = rtb.parse_gdunit_output(pass_log, rtb.Bucket(1, [u2], 5.0), 0, False, 3.8, "b1.log")
            rem = rtb.update_last_failures(lf_path, root, [res_pass], overall_ok=True, is_full_run=True)
            self.assertEqual(rem, [])
            self.assertFalse(lf_path.exists())

    def test_failed_only_with_narrowing_selector_preserves_unrun_failures(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_failonly_narrow_") as td:
            root = pathlib.Path(td)
            (root / ".godot").mkdir()
            (root / "tests/unit/combat").mkdir(parents=True)
            (root / "tests/unit/ui").mkdir(parents=True)
            f_combat = "tests/unit/combat/strike_test.gd"
            f_ui = "tests/unit/ui/panel_test.gd"
            (root / f_combat).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            (root / f_ui).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            lf_path = root / rtb.LAST_FAILURES_REL_PATH

            executed: list[str] = []

            def _fake_run_bucket(bucket, _root, _godot, log_dir, _rep_base, _timeout):
                suite_lines = []
                for u in bucket.units:
                    executed.append(u.path)
                    suite_lines.append(f"Run Test Suite: res://{u.path}\n")
                    suite_lines.append(
                        "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 10ms\n"
                    )
                n = len(bucket.units)
                suite_lines.append(
                    f"Overall Summary: {n} test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
                )
                return rtb.parse_gdunit_output(
                    "".join(suite_lines),
                    bucket,
                    returncode=0,
                    timed_out=False,
                    wall_secs=1.0,
                    log_path=str(log_dir / f"bucket_{bucket.index:02d}.log"),
                )

            rtb.save_last_failures(lf_path, [f_combat, f_ui])

            with mock.patch.object(rtb, "run_bucket", side_effect=_fake_run_bucket):
                # 1. Passing 1 of 2 failing suites via --failed-only --domain combat removes ONLY f_combat.
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    rc1 = rtb.main(["--failed-only", "--domain", "combat", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc1, 0, buf.getvalue())
                self.assertEqual(executed, [f_combat])
                self.assertTrue(lf_path.is_file(), "un-run failing suite should keep .last-failures.txt")
                self.assertEqual(rtb.load_last_failures(lf_path, root), [f_ui])

                # 2. Passing the last remaining suite via --failed-only --domain ui removes .last-failures.txt.
                executed.clear()
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    rc2 = rtb.main(["--failed-only", "--domain", "ui", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc2, 0, buf.getvalue())
                self.assertEqual(executed, [f_ui])
                self.assertFalse(lf_path.exists(), "passing the final remaining failure must unlink .last-failures.txt")

                # 3. Also verify positional path narrowing + un-narrowed --failed-only completion.
                rtb.save_last_failures(lf_path, [f_combat, f_ui])
                executed.clear()
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    rc3 = rtb.main(["--failed-only", f_combat, "--godot", "fake-godot"], root=root)
                self.assertEqual(rc3, 0, buf.getvalue())
                self.assertEqual(executed, [f_combat])
                self.assertEqual(rtb.load_last_failures(lf_path, root), [f_ui])

                executed.clear()
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    rc4 = rtb.main(["--failed-only", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc4, 0, buf.getvalue())
                self.assertEqual(executed, [f_ui])
                self.assertFalse(lf_path.exists())

    def test_sigint_waits_for_worker_threads_before_temp_dir_cleanup(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_sigint_") as td:
            root = pathlib.Path(td)
            (root / ".godot").mkdir()
            (root / "tests/unit/combat").mkdir(parents=True)
            f_suite = "tests/unit/combat/slow_test.gd"
            (root / f_suite).write_text("extends GdUnitTestSuite\n", encoding="utf-8")

            worker_opened_log = threading.Event()
            proc_killed = threading.Event()
            worker_closed_log = threading.Event()
            captured_log_dir: list[pathlib.Path] = []

            def _fake_run_bucket(bucket, _root, _godot, log_dir, _rep_base, _timeout):
                captured_log_dir.append(log_dir)
                log_path = log_dir / f"bucket_{bucket.index:02d}.log"
                with log_path.open("wb") as log_fh:
                    log_fh.write(b"running...\n")
                    log_fh.flush()
                    worker_opened_log.set()
                    proc_killed.wait(timeout=5.0)
                    # Hold the handle briefly after kill_active_procs() to catch any wait=False rmtree race.
                    time.sleep(0.05)
                worker_closed_log.set()
                return rtb.BucketResult(
                    bucket=bucket,
                    passed=False,
                    returncode=-9,
                    timed_out=False,
                    wall_secs=0.1,
                    cases=0,
                    errors=0,
                    failures=0,
                    flaky=0,
                    skipped=0,
                    orphans=0,
                    has_summary=False,
                    no_tests_found=False,
                    suite_results={},
                    failure_lines=[],
                    log_path=str(log_path),
                )

            def _fake_kill_active_procs() -> int:
                proc_killed.set()
                return 1

            def _fake_as_completed(_futures):
                self.assertTrue(worker_opened_log.wait(timeout=5.0), "worker never opened log file")
                raise KeyboardInterrupt()

            buf_out = io.StringIO()
            buf_err = io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_fake_run_bucket),
                mock.patch.object(rtb, "kill_active_procs", side_effect=_fake_kill_active_procs),
                mock.patch.object(rtb.concurrent.futures, "as_completed", side_effect=_fake_as_completed),
                contextlib.redirect_stdout(buf_out),
                contextlib.redirect_stderr(buf_err),
            ):
                rc = rtb.main([f_suite, "--godot", "fake-godot"], root=root)

            self.assertEqual(rc, 130)
            self.assertTrue(worker_closed_log.is_set(), "pool.shutdown(wait=True) must wait for worker to close log_fh")
            self.assertEqual(len(captured_log_dir), 1)
            self.assertFalse(captured_log_dir[0].exists(), f"temp log_dir leaked after SIGINT: {captured_log_dir[0]}")

    def test_report_dir_path_construction_and_active_proc_cleanup(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_repdir_") as td:
            root = pathlib.Path(td)
            log_dir, rep_arg, cleanup_dir, retain = rtb.resolve_report_paths(root, "reports/ci", "run123")
            self.assertEqual(log_dir, root / "reports/ci/logs")
            self.assertTrue(log_dir.is_dir())
            self.assertEqual(rep_arg, "reports/ci")
            self.assertIsNone(cleanup_dir)
            self.assertTrue(retain)

            unit = rtb.TestUnit("tests/unit/a/x_test.gd", "tests/unit/a/x_test.gd", None, 4.0, 0.5, True)
            cmd = rtb.build_godot_command("godot", rtb.Bucket(3, [unit], 4.0), f"{rep_arg}/b03")
            rd_idx = cmd.index("-rd")
            self.assertEqual(cmd[rd_idx + 1], "reports/ci/b03")

        # Active child process tracking + SIGINT cleanup
        fake_alive = _FakeProc(alive=True)
        fake_done = _FakeProc(alive=False)
        rtb._register_proc(fake_alive)  # type: ignore[arg-type]
        rtb._register_proc(fake_done)  # type: ignore[arg-type]
        killed = rtb.kill_active_procs()
        self.assertEqual(killed, 1)
        self.assertTrue(fake_alive.killed and fake_alive.waited)
        self.assertFalse(fake_done.killed)
        self.assertEqual(len(rtb._ACTIVE_PROCS), 0)


if __name__ == "__main__":
    unittest.main()
