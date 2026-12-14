#!/usr/bin/env python3
"""Contract unit tests for static compendium site exporters (pure Python, mocked data).

Covers:
  1. `tools/site/export_planner.py`:
     - Field-by-field parity by ID between browser belt pills (`_extract_combat_belt_pills`)
       and WASM lib belt pills (`build_wasm_lib()["library"]["combat_belt_pills"]`)
     - Filtering of unknown effects, invalid triggers, missing IDs, non-dict entries,
       and duplicate ID handling
  2. `tools/site/export_characters.py`:
     - `resolve_rating()` behavior via `build_dataset()` with synthetic data:
       tied ratings, realm & beast sub-rank boundaries, Formula E power interpolation,
       and unrated living/dead/beast characters

Run:
  FC_NO_AUTOBUILD=1 python -I -W default -m unittest discover -s tests/unit/tools -p "test_site_export_contracts.py" -v
"""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest.mock import patch

os.environ.setdefault("FC_NO_AUTOBUILD", "1")
REPO_ROOT = Path(__file__).resolve().parents[3]
SITE_TOOLS_DIR = REPO_ROOT / "tools" / "site"
if str(SITE_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(SITE_TOOLS_DIR))

import common as site_common  # noqa: E402
import export_characters  # noqa: E402
import export_planner  # noqa: E402


BELT_CONTRACT_FIELDS: tuple[str, ...] = (
    "trigger",
    "threshold",
    "effect",
    "belt_pill_mode",
    "value",
    "dan_doc",
)


def _make_planner_mock_data(recipes: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "combat_engine.json": {"_doc": "strip me", "K": {"hp": 100}},
        "combat_library.json": {"arts": {"a1": {"c_art": 1.0, "rule": "prose"}}},
        "combat_effects.json": {"effects": {"e1": {"on": "pulse", "rule": "prose"}}},
        "items_sets.json": {"sets": []},
        "items_recipes.json": {"recipes": recipes},
        "combat_rankings.json": {
            "anchors": [0.0, 200.0, 400.0, 600.0, 800.0],
            "ladders": [],
            "k_min": -256,
            "k_max": 256,
            "rung_div": 32,
            "cold_step": 64,
            "prior_games": 1.0,
        },
        "combat_reference_fighters.json": {
            "fighters": {
                "typical": [{"name": "Typ0", "realm": 0}],
                "top_end": [{"name": "Top0", "realm": 0}],
                "top_end_the_tu": [{"name": "Body0", "realm": 0}],
            }
        },
        "cultivation_realms.json": {
            "realms": [
                {"id": "luyen_khi", "power_base": 100},
                {"id": "truc_co", "power_base": 1000},
                {"id": "ket_dan", "power_base": 10000},
                {"id": "nguyen_anh", "power_base": 100000},
                {"id": "hoa_than", "power_base": 1000000},
            ]
        },
    }


def _make_characters_mock_data(
    people: list[dict[str, Any]],
    beasts: list[dict[str, Any]],
    ratings_entries: dict[str, dict[str, Any]],
    anchors: list[float],
    power_bases: list[int],
) -> dict[str, Any]:
    realm_ids = ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"]
    realms = [
        {
            "id": rid,
            "name": f"Realm {idx}",
            "stage_names": ["Early", "Mid", "Late", "Peak"],
            "power_base": power_bases[idx],
        }
        for idx, rid in enumerate(realm_ids)
    ]
    return {
        "world_history.json": {
            "world_data_version": 1,
            "data_version": "test-1",
            "start_year": 1200,
            "sects": [],
            "fallen_sects": [],
            "people": people,
            "beasts": beasts,
            "ties": [],
            "events": [],
            "cast_builds": {},
        },
        "cast_ratings.json": {
            "data_version": "test-r1",
            "asset_digest": "deadbeef",
            "entries": ratings_entries,
        },
        "combat_rankings.json": {
            "anchors": anchors,
            "k_max": 256,
        },
        "cultivation_realms.json": {"realms": realms},
        "items_cong_phap.json": {"templates": []},
        "items_named.json": {"named": []},
        "items_sets.json": {"sets": []},
        "items_artifacts.json": {"bases": [], "grades": []},
        "traits.json": {},
        "world_continent.json": {"places": [], "regions": []},
        "character_elements.json": {"elements": {}, "variants": []},
        "character_stat_labels.json": {"labels": {}},
        "dao.json": {"ways": []},
        "combat_library.json": {"arts": {}},
        "cast_life_events.json": {"timed_arrivals": []},
    }


