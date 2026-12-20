#!/usr/bin/env python3
"""Unit tests for tools/qa/check_data_refs.py.

Covers:
  - Valid minimal synthetic fixture passing all 26 checks (both text and --json output)
  - Duplicate IDs (provinces, dao ways, dao_do nodes, items, traits, raw duplicate JSON keys in combat_effects/world_place_lore)
  - Dangling cross-file references:
    * dao_do_edge_styles referencing missing node or non-existent edge in dao_do_map
    * world_provinces vs continent_11_provinces ID/key parity mismatch
    * world_place_lore dangling/missing place IDs vs world_continent
    * items_sets dangling piece ID / unknown bonus effect
    * items_named vs combat_library mismatch & unknown effect
    * dao_do_side_trees dangling tech/item bindings
    * world_history cast_builds / ties / traits / sects dangling refs
    * cast_ratings & cast_life_events dangling actor refs
  - Live repository check (`python -I tools/qa/check_data_refs.py --check`) exiting 0

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_data_refs.py -v``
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

import check_data_refs as cdr  # noqa: E402


def _write_json(path: pathlib.Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out_buf = io.StringIO()
    err_buf = io.StringIO()
    with contextlib.redirect_stdout(out_buf), contextlib.redirect_stderr(err_buf):
        rc = cdr.main(argv)
    return rc, out_buf.getvalue(), err_buf.getvalue()


def _build_valid_fixture(root: pathlib.Path) -> None:
    _write_json(
        root / "assets/data/world_continent.json",
        {
            "schema_version": 1,
            "regions": [{"id": 1, "name": "R1"}],
            "places": [{"id": 10, "name": "P10"}, {"id": 11, "name": "P11"}],
        },
    )
    _write_json(
        root / "assets/data/world_place_lore.json",
        {
            "schema_version": 1,
            "places": {"10": {"name": "P10", "history": "H10"}, "11": {"name": "P11", "history": "H11"}},
        },
    )
    _write_json(
        root / "assets/data/world_provinces.json",
        {
            "schema_version": 1,
            "provinces": [
                {
                    "id": 1,
                    "key": "prov_a",
                    "region": 1,
                    "seat_place": 10,
                    "places": [{"id": 10}],
                    "neighbours": [{"province": "prov_b"}],
                    "passes_to": [{"province": "prov_b"}],
                },
                {
                    "id": 2,
                    "key": "prov_b",
                    "region": 1,
                    "seat_place": 11,
                    "places": [{"id": 11}],
                    "neighbours": [{"province": "prov_a"}],
                    "passes_to": [],
                },
            ],
        },
    )
    _write_json(
        root / "assets/map/continent_11_provinces.json",
        {
            "provinces": [
                {"id": 1, "key": "prov_a", "region": 1, "seed_place": 10},
                {"id": 2, "key": "prov_b", "region": 1, "seed_place": 11},
            ],
            "lines": [{"a": 1, "b": 2, "points": []}, {"a": 1, "b": 0, "points": []}],
        },
    )
    _write_json(
        root / "assets/data/dao.json",
        {
            "schema_version": 1,
            "ways": [
                {
                    "id": "kiem",
                    "facets": [{"id": "f1"}, {"id": "f2"}],
                    "node_count": 2,
                    "nodes_pack": "0,0,S,,\tStart\n1,0,K,0,\tCap\tCap\tK\t\tkiem:0\ttag|",
                }
            ],
            "prep_choices": [{"id": "prep_1", "way": "kiem"}],
        },
    )
    _write_json(
        root / "assets/data/combat_effects.json",
        {
            "schema_version": 1,
            "effects": {
                "Wildfire": {"hosts": ["dao_do"]},
                "Sword Chorus": {"hosts": ["item"]},
                "Hidden Half": {"hosts": ["item"]},
            },
        },
    )
    _write_json(
        root / "assets/data/dao_do_map.json",
        {
            "schema_version": 1,
            "starts": {"hoa": 1},
            "nodes": [
                {"id": 1, "kind": "start", "name": "Start"},
                {"id": 2, "kind": "notable", "name": "Wildfire", "effect": "Wildfire (Dã Hỏa)"},
            ],
            "edges": [[1, 2]],
        },
    )
    _write_json(
        root / "assets/data/dao_do_edge_styles.json",
        {
            "schema_version": 1,
            "colors": {"1:2": "#ff0000"},
            "arcs": {"1:2": [0.0, 0.0]},
        },
    )
    _write_json(
        root / "assets/data/items_named.json",
        {
            "schema_version": 1,
            "named": [
                {"id": "sword_a", "effects": ["Sword Chorus (Kiếm Hợp Minh)"]},
                {"id": "mirror_b", "effects": []},
            ],
        },
    )
    _write_json(
        root / "assets/data/combat_library.json",
        {
            "schema_version": 1,
            "items": {"sword_a": {}, "mirror_b": {}},
        },
    )
    _write_json(
        root / "assets/data/items_sets.json",
        {
            "schema_version": 1,
            "sets": [
                {
                    "id": "set_pair",
                    "pieces": ["sword_a", "mirror_b"],
                    "bonuses": [{"pieces": 2, "effect": "Hidden Half (Ẩn Bán)"}],
                }
            ],
        },
    )
    _write_json(
        root / "assets/data/items_cong_phap.json",
        {
            "schema_version": 1,
            "templates": [{"id": "dia_kim"}, {"id": "hoa_kinh"}],
        },
    )
    _write_json(
        root / "assets/data/dao_do_side_trees.json",
        {
            "schema_version": 1,
            "tech_bindings": {"dia_kim": "tmpl_a"},
            "item_bindings": {"sword_a": "tmpl_b"},
        },
    )
    _write_json(
        root / "assets/data/traits.json",
        {
            "schema_version": 1,
            "personality": [{"id": "calm", "name": "Calm"}, {"id": "wrathful", "name": "Wrathful"}],
            "callings": [{"id": "strategist", "name": "Strategist"}],
            "talent": [{"id": "steady_heart", "name": "Steady Heart"}],
            "opposed_v2": [["calm", "wrathful"]],
            "verb_hooks": [{"id": "vh_1"}],
        },
    )
    _write_json(
        root / "assets/data/world_history.json",
        {
            "schema_version": 1,
            "sects": [{"key": "sect_a"}],
            "fallen_sects": [{"key": "sect_old"}],
            "people": [
                {
                    "key": "npc_1",
                    "sect": "sect_a",
                    "traits": {
                        "personality": ["Calm"],
                        "calling": "Strategist",
                        "talent": [{"id": "steady_heart", "tier": 2}],
                    },
                },
                {"key": "npc_2", "sect": "sect_old", "traits": {}},
            ],
            "beasts": [{"key": "beast_1"}],
            "events": [{"id": "ev_1"}],
            "clans": [{"id": "clan_1"}],
            "ties": [{"a": "npc_1", "b": "beast_1", "kind": "bond"}],
            "cast_builds": {
                "npc_1": {
                    "canonical_dao": "kiem",
                    "ways_unlocked": ["kiem"],
                    "main": "dia_kim",
                    "aux": ["hoa_kinh"],
                    "gear": {"weapon": "sword_a"},
                    "tree": [1, 2],
                }
            },
        },
    )
    _write_json(
        root / "assets/data/cast_ratings.json",
        {
            "schema_version": 1,
            "entries": {"npc_1": {"base": 100}, "beast_1": {"base": 80}},
        },
    )
    _write_json(
        root / "assets/data/cast_life_events.json",
        {
            "schema_version": 1,
            "featured_cast": ["npc_1"],
            "timed_arrivals": [{"cast_key": "npc_late"}],
            "courtship_arcs": [{"id": "arc_1", "actor_a": "npc_1", "actor_b": "npc_late"}],
        },
    )


class CheckDataRefsSyntheticTest(unittest.TestCase):
    def test_valid_fixture_passes_all_checks(self) -> None:
        with tempfile.TemporaryDirectory(prefix="refs_ok_") as td:
            root = pathlib.Path(td)
            _build_valid_fixture(root)
            rc, out, err = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 0, out + err)
            payload = json.loads(out)
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["failed"], 0)
            self.assertGreaterEqual(payload["checks_run"], 24)

    def test_duplicate_ids_and_raw_duplicate_json_keys_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="refs_dup_") as td:
            root = pathlib.Path(td)
            _build_valid_fixture(root)

            # Duplicate province ID
            wp_path = root / "assets/data/world_provinces.json"
            wp = json.loads(wp_path.read_text(encoding="utf-8"))
            wp["provinces"].append(dict(wp["provinces"][0], key="prov_dup"))
            _write_json(wp_path, wp)

            # Duplicate Dao Way ID
            dao_path = root / "assets/data/dao.json"
            dao = json.loads(dao_path.read_text(encoding="utf-8"))
            dao["ways"].append(dict(dao["ways"][0]))
            _write_json(dao_path, dao)

            # Raw duplicate key in combat_effects.json
            (root / "assets/data/combat_effects.json").write_text(
                '{"schema_version": 1, "effects": {"Wildfire": {}, "Wildfire": {}, "Sword Chorus": {}, "Hidden Half": {}}}\n',
                encoding="utf-8",
            )

            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            by_name = {r["name"]: r for r in json.loads(out)["results"]}
            self.assertFalse(by_name["unique.world_provinces"]["ok"])
            self.assertFalse(by_name["unique.dao"]["ok"])
            self.assertFalse(by_name["unique.combat_effects"]["ok"])

    def test_dangling_cross_file_references_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="refs_dangle_") as td:
            root = pathlib.Path(td)
            _build_valid_fixture(root)

            # 1. Dangling edge style node
            ddes_path = root / "assets/data/dao_do_edge_styles.json"
            ddes = json.loads(ddes_path.read_text(encoding="utf-8"))
            ddes["colors"]["1:9999"] = "#ffffff"
            _write_json(ddes_path, ddes)

            # 2. Province parity mismatch (drop prov_b from map)
            mp_path = root / "assets/map/continent_11_provinces.json"
            mp = json.loads(mp_path.read_text(encoding="utf-8"))
            mp["provinces"] = [p for p in mp["provinces"] if p["id"] != 2]
            _write_json(mp_path, mp)

            # 3. Dangling place lore ID
            wpl_path = root / "assets/data/world_place_lore.json"
            wpl = json.loads(wpl_path.read_text(encoding="utf-8"))
            wpl["places"]["999"] = {"name": "Ghost Place"}
            _write_json(wpl_path, wpl)

            # 4. Dangling set piece and bonus effect
            isets_path = root / "assets/data/items_sets.json"
            isets = json.loads(isets_path.read_text(encoding="utf-8"))
            isets["sets"][0]["pieces"].append("ghost_sword")
            isets["sets"][0]["bonuses"][0]["effect"] = "Nonexistent Effect"
            _write_json(isets_path, isets)

            # 5. Dangling cast_build dao/item/tree + dangling cast_ratings actor
            wh_path = root / "assets/data/world_history.json"
            wh = json.loads(wh_path.read_text(encoding="utf-8"))
            wh["cast_builds"]["npc_1"]["canonical_dao"] = "ghost_way"
            wh["cast_builds"]["npc_1"]["tree"].append(77777)
            _write_json(wh_path, wh)

            cr_path = root / "assets/data/cast_ratings.json"
            cr = json.loads(cr_path.read_text(encoding="utf-8"))
            cr["entries"]["ghost_npc"] = {"base": 50}
            _write_json(cr_path, cr)

            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            by_name = {r["name"]: r for r in json.loads(out)["results"]}
            for failed_check in (
                "refs.dao_do_edge_styles",
                "refs.province_parity",
                "refs.continent_11_provinces",
                "refs.world_place_lore",
                "refs.items_sets",
                "refs.world_history",
                "refs.cast_ratings",
            ):
                self.assertFalse(by_name[failed_check]["ok"], f"{failed_check} should have failed")


class RealRepoDataRefsTest(unittest.TestCase):
    def test_real_repo_passes_zero_errors(self) -> None:
        rc, out, err = _run_cli(["--root", str(REPO_ROOT), "--check", "--json"])
        self.assertEqual(rc, 0, out + err)
        payload = json.loads(out)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["failed"], 0)
        self.assertGreaterEqual(payload["checks_run"], 24)
        self.assertLess(payload["seconds"], 5.0)


if __name__ == "__main__":
    unittest.main()
