#!/usr/bin/env python3
"""Unit tests for tools/qa/validate_code_map.py and docs/code-map.{json,md}.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_code_map.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "validate_code_map", REPO_ROOT / "tools" / "qa" / "validate_code_map.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


vcm = _load_module()


def _make_minimal_repo(root: pathlib.Path, systems: list[dict] | None = None) -> None:
    (root / "src" / "gameplay" / "alpha").mkdir(parents=True)
    (root / "src" / "gameplay" / "alpha" / "alpha.gd").write_text("class_name Alpha\n", encoding="utf-8")
    (root / "src" / "gameplay" / "infra").mkdir(parents=True)
    (root / "src" / "gameplay" / "infra" / "infra.gd").write_text("class_name Infra\n", encoding="utf-8")
    (root / "design" / "gdd").mkdir(parents=True)
    (root / "design" / "gdd" / "alpha.md").write_text("# Alpha\n", encoding="utf-8")
    (root / "tests" / "unit" / "alpha").mkdir(parents=True)
    (root / "tests" / "unit" / "alpha" / "alpha_test.gd").write_text("# test\n", encoding="utf-8")
    (root / "docs").mkdir(parents=True)

    if systems is None:
        systems = [
            {
                "id": "alpha",
                "name": "Alpha System",
                "code_dirs": ["src/gameplay/alpha"],
                "design_docs": ["design/gdd/alpha.md"],
                "test_dirs": ["tests/unit/alpha"],
                "key_entry_points": ["src/gameplay/alpha/alpha.gd"],
                "summary": "Alpha gameplay subsystem.",
            },
            {
                "id": "infra",
                "name": "Infra Helper",
                "code_dirs": ["src/gameplay/infra"],
                "design_docs": [],
                "design_exempt_reason": "Pure internal plumbing with no standalone GDD.",
                "test_dirs": [],
                "key_entry_points": ["src/gameplay/infra/infra.gd"],
                "summary": "Internal helper code.",
            },
        ]

    payload = {"schema_version": 1, "systems": systems}
    (root / "docs" / "code-map.json").write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out = io.StringIO()
    err = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = vcm.main(argv)
    return rc, out.getvalue(), err.getvalue()


class RepoCodeMapTest(unittest.TestCase):
    def test_real_repo_passes_check_and_md_sync(self) -> None:
        res = vcm.check_all(REPO_ROOT, check_md=True)
        self.assertTrue(res["ok"], res["errors"])
        self.assertTrue(res["md_in_sync"])
        self.assertGreaterEqual(res["systems_count"], 20)

    def test_real_repo_detect_gaps_gameplay_dirs_all_mapped(self) -> None:
        data = vcm.load_code_map(REPO_ROOT)
        gameplay_dir = REPO_ROOT / "src" / "gameplay"
        for sub in sorted(gameplay_dir.iterdir()):
            if not sub.is_dir():
                continue
            rel = sub.relative_to(REPO_ROOT).as_posix()
            res = vcm.lookup_dir(data, rel)
            with self.subTest(dir=rel):
                self.assertTrue(res["found"], f"{rel} should be mapped in docs/code-map.json")
                self.assertIn(res["status"], ("documented", "exempt"))

    def test_lookup_dir_tribulation_exempt_and_unmapped_sibling(self) -> None:
        rc, out, _ = _run_cli(["--lookup-dir", "src\\gameplay\\tribulation\\", "--json"])
        self.assertEqual(rc, 0)
        parsed = json.loads(out)
        self.assertTrue(parsed["found"])
        self.assertEqual(parsed["status"], "documented")
        self.assertEqual(parsed["design_docs"], ["design/gdd/thien-kiep.md"])

        rc2, out2, _ = _run_cli(["--lookup-dir", "src/gameplay/narrative", "--json"])
        self.assertEqual(rc2, 0)
        parsed2 = json.loads(out2)
        self.assertTrue(parsed2["found"])
        self.assertEqual(parsed2["status"], "exempt")
        self.assertTrue(parsed2["design_exempt_reason"])

        # Unmapped sibling under src/gameplay/ must NOT fall back to src/gameplay (game_data).
        rc3, out3, _ = _run_cli(["--lookup-dir", "src/gameplay/unmapped_fake_system", "--json"])
        self.assertEqual(rc3, 1)
        parsed3 = json.loads(out3)
        self.assertFalse(parsed3["found"])
        self.assertEqual(parsed3["status"], "unmapped")

        # Leaf subdir under a non-container mapped dir falls back cleanly.
        rc4, out4, _ = _run_cli(["--lookup-dir", "src/ui/fight/shaders", "--json"])
        self.assertEqual(rc4, 0)
        parsed4 = json.loads(out4)
        self.assertEqual(parsed4["matched_dir"], "src/ui/fight")
        self.assertEqual(parsed4["systems"][0]["id"], "ui_fight")

    def test_lookup_dir_files_inside_container_dirs_and_unmapped_sibling_files(self) -> None:
        data = vcm.load_code_map(REPO_ROOT)

        # Root .gd files directly inside CONTAINER_DIRS resolve to their owning container system.
        for file_path, expected_dir, expected_sys in (
            ("src/gameplay/game_data.gd", "src/gameplay", "game_data"),
            ("src/core/text_norm.gd", "src/core", "core_foundation"),
            ("src/ui/placeholder_art.gd", "src/ui", "ui_theme_assets"),
        ):
            res = vcm.lookup_dir(data, file_path)
            with self.subTest(file=file_path):
                self.assertTrue(res["found"], res)
                self.assertEqual(res["matched_dir"], expected_dir)
                self.assertEqual(res["systems"][0]["id"], expected_sys)
                self.assertEqual(res["status"], "documented")

        # Unmapped sibling subdirs (and files inside them) must STILL return unmapped.
        for unmapped_path in (
            "src/gameplay/new_unmapped_dir",
            "src/gameplay/new_unmapped_dir/foo.gd",
            "src/ui/new_unmapped_panel",
            "src/ui/new_unmapped_panel/panel.gd",
            "src/core/new_unmapped_util/helper.gd",
        ):
            res = vcm.lookup_dir(data, unmapped_path)
            with self.subTest(unmapped=unmapped_path):
                self.assertFalse(res["found"], res)
                self.assertEqual(res["status"], "unmapped")

    def test_ui_systems_use_targeted_test_globs_not_broad_bucket(self) -> None:
        data = vcm.load_code_map(REPO_ROOT)
        by_id = {s["id"]: s for s in data["systems"]}
        for sys_id in ("ui_audio", "ui_dao_do", "ui_fight", "ui_map_shell", "ui_theme_assets", "ui_windows"):
            test_dirs = by_id[sys_id]["test_dirs"]
            self.assertTrue(test_dirs, f"{sys_id} must list targeted test globs")
            self.assertNotIn("tests/unit/ui", test_dirs, f"{sys_id} should not use broad tests/unit/ui bucket")
            self.assertNotIn("tests/integration/ui", test_dirs, f"{sys_id} should not use broad tests/integration/ui bucket")


class SyntheticCodeMapTest(unittest.TestCase):
    def test_write_md_sync_and_drift_detection(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _make_minimal_repo(root)

            # Missing code-map.md fails --check
            rc, out, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1)
            self.assertIn("missing", out)

            # --write-md creates it and --check passes
            rc, _, _ = _run_cli(["--root", str(root), "--write-md"])
            self.assertEqual(rc, 0)
            rc, _, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 0)

            # Manual edit causes drift failure; --sync-md alias restores sync
            (root / "docs" / "code-map.md").write_text("# drifted\n", encoding="utf-8")
            rc, out, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1)
            self.assertIn("out of sync", out)

            rc, _, _ = _run_cli(["--root", str(root), "--sync-md"])
            self.assertEqual(rc, 0)
            rc, _, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 0)

    def test_unmapped_src_dir_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _make_minimal_repo(root)
            (root / "src" / "gameplay" / "orphan").mkdir(parents=True)
            (root / "src" / "gameplay" / "orphan" / "x.gd").write_text("extends Node\n", encoding="utf-8")

            res = vcm.check_all(root, check_md=False)
            self.assertFalse(res["ok"])
            self.assertTrue(any("src/gameplay/orphan" in e for e in res["errors"]), res["errors"])

    def test_exempt_reason_invariants_and_broken_paths(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            bad_systems = [
                {
                    "id": "zeta",
                    "name": "Zeta",
                    "code_dirs": ["src/gameplay/alpha"],
                    "design_docs": ["design/gdd/alpha.md", "design/gdd/missing.md"],
                    "design_exempt_reason": "should not be present when design_docs non-empty",
                    "test_dirs": ["tests/unit/nope"],
                    "key_entry_points": ["src/gameplay/alpha/missing.gd"],
                    "summary": "Broken entry.",
                },
                {
                    "id": "alpha",
                    "name": "Alpha",
                    "code_dirs": ["src/gameplay/infra"],
                    "design_docs": [],
                    "test_dirs": [],
                    "key_entry_points": ["src/gameplay/infra/infra.gd"],
                    "summary": "Missing exempt reason and unsorted id.",
                },
            ]
            _make_minimal_repo(root, systems=bad_systems)
            res = vcm.check_all(root, check_md=False)
            self.assertFalse(res["ok"])
            joined = "\n".join(res["errors"])
            self.assertIn("design_doc does not exist: design/gdd/missing.md", joined)
            self.assertIn("design_exempt_reason", joined)
            self.assertIn("test_dir does not exist: tests/unit/nope", joined)
            self.assertIn("key_entry_point does not exist: src/gameplay/alpha/missing.gd", joined)
            self.assertIn("sorted alphabetically", joined)

    def test_glob_test_dir_validation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _make_minimal_repo(root)
            doc = vcm.load_code_map(root)
            doc["systems"][0]["test_dirs"] = ["tests/unit/alpha/*_test.gd"]
            (root / "docs" / "code-map.json").write_text(json.dumps(doc, indent=2), encoding="utf-8")
            self.assertTrue(vcm.check_all(root, check_md=False)["ok"])

            doc["systems"][0]["test_dirs"] = ["tests/unit/alpha/*_nonexistent.gd"]
            (root / "docs" / "code-map.json").write_text(json.dumps(doc, indent=2), encoding="utf-8")
            res = vcm.check_all(root, check_md=False)
            self.assertFalse(res["ok"])
            self.assertTrue(any("test_dir does not exist" in e for e in res["errors"]))


if __name__ == "__main__":
    unittest.main()
