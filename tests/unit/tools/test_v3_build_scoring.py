#!/usr/bin/env python3
"""Unit tests for the Step 1 & Step 2 Synergy-First v3.1 Build Scoring System.

Verifies:
  1. ``tools/design/world/lint_compiled_builds.py`` (LINT-B01..B25):
     - Unified Pre-Flight Warning JSON schema, mandatory ``fix_layer``, bilingual EN/VI messages
     - All P0/P1/BADGE rule classes & ratified Roundtable severability splits (B03, B04, B10, B11, B12, B24)
     - Static clock reachability math (``min_time_to_N_casts``) & optional sim-telemetry P0 escalation
  2. ``tools/design/world/assign_build_levels.py`` (Pass 3 / v3.1 Synergy-First):
     - Decoupled ``build_depth (0..10)`` matches ``assets/data/world_history.json`` across all 2,015 entries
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

        # All 21 live-cast rules + 4 Sprint-1 zero-on-cast rules (B06, B11, B18, B20 verified via synthetic fixtures)
        resolved_zero_on_cast = {"LINT-B06", "LINT-B11", "LINT-B18", "LINT-B20"}
        expected_live_rules = {f"LINT-B{i:02d}" for i in range(1, 26)} - resolved_zero_on_cast
        self.assertEqual(
            expected_live_rules - seen_rules,
            set(),
            f"Unfired live rules across cast: {expected_live_rules - seen_rules}",
        )
        # Verify the 4 Sprint-1 resolved rules cleanly report 0 hits on the live cast
        for rid in sorted(resolved_zero_on_cast):
            self.assertNotIn(rid, seen_rules, f"Sprint-1 resolved rule {rid} unexpectedly fired on live cast")

    def test_key_p0_and_p1_rule_exemplars(self) -> None:
        def rules_of(cid: str, sev: str | None = None) -> set[str]:
            return {
                w["rule_id"]
                for w in self.metrics[cid]["preflight_warnings"]
                if sev is None or w["severity"] == sev
            }

        # P0 Exemplars (live authored build bugs that remain genuine traps post-Tier-0)
        self.assertIn("LINT-B01", rules_of("to_duong_chi", "P0"))
        self.assertIn("LINT-B01", rules_of("thang_vo_ta", "P0"))
        self.assertIn("LINT-B02", rules_of("tu_nhat_minh", "P0"))
        self.assertIn("LINT-B03", rules_of("trinh_quang_chieu", "P0"))
        self.assertIn("LINT-B04", rules_of("huong_van_chu", "P0"))
        self.assertIn("LINT-B04", rules_of("doi_tam_nuong", "P0"))
        self.assertIn("LINT-B04", rules_of("trieu_huyet_y", "P0"))
        self.assertIn("LINT-B04", rules_of("hinh_lac_nhan", "P0"))
        self.assertIn("LINT-B04", rules_of("phan_co_dang", "P0"))
        self.assertIn("LINT-B05", rules_of("lang_hong_tieu", "P0"))
        self.assertIn("LINT-B07", rules_of("hua_thanh_diem", "P0"))
        self.assertIn("LINT-B08", rules_of("giai_van_tieu", "P0"))
        self.assertIn("LINT-B10", rules_of("tuong_bach_luyen", "P0"))
        self.assertIn("LINT-B17", rules_of("bac_dich_thanh", "P0"))
        self.assertIn("LINT-B19", rules_of("do_suong_nhi", "P0"))
        self.assertIn("LINT-B21", rules_of("van_nhan_huong", "P0"))
        self.assertIn("LINT-B22", rules_of("gia_chi_lo", "P0"))
        self.assertLessEqual(self.metrics["gia_chi_lo"]["v3_craft_score"], 3.5)
        self.assertIn("LINT-B22", rules_of("luc_ke_dien", "P0"))
        self.assertIn("LINT-B24", rules_of("on_thu_dang", "P0"))

        # P1 Severability Saves (NEVER P0 trap!)
        self.assertIn("LINT-B03", rules_of("cu_thuy_bach", "P1"))
        self.assertNotIn("LINT-B03", rules_of("cu_thuy_bach", "P0"))
        self.assertIn("LINT-B10", rules_of("ngu_lam_son", "P1"))
        self.assertNotIn("LINT-B10", rules_of("ngu_lam_son", "P0"))
        self.assertIn("LINT-B25", rules_of("quan_than_ngon", "P1"))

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
        self.assertEqual(self.metrics["mat_thu_ninh"]["v3_mimic_tier"], "high")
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
        # (cast_id, expected_mimic_tier, expected_stature_badge, expected_role_tag) — post-Sprint-1 Tier-0 baseline
        expected_20: list[tuple[str, str, str, str]] = [
            ("on_thu_dang", "trap", "UNDERSTATURED", "COMBAT"),
            ("ngu_lam_son", "apex", "HONEST", "COMBAT"),
            ("la_tu_vi", "apex", "OVERTUNED", "COMBAT"),       # 0.6 NPC pill belt lifted Elo > 1.8x median
            ("cu_thuy_bach", "apex", "HOT", "COMBAT"),
            ("cung_mac_suong", "apex", "HOT", "COMBAT"),
            ("ham_tan_chung", "apex", "HOT", "COMBAT"),
            ("yen_boi_ngoc", "apex", "HOT", "COMBAT"),
            ("chuc_du_am", "high", "HONEST", "COMBAT"),
            ("bao_nham_tinh", "apex", "OVERTUNED", "COMBAT"),
            ("thang_vo_ta", "trap", "HONEST", "COMBAT"),
            ("tu_nhat_minh", "trap", "HOT", "COMBAT"),
            ("trinh_quang_chieu", "trap", "UNDERPOWERED", "COMBAT"),
            ("huong_van_chu", "trap", "OVERTUNED", "COMBAT"),
            ("ha_pho_lan", "high", "HOT", "COMBAT"),           # Static P1 B03; 4C sim -> trap
            ("van_nhan_huong", "trap", "UNDERSTATURED", "COMBAT"),
            ("giai_van_tieu", "trap", "HONEST", "COMBAT"),
            ("sam_van_nuong", "partial", "HONEST", "COMBAT"),  # Rescued by 0.1 cung bow + Wave 3 swap
            ("co_ky_am", "partial", "UNDERSTATURED", "COMBAT"),  # Rescued by 0.3 dual-bar add-a-voice
            ("khang_thien_chuy", "apex", "HONEST", "ARTISAN"),
            ("doi_liet_cuong", "high", "HONEST", "COMBAT"),    # Rescued by 0.3 self-debuff resist bypass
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
        grade_d_in_apex = [
            b["id"]
            for b in self.compiled_reviews
            if b["tier_grade"] == "D" and self.metrics[b["id"]]["v3_mimic_tier"] == "apex"
        ]
        self.assertEqual(grade_d_in_apex, [], f"Grade D builds leaked into apex: {grade_d_in_apex}")

        w27_28_verdant = [
            b["id"]
            for b in self.compiled_reviews
            if b["wave"] in ("w27", "w28") and "verdant" in self.metrics[b["id"]]["main_tech"]
        ]
        self.assertEqual(len(w27_28_verdant), 11, f"Expected 11 w27-w28 Verdant Cycle builds, found {len(w27_28_verdant)}")
        for cid in w27_28_verdant:
            m = self.metrics[cid]
            self.assertNotEqual(
                m["v3_mimic_tier"],
                "apex",
                f"Generic Verdant Cycle clone {cid} must NOT hit apex (syn={m['synergy_score']}, craft={m['v3_craft_score']})",
            )
            self.assertLess(m["synergy_score"], 7.0, f"Clone {cid} synergy_score should be < 7.0")

    def test_strict_bucket_monotonicity_across_n502(self) -> None:
        means: list[float] = []
        for tk in ("apex", "high", "solid", "partial", "trap"):
            sub = [b for b in self.compiled_reviews if self.metrics[b["id"]]["v3_mimic_tier"] == tk]
            self.assertGreater(len(sub), 0, f"Empty tier bucket: {tk}")
            m3_mean = sum(
                (b["advisor_scores"]["poe-vet"] + b["advisor_scores"]["sts-vet"] + b["advisor_scores"]["autobattler-vet"]) / 3.0
                for b in sub
            ) / len(sub)
            means.append(m3_mean)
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

        # 2. Verify n=502 Pearson r >= 0.70 vs pre-Sprint-1 Mech3 and Goldilocks 6-7 peak > 10+ soup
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
        self.assertGreaterEqual(r_m3, 0.70, f"v3.1 Craft Pearson r vs Mech3 dropped below 0.70: {r_m3:.4f}")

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
        self.assertEqual(len(self.metrics), 2015)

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
            "viable_floor_ok",
            "viable_strong_ok",
            "synergy_summary",
            "synergy_summary_vi",
        ):
            self.assertIn(req_k, sample, f"Missing expected key {req_k}")


if __name__ == "__main__":
    unittest.main()
