"""Unit tests for read-only `gate_ts_rs_drift` in `v2/tools/v2_check.py` (`T-128` / `RC-089`)."""
from __future__ import annotations

import os
import pathlib
import shutil
import sys
import tempfile
import unittest
from unittest import mock

TOOLS_DIR = pathlib.Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import v2_check  # noqa: E402

REAL_FIX_SCRIPT = (
    pathlib.Path(__file__).resolve().parents[2]
    / "packages"
    / "bridge-types"
    / "scripts"
    / "fix_generated_extensions.mjs"
)


def _setup_fake_repo(root: pathlib.Path, tracked_files: dict[str, str]) -> pathlib.Path:
    gen_dir = root / "v2" / "packages" / "bridge-types" / "src" / "generated"
    scripts_dir = root / "v2" / "packages" / "bridge-types" / "scripts"
    gen_dir.mkdir(parents=True, exist_ok=True)
    scripts_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(REAL_FIX_SCRIPT, scripts_dir / "fix_generated_extensions.mjs")
    for name, body in tracked_files.items():
        (gen_dir / name).write_text(body, encoding="utf-8", newline="\n")
    return gen_dir


class V2CheckTsRsDriftTests(unittest.TestCase):
    def _run_drift(
        self,
        repo_root: pathlib.Path,
        exported_raw: dict[str, str],
        untracked: list[str] | None = None,
    ) -> tuple[v2_check.GateResult, list[dict[str, str]]]:
        v2_root = repo_root / "v2"
        bridge_dir = v2_root / "packages" / "bridge-types"
        seen_envs: list[dict[str, str]] = []
        real_run_cmd = v2_check._run_cmd

        def fake_run_cmd(name, cmd, cwd, missing_msg=None, env=None):
            if cmd and cmd[0] == "cargo":
                seen_envs.append(dict(env or {}))
                export_dir = pathlib.Path(env["TS_RS_EXPORT_DIR"])
                export_dir.mkdir(parents=True, exist_ok=True)
                for fname, content in exported_raw.items():
                    (export_dir / fname).write_text(content, encoding="utf-8", newline="\n")
                return v2_check.GateResult(name, v2_check.PASS, 0.01, "ok")
            return real_run_cmd(name, cmd, cwd, missing_msg=missing_msg, env=env)

        with (
            mock.patch.object(v2_check, "REPO_ROOT", repo_root),
            mock.patch.object(v2_check, "V2_ROOT", v2_root),
            mock.patch.object(v2_check, "BRIDGE_TYPES_DIR", bridge_dir),
            mock.patch.object(
                v2_check,
                "_require_tool",
                side_effect=lambda tool, name, ci: (tool if tool == "cargo" else shutil.which("node"), None),
            ),
            mock.patch.object(v2_check, "_run_cmd", side_effect=fake_run_cmd),
            mock.patch.object(v2_check, "_git_lines", return_value=(0, untracked or [], "")),
        ):
            return v2_check.gate_ts_rs_drift(ci=True), seen_envs

    def test_pass_is_read_only_and_exports_to_tempdir(self) -> None:
        raw_ts = 'import type { Foo } from "./Foo";\nexport type Bar = { foo: Foo };\n'
        fixed_ts = 'import type { Foo } from "./Foo.js";\nexport type Bar = { foo: Foo };\n'
        with tempfile.TemporaryDirectory(prefix="ttd_drift_pass_") as tmp:
            root = pathlib.Path(tmp)
            gen_dir = _setup_fake_repo(root, {"Bar.ts": fixed_ts, "Foo.ts": "export type Foo = string;\n"})
            before_bytes = (gen_dir / "Bar.ts").read_bytes()

            res, seen_envs = self._run_drift(
                root,
                {"Bar.ts": raw_ts, "Foo.ts": "export type Foo = string;\n"},
            )
            self.assertEqual(res.status, v2_check.PASS, msg=f"{res.note} | {res.errors}")
            self.assertEqual(len(seen_envs), 1)
            self.assertNotIn(str(gen_dir), seen_envs[0]["TS_RS_EXPORT_DIR"])
            self.assertEqual((gen_dir / "Bar.ts").read_bytes(), before_bytes)

    def test_strips_ambient_ts_rs_env_vars(self) -> None:
        raw_ts = 'export type Foo = string;\n'
        with tempfile.TemporaryDirectory(prefix="ttd_drift_env_") as tmp:
            root = pathlib.Path(tmp)
            _setup_fake_repo(root, {"Foo.ts": raw_ts})
            with mock.patch.dict(
                os.environ,
                {
                    "TS_RS_IMPORT_EXTENSION": "ts",
                    "TS_RS_USE_V11_HASHMAP": "1",
                    "TS_RS_LARGE_INT": "bigint",
                },
                clear=False,
            ):
                res, seen_envs = self._run_drift(root, {"Foo.ts": raw_ts})
            self.assertEqual(res.status, v2_check.PASS, msg=f"{res.note} | {res.errors}")
            self.assertEqual(len(seen_envs), 1)
            self.assertNotIn("TS_RS_IMPORT_EXTENSION", seen_envs[0])
            self.assertNotIn("TS_RS_USE_V11_HASHMAP", seen_envs[0])
            self.assertEqual(seen_envs[0]["TS_RS_LARGE_INT"], "number")

    def test_detects_missing_js_extension_and_drifted_files_without_mutating(self) -> None:
        raw_ts = 'import type { Foo } from "./Foo";\nexport type Bar = { foo: Foo };\n'
        with tempfile.TemporaryDirectory(prefix="ttd_drift_fail_") as tmp:
            root = pathlib.Path(tmp)
            # Tracked Bar.ts forgot `.js` extension and has an extra stale file.
            gen_dir = _setup_fake_repo(root, {"Bar.ts": raw_ts, "Stale.ts": "export type Stale = number;\n"})
            before_bar = (gen_dir / "Bar.ts").read_bytes()

            res, _ = self._run_drift(
                root,
                {"Bar.ts": raw_ts, "Foo.ts": "export type Foo = string;\n"},
            )
            self.assertEqual(res.status, v2_check.FAIL)
            self.assertIn("TS_RS_EXPORT_DIR=packages/bridge-types/src/generated", res.note)
            self.assertIn("fix_generated_extensions.mjs", res.note)
            self.assertTrue(any("missing generated binding" in e and "Foo.ts" in e for e in res.errors), msg=res.errors)
            self.assertTrue(any("stale/extra generated binding" in e and "Stale.ts" in e for e in res.errors), msg=res.errors)
            self.assertTrue(any("drifted generated binding" in e and "Bar.ts" in e for e in res.errors), msg=res.errors)
            # Working tree must remain untouched.
            self.assertEqual((gen_dir / "Bar.ts").read_bytes(), before_bar)
            self.assertTrue((gen_dir / "Stale.ts").is_file())

    def test_detects_untracked_generated_binding_without_mutating(self) -> None:
        raw_ts = "export type Foo = string;\n"
        with tempfile.TemporaryDirectory(prefix="ttd_drift_untracked_") as tmp:
            root = pathlib.Path(tmp)
            gen_dir = _setup_fake_repo(root, {"Foo.ts": raw_ts})
            orphan_rel = "v2/packages/bridge-types/src/generated/Orphan.ts"
            res, _ = self._run_drift(root, {"Foo.ts": raw_ts}, untracked=[orphan_rel])
            self.assertEqual(res.status, v2_check.FAIL)
            self.assertTrue(
                any("untracked generated binding" in e and orphan_rel in e for e in res.errors),
                msg=res.errors,
            )
            self.assertEqual((gen_dir / "Foo.ts").read_text(encoding="utf-8"), raw_ts)

    def test_crate_bindings_exempt_for_sim_core_and_sim_api_in_sizes_and_banned(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_bindings_exempt_") as tmp:
            root = pathlib.Path(tmp)
            v2_root = root / "v2"
            for rel in (
                "v2/crates/sim-api/bindings/Command.ts",
                "v2/crates/sim-core/bindings/Breakdown.ts",
            ):
                p = root / rel
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text("// @ts-ignore\n" + "export const x = (1 as any);\n" * 800, encoding="utf-8", newline="\n")
            real_iter = v2_check._iter_v2_files
            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "V2_ROOT", v2_root),
                mock.patch.object(v2_check, "_iter_v2_files", lambda root=v2_root: real_iter(root)),
            ):
                sizes_res = v2_check.gate_sizes()
                banned_res = v2_check.gate_banned()
            self.assertEqual(sizes_res.status, v2_check.PASS, msg=sizes_res.errors)
            self.assertEqual(banned_res.status, v2_check.PASS, msg=banned_res.errors)


if __name__ == "__main__":
    unittest.main()
