#!/usr/bin/env python3
"""Unit tests for tools/qa/export_cli_flags.py."""

from __future__ import annotations

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
MODULE_PATH = REPO_ROOT / "tools" / "qa" / "export_cli_flags.py"


def _load_module():
    spec = importlib.util.spec_from_file_location("export_cli_flags", MODULE_PATH)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    import sys

    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


MOD = _load_module()


class ExportCliFlagsExtractionTests(unittest.TestCase):
    def test_extracts_all_common_gdscript_flag_patterns(self) -> None:
        src = """extends SceneTree
## --alpha controls alpha tuning for probes.
## --beta <id> chooses beta preset.

const WORKER_FLAG := "--worker-mode"
const PREFIX_ARG := "--backend="

func parse_args(args: PackedStringArray) -> void:
    # Comment mentioning --not-a-flag should be ignored.
    if args.has("--quiet-run"):
        pass
    var idx: int = args.find("--seed")
    if idx != -1:
        var s := args[idx + 1]
    for a in args:
        if a.begins_with("--foo="):
            pass
        elif a == "--bar":
            pass
        elif a in ["--stay-open", "--repl"]:
            pass
        match a:
            "--quick":
                pass
            "--target":
                var x = val.strip_edges()
    var b := _arg(args, "--beta", "default_b")
    var c := _has_flag("--alpha")
    printerr("--printed-only: missing value")
"""
        occs = MOD.extract_flags_from_source(src, "tools/balance/sample.gd")
        by_flag = {o.flag: o for o in occs}

        self.assertNotIn("--not-a-flag", by_flag)
        self.assertNotIn("--printed-only", by_flag)

        expected_flags = {
            "--worker-mode",
            "--backend",
            "--quiet-run",
            "--seed",
            "--foo",
            "--bar",
            "--stay-open",
            "--repl",
            "--quick",
            "--target",
            "--beta",
            "--alpha",
        }
        self.assertEqual(set(by_flag.keys()), expected_flags)

        self.assertTrue(by_flag["--foo"].takes_value)
        self.assertTrue(by_flag["--foo"].equals_form)
        self.assertTrue(by_flag["--backend"].takes_value)
        self.assertTrue(by_flag["--seed"].takes_value)
        self.assertTrue(by_flag["--target"].takes_value)
        self.assertFalse(by_flag["--quick"].takes_value)
        self.assertFalse(by_flag["--alpha"].takes_value)
        self.assertEqual(by_flag["--beta"].default, '"default_b"')
        self.assertIn("alpha tuning", by_flag["--alpha"].description)
        self.assertIn("beta preset", by_flag["--beta"].description)

    def test_ignores_engine_spawn_flags_and_shell_continuations(self) -> None:
        src = """extends RefCounted
## Example:
## --out production/qa/out \\
## --seed 42 --turns 10

func launch() -> void:
    var argv := PackedStringArray(["--headless", "--path"])
    if argv.has("--headless") or argv.has("--custom-flag"):
        pass
    var out := _arg_val("--out", "")
    var seed := _arg_val("--seed", "7")
"""
        occs = MOD.extract_flags_from_source(src, "tools/qa/sample_tool.gd")
        by_flag = {o.flag: o for o in occs}
        self.assertNotIn("--headless", by_flag)
        self.assertNotIn("--path", by_flag)
        self.assertIn("--custom-flag", by_flag)
        self.assertEqual(by_flag["--out"].description, "")
        self.assertEqual(by_flag["--seed"].description, "")

    def test_write_and_check_detect_drift(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            gd_dir = root / "src" / "debug_terminal"
            gd_dir.mkdir(parents=True)
            (gd_dir / "demo_main.gd").write_text(
                'extends SceneTree\nfunc run(args: PackedStringArray) -> void:\n'
                '    # Enables JSON output.\n'
                '    if args.has("--json"):\n'
                '        pass\n'
                '    if args.has("--stay-open"):\n'
                '        pass\n',
                encoding="utf-8",
            )
            out_md = root / "docs" / "cli-flags.md"

            # Before --write, --check fails (missing file).
            ok_missing, msg_missing = MOD.check_markdown(root, out_md)
            self.assertFalse(ok_missing)
            self.assertIn("does not exist", msg_missing)

            # --write succeeds, then --check exits 0.
            self.assertEqual(MOD.main(["--root", str(root), "--out", str(out_md), "--write"]), 0)
            self.assertTrue(out_md.exists())
            self.assertEqual(MOD.main(["--root", str(root), "--out", str(out_md), "--check"]), 0)

            # Mutating generated doc triggers drift failure (exit 1).
            out_md.write_text(out_md.read_text(encoding="utf-8") + "\nSTALE\n", encoding="utf-8")
            self.assertEqual(MOD.main(["--root", str(root), "--out", str(out_md), "--check"]), 1)

            # Adding a new flag in source also triggers drift failure (exit 1).
            self.assertEqual(MOD.main(["--root", str(root), "--out", str(out_md), "--write"]), 0)
            (gd_dir / "demo_main.gd").write_text(
                (gd_dir / "demo_main.gd").read_text(encoding="utf-8")
                + '    if args.has("--new-flag"):\n        pass\n',
                encoding="utf-8",
            )
            self.assertEqual(MOD.main(["--root", str(root), "--out", str(out_md), "--check"]), 1)

    def test_repo_cli_flags_doc_is_fresh_and_includes_debug_terminal_flags(self) -> None:
        records = MOD.scan_repository(REPO_ROOT)
        flags = {r.flag: r for r in records}
        for required in ("--json", "--stay-open", "--repl", "--batch-stdin", "--commands", "--cmd", "--seed", "--locale"):
            self.assertIn(required, flags, f"Expected flag {required} in repo scan")
        ok, msg = MOD.check_markdown(REPO_ROOT, REPO_ROOT / "docs" / "cli-flags.md")
        self.assertTrue(ok, msg)

        # JSON output is valid and matches record count.
        payload = json.loads(MOD.records_to_json(records))
        self.assertEqual(payload["total_flags"], len(records))


if __name__ == "__main__":
    unittest.main()