class PlannerBeltPillContractTests(unittest.TestCase):
    def test_browser_and_wasm_belt_pills_match_field_by_field_by_id(self) -> None:
        recipes = [
            {
                "id": "pill_heal",
                "name": "Spring Pill",
                "desc": "Restores HP",
                "min_level": 1,
                "price": 120,
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.45,
                    "effect": "heal_hp_pct",
                    "value": 0.25,
                    "dan_doc": 1,
                },
            },
            {
                "id": "pill_qi",
                "name": "Qi Pill",
                "min_level": 2,
                "price": 200,
                "combat_belt": {
                    "trigger": " QI_BELOW ",
                    "threshold": 0.30,
                    "effect": " GAIN_QI_PCT ",
                    "value": 0.35,
                    "dan_doc": 2,
                },
            },
            {
                "id": "pill_cleanse",
                "name": "Cleanse Pill",
                "min_level": 3,
                "price": 350,
                "combat_belt": {
                    "trigger": "debuffs_gte",
                    "threshold": 2,
                    "effect": "cleanse_debuffs",
                    "value": 2,
                    "dan_doc": 1,
                },
            },
            {
                "id": "pill_soul",
                "name": "Soul Guard Pill",
                "min_level": 4,
                "price": 500,
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.60,
                    "effect": "soul_shield_pct",
                    "value": 0.20,
                    "dan_doc": 3,
                },
            },
        ]
        mock_files = _make_planner_mock_data(recipes)

        browser_pills = export_planner._extract_combat_belt_pills(
            mock_files["items_recipes.json"], {}, {}
        )
        with patch.object(export_planner, "load_data", side_effect=lambda fn: mock_files[fn]):
            wasm_lib = export_planner.build_wasm_lib()

        wasm_pills = wasm_lib["library"]["combat_belt_pills"]
        browser_by_id = {p["id"]: p["combat_belt"] for p in browser_pills}

        self.assertEqual(len(browser_pills), 4)
        self.assertEqual(set(browser_by_id.keys()), set(wasm_pills.keys()))

        expected_modes = {
            "pill_heal": 1,
            "pill_qi": 2,
            "pill_cleanse": 3,
            "pill_soul": 4,
        }
        for rid, b_cb in browser_by_id.items():
            w_cb = wasm_pills[rid]
            self.assertEqual(b_cb["belt_pill_mode"], expected_modes[rid], rid)
            for field in BELT_CONTRACT_FIELDS:
                self.assertIn(field, b_cb, f"browser pill {rid} missing {field}")
                self.assertIn(field, w_cb, f"wasm pill {rid} missing {field}")
                self.assertEqual(
                    b_cb[field],
                    w_cb[field],
                    f"field drift on {rid}.{field}: browser={b_cb[field]!r} vs wasm={w_cb[field]!r}",
                )

    def test_unknown_effects_invalid_triggers_and_malformed_entries_are_excluded_consistently(self) -> None:
        recipes = [
            {
                "id": "good_pill",
                "name": "Valid Pill",
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.5,
                    "effect": "heal_hp_pct",
                    "value": 0.2,
                    "dan_doc": 1,
                },
            },
            {
                "id": "bad_effect_pill",
                "name": "Unknown Effect",
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.5,
                    "effect": "teleport_moon",
                    "value": 1.0,
                    "dan_doc": 0,
                },
            },
            {
                "id": "bad_trigger_pill",
                "name": "Unknown Trigger",
                "combat_belt": {
                    "trigger": "on_full_moon",
                    "threshold": 0.5,
                    "effect": "heal_hp_pct",
                    "value": 0.2,
                    "dan_doc": 0,
                },
            },
            {
                "id": "",
                "name": "Empty ID",
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.5,
                    "effect": "heal_hp_pct",
                    "value": 0.2,
                },
            },
            {
                "id": "not_belt_pill",
                "name": "Regular Elixir",
                "combat_belt": None,
            },
        ]
        mock_files = _make_planner_mock_data(recipes)

        browser_pills = export_planner._extract_combat_belt_pills(
            mock_files["items_recipes.json"], {}, {}
        )
        with patch.object(export_planner, "load_data", side_effect=lambda fn: mock_files[fn]):
            wasm_lib = export_planner.build_wasm_lib()

        wasm_pills = wasm_lib["library"]["combat_belt_pills"]
        self.assertEqual([p["id"] for p in browser_pills], ["good_pill"])
        self.assertEqual(list(wasm_pills.keys()), ["good_pill"])

    def test_duplicate_belt_pill_ids_are_detected_against_wasm_map_contract(self) -> None:
        recipes = [
            {
                "id": "dup_pill",
                "name": "First Version",
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.4,
                    "effect": "heal_hp_pct",
                    "value": 0.15,
                    "dan_doc": 1,
                },
            },
            {
                "id": "dup_pill",
                "name": "Second Version",
                "combat_belt": {
                    "trigger": "hp_below",
                    "threshold": 0.5,
                    "effect": "heal_hp_pct",
                    "value": 0.30,
                    "dan_doc": 2,
                },
            },
        ]
        mock_files = _make_planner_mock_data(recipes)

        browser_pills = export_planner._extract_combat_belt_pills(
            mock_files["items_recipes.json"], {}, {}
        )
        with patch.object(export_planner, "load_data", side_effect=lambda fn: mock_files[fn]):
            wasm_lib = export_planner.build_wasm_lib()

        wasm_pills = wasm_lib["library"]["combat_belt_pills"]
        # Browser returns list preserving duplicates while WASM dict collapses by ID (last wins):
        # verifying len(browser) != len(wasm) reliably catches silent duplicate-ID collisions!
        self.assertEqual(len(browser_pills), 2)
        self.assertEqual(len(wasm_pills), 1)
        self.assertEqual(wasm_pills["dup_pill"]["value"], 0.30)
        self.assertEqual(wasm_pills["dup_pill"]["dan_doc"], 2)


