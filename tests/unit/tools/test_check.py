#!/usr/bin/env python3
"""Unit tests for tools/check.py: what counts as a failure, and that CI runs the same list.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_check.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_check():
    spec = importlib.util.spec_from_file_location("repo_check", REPO_ROOT / "tools" / "check.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


check = _load_check()

REGISTRY_CLEAN = "checked\tproduction/epics\t108\nduplicate\t0\ntr_unknown\t0\npath_missing\t0\nstatus\t0\nlayout\t0\n"


def _l10n_report(*rules: str) -> str:
    violations = [{"gate": "g", "rule": rule, "location": "here", "message": "m"} for rule in rules]
    return json.dumps({"violations": violations})


class JudgeTest(unittest.TestCase):
    def test_registry_zero_counts_pass(self) -> None:
        self.assertEqual(check.judge_registry(0, REGISTRY_CLEAN), (check.PASS, ""))

    def test_registry_any_count_fails_although_the_script_exits_0(self) -> None:
        status, note = check.judge_registry(0, REGISTRY_CLEAN.replace("path_missing\t0", "path_missing\t3"))
        self.assertEqual((status, note), (check.FAIL, "path_missing 3"))

    def test_registry_missing_count_fails(self) -> None:
        self.assertEqual(check.judge_registry(0, REGISTRY_CLEAN.replace("layout\t0\n", ""))[0], check.FAIL)

    def test_l10n_forgives_only_the_gitignored_export_presets(self) -> None:
        with mock.patch.object(check, "ROOT", pathlib.Path("no-such-checkout")):
            self.assertEqual(check.judge_l10n(1, _l10n_report("EXPORT_PRESETS_MISSING"))[0], check.PASS)
            self.assertEqual(check.judge_l10n(1, _l10n_report("EXPORT_PRESETS_MISSING", "PO_EMPTY_MSGSTR"))[0], check.FAIL)

    def test_l10n_without_a_report_fails(self) -> None:
        self.assertEqual(check.judge_l10n(0, "Traceback (most recent call last):")[0], check.FAIL)
        status, note = check.judge_l10n(2, "error: invalid args")
        self.assertEqual(status, check.FAIL)
        self.assertIn("exit 2", note)

    def test_l10n_extracts_json_from_noisy_output_and_respects_nonzero_exit(self) -> None:
        noisy = "WARNING: something {unrelated}\n" + _l10n_report() + "\ntrailing log line\n"
        self.assertEqual(check.judge_l10n(0, noisy)[0], check.PASS)
        # Non-zero exit with zero violations (nothing ignored) must fail.
        self.assertEqual(check.judge_l10n(2, _l10n_report())[0], check.FAIL)

    def test_native_smoke_exit_2_skips_locally_and_fails_in_ci(self) -> None:
        gate = next(g for g in check.GATES if g.name == "native_smoke")
        fake_proc = subprocess.CompletedProcess(
            args=["python", "tools/qa/native_smoke.py"],
            returncode=2,
            stdout=b"native_smoke: g++ not found on PATH\n",
        )
        with tempfile.TemporaryDirectory(prefix="chk_smoke_") as tmp, \
                mock.patch.object(check, "LOG_DIR", pathlib.Path(tmp)), \
                mock.patch.object(check.subprocess, "run", return_value=fake_proc):
            local_res = check.run_gate(gate, ci=False)
            ci_res = check.run_gate(gate, ci=True)
        self.assertEqual(local_res.status, check.SKIP)
        self.assertIn("g++ not found", local_res.note)
        self.assertEqual(ci_res.status, check.FAIL)
        self.assertIn("g++ not found", ci_res.note)


class RunGateTest(unittest.TestCase):
    def test_missing_tool_skips_here_and_fails_in_ci(self) -> None:
        def command() -> list[str]:
            raise check.CannotRun("node not found")

        gate = check.Gate("x", "", command)
        self.assertEqual(check.run_gate(gate, ci=False).status, check.SKIP)
        self.assertEqual(check.run_gate(gate, ci=True).status, check.FAIL)


class GateListTest(unittest.TestCase):
    def test_every_gate_names_files_that_exist(self) -> None:
        for gate in check.GATES:
            with self.subTest(gate=gate.name), mock.patch.object(check, "bash_path", return_value="bash"), \
                    mock.patch.object(check.shutil, "which", return_value="node"):
                cmds = [gate.command()]
                if gate.ci_command is not None:
                    cmds.append(gate.ci_command())
                for cmd in cmds:
                    files = [a for a in cmd if a.endswith((".py", ".sh", ".cjs")) and "*" not in a]
                    self.assertTrue(files or "unittest" in cmd, cmd)
                    for name in files:
                        self.assertTrue((REPO_ROOT / name).is_file(), name)

    def test_gate_names_are_unique_and_fit_column_width(self) -> None:
        names = [gate.name for gate in check.GATES]
        self.assertEqual(len(names), len(set(names)), "duplicate gate names in GATES")
        for name in names:
            self.assertLess(len(name), 15, f"gate name {name!r} would run into the next column in --list/status output")

    def test_workflow_qa_gates_are_registered_for_ci(self) -> None:
        by_name = {gate.name: gate for gate in check.GATES}
        # combat_library is deduped because exported_data already runs export_combat_library.py --check.
        self.assertNotIn("combat_library", by_name)
        expected = {
            "code_map": ("tools/qa/validate_code_map.py", "--check"),
            "file_sizes": ("tools/qa/check_file_sizes.py", "--check"),
            "cli_flags": ("tools/qa/export_cli_flags.py", "--check"),
            "exported_data": ("tools/qa/check_exported_data.py", "--check"),
            "data_refs": ("tools/qa/check_data_refs.py", "--check"),
        }
        for name, (script, flag) in expected.items():
            with self.subTest(gate=name):
                self.assertIn(name, by_name)
                gate = by_name[name]
                self.assertEqual(gate.local_only, "", f"{name} must run in CI as well as locally")
                cmd = gate.command()
                self.assertIn(script, cmd)
                self.assertIn(flag, cmd)

    def test_ci_runs_this_list(self) -> None:
        workflow = (REPO_ROOT / ".github" / "workflows" / "tests.yml").read_text(encoding="utf-8")
        self.assertIn("python3 -I tools/check.py --ci", workflow)

    def test_file_sizes_runs_check_monotonic_in_ci_only(self) -> None:
        gate = next(g for g in check.GATES if g.name == "file_sizes")
        self.assertIsNotNone(gate.ci_command)
        self.assertIn("--check-monotonic", gate.ci_command())

        seen_local: list[list[str]] = []
        seen_ci: list[list[str]] = []

        def fake_local(cmd, **kwargs):
            seen_local.append(list(cmd))
            return subprocess.CompletedProcess(args=cmd, returncode=0, stdout=b"check_file_sizes: PASS\n")

        def fake_ci_pass(cmd, **kwargs):
            seen_ci.append(list(cmd))
            return subprocess.CompletedProcess(args=cmd, returncode=0, stdout=b"ok\n")

        def fake_ci_mono_fail(cmd, **kwargs):
            rc = 1 if "--check-monotonic" in cmd else 0
            out = b"FAIL: baseline limit raised\n" if rc else b"check_file_sizes: PASS\n"
            return subprocess.CompletedProcess(args=cmd, returncode=rc, stdout=out)

        with tempfile.TemporaryDirectory(prefix="chk_fs_") as tmp, \
                mock.patch.object(check, "LOG_DIR", pathlib.Path(tmp)):
            with mock.patch.object(check.subprocess, "run", side_effect=fake_local):
                res_local = check.run_gate(gate, ci=False)
            self.assertEqual(res_local.status, check.PASS)
            self.assertEqual(len(seen_local), 1)
            self.assertIn("--check", seen_local[0])
            self.assertNotIn("--check-monotonic", seen_local[0])

            with mock.patch.object(check.subprocess, "run", side_effect=fake_ci_pass):
                res_ci = check.run_gate(gate, ci=True)
            self.assertEqual(res_ci.status, check.PASS)
            self.assertEqual(len(seen_ci), 2)
            self.assertIn("--check", seen_ci[0])
            self.assertIn("--check-monotonic", seen_ci[1])

            with mock.patch.object(check.subprocess, "run", side_effect=fake_ci_mono_fail):
                res_fail = check.run_gate(gate, ci=True)
            self.assertEqual(res_fail.status, check.FAIL)
            self.assertIn("FAIL: baseline limit raised", res_fail.output)


class LazyCombatLibraryTest(unittest.TestCase):
    def test_skips_build_when_no_combat_gate_selected(self) -> None:
        non_combat = [g for g in check.GATES if g.name == "file_sizes"]
        with mock.patch.dict(sys.modules, {"_native_bridge": mock.MagicMock()}):
            err = check.ensure_combat_library(non_combat)
            self.assertIsNone(err)
            sys.modules["_native_bridge"]._autobuild.assert_not_called()

    def test_respects_fc_no_autobuild_env(self) -> None:
        combat = [g for g in check.GATES if g.name == "combat_engine"]
        fake_bridge = mock.MagicMock()
        fake_bridge._needs_build.return_value = True
        with mock.patch.dict(os.environ, {"FC_NO_AUTOBUILD": "1"}), \
                mock.patch.dict(sys.modules, {"_native_bridge": fake_bridge}):
            err = check.ensure_combat_library(combat)
            self.assertIsNone(err)
            fake_bridge._autobuild.assert_not_called()

    def test_catches_build_error_and_json_stays_valid(self) -> None:
        fake_bridge = mock.MagicMock()
        fake_bridge._lib_path.return_value = "bin/windows/fight_core_py.dll"
        fake_bridge._needs_build.return_value = True
        fake_bridge._autobuild.side_effect = RuntimeError("g++ missing for combat_lib")
        env_clean = {k: v for k, v in os.environ.items() if k != "FC_NO_AUTOBUILD"}
        buf = io.StringIO()
        with tempfile.TemporaryDirectory(prefix="chk_json_") as tmp, \
                mock.patch.dict(os.environ, env_clean, clear=True), \
                mock.patch.dict(sys.modules, {"_native_bridge": fake_bridge}), \
                mock.patch.object(check, "LOG_DIR", pathlib.Path(tmp)), \
                mock.patch.object(sys, "argv", ["check.py", "--only", "combat_engine", "--json"]), \
                contextlib.redirect_stdout(buf), \
                contextlib.redirect_stderr(io.StringIO()):
            code = check.main()
        self.assertEqual(code, 1)
        payload = json.loads(buf.getvalue())
        self.assertFalse(payload["ok"])
        self.assertEqual(len(payload["gates"]), 1)
        self.assertEqual(payload["gates"][0]["name"], "combat_engine")
        self.assertEqual(payload["gates"][0]["status"], check.FAIL)
        self.assertIn("g++ missing for combat_lib", payload["gates"][0]["note"])


class ScriptsCheckTest(unittest.TestCase):
    def test_unsetup_worktree_detected_via_missing_extension_list(self) -> None:
        with tempfile.TemporaryDirectory(prefix="chk_wt_") as tmp:
            root = pathlib.Path(tmp)
            # Tracked CLASS_CACHE exists, but untracked extension_list.cfg is missing!
            class_cache = root / ".godot" / "global_script_class_cache.cfg"
            class_cache.parent.mkdir(parents=True)
            class_cache.write_text("list=[]\n", encoding="utf-8")
            ext_list = root / ".godot" / "extension_list.cfg"

            with mock.patch.object(check, "ROOT", root), \
                    mock.patch.object(check, "CLASS_CACHE", class_cache), \
                    mock.patch.object(check, "EXTENSION_LIST", ext_list), \
                    mock.patch.object(check, "changed_files", return_value=["src/foo.gd"]):
                local_res = check.run_script_check("", ci=False)
                ci_res = check.run_script_check("", ci=True)
            self.assertEqual(local_res.status, check.SKIP)
            self.assertIn("extension_list.cfg", local_res.note)
            self.assertIn("setup_worktree.py", local_res.note)
            self.assertEqual(ci_res.status, check.FAIL)

    def test_detects_new_and_moved_class_names(self) -> None:
        cache_text = (
            'list=[{\n'
            '"base": &"RefCounted",\n'
            '"class": &"ExistingClass",\n'
            '"path": "res://src/old/existing.gd"\n'
            '}, {\n'
            '"base": &"RefCounted",\n'
            '"class": &"StableClass",\n'
            '"path": "res://src/stable.gd"\n'
            '}]\n'
        )
        with tempfile.TemporaryDirectory(prefix="chk_cls_") as tmp:
            root = pathlib.Path(tmp)
            (root / "src" / "new").mkdir(parents=True)
            (root / "src" / "stable.gd").write_text("class_name StableClass\nextends RefCounted\n", encoding="utf-8")
            (root / "src" / "new" / "existing.gd").write_text("class_name ExistingClass\nextends RefCounted\n", encoding="utf-8")
            (root / "src" / "new" / "brand_new.gd").write_text("class_name BrandNew\nextends RefCounted\n", encoding="utf-8")

            self.assertEqual(check.needs_class_cache_refresh(["src/stable.gd"], root, cache_text), [])
            stale = check.needs_class_cache_refresh(
                ["src/stable.gd", "src/new/existing.gd", "src/new/brand_new.gd"], root, cache_text
            )
            self.assertEqual(stale, ["ExistingClass", "BrandNew"])

    def test_missing_godot_returns_valid_json_without_traceback(self) -> None:
        with tempfile.TemporaryDirectory(prefix="chk_nogodot_") as tmp:
            root = pathlib.Path(tmp)
            (root / ".godot").mkdir()
            ext_list = root / ".godot" / "extension_list.cfg"
            class_cache = root / ".godot" / "global_script_class_cache.cfg"
            ext_list.write_text("res://bin/fight_core.gdextension\n", encoding="utf-8")
            class_cache.write_text("list=[]\n", encoding="utf-8")
            fake_runner = mock.MagicMock()
            fake_runner.resolve_godot_console.return_value = str(root / "no-such-godot.exe")
            log_file = root / "run_log.jsonl"
            buf = io.StringIO()

            with mock.patch.object(check, "ROOT", root), \
                    mock.patch.object(check, "LOG_DIR", root / "logs"), \
                    mock.patch.object(check, "EXTENSION_LIST", ext_list), \
                    mock.patch.object(check, "CLASS_CACHE", class_cache), \
                    mock.patch.object(check, "load_runner", return_value=fake_runner), \
                    mock.patch.object(check, "changed_files", return_value=["src/foo.gd"]), \
                    mock.patch.object(check, "GATES", []), \
                    mock.patch.object(
                        sys, "argv", ["check.py", "--scripts", "--json", "--log", str(log_file)]
                    ), \
                    contextlib.redirect_stdout(buf):
                code = check.main()
            self.assertEqual(code, 0)  # local SKIP
            payload = json.loads(buf.getvalue())
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["gates"][0]["name"], "scripts")
            self.assertEqual(payload["gates"][0]["status"], check.SKIP)
            self.assertIn("Godot console not found", payload["gates"][0]["note"])
            # Also verify --log wrote a schema-valid ttd.run_log.v1 JSONL file.
            run_log_mod = check.load_run_log()
            val = run_log_mod.validate_log_file(log_file)
            self.assertTrue(val["ok"], msg=str(val["errors"]))

    def test_junctioned_import_uses_isolated_env_and_fails_on_import_error(self) -> None:
        with tempfile.TemporaryDirectory(prefix="chk_imp_") as tmp:
            root = pathlib.Path(tmp)
            (root / ".godot").mkdir()
            (root / "src").mkdir()
            ext_list = root / ".godot" / "extension_list.cfg"
            class_cache = root / ".godot" / "global_script_class_cache.cfg"
            ext_list.write_text("res://bin/fight_core.gdextension\n", encoding="utf-8")
            class_cache.write_text("list=[]\n", encoding="utf-8")
            (root / "src" / "new_cls.gd").write_text("class_name BrandNewClass\nextends RefCounted\n", encoding="utf-8")
            fake_godot = root / "godot.exe"
            fake_godot.write_bytes(b"FAKE")
            fake_runner = mock.MagicMock()
            fake_runner.resolve_godot_console.return_value = str(fake_godot)

            iso_dir = root / "iso_appdata"
            fake_sw = mock.MagicMock()
            fake_sw.is_junction_or_symlink.return_value = True
            fake_sw.isolated_editor_env.return_value = {
                "APPDATA": str(iso_dir / "roaming"),
                "LOCALAPPDATA": str(iso_dir / "local"),
            }
            seen_env: dict[str, str] = {}

            def fake_subproc(cmd, **kwargs):
                seen_env.update(kwargs.get("env") or {})
                return subprocess.CompletedProcess(args=cmd, returncode=1, stdout=b"import error\n")

            with mock.patch.object(check, "ROOT", root), \
                    mock.patch.object(check, "LOG_DIR", root / "logs"), \
                    mock.patch.object(check, "EXTENSION_LIST", ext_list), \
                    mock.patch.object(check, "CLASS_CACHE", class_cache), \
                    mock.patch.object(check, "IMPORTED_DIR", root / ".godot" / "imported"), \
                    mock.patch.object(check, "load_runner", return_value=fake_runner), \
                    mock.patch.object(check, "load_setup_worktree", return_value=fake_sw), \
                    mock.patch.object(check, "changed_files", return_value=["src/new_cls.gd"]), \
                    mock.patch.object(check.subprocess, "run", side_effect=fake_subproc):
                res = check.run_script_check("", ci=False)

            self.assertEqual(res.status, check.FAIL)
            self.assertIn("--import failed (exit 1)", res.note)
            self.assertEqual(seen_env.get("APPDATA"), str(iso_dir / "roaming"))
            self.assertEqual(seen_env.get("LOCALAPPDATA"), str(iso_dir / "local"))

    def _make_rdep_fixture(self, root: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path, pathlib.Path]:
        (root / ".godot").mkdir()
        (root / "src").mkdir()
        (root / "tools").mkdir()
        (root / "tests" / "unit").mkdir(parents=True)
        ext_list = root / ".godot" / "extension_list.cfg"
        class_cache = root / ".godot" / "global_script_class_cache.cfg"
        ext_list.write_text("res://bin/fight_core.gdextension\n", encoding="utf-8")
        class_cache.write_text(
            'list=[{"base": &"RefCounted", "class": &"BaseThing", "path": "res://src/base.gd"}, '
            '{"base": &"BaseThing", "class": &"CallerThing", "path": "res://src/caller.gd"}]\n',
            encoding="utf-8",
        )
        (root / "src" / "base.gd").write_text(
            "class_name BaseThing\nextends RefCounted\nfunc ping() -> int:\n\treturn 1\n",
            encoding="utf-8",
        )
        (root / "src" / "caller.gd").write_text(
            "class_name CallerThing\nextends BaseThing\nfunc run() -> int:\n\treturn ping()\n",
            encoding="utf-8",
        )
        (root / "src" / "transitive.gd").write_text(
            "extends RefCounted\nvar c: CallerThing\n",
            encoding="utf-8",
        )
        (root / "tools" / "helper.gd").write_text(
            'extends SceneTree\nconst BASE = preload("res://src/base.gd")\n',
            encoding="utf-8",
        )
        (root / "tests" / "unit" / "base_test.gd").write_text(
            "extends GdUnitTestSuite\nvar b: BaseThing\n",
            encoding="utf-8",
        )
        fake_godot = root / "godot.exe"
        fake_godot.write_bytes(b"FAKE")
        return ext_list, class_cache, fake_godot

    def test_script_check_expands_direct_rdeps_and_respects_direct_only(self) -> None:
        with tempfile.TemporaryDirectory(prefix="chk_rdep_") as tmp:
            root = pathlib.Path(tmp)
            ext_list, class_cache, fake_godot = self._make_rdep_fixture(root)
            fake_runner = mock.MagicMock()
            fake_runner.resolve_godot_console.return_value = str(fake_godot)

            seen_batches: list[list[str]] = []

            def fake_subproc(cmd, **kwargs):
                idx = cmd.index("--")
                paths = list(cmd[idx + 1 :])
                seen_batches.append(paths)
                stdout = "".join(f"ok: {p}\n" for p in paths).encode("utf-8")
                return subprocess.CompletedProcess(args=cmd, returncode=0, stdout=stdout)

            with mock.patch.object(check, "ROOT", root), \
                    mock.patch.object(check, "LOG_DIR", root / "logs"), \
                    mock.patch.object(check, "EXTENSION_LIST", ext_list), \
                    mock.patch.object(check, "CLASS_CACHE", class_cache), \
                    mock.patch.object(check, "load_runner", return_value=fake_runner), \
                    mock.patch.object(check, "changed_files", return_value=["src/base.gd"]), \
                    mock.patch.object(check.subprocess, "run", side_effect=fake_subproc):
                res_expanded = check.run_script_check("", ci=False)
                self.assertEqual(res_expanded.status, check.PASS)
                self.assertEqual(res_expanded.note, "1 changed + 2 rdep scripts load")
                self.assertEqual(
                    seen_batches[0],
                    ["res://src/base.gd", "res://src/caller.gd", "res://tools/helper.gd"],
                )

                # --scripts-direct-only via direct_only=True disables rdep expansion.
                seen_batches.clear()
                res_direct = check.run_script_check("", ci=False, direct_only=True)
                self.assertEqual(res_direct.status, check.PASS)
                self.assertIn("direct-only", res_direct.note)
                self.assertEqual(seen_batches[0], ["res://src/base.gd"])

                # Verify CLI flag --scripts-direct-only threads through main().
                seen_batches.clear()
                buf = io.StringIO()
                with mock.patch.object(check, "GATES", []), \
                        mock.patch.object(sys, "argv", ["check.py", "--scripts", "--scripts-direct-only", "--json"]), \
                        contextlib.redirect_stdout(buf):
                    code = check.main()
                self.assertEqual(code, 0)
                self.assertEqual(seen_batches[0], ["res://src/base.gd"])
                payload = json.loads(buf.getvalue())
                self.assertIn("direct-only", payload["gates"][0]["note"])

    def test_script_check_caps_rdeps_by_directness_and_degrades_on_gd_index_error(self) -> None:
        with tempfile.TemporaryDirectory(prefix="chk_rdep_cap_") as tmp:
            root = pathlib.Path(tmp)
            ext_list, class_cache, fake_godot = self._make_rdep_fixture(root)
            (root / "src" / "ref_only.gd").write_text(
                "extends RefCounted\nvar b: BaseThing\n",
                encoding="utf-8",
            )
            # Capped to 2: extends (src/caller.gd) + preload (tools/helper.gd) beat class_ref (src/ref_only.gd).
            rdeps, truncated, warning = check.expand_script_rdeps(["src/base.gd"], root, max_extra=2)
            self.assertIsNone(warning)
            self.assertEqual(rdeps, ["src/caller.gd", "tools/helper.gd"])
            self.assertEqual(truncated, 1)

            # If gd_index fails, run_script_check degrades gracefully to changed scripts with a note.
            fake_runner = mock.MagicMock()
            fake_runner.resolve_godot_console.return_value = str(fake_godot)

            def fake_subproc(cmd, **kwargs):
                idx = cmd.index("--")
                paths = list(cmd[idx + 1 :])
                stdout = "".join(f"ok: {p}\n" for p in paths).encode("utf-8")
                return subprocess.CompletedProcess(args=cmd, returncode=0, stdout=stdout)

            with mock.patch.object(check, "ROOT", root), \
                    mock.patch.object(check, "LOG_DIR", root / "logs"), \
                    mock.patch.object(check, "EXTENSION_LIST", ext_list), \
                    mock.patch.object(check, "CLASS_CACHE", class_cache), \
                    mock.patch.object(check, "load_runner", return_value=fake_runner), \
                    mock.patch.object(check, "load_gd_index", side_effect=RuntimeError("index corrupted")), \
                    mock.patch.object(check, "changed_files", return_value=["src/base.gd"]), \
                    mock.patch.object(check.subprocess, "run", side_effect=fake_subproc):
                res = check.run_script_check("", ci=False)
            self.assertEqual(res.status, check.PASS)
            self.assertIn("rdep expansion skipped", res.note)
            self.assertIn("index corrupted", res.note)


if __name__ == "__main__":
    unittest.main()
