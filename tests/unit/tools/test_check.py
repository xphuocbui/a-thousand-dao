#!/usr/bin/env python3
"""Unit tests for tools/check.py: what counts as a failure, and that CI runs the same list.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_check.py -v``
"""

from __future__ import annotations

import importlib.util
import json
import pathlib
import sys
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

    def test_ci_runs_this_list(self) -> None:
        workflow = (REPO_ROOT / ".github" / "workflows" / "tests.yml").read_text(encoding="utf-8")
        self.assertIn("python3 -I tools/check.py --ci", workflow)


if __name__ == "__main__":
    unittest.main()
