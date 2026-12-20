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
                files = [a for a in gate.command() if a.endswith((".py", ".sh", ".cjs")) and "*" not in a]
                self.assertTrue(files or "unittest" in gate.command(), gate.command())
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


if __name__ == "__main__":
    unittest.main()
