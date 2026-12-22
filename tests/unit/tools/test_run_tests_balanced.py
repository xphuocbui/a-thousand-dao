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
tc = rtb._load_qa_module("test_cache")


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

    def test_clamp_jobs_live_default_allow_high_jobs_and_jobs_ge_24_scheduler(self) -> None:
        # 1. clamp_jobs must read live MAX_JOBS instead of freezing the default at def time.
        with mock.patch.object(rtb, "MAX_JOBS", 12):
            self.assertEqual(rtb.clamp_jobs(16), 12)
            self.assertEqual(rtb.clamp_jobs(10), 10)
        self.assertEqual(rtb.clamp_jobs(16), 8)
        self.assertEqual(rtb.clamp_jobs(16, max_jobs=20), 16)
        self.assertEqual(rtb.clamp_jobs(0, max_jobs=20), 1)

        # 2. jobs >= 24 with short pinned shard buckets must fall through to multi-wave Regime 2
        #    instead of trapping heavy remaining work in (jobs - len(pinned)) buckets.
        shards = [
            rtb.TestUnit(f"tests/parity/s_test.gd@{i}/4", "tests/parity/s_test.gd", f"{i}/4", 12.0, 8.5, True)
            for i in range(4)
        ]
        heavy = [
            rtb.TestUnit(f"tests/integration/h/h{i:02d}_test.gd", f"tests/integration/h/h{i:02d}_test.gd", None, 48.0, 44.5, True)
            for i in range(40)
        ]
        medium = [
            rtb.TestUnit(f"tests/unit/m/m{i:03d}_test.gd", f"tests/unit/m/m{i:03d}_test.gd", None, 10.0, 6.5, True)
            for i in range(200)
        ]
        units = shards + heavy + medium
        buckets_24 = rtb.plan_buckets(units, jobs=24, boot_secs=3.5, max_jobs=24)
        ms_24, _ = rtb.simulate_makespan(buckets_24, 24)
        # Trapped Regime 1 forces 240 remaining units into 20 buckets (~158s+ makespan).
        self.assertGreater(len(buckets_24), 24, f"expected Regime 2 multi-wave buckets at jobs=24, got {len(buckets_24)}")
        self.assertLess(ms_24, 150.0, f"expected balanced makespan < 150s at jobs=24, got {ms_24:.1f}s")

        # 3. CLI default still clamps --jobs 12 to 8; --allow-high-jobs permits --jobs 12.
        with tempfile.TemporaryDirectory(prefix="rtb_highjobs_") as td:
            root = pathlib.Path(td)
            (root / "tests/unit/h").mkdir(parents=True)
            for i in range(24):
                (root / f"tests/unit/h/t{i:02d}_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            times = {f"tests/unit/h/t{i:02d}_test.gd": 15.0 for i in range(24)}
            rtb.save_test_times_atomic(root / rtb.TIMES_REL_PATH, times)

            out_def, err_def = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out_def), contextlib.redirect_stderr(err_def):
                rc_def = rtb.main(["--tier", "unit", "--jobs", "12", "--dry-run"], root=root)
            self.assertEqual(rc_def, 0)
            self.assertIn("clamping --jobs 12 to maximum 8", err_def.getvalue())
            self.assertIn("jobs=8", out_def.getvalue())

            out_hi, err_hi = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out_hi), contextlib.redirect_stderr(err_hi):
                rc_hi = rtb.main(["--tier", "unit", "--jobs", "12", "--allow-high-jobs", "--dry-run"], root=root)
            self.assertEqual(rc_hi, 0)
            self.assertNotIn("clamping --jobs 12", err_hi.getvalue())
            self.assertIn("jobs=12", out_hi.getvalue())

    def test_fast_logic_manifest_and_tier_cli(self) -> None:
        manifest_path = REPO_ROOT / rtb.FAST_LOGIC_MANIFEST_REL_PATH
        self.assertTrue(manifest_path.is_file(), f"missing {manifest_path}")
        entries = rtb.load_manifest_files(REPO_ROOT, manifest_path)
        self.assertGreaterEqual(len(entries), 100)
        self.assertLessEqual(len(entries), 150)
        self.assertEqual(len(entries), len(set(entries)), "duplicate entries in fast_logic_manifest.txt")
        for rel in entries:
            self.assertTrue((REPO_ROOT / rel).is_file(), f"missing manifest file: {rel}")
            self.assertFalse(rel.startswith("tests/unit/ui/"), f"UI suite in fast-logic: {rel}")
            self.assertFalse(rel.startswith("tests/integration/"), f"integration suite in fast-logic: {rel}")

        # Verify CLI --tier fast-logic --dry-run and domain intersection
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = rtb.main(["--tier", "fast-logic", "--dry-run"], root=REPO_ROOT)
        self.assertEqual(rc, 0)
        self.assertIn(f"== Plan: {len(entries)} units ->", out.getvalue())

        out_dom = io.StringIO()
        with contextlib.redirect_stdout(out_dom):
            rc_dom = rtb.main(["--tier", "fast-logic", "--domain", "combat", "--dry-run"], root=REPO_ROOT)
        self.assertEqual(rc_dom, 0)
        expected_combat = sum(1 for e in entries if e.startswith("tests/unit/combat/"))
        self.assertIn(f"== Plan: {expected_combat} units ->", out_dom.getvalue())

        times = rtb.load_test_times(REPO_ROOT / rtb.TIMES_REL_PATH)
        if not times:
            self.skipTest("reports/test-times.tsv is gitignored and absent on clean checkouts")
        units = rtb.build_units(REPO_ROOT, entries, times)
        buckets = rtb.plan_buckets(units, jobs=8)
        ms, _ = rtb.simulate_makespan(buckets, 8)
        total_cpu = sum(b.est_secs for b in buckets)
        self.assertLessEqual(total_cpu, 150.0, f"fast-logic CPU budget exceeded: {total_cpu:.1f}s")
        self.assertLessEqual(ms, 22.0, f"fast-logic wall budget exceeded: {ms:.1f}s")

    def test_hybrid_changed_hub_cut_and_domain_mappings(self) -> None:
        # 1. Domain mappings for native/world_core, native/fight_core, assets/l10n, assets/data/l10n
        wc_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["native/world_core/src/world_sim_core.cpp"])
        self.assertTrue(any(p.startswith("tests/unit/world/") for p in wc_mapped))
        self.assertTrue(any(p.startswith("tests/integration/world/") for p in wc_mapped))
        self.assertTrue(any(p.startswith("tests/parity/") for p in wc_mapped))

        fc_mapped = rtb.map_changed_files_to_tests(REPO_ROOT, ["native/fight_core/src/fight_engine.hpp"])
        self.assertTrue(any(p.startswith("tests/unit/combat/") for p in fc_mapped))
        self.assertTrue(any(p.startswith("tests/parity/") for p in fc_mapped))
        self.assertTrue(any(p.startswith("tests/unit/ranking/") for p in fc_mapped))

        with tempfile.TemporaryDirectory(prefix="rtb_l10n_map_") as td_l:
            root_l = pathlib.Path(td_l)
            (root_l / "tests/unit/l10n").mkdir(parents=True)
            (root_l / "tests/integration/l10n").mkdir(parents=True)
            (root_l / "tests/unit/l10n/a_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            (root_l / "tests/integration/l10n/b_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            for p in ("assets/l10n/vi.po", "assets/data/l10n/vi/strings.json"):
                mapped = rtb.map_changed_files_to_tests(root_l, [p])
                self.assertEqual(
                    set(mapped),
                    {"tests/unit/l10n/a_test.gd", "tests/integration/l10n/b_test.gd"},
                    f"l10n mapping failed for {p}: {mapped}",
                )

        # 2. Synthetic gd_index graph verifying depth=1 + hub-cut depth=2 vs --changed-full
        with tempfile.TemporaryDirectory(prefix="rtb_hubcut_") as td:
            root = pathlib.Path(td)
            for d in ("src/gameplay/x", "src/core", "tests/unit/x", "tests/unit/other"):
                (root / d).mkdir(parents=True)
            (root / "src/gameplay/x/leaf.gd").write_text("class_name LeafMod\nextends RefCounted\n", encoding="utf-8")
            (root / "src/gameplay/x/mid.gd").write_text(
                "const L = preload(\"res://src/gameplay/x/leaf.gd\")\nextends RefCounted\n", encoding="utf-8"
            )
            (root / "src/gameplay/game_data.gd").write_text(
                "const L = preload(\"res://src/gameplay/x/leaf.gd\")\nextends RefCounted\n", encoding="utf-8"
            )
            (root / "src/gameplay/x/consumer_via_hub.gd").write_text(
                "const G = preload(\"res://src/gameplay/game_data.gd\")\nextends RefCounted\n", encoding="utf-8"
            )
            (root / "tests/unit/x/mid_test.gd").write_text(
                "const M = preload(\"res://src/gameplay/x/mid.gd\")\nextends GdUnitTestSuite\n", encoding="utf-8"
            )
            (root / "tests/unit/x/leaf_direct_test.gd").write_text(
                "const L = preload(\"res://src/gameplay/x/leaf.gd\")\nextends GdUnitTestSuite\n", encoding="utf-8"
            )
            (root / "tests/unit/other/via_hub_test.gd").write_text(
                "const C = preload(\"res://src/gameplay/x/consumer_via_hub.gd\")\nextends GdUnitTestSuite\n",
                encoding="utf-8",
            )
            (root / "tests/unit/other/game_data_test.gd").write_text(
                "const G = preload(\"res://src/gameplay/game_data.gd\")\nextends GdUnitTestSuite\n", encoding="utf-8"
            )
            (root / "tests/unit/other/direct_hub_test.gd").write_text(
                "const G = preload(\"res://src/gameplay/game_data.gd\")\nextends GdUnitTestSuite\n", encoding="utf-8"
            )

            info_cut: dict = {}
            mapped_cut = rtb.map_changed_files_to_tests(
                root, ["src/gameplay/x/leaf.gd"], changed_full=False, info=info_cut, use_gd_index_cache=False
            )
            self.assertIn("tests/unit/x/leaf_direct_test.gd", mapped_cut)
            self.assertIn("tests/unit/x/mid_test.gd", mapped_cut)
            self.assertNotIn("tests/unit/other/game_data_test.gd", mapped_cut)
            self.assertNotIn("tests/unit/other/via_hub_test.gd", mapped_cut)
            self.assertIn("src/gameplay/game_data.gd", info_cut["cut_hubs"])

            info_full: dict = {}
            mapped_full = rtb.map_changed_files_to_tests(
                root, ["src/gameplay/x/leaf.gd"], changed_full=True, info=info_full, use_gd_index_cache=False
            )
            self.assertIn("tests/unit/other/game_data_test.gd", mapped_full)
            self.assertIn("tests/unit/other/via_hub_test.gd", mapped_full)

            # Directly editing global hub game_data.gd selects stem-matched test + emits hub note.
            info_hub: dict = {}
            mapped_hub = rtb.map_changed_files_to_tests(
                root, ["src/gameplay/game_data.gd"], changed_full=False, info=info_hub, use_gd_index_cache=False
            )
            self.assertEqual(mapped_hub, ["tests/unit/other/game_data_test.gd"])
            self.assertTrue(info_hub["changed_hubs"])
            self.assertEqual(info_hub["changed_hubs"][0]["file"], "src/gameplay/game_data.gd")

            out_cli, err_cli = io.StringIO(), io.StringIO()
            with (
                mock.patch.object(rtb, "get_git_changed_files", return_value=["src/gameplay/game_data.gd"]),
                contextlib.redirect_stdout(out_cli),
                contextlib.redirect_stderr(err_cli),
            ):
                rc_cli = rtb.main(["--changed", "--dry-run"], root=root)
            self.assertEqual(rc_cli, 0)
            self.assertIn("[NOTE] --changed: hub file(s) changed: src/gameplay/game_data.gd", err_cli.getvalue())

            # Real repo auction_house.gd remains drastically narrower than naive 453/453.
            ah_info: dict = {}
            ah_mapped = rtb.map_changed_files_to_tests(
                REPO_ROOT, ["src/ui/windows/auction_house.gd"], info=ah_info
            )
            self.assertGreater(len(ah_mapped), 0)
            self.assertLess(len(ah_mapped), 100, f"expected hub-cut < 100 suites, got {len(ah_mapped)}")

    def test_pass_cache_invalidation_and_cli_opt_in(self) -> None:
        # 1. Pass eligibility rules
        self.assertTrue(
            tc.is_result_cacheable(cases=3, errors=0, failures=0, orphans=0, skipped=0, status="PASSED 10ms")
        )
        for bad_kwargs in (
            dict(cases=0, errors=0, failures=0, orphans=0, skipped=0, status="PASSED"),
            dict(cases=2, errors=1, failures=0, orphans=0, skipped=0, status="FAILED"),
            dict(cases=2, errors=0, failures=1, orphans=0, skipped=0, status="FAILED"),
            dict(cases=2, errors=0, failures=0, orphans=1, skipped=0, status="PASSED"),
            dict(cases=2, errors=0, failures=0, orphans=0, skipped=1, status="PASSED"),
            dict(cases=2, errors=0, failures=0, orphans=0, skipped=0, status="PASSED", timed_out=True),
            dict(cases=2, errors=0, failures=0, orphans=0, skipped=0, status="PASSED", has_summary=False),
        ):
            self.assertFalse(tc.is_result_cacheable(**bad_kwargs), f"expected uncacheable: {bad_kwargs}")

        with tempfile.TemporaryDirectory(prefix="rtb_cache_") as td:
            root = pathlib.Path(td)
            for d in ("src/core", "tests/unit/core", "assets/data", "bin/windows"):
                (root / d).mkdir(parents=True)
            helper_gd = root / "src/core/helper.gd"
            suite_gd = root / "tests/unit/core/sample_test.gd"
            used_json = root / "assets/data/used_cfg.json"
            unused_json = root / "assets/data/unused_cfg.json"
            native_dll = root / "bin/windows/fight_core.windows.template_debug.x86_64.dll"

            helper_gd.write_text('const CFG = "res://assets/data/used_cfg.json"\nextends RefCounted\n', encoding="utf-8")
            suite_gd.write_text(
                'const H = preload("res://src/core/helper.gd")\nextends GdUnitTestSuite\n', encoding="utf-8"
            )
            used_json.write_text('{"v": 1}\n', encoding="utf-8")
            unused_json.write_text('{"u": 1}\n', encoding="utf-8")
            native_dll.write_bytes(b"DLL_V1")

            unit = rtb.TestUnit("tests/unit/core/sample_test.gd", "tests/unit/core/sample_test.gd", None, 4.0, 0.5, True)

            def _make_cache(ver="4.7.1.stable", flags=None):
                return tc.TestPassCache(
                    root,
                    godot_version=ver,
                    runner_flags=flags or {"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            c0 = _make_cache()
            p0 = c0.partition_units([unit])
            self.assertEqual(len(p0.hits), 0)
            self.assertEqual(len(p0.misses), 1)
            ok_log = (
                "Run Test Suite: res://tests/unit/core/sample_test.gd\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 50ms\n"
                "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")
            self.assertEqual(c0.record_passes(p0.computed_hashes, [res_ok]), 1)
            self.assertTrue((root / tc.CACHE_REL_PATH).is_file())

            # Identical state -> HIT; schema v5 still hashes ALL assets/data/** so unrelated JSON change -> MISS.
            p_same = _make_cache().partition_units([unit])
            self.assertEqual(len(p_same.hits), 1)
            self.assertEqual(len(p_same.misses), 0)
            unused_json.write_text('{"u": 2}\n', encoding="utf-8")
            p_unused_miss = _make_cache().partition_units([unit])
            self.assertEqual(len(p_unused_miss.hits), 0)
            self.assertEqual(len(p_unused_miss.misses), 1)
            unused_json.write_text('{"u": 1}\n', encoding="utf-8")
            p_hit = _make_cache().partition_units([unit])
            self.assertEqual(len(p_hit.hits), 1)
            self.assertEqual(len(p_hit.misses), 0)

            # Invalidate on referenced .json change
            used_json.write_text('{"v": 2}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            used_json.write_text('{"v": 1}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Invalidate on forward-dep .gd change
            helper_gd.write_text(
                'const CFG = "res://assets/data/used_cfg.json"\nextends RefCounted\nvar x := 1\n', encoding="utf-8"
            )
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            helper_gd.write_text('const CFG = "res://assets/data/used_cfg.json"\nextends RefCounted\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Invalidate on suite .gd change
            suite_gd.write_text(
                'const H = preload("res://src/core/helper.gd")\nextends GdUnitTestSuite\n# edit\n', encoding="utf-8"
            )
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            suite_gd.write_text(
                'const H = preload("res://src/core/helper.gd")\nextends GdUnitTestSuite\n', encoding="utf-8"
            )
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Invalidate on .dll content change
            native_dll.write_bytes(b"DLL_V2")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            native_dll.write_bytes(b"DLL_V1")

            # Re-record and verify .dll mtime change invalidates even with identical bytes
            c_re = _make_cache()
            p_re = c_re.partition_units([unit])
            c_re.record_passes(p_re.computed_hashes, [res_ok])
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)
            st = native_dll.stat()
            import os
            os.utime(native_dll, ns=(st.st_atime_ns, st.st_mtime_ns + 5_000_000_000))
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)

            # Invalidate on Godot version and runner flags change
            c_dll = _make_cache()
            p_dll = c_dll.partition_units([unit])
            c_dll.record_passes(p_dll.computed_hashes, [res_ok])
            self.assertEqual(len(_make_cache(ver="4.8.0.stable").partition_units([unit]).misses), 1)
            self.assertEqual(
                len(_make_cache(flags={"no_shards": False, "no_debug_flag": True}).partition_units([unit]).misses), 1
            )

            # CLI opt-in behavior: cache defaults OFF; --cache skips hits without calling run_bucket.
            (root / tc.CACHE_REL_PATH).unlink()
            (root / ".godot").mkdir()
            calls: list[list[str]] = []

            def _fake_run(bucket, _root, _godot, log_dir, _rep_base, _timeout, include_debug_flag=True):
                calls.append([u.path for u in bucket.units])
                return rtb.parse_gdunit_output(
                    ok_log, bucket, 0, False, 1.0, str(log_dir / f"bucket_{bucket.index:02d}.log")
                )

            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_fake_run),
                mock.patch.object(tc, "probe_godot_version", return_value="4.7.1.stable"),
            ):
                # Run 1 with --cache -> miss -> executes and caches
                out1 = io.StringIO()
                with contextlib.redirect_stdout(out1):
                    rc1 = rtb.main([unit.path, "--cache", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc1, 0)
                self.assertIn("Cache: 0 hits skipped, 1 misses run", out1.getvalue())
                self.assertEqual(len(calls), 1)

                # Run 2 with --cache -> hit -> skips run_bucket completely
                calls.clear()
                out2 = io.StringIO()
                with contextlib.redirect_stdout(out2):
                    rc2 = rtb.main([unit.path, "--cache", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc2, 0)
                self.assertIn("Cache: 1 hits skipped, 0 misses run", out2.getvalue())
                self.assertEqual(len(calls), 0)

                # Run 3 WITHOUT --cache -> executes despite warm cache
                out3 = io.StringIO()
                with contextlib.redirect_stdout(out3):
                    rc3 = rtb.main([unit.path, "--godot", "fake-godot"], root=root)
                self.assertEqual(rc3, 0)
                self.assertEqual(len(calls), 1)

    def test_no_debug_flag_command_and_auto_debug_retry(self) -> None:
        unit_a = rtb.TestUnit("tests/unit/a/a_test.gd", "tests/unit/a/a_test.gd", None, 4.0, 0.5, True)
        cmd_dbg = rtb.build_godot_command("godot", rtb.Bucket(1, [unit_a], 4.0), "rep/b01", include_debug_flag=True)
        cmd_nodbg = rtb.build_godot_command("godot", rtb.Bucket(1, [unit_a], 4.0), "rep/b01", include_debug_flag=False)
        self.assertIn("-d", cmd_dbg)
        self.assertIn("--remote-debug", cmd_dbg)
        self.assertNotIn("-d", cmd_nodbg)
        self.assertNotIn("--remote-debug", cmd_nodbg)

        with tempfile.TemporaryDirectory(prefix="rtb_nodbg_") as td:
            root = pathlib.Path(td)
            (root / ".godot").mkdir()
            (root / "tests/unit/a").mkdir(parents=True)
            f_ok = "tests/unit/a/pass_test.gd"
            f_bad = "tests/unit/a/orphan_test.gd"
            (root / f_ok).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            (root / f_bad).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            rtb.save_test_times_atomic(root / rtb.TIMES_REL_PATH, {f_ok: 4.0, f_bad: 4.0})

            recorded_calls: list[tuple[list[str], bool]] = []

            def _make_mixed_runner(retry_passes: bool):
                def _runner(bucket, _root, _godot, log_dir, _rep_base, _timeout, include_debug_flag=True):
                    paths = [u.path for u in bucket.units]
                    recorded_calls.append((paths, include_debug_flag))
                    if not include_debug_flag:
                        log = (
                            f"Run Test Suite: res://{f_ok}\n"
                            "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 10ms\n"
                            f"Run Test Suite: res://{f_bad}\n"
                            "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans | PASSED 10ms\n"
                            "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans |\n"
                        )
                        return rtb.parse_gdunit_output(
                            log, bucket, 0, False, 1.0, str(log_dir / f"b{bucket.index:02d}.log")
                        )
                    if retry_passes:
                        log = (
                            f"Run Test Suite: res://{f_bad}\n"
                            "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 10ms\n"
                            "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
                        )
                        return rtb.parse_gdunit_output(
                            log, bucket, 0, False, 1.0, str(log_dir / f"b{bucket.index:02d}.log")
                        )
                    log = (
                        f"Run Test Suite: res://{f_bad}\n"
                        "WARNING:\n Detected 2 orphan nodes!\n"
                        "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans | PASSED 10ms\n"
                        "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans |\n"
                    )
                    return rtb.parse_gdunit_output(
                        log, bucket, 101, False, 1.0, str(log_dir / f"b{bucket.index:02d}.log")
                    )

                return _runner

            # Case 1: orphan suite fails both pass 1 (no -d) and retry (with -d); ONLY f_bad is retried.
            out1, err1 = io.StringIO(), io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_make_mixed_runner(retry_passes=False)),
                contextlib.redirect_stdout(out1),
                contextlib.redirect_stderr(err1),
            ):
                rc1 = rtb.main([f_ok, f_bad, "--no-debug-flag", "--godot", "fake-godot"], root=root)
            self.assertEqual(rc1, 1)
            self.assertEqual(len(recorded_calls), 2, recorded_calls)
            self.assertFalse(recorded_calls[0][1])
            self.assertEqual(recorded_calls[1], ([f_bad], True))
            self.assertEqual(rtb.load_last_failures(root / rtb.LAST_FAILURES_REL_PATH, root), [f_bad])

            # Case 2: fails without -d, passes on -d retry -> exits EXIT_FLAKY_RETRY (non-zero),
            # emits FLAKY warning, retains f_ok case count, and does NOT cache retried f_bad.
            recorded_calls.clear()
            out2, err2 = io.StringIO(), io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_make_mixed_runner(retry_passes=True)),
                mock.patch.object(tc, "probe_godot_version", return_value="4.7.1.stable"),
                contextlib.redirect_stdout(out2),
                contextlib.redirect_stderr(err2),
            ):
                rc2 = rtb.main([f_ok, f_bad, "--no-debug-flag", "--cache", "--godot", "fake-godot"], root=root)
            self.assertNotEqual(rc2, 0)
            self.assertEqual(rc2, rtb.EXIT_FLAKY_RETRY)
            self.assertEqual(recorded_calls[1], ([f_bad], True))
            self.assertIn("[FLAKY]", err2.getvalue())
            self.assertIn("failed without -d but passed on debug retry", err2.getvalue())
            self.assertIn("2 cases across 2 units", out2.getvalue())
            cache_entries = tc.load_cache(root / tc.CACHE_REL_PATH)
            self.assertIn(f_ok, cache_entries)
            self.assertNotIn(f_bad, cache_entries)

    def test_pass_cache_workspace_digest_and_zero_miss_clears_last_failures(self) -> None:
        self.assertEqual(tc.CACHE_SCHEMA_VERSION, 6)
        with tempfile.TemporaryDirectory(prefix="rtb_cache_ws_") as td:
            root = pathlib.Path(td)
            for d in (
                ".godot",
                "tests/unit/core",
                "tests/parity/fixtures",
                "assets/data/l10n/en",
                "assets/map",
                "assets/l10n/ui",
                "bin",
                "addons/gdUnit4/bin",
            ):
                (root / d).mkdir(parents=True)

            suite_rel = "tests/unit/core/simple_test.gd"
            suite_gd = root / suite_rel
            suite_gd.write_text("extends GdUnitTestSuite\n", encoding="utf-8")

            dao_map = root / "assets/data/dao_do_map.json"
            l10n_json = root / "assets/data/l10n/en/ui.json"
            data_bin = root / "assets/data/table.bin"
            map_bin = root / "assets/map/continent.bin"
            en_po = root / "assets/l10n/ui/en.po"
            en_mo = root / "assets/l10n/ui/en.mo"
            proj_godot = root / "project.godot"
            gdext = root / "bin/world_core.gdextension"
            gdunit_file = root / "addons/gdUnit4/bin/GdUnitCmdTool.gd"
            fixture_json = root / "tests/parity/fixtures/sample.json"
            fixture_txt = root / "tests/parity/fixtures/notes.txt"

            dao_map.write_text('{"nodes": 1}\n', encoding="utf-8")
            l10n_json.write_text('{"hello": "hi"}\n', encoding="utf-8")
            data_bin.write_bytes(b"\x01\x02")
            map_bin.write_bytes(b"\x10\x20")
            en_po.write_text('msgid "hi"\nmsgstr "hi"\n', encoding="utf-8")
            en_mo.write_bytes(b"MO1")
            proj_godot.write_text("[application]\nconfig/name=\"test\"\n", encoding="utf-8")
            gdext.write_text("[configuration]\n", encoding="utf-8")
            gdunit_file.write_text("extends SceneTree\n", encoding="utf-8")
            fixture_json.write_text('{"case": 1}\n', encoding="utf-8")
            fixture_txt.write_text("v1\n", encoding="utf-8")

            unit = rtb.TestUnit(suite_rel, suite_rel, None, 4.0, 0.5, True)
            ok_log = (
                f"Run Test Suite: res://{suite_rel}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 20ms\n"
                "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")

            # Schema v1-v5 cache files must be rejected cleanly on load.
            import json
            cache_path = root / tc.CACHE_REL_PATH
            cache_path.parent.mkdir(parents=True, exist_ok=True)
            for old_ver in (1, 2, 3, 4, 5):
                cache_path.write_text(
                    json.dumps({"schema_version": old_ver, "entries": {suite_rel: {"hash": "old"}}}),
                    encoding="utf-8",
                )
                self.assertEqual(tc.load_cache(cache_path), {})

            def _partition(env=None):
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                    env={} if env is None else env,
                ).partition_units([unit])

            c0 = tc.TestPassCache(
                root,
                godot_version="4.7.1.stable",
                runner_flags={"no_shards": False, "no_debug_flag": False},
                use_gd_index_cache=False,
                env={},
            )
            p0 = c0.partition_units([unit])
            self.assertEqual(c0.record_passes(p0.computed_hashes, [res_ok]), 1)
            self.assertEqual(len(_partition().hits), 1)

            # Mutating each unreferenced workspace input must invalidate (MISS), restoring must HIT.
            text_mutations = [
                ("unreferenced assets/data/dao_do_map.json", dao_map, '{"nodes": 1}\n', '{"nodes": 2}\n'),
                ("nested assets/data/l10n/en/ui.json", l10n_json, '{"hello": "hi"}\n', '{"hello": "yo"}\n'),
                ("assets/l10n/ui/en.po", en_po, 'msgid "hi"\nmsgstr "hi"\n', 'msgid "hi"\nmsgstr "hey"\n'),
                ("project.godot", proj_godot, '[application]\nconfig/name="test"\n', '[application]\nconfig/name="test2"\n'),
                ("bin/world_core.gdextension", gdext, "[configuration]\n", "[configuration]\nreloadable=true\n"),
                ("addons/gdUnit4/bin/GdUnitCmdTool.gd", gdunit_file, "extends SceneTree\n", "extends SceneTree\n# mod\n"),
                ("tests fixture json", fixture_json, '{"case": 1}\n', '{"case": 2}\n'),
                ("tests fixture txt", fixture_txt, "v1\n", "v2\n"),
            ]
            for label, path, orig, mutated in text_mutations:
                path.write_text(mutated, encoding="utf-8")
                self.assertEqual(len(_partition().misses), 1, f"expected cache MISS for {label}")
                path.write_text(orig, encoding="utf-8")
                self.assertEqual(len(_partition().hits), 1, f"expected cache HIT after restoring {label}")

            bin_mutations = [
                ("assets/data/table.bin", data_bin, b"\x01\x02", b"\x01\x03"),
                ("assets/map/continent.bin", map_bin, b"\x10\x20", b"\x10\x21"),
                ("assets/l10n/ui/en.mo", en_mo, b"MO1", b"MO2"),
            ]
            for label, path, orig, mutated in bin_mutations:
                path.write_bytes(mutated)
                self.assertEqual(len(_partition().misses), 1, f"expected cache MISS for {label}")
                path.write_bytes(orig)
                self.assertEqual(len(_partition().hits), 1, f"expected cache HIT after restoring {label}")

            # Changing relevant env vars (including WORLD_SIM_FORCE_GDSCRIPT) must invalidate.
            for env_key in (
                "WORLD_SIM_FORCE_GDSCRIPT",
                "TTD_DEBUG_FLAG",
                "FIGHT_FORCE_REF",
                "WORLD_CORE_TRACE",
                "GDUNIT_OPT",
            ):
                self.assertEqual(len(_partition(env={env_key: "1"}).misses), 1, f"expected MISS for env {env_key}")
            self.assertEqual(len(_partition(env={"UNRELATED_ENV": "1"}).hits), 1)

            # Also verify via CLI with patched os.environ + 0-miss clearing stale .last-failures.txt.
            lf_path = root / rtb.LAST_FAILURES_REL_PATH
            rtb.save_last_failures(lf_path, [suite_rel])
            self.assertTrue(lf_path.is_file())
            with (
                mock.patch.dict(rtb.os.environ, {"WORLD_SIM_FORCE_GDSCRIPT": "0"}, clear=False),
                mock.patch.object(tc, "probe_godot_version", return_value="4.7.1.stable"),
            ):
                # Re-warm with WORLD_SIM_FORCE_GDSCRIPT=0 via CLI.
                def _fake_run(bucket, _root, _godot, log_dir, _rep_base, _timeout, include_debug_flag=True):
                    return rtb.parse_gdunit_output(
                        ok_log, bucket, 0, False, 1.0, str(log_dir / f"b{bucket.index:02d}.log")
                    )

                with mock.patch.object(rtb, "run_bucket", side_effect=_fake_run):
                    out_warm = io.StringIO()
                    with contextlib.redirect_stdout(out_warm):
                        rc_warm = rtb.main(["--all", "--cache", "--godot", "fake-godot"], root=root)
                    self.assertEqual(rc_warm, 0)
                    self.assertIn("Cache: 0 hits skipped, 1 misses run", out_warm.getvalue())

                # Dry-run 0-miss must NOT touch .last-failures.txt.
                rtb.save_last_failures(lf_path, [suite_rel])
                out_dry = io.StringIO()
                with contextlib.redirect_stdout(out_dry):
                    rc_dry = rtb.main(["--all", "--cache", "--dry-run", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc_dry, 0)
                self.assertIn("Cache: 1 hits skipped, 0 misses run", out_dry.getvalue())
                self.assertTrue(lf_path.is_file(), "--dry-run 0-miss must not delete .last-failures.txt")

                # Normal 0-miss --all --cache MUST clear stale .last-failures.txt.
                out_hit = io.StringIO()
                with contextlib.redirect_stdout(out_hit):
                    rc_hit = rtb.main(["--all", "--cache", "--godot", "fake-godot"], root=root)
                self.assertEqual(rc_hit, 0)
                self.assertIn("Cache: 1 hits skipped, 0 misses run", out_hit.getvalue())
                self.assertFalse(lf_path.exists(), "0-miss --cache must clear stale reports/.last-failures.txt")

                # Flipping WORLD_SIM_FORCE_GDSCRIPT via os.environ causes a cache MISS.
                with mock.patch.dict(rtb.os.environ, {"WORLD_SIM_FORCE_GDSCRIPT": "1"}, clear=False):
                    out_env = io.StringIO()
                    with contextlib.redirect_stdout(out_env):
                        rc_env = rtb.main(["--all", "--cache", "--dry-run", "--godot", "fake-godot"], root=root)
                    self.assertEqual(rc_env, 0)
                    self.assertIn("Cache: 0 hits skipped, 1 misses run", out_env.getvalue())

    def test_no_debug_flag_retries_crash_unrun_and_retains_passing_siblings(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_crash_retry_") as td:
            root = pathlib.Path(td)
            (root / ".godot").mkdir()
            (root / "tests/unit/a").mkdir(parents=True)
            f_p = "tests/unit/a/p_pass_test.gd"
            f_a = "tests/unit/a/a_fail_test.gd"
            f_b = "tests/unit/a/b_crash_test.gd"
            f_c = "tests/unit/a/c_unrun_test.gd"
            for rel in (f_p, f_a, f_b, f_c):
                (root / rel).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            rtb.save_test_times_atomic(root / rtb.TIMES_REL_PATH, {f_p: 4.0, f_a: 4.0, f_b: 4.0, f_c: 4.0})

            u_p = rtb.TestUnit(f_p, f_p, None, 4.0, 0.5, True)
            u_a = rtb.TestUnit(f_a, f_a, None, 4.0, 0.5, True)
            u_b = rtb.TestUnit(f_b, f_b, None, 4.0, 0.5, True)
            u_c = rtb.TestUnit(f_c, f_c, None, 4.0, 0.5, True)
            crash_log = (
                f"Run Test Suite: res://{f_p}\n"
                "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 400ms\n"
                f"Run Test Suite: res://{f_a}\n"
                "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 100ms\n"
                f"Run Test Suite: res://{f_b}\n"
                "ERROR: crash!\n"
            )
            b_pass1 = rtb.Bucket(1, [u_p, u_a, u_b, u_c], 6.0)
            r_pass1 = rtb.parse_gdunit_output(crash_log, b_pass1, 139, False, 5.0, "b1.log")
            self.assertFalse(r_pass1.passed)
            self.assertEqual([u.path for u in rtb.extract_failing_units([r_pass1])], [f_a, f_b, f_c])
            self.assertEqual(rtb.extract_failing_suite_paths([r_pass1]), [f_a, f_b, f_c])

            # Shutdown-crash edge case: every suite printed PASSED yet process exited 139 -> retry ALL units.
            shutdown_log = (
                f"Run Test Suite: res://{f_p}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 50ms\n"
                f"Run Test Suite: res://{f_a}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 50ms\n"
                "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            r_shutdown = rtb.parse_gdunit_output(shutdown_log, rtb.Bucket(1, [u_p, u_a], 5.0), 139, False, 4.0, "s.log")
            self.assertEqual([u.path for u in rtb.extract_failing_units([r_shutdown])], [f_p, f_a])
            self.assertEqual(rtb.extract_failing_suite_paths([r_shutdown]), [f_p, f_a])
            self.assertEqual(
                rtb.merge_retry_results([r_shutdown], [], {u_p.key, u_a.key}),
                [],
            )

            # End-to-end CLI: [P(pass), A(fail), B(crash), C(unrun)] with B failing on retry.
            recorded: list[tuple[list[str], bool]] = []

            def _make_runner(b_passes_retry: bool):
                def _runner(bucket, _root, _godot, log_dir, _rep_base, _timeout, include_debug_flag=True):
                    paths = [u.path for u in bucket.units]
                    recorded.append((paths, include_debug_flag))
                    if not include_debug_flag:
                        return rtb.parse_gdunit_output(
                            crash_log, bucket, 139, False, 5.0, str(log_dir / f"b{bucket.index:02d}.log")
                        )
                    p = paths[0]
                    if p == f_b and not b_passes_retry:
                        log = (
                            f"Run Test Suite: res://{p}\n"
                            "Statistics: 1 test cases | 1 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 200ms\n"
                            "Overall Summary: 1 test cases | 1 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
                        )
                        return rtb.parse_gdunit_output(
                            log, bucket, 100, False, 3.7, str(log_dir / f"b{bucket.index:02d}.log")
                        )
                    log = (
                        f"Run Test Suite: res://{p}\n"
                        "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 250ms\n"
                        "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
                    )
                    return rtb.parse_gdunit_output(
                        log, bucket, 0, False, 3.75, str(log_dir / f"b{bucket.index:02d}.log")
                    )

                return _runner

            out1, err1 = io.StringIO(), io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_make_runner(b_passes_retry=False)),
                mock.patch.object(tc, "probe_godot_version", return_value="4.7.1.stable"),
                contextlib.redirect_stdout(out1),
                contextlib.redirect_stderr(err1),
            ):
                rc1 = rtb.main(
                    [f_p, f_a, f_b, f_c, "--no-debug-flag", "--record-times", "--cache", "--godot", "fake-godot"],
                    root=root,
                )
            self.assertEqual(rc1, 1)
            self.assertFalse(recorded[0][1])
            retried_paths = sorted(p[0] for p, dbg in recorded[1:] if dbg)
            self.assertEqual(retried_paths, sorted([f_a, f_b, f_c]))
            # Total cases: P(3 retained) + A(2) + B(1) + C(2) = 8 cases across 4 units.
            self.assertIn("8 cases across 4 units in 4 buckets", out1.getvalue())
            self.assertEqual(rtb.load_last_failures(root / rtb.LAST_FAILURES_REL_PATH, root), [f_b])
            times_after = rtb.load_test_times(root / rtb.TIMES_REL_PATH)
            self.assertAlmostEqual(times_after[f_p], 3.9, places=2)  # boot 3.5 + 0.4s elapsed
            self.assertAlmostEqual(times_after[f_a], 3.75, places=2)
            self.assertAlmostEqual(times_after[f_c], 3.75, places=2)
            self.assertAlmostEqual(times_after[f_b], 4.0, places=2)  # failed B keeps old time
            cache_entries = tc.load_cache(root / tc.CACHE_REL_PATH)
            # Pass 1 exited 139 (crash), so clean sibling f_p must NOT be cached from a crashed process.
            for rel in (f_p, f_a, f_b, f_c):
                self.assertNotIn(rel, cache_entries)

            # When A, B, and C all pass on retry -> EXIT_FLAKY_RETRY (3) with [FLAKY] warnings.
            recorded.clear()
            out2, err2 = io.StringIO(), io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_make_runner(b_passes_retry=True)),
                contextlib.redirect_stdout(out2),
                contextlib.redirect_stderr(err2),
            ):
                rc2 = rtb.main([f_p, f_a, f_b, f_c, "--no-debug-flag", "--godot", "fake-godot"], root=root)
            self.assertEqual(rc2, rtb.EXIT_FLAKY_RETRY)
            self.assertEqual(sorted(p[0] for p, dbg in recorded[1:] if dbg), sorted([f_a, f_b, f_c]))
            self.assertIn("9 cases across 4 units in 4 buckets", out2.getvalue())  # P(3)+A(2)+B(2)+C(2)
            self.assertEqual(err2.getvalue().count("[FLAKY]"), 3)
            self.assertIn("3 flaky", out2.getvalue())

    def test_pass_cache_rejects_post_summary_crash_and_shutdown_crash(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_cache_crash_") as td:
            root = pathlib.Path(td)
            (root / ".godot").mkdir()
            (root / "tests/unit/a").mkdir(parents=True)
            f_one = "tests/unit/a/single_test.gd"
            f_two = "tests/unit/a/second_test.gd"
            for rel in (f_one, f_two):
                (root / rel).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
            rtb.save_test_times_atomic(root / rtb.TIMES_REL_PATH, {f_one: 4.0, f_two: 4.0})

            u1 = rtb.TestUnit(f_one, f_one, None, 4.0, 0.5, True)
            u2 = rtb.TestUnit(f_two, f_two, None, 4.0, 0.5, True)

            single_ok_log = (
                f"Run Test Suite: res://{f_one}\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 40ms\n"
                "Overall Summary: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            multi_ok_log = (
                f"Run Test Suite: res://{f_one}\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 40ms\n"
                f"Run Test Suite: res://{f_two}\n"
                "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 50ms\n"
                "Overall Summary: 5 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )

            def _make_cache():
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            # 1. Single-unit post-summary crash (139) or leak exit (101) must NEVER be cached.
            for rc in (139, 101):
                cache_s = _make_cache()
                part_s = cache_s.partition_units([u1])
                res_s = rtb.parse_gdunit_output(
                    single_ok_log, rtb.Bucket(1, [u1], 4.0), rc, False, 4.0, f"s_{rc}.log"
                )
                self.assertFalse(res_s.passed)
                self.assertEqual(cache_s.record_passes(part_s.computed_hashes, [res_s]), 0)
                self.assertEqual(tc.load_cache(root / tc.CACHE_REL_PATH), {})

            # Even if a BucketResult had passed=True with returncode != 0, still reject caching.
            cache_f = _make_cache()
            part_f = cache_f.partition_units([u1])
            res_forced = rtb.parse_gdunit_output(
                single_ok_log, rtb.Bucket(1, [u1], 4.0), 0, False, 4.0, "forced.log"
            )
            res_forced.returncode = 139
            self.assertEqual(cache_f.record_passes(part_f.computed_hashes, [res_forced]), 0)
            self.assertEqual(tc.load_cache(root / tc.CACHE_REL_PATH), {})

            # 2. Multi-unit shutdown crash (all suites PASSED, returncode=139) caches 0 suites
            #    both directly and via CLI without --no-debug-flag.
            cache_m = _make_cache()
            part_m = cache_m.partition_units([u1, u2])
            res_m = rtb.parse_gdunit_output(
                multi_ok_log, rtb.Bucket(1, [u1, u2], 5.0), 139, False, 4.2, "m_139.log"
            )
            self.assertFalse(res_m.passed)
            self.assertEqual(cache_m.record_passes(part_m.computed_hashes, [res_m]), 0)
            self.assertEqual(tc.load_cache(root / tc.CACHE_REL_PATH), {})

            # Multi-unit mixed [P(pass), A(fail)] bucket with crash exit codes (139, -11, 3221225477)
            # must cache 0 suites, whereas normal GdUnit4 failure exit code 100 caches clean sibling P.
            mixed_fail_log = (
                f"Run Test Suite: res://{f_one}\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 40ms\n"
                f"Run Test Suite: res://{f_two}\n"
                "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 20ms\n"
                "Overall Summary: 4 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            multi_partial_log = (
                f"Run Test Suite: res://{f_one}\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 40ms\n"
                f"Run Test Suite: res://{f_two}\n"
                "ERROR: segfault!\n"
            )
            for crash_rc in (139, -11, 3221225477):
                res_mixed_crash = rtb.parse_gdunit_output(
                    mixed_fail_log, rtb.Bucket(1, [u1, u2], 5.0), crash_rc, False, 4.2, f"m_mixed_{crash_rc}.log"
                )
                res_partial_crash = rtb.parse_gdunit_output(
                    multi_partial_log, rtb.Bucket(1, [u1, u2], 5.0), crash_rc, False, 4.2, f"m_part_{crash_rc}.log"
                )
                self.assertEqual(cache_m.record_passes(part_m.computed_hashes, [res_mixed_crash]), 0)
                self.assertEqual(cache_m.record_passes(part_m.computed_hashes, [res_partial_crash]), 0)
                self.assertEqual(tc.load_cache(root / tc.CACHE_REL_PATH), {})

            res_normal_fail = rtb.parse_gdunit_output(
                mixed_fail_log, rtb.Bucket(1, [u1, u2], 5.0), 100, False, 4.2, "m_fail_100.log"
            )
            self.assertEqual(cache_m.record_passes(part_m.computed_hashes, [res_normal_fail]), 1)
            self.assertEqual(set(tc.load_cache(root / tc.CACHE_REL_PATH).keys()), {f_one})

            # Normal GdUnit4 orphan exit code (101) with explicit orphan unit also caches clean sibling P.
            (root / tc.CACHE_REL_PATH).unlink()
            cache_101 = _make_cache()
            part_101 = cache_101.partition_units([u1, u2])
            mixed_orphan_log = (
                f"Run Test Suite: res://{f_one}\n"
                "Statistics: 2 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 40ms\n"
                f"Run Test Suite: res://{f_two}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans | PASSED 20ms\n"
                "Overall Summary: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans |\n"
            )
            res_orphan_101 = rtb.parse_gdunit_output(
                mixed_orphan_log, rtb.Bucket(1, [u1, u2], 5.0), 101, False, 4.2, "m_orphan_101.log"
            )
            self.assertEqual(cache_101.record_passes(part_101.computed_hashes, [res_orphan_101]), 1)
            self.assertEqual(set(tc.load_cache(root / tc.CACHE_REL_PATH).keys()), {f_one})

            # Reset cache and verify CLI without --no-debug-flag caches 0 suites on shutdown crash (139).
            (root / tc.CACHE_REL_PATH).unlink()

            def _fake_shutdown_crash(bucket, _root, _godot, log_dir, _rep_base, _timeout, include_debug_flag=True):
                self.assertTrue(include_debug_flag)
                return rtb.parse_gdunit_output(
                    multi_ok_log, bucket, 139, False, 4.2, str(log_dir / f"b{bucket.index:02d}.log")
                )

            out_cli = io.StringIO()
            with (
                mock.patch.object(rtb, "run_bucket", side_effect=_fake_shutdown_crash),
                mock.patch.object(tc, "probe_godot_version", return_value="4.7.1.stable"),
                contextlib.redirect_stdout(out_cli),
            ):
                rc_cli = rtb.main([f_one, f_two, "--cache", "--godot", "fake-godot"], root=root)
            self.assertEqual(rc_cli, 1)
            self.assertEqual(tc.load_cache(root / tc.CACHE_REL_PATH), {})
            self.assertFalse((root / tc.CACHE_REL_PATH).exists())

    def test_pass_cache_dir_scanning_suite_tracks_src_tree_digest_lazily(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_cache_scan_") as td:
            root = pathlib.Path(td)
            for d in ("src/core/data", "src/gameplay/character", "tests/framework", "tests/unit/character", "tests/unit/core"):
                (root / d).mkdir(parents=True)

            # Shared framework & runtime helpers that call DirAccess.get_files_at on user:// / assets/
            # must NOT make unrelated normal suites invalidate on src/ edits.
            (root / "tests/framework/dao_test_suite.gd").write_text(
                "extends GdUnitTestSuite\n"
                "static func _dao_rm_tree(dir_path: String) -> void:\n"
                "\tfor f in DirAccess.get_files_at(dir_path):\n"
                "\t\tDirAccess.remove_absolute(dir_path.path_join(f))\n",
                encoding="utf-8",
            )
            (root / "src/core/data/data_registry.gd").write_text(
                "extends RefCounted\n"
                "func list_data(data_dir: String) -> PackedStringArray:\n"
                "\treturn DirAccess.get_files_at(data_dir)\n",
                encoding="utf-8",
            )
            helper_gd = root / "src/core/helper.gd"
            helper_gd.write_text("extends RefCounted\nvar v := 1\n", encoding="utf-8")
            unrelated_gd = root / "src/gameplay/character/unrelated.gd"
            unrelated_gd.write_text("extends RefCounted\nvar x := 1\n", encoding="utf-8")

            # 1. Suite modeling stat_sheet_unification_and_companion_rules_test.gd (direct DirAccess.open + res://src)
            scan_rel = "tests/unit/character/stat_sheet_scan_test.gd"
            (root / scan_rel).write_text(
                'const FW = preload("res://tests/framework/dao_test_suite.gd")\n'
                "extends FW\n"
                "func _collect_gd_files(dir_path: String, out: Array[String]) -> void:\n"
                "\tvar dir := DirAccess.open(dir_path)\n"
                "\tif dir == null:\n"
                "\t\treturn\n"
                "\tdir.list_dir_begin()\n"
                "\tdir.list_dir_end()\n"
                "func test_scan() -> void:\n"
                "\tvar files: Array[String] = []\n"
                '\t_collect_gd_files("res://src", files)\n',
                encoding="utf-8",
            )
            # 2. Normal non-scanning suite extending dao_test_suite.gd and reaching data_registry.gd
            normal_rel = "tests/unit/core/normal_test.gd"
            (root / normal_rel).write_text(
                'const FW = preload("res://tests/framework/dao_test_suite.gd")\n'
                'const DR = preload("res://src/core/data/data_registry.gd")\n'
                'const H = preload("res://src/core/helper.gd")\n'
                "extends FW\n"
                "func test_ok() -> void:\n"
                "\tpass\n",
                encoding="utf-8",
            )
            # 3. Suite scanning indirectly via a tests/ helper forward dep
            (root / "tests/unit/character/scan_helper.gd").write_text(
                "extends RefCounted\n"
                "static func list_all(p: String) -> PackedStringArray:\n"
                "\treturn DirAccess.get_files_at(p)\n",
                encoding="utf-8",
            )
            helper_scan_rel = "tests/unit/character/via_helper_scan_test.gd"
            (root / helper_scan_rel).write_text(
                'const SH = preload("res://tests/unit/character/scan_helper.gd")\n'
                "extends GdUnitTestSuite\n"
                "func test_ok(target_dir: String = \"\") -> void:\n"
                "\tSH.list_all(target_dir)\n",
                encoding="utf-8",
            )
            # 4. Suite referencing a forward src/ dep that holds a "res://src" directory literal
            (root / "src/core/src_dir_holder.gd").write_text(
                'const ROOT_DIR := "res://src/gameplay"\nextends RefCounted\n',
                encoding="utf-8",
            )
            src_dep_scan_rel = "tests/unit/core/via_src_dir_literal_test.gd"
            (root / src_dep_scan_rel).write_text(
                'const SH = preload("res://src/core/src_dir_holder.gd")\n'
                "extends GdUnitTestSuite\n",
                encoding="utf-8",
            )

            u_scan = rtb.TestUnit(scan_rel, scan_rel, None, 4.0, 0.5, True)
            u_normal = rtb.TestUnit(normal_rel, normal_rel, None, 4.0, 0.5, True)
            u_helper_scan = rtb.TestUnit(helper_scan_rel, helper_scan_rel, None, 4.0, 0.5, True)
            u_src_dep_scan = rtb.TestUnit(src_dep_scan_rel, src_dep_scan_rel, None, 4.0, 0.5, True)
            all_units = [u_scan, u_normal, u_helper_scan, u_src_dep_scan]

            def _make_cache():
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            def _ok_result(unit: rtb.TestUnit):
                log = (
                    f"Run Test Suite: res://{unit.path}\n"
                    "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 20ms\n"
                    "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
                )
                return rtb.parse_gdunit_output(log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")

            # Verify lazy computation: 0 calls for normal-only suite, 1 call across multiple scanning suites.
            with mock.patch.object(tc, "compute_src_tree_digest", wraps=tc.compute_src_tree_digest) as spy:
                c_norm = _make_cache()
                p_norm = c_norm.partition_units([u_normal])
                self.assertEqual(spy.call_count, 0)
                c_multi = _make_cache()
                p_multi = c_multi.partition_units(all_units)
                self.assertEqual(spy.call_count, 1)
                self.assertEqual(
                    c_multi.record_passes(p_multi.computed_hashes, [_ok_result(u) for u in all_units]),
                    len(all_units),
                )
                self.assertEqual(len(p_norm.misses), 1)

            # Edit unrelated src/**/*.gd -> all scanning suites MISS, normal suite still HITS!
            unrelated_gd.write_text("extends RefCounted\nvar x := 2\n", encoding="utf-8")
            p_after_edit = _make_cache().partition_units(all_units)
            self.assertEqual([u.path for u in p_after_edit.hits], [normal_rel])
            self.assertEqual(
                {u.path for u in p_after_edit.misses},
                {scan_rel, helper_scan_rel, src_dep_scan_rel},
            )

            # Adding a brand-new src/**/*.gd file also invalidates scanning suites while leaving normal HIT.
            unrelated_gd.write_text("extends RefCounted\nvar x := 1\n", encoding="utf-8")
            p_restored = _make_cache().partition_units(all_units)
            self.assertEqual(len(p_restored.hits), len(all_units))
            new_gd = root / "src/gameplay/character/brand_new.gd"
            new_gd.write_text("extends RefCounted\n", encoding="utf-8")
            p_after_add = _make_cache().partition_units(all_units)
            self.assertEqual([u.path for u in p_after_add.hits], [normal_rel])
            self.assertEqual(
                {u.path for u in p_after_add.misses},
                {scan_rel, helper_scan_rel, src_dep_scan_rel},
            )

    def test_pass_cache_hashes_literal_res_file_access_deps(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_cache_lit_") as td:
            root = pathlib.Path(td)
            for d in ("src/ui/windows", "tests/unit/ui", "design/world"):
                (root / d).mkdir(parents=True)

            # Read ONLY via FileAccess.get_file_as_string("res://src/...") — no preload, no class_name.
            drawer_gd = root / "src/ui/windows/god_mode_drawer.gd"
            drawer_gd.write_text("extends Control\nvar ok := true\n", encoding="utf-8")

            # Referenced via single-quoted literal from a tests/ helper forward dep.
            cast_json = root / "design/world/cast_dao.json"
            cast_json.write_text('{"entries": []}\n', encoding="utf-8")

            # Referenced only in a comment-only line -> must NOT invalidate cache.
            comment_only_gd = root / "src/ui/windows/comment_only.gd"
            comment_only_gd.write_text("extends Control\nvar v := 1\n", encoding="utf-8")

            helper_gd = root / "tests/unit/ui/lit_helper.gd"
            helper_gd.write_text(
                "extends RefCounted\n"
                "static func read_cast() -> String:\n"
                "\treturn FileAccess.get_file_as_string('res://design/world/cast_dao.json')\n",
                encoding="utf-8",
            )
            suite_rel = "tests/unit/ui/contract_test.gd"
            (root / suite_rel).write_text(
                'const H = preload("res://tests/unit/ui/lit_helper.gd")\n'
                "extends GdUnitTestSuite\n"
                '# "res://src/ui/windows/comment_only.gd"\n'
                "func test_contract() -> void:\n"
                '\tvar src := FileAccess.get_file_as_string("res://src/ui/windows/god_mode_drawer.gd")\n'
                "\tassert_true(src.length() > 0)\n"
                "\tH.read_cast()\n",
                encoding="utf-8",
            )

            unit = rtb.TestUnit(suite_rel, suite_rel, None, 4.0, 0.5, True)
            ok_log = (
                f"Run Test Suite: res://{suite_rel}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 20ms\n"
                "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")

            def _make_cache():
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            c0 = _make_cache()
            p0 = c0.partition_units([unit])
            self.assertEqual(c0.record_passes(p0.computed_hashes, [res_ok]), 1)
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Confirm literal dep is NOT in gd_index forward_deps, yet editing it MUST cause a cache MISS.
            _, fwd = c0._get_forward_deps(suite_rel)
            self.assertNotIn("src/ui/windows/god_mode_drawer.gd", fwd)
            self.assertNotIn("design/world/cast_dao.json", fwd)

            drawer_gd.write_text("extends Control\nvar ok := false\n", encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            drawer_gd.write_text("extends Control\nvar ok := true\n", encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Editing single-quoted literal referenced from tests/ helper forward dep -> MISS.
            cast_json.write_text('{"entries": [1]}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            cast_json.write_text('{"entries": []}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Editing file mentioned only on a comment-only line -> still HIT.
            comment_only_gd.write_text("extends Control\nvar v := 2\n", encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

    def test_pass_cache_hashes_literal_res_deps_from_src_forward_deps(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rtb_cache_src_lit_") as td:
            root = pathlib.Path(td)
            for d in ("src/ui", "tests/unit/ui", "assets/ui"):
                (root / d).mkdir(parents=True)

            kit_json = root / "assets/ui/kit.json"
            kit_json.write_text('{"theme": "rosewood"}\n', encoding="utf-8")

            src_gd = root / "src/ui/x.gd"
            src_gd.write_text(
                "extends Control\n"
                'const KIT_PATH := "res://assets/ui/kit.json"\n',
                encoding="utf-8",
            )
            suite_rel = "tests/unit/ui/src_lit_test.gd"
            (root / suite_rel).write_text(
                'const X = preload("res://src/ui/x.gd")\n'
                "extends GdUnitTestSuite\n"
                "func test_kit() -> void:\n"
                "\tpass\n",
                encoding="utf-8",
            )

            unit = rtb.TestUnit(suite_rel, suite_rel, None, 4.0, 0.5, True)
            ok_log = (
                f"Run Test Suite: res://{suite_rel}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 20ms\n"
                "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")

            def _make_cache():
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            c0 = _make_cache()
            p0 = c0.partition_units([unit])
            self.assertEqual(c0.record_passes(p0.computed_hashes, [res_ok]), 1)
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            _, fwd = c0._get_forward_deps(suite_rel)
            self.assertIn("src/ui/x.gd", fwd)
            self.assertNotIn("assets/ui/kit.json", fwd)

            kit_json.write_text('{"theme": "jade"}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)
            kit_json.write_text('{"theme": "rosewood"}\n', encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

    def test_pass_cache_asset_manifest_invalidates_on_resize_rename_delete(self) -> None:
        self.assertEqual(tc.CACHE_SCHEMA_VERSION, 6)
        with tempfile.TemporaryDirectory(prefix="rtb_cache_assets_") as td:
            root = pathlib.Path(td)
            (root / "assets/icons/items").mkdir(parents=True)
            (root / "assets/shaders").mkdir(parents=True)
            (root / "tests/unit/ui").mkdir(parents=True)

            icon_path = root / "assets/icons/items/material_x.png"
            icon_path.write_bytes(b"PNGDATA1")
            shader_path = root / "assets/shaders/glow.gdshader"
            shader_path.write_text("shader_type canvas_item;\n", encoding="utf-8")

            suite_rel = "tests/unit/ui/icon_manifest_test.gd"
            (root / suite_rel).write_text("extends GdUnitTestSuite\nfunc test_ok() -> void:\n\tpass\n", encoding="utf-8")

            unit = rtb.TestUnit(suite_rel, suite_rel, None, 4.0, 0.5, True)
            ok_log = (
                f"Run Test Suite: res://{suite_rel}\n"
                "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 20ms\n"
                "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
            )
            res_ok = rtb.parse_gdunit_output(ok_log, rtb.Bucket(1, [unit], 4.0), 0, False, 4.0, "ok.log")

            def _make_cache():
                return tc.TestPassCache(
                    root,
                    godot_version="4.7.1.stable",
                    runner_flags={"no_shards": False, "no_debug_flag": False},
                    use_gd_index_cache=False,
                )

            hashed_paths: list[pathlib.Path] = []
            orig_sha256_file = tc.sha256_file

            def _spy_sha256(path: pathlib.Path):
                hashed_paths.append(path)
                return orig_sha256_file(path)

            with mock.patch.object(tc, "sha256_file", side_effect=_spy_sha256):
                c0 = _make_cache()
                p0 = c0.partition_units([unit])
            self.assertEqual(c0.record_passes(p0.computed_hashes, [res_ok]), 1)
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)
            self.assertNotIn(icon_path, hashed_paths, "asset manifest must be stat-only (zero file reads)")
            self.assertNotIn(shader_path, hashed_paths, "asset manifest must be stat-only (zero file reads)")

            # Resizing material_x.png -> MISS
            icon_path.write_bytes(b"PNGDATA1_RESIZED")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)

            # Restoring exact size -> HIT
            icon_path.write_bytes(b"PNGDATA1")
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Renaming material_x.png -> MISS
            renamed_path = root / "assets/icons/items/material_y.png"
            icon_path.rename(renamed_path)
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)

            # Restoring original filename -> HIT
            renamed_path.rename(icon_path)
            self.assertEqual(len(_make_cache().partition_units([unit]).hits), 1)

            # Deleting material_x.png -> MISS
            icon_path.unlink()
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)

            # Resizing a .gdshader -> MISS after re-recording without icon
            c1 = _make_cache()
            p1 = c1.partition_units([unit])
            self.assertEqual(c1.record_passes(p1.computed_hashes, [res_ok]), 1)
            shader_path.write_text("shader_type canvas_item;\nuniform float x = 1.0;\n", encoding="utf-8")
            self.assertEqual(len(_make_cache().partition_units([unit]).misses), 1)

    def test_ui_all_screens_crawl_three_way_sharding_and_cache_keys(self) -> None:
        crawl_rel = "tests/integration/ui/ui_all_screens_crawl_test.gd"
        crawl_path = REPO_ROOT / crawl_rel
        self.assertTrue(crawl_path.is_file())
        self.assertEqual(rtb.detect_shards(crawl_path), 3)

        # Verify build_units expands into 3 distinct shards and plan_buckets pins each shard separately.
        times = {crawl_rel: 114.12}
        units = rtb.build_units(REPO_ROOT, [crawl_rel], times, honor_shards=True, boot_secs=3.5)
        self.assertEqual(
            [u.key for u in units],
            [f"{crawl_rel}@0/3", f"{crawl_rel}@1/3", f"{crawl_rel}@2/3"],
        )
        self.assertEqual([u.shard for u in units], ["0/3", "1/3", "2/3"])
        for u in units:
            self.assertAlmostEqual(u.body_secs, (114.12 - 3.5) / 3.0, places=2)
            self.assertTrue(u.is_known)

        buckets = rtb.plan_buckets(units, jobs=8, boot_secs=3.5)
        self.assertEqual(len(buckets), 3)
        for b in buckets:
            self.assertEqual(len(b.units), 1)
            self.assertTrue(b.pinned)
            self.assertIn(b.shard, ("0/3", "1/3", "2/3"))

        # Verify --plan expands ui_all_screens_crawl_test.gd into 3 [shard] buckets in the real repo.
        out_plan = io.StringIO()
        with contextlib.redirect_stdout(out_plan):
            rc = rtb.main([crawl_rel, "--plan"], root=REPO_ROOT)
        self.assertEqual(rc, 0)
        plan_text = out_plan.getvalue()
        for shard_spec in ("@0/3", "@1/3", "@2/3"):
            self.assertIn(f"{crawl_rel}{shard_spec}", plan_text)

        # Verify --no-shards collapses back to 1 unit covering all screens.
        unsharded = rtb.build_units(REPO_ROOT, [crawl_rel], times, honor_shards=False, boot_secs=3.5)
        self.assertEqual(len(unsharded), 1)
        self.assertIsNone(unsharded[0].shard)

        # Verify test_cache produces 3 distinct content-addressed hashes for the 3 shards.
        cache = tc.TestPassCache(
            REPO_ROOT,
            godot_version="4.7.1.stable",
            runner_flags={"no_shards": False, "no_debug_flag": False},
            use_gd_index_cache=False,
        )
        hashes = [cache.compute_unit_hash(u.key, u.path, shard=u.shard) for u in units]
        self.assertTrue(all(isinstance(h, str) and len(h) == 64 for h in hashes))
        self.assertEqual(len(set(hashes)), 3)


if __name__ == "__main__":
    unittest.main()
