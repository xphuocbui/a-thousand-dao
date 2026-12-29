"""Regression tests for the T-115 controlled-text-input lint in `v2/tools/v2_check.py` `gate_banned()`."""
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


class ControlledTextInputLintTests(unittest.TestCase):
    def _lines(self, source: str) -> list[int]:
        return [int(hit.split(":")[1]) for hit in v2_check.scan_controlled_text_inputs("x.tsx", source)]

    def test_rejects_controlled_text_entries(self) -> None:
        for source in (
            '<input type="text" value={x} />',
            "<input type='search' value={x}>",
            "<input value={x} />",
            "<input\n  value = {x}\n  type={\"text\"}\n/>",
            '<input type="email" value={x} />',
            "<input type={kind} value={x} />",
            '<input value="fixed" />',
            "<input {...{ value: x }} />",
            "<input {...{ value }} />",
            "<textarea value={x} />",
            '<input onChange={(e) => a > b && set(`${e.target.value}}`)} value={x} />',
            '<input onKeyDown={(e) => e.key.replace(/["`}]/g, "")} value={x} />',
            "<input /* type=\"number\" */ value={x} />",
            "<p>Don't stop</p><input value={x} />",
            'createElement("input", { type: "text", value: x })',
            "React.createElement('textarea', { value })",
        ):
            with self.subTest(source=source):
                self.assertEqual(self._lines(source), [1])

    def test_accepts_safe_inputs(self) -> None:
        for source in (
            '<input type="number" value={x} />',
            '<input type={"range"} value={x} />',
            '<input type="checkbox" checked={x} /><Foo value={x} />',
            '<input type="text" defaultValue={x} onChange={(e) => set({ value: e.target.value })} />',
            '<input data-value={x} />',
            "<UncontrolledTextInput syncValue={x} onRawInput={setX} />",
            " * `<input value={state}>` is banned",
            "// <input value={x} />",
            "{/* <input value={x} /> */}",
            'createElement("input", { type: "range", value: x })',
            'createElement("input", { defaultValue: x, onChange: () => f({ value: 1 }) })',
        ):
            with self.subTest(source=source):
                self.assertEqual(self._lines(source), [])

    def test_waiver_needs_a_reason_and_covers_only_its_own_tag(self) -> None:
        tag = '<input type="text" value={x} />'
        self.assertEqual(self._lines("{/* IME-WAIVER: read-only share code */}\n" + tag), [])
        self.assertEqual(self._lines('<input\n  // IME-WAIVER: read-only share code\n  value={x}\n/>'), [])
        self.assertEqual(self._lines("{/* IME-WAIVER: */}\n" + tag), [2])
        self.assertEqual(self._lines("{/* IME-WAIVER: read-only */}\n" + tag + "\n" + tag), [3])

    def test_gate_banned_enforces_it_in_web_src_only(self) -> None:
        bad = 'export const A = () => <input type="text" value={x} />;\n'
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            for rel in ("src/ui/a.tsx", "src/ui/a.test.tsx", "tests/helpers/a.tsx"):
                full = root / "v2/apps/web" / rel
                full.parent.mkdir(parents=True, exist_ok=True)
                full.write_text(bad, encoding="utf-8", newline="\n")
            files = [p for p in root.rglob("*.tsx")]
            with (
                mock.patch.object(v2_check, "REPO_ROOT", root),
                mock.patch.object(v2_check, "_iter_v2_files", lambda: files),
            ):
                result = v2_check.gate_banned()
        self.assertEqual(result.status, v2_check.FAIL)
        self.assertEqual(len(result.errors), 1)
        self.assertTrue(result.errors[0].startswith("v2/apps/web/src/ui/a.tsx:1: banned controlled text"))


if __name__ == "__main__":
    unittest.main()
