"""Regression tests for `v2/tools/v2_check.py` `gate_sizes()` & `gate_banned()` (Wave 16 RC16-6-01)."""
from __future__ import annotations

import pathlib
import sys
import tempfile
import unittest
from unittest import mock

TOOLS_DIR = pathlib.Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import v2_check  # noqa: E402


def _write_lines(repo_root: pathlib.Path, rel_path: str, count: int, header: str = "") -> pathlib.Path:
    full = repo_root / rel_path
    full.parent.mkdir(parents=True, exist_ok=True)
    lines = []
    if header:
        lines.extend(header.splitlines())
    remaining = max(0, count - len(lines))
    ext = full.suffix
    if ext == ".css":
        filler = ".a { color: red; }"
    elif ext == ".rs":
        filler = "pub fn f() -> u32 { 1 }"
    else:
        filler = "export const x = 1;"
    lines.extend([filler] * remaining)
    full.write_text("\n".join(lines[:count]) + "\n", encoding="utf-8", newline="\n")
    return full


def _write_raw(repo_root: pathlib.Path, rel_path: str, content: str) -> pathlib.Path:
    full = repo_root / rel_path
    full.parent.mkdir(parents=True, exist_ok=True)
    full.write_text(content, encoding="utf-8", newline="\n")
    return full


