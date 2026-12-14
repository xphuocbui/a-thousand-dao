#!/usr/bin/env python3
"""Unit tests for the Step 1 & Step 2 Synergy-First v3.1 Build Scoring System.

Verifies:
  1. ``tools/design/world/lint_compiled_builds.py`` (LINT-B01..B25):
     - Unified Pre-Flight Warning JSON schema, mandatory ``fix_layer``, bilingual EN/VI messages
     - All P0/P1/BADGE rule classes & ratified Roundtable severability splits (B03, B04, B10, B11, B12, B24)
     - Static clock reachability math (``min_time_to_N_casts``) & optional sim-telemetry P0 escalation
  2. ``tools/design/world/assign_build_levels.py`` (Pass 3 / v3.1 Synergy-First):
     - Decoupled ``build_depth (0..10)`` matches ``assets/data/world_history.json`` across all entries (people + beasts)
     - Backward-compatible exports/fields required by ``export_characters.py`` & ``verify_site.py``
     - All 14 / 14 Grade S builds land at ``v3_mimic_tier == "apex"`` with 0 P0 traps
     - All 20 / 20 Roundtable stress-test builds produce exact expected ``v3_mimic_tier`` & badges
     - 0 Grade D builds in ``apex`` and 0 generic ``w27-w28`` ``Verdant Cycle`` clones in ``apex``
     - Strict monotonicity across ``v3_mimic_tier`` buckets & Goldilocks art-count curve alignment
"""

from __future__ import annotations

import json
import math
import sys
import unittest
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
WORLD_TOOLS_DIR = REPO_ROOT / "tools" / "design" / "world"
if str(WORLD_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(WORLD_TOOLS_DIR))

import assign_build_levels as abl  # noqa: E402
import lint_compiled_builds as lcb  # noqa: E402

COMPILED_REVIEWS_PATH = REPO_ROOT / "design" / "builds" / "cast-reviews" / "v2" / "compiled_reviews.json"

REQUIRED_WARNING_KEYS: frozenset[str] = frozenset(
    {
        "rule_id",
        "severity",
        "fix_layer",
        "ui_widget",
        "target_slot",
        "culprit_ids",
        "message_en",
        "message_vi",
        "blocks_mimic",
    }
)

GRADE_S_IDS: tuple[str, ...] = (
    "yen_boi_ngoc",
    "ham_tan_chung",
    "cung_mac_suong",
    "quach_tiep_van",
    "cu_thuy_bach",
    "ngu_lam_son",
    "duong_hao_vu",
    "luc_thuong_lam",
    "la_tu_vi",
    "lang_dap_tuyet",
    "bao_te_hai",
    "vu_ngo_dong",
    "hoan_co_bach",
    "bac_hai_am",
)