class CharactersResolveRatingContractTests(unittest.TestCase):
    def _build_synthetic_characters(
        self,
        people: list[dict[str, Any]],
        beasts: list[dict[str, Any]],
        ratings_entries: dict[str, dict[str, Any]],
        anchors: list[float] | None = None,
        power_bases: list[int] | None = None,
    ) -> dict[str, Any]:
        anchors_use = anchors or [0.0, 200.0, 400.0, 600.0, 800.0]
        power_bases_use = power_bases or [100, 1000, 10000, 100000, 1000000]
        mock_files = _make_characters_mock_data(
            people, beasts, ratings_entries, anchors_use, power_bases_use
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            with (
                patch.object(export_characters, "load_data", side_effect=lambda fn: mock_files[fn]),
                patch.object(export_characters, "load_l10n", return_value=({}, {})),
            ):
                return export_characters.build_dataset(repo_root=Path(tmpdir))

    def test_tied_ratings_break_deterministically_by_name_then_id(self) -> None:
        people = [
            {"key": "char_z", "name": "Bạch Vân", "alive": True, "realm": "ket_dan", "stage": 1, "born": 1150},
            {"key": "char_a", "name": "Bạch Vân", "alive": True, "realm": "ket_dan", "stage": 1, "born": 1150},
            {"key": "char_m", "name": "An Hòa", "alive": True, "realm": "ket_dan", "stage": 2, "born": 1140},
        ]
        ratings = {
            "char_z": {"base": 400.0, "fights": 20},
            "char_a": {"base": 400.0, "fights": 18},
            "char_m": {"base": 400.0, "fights": 25},
        }
        ds = self._build_synthetic_characters(people, [], ratings)
        by_id = {c["id"]: c for c in ds["characters"]}

        # All tied at elo=400.0 -> sorted by (name, id): An Hòa (char_m) < Bạch Vân (char_a) < Bạch Vân (char_z)
        self.assertEqual([c["id"] for c in ds["characters"]], ["char_m", "char_a", "char_z"])
        self.assertEqual(by_id["char_m"]["rating"]["global_rank"], 1)
        self.assertEqual(by_id["char_a"]["rating"]["global_rank"], 2)
        self.assertEqual(by_id["char_z"]["rating"]["global_rank"], 3)
        self.assertEqual(by_id["char_m"]["rating"]["sub_rank"], 1)
        self.assertEqual(by_id["char_a"]["rating"]["sub_rank"], 2)
        self.assertEqual(by_id["char_z"]["rating"]["sub_rank"], 3)

    def test_sub_rank_boundaries_partition_living_realms_and_beasts_independently(self) -> None:
        people = [
            {"key": "kd_top", "name": "KD One", "alive": True, "realm": "ket_dan", "stage": 3, "born": 1100},
            {"key": "kd_two", "name": "KD Two", "alive": True, "realm": "ket_dan", "stage": 1, "born": 1120},
            {"key": "lk_top", "name": "LK One", "alive": True, "realm": "luyen_khi", "stage": 2, "born": 1180},
            {"key": "lk_two", "name": "LK Two", "alive": True, "realm": "luyen_khi", "stage": 0, "born": 1185},
        ]
        beasts = [
            {"key": "beast_hi", "name_hv": "Thanh Long", "alive": True, "realm": "ket_dan", "stage": 2, "born": 900},
            {"key": "beast_lo", "name_hv": "Hỏa Hồ", "alive": True, "realm": "luyen_khi", "stage": 1, "born": 1170},
        ]
        ratings = {
            "kd_top": {"base": 500.0, "fights": 30},
            "beast_hi": {"base": 450.0, "fights": 12},
            "kd_two": {"base": 410.0, "fights": 22},
            "lk_top": {"base": 120.0, "fights": 15},
            "beast_lo": {"base": 90.0, "fights": 10},
            "lk_two": {"base": 50.0, "fights": 8},
        }
        ds = self._build_synthetic_characters(people, beasts, ratings)
        by_id = {c["id"]: c for c in ds["characters"]}

        # Global ranks span ALL rated people + beasts
        self.assertEqual(by_id["kd_top"]["rating"]["global_rank"], 1)
        self.assertEqual(by_id["beast_hi"]["rating"]["global_rank"], 2)
        self.assertEqual(by_id["kd_two"]["rating"]["global_rank"], 3)
        self.assertEqual(by_id["lk_top"]["rating"]["global_rank"], 4)
        self.assertEqual(by_id["beast_lo"]["rating"]["global_rank"], 5)
        self.assertEqual(by_id["lk_two"]["rating"]["global_rank"], 6)

        # Sub-ranks reset per living realm AND separately for beasts (even when realms overlap!)
        self.assertEqual(by_id["kd_top"]["rating"]["sub_rank"], 1)
        self.assertEqual(by_id["kd_two"]["rating"]["sub_rank"], 2)
        self.assertEqual(by_id["lk_top"]["rating"]["sub_rank"], 1)
        self.assertEqual(by_id["lk_two"]["rating"]["sub_rank"], 2)
        self.assertEqual(by_id["beast_hi"]["rating"]["sub_rank"], 1)
        self.assertEqual(by_id["beast_lo"]["rating"]["sub_rank"], 2)

    def test_power_interpolation_matches_formula_e_at_anchors_midpoints_and_extremes(self) -> None:
        anchors = [0.0, 200.0, 400.0, 600.0, 800.0]
        power_bases = [100, 1000, 10000, 100000, 1000000]
        test_elos = {
            "p_below": -100.0,  # below anchor[0] -> extrapolates on segment 0
            "p_a0": 0.0,        # exact anchor 0 -> 100
            "p_mid0": 100.0,    # midpoint segment 0 -> 100 * sqrt(10) ~= 316
            "p_a2": 400.0,      # exact anchor 2 -> 10000
            "p_mid3": 700.0,    # midpoint segment 3 -> 100000 * sqrt(10) ~= 316000
            "p_above": 900.0,   # above top anchor -> extrapolates on segment 3 -> 3160000
        }
        people = [
            {"key": cid, "name": cid, "alive": True, "realm": "ket_dan", "stage": 0, "born": 1150}
            for cid in test_elos
        ]
        ratings = {cid: {"base": elo, "fights": 10} for cid, elo in test_elos.items()}
        ds = self._build_synthetic_characters(
            people, [], ratings, anchors=anchors, power_bases=power_bases
        )
        by_id = {c["id"]: c for c in ds["characters"]}

        for cid, elo in test_elos.items():
            expected_power = site_common.power_number(elo, anchors, [float(b) for b in power_bases])
            self.assertEqual(by_id[cid]["rating"]["power"], expected_power, cid)
            self.assertEqual(by_id[cid]["rating"]["elo"], elo, cid)
            self.assertEqual(by_id[cid]["rating"]["fights"], 10, cid)

        # Spot-check exact anchor & midpoint values
        self.assertEqual(by_id["p_a0"]["rating"]["power"], 100)
        self.assertEqual(by_id["p_mid0"]["rating"]["power"], 316)
        self.assertEqual(by_id["p_a2"]["rating"]["power"], 10000)
        self.assertEqual(by_id["p_mid3"]["rating"]["power"], 316000)
        self.assertLess(by_id["p_below"]["rating"]["power"], 100)
        self.assertGreater(by_id["p_above"]["rating"]["power"], 1000000)

    def test_unrated_living_dead_and_beast_characters_return_none_and_sort_after_rated(self) -> None:
        people = [
            {"key": "rated_one", "name": "Rated Hero", "alive": True, "realm": "luyen_khi", "stage": 0, "born": 1180},
            {"key": "unrated_live", "name": "Unrated Elder", "alive": True, "realm": "hoa_than", "stage": 3, "born": 700},
            {"key": "unrated_dead", "name": "Ancient Founder", "alive": False, "peak_realm": "hoa_than", "born": 200, "died": 800},
        ]
        beasts = [
            {"key": "unrated_beast", "name_hv": "Wild Fox", "alive": True, "realm": "truc_co", "stage": 0, "born": 1140},
        ]
        ratings = {
            "rated_one": {"base": 10.0, "fights": 5},
        }
        ds = self._build_synthetic_characters(people, beasts, ratings)
        by_id = {c["id"]: c for c in ds["characters"]}

        self.assertEqual(ds["counts"]["rated"], 1)
        self.assertIsNotNone(by_id["rated_one"]["rating"])
        self.assertIsNone(by_id["unrated_live"]["rating"])
        self.assertIsNone(by_id["unrated_dead"]["rating"])
        self.assertIsNone(by_id["unrated_beast"]["rating"])
        # Rated entry sorts strictly ahead of higher-realm unrated entries
        self.assertEqual(ds["characters"][0]["id"], "rated_one")


if __name__ == "__main__":
    unittest.main()