class V2CheckSizesTests(unittest.TestCase):
    def _run_sizes(self, repo_root: pathlib.Path) -> v2_check.GateResult:
        v2_root = repo_root / "v2"
        real_iter = v2_check._iter_v2_files
        with (
            mock.patch.object(v2_check, "REPO_ROOT", repo_root),
            mock.patch.object(v2_check, "V2_ROOT", v2_root),
            mock.patch.object(v2_check, "_iter_v2_files", lambda root=v2_root: real_iter(root)),
        ):
            return v2_check.gate_sizes()

    def _run_banned(self, repo_root: pathlib.Path) -> v2_check.GateResult:
        v2_root = repo_root / "v2"
        real_iter = v2_check._iter_v2_files
        with (
            mock.patch.object(v2_check, "REPO_ROOT", repo_root),
            mock.patch.object(v2_check, "V2_ROOT", v2_root),
            mock.patch.object(v2_check, "_iter_v2_files", lambda root=v2_root: real_iter(root)),
        ):
            return v2_check.gate_banned()

    def test_exempt_helper_matches_expected_paths(self) -> None:
        exempt_paths = [
            "v2/tests/sim-oracle-tests/src/lib.rs",
            "v2/crates/sim-session/tests/wave16_5a.rs",
            "v2/edge/sim-cli/tests/cli.rs",
            "v2/apps/web/src/ui/__tests__/panel.tsx",
            "v2/crates/sim-core/src/math_tests.rs",
            "v2/crates/sim-core/src/math_tests_extra.rs",
            "v2/crates/sim-core/src/math_test.rs",
            "v2/apps/web/src/ui/panel.test.ts",
            "v2/apps/web/src/ui/panel.test.tsx",
            "v2/apps/web/src/ui/panel.spec.ts",
            "v2/apps/web/src/ui/panel.spec.tsx",
            "v2/apps/desktop/src/main/broker.test.js",
            "v2/apps/desktop/scripts/broker.test.mjs",
            "v2/apps/desktop/scripts/test-desktop-persistence.mjs",
            "v2/crates/sim-api/bindings/Command.ts",
            "v2/crates/sim-api/bindings/nested/Payload.ts",
            "./v2/crates/sim-api/bindings/Command.ts",
            r"v2\crates\sim-session\tests\win_path.rs",
        ]
        for rel in exempt_paths:
            with self.subTest(rel=rel):
                self.assertTrue(v2_check._is_size_exempt_test_or_bindings(rel))

        prod_paths = [
            "v2/crates/sim-session/src/actions/story.rs",
            "v2/crates/sim-core/src/latest_rs.rs",
            "v2/crates/sim-core/src/contest.rs",
            "v2/crates/sim-core/src/tests_helper.rs",
            "v2/apps/web/src/ui/App.tsx",
            "v2/apps/web/src/styles/rosewood.css",
            "v2/apps/desktop/src/main/sim-process.js",
            "v2/packages/bridge-types/src/index.ts",
        ]
        for rel in prod_paths:
            with self.subTest(rel=rel):
                self.assertFalse(v2_check._is_size_exempt_test_or_bindings(rel))

    def test_oversized_test_files_and_bindings_pass_sizes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_exempt_") as tmp:
            root = pathlib.Path(tmp)
            cases = [
                "v2/crates/sim-session/tests/foo.rs",
                "v2/tests/sim-oracle-tests/src/lib.rs",
                "v2/crates/sim-core/src/foo_tests.rs",
                "v2/crates/sim-core/src/foo_tests_extra.rs",
                "v2/crates/sim-core/src/foo_test.rs",
                "v2/apps/web/src/ui/__tests__/bar.tsx",
                "v2/apps/web/src/ui/foo.test.ts",
                "v2/apps/web/src/ui/foo.test.tsx",
                "v2/apps/web/src/ui/foo.spec.ts",
                "v2/apps/web/src/ui/foo.spec.tsx",
                "v2/apps/desktop/src/main/foo.test.js",
                "v2/apps/desktop/scripts/foo.test.mjs",
                "v2/apps/desktop/scripts/test-bar.mjs",
                "v2/crates/sim-api/bindings/Command.ts",
                "v2/packages/bridge-types/src/generated/Foo.ts",
                "v2/crates/sim-core/src/fixtures/big.rs",
            ]
            for rel in cases:
                _write_lines(root, rel, 2500)

            res = self._run_sizes(root)
            self.assertEqual(res.status, v2_check.PASS, msg=f"{res.note} | {res.errors}")
            self.assertEqual(res.errors, [])
            self.assertEqual(res.warnings, [])
            self.assertIn("0 prod file(s) checked", res.note)

    def test_prod_caps_exact_boundaries(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_pass_") as tmp:
            root = pathlib.Path(tmp)
            _write_lines(root, "v2/crates/sim-core/src/ok.rs", 780)
            _write_lines(root, "v2/apps/web/src/ok.ts", 600)
            _write_lines(root, "v2/apps/web/src/Ok.tsx", 600)
            _write_lines(root, "v2/apps/web/src/ok.css", 600)
            _write_lines(root, "v2/apps/desktop/src/main/ok.js", 600)

            res = self._run_sizes(root)
            self.assertEqual(res.status, v2_check.PASS, msg=f"{res.note} | {res.errors}")
            self.assertEqual(res.errors, [])
            self.assertEqual(res.warnings, [])
            self.assertIn("5 prod file(s) checked", res.note)

        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_fail_") as tmp:
            root = pathlib.Path(tmp)
            over_cases = [
                ("v2/crates/sim-core/src/big.rs", 781, "780"),
                ("v2/apps/web/src/big.ts", 601, "600"),
                ("v2/apps/web/src/Big.tsx", 601, "600"),
                ("v2/apps/web/src/big.css", 601, "600"),
                ("v2/apps/desktop/src/main/big.js", 601, "600"),
            ]
            for rel, loc, _ in over_cases:
                _write_lines(root, rel, loc)

            res = self._run_sizes(root)
            self.assertEqual(res.status, v2_check.FAIL)
            self.assertEqual(len(res.errors), len(over_cases), msg=f"errors={res.errors}")
            for rel, loc, cap in over_cases:
                self.assertTrue(
                    any(rel in e and f"{loc} LOC" in e and cap in e for e in res.errors),
                    msg=f"missing error for {rel}: {res.errors}",
                )

    def test_inline_cfg_test_excluded_from_rust_prod_loc(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_cfg_") as tmp:
            root = pathlib.Path(tmp)
            prod_ok = "\n".join(["pub fn p() -> u32 { 1 }"] * 400)
            test_block = "\n".join([
                "#[cfg(test)]",
                "mod tests {",
                *["    #[test] fn t() { assert_eq!(1, 1); }"] * 900,
                "}",
            ])
            _write_raw(root, "v2/crates/sim-core/src/inline_ok.rs", f"{prod_ok}\n{test_block}\n")
            res_ok = self._run_sizes(root)
            self.assertEqual(res_ok.status, v2_check.PASS, msg=f"{res_ok.errors}")

            prod_over = "\n".join(["pub fn p() -> u32 { 1 }"] * 781)
            _write_raw(root, "v2/crates/sim-core/src/inline_over.rs", f"{prod_over}\n{test_block}\n")
            res_over = self._run_sizes(root)
            self.assertEqual(res_over.status, v2_check.FAIL)
            self.assertTrue(any("inline_over.rs" in e for e in res_over.errors))
            self.assertFalse(any("inline_ok.rs" in e for e in res_over.errors))

    def test_loc_waiver_table_cap_and_header_window(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_waiver_") as tmp:
            root = pathlib.Path(tmp)
            _write_lines(root, "v2/crates/sim-core/src/table_ok.rs", 1500, header="// LOC-WAIVER: pure match table")
            _write_lines(root, "v2/apps/web/src/tokens_ok.css", 1500, header="/* LOC-WAIVER: design token table */")
            res_ok = self._run_sizes(root)
            self.assertEqual(res_ok.status, v2_check.PASS, msg=f"{res_ok.errors}")
            self.assertEqual(len(res_ok.warnings), 2, msg=f"warnings={res_ok.warnings}")

            _write_lines(root, "v2/crates/sim-core/src/table_over.rs", 1501, header="// LOC-WAIVER: pure match table")
            _write_lines(root, "v2/apps/web/src/tokens_over.css", 1501, header="/* LOC-WAIVER: design token table */")
            late_lines = ["pub fn f() -> u32 { 1 }"] * 20 + ["// LOC-WAIVER: too late"] + ["pub fn g() -> u32 { 2 }"] * 760
            _write_raw(root, "v2/crates/sim-core/src/late_waiver.rs", "\n".join(late_lines) + "\n")
            _write_lines(root, "v2/apps/web/src/empty_waiver.ts", 601, header="// LOC-WAIVER:   ")

            res_fail = self._run_sizes(root)
            self.assertEqual(res_fail.status, v2_check.FAIL)
            for rel in ("table_over.rs", "tokens_over.css", "late_waiver.rs", "empty_waiver.ts"):
                self.assertTrue(
                    any(rel in e for e in res_fail.errors),
                    msg=f"expected error for {rel}, got {res_fail.errors}",
                )

    def test_gate_banned_remains_active_on_size_exempt_tests(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_v2chk_banned_") as tmp:
            root = pathlib.Path(tmp)
            _write_raw(
                root,
                "v2/crates/sim-core/tests/bad.rs",
                "#[ignore]\n#[test]\nfn t() {\n    let _m: std::collections::HashMap<u32, u32> = todo!();\n}\n",
            )
            _write_raw(
                root,
                "v2/crates/sim-core/src/bad_tests.rs",
                "#[ignore]\n#[test]\nfn t2() {}\n",
            )
            _write_raw(
                root,
                "v2/apps/web/src/ui/bad.test.ts",
                "// @ts-ignore\nexport const x = (1 as any);\n",
            )
            _write_raw(
                root,
                "v2/apps/web/src/ui/bad.spec.tsx",
                "export const y = ({} as unknown as string);\n",
            )
            _write_raw(
                root,
                "v2/apps/desktop/scripts/test-bad.mjs",
                "ipcRenderer.sendSync('ping');\n",
            )

            res = self._run_banned(root)
            self.assertEqual(res.status, v2_check.FAIL)
            expected_substrings = [
                ("bad.rs", "#[ignore]"),
                ("bad.rs", "HashMap"),
                ("bad_tests.rs", "#[ignore]"),
                ("bad.test.ts", "@ts-ignore"),
                ("bad.test.ts", "as any"),
                ("bad.spec.tsx", "as unknown as"),
                ("test-bad.mjs", ".sendSync("),
            ]
            for fname, pattern in expected_substrings:
                self.assertTrue(
                    any(fname in e and pattern in e for e in res.errors),
                    msg=f"missing banned error ({fname}, {pattern}): {res.errors}",
                )


if __name__ == "__main__":
    unittest.main()
