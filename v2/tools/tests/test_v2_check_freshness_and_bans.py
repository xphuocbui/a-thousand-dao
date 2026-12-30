"""Unit tests for T-136 / T-137 `v2_check.py` binary freshness, coverage refs, tightened bans, and CI parallelism."""
from __future__ import annotations

import json
import os
import pathlib
import re
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

TOOLS_DIR = pathlib.Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import v2_check  # noqa: E402

_BASE_TS = 1_700_000_000.0


def _touch(path: pathlib.Path, ts: float, content: bytes = b"x") -> pathlib.Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)
    os.utime(path, (ts, ts))
    return path


class V2CheckHardeningTests(unittest.TestCase):
    def test_gate_binary_freshness_fails_on_stale_sim_cli_and_wasm(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_fresh_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            src = _touch(v2_root / "crates" / "sim-core" / "src" / "lib.rs", _BASE_TS - 30.0)
            _touch(v2_root / "Cargo.toml", _BASE_TS - 30.0)
            target_dir = v2_root / ".targets" / "slot-8"
            exe_name = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
            sim_cli = _touch(target_dir / "debug" / exe_name, _BASE_TS)
            wasm_bin = _touch(v2_root / "edge" / "sim-wasm" / "pkg" / "sim_wasm_bg.wasm", _BASE_TS)

            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "V2_ROOT", v2_root),
                mock.patch.object(v2_check, "WASM_PKG_BIN", wasm_bin),
                mock.patch.dict(os.environ, {"CARGO_TARGET_DIR": str(target_dir)}, clear=False),
            ):
                ok_res = v2_check.gate_binary_freshness()
                self.assertEqual(ok_res.status, v2_check.PASS, msg=ok_res.errors)

                os.utime(src, (_BASE_TS + 120.0, _BASE_TS + 120.0))
                stale_res = v2_check.gate_binary_freshness()
                self.assertEqual(stale_res.status, v2_check.FAIL)
                self.assertTrue(any("sim-cli" in e for e in stale_res.errors), stale_res.errors)
                self.assertTrue(any("sim_wasm_bg.wasm" in e for e in stale_res.errors), stale_res.errors)

                # Also verify gate_validate_data fails fast instead of executing a stale sim-cli.
                (root / "assets" / "data").mkdir(parents=True, exist_ok=True)
                vd_res = v2_check.gate_validate_data(ci=True)
                self.assertEqual(vd_res.status, v2_check.FAIL)
                self.assertIn("stale sim-cli", vd_res.note)
                self.assertTrue(sim_cli.is_file())

    def test_gate_coverage_refs_detects_broken_and_passes_valid(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_covref_") as tmp:
            root = pathlib.Path(tmp)
            target = _touch(root / "v2" / "crates" / "sim-story" / "tests" / "ok.rs", _BASE_TS)
            cov = root / "v2" / "parity" / "coverage_summary.json"
            cov.parent.mkdir(parents=True, exist_ok=True)
            payload = {
                "suites": [
                    {"path": "tests/a.gd", "v2_target": "v2/crates/sim-story/tests/ok.rs"},
                    {"path": "tests/b.gd", "v2_target": "retired:dropped"},
                ]
            }
            cov.write_text(json.dumps(payload), encoding="utf-8", newline="\n")
            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "COVERAGE_SUMMARY_JSON", cov),
            ):
                self.assertEqual(v2_check.gate_coverage_refs().status, v2_check.PASS)
                target.unlink()
                bad = v2_check.gate_coverage_refs()
                self.assertEqual(bad.status, v2_check.FAIL)
                self.assertTrue(any("broken v2_target" in e for e in bad.errors), bad.errors)

    def test_gate_banned_catches_playwright_sleep_inner_html_and_new_deny_crates(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_ban_new_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            (v2_root / "apps" / "web" / "tests").mkdir(parents=True, exist_ok=True)
            (v2_root / "apps" / "web" / "tests" / "bad.spec.ts").write_text(
                "await page.waitForTimeout(200);\nconst ok = 'waitForTimeout(350)';\n",
                encoding="utf-8",
                newline="\n",
            )
            (v2_root / "apps" / "web" / "src").mkdir(parents=True, exist_ok=True)
            (v2_root / "apps" / "web" / "src" / "bad.tsx").write_text(
                "el.innerHTML = '<b>x</b>';\nconst n = <div dangerouslySetInnerHTML={{ __html: '' }} />;\n",
                encoding="utf-8",
                newline="\n",
            )
            (v2_root / "crates" / "sim-core").mkdir(parents=True, exist_ok=True)
            (v2_root / "crates" / "sim-core" / "Cargo.toml").write_text(
                '[dependencies]\nreqwest = "0.12"\n',
                encoding="utf-8",
                newline="\n",
            )
            real_iter = v2_check._iter_v2_files
            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "V2_ROOT", v2_root),
                mock.patch.object(v2_check, "_iter_v2_files", lambda r=v2_root: real_iter(r)),
            ):
                res = v2_check.gate_banned()
            self.assertEqual(res.status, v2_check.FAIL)
            self.assertTrue(any("waitForTimeout" in e for e in res.errors), res.errors)
            self.assertTrue(any("innerHTML" in e for e in res.errors), res.errors)
            self.assertTrue(any("dangerouslySetInnerHTML" in e for e in res.errors), res.errors)
            self.assertTrue(any("reqwest" in e for e in res.errors), res.errors)

    def test_gate_binary_freshness_compile_input_whitelist(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_wl_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            src = _touch(v2_root / "crates" / "sim-core" / "src" / "lib.rs", _BASE_TS - 30.0)
            crate_toml = _touch(v2_root / "crates" / "sim-core" / "Cargo.toml", _BASE_TS - 30.0)
            cli_build = _touch(v2_root / "edge" / "sim-cli" / "build.rs", _BASE_TS - 30.0)
            lockfile = _touch(v2_root / "Cargo.lock", _BASE_TS - 30.0)
            _touch(v2_root / "Cargo.toml", _BASE_TS - 30.0)
            target_dir = v2_root / ".targets" / "slot-8"
            exe_name = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
            _touch(target_dir / "debug" / exe_name, _BASE_TS)
            wasm_bin = _touch(v2_root / "edge" / "sim-wasm" / "pkg" / "sim_wasm_bg.wasm", _BASE_TS)

            # Non-compile-input edits AFTER binary mtime must NOT cause false staleness.
            _touch(v2_root / "crates" / "sim-session" / "tests" / "foo.rs", _BASE_TS + 120.0)
            _touch(v2_root / "edge" / "sim-wasm" / "tests" / "bar.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-core" / "benches" / "b.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-core" / "examples" / "e.rs", _BASE_TS + 120.0)
            _touch(v2_root / "crates" / "sim-api" / "bindings" / "B.ts", _BASE_TS + 120.0)
            _touch(v2_root / "edge" / "sim-wasm" / "v2" / "stray.rs", _BASE_TS + 120.0)

            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "V2_ROOT", v2_root),
                mock.patch.object(v2_check, "WASM_PKG_BIN", wasm_bin),
                mock.patch.dict(os.environ, {"CARGO_TARGET_DIR": str(target_dir)}, clear=False),
            ):
                ok_res = v2_check.gate_binary_freshness()
                self.assertEqual(ok_res.status, v2_check.PASS, msg=ok_res.errors)

                # Each genuine compile input must trigger staleness when newer than the binary.
                for idx, (inp, expect_wasm) in enumerate(
                    [
                        (src, True),
                        (crate_toml, True),
                        (cli_build, False),
                        (lockfile, True),
                    ],
                    start=1,
                ):
                    ts_new = _BASE_TS + 60.0 * idx
                    os.utime(inp, (ts_new, ts_new))
                    res = v2_check.gate_binary_freshness()
                    self.assertEqual(res.status, v2_check.FAIL, msg=f"expected FAIL for {inp}")
                    self.assertTrue(any("sim-cli" in e for e in res.errors), msg=(inp, res.errors))
                    if expect_wasm:
                        self.assertTrue(any("sim_wasm_bg.wasm" in e for e in res.errors), msg=(inp, res.errors))
                    os.utime(inp, (_BASE_TS - 30.0, _BASE_TS - 30.0))

    def test_gate_binary_freshness_flags_partial_profile_staleness(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_prof_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            _touch(v2_root / "crates" / "sim-core" / "src" / "lib.rs", _BASE_TS)
            _touch(v2_root / "Cargo.toml", _BASE_TS - 30.0)
            target_dir = v2_root / ".targets" / "slot-8"
            exe_name = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
            rel_cli = target_dir / "release" / exe_name
            dbg_cli = target_dir / "debug" / exe_name
            wasm_bin = v2_root / "edge" / "sim-wasm" / "pkg" / "sim_wasm_bg.wasm"

            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "V2_ROOT", v2_root),
                mock.patch.object(v2_check, "WASM_PKG_BIN", wasm_bin),
                mock.patch.dict(os.environ, {"CARGO_TARGET_DIR": str(target_dir)}, clear=False),
            ):
                # (a) fresh debug + stale release -> FAIL with `--release -p sim-cli`
                _touch(dbg_cli, _BASE_TS + 30.0)
                _touch(rel_cli, _BASE_TS - 30.0)
                res_a = v2_check.gate_binary_freshness()
                self.assertEqual(res_a.status, v2_check.FAIL)
                self.assertEqual(len(res_a.errors), 1)
                self.assertIn("--release -p sim-cli", res_a.errors[0])

                # (b) fresh release + stale debug -> FAIL with `-p sim-cli` (no `--release`)
                os.utime(rel_cli, (_BASE_TS + 30.0, _BASE_TS + 30.0))
                os.utime(dbg_cli, (_BASE_TS - 30.0, _BASE_TS - 30.0))
                res_b = v2_check.gate_binary_freshness()
                self.assertEqual(res_b.status, v2_check.FAIL)
                self.assertEqual(len(res_b.errors), 1)
                self.assertIn("-p sim-cli", res_b.errors[0])
                self.assertNotIn("--release", res_b.errors[0])

                # (c) only fresh release present -> PASS
                dbg_cli.unlink()
                res_c = v2_check.gate_binary_freshness()
                self.assertEqual(res_c.status, v2_check.PASS, msg=res_c.errors)

                # (d) only fresh debug present -> PASS
                rel_cli.unlink()
                _touch(dbg_cli, _BASE_TS + 30.0)
                res_d = v2_check.gate_binary_freshness()
                self.assertEqual(res_d.status, v2_check.PASS, msg=res_d.errors)

    def test_v2_ci_workflow_and_nextest_contract(self) -> None:
        repo_root = TOOLS_DIR.parents[1]
        ci_path = repo_root / ".github" / "workflows" / "v2-ci.yml"
        ci_text = ci_path.read_text(encoding="utf-8")
        self.assertNotRegex(ci_text, r"apt-get[^\n]*binaryen")
        self.assertRegex(ci_text, r'BINARYEN_VERSION:\s*"version_(1[2-9]\d|[2-9]\d\d)"')
        self.assertRegex(ci_text, r'WASM_PACK_VERSION:\s*"0\.15\.2"')

        # Extract per-job blocks to verify BOTH WASM jobs install wasm-pack, wasm-bindgen-cli, and Binaryen wasm-opt.
        def _job_block(job_name: str) -> str:
            m = re.search(rf"(?ms)^  {re.escape(job_name)}:\n(.*?)(?=^  [a-z0-9_-]+:\n|\Z)", ci_text)
            self.assertIsNotNone(m, f"missing job {job_name} in v2-ci.yml")
            return m.group(1) if m else ""

        for wasm_job in ("web-unit-and-wasm-parity", "web-playwright-gates"):
            blk = _job_block(wasm_job)
            self.assertIn("wasm-pack@0.15.2", blk, wasm_job)
            self.assertIn("wasm-bindgen-cli@0.2.130", blk, wasm_job)
            self.assertIn("WASM_OPT=", blk, wasm_job)
            self.assertIn("--strip-components=1", blk, wasm_job)
            self.assertIn("actions/cache@v4", blk, wasm_job)

        rust_blk = _job_block("rust-workspace")
        self.assertIn("cargo nextest run --manifest-path v2/Cargo.toml --workspace --exclude napi-sim --exclude napi-steam", rust_blk)

        # Verify v2_check.py cargo-nextest registry entry passes exact --exclude flags.
        captured: list[list[str]] = []

        def fake_run_cmd(name: str, cmd: list[str], cwd: pathlib.Path, env=None):
            captured.append(list(cmd))
            return v2_check.GateResult(name, v2_check.PASS, 0.01, "ok")

        with (
            mock.patch.object(v2_check, "_require_tool", return_value=("cargo", None)),
            mock.patch.object(v2_check, "_run_cmd", side_effect=fake_run_cmd),
        ):
            reg = v2_check.build_gate_registry(crate=None, ci=True)
            res = reg["cargo-nextest"][1]()
        self.assertEqual(res.status, v2_check.PASS)
        self.assertEqual(
            captured[0],
            ["cargo", "nextest", "run", "--workspace", "--exclude", "napi-sim", "--exclude", "napi-steam"],
        )

    def test_execute_gates_parallel_preserves_order_and_serializes_cargo_lane(self) -> None:
        cargo_active = 0
        cargo_overlap = False
        js_active = 0
        js_overlap = False
        timings: dict[str, tuple[float, float]] = {}
        lock = threading.Lock()

        def make_gate(name: str):
            is_cargo = name in v2_check.CARGO_LOCK_GATES
            is_js = name in v2_check.JS_LOCK_GATES

            def _run() -> v2_check.GateResult:
                nonlocal cargo_active, cargo_overlap, js_active, js_overlap
                t0 = time.monotonic()
                with lock:
                    if is_cargo:
                        cargo_active += 1
                        if cargo_active > 1:
                            cargo_overlap = True
                    if is_js:
                        js_active += 1
                        if js_active > 1:
                            js_overlap = True
                time.sleep(0.025)
                t1 = time.monotonic()
                with lock:
                    timings[name] = (t0, t1)
                    if is_cargo:
                        cargo_active -= 1
                    if is_js:
                        js_active -= 1
                return v2_check.GateResult(name, v2_check.PASS, t1 - t0, "ok")

            return _run

        selected = [
            "sizes",
            "binary-freshness",
            "bridge-types-dist",
            "validate-data",
            "pnpm-typecheck",
            "perf-release",
            "pnpm-lint",
            "cargo-nextest",
            "banned",
        ]
        registry = {name: (name, make_gate(name)) for name in selected}
        results = v2_check._execute_gates(selected, registry, parallel=True)
        self.assertEqual([r.name for r in results], selected)
        self.assertFalse(cargo_overlap, "CARGO_LOCK_GATES (incl. binary-freshness & perf-release) must stay serialized")
        self.assertFalse(js_overlap, "JS_LOCK_GATES (bridge-types-dist, pnpm-typecheck, pnpm-lint) must stay serialized")
        # Strict caller-order preservation inside each serialized lane.
        self.assertLessEqual(timings["bridge-types-dist"][1], timings["pnpm-typecheck"][0] + 1e-4)
        self.assertLessEqual(timings["pnpm-typecheck"][1], timings["pnpm-lint"][0] + 1e-4)
        self.assertLessEqual(timings["binary-freshness"][1], timings["validate-data"][0] + 1e-4)
        self.assertLessEqual(timings["validate-data"][1], timings["perf-release"][0] + 1e-4)
        self.assertLessEqual(timings["perf-release"][1], timings["cargo-nextest"][0] + 1e-4)


if __name__ == "__main__":
    unittest.main()