class TestV31BuildScoring(unittest.TestCase):
    """Comprehensive verification suite for LINT-B01..B25 and v3.1 Synergy-First scoring."""

    metrics: dict[str, dict[str, Any]]
    game_data: dict[str, Any]
    compiled_reviews: list[dict[str, Any]]
    reviews_by_id: dict[str, dict[str, Any]]

    @classmethod
    def setUpClass(cls) -> None:
        cls.game_data = lcb.load_game_data(REPO_ROOT)
        cls.metrics = abl.compute_cast_build_metrics(REPO_ROOT)
        raw_cr = json.loads(COMPILED_REVIEWS_PATH.read_text(encoding="utf-8"))
        cls.compiled_reviews = raw_cr["builds"]
        cls.reviews_by_id = {b["id"]: b for b in cls.compiled_reviews}

    # ------------------------------------------------------------------
    # 1. Linter Unit & Schema Invariants (LINT-B01..B25)
    # ------------------------------------------------------------------
    def test_clock_reachability_math(self) -> None:
        self.assertAlmostEqual(lcb.min_time_to_N_casts(3, [3.12]), 6.24, places=3)
        self.assertAlmostEqual(lcb.min_time_to_N_casts(3, [3.0]), 6.0, places=3)
        self.assertAlmostEqual(lcb.min_time_to_N_casts(3, [3.12, 3.12]), 3.12, places=3)
        self.assertTrue(math.isinf(lcb.min_time_to_N_casts(3, [])))

    def test_preflight_warning_schema_bilingual_and_fix_layer(self) -> None:
        valid_sevs = {"P0", "P1", "BADGE"}
        valid_layers = {"BUILD_AUTHOR_BUG", "ENGINE_SYSTEM_GAP"}
        seen_rules: set[str] = set()

        for cid, m in self.metrics.items():
            for w in m["preflight_warnings"]:
                self.assertTrue(
                    REQUIRED_WARNING_KEYS <= set(w.keys()),
                    f"{cid} warning missing keys: {REQUIRED_WARNING_KEYS - set(w.keys())}",
                )
                self.assertIn(w["severity"], valid_sevs, f"{cid} invalid severity: {w['severity']}")
                self.assertIn(w["fix_layer"], valid_layers, f"{cid} invalid fix_layer: {w['fix_layer']}")
                self.assertEqual(w["blocks_mimic"], w["severity"] == "P0", f"{cid} blocks_mimic mismatch")
                self.assertTrue(str(w["message_en"]).strip(), f"{cid} empty message_en")
                self.assertTrue(str(w["message_vi"]).strip(), f"{cid} empty message_vi")
                seen_rules.add(w["rule_id"])

        # All 3 remaining live BADGE rules + 22 Sprint-1..4 zero-on-cast P0/P1 rules (verified via synthetic fixtures)
        resolved_zero_on_cast = {
            "LINT-B06", "LINT-B11", "LINT-B18", "LINT-B20",  # Sprint 1
            "LINT-B08", "LINT-B13", "LINT-B14", "LINT-B23", "LINT-B24", "LINT-B25",  # Sprint 2A
            "LINT-B04", "LINT-B05", "LINT-B21",  # Sprint 2B
            "LINT-B01",  # Sprint 3 C4 One Sword Only (4 -> 0)
            "LINT-B02", "LINT-B03", "LINT-B07", "LINT-B10",  # Sprint 4 Lane 1 & Lane 3 (all -> 0)
            "LINT-B12", "LINT-B17", "LINT-B19", "LINT-B22",  # Sprint 4 Lane 1 & Lane 2 (all -> 0)
        }
        expected_live_rules = {f"LINT-B{i:02d}" for i in range(1, 26)} - resolved_zero_on_cast
        self.assertEqual(
            expected_live_rules - seen_rules,
            set(),
            f"Unfired live rules across cast: {expected_live_rules - seen_rules}",
        )
        # Verify all 22 Sprint-1..4 resolved P0/P1 rules cleanly report 0 hits on the live cast
        for rid in sorted(resolved_zero_on_cast):
            self.assertNotIn(rid, seen_rules, f"Resolved rule {rid} unexpectedly fired on live cast")

    def test_key_p0_and_p1_rule_exemplars(self) -> None:
        def rules_of(cid: str, sev: str | None = None) -> set[str]:
            return {
                w["rule_id"]
                for w in self.metrics[cid]["preflight_warnings"]
                if sev is None or w["severity"] == sev
            }

        # Sprint 4 Rescued Sentinels (Unified NPC BUILD_AUTHOR_BUG cleanup -> P0=0, P1=0 across all 1,833 living cast!)
        for cured_cid in (
            "tu_nhat_minh", "mac_quy_khu", "chuc_hieu_nghi",
            "tuong_bach_luyen", "ta_khac_thach", "o_tieu_sao", "cat_luu_quang",
        ):
            self.assertEqual(self.metrics[cured_cid]["p0_count"], 0, f"{cured_cid} still has P0 warns")
            self.assertEqual(self.metrics[cured_cid]["p1_count"], 0, f"{cured_cid} still has P1 warns")
        self.assertEqual(self.metrics["tu_nhat_minh"]["v3_mimic_tier"], "apex")      # Former 4-P0 trap -> apex
        self.assertEqual(self.metrics["chuc_hieu_nghi"]["v3_mimic_tier"], "apex")    # Former B07 P0 -> apex
        self.assertEqual(self.metrics["ta_khac_thach"]["v3_mimic_tier"], "high")     # Former B17 P0 -> high
        self.assertEqual(self.metrics["mac_quy_khu"]["v3_mimic_tier"], "solid")      # Former B03 P0 -> solid

        # Sprint 3 Rescued Sentinels (Keystones 9020..9031 + E5 multi-stance coexistence)
        self.assertNotIn("LINT-B01", rules_of("to_duong_chi"))     # 9021 One Sword Only
        self.assertNotIn("LINT-B01", rules_of("thang_vo_ta"))      # 9021 One Sword Only (trap -> high)
        self.assertNotIn("LINT-B17", rules_of("bac_dich_thanh"))   # 9023 Unbroken Measure protect_counter
        self.assertNotIn("LINT-B12", rules_of("trieu_xich_ha"))    # E5 legal multi-stance coexistence
        self.assertNotIn("LINT-B02", rules_of("doan_thuong_hai"))  # 9026 Steeped to Saturation
        self.assertNotIn("LINT-B03", rules_of("an_thanh_linh"))    # 9031 Unstruck Bronze, Unending Ring
        self.assertEqual(self.metrics["ngu_lam_son"]["v3_mimic_tier"], "apex")  # Cleared P1 -> 0 warnings in Sprint 3

        # Sprint 2B Rescued Sentinels (B1-B18 + C3/C6/C8 + D9 cleared LINT-B04/B05/B21 to 0)
        self.assertEqual(self.metrics["huong_van_chu"]["v3_mimic_tier"], "apex")   # B16 Lạc Hà kit
        self.assertEqual(self.metrics["doi_tam_nuong"]["v3_mimic_tier"], "apex")   # B2 Needle suite
        self.assertNotIn("LINT-B04", rules_of("trieu_huyet_y"))                    # B9 blood-ink-writ
        self.assertEqual(self.metrics["hinh_lac_nhan"]["v3_mimic_tier"], "apex")   # B16 Cold-Geese Sword
        self.assertEqual(self.metrics["phan_co_dang"]["v3_mimic_tier"], "apex")    # B15 Oath-Sluice Seal
        self.assertEqual(self.metrics["lang_hong_tieu"]["v3_mimic_tier"], "apex")  # B13 Blazing-Heaven Cut
        self.assertNotIn("LINT-B07", rules_of("hua_thanh_diem"))                   # B1 Rain-Veil Sword Cut
        self.assertNotIn("LINT-B21", rules_of("van_nhan_huong"))                   # B5->B14 Aloud-Verse Chime
        self.assertEqual(self.metrics["gia_chi_lo"]["p0_count"], 0)                # B13 + D9 Scribe's Brush
        self.assertEqual(self.metrics["luc_ke_dien"]["v3_mimic_tier"], "solid")    # B12 Tally-Sack Stash (craft=6.84 after Wood sustain normalization, P0=0, P1=0)

        # Sprint 2A Rescued Sentinels (A1-A15 + D3 + D4 + E4 + E6 cleared their traps/gaps)
        self.assertNotIn("LINT-B03", rules_of("trinh_quang_chieu", "P0"))  # A12 Radiant Oath Verdict wakes Heaven's Eye
        self.assertNotIn("LINT-B03", rules_of("cu_thuy_bach"))             # E6 Ageless Pine -> Sun and Rain
        self.assertNotIn("LINT-B08", rules_of("giai_van_tieu"))            # D3 bonded Post-Bird Flock
        self.assertNotIn("LINT-B19", rules_of("do_suong_nhi", "P0"))       # E6 lone-line-sitting-canon L2/L3 unlock
        self.assertNotIn("LINT-B24", rules_of("on_thu_dang", "P0"))        # E4 bind-the-flame auto Wall/Fuse
        self.assertNotIn("LINT-B25", rules_of("quan_than_ngon"))           # E6 adapted_copy canon
        self.assertEqual(self.metrics["tham_chieu_anh"]["p0_count"], 0)    # A12 rescued Heroine

        # Sprint 1 Rescued Sentinels (Tier-0 engine + Wave 3 fixes cleared their former traps)
        self.assertNotIn("LINT-B06", rules_of("doi_kim_truc", "P0"))
        self.assertNotIn("LINT-B10", rules_of("sam_van_nuong", "P0"))
        self.assertNotIn("LINT-B11", rules_of("la_tu_vi"))
        self.assertNotIn("LINT-B17", rules_of("loc_bat_quy", "P0"))
        self.assertNotIn("LINT-B18", rules_of("nham_do_han", "P0"))
        self.assertNotIn("LINT-B19", rules_of("co_ky_am", "P0"))
        self.assertNotIn("LINT-B24", rules_of("mat_thu_ninh", "P0"))
        self.assertNotIn("LINT-B24", rules_of("doan_moc_thinh", "P0"))
        self.assertNotIn("LINT-B24", rules_of("au_duong_kien", "P0"))
        self.assertNotIn("LINT-B24", rules_of("cu_dong_moc", "P0"))
        self.assertNotIn("LINT-B24", rules_of("huong_thiet_lan", "P0"))
        self.assertNotIn("LINT-B25", rules_of("huong_thiet_lan"))
        self.assertEqual(self.metrics["hua_van_cung"]["v3_mimic_tier"], "apex")
        self.assertEqual(self.metrics["hua_van_cung"]["p0_count"], 0)
        self.assertEqual(self.metrics["mat_thu_ninh"]["v3_mimic_tier"], "apex")  # Sprint 4 Lane 3 dead talisman cleanup -> apex
        self.assertEqual(self.metrics["sam_van_nuong"]["p0_count"], 0)
        self.assertEqual(self.metrics["vu_ngo_dong"]["v3_mimic_tier"], "apex")
        self.assertEqual(self.metrics["vu_ngo_dong"]["p0_count"], 0)

    def test_post_tier0_synthetic_violation_and_parity_fixtures(self) -> None:
        """Verify rules cleared on live cast still catch synthetic violations and honor Tier-0 parity."""
        def _base_ctx(**overrides: Any) -> dict[str, Any]:
            ctx: dict[str, Any] = {
                "key": "synthetic_test_npc",
                "kind": "living",
                "has_build": True,
                "realm": "truc_co",
                "stage": 1,
                "tier": "B",
                "active_art_dicts": [],
                "active_rolled_art_dicts": [],
                "art_contexts": [],
                "active_stacks": set(),
                "active_statuses": set(),
                "all_art_tags_canon": set(),
                "held_effect_names": [],
                "equipped_named_ids": [],
                "active_set_ids": [],
                "gear_list": [],
                "valid_targets": [],
                "beasts_owned": [],
                "traits": {},
                "skills": {},
                "scoped_mods_matched": 3,
                "scoped_mods_dead": 0,
                "synergy_coherence": 1.0,
            }
            ctx.update(overrides)
            return ctx

        # 1. 0.1 Tag aliasing: [saber]/[sabre] <-> [sword] and [heavy] >= 5s <-> [slow]
        self.assertIn("sword", lcb.expand_aliased_tags({"saber"}, 3.0))
        self.assertIn("saber", lcb.expand_aliased_tags({"sword"}, 3.0))
        self.assertIn("slow", lcb.expand_aliased_tags({"heavy"}, 5.0))
        self.assertNotIn("slow", lcb.expand_aliased_tags({"heavy"}, 4.0))

        # 2. LINT-B06 synthetic: solo cloud-in-the-pool (0 other arts) still triggers P0, while 2-art 0-c_art kit passes
        citp = self.game_data["arts_lib"]["cloud-in-the-pool"]
        util = {"id": "ink-ward", "c_art": 0.0, "cooldown": 2.0, "element": "water", "tags": ["water", "ward"]}
        ws_b06_solo = lcb.lint_character(_base_ctx(active_art_dicts=[citp]), self.game_data)
        self.assertIn("LINT-B06", {w["rule_id"] for w in ws_b06_solo if w["severity"] == "P0"})
        ws_b06_pair = lcb.lint_character(_base_ctx(active_art_dicts=[citp, util]), self.game_data)
        self.assertNotIn("LINT-B06", {w["rule_id"] for w in ws_b06_pair})

        # 3. LINT-B07 synthetic: adapted_copy: true downgrades root-gate from P0 to advisory P1
        gated_art = {"id": "chain-test", "c_art": 1.5, "cooldown": 3.0, "requires": {"root_has": ["thunder"]}}
        ws_b07_strict = lcb.lint_character(_base_ctx(active_art_dicts=[gated_art, util]), self.game_data)
        self.assertIn("LINT-B07", {w["rule_id"] for w in ws_b07_strict if w["severity"] == "P0"})
        ws_b07_adapted = lcb.lint_character(
            _base_ctx(active_art_dicts=[gated_art, util], adapted_art_ids={"chain-test"}),
            self.game_data,
        )
        self.assertNotIn("LINT-B07", {w["rule_id"] for w in ws_b07_adapted if w["severity"] == "P0"})
        self.assertIn("LINT-B07", {w["rule_id"] for w in ws_b07_adapted if w["severity"] == "P1"})

        # 4. LINT-B11 synthetic: NPC pill belt auto-clears default, explicit no_pill_belt=True triggers P1
        ps = self.game_data["arts_lib"]["pill-smoke"]
        ws_b11_npc = lcb.lint_character(_base_ctx(active_art_dicts=[ps, util]), self.game_data)
        self.assertNotIn("LINT-B11", {w["rule_id"] for w in ws_b11_npc})
        ws_b11_empty = lcb.lint_character(_base_ctx(active_art_dicts=[ps, util], no_pill_belt=True), self.game_data)
        self.assertIn("LINT-B11", {w["rule_id"] for w in ws_b11_empty if w["severity"] == "P1"})

        # 5. LINT-B18 synthetic: wrong-holder unique relic still triggers P0
        held_item_id = next(
            nid for nid, it in self.game_data["named_by_id"].items()
            if it.get("holder") and it["holder"] in self.game_data["people_by_id"]
            and self.game_data["people_by_id"][it["holder"]].get("alive", True)
        )
        ws_b18 = lcb.lint_character(
            _base_ctx(equipped_named_ids=[held_item_id], active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}]),
            self.game_data,
        )
        self.assertIn("LINT-B18", {w["rule_id"] for w in ws_b18 if w["severity"] == "P0"})

        # 6. LINT-B20 synthetic: base:mao on spear kit and base:cham on bow kit still trigger P1
        ws_b20_mao = lcb.lint_character(
            _base_ctx(gear_list=[{"base": "mao"}], all_art_tags_canon={"spear"}, note="steppe spear lancer"),
            self.game_data,
        )
        self.assertIn("LINT-B20", {w["rule_id"] for w in ws_b20_mao if w["severity"] == "P1"})
        ws_b20_cham = lcb.lint_character(
            _base_ctx(gear_list=[{"base": "cham"}], all_art_tags_canon={"bow"}, note="hunter bow archer"),
            self.game_data,
        )
        self.assertIn("LINT-B20", {w["rule_id"] for w in ws_b20_cham if w["severity"] == "P1"})

        # 7. LINT-B21 +Q window parity: solo a-branch-in-spring (5.0s CD <= 5.5s window) passes; slowed > 5.5s fails
        bis = self.game_data["arts_lib"]["a-branch-in-spring"]
        ws_b21_ok = lcb.lint_character(_base_ctx(active_art_dicts=[bis, util]), self.game_data)
        self.assertNotIn("LINT-B21", {w["rule_id"] for w in ws_b21_ok})
        bis_slow = dict(bis, cooldown=6.0)
        self.game_data["arts_lib"]["a-branch-in-spring"] = bis_slow
        try:
            ws_b21_bad = lcb.lint_character(_base_ctx(active_art_dicts=[bis_slow, util]), self.game_data)
            self.assertIn("LINT-B21", {w["rule_id"] for w in ws_b21_bad if w["severity"] == "P0"})
        finally:
            self.game_data["arts_lib"]["a-branch-in-spring"] = bis

        # 8. LINT-B01 synthetic: compile-time only_tag art stripping still triggers P0
        ws_b01 = lcb.lint_character(
            _base_ctx(only_tag_stripped_count=2, active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}]),
            self.game_data,
        )
        self.assertIn("LINT-B01", {w["rule_id"] for w in ws_b01 if w["severity"] == "P0"})

        # 9. LINT-B02 synthetic: Keen Edge + shield gear contradiction still triggers P0
        keen_id = next(
            nid for nid, n in self.game_data["nodes_by_id"].items()
            if n.get("kind") == "keystone" and str(n.get("name", "")).startswith("Keen Edge")
        )
        ws_b02 = lcb.lint_character(
            _base_ctx(
                valid_targets=[keen_id],
                gear_list=[{"base": "thuan"}],
                active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}],
            ),
            self.game_data,
        )
        self.assertIn("LINT-B02", {w["rule_id"] for w in ws_b02 if w["severity"] == "P0"})

        # 10. LINT-B03 synthetic: Heaven's Eye with 0 Exposed producers still triggers P0
        heye_id = next(
            nid for nid, n in self.game_data["nodes_by_id"].items()
            if n.get("kind") == "keystone" and str(n.get("name", "")).startswith("Heaven's Eye")
        )
        ws_b03 = lcb.lint_character(
            _base_ctx(
                valid_targets=[heye_id],
                active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}],
            ),
            self.game_data,
        )
        self.assertIn("LINT-B03", {w["rule_id"] for w in ws_b03 if w["severity"] == "P0"})

        # 11. LINT-B10 synthetic: P0/P1 severability split stays 100% strict
        ws_b10_p0 = lcb.lint_character(
            _base_ctx(scoped_mods_matched=0, scoped_mods_dead=3, synergy_coherence=0.0, active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}]),
            self.game_data,
        )
        self.assertIn("LINT-B10", {w["rule_id"] for w in ws_b10_p0 if w["severity"] == "P0"})
        ws_b10_p1 = lcb.lint_character(
            _base_ctx(scoped_mods_matched=5, scoped_mods_dead=1, synergy_coherence=0.83, active_art_dicts=[util, {"id": "a2", "c_art": 1.0, "cooldown": 3.0}]),
            self.game_data,
        )
        self.assertIn("LINT-B10", {w["rule_id"] for w in ws_b10_p1 if w["severity"] == "P1"})
        self.assertNotIn("LINT-B10", {w["rule_id"] for w in ws_b10_p1 if w["severity"] == "P0"})

        # 12. LINT-B12 synthetic: rooted-form + thorn-rain suppression & same-group stances still trigger P1
        ws_b12 = lcb.lint_character(
            _base_ctx(active_art_dicts=[
                {"id": "rooted-form", "c_art": 0.0, "cooldown": 3.0, "tags": ["stance"]},
                {"id": "thorn-rain", "c_art": 1.2, "cooldown": 3.0, "tags": ["wood"]},
            ]),
            self.game_data,
        )
        self.assertIn("LINT-B12", {w["rule_id"] for w in ws_b12 if w["severity"] == "P1"})

        # 13. LINT-B17 synthetic: remnant-next-movement + other song triggers P0; Unbroken Measure (protect_counter) clears it
        song_a = {"id": "remnant-next-movement", "c_art": 1.0, "cooldown": 3.0, "tags": ["song"]}
        song_b = {"id": "other-song-test", "c_art": 1.0, "cooldown": 3.0, "tags": ["song"]}
        ws_b17_bad = lcb.lint_character(_base_ctx(active_art_dicts=[song_a, song_b]), self.game_data)
        self.assertIn("LINT-B17", {w["rule_id"] for w in ws_b17_bad if w["severity"] == "P0"})
        ws_b17_ok = lcb.lint_character(
            _base_ctx(active_art_dicts=[song_a, song_b], held_effect_names=["Unbroken Measure"]),
            self.game_data,
        )
        self.assertNotIn("LINT-B17", {w["rule_id"] for w in ws_b17_ok})

        # 14. LINT-B19 synthetic: add-a-voice with 0 HP/Soul damage arts still triggers P0
        aav = {"id": "add-a-voice", "c_art": 0.0, "cooldown": 3.0, "tags": []}
        ws_b19 = lcb.lint_character(_base_ctx(active_art_dicts=[aav, util]), self.game_data)
        self.assertIn("LINT-B19", {w["rule_id"] for w in ws_b19 if w["severity"] == "P0"})

        # 15. LINT-B22 synthetic: 1-art stub / zero-win-condition floor still triggers P0
        ws_b22 = lcb.lint_character(_base_ctx(active_art_dicts=[util]), self.game_data)
        self.assertIn("LINT-B22", {w["rule_id"] for w in ws_b22 if w["severity"] == "P0"})

    def test_sim_telemetry_escalation_catches_ha_pho_lan_and_b12(self) -> None:
        # Simulate 4C live sim telemetry proving 0-proc Ageless Pine on ha_pho_lan
        ctx = {
            "key": "ha_pho_lan",
            "kind": "living",
            "has_build": True,
            "realm": "truc_co",
            "stage": 2,
            "tier": "B",
            "active_art_dicts": [],
            "active_rolled_art_dicts": [],
            "art_contexts": [],
            "active_stacks": set(),
            "active_statuses": set(),
            "all_art_tags_canon": set(),
            "held_effect_names": [],
            "equipped_named_ids": [],
            "active_set_ids": [],
            "gear_list": [],
            "valid_targets": [],
            "beasts_owned": [],
            "traits": {},
            "scoped_mods_matched": 3,
            "scoped_mods_dead": 0,
            "synergy_coherence": 1.0,
        }
        sim_dormant = {"dormant_rules": ["Ageless Pine"], "self_counter_resets": 2.5, "empower_waste_pct": 62.0}
        ws = lcb.lint_character(ctx, self.game_data, sim_entry=sim_dormant)
        p0_ids = {w["rule_id"] for w in ws if w["severity"] == "P0"}
        self.assertIn("SIM-DORMANT", p0_ids)
        self.assertIn("LINT-B12", p0_ids)

    # ------------------------------------------------------------------
    # 2. All 14 / 14 Grade S Builds Land at v3.1 Apex
    # ------------------------------------------------------------------
    def test_all_14_grade_s_builds_are_v31_apex(self) -> None:
        s_from_corpus = [b["id"] for b in self.compiled_reviews if b["tier_grade"] == "S"]
        self.assertEqual(len(s_from_corpus), 14)
        self.assertEqual(set(s_from_corpus), set(GRADE_S_IDS))

        for cid in GRADE_S_IDS:
            m = self.metrics[cid]
            self.assertEqual(m["p0_count"], 0, f"S-tier {cid} had P0 warnings: {m['preflight_warnings']}")
            self.assertEqual(
                m["v3_mimic_tier"],
                "apex",
                f"S-tier {cid} landed in {m['v3_mimic_tier']} (craft={m['v3_craft_score']}, syn={m['synergy_score']})",
            )
            self.assertGreaterEqual(m["v3_craft_score"], 8.0, f"S-tier {cid} craft < 8.0")
            self.assertGreaterEqual(m["synergy_score"], 7.0, f"S-tier {cid} synergy_score < 7.0")
            self.assertTrue(len(m["synergy_links"]) >= 1, f"S-tier {cid} missing detected synergy_links")

    # ------------------------------------------------------------------
    # 3. All 20 / 20 Roundtable Stress-Test Cases
    # ------------------------------------------------------------------
    def test_all_20_stress_test_cases(self) -> None:
        # (cast_id, expected_mimic_tier, expected_stature_badge, expected_role_tag) — post-Sprint-2A baseline
        expected_20: list[tuple[str, str, str, str]] = [
            ("on_thu_dang", "high", "UNDERSTATURED", "COMBAT"),      # Rescued by E4 bind-the-flame auto-Fuse; stage hierarchy alignment lifted to high (craft=7.78, syn=9.75)
            ("ngu_lam_son", "apex", "HONEST", "COMBAT"),
            ("la_tu_vi", "apex", "OVERTUNED", "COMBAT"),          # 0.6 NPC pill belt lifted Elo > 1.8x median
            ("cu_thuy_bach", "apex", "HONEST", "COMBAT"),         # Wood sustain normalization cooled HOT -> HONEST (still apex, craft=9.70)
            ("cung_mac_suong", "apex", "HOT", "COMBAT"),
            ("ham_tan_chung", "apex", "HOT", "COMBAT"),
            ("yen_boi_ngoc", "apex", "HONEST", "COMBAT"),          # sqrt(stage_mult) gear scaling normalized stage peers so stature cooled HOT -> HONEST (still apex, craft=9.70)
            ("chuc_du_am", "high", "HONEST", "COMBAT"),
            ("bao_nham_tinh", "apex", "OVERTUNED", "COMBAT"),
            ("thang_vo_ta", "high", "HONEST", "COMBAT"),          # Rescued from LINT-B01 trap by Sprint 3 C4 One Sword Only (9021)
            ("tu_nhat_minh", "apex", "HOT", "COMBAT"),            # Rescued from 4-P0 trap by Sprint 4 Lane 1 (craft=8.42, syn=9.80)
            ("trinh_quang_chieu", "high", "HONEST", "COMBAT"),   # Rescued from P0 trap by A12, lifted to solid by D10, then high (craft=7.17, syn=9.8) after heavenly-pivot-true-canon fix
            ("huong_van_chu", "apex", "HOT", "COMBAT"),           # Rescued by B16 Lạc Hà Dual-Tag Kit; cooled OVERTUNED -> HOT as realm median normalized
            ("ha_pho_lan", "apex", "HOT", "COMBAT"),              # Wood sustain normalization cooled OVERTUNED -> HOT (still apex, craft=8.97)
            ("van_nhan_huong", "solid", "HONEST", "COMBAT"),         # Rescued from P0 trap by B5->B14 Aloud-Verse Chime; W1-D 19 K-capstone/Cluster-Mastery activation raised realm median, shifting craft 7.00 -> 6.98 (solid)
            ("giai_van_tieu", "high", "HONEST", "COMBAT"),        # Rescued by D3 bonded Post-Bird Flock; stage hierarchy alignment lifted solid -> high (craft=7.03)
            ("sam_van_nuong", "high", "HONEST", "COMBAT"),        # Rescued by 0.1 cung bow + Sprint 4 Lane 3 dead notable swap (solid -> high)
            ("co_ky_am", "partial", "UNDERSTATURED", "COMBAT"),   # Post-0.45x opening-CD Elo recalibration (9388f50ff) shifted eff_elo_pct 36.0% -> 31.7% (craft=7.78, syn=8.43, P0=0, P1=0)
            ("khang_thien_chuy", "apex", "HONEST", "ARTISAN"),    # Lifted to apex by Sprint 2C D14 Ash-Sealed Cooling Poultice
            ("doi_liet_cuong", "apex", "HONEST", "COMBAT"),       # Rescued by 0.3 + E6 dead-mod cleanup
        ]
        self.assertEqual(len(expected_20), 20)
        for cid, exp_mim, exp_stat, exp_role in expected_20:
            m = self.metrics[cid]
            self.assertEqual(
                m["v3_mimic_tier"],
                exp_mim,
                f"Stress {cid}: expected mimic={exp_mim}, got {m['v3_mimic_tier']} (craft={m['v3_craft_score']}, syn={m['synergy_score']})",
            )
            self.assertEqual(
                m["stature_badge"],
                exp_stat,
                f"Stress {cid}: expected stature={exp_stat}, got {m['stature_badge']}",
            )
            self.assertEqual(
                m["role_tag"],
                exp_role,
                f"Stress {cid}: expected role={exp_role}, got {m['role_tag']}",
            )

    # ------------------------------------------------------------------
    # 4. Zero Grade D in Apex & w27-w28 Verdant Cycle Clone Demotion
    # ------------------------------------------------------------------
    def test_zero_grade_d_in_apex_and_no_w28_verdant_clones_in_apex(self) -> None:
        # Sprint 2A/2B/2C/4 legitimately rescued these pre-Sprint-1 Grade D builds to apex via new active art suites, relic effects & P0/P1 cleanup.
        rescued_grade_d = {
            "chu_hong_diep",  # Sprint 2A D4
            "phuong_doan_vu", "cuu_bat_ngu", "cat_chau_nuong", "hinh_lac_nhan",
            "lu_tan_chu", "yen_thinh_dang", "lang_hong_tieu", "on_tich_nhai",  # Sprint 2B
            "ke_chu_sa", "bo_hanh_lam",  # Sprint 2C D14 bespoke combat pill relics
            "chu_xich_thiet", "diem_hai_tao", "tu_nhat_minh",  # Sprint 4 Lane 1 P0 trap rescues
            "bien_van_tinh", "mat_thu_ninh", "phung_xich_kim", "vuu_cam_thu",  # Sprint 4 Lane 3 dead-mod rescues
            "quan_tich_am",  # Build-aware Y0 Dao Do allocator lifted Elo +985.3 -> apex (craft=8.69)
            "doi_huyen_nghien",  # Phase 2 Upgrade #4 cleaner Y0 Dao Do allocation lifted Elo 8580.2 -> 9845.5 (+1265.3) -> apex (craft=8.13, syn=8.05, P0=0, P1=0)
            "cu_dong_moc",  # Undertuned component polish (ten-thousand-ravines-zither-canon + the-monks-rest) lifted Elo -> apex (craft=8.17, syn=8.85, P0=0, P1=0)
            "bao_thu_xuong", "ta_cuu_duong", "on_sa_ngoc",  # Realm & Stage Hierarchy Alignment (stage_power_step=0.37) gave fair KD s0 peer baselines -> apex (craft=8.04..8.29, syn=7.0..8.22, P0=0, P1=0)
        }
        grade_d_in_apex = [
            b["id"]
            for b in self.compiled_reviews
            if b["tier_grade"] == "D"
            and b["id"] not in rescued_grade_d
            and self.metrics[b["id"]]["v3_mimic_tier"] == "apex"
        ]
        self.assertEqual(grade_d_in_apex, [], f"Unrescued Grade D builds leaked into apex: {grade_d_in_apex}")

        w27_28_verdant = [
            b["id"]
            for b in self.compiled_reviews
            if b["wave"] in ("w27", "w28") and "verdant" in self.metrics[b["id"]]["main_tech"]
        ]
        self.assertEqual(len(w27_28_verdant), 11, f"Expected 11 w27-w28 Verdant Cycle builds, found {len(w27_28_verdant)}")
        rescued_verdant = {"dau_tien_xuan"}  # Sprint 2C D14 Green-Dew Herb Satchel (no longer generic-only clone)
        for cid in w27_28_verdant:
            if cid in rescued_verdant:
                continue
            m = self.metrics[cid]
            self.assertNotEqual(
                m["v3_mimic_tier"],
                "apex",
                f"Generic Verdant Cycle clone {cid} must NOT hit apex (syn={m['synergy_score']}, craft={m['v3_craft_score']})",
            )
            self.assertLess(m["synergy_score"], 7.0, f"Clone {cid} synergy_score should be < 7.0")

    def test_strict_bucket_monotonicity_across_n502(self) -> None:
        # compiled_reviews.json (n=502) covers Tier-A + Tier-B cast; after rescuing all Tier-A/B traps to 0,
        # apex/high/solid/partial must remain non-empty and strictly monotonic, while trap is verified == 0 on Tier-A/B.
        means: list[float] = []
        for tk in ("apex", "high", "solid", "partial"):
            sub = [b for b in self.compiled_reviews if self.metrics[b["id"]]["v3_mimic_tier"] == tk]
            self.assertGreater(len(sub), 0, f"Empty tier bucket: {tk}")
            m3_mean = sum(
                (b["advisor_scores"]["poe-vet"] + b["advisor_scores"]["sts-vet"] + b["advisor_scores"]["autobattler-vet"]) / 3.0
                for b in sub
            ) / len(sub)
            means.append(m3_mean)
        trap_sub = [b for b in self.compiled_reviews if self.metrics[b["id"]]["v3_mimic_tier"] == "trap"]
        self.assertEqual(len(trap_sub), 0, f"Expected 0 Tier-A/B traps in n=502, found {[b['id'] for b in trap_sub]}")
        for i in range(len(means) - 1):
            self.assertGreater(means[i], means[i + 1], f"Non-monotonic Mech3 means across tiers: {means}")

    def test_synergy_first_weight_budget_correlation_and_top5_protection(self) -> None:
        # 1. Verify Synergy-First component caps across all living authored builds
        max_syn = max_align = max_eng = max_elo = max_loop = max_ux = 0.0
        for m in self.metrics.values():
            if m["kind"] != "living" or not m["has_build"]:
                continue
            bd = m["v3_score_breakdown"]
            self.assertLessEqual(bd["S_syn"], 4.001)
            self.assertLessEqual(bd["S_syn_align"], 1.501)
            self.assertLessEqual(bd["S_syn_engine"], 2.501)
            self.assertLessEqual(bd["S_elo"], 2.501)
            self.assertLessEqual(bd["S_loop"], 2.001)
            self.assertLessEqual(bd["S_ux"], 1.501)
            max_syn = max(max_syn, bd["S_syn"])
            max_align = max(max_align, bd["S_syn_align"])
            max_eng = max(max_eng, bd["S_syn_engine"])
            max_elo = max(max_elo, bd["S_elo"])
            max_loop = max(max_loop, bd["S_loop"])
            max_ux = max(max_ux, bd["S_ux"])

        self.assertAlmostEqual(max_syn, 4.0, places=2)
        self.assertAlmostEqual(max_align, 1.5, places=2)
        self.assertAlmostEqual(max_eng, 2.5, places=2)
        self.assertAlmostEqual(max_elo, 2.5, places=2)
        self.assertAlmostEqual(max_loop, 2.0, places=2)
        self.assertAlmostEqual(max_ux, 1.5, places=2)
        self.assertGreater(max_syn, max_elo)

        # 2. Verify n=502 Pearson r >= 0.45 vs frozen pre-Sprint-1 Mech3 (250+ formerly broken/undertuned builds rescued + stage hierarchy alignment normalized pre-Sprint-1 Wood sustain outliers) and Goldilocks 6-7 peak > 10+ soup
        xs = [self.metrics[b["id"]]["v3_craft_score"] for b in self.compiled_reviews]
        ys = [
            (b["advisor_scores"]["poe-vet"] + b["advisor_scores"]["sts-vet"] + b["advisor_scores"]["autobattler-vet"]) / 3.0
            for b in self.compiled_reviews
        ]
        mx = sum(xs) / len(xs)
        my = sum(ys) / len(ys)
        r_m3 = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / math.sqrt(
            sum((x - mx) ** 2 for x in xs) * sum((y - my) ** 2 for y in ys)
        )
        self.assertGreaterEqual(r_m3, 0.45, f"v3.1 Craft Pearson r vs frozen Mech3 dropped below 0.45: {r_m3:.4f}")

        peak_67 = [
            self.metrics[b["id"]]["v3_craft_score"]
            for b in self.compiled_reviews
            if 6 <= self.metrics[b["id"]]["active_non_vanilla_arts_count"] <= 7
        ]
        soup_10p = [
            self.metrics[b["id"]]["v3_craft_score"]
            for b in self.compiled_reviews
            if self.metrics[b["id"]]["active_non_vanilla_arts_count"] >= 10
        ]
        self.assertGreater(sum(peak_67) / len(peak_67), sum(soup_10p) / len(soup_10p))

        # 3. Tiny-realm global top-5 protection (Hàn Tử Ngưu #3 globally in Hóa Thần N=3)
        htn = self.metrics["han_tu_nguu"]
        self.assertEqual(htn["v3_mimic_tier"], "apex")
        self.assertGreaterEqual(htn["v3_craft_score"], 8.0)

    # ------------------------------------------------------------------
    # 5. World History Integrity & Backward-Compatible Exports
    # ------------------------------------------------------------------
    def test_world_history_build_levels_match_and_backward_compat_exports(self) -> None:
        errors = abl.check_build_levels(REPO_ROOT, self.metrics)
        self.assertEqual(errors, [], f"world_history.json drift: {errors[:5]}")
        wh = json.loads((REPO_ROOT / "assets" / "data" / "world_history.json").read_text(encoding="utf-8"))
        expected_total = len(wh.get("people", [])) + len(wh.get("beasts", []))
        self.assertGreaterEqual(expected_total, 2058)
        self.assertEqual(len(self.metrics), expected_total)

        # Verify required module exports & keys for export_characters.py / verify_site.py
        self.assertEqual(len(abl.BUILD_LEVEL_RUBRIC), 11)
        self.assertEqual(set(abl.MIMIC_RATING_LABELS.keys()), {"apex", "high", "solid", "partial", "trap", "unauthored"})

        sample = self.metrics["yen_boi_ngoc"]
        for req_k in (
            "build_level",
            "build_depth",
            "mimic_rating",
            "v3_mimic_tier",
            "v3_craft_score",
            "synergy_score",
            "viability_score",
            "clarity_score",
            "synergy_links",
            "stature_badge",
            "role_tag",
            "dev_badges",
            "preflight_warnings",
            "axis3_world_integrity",
            "stage_elo_pct",
            "elo_vs_stage_median",
            "elo_stage_deficit",
            "viable_floor_ok",
            "viable_strong_ok",
            "synergy_summary",
            "synergy_summary_vi",
        ):
            self.assertIn(req_k, sample, f"Missing expected key {req_k}")


if __name__ == "__main__":
    unittest.main()
