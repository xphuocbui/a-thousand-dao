#!/usr/bin/env python3
"""Unit tests for tools/qa/format_json.py.

Covers:
  - Compact-leaf formatting for scalar dicts/arrays and shallow leaf collections <= max_line
  - Expansion when compact JSON exceeds --max-line or nesting exceeds shallow depth
  - Determinism / idempotency, key order preservation, Unicode (ensure_ascii=False), LF & trailing newline
  - CRLF normalization detection in --check and rewrite in --write
  - Semantic equality guard refusing to write when output diverges or swaps bool/int types
  - CLI modes (--write, --check, --max-line, --json, missing/corrupt files, invalid CLI args)
  - Live repo check on assets/data/dao.json and assets/data/world_provinces.json

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_format_json.py -v``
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

import format_json as fj  # noqa: E402


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out_buf = io.StringIO()
    err_buf = io.StringIO()
    with contextlib.redirect_stdout(out_buf), contextlib.redirect_stderr(err_buf):
        rc = fj.main(argv)
    return rc, out_buf.getvalue(), err_buf.getvalue()


class FormatJsonUnitTest(unittest.TestCase):
    def test_compacts_leaf_and_shallow_collections_within_max_line(self) -> None:
        sample = {
            "schema_version": 1,
            "name": "Ám Đạo",
            "empty_list": [],
            "empty_dict": {},
            "centre": [456, 143],
            "land_qi": {"moc": 12.36, "hoa": 24.57, "tho": 34.05},
            "shallow_pairs": [[1, 2], [3, 4]],
            "provinces": [
                {
                    "id": 1,
                    "name": "Băng Tâm",
                    "buildings": [
                        {"kind": "road", "name": "Road", "level": 1},
                        {"kind": "granary", "name": "Granary", "level": 1},
                    ],
                    "long_list": [
                        "accuracy_pct",
                        "attack_pct",
                        "crit_chance_pct",
                        "crit_damage_pct",
                        "escape_pct",
                        "evade_pct",
                        "health_regen_pct",
                        "khi_huyet_pct",
                    ],
                }
            ],
        }
        formatted = fj.format_json_value(sample, indent=2, max_line=120)
        self.assertNotIn("\r", formatted)
        self.assertTrue(formatted.endswith("\n"))
        self.assertIn('"name": "Ám Đạo"', formatted)
        self.assertIn('"empty_list": []', formatted)
        self.assertIn('"empty_dict": {}', formatted)
        self.assertIn('"centre": [456, 143]', formatted)
        self.assertIn('"land_qi": {"moc": 12.36, "hoa": 24.57, "tho": 34.05}', formatted)
        self.assertIn('"shallow_pairs": [[1, 2], [3, 4]]', formatted)
        self.assertIn('{"kind": "road", "name": "Road", "level": 1}', formatted)
        # long_list exceeds 120 chars compact so it must expand multi-line
        self.assertIn('"long_list": [\n', formatted)
        # Idempotent and semantically identical
        self.assertEqual(json.loads(formatted), sample)
        self.assertEqual(fj.format_json_text(formatted, indent=2, max_line=120), formatted)

    def test_preserves_key_order_and_respects_max_line(self) -> None:
        sample = {"z_key": 1, "a_key": 2, "items": [{"b": "hello", "a": "world", "c": "longer_value_here"}]}
        # Tight max_line forces expansion
        expanded = fj.format_json_value(sample, indent=2, max_line=20)
        self.assertIn('"b": "hello",\n', expanded)
        self.assertLess(expanded.index('"z_key"'), expanded.index('"a_key"'))
        self.assertLess(expanded.index('"b"'), expanded.index('"a"'))
        self.assertEqual(json.loads(expanded), sample)

    def test_semantic_equality_rejects_bool_int_swap_and_value_mutation(self) -> None:
        ok_same, err_same = fj.verify_semantic_equality('{"a": true, "b": 1}', '{"a": true, "b": 1}')
        self.assertTrue(ok_same, err_same)

        ok_swap, err_swap = fj.verify_semantic_equality('{"a": true, "b": 1}', '{"a": 1, "b": true}')
        self.assertFalse(ok_swap)
        self.assertIn("semantic equality", err_swap)

        ok_mut, _ = fj.verify_semantic_equality('{"a": [1, 2]}', '{"a": [1, 3]}')
        self.assertFalse(ok_mut)

    def test_process_file_refuses_to_write_on_semantic_mismatch(self) -> None:
        with tempfile.TemporaryDirectory(prefix="fj_guard_") as td:
            p = pathlib.Path(td) / "sample.json"
            original = '{"id": 1, "items": [1, 2, 3]}\n'
            p.write_bytes(original.encode("utf-8"))

            def broken_formatter(_data: object, _indent: int, _max_line: int) -> str:
                return '{"id": 1, "items": [1, 2]}\n'

            res = fj.process_file(p, write=True, formatter=broken_formatter)
            self.assertFalse(res.ok)
            self.assertIn("REFUSED TO WRITE", res.error)
            # Original file on disk must be completely untouched
            self.assertEqual(p.read_bytes(), original.encode("utf-8"))

    def test_cli_check_and_write_roundtrip_and_crlf_fix(self) -> None:
        with tempfile.TemporaryDirectory(prefix="fj_cli_") as td:
            p = pathlib.Path(td) / "data.json"
            # Write with CRLF and expanded leaf arrays
            raw_obj = {
                "schema_version": 1,
                "label": "Băng Tâm",
                "coords": [10, 20],
                "nested": {"a": 1, "b": 2},
                "outer": [
                    {"id": 1, "tags": ["kim", "moc"]},
                    {"id": 2, "tags": ["thuy", "hoa"]},
                ],
            }
            p.write_bytes((json.dumps(raw_obj, ensure_ascii=False, indent=2) + "\r\n").replace("\n", "\r\n").encode("utf-8"))

            # --check fails before formatting
            rc_chk1, _, err_chk1 = _run_cli(["--check", str(p)])
            self.assertEqual(rc_chk1, 1)
            self.assertIn("needs formatting", err_chk1)

            # --write formats cleanly and returns 0
            rc_w, out_w, err_w = _run_cli(["--write", str(p)])
            self.assertEqual(rc_w, 0, out_w + err_w)
            self.assertIn("FORMATTED", out_w)

            raw_after = p.read_bytes()
            self.assertNotIn(b"\r", raw_after)
            self.assertTrue(raw_after.endswith(b"\n"))
            self.assertEqual(json.loads(raw_after.decode("utf-8")), raw_obj)

            # --check now passes with --json report
            rc_chk2, out_chk2, err_chk2 = _run_cli(["--check", "--json", str(p)])
            self.assertEqual(rc_chk2, 0, out_chk2 + err_chk2)
            payload = json.loads(out_chk2)
            self.assertTrue(payload["ok"])
            self.assertFalse(payload["results"][0]["changed"])

            # Second --write reports UNCHANGED
            rc_w2, out_w2, _ = _run_cli(["--write", str(p)])
            self.assertEqual(rc_w2, 0)
            self.assertIn("UNCHANGED", out_w2)

    def test_cli_errors_missing_corrupt_and_bad_args(self) -> None:
        with tempfile.TemporaryDirectory(prefix="fj_err_") as td:
            missing = pathlib.Path(td) / "nope.json"
            corrupt = pathlib.Path(td) / "corrupt.json"
            corrupt.write_text("{bad json", encoding="utf-8")

            rc_m, _, err_m = _run_cli(["--check", str(missing)])
            self.assertEqual(rc_m, 1)
            self.assertIn("file not found", err_m)

            rc_c, _, err_c = _run_cli(["--check", str(corrupt)])
            self.assertEqual(rc_c, 1)
            self.assertIn("invalid JSON", err_c)

            rc_arg, _, err_arg = _run_cli(["--check", "--max-line", "0", str(corrupt)])
            self.assertEqual(rc_arg, 2)
            self.assertIn("--max-line", err_arg)

    def test_real_repo_dao_and_world_provinces_are_formatted(self) -> None:
        targets = [
            str(REPO_ROOT / "assets" / "data" / "dao.json"),
            str(REPO_ROOT / "assets" / "data" / "world_provinces.json"),
        ]
        rc, out, err = _run_cli(["--check", *targets])
        self.assertEqual(rc, 0, out + err)


if __name__ == "__main__":
    unittest.main()
