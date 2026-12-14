#!/usr/bin/env python3
"""Unit tests for overwrite and hand-edit guards in continent and world exporters.

Covers:
  - tools/design/map/export_continent.py (`check_target_preserves_hand_edits`, `check_target_not_newer`, `main`)
  - tools/design/world/export_world.py (`check_target_not_newer`, `main`)

Run: ``python -I -m unittest tests/unit/tools/test_world_export_guards.py -v``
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
from unittest import mock

from PIL import Image

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
MAP_TOOLS = REPO_ROOT / "tools" / "design" / "map"
WORLD_TOOLS = REPO_ROOT / "tools" / "design" / "world"
for _p in (str(MAP_TOOLS), str(WORLD_TOOLS)):
    if _p not in sys.path:
        sys.path.insert(0, _p)

import export_continent  # noqa: E402
import export_world  # noqa: E402


def _write_json(path: pathlib.Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")


def _make_minimal_continent_fixture(root: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path, pathlib.Path, pathlib.Path]:
    """Create a tiny 4x4 synthetic map fixture in a temp dir so export_continent.main() runs in milliseconds."""
    map_dir = root / "map"
    base_dir = map_dir / "base"
    base_dir.mkdir(parents=True, exist_ok=True)

    w, h = 4, 4
    Image.new("L", (w, h), 1).save(map_dir / "roads.png")
    Image.new("L", (w, h), 1).save(map_dir / "regions.png")
    Image.new("L", (w, h), 1).save(base_dir / "biome.png")
    Image.new("RGB", (w, h), (1, 255, 255)).save(base_dir / "mix_biome.png")
    Image.new("RGB", (w, h), (100, 0, 0)).save(base_dir / "mix_share.png")
    Image.new("I;16", (w, h), 10100).save(base_dir / "elevation.png")
    Image.new("L", (w, h), 120).save(base_dir / "temperature.png")
    Image.new("I;16", (w, h), 800).save(base_dir / "rainfall.png")
    Image.new("I;16", (w, h), 0).save(base_dir / "features.png")

    _write_json(
        base_dir / "meta.json",
        {
            "legend": {
                "biome_ids": {"1": "grassland", "17": "lake", "18": "sea"},
                "feature_bits": {},
            }
        },
    )
    _write_json(
        map_dir / "places.json",
        {
            "check": {"params": {"km_per_tile": 25.0}},
            "places": [
                {
                    "id": 1,
                    "kind": "town",
                    "tile": [1, 1],
                    "region": 1,
                    "biome": "grassland",
                    "elevation_km": 0.1,
                    "port": False,
                    "river": False,
                    "coast": False,
                    "livability": 1.0,
                    "name_hv": "Alpha Town",
                    "on_road": True,
                    "array": False,
                },
            ],
            "sea_lanes": [],
        },
    )
    _write_json(
        map_dir / "regions.json",
        {
            "regions": [
                {
                    "id": 1,
                    "name_hv": "Alpha Region",
                    "centre_tile": [1, 1],
                    "tiles": 16,
                    "landmass": "main",
                }
            ]
        },
    )
    _write_json(map_dir / "politics_proposal.json", {"great_sects": []})
    _write_json(map_dir / "minor_sects.json", {"minor_sects": []})
    _write_json(map_dir / "sacred.json", {"places": []})
    _write_json(map_dir / "origins_proposal.json", {"origins": {}})

    travel_path = root / "travel_rules.json"
    _write_json(
        travel_path,
        {
            "speed": {"road": 2.0, "wilderness": 1.0},
            "biome_cost": {"grassland": 1.0},
            "road_terrain_share": 0.5,
        },
    )
    out_path = root / "out" / "world_continent.json"
    grid_path = root / "out" / "continent_grid.bin"
    return map_dir, travel_path, out_path, grid_path


class ExportContinentGuardsTest(unittest.TestCase):
    def test_refuses_dropped_hand_authored_field_on_retained_place(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cont_retained_") as td:
            out_path = pathlib.Path(td) / "world_continent.json"
            _write_json(
                out_path,
                {
                    "schema_version": 1,
                    "places": [
                        {"id": 1, "name": "Alpha", "kind": "town", "black_market": True, "black_market_name": "Shadow"},
                    ],
                },
            )
            out_doc = {
                "schema_version": 1,
                "places": [
                    {"id": 1, "name": "Alpha", "kind": "town"},
                ],
            }
            ok, msg = export_continent.check_target_preserves_hand_edits(str(out_path), out_doc)
            self.assertFalse(ok)
            self.assertIn("REFUSED", msg)
            self.assertIn("black_market", msg)
            self.assertIn("black_market_name", msg)

    def test_refuses_deleted_place_carrying_hand_authored_field(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cont_deleted_hand_") as td:
            out_path = pathlib.Path(td) / "world_continent.json"
            _write_json(
                out_path,
                {
                    "schema_version": 1,
                    "places": [
                        {"id": 1, "name": "Alpha", "kind": "town"},
                        {"id": 2, "name": "Ghost Market", "kind": "market", "black_market": True},
                    ],
                },
            )
            out_doc = {
                "schema_version": 1,
                "places": [
                    {"id": 1, "name": "Alpha", "kind": "town"},
                ],
            }
            ok, msg = export_continent.check_target_preserves_hand_edits(str(out_path), out_doc)
            self.assertFalse(ok)
            self.assertIn("REFUSED", msg)
            self.assertIn("black_market", msg)
            self.assertIn("[2]", msg)

    def test_allows_safe_update_and_deleting_place_without_hand_authored_fields(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cont_safe_") as td:
            out_path = pathlib.Path(td) / "world_continent.json"
            _write_json(
                out_path,
                {
                    "schema_version": 1,
                    "map_version": "oldhash",
                    "places": [
                        {"id": 1, "name": "Alpha", "kind": "town", "density": 1.2},
                        {"id": 2, "name": "Removed Town", "kind": "town", "region": 1, "resource": "iron"},
                    ],
                },
            )
            out_doc = {
                "schema_version": 1,
                "places": [
                    {"id": 1, "name": "Alpha", "kind": "town", "density": 1.5, "danger": 2.0},
                ],
            }
            ok, msg = export_continent.check_target_preserves_hand_edits(str(out_path), out_doc)
            self.assertTrue(ok, msg)
            self.assertEqual(msg, "")

    def test_allows_missing_target_file(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cont_missing_") as td:
            out_path = pathlib.Path(td) / "does_not_exist.json"
            ok, msg = export_continent.check_target_preserves_hand_edits(str(out_path), {"places": []})
            self.assertTrue(ok, msg)

    def test_main_refuses_deleted_hand_authored_place_with_zero_writes_and_force_overrides(self) -> None:
        with tempfile.TemporaryDirectory(prefix="cont_main_") as td:
            root = pathlib.Path(td)
            map_dir, travel_path, out_path, grid_path = _make_minimal_continent_fixture(root)
            original_payload = {
                "schema_version": 1,
                "_doc": "existing",
                "source": "design/map/continent-11",
                "grid": [4, 4],
                "km_per_tile": 25.0,
                "regions": [],
                "great_sects": [],
                "minor_sects": [],
                "places": [
                    {"id": 1, "name": "Alpha Town", "kind": "town"},
                    {"id": 99, "name": "Hidden Market", "kind": "market", "black_market": True},
                ],
                "routes": [],
                "arrays": [],
                "origins": {},
                "origin_homes": {},
                "grid_file": "res://grid.bin",
                "qi_file": "",
                "mu": {},
                "legend": {},
            }
            _write_json(out_path, original_payload)
            # Make target older than inputs so mtime guard passes and hand-edit guard is exercised.
            os.utime(out_path, (1000, 1000))
            original_bytes = out_path.read_bytes()

            argv_base = [
                "export_continent.py",
                "--map",
                str(map_dir),
                "--travel",
                str(travel_path),
                "--out",
                str(out_path),
                "--grid",
                str(grid_path),
            ]

            err_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", argv_base),
                mock.patch.object(export_continent, "merge_route_names", return_value=0),
                mock.patch.object(export_continent, "write_grid") as mock_write_grid,
                contextlib.redirect_stderr(err_buf),
            ):
                rc = export_continent.main()

            self.assertEqual(rc, 1)
            self.assertIn("REFUSED", err_buf.getvalue())
            self.assertIn("black_market", err_buf.getvalue())
            mock_write_grid.assert_not_called()
            self.assertEqual(out_path.read_bytes(), original_bytes)
            self.assertFalse(grid_path.exists())

            # Now verify --force overrides and writes both JSON and binary grid.
            out_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", argv_base + ["--force"]),
                mock.patch.object(export_continent, "merge_route_names", return_value=0),
                contextlib.redirect_stdout(out_buf),
            ):
                rc_force = export_continent.main()

            self.assertEqual(rc_force, 0, out_buf.getvalue())
            self.assertTrue(grid_path.is_file())
            updated = json.loads(out_path.read_text(encoding="utf-8"))
            self.assertEqual([p["id"] for p in updated["places"]], [1])


class ExportWorldGuardsTest(unittest.TestCase):
    def test_check_target_not_newer_timestamps(self) -> None:
        mtimes = {
            "target.json": 200.0,
            "src_old.json": 100.0,
            "src_eq.json": 200.0,
            "src_new.json": 300.0,
        }
        with (
            mock.patch.object(export_world.os.path, "exists", return_value=True),
            mock.patch.object(export_world.os.path, "getmtime", side_effect=lambda p: mtimes[p]),
        ):
            # Target strictly newer than all inputs -> refused
            ok_newer, msg_newer = export_world.check_target_not_newer("target.json", ["src_old.json"])
            self.assertFalse(ok_newer)
            self.assertIn("REFUSED", msg_newer)
            self.assertIn("src_old.json", msg_newer)

            # Target equal to newest input -> allowed
            ok_equal, msg_equal = export_world.check_target_not_newer("target.json", ["src_old.json", "src_eq.json"])
            self.assertTrue(ok_equal, msg_equal)

            # Target older than newest input -> allowed
            ok_older, msg_older = export_world.check_target_not_newer("target.json", ["src_old.json", "src_new.json"])
            self.assertTrue(ok_older, msg_older)

            # Empty input list -> allowed
            ok_empty, _ = export_world.check_target_not_newer("target.json", [])
            self.assertTrue(ok_empty)

        with mock.patch.object(export_world.os.path, "exists", return_value=False):
            ok_missing, _ = export_world.check_target_not_newer("missing.json", ["src_old.json"])
            self.assertTrue(ok_missing)

    def _make_fake_export_cls(self, *, errors: list[str] | None = None, payload: dict | None = None):
        built = payload or {
            "sects": [],
            "fallen_sects": [],
            "people": [],
            "events": [],
            "legendary_items": [],
            "hidden_slots": [],
            "tile_secrets": [],
            "living_cast_by_realm": {},
            "data_version": "vtest",
            "depth_sects": [],
            "ties": [],
            "beasts": [],
        }

        class FakeExport:
            def __init__(self, depth_keys=None):
                self.depth_keys = depth_keys
                self.warnings = []
                self.errors = list(errors or [])

            def build(self):
                return built

        return FakeExport

    def test_main_refuses_newer_target_with_zero_writes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="world_refuse_") as td:
            root = pathlib.Path(td)
            src = root / "src.json"
            out = root / "world_history.json"
            _write_json(src, {"src": True})
            _write_json(out, {"sentinel": "do_not_overwrite"})
            os.utime(src, (1000, 1000))
            os.utime(out, (2000, 2000))
            before = out.read_bytes()

            err_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", ["export_world.py"]),
                mock.patch.object(export_world, "OUT", str(out)),
                mock.patch.object(export_world, "_source_input_paths", return_value=[str(src)]),
                mock.patch.object(export_world, "Export") as mock_export,
                contextlib.redirect_stderr(err_buf),
            ):
                rc = export_world.main()

            self.assertEqual(rc, 1)
            self.assertIn("REFUSED", err_buf.getvalue())
            mock_export.assert_not_called()
            self.assertEqual(out.read_bytes(), before)

    def test_main_check_mode_validates_without_writing_even_when_target_newer(self) -> None:
        with tempfile.TemporaryDirectory(prefix="world_check_") as td:
            root = pathlib.Path(td)
            src = root / "src.json"
            out = root / "world_history.json"
            _write_json(src, {"src": True})
            _write_json(out, {"sentinel": "untouched_by_check"})
            os.utime(src, (1000, 1000))
            os.utime(out, (2000, 2000))
            before = out.read_bytes()

            out_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", ["export_world.py", "--check"]),
                mock.patch.object(export_world, "OUT", str(out)),
                mock.patch.object(export_world, "_source_input_paths", return_value=[str(src)]),
                mock.patch.object(export_world, "Export", self._make_fake_export_cls()),
                contextlib.redirect_stdout(out_buf),
            ):
                rc = export_world.main()

            self.assertEqual(rc, 0, out_buf.getvalue())
            summary = json.loads(out_buf.getvalue())
            self.assertFalse(summary["written"])
            self.assertEqual(out.read_bytes(), before)

    def test_main_force_overrides_newer_target_and_writes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="world_force_") as td:
            root = pathlib.Path(td)
            src = root / "src.json"
            out = root / "world_history.json"
            _write_json(src, {"src": True})
            _write_json(out, {"sentinel": "old"})
            os.utime(src, (1000, 1000))
            os.utime(out, (2000, 2000))

            out_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", ["export_world.py", "--force"]),
                mock.patch.object(export_world, "OUT", str(out)),
                mock.patch.object(export_world, "_source_input_paths", return_value=[str(src)]),
                mock.patch.object(export_world, "Export", self._make_fake_export_cls()),
                contextlib.redirect_stdout(out_buf),
            ):
                rc = export_world.main()

            self.assertEqual(rc, 0, out_buf.getvalue())
            summary = json.loads(out_buf.getvalue())
            self.assertTrue(summary["written"])
            written = json.loads(out.read_text(encoding="utf-8"))
            self.assertEqual(written["data_version"], "vtest")

    def test_main_validation_failure_writes_nothing_even_with_force(self) -> None:
        with tempfile.TemporaryDirectory(prefix="world_fail_") as td:
            root = pathlib.Path(td)
            src = root / "src.json"
            out = root / "world_history.json"
            _write_json(src, {"src": True})
            _write_json(out, {"sentinel": "must_stay_intact"})
            before = out.read_bytes()

            out_buf = io.StringIO()
            with (
                mock.patch.object(sys, "argv", ["export_world.py", "--force"]),
                mock.patch.object(export_world, "OUT", str(out)),
                mock.patch.object(export_world, "_source_input_paths", return_value=[str(src)]),
                mock.patch.object(export_world, "Export", self._make_fake_export_cls(errors=["bad sect ref"])),
                contextlib.redirect_stdout(out_buf),
            ):
                rc = export_world.main()

            self.assertEqual(rc, 1)
            self.assertIn("FAILED: bad sect ref", out_buf.getvalue())
            self.assertIn("nothing written", out_buf.getvalue())
            self.assertEqual(out.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
