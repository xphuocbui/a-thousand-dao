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
import os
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
        # Synthetic retired legacy exporter that must never run in --check
        _write_text(
            root / "tools/export_retired.py",
            "import sys\nprint('RETIRED EXPORTER SHOULD NOT RUN')\nsys.exit(99)\n",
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
            root / "assets/data/retired_ssot.json",
            {
                "provinces": [{"id": i, "lore": f"Long live prose #{i}"} for i in range(5)],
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
                        "path": "assets/data/retired_ssot.json",
                        "status": "ssot_retired_exporter",
                        "exporter": "tools/export_retired.py",
                        "check_cmd": None,
                        "retired_reason": "Permanent canonical SSOT; legacy exporter retired.",
                        "guards": [
                            {"kind": "min_len", "path": ["provinces"], "min": 5, "label": "retired SSOT provinces"},
                            {
                                "kind": "min_count_where",
                                "path": ["provinces"],
                                "field": "lore",
                                "min": 5,
                                "label": "provinces with lore",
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
            self.assertEqual(
                payload["counts"],
                {"clean": 1, "drifted": 1, "ssot_retired_exporter": 1, "expensive": 1},
            )
            by_path = {r["path"]: r for r in payload["results"]}
            self.assertTrue(by_path["assets/data/clean.json"]["exporter_ran"])
            self.assertFalse(by_path["assets/data/drifted_items.json"]["exporter_ran"])
            self.assertFalse(by_path["assets/data/retired_ssot.json"]["exporter_ran"])
            self.assertEqual(by_path["assets/data/retired_ssot.json"]["guards_checked"], 2)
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
            self.assertEqual(len(json.loads(out_json)["entries"]), 4)

            # Invalid manifest exits 2
            bad_manifest = root / "bad_manifest.json"
            _write_json(bad_manifest, {"entries": [{"path": "a.json", "status": "unknown", "exporter": "x.py"}]})
            rc_bad, _, err_bad = _run_cli(["--root", str(root), "--manifest", str(bad_manifest), "--check"])
            self.assertEqual(rc_bad, 2)
            self.assertIn("invalid status", err_bad)

    def test_guard_path_api_msys_dotdot_and_windows_case(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_guard_api_") as td:
            root = pathlib.Path(td).resolve()
            self._build_fixture(root)
            (root / "tools" / "qa").mkdir(parents=True, exist_ok=True)
            (root / "assets" / "map").mkdir(parents=True, exist_ok=True)

            # 1. Canonical return schema & .. relative resolution with cwd
            res_dotdot = ced.guard_path(
                "../../assets/data/clean.json",
                root=root,
                cwd=root / "tools" / "qa",
            )
            self.assertEqual(
                set(res_dotdot.keys()),
                {"path", "known", "status", "blocked", "message", "entry"},
            )
            self.assertEqual(res_dotdot["path"], "assets/data/clean.json")
            self.assertTrue(res_dotdot["known"])
            self.assertEqual(res_dotdot["status"], "clean")
            self.assertTrue(res_dotdot["blocked"])
            self.assertIn("BLOCKED", res_dotdot["message"])
            self.assertIsNotNone(res_dotdot["entry"])

            # 2. Relative .. from repo root
            res_rel = ced.guard_path("assets/map/../data/drifted_items.json", root=root)
            self.assertEqual(res_rel["path"], "assets/data/drifted_items.json")
            self.assertTrue(res_rel["known"])
            self.assertEqual(res_rel["status"], "drifted")
            self.assertFalse(res_rel["blocked"])
            self.assertIn("WARNING", res_rel["message"])

            # 3. Unknown path
            res_unknown = ced.guard_path("assets/data/unknown.json", root=root)
            self.assertEqual(res_unknown["path"], "assets/data/unknown.json")
            self.assertFalse(res_unknown["known"])
            self.assertIsNone(res_unknown["status"])
            self.assertFalse(res_unknown["blocked"])
            self.assertIsNone(res_unknown["entry"])

            # 4. MSYS /c/... drive path normalization on Windows
            if os.name == "nt":
                abs_str = str((root / "assets" / "data" / "clean.json").resolve()).replace("\\", "/")
                drive = abs_str[0].lower()
                msys_path = f"/{drive}{abs_str[2:]}"
                res_msys = ced.guard_path(msys_path, root=root)
                self.assertEqual(res_msys["path"], "assets/data/clean.json")
                self.assertTrue(res_msys["blocked"])

                # 5. Case-insensitive lookup on Windows (mixed-case clean file -> blocked=True)
                res_case = ced.guard_path("assets/data/Clean.JSON", root=root)
                self.assertEqual(res_case["path"], "assets/data/clean.json")
                self.assertTrue(res_case["known"])
                self.assertTrue(res_case["blocked"])

                # Also verify on real repo manifest: assets/data/Combat_Library.json
                res_real = ced.guard_path("assets/data/Combat_Library.json", root=REPO_ROOT)
                self.assertEqual(res_real["path"], "assets/data/combat_library.json")
                self.assertTrue(res_real["known"])
                self.assertEqual(res_real["status"], "clean")
                self.assertTrue(res_real["blocked"])

    def test_ssot_retired_exporter_check_guard_and_refusal(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_retired_") as td:
            root = pathlib.Path(td).resolve()
            self._build_fixture(root)
            retired_file = root / "assets" / "data" / "retired_ssot.json"

            # 1. guard_path() returns blocked=False with non-alarming canonical SSOT note
            info = ced.guard_path("assets/data/retired_ssot.json", root=root)
            self.assertTrue(info["known"])
            self.assertEqual(info["status"], "ssot_retired_exporter")
            self.assertFalse(info["blocked"])
            self.assertIn(
                "canonical SSOT JSON (legacy exporter retired); safe to edit directly — do not run legacy exporter",
                info["message"],
            )
            self.assertNotIn("BLOCKED", info["message"])
            self.assertNotIn("WARNING", info["message"])

            # 2. CLI --guard-path / --is-exported exits 0 and reports exported=False, blocked=False
            rc_g, out_g, err_g = _run_cli(
                ["--root", str(root), "--guard-path", "assets/data/retired_ssot.json", "--json"]
            )
            self.assertEqual(rc_g, 0, out_g + err_g)
            g_payload = json.loads(out_g)
            self.assertTrue(g_payload["known"])
            self.assertFalse(g_payload["exported"])
            self.assertFalse(g_payload["blocked"])
            self.assertEqual(g_payload["status"], "ssot_retired_exporter")

            # 3. refuse_if_drifted() refuses retired exporter with "RETIRED EXPORTER:" unless forced
            err_buf = io.StringIO()
            with contextlib.redirect_stderr(err_buf):
                with self.assertRaises(SystemExit) as cm:
                    ced.refuse_if_drifted(retired_file, argv=[], root=root)
            self.assertEqual(cm.exception.code, 1)
            self.assertIn("RETIRED EXPORTER:", err_buf.getvalue())
            self.assertIn("retired_ssot.json", err_buf.getvalue())

            # --force, --legacy-force, --check, --dry-run all bypass refusal cleanly
            ced.refuse_if_drifted(retired_file, argv=["--force"], root=root)
            ced.refuse_if_drifted(retired_file, argv=["--legacy-force"], root=root)
            ced.refuse_if_drifted(retired_file, argv=["--check"], root=root)
            ced.refuse_if_drifted(retired_file, argv=["--dry-run"], root=root)

            # 4. --check enforces non-regression guards on ssot_retired_exporter
            _write_json(retired_file, {"provinces": [{"id": 0, "lore": "Only one left"}]})
            rc_bad, out_bad, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc_bad, 1)
            self.assertIn("retired SSOT provinces: count 1 < floor 5", out_bad)

    def test_refuse_if_drifted_modes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_refuse_") as td:
            root = pathlib.Path(td).resolve()
            self._build_fixture(root)
            drifted_file = root / "assets" / "data" / "drifted_items.json"

            # Write run without --force -> exits 1 with REFUSED message on stderr
            err_buf = io.StringIO()
            with contextlib.redirect_stderr(err_buf):
                with self.assertRaises(SystemExit) as cm:
                    ced.refuse_if_drifted(drifted_file, argv=[], root=root)
            self.assertEqual(cm.exception.code, 1)
            self.assertIn("REFUSED", err_buf.getvalue())
            self.assertIn("drifted_items.json", err_buf.getvalue())

            # --force allows writing
            ced.refuse_if_drifted(drifted_file, argv=["--force"], root=root)
            # --check and --dry-run are read-only and allowed
            ced.refuse_if_drifted(drifted_file, argv=["--check"], root=root)
            ced.refuse_if_drifted(drifted_file, argv=["--dry-run"], root=root)
            # Clean or unknown files are not refused by refuse_if_drifted
            ced.refuse_if_drifted(root / "assets" / "data" / "clean.json", argv=[], root=root)
            ced.refuse_if_drifted(root / "assets" / "data" / "not_in_manifest.json", argv=[], root=root)

    def test_world_provinces_lore_guards_catch_reverted_prose(self) -> None:
        manifest = ced.load_manifest(REPO_ROOT / "tools/qa/exported_data_manifest.json")
        wp_entry = next(e for e in manifest["entries"] if e["path"] == "assets/data/world_provinces.json")
        doc = json.loads((REPO_ROOT / "assets/data/world_provinces.json").read_text(encoding="utf-8"))

        # Live document passes every guard
        for g in wp_entry["guards"]:
            ok, msg = ced.evaluate_guard(doc, g)
            self.assertTrue(ok, msg)

        # Reverting a spot-checked province lore string must fail
        reverted_one = json.loads(json.dumps(doc))
        reverted_one["provinces"][180]["lore"] = "The wooded isle of Phù Chử Đảo, stale design text."
        failures_one = [msg for g in wp_entry["guards"] for ok, msg in [ced.evaluate_guard(reverted_one, g)] if not ok]
        self.assertTrue(any("prov_r11_1" in f for f in failures_one), failures_one)

        # Truncating lore across provinces must fail the total-length floor guard
        reverted_len = json.loads(json.dumps(doc))
        for p in reverted_len["provinces"]:
            if len(p.get("lore", "")) > 200:
                p["lore"] = p["lore"][:180]
        failures_len = [msg for g in wp_entry["guards"] for ok, msg in [ced.evaluate_guard(reverted_len, g)] if not ok]
        self.assertTrue(any("total 'lore' length" in f for f in failures_len), failures_len)

    def test_subprocess_timeout_is_reported_cleanly(self) -> None:
        with tempfile.TemporaryDirectory(prefix="exp_timeout_") as td:
            root = pathlib.Path(td)
            _write_text(root / "tools/slow.py", "import time\ntime.sleep(5)\n")
            _write_json(root / "assets/data/slow.json", {"ok": True})
            entry = {
                "path": "assets/data/slow.json",
                "status": "clean",
                "exporter": "tools/slow.py",
                "check_cmd": ["python", "-I", "tools/slow.py", "--check"],
                "guards": [],
            }
            res = ced.check_entry(entry, root, timeout=0.2)
            self.assertFalse(res.ok)
            self.assertTrue(any("timed out" in e for e in res.errors), res.errors)


class RealRepoManifestAndFormattedJsonsTest(unittest.TestCase):
    def test_repo_manifest_entries_and_exporters_exist(self) -> None:
        manifest_path = REPO_ROOT / "tools/qa/exported_data_manifest.json"
        manifest = ced.load_manifest(manifest_path)
        self.assertGreaterEqual(len(manifest["entries"]), 13)
        paths = {e["path"]: e for e in manifest["entries"]}
        self.assertIn("assets/map/continent_11_provinces.json", paths)
        self.assertEqual(paths["assets/map/continent_11_provinces.json"]["status"], "ssot_retired_exporter")
        self.assertEqual(paths["assets/data/dao_do_map.json"]["status"], "drifted")
        for retired_rel in (
            "assets/data/dao.json",
            "assets/data/items_named.json",
            "assets/data/items_sets.json",
            "assets/data/items_cong_phap.json",
            "assets/data/traits.json",
            "assets/data/combat_effects.json",
            "assets/data/world_history.json",
            "assets/data/world_place_lore.json",
            "assets/data/world_provinces.json",
            "assets/map/continent_11_provinces.json",
        ):
            self.assertEqual(paths[retired_rel]["status"], "ssot_retired_exporter", retired_rel)
        for entry in manifest["entries"]:
            self.assertNotIn("also_in_check_py", entry, f"dead key also_in_check_py in {entry['path']}")
            self.assertTrue((REPO_ROOT / entry["path"]).is_file(), f"missing data file: {entry['path']}")
            self.assertTrue((REPO_ROOT / entry["exporter"]).is_file(), f"missing exporter: {entry['exporter']}")

    def test_formatted_jsons_are_multiline_lf_valid(self) -> None:
        for rel in (
            "assets/data/dao.json",
            "assets/data/world_provinces.json",
            "assets/data/dao_do_edge_styles.json",
            "assets/map/continent_11_provinces.json",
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
