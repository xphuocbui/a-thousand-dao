#!/usr/bin/env python3
"""Unit tests for tools/qa/check_exported_data.py and tools/qa/exported_data_manifest.json.

Covers:
  - Clean exported file pass/fail via synthetic exporter subprocess
  - Drifted exported file non-regression guards (min_len, min_count_where, equals, exists, min_value)
  - Destructive re-export simulation (losing items / Dao quotes / tuned constants -> FAIL)
  - Additive edits on drifted files -> PASS
  - Expensive entries skip exporter execution while still enforcing JSON validity & guards
  - Corrupt JSON / missing file handling
  - --guard-path / --is-exported hook queries across POSIX, Windows, res://, and absolute paths
  - --list and --json modes, invalid manifest exit code 2
  - Real repository manifest integrity and multi-line formatting of dao.json / world_provinces.json / dao_do_edge_styles.json

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_exported_data.py -v``
"""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
QA_DIR = REPO_ROOT / "tools" / "qa"
if str(QA_DIR) not in sys.path:
    sys.path.insert(0, str(QA_DIR))

import check_exported_data as ced  # noqa: E402


def _write_json(path: pathlib.Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


def _write_text(path: pathlib.Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out_buf = io.StringIO()
    err_buf = io.StringIO()
    with contextlib.redirect_stdout(out_buf), contextlib.redirect_stderr(err_buf):
        rc = ced.main(argv)
    return rc, out_buf.getvalue(), err_buf.getvalue()


class CheckExportedDataSyntheticTest(unittest.TestCase):
    def _build_fixture(self, root: pathlib.Path) -> None:
        # Synthetic clean exporter script that verifies clean.json == {"items": [1, 2, 3]}
        _write_text(
            root / "tools/export_clean.py",
            (
                "import json, pathlib, sys\n"
                "p = pathlib.Path('assets/data/clean.json')\n"
                "data = json.loads(p.read_text(encoding='utf-8'))\n"
                "expected = {'items': [1, 2, 3]}\n"
                "if '--check' in sys.argv:\n"
                "    if data != expected:\n"
                "        print('DRIFT: clean.json was hand-edited!')\n"
                "        sys.exit(1)\n"
                "    print('OK: clean.json matches exporter')\n"
                "    sys.exit(0)\n"
            ),
        )
        # Synthetic expensive exporter that always fails if accidentally executed
        _write_text(
            root / "tools/export_expensive.py",
            "import sys\nprint('SHOULD NOT RUN IN FAST CHECK')\nsys.exit(99)\n",
        )
        _write_json(root / "assets/data/clean.json", {"items": [1, 2, 3]})
        _write_json(
            root / "assets/data/drifted_items.json",
            {
                "named": [{"id": f"item_{i}"} for i in range(10)],
                "ways": [
                    {"id": "w1", "dao_quote": "Quote 1"},
                    {"id": "w2", "dao_quote": "Quote 2"},
                ],
                "constants": {"dao_offer_size": 5, "flag": True},
                "effects": {"Called Blow": {"hosts": ["dao_do", "dao"], "hp_share": 0.2}},
            },
        )
        _write_json(
            root / "assets/data/expensive_ratings.json",
            {"anchors": [1, 2, 3, 4, 5], "cast_count": 100},
        )
        _write_json(
            root / "tools/qa/exported_data_manifest.json",
            {
                "schema_version": 1,
                "entries": [
                    {
                        "path": "assets/data/clean.json",
                        "status": "clean",
                        "exporter": "tools/export_clean.py",
                        "check_cmd": ["python", "-I", "tools/export_clean.py", "--check"],
                        "guards": [{"kind": "min_len", "path": ["items"], "min": 3, "label": "clean items"}],
                    },
                    {
                        "path": "assets/data/drifted_items.json",
                        "status": "drifted",
                        "exporter": "tools/export_drifted.py",
                        "check_cmd": ["python", "-I", "tools/export_drifted.py", "--check"],
                        "drift_reason": "Live file has extra items, quotes, and tuned constants.",
                        "guards": [
                            {"kind": "min_len", "path": ["named"], "min": 10, "label": "named items"},
                            {
                                "kind": "min_count_where",
                                "path": ["ways"],
                                "field": "dao_quote",
                                "min": 2,
                                "label": "Dao quotes",
                            },
                            {
                                "kind": "equals",
                                "path": ["constants", "dao_offer_size"],
                                "expected": 5,
                                "label": "dao_offer_size",
                            },
                            {
                                "kind": "exists",
                                "path": ["effects", "Called Blow", "hosts"],
                                "label": "Called Blow hosts",
                            },
                        ],
                    },
                    {
                        "path": "assets/data/expensive_ratings.json",
                        "status": "expensive",
                        "exporter": "tools/export_expensive.py",
                        "check_cmd": ["python", "-I", "tools/export_expensive.py", "--check"],
                        "notes": "Heavy precompute; skipped in fast check.",
                        "guards": [
                            {"kind": "min_len", "path": ["anchors"], "min": 5, "label": "anchors"},
                            {"kind": "min_value", "path": ["cast_count"], "min": 100, "label": "cast_count"},
                        ],
                    },
                ],
            },
        )

    def test_all_entries_pass_and_expensive_exporter_is_not_run(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_ok_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            rc, out, err = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 0, out + err)
            payload = json.loads(out)
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["counts"], {"clean": 1, "drifted": 1, "expensive": 1})
            by_path = {r["path"]: r for r in payload["results"]}
            self.assertTrue(by_path["assets/data/clean.json"]["exporter_ran"])
            self.assertFalse(by_path["assets/data/drifted_items.json"]["exporter_ran"])
            self.assertFalse(by_path["assets/data/expensive_ratings.json"]["exporter_ran"])

    def test_clean_file_hand_edit_fails_exporter_check(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_clean_drift_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            # Hand-edit clean.json (still meets min_len=3, so only exporter --check catches it)
            _write_json(root / "assets/data/clean.json", {"items": [1, 2, 999]})
            rc, out, err = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1, out + err)
            self.assertIn("FAIL", out)
            self.assertIn("assets/data/clean.json", out)
            self.assertIn("clean.json was hand-edited", out)

    def test_drifted_file_destructive_reexport_fails_loudly(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_drifted_del_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            # Simulate blind re-export deleting items, wiping Dao quotes, reverting constant, dropping hosts
            _write_json(
                root / "assets/data/drifted_items.json",
                {
                    "named": [{"id": f"item_{i}"} for i in range(4)],
                    "ways": [{"id": "w1"}, {"id": "w2", "dao_quote": "  "}],
                    "constants": {"dao_offer_size": 3},
                    "effects": {"Called Blow": {}},
                },
            )
            rc, out, err = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1, out + err)
            self.assertIn("named items: count 4 < floor 10", out)
            self.assertIn("Dao quotes: 0 entries with non-empty 'dao_quote' < floor 2", out)
            self.assertIn("dao_offer_size: expected 5", out)
            self.assertIn("Called Blow hosts: missing key 'hosts'", out)

    def test_drifted_file_additive_edit_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_drifted_add_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            data = json.loads((root / "assets/data/drifted_items.json").read_text(encoding="utf-8"))
            data["named"].append({"id": "item_10_new"})
            _write_json(root / "assets/data/drifted_items.json", data)
            rc, out, err = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 0, out + err)

    def test_corrupt_json_and_expensive_floor_regression_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_corrupt_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            _write_text(root / "assets/data/drifted_items.json", "{not valid json")
            _write_json(root / "assets/data/expensive_ratings.json", {"anchors": [1, 2, 3, 4, 5], "cast_count": 10})
            rc, out, err = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1, out + err)
            self.assertIn("invalid JSON", out)
            self.assertIn("cast_count: value 10 < floor 100", out)

    def test_equals_guard_rejects_bool_int_confusion(self) -> None:
        ok, _ = ced.evaluate_guard({"v": True}, {"kind": "equals", "path": ["v"], "expected": 1})
        self.assertFalse(ok)
        ok2, _ = ced.evaluate_guard({"v": True}, {"kind": "min_value", "path": ["v"], "min": 1})
        self.assertFalse(ok2)

    def test_guard_path_and_is_exported_queries(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_guard_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)

            # 1. Clean path blocked across POSIX, Windows backslashes, res://, and absolute path
            abs_clean = str((root / "assets/data/clean.json").resolve())
            for flag, raw in [
                ("--guard-path", "assets/data/clean.json"),
                ("--guard-path", r"assets\data\clean.json"),
                ("--is-exported", "res://assets/data/clean.json"),
                ("--guard-path", "./assets/data/clean.json"),
                ("--is-exported", abs_clean),
            ]:
                rc, out, err = _run_cli(["--root", str(root), flag, raw])
                self.assertEqual(rc, 1, f"{flag} {raw} should block: out={out} err={err}")
                self.assertIn("BLOCKED", err)
                self.assertIn("tools/export_clean.py", err)

            # 2. Drifted path allowed with warning
            rc, out, err = _run_cli(["--root", str(root), "--guard-path", "assets/data/drifted_items.json"])
            self.assertEqual(rc, 0, out + err)
            self.assertIn("WARNING", out)
            self.assertIn("tools/export_drifted.py", out)

            # 3. Expensive path allowed with warning
            rc, out, err = _run_cli(["--root", str(root), "--is-exported", "assets/data/expensive_ratings.json"])
            self.assertEqual(rc, 0, out + err)
            self.assertIn("WARNING", out)
            self.assertIn("tools/export_expensive.py", out)

            # 4. Non-exported path allowed cleanly
            rc, out, err = _run_cli(["--root", str(root), "--guard-path", "assets/data/other.json", "--json"])
            self.assertEqual(rc, 0, out + err)
            payload = json.loads(out)
            self.assertFalse(payload["exported"])
            self.assertFalse(payload["blocked"])

    def test_list_and_invalid_manifest(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_list_") as td:
            root = pathlib.Path(td)
            self._build_fixture(root)
            rc, out, err = _run_cli(["--root", str(root), "--list"])
            self.assertEqual(rc, 0, out + err)
            self.assertIn("assets/data/clean.json", out)
            self.assertIn("assets/data/drifted_items.json", out)

            rc_json, out_json, _ = _run_cli(["--root", str(root), "--list", "--json"])
            self.assertEqual(rc_json, 0)
            self.assertEqual(len(json.loads(out_json)["entries"]), 3)

            # Invalid manifest exits 2
            bad_manifest = root / "bad_manifest.json"
            _write_json(bad_manifest, {"entries": [{"path": "a.json", "status": "unknown", "exporter": "x.py"}]})
            rc_bad, _, err_bad = _run_cli(["--root", str(root), "--manifest", str(bad_manifest), "--check"])
            self.assertEqual(rc_bad, 2)
            self.assertIn("invalid status", err_bad)


class RealRepoManifestAndFormattedJsonsTest(unittest.TestCase):
    def test_repo_manifest_entries_and_exporters_exist(self) -> None:
        manifest_path = REPO_ROOT / "tools/qa/exported_data_manifest.json"
        manifest = ced.load_manifest(manifest_path)
        self.assertGreaterEqual(len(manifest["entries"]), 12)
        for entry in manifest["entries"]:
            self.assertTrue((REPO_ROOT / entry["path"]).is_file(), f"missing data file: {entry['path']}")
            self.assertTrue((REPO_ROOT / entry["exporter"]).is_file(), f"missing exporter: {entry['exporter']}")

    def test_three_formatted_jsons_are_multiline_lf_valid(self) -> None:
        for rel in (
            "assets/data/dao.json",
            "assets/data/world_provinces.json",
            "assets/data/dao_do_edge_styles.json",
        ):
            fp = REPO_ROOT / rel
            raw = fp.read_bytes()
            self.assertNotIn(b"\r\n", raw, f"CRLF found in {rel}")
            self.assertTrue(raw.endswith(b"\n"), f"missing trailing newline in {rel}")
            text = raw.decode("utf-8")
            self.assertGreater(len(text.splitlines()), 100, f"{rel} should be multi-line formatted")
            parsed = json.loads(text)
            self.assertIsInstance(parsed, dict)


if __name__ == "__main__":
    unittest.main()
