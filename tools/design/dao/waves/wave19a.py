#!/usr/bin/env python3
"""Wave 19a modular Dao Way definitions (8 Mixed Open Ways, Docs 287-294).

Ways:
  287. kinh_guong — Kính Đạo (Way of the Spirit Mirror) [defense]
  288. ngoc_ty    — Ấn Tỷ Đạo (Way of the Imperial Seal) [craft]
  289. xich_chain — Tỏa Liêm Đạo (Way of Spirit Chains) [arms]
  290. phuong_vi  — Phương Vị Đạo (Way of Spatial Bearings) [heaven]
  291. hon_giac   — Mộng Tỉnh Đạo (Way of Lucid Awakening) [soul]
  292. tuy_tam    — Tùy Tâm Đạo (Way of Spontaneous Intent) [life]
  293. linh_mach  — Linh Mạch Đạo (Way of Earthly Leylines) [element]
  294. van_kiep   — Vạn Kiếp Đạo (Way of Ten Thousand Tribulations) [heaven]
"""
from __future__ import annotations

from typing import Any

from export_dao import eff
from patterns.p_wave19a import SILHOUETTES


def _dao_eff(
    way_id: str,
    rule: str,
    records: list[dict[str, Any]],
    **extra: Any,
) -> dict[str, Any]:
    out: dict[str, Any] = {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
    }
    out.update(extra)
    out["records"] = records
    return out


def _world_eff(way_id: str, rule: str, host: str) -> dict[str, Any]:
    return {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
        "not_run": True,
        "host": host,
        "records": [],
    }


WAYS: list[dict[str, Any]] = [
    # ------------------------------------------------------------------
    # 287. Kính Đạo — Way of the Spirit Mirror (defense)
    # ------------------------------------------------------------------
    {
        "id": "kinh_guong",
        "name": "Kính Đạo",
        "title": "Linh Kính Phản Chiếu",
        "gloss": "Way of the Spirit Mirror",
        "summary": "First-hit reflection charges, rebounding enemy crits and curses, and crystal mirror decoys.",
        "category": "defense",
        "accent": "#D8ECFF",
        "req": {},
        "silhouette": "sil_kinh_guong",
        "road_name": "Ngân Kính Lộ",
        "road_spec": [("resist_pct", [], 2.0)],
        "start_name": "Ngộ Kính (First Glimpse of the Spirit Mirror)",
        "theme_stats": [
            "resist_pct", "defense_pct", "soul_res_pct", "block_rating",
            "status_resist_pct", "evade_pct", "ward_efficiency_pct", "body_shield_pct",
        ],
        "facets": [
            {
                "id": "kinh_dien", "name": "Kính Diện", "gloss": "Mirror Face",
                "small_name": "Kính Khí", "small": [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Mặt Bạc (Silvered Plane)", [("resist_pct", [], 2.5)]),
                    ("Khung Ngọc (Jade Bevel)", [("defense_pct", [], 2.5)]),
                    ("Ánh Gương (Mirror Sheen)", [("resist_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Sơ Quang Phản Kính (First-Light Mirror)", "First-Light Mirror", "major",
                             "Gain +1 first-hit reflection charge, and +12% resist while holding a shield."),
                "minors": [
                    eff("Đánh Bóng Mặt Kính (Polished Surface)", "Polished Surface", "minor", "+10% resist."),
                    eff("Lưng Kính Bạc (Silvered Backing)", "Silvered Backing", "minor", "+12 block rating."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Crit Rebound",
                "small_name": "Chiếu Khí", "small": [("block_rating", [], 2.0), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Đáp Đòn (Echoing Glass)", [("block_rating", [], 3.0)]),
                    ("Hộ Quang (Ward Sheen)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Gương Dày (Thickened Pane)", [("defense_pct", [], 1.5), ("block_rating", [], 2.0)]),
                ],
                "major": eff("Phản Bạo Linh Kính (Crit-Echo Glass)", "Crit-Echo Glass", "major",
                             "When struck by a critical hit, return 28% of the damage as spirit damage and restore 6% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Mảnh Gương Chói (Shatter Glint)", "Shatter Glint", "minor", "When hit by a critical strike, apply 1 Blinded stack for 3 s (once per 2 s)."),
                    eff("Viền Kính Cứng (Hardened Bevel)", "Hardened Bevel", "minor", "At fight start, gain a 10% max health shield."),
                ],
            },
            {
                "id": "hoan_chu", "name": "Hoàn Chú", "gloss": "Curse Rebound",
                "small_name": "Chú Khí", "small": [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Kính Tịnh (Clear Reflection)", [("status_resist_pct", [], 2.5)]),
                    ("Hồn Kính (Soul Glass)", [("soul_res_pct", [], 2.5)]),
                    ("Tâm Không Vẩn (Untainted Pane)", [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Chuyển Chú Bảo Kính (Curse-Turning Mirror)", "Curse-Turning Mirror", "major",
                             "Reflect 25% of incoming curse and soul effects back to the caster."),
                "minors": [
                    eff("Gương Trong (Clear Glass)", "Clear Glass", "minor", "+12% status resistance."),
                    eff("Tâm Tĩnh Kính (Calm Mirror)", "Calm Mirror", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "ao_anh", "name": "Ảo Ảnh", "gloss": "Mirage Double",
                "small_name": "Ảnh Khí", "small": [("evade_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Ảnh Lệch (Refracted Step)", [("evade_pct", [], 2.5)]),
                    ("Kính Thân (Glass Body)", [("body_shield_pct", [], 2.5)]),
                    ("Song Ảnh (Twin Reflection)", [("evade_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Kính Hoa Thủy Nguyệt (Mirror Mirage)", "Mirror Mirage", "major",
                             "At fight start, conjure 1 mirror decoy to absorb an incoming blow."),
                "minors": [
                    eff("Bước Chiết Quang (Refracted Stride)", "Refracted Stride", "minor", "+6% evade."),
                    eff("Ánh Kính Đàm Đạo (Mirror Parley)", "Mirror Parley", "minor", "Read intentions clearly in social encounters (+8% social rapport)."),
                ],
            },
            {
                "id": "tam_kinh", "name": "Tâm Kính", "gloss": "Still Heart Mirror",
                "small_name": "Tĩnh Khí", "small": [("resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Thủy Kính (Still-Water Glass)", [("soul_res_pct", [], 2.0), ("status_resist_pct", [], 1.5)]),
                    ("Ngân Tâm (Silver Heart)", [("resist_pct", [], 2.5)]),
                    ("Kính Hộ Thân (Ward Glass)", [("body_shield_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Kính Vô Trần (Unclouded Heart-Mirror)", "Unclouded Heart-Mirror", "major",
                             "Whenever you block an attack, restore 2.5% max health and gain a 4% max health shield (once per 2 s)."),
                "minors": [
                    eff("Mặt Nước Lặng (Still-Water Mirror)", "Still-Water Mirror", "minor", "+12% timer resistance."),
                    eff("Soi Chân Tướng (True Image)", "True Image", "minor", "+10% accuracy."),
                ],
            },
        ],
        "capstones": [
            {"facet": "kinh_dien", "name": "Vạn Diện Linh Kính (Ten-Thousand-Facet Mirror)", "effect": "Ten-Thousand-Facet Mirror", "tier": "keystone",
             "rule": "Gain +2 first-hit reflection charges and +30% return damage, but your evade is reduced by 12%.",
             "closes": "Evade reduced by 12%"},
            {"facet": "phan_chieu", "name": "Song Kính Phản Sát (Twin-Mirror Shatter Rebound)", "effect": "Twin-Mirror Shatter Rebound", "tier": "keystone",
             "rule": "When struck by a critical hit, return 45% damage as spirit damage and apply 2 Blinded stacks (once per 1.5 s); healing taken is reduced by 15%.",
             "closes": "Healing taken reduced by 15%"},
            {"facet": "hoan_chu", "name": "Tịnh Tâm Hoàn Chú Kính (Pure Heart Curse-Mirror)", "effect": "Pure Heart Curse-Mirror", "tier": "keystone",
             "rule": "Gain +35% curse reflection and +35% soul reflection, and cleanse 1 debuff on pulse every 4 s; direct damage dealt is reduced by 10%.",
             "closes": "Direct damage dealt reduced by 10%"},
        ],
    },

    # ------------------------------------------------------------------
    # 288. Ấn Tỷ Đạo — Way of the Imperial Seal (craft)
    # ------------------------------------------------------------------
    {
        "id": "ngoc_ty",
        "name": "Ấn Tỷ Đạo",
        "title": "Ngọc Tỷ Trấn Sơn",
        "gloss": "Way of the Imperial Seal",
        "summary": "Crushing artifact seal weights inflicting pressed and ground anchors with unmovable defense.",
        "category": "craft",
        "accent": "#E6C36A",
        "req": {},
        "silhouette": "sil_ngoc_ty",
        "road_name": "Ngọc Tỷ Lộ",
        "road_spec": [("artifact_power_pct", [], 2.0)],
        "start_name": "Ngộ Ấn (First Glimpse of the Imperial Seal)",
        "theme_stats": [
            "artifact_power_pct", "artifact_attack_pct", "artifact_defense_pct", "defense_pct",
            "block_rating", "attack_pct", "refining_success", "refine_grade_chance",
        ],
        "facets": [
            {
                "id": "ty_van", "name": "Tỷ Văn", "gloss": "Seal Script",
                "small_name": "Ấn Khí", "small": [("artifact_power_pct", [], 1.5), ("refining_success", [], 1.5)],
                "notables": [
                    ("Khắc Ngọc (Carved Jade)", [("artifact_power_pct", [], 2.5)]),
                    ("Chu Sa Ấn (Vermilion Seal)", [("artifact_attack_pct", [], 2.0), ("refining_success", [], 1.5)]),
                    ("Văn Cổ (Ancient Script)", [("refine_grade_chance", [], 2.0), ("artifact_power_pct", [], 1.5)]),
                ],
                "major": eff("Ngọc Tỷ Lạc Ấn (Imperial Seal Imprint)", "Imperial Seal Imprint", "major",
                             "Every 2 arts you fire stamp the arena with an Imperial Seal ground tag and inflict 2 Pressed stacks for 4 s."),
                "minors": [
                    eff("Đá Tỷ Quý (Precious Sealstone)", "Precious Sealstone", "minor", "+10% artifact attack."),
                    eff("Mực Chu Sa (Vermilion Ink)", "Vermilion Ink", "minor", "Deal +12% damage to Pressed foes."),
                ],
            },
            {
                "id": "trong_an", "name": "Trọng Ấn", "gloss": "Crushing Weight",
                "small_name": "Trọng Khí", "small": [("artifact_attack_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Sơn Nhạc Ấn (Mountain Stamp)", [("attack_pct", [], 2.5)]),
                    ("Trọng Khí (Heavy Seal)", [("artifact_attack_pct", [], 2.5)]),
                    ("Nghiền Đá (Stone-Crusher)", [("attack_pct", [], 1.5), ("block_rating", [], 2.0)]),
                ],
                "major": eff("Thái Sơn Áp Đỉnh Ấn (Mountain-Crushing Seal)", "Mountain-Crushing Seal", "major",
                             "Your arts apply 2 Weighed stacks for 4 s, and deal +18% damage against Pressed targets."),
                "minors": [
                    eff("Đóng Dấu Nặng (Heavy Stamp)", "Heavy Stamp", "minor", "+12% basic attack coefficient."),
                    eff("Ngọc Trầm (Sinking Jade)", "Sinking Jade", "minor", "Your hits apply 1 Pressed stack for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "tran_dia", "name": "Trấn Địa", "gloss": "Earth Anchor",
                "small_name": "Trấn Khí", "small": [("defense_pct", [], 1.5), ("block_rating", [], 2.0)],
                "notables": [
                    ("Bất Động Đài (Immovable Plinth)", [("defense_pct", [], 2.5)]),
                    ("Khối Ngọc (Jade Block)", [("block_rating", [], 3.0)]),
                    ("Trấn Sơn (Anchor Peak)", [("defense_pct", [], 1.5), ("artifact_defense_pct", [], 2.0)]),
                ],
                "major": eff("Trấn Địa Thần Tỷ (Unmovable Seal Anchor)", "Unmovable Seal Anchor", "major",
                             "You cannot be displaced, and at fight start anchor the ground and gain a 14% max health shield."),
                "minors": [
                    eff("Thế Đứng Vững (Jade-Seal Stance)", "Jade-Seal Stance", "minor", "+15 block rating."),
                    eff("Thành Ngọc (Jade Bastion)", "Jade Bastion", "minor", "+10% resist."),
                ],
            },
            {
                "id": "ho_ty", "name": "Hộ Tỷ", "gloss": "Seal Guard",
                "small_name": "Hộ Khí", "small": [("artifact_defense_pct", [], 1.5), ("refine_grade_chance", [], 1.5)],
                "notables": [
                    ("Tỷ Giáp (Seal Armor)", [("artifact_defense_pct", [], 2.5)]),
                    ("Tinh Luyện Ấn (Refined Stamp)", [("refine_grade_chance", [], 2.5)]),
                    ("Hộ Ấn (Guarded Crest)", [("artifact_defense_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hoàng Tỷ Hộ Thân (Sovereign Seal Ward)", "Sovereign Seal Ward", "major",
                             "Whenever you fire an art, gain a 7% max health shield (once per 1.5 s)."),
                "minors": [
                    eff("Tay Khắc Tỷ (Seal-Carver Hand)", "Seal-Carver Hand", "minor", "Higher chance of top-grade results when refining artifacts."),
                    eff("Cận Vệ Ấn (Imperial Guard)", "Imperial Guard", "minor", "Reduce incoming damage by 6%."),
                ],
            },
            {
                "id": "uy_lenh", "name": "Uy Lệnh", "gloss": "Imperial Decree",
                "small_name": "Lệnh Khí", "small": [("attack_pct", [], 1.5), ("artifact_power_pct", [], 1.5)],
                "notables": [
                    ("Thiết Lệnh (Iron Edict)", [("attack_pct", [], 2.5)]),
                    ("Thiên Uy (Imperial Might)", [("artifact_power_pct", [], 2.5)]),
                    ("Phạt Tội (Decree Strike)", [("artifact_attack_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Uy Lệnh Trấn Áp (Decree of Suppression)", "Decree of Suppression", "major",
                             "Against Pressed foes, your hits apply 1 Stagnation stack for 3 s (once per 2 s) and gain +14% armor penetration."),
                "minors": [
                    eff("Chiếu Chỉ Sắt (Iron Edict)", "Iron Edict", "minor", "+10% armor penetration."),
                    eff("Dư Uy (Lingering Authority)", "Lingering Authority", "minor", "+15% status duration."),
                ],
            },
        ],
        "capstones": [
            {"facet": "ty_van", "name": "Cửu Châu Ngọc Tỷ (Jade Seal of Nine Provinces)", "effect": "Jade Seal of Nine Provinces", "tier": "keystone",
             "rule": "Every art you fire anchors the ground and applies 2 Pressed and 2 Weighed stacks for 4 s; your evade is reduced by 15%.",
             "closes": "Evade reduced by 15%"},
            {"facet": "trong_an", "name": "Phá Thiên Trọng Ấn (Sky-Crushing Imperial Stamp)", "effect": "Sky-Crushing Imperial Stamp", "tier": "keystone",
             "rule": "Hits against Pressed targets ignore block and deal +25% damage; your basic attack speed is reduced by 12%.",
             "closes": "Basic attack speed reduced by 12%"},
            {"facet": "tran_dia", "name": "Vạn Thế Trấn Địa Tỷ (Eternal Earth-Anchor Seal)", "effect": "Eternal Earth-Anchor Seal", "tier": "keystone",
             "rule": "Gain Unmoved, a 15% max health shield floor, and 10% incoming damage dampening; you cannot evade.",
             "closes": "Cannot evade"},
        ],
    },

    # ------------------------------------------------------------------
    # 289. Tỏa Liêm Đạo — Way of Spirit Chains (arms)
    # ------------------------------------------------------------------
    {
        "id": "xich_chain",
        "name": "Tỏa Liêm Đạo",
        "title": "Huyền Xích Tỏa Hồn",
        "gloss": "Way of Spirit Chains",
        "summary": "Binding iron shackles applying bound, snared, and hooked against elusive targets.",
        "category": "arms",
        "accent": "#9AA8B8",
        "req": {},
        "silhouette": "sil_xich_chain",
        "road_name": "Huyền Xích Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Xích (First Glimpse of Spirit Chains)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "pierce_pct", "basic_speed_pct",
            "status_duration_pct", "crit_chance_pct", "block_rating", "defense_pct",
        ],
        "facets": [
            {
                "id": "liem_hoan", "name": "Liên Hoàn", "gloss": "Linked Shackles",
                "small_name": "Xích Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Vòng Sắt (Iron Ring)", [("accuracy_pct", [], 2.5)]),
                    ("Khóa Chân (Ankle Lock)", [("attack_pct", [], 2.5)]),
                    ("Liên Xích (Linked Chain)", [("accuracy_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Thiết Hoàn Khóa Tung (Iron-Link Snare)", "Iron-Link Snare", "major",
                             "Your hits apply 1 Snared stack for 3 s; if the target is already Snared, also apply 1 Bound stack (once per 2 s)."),
                "minors": [
                    eff("Ném Chuẩn Xích (True Throw)", "True Throw", "minor", "+14% accuracy."),
                    eff("Mắt Xích Dày (Heavy Links)", "Heavy Links", "minor", "+15% status duration."),
                ],
            },
            {
                "id": "cau_xich", "name": "Câu Xích", "gloss": "Hooked Chain",
                "small_name": "Câu Khí", "small": [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Ngạnh Sắt (Iron Barb)", [("pierce_pct", [], 2.5)]),
                    ("Móc Sâu (Deep Hook)", [("crit_chance_pct", [], 2.0)]),
                    ("Giật Xích (Chain Yank)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Độc Câu Tỏa Liêm (Barbed Chain-Hook)", "Barbed Chain-Hook", "major",
                             "Your hits apply 1 Hooked stack for 4 s (once per 1.5 s); critical hits against Hooked targets inflict 2 Bleed stacks."),
                "minors": [
                    eff("Lưỡi Ngạnh (Jagged Barb)", "Jagged Barb", "minor", "+10% pierce."),
                    eff("Thu Dây Nhanh (Slack Yank)", "Slack Yank", "minor", "When an attack of yours is evaded, apply 1 Hooked stack and gain +15% accuracy for 3 s."),
                ],
            },
            {
                "id": "toa_tung", "name": "Tỏa Tung", "gloss": "Pursuit Lock",
                "small_name": "Tỏa Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Khóa Đường (Seal the Path)", [("accuracy_pct", [], 2.5)]),
                    ("Cuốn Nhanh (Swift Reel)", [("basic_speed_pct", [], 2.5)]),
                    ("Truy Ảnh (Shadow Pursuit)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Vô Độn Tỏa Tung (No-Escape Shackle)", "No-Escape Shackle", "major",
                             "Lock down fleeing foes and gain +20% accuracy against Snared or Bound targets."),
                "minors": [
                    eff("Siết Vòng (Tighten Loop)", "Tighten Loop", "minor", "Improves success when tracking and hunting spirit beasts."),
                    eff("Thu Xích Tốc (Swift Reel)", "Swift Reel", "minor", "+10% basic attack speed."),
                ],
            },
            {
                "id": "cuong_xich", "name": "Cương Xích", "gloss": "Iron Restraint",
                "small_name": "Cương Khí", "small": [("defense_pct", [], 1.5), ("block_rating", [], 2.0)],
                "notables": [
                    ("Quấn Tay (Coiled Guard)", [("block_rating", [], 3.0)]),
                    ("Thiết Cương (Tempered Iron)", [("defense_pct", [], 2.5)]),
                    ("Xích Giáp (Chain Mail)", [("defense_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Bàn Xích Phản Chế (Chain-Whip Parry)", "Chain-Whip Parry", "major",
                             "When you block an attack, apply 1 Snared stack to the attacker and return 18% physical damage (once per 1.5 s)."),
                "minors": [
                    eff("Vòng Đỡ (Coiled Parry)", "Coiled Parry", "minor", "+12 block rating."),
                    eff("Sắt Rèn (Tempered Link)", "Tempered Link", "minor", "+10% resist."),
                ],
            },
            {
                "id": "am_xich", "name": "Ám Xích", "gloss": "Spirit-Bind",
                "small_name": "Ám Khí", "small": [("status_duration_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Khóa Khí (Qi Fetter)", [("status_duration_pct", [], 2.5)]),
                    ("Xuyên Xích (Piercing Link)", [("pierce_pct", [], 2.5)]),
                    ("Xiềng Lạnh (Cold Shackle)", [("attack_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Tỏa Hồn Huyền Xích (Soul-Fetter Chain)", "Soul-Fetter Chain", "major",
                             "While your target is Bound, inflict 1 Heavy Breath stack on pulse every 3 s and gain +15% armor penetration."),
                "minors": [
                    eff("Xiềng Lâu Tan (Lingering Shackle)", "Lingering Shackle", "minor", "+15% stack duration."),
                    eff("Xích Lạnh (Cold Link)", "Cold Link", "minor", "+10% armor penetration."),
                ],
            },
        ],
        "capstones": [
            {"facet": "liem_hoan", "name": "Cửu Hoàn Tỏa Thiên Xích (Nine-Ring Heaven-Locking Chain)", "effect": "Nine-Ring Heaven-Locking Chain", "tier": "keystone",
             "rule": "Hits cycle Bound, Snared, and Hooked stacks and deal +22% damage to Bound targets; art cast speed is reduced by 15%.",
             "closes": "Art cast speed reduced by 15%"},
            {"facet": "cau_xich", "name": "Huyết Thiết Câu Liêm (Blood-Iron Hooked Flail)", "effect": "Blood-Iron Hooked Flail", "tier": "keystone",
             "rule": "Hits against Hooked foes inflict 2 Bleed stacks and Hooked targets with 2+ stacks cannot evade; your resist is reduced by 12%.",
             "closes": "Resist reduced by 12%"},
            {"facet": "toa_tung", "name": "Bất Phá Huyền Tỏa (Unbreakable Spirit Shackles)", "effect": "Unbreakable Spirit Shackles", "tier": "keystone",
             "rule": "Lock enemy escape, gain +25% status duration and +25% accuracy; your evade is reduced by 15%.",
             "closes": "Evade reduced by 15%"},
        ],
    },

    # ------------------------------------------------------------------
    # 290. Phương Vị Đạo — Way of Spatial Bearings (heaven)
    # ------------------------------------------------------------------
    {
        "id": "phuong_vi",
        "name": "Phương Vị Đạo",
        "title": "Bát Phương Di Hình",
        "gloss": "Way of Spatial Bearings",
        "summary": "Manipulation of evade angles, directional accuracy, and spatial blink counters.",
        "category": "heaven",
        "accent": "#7CE0E6",
        "req": {},
        "silhouette": "sil_phuong_vi",
        "road_name": "Bát Phương Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Phương (First Glimpse of Spatial Bearings)",
        "theme_stats": [
            "evade_pct", "accuracy_pct", "art_speed_pct", "basic_speed_pct",
            "escape_pct", "travel_speed_pct", "crit_chance_pct", "pierce_pct",
        ],
        "facets": [
            {
                "id": "bat_phuong", "name": "Bát Phương", "gloss": "Eight Bearings",
                "small_name": "Phương Khí", "small": [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Chính Bắc (True North)", [("accuracy_pct", [], 2.5)]),
                    ("Chuyển Hướng (Angle Shift)", [("evade_pct", [], 2.5)]),
                    ("Bát Quái Bộ (Eight-Bearing Step)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Bát Phương Chuyển Ảnh (Eight-Bearing Shift)", "Eight-Bearing Shift", "major",
                             "When you evade an attack, gain +15% accuracy and +12% crit chance for 4 s (stacks up to 2 times)."),
                "minors": [
                    eff("Định Bắc (True North)", "True North", "minor", "+12% accuracy."),
                    eff("Nghiêng Góc (Side-Step Bearing)", "Side-Step Bearing", "minor", "+6% evade."),
                ],
            },
            {
                "id": "thoi_khong", "name": "Thời Không", "gloss": "Blink Step",
                "small_name": "Không Khí", "small": [("art_speed_pct", [], 1.5), ("escape_pct", [], 2.0)],
                "notables": [
                    ("Thuấn Bộ (Blink Stride)", [("art_speed_pct", [], 2.5)]),
                    ("Thoát Vây (Horizon Slip)", [("escape_pct", [], 3.0)]),
                    ("Đoản Kính (Shortened Path)", [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Súc Địa Phản Kích (Spatial Blink Counter)", "Spatial Blink Counter", "major",
                             "When you evade an attack, trigger a counter strike and restore 4% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Rút Ngắn Khoảng (Shortened Step)", "Shortened Step", "minor", "+10% art cast speed."),
                    eff("Lách Chân Trời (Slip the Horizon)", "Slip the Horizon", "minor", "Move faster when traveling across regions."),
                ],
            },
            {
                "id": "xa_cu", "name": "Xạ Cự", "gloss": "Vector Precision",
                "small_name": "Cự Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Góc Nhọn (Sharp Angle)", [("pierce_pct", [], 2.5)]),
                    ("Đường Ngắm (Sightline)", [("accuracy_pct", [], 2.5)]),
                    ("Xuyên Góc (Vector Pierce)", [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tất Trúng Phương Vị (Vector-Locked Strike)", "Vector-Locked Strike", "major",
                             "If an attack of yours is evaded, your next hit gains +25% accuracy and is a guaranteed critical strike."),
                "minors": [
                    eff("Góc Xéo (Sharp Angle)", "Sharp Angle", "minor", "+10% pierce."),
                    eff("Điểm Ngắm (Sightline)", "Sightline", "minor", "+8% crit chance."),
                ],
            },
            {
                "id": "dich_chuyen", "name": "Dịch Chuyển", "gloss": "Phase Shift",
                "small_name": "Di Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Phong Vị (Wind Bearing)", [("basic_speed_pct", [], 2.5)]),
                    ("Ảo Vị (Mirage Axis)", [("evade_pct", [], 2.5)]),
                    ("Hư Bộ (Phase Step)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Huyễn Vị Phân Thân (Mirage Bearing)", "Mirage Bearing", "major",
                             "At fight start, leave 1 spatial decoy behind and gain +15% evasion against periodic ticks."),
                "minors": [
                    eff("Gió Đổi Chiều (Wind-Bearing)", "Wind-Bearing", "minor", "+10% basic attack speed."),
                    eff("Trục Lệch (Elusive Axis)", "Elusive Axis", "minor", "+12% timer resistance."),
                ],
            },
            {
                "id": "dinh_vi", "name": "Định Vị", "gloss": "Fixed Axis",
                "small_name": "Định Khí", "small": [("crit_chance_pct", [], 1.5), ("travel_speed_pct", [], 2.0)],
                "notables": [
                    ("Mắt La Bàn (Compass Eye)", [("crit_chance_pct", [], 2.0)]),
                    ("Đường Sao (Star-Chart Road)", [("travel_speed_pct", [], 3.0)]),
                    ("Hội Điểm (Axis Convergence)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Quy Không Định Vị (Zero-Point Alignment)", "Zero-Point Alignment", "major",
                             "Every 3rd hit you land deals +20% damage and gains +15% ward bypass."),
                "minors": [
                    eff("Tâm Bàn Định (Compass Eye)", "Compass Eye", "minor", "+15% crit damage."),
                    eff("Tinh Đồ Lộ (Star-Chart Path)", "Star-Chart Path", "minor", "Reveal safer routes while charting the world map."),
                ],
            },
        ],
        "capstones": [
            {"facet": "bat_phuong", "name": "Cửu Cung Đảo Ảnh (Nine-Palace Spatial Reversal)", "effect": "Nine-Palace Spatial Reversal", "tier": "keystone",
             "rule": "When you evade, unleash a free hit, gain a 5% max health shield, and restore 5% max linh lực (once per 1.5 s); defense is reduced by 12%.",
             "closes": "Defense reduced by 12%"},
            {"facet": "thoi_khong", "name": "Hư Không Thuấn Bộ (Void-Bearing Blink)", "effect": "Void-Bearing Blink", "tier": "keystone",
             "rule": "Gain +18% evade, +20% tick evade, and guaranteed escape; you cannot block.",
             "closes": "Cannot block"},
            {"facet": "xa_cu", "name": "Vạn Hướng Quy Nhất (Absolute Vector Convergence)", "effect": "Absolute Vector Convergence", "tier": "keystone",
             "rule": "Gain +30% accuracy, +20% ward bypass, and every 4th hit is a guaranteed crit; healing taken is reduced by 15%.",
             "closes": "Healing taken reduced by 15%"},
        ],
    },

    # ------------------------------------------------------------------
    # 291. Mộng Tỉnh Đạo — Way of Lucid Awakening (soul)
    # ------------------------------------------------------------------
    {
        "id": "hon_giac",
        "name": "Mộng Tỉnh Đạo",
        "title": "Thanh Tỉnh Phá Mộng",
        "gloss": "Way of Lucid Awakening",
        "summary": "Shattering sleep, charm, and fear into razor-sharp lucid clarity and guaranteed critical strikes.",
        "category": "soul",
        "accent": "#C4A5FF",
        "req": {},
        "silhouette": "sil_hon_giac",
        "road_name": "Tỉnh Mộng Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Ngộ Tỉnh (First Glimpse of Lucid Awakening)",
        "theme_stats": [
            "soul_res_pct", "crit_chance_pct", "crit_damage_pct", "status_resist_pct",
            "tam_ma_resist_pct", "x_soul", "accuracy_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tinh_than", "name": "Tỉnh Thần", "gloss": "Lucid Mind",
                "small_name": "Tỉnh Khí", "small": [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Ấn Đường Sáng (Clear Brow)", [("soul_res_pct", [], 2.5)]),
                    ("Tâm Không Mê (Unclouded)", [("status_resist_pct", [], 2.5)]),
                    ("Minh Thần (Bright Spirit)", [("soul_res_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Phá Mộng Thanh Thần (Shatter the Dream)", "Shatter the Dream", "major",
                             "When a status is applied to you, cleanse 1 debuff and gain +15% crit chance for 4 s (once per 3 s)."),
                "minors": [
                    eff("Mi Tâm Tịnh (Clear Brow)", "Clear Brow", "minor", "+12% soul resistance."),
                    eff("Tâm Vô Ảnh (Unclouded Mind)", "Unclouded Mind", "minor", "+12% status resistance."),
                ],
            },
            {
                "id": "nghiem_mong", "name": "Nghiệm Mộng", "gloss": "Dream-Piercing Crit",
                "small_name": "Giác Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Kiếm Tỉnh Mộng (Sharp Awakening)", [("crit_chance_pct", [], 2.0)]),
                    ("Phong Mang (Lucid Edge)", [("crit_damage_pct", [], 2.5)]),
                    ("Nhãn Quang (Piercing Eye)", [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Minh Tích Đoạn Mộng (Razor Clarity Crit)", "Razor Clarity Crit", "major",
                             "Whenever you cleanse a debuff, your next hit is a guaranteed critical strike with +30% crit damage."),
                "minors": [
                    eff("Mũi Tỉnh (Sharp Awakening)", "Sharp Awakening", "minor", "+8% crit chance."),
                    eff("Lưỡi Sáng (Lucid Edge)", "Lucid Edge", "minor", "+20% crit damage."),
                ],
            },
            {
                "id": "tran_ma", "name": "Trấn Ma", "gloss": "Fearless Heart",
                "small_name": "Trấn Khí", "small": [("tam_ma_resist_pct", [], 2.0), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Tĩnh Tâm Chung (Heart-Bell)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Thức Hải (Sea of Sense)", [("than_thuc_pct", [], 2.5)]),
                    ("Trấn Định (Steady Will)", [("soul_res_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Giác Tâm Trấn Ma (Awakened Will)", "Awakened Will", "major",
                             "On pulse every 4 s, cleanse 1 debuff and restore 5% max linh lực."),
                "minors": [
                    eff("Chuông Tâm (Heart-Bell)", "Heart-Bell", "minor", "Resist heart-demon whispers during cultivation and trials."),
                    eff("Ánh Mắt Vững (Steady Gaze)", "Steady Gaze", "minor", "+12% accuracy."),
                ],
            },
            {
                "id": "hoan_hon", "name": "Hoàn Hồn", "gloss": "Soul Recall",
                "small_name": "Hồn Khí", "small": [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Đoạn Mộng (Dream-Sever)", [("x_soul", [], 2.5)]),
                    ("Định Hồn (Soul Anchor)", [("soul_res_pct", [], 2.5)]),
                    ("Chém Hồn (Soul Slash)", [("x_soul", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Tỉnh Trảm Hồn (Lucid Soul-Strike)", "Lucid Soul-Strike", "major",
                             "Your critical hits gain +12% soul damage scaling and inflict 1 Slackened Soul stack for 4 s (once per 2 s)."),
                "minors": [
                    eff("Cắt Mộng (Dream-Sever)", "Dream-Sever", "minor", "+10% soul damage scaling."),
                    eff("Neo Thần (Soul Anchor)", "Soul Anchor", "minor", "+12% timer resistance."),
                ],
            },
            {
                "id": "quang_minh", "name": "Quang Minh", "gloss": "Dawn Clarity",
                "small_name": "Minh Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Thần Minh (Dawn Light)", [("crit_chance_pct", [], 2.0)]),
                    ("Mục Chuẩn (True Sight)", [("accuracy_pct", [], 2.5)]),
                    ("Sớm Mai (Early Dawn)", [("crit_damage_pct", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Thần Hi Phá Hiểu (Dawn-Break Flash)", "Dawn-Break Flash", "major",
                             "At fight start, gain +20% opening haste and +15% crit chance for 4 s."),
                "minors": [
                    eff("Sương Sớm (Waking-Soul Dew)", "Waking-Soul Dew", "minor", "Critical hits restore 2% max linh lực."),
                    eff("Tâm Sáng (Bright Mind)", "Bright Mind", "minor", "Gain deeper clarity during quiet seclusion."),
                ],
            },
        ],
        "capstones": [
            {"facet": "tinh_than", "name": "Vạn Cổ Trường Tỉnh (Eternal Lucid Awakening)", "effect": "Eternal Lucid Awakening", "tier": "keystone",
             "rule": "Whenever a debuff is applied to you, immediately cleanse 1 debuff (once per 1.5 s) and gain +20% crit chance and +35% crit damage; evade is reduced by 15%.",
             "closes": "Evade reduced by 15%"},
            {"facet": "nghiem_mong", "name": "Phá Mộng Thần Nhãn (Dream-Shattering Third Eye)", "effect": "Dream-Shattering Third Eye", "tier": "keystone",
             "rule": "On critical hit, gain +15% soul damage scaling, cleanse 1 debuff, and restore 4% max linh lực (once per 1.5 s); block rating is reduced by 15.",
             "closes": "Block rating reduced by 15"},
            {"facet": "hoan_hon", "name": "Vạn Hiểu Thần Chung (Bell of Ten Thousand Dawns)", "effect": "Bell of Ten Thousand Dawns", "tier": "keystone",
             "rule": "On pulse every 3 s, cleanse 1 debuff, heal 4% max health, and deal +15% damage; your resist is reduced by 12%.",
             "closes": "Resist reduced by 12%"},
        ],
    },

    # ------------------------------------------------------------------
    # 292. Tùy Tâm Đạo — Way of Spontaneous Intent (life)
    # ------------------------------------------------------------------
    {
        "id": "tuy_tam",
        "name": "Tùy Tâm Đạo",
        "title": "Vô Niệm Tùy Tâm",
        "gloss": "Way of Spontaneous Intent",
        "summary": "Zero-hesitation instincts cutting art cast cost and shifting smoothly between attack and guard.",
        "category": "life",
        "accent": "#7BE39A",
        "req": {},
        "silhouette": "sil_tuy_tam",
        "road_name": "Tùy Tâm Lộ",
        "road_spec": [("art_cost_pct", [], 2.0)],
        "start_name": "Ngộ Tùy (First Glimpse of Spontaneous Intent)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "basic_speed_pct", "evade_pct",
            "linh_luc_regen_pct", "attack_pct", "defense_pct", "co_duyen_pct",
        ],
        "facets": [
            {
                "id": "vo_nien", "name": "Vô Niệm", "gloss": "Zero Hesitation",
                "small_name": "Niệm Khí", "small": [("art_cost_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Khinh Tức (Light Breath)", [("art_cost_pct", [], 2.5)]),
                    ("Tốc Bút (Swift Brush)", [("art_speed_pct", [], 2.5)]),
                    ("Thuận Ý (Effortless Intent)", [("art_cost_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Vô Niệm Hành Vân (Effortless Flow)", "Effortless Flow", "major",
                             "Reduce art linh lực cost by 15% and gain +12% art cast speed."),
                "minors": [
                    eff("Hơi Nhẹ (Light Breath)", "Light Breath", "minor", "Reduce art linh lực cost by 8%."),
                    eff("Nét Bút Nhanh (Spontaneous Brushstroke)", "Spontaneous Brushstroke", "minor", "+10% art cast speed."),
                ],
            },
            {
                "id": "chuyen_the", "name": "Chuyển Thế", "gloss": "Fluid Stance",
                "small_name": "Thế Khí", "small": [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Nhu Chưởng (Yielding Palm)", [("defense_pct", [], 2.5)]),
                    ("Lưu Kình (Flowing Strike)", [("attack_pct", [], 2.5)]),
                    ("Công Thủ Tự Nhiên (Natural Shift)", [("attack_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Công Thủ Chuyển Hoàn (Attack-to-Guard Shift)", "Attack-to-Guard Shift", "major",
                             "Firing an art grants a 6% max health shield (once per 2 s); landing a basic hit grants +12% damage for 3 s."),
                "minors": [
                    eff("Chưởng Mềm (Yielding Palm)", "Yielding Palm", "minor", "+12 block rating."),
                    eff("Đòn Thuận (Flowing Strike)", "Flowing Strike", "minor", "+10% basic attack coefficient."),
                ],
            },
            {
                "id": "thuan_khi", "name": "Thuận Khí", "gloss": "Natural Current",
                "small_name": "Thuận Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Mạch Suối (Spring Vein)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Cổ Tay Nhanh (Nimble Wrist)", [("basic_speed_pct", [], 2.5)]),
                    ("Khí Lưu (Qi Current)", [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Thuận Mạch Lưu Chuyển (Unforced Meridian)", "Unforced Meridian", "major",
                             "When you fire an art, refund 15% of its linh lực cost and gain +12% basic attack speed for 3 s."),
                "minors": [
                    eff("Suối Nguồn (Spring Vein)", "Spring Vein", "minor", "+12% linh lực regeneration."),
                    eff("Khéo Tay (Freehand Flick)", "Freehand Flick", "minor", "+10% basic attack speed."),
                ],
            },
            {
                "id": "ung_bien", "name": "Ứng Biến", "gloss": "Instant Adaptation",
                "small_name": "Biến Khí", "small": [("evade_pct", [], 1.5), ("co_duyen_pct", [], 2.0)],
                "notables": [
                    ("Áo Rộng (Loose Robe)", [("evade_pct", [], 2.5)]),
                    ("Cơ Duyên (Serendipity)", [("co_duyen_pct", [], 3.0)]),
                    ("Nước Chảy (Water Step)", [("evade_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tùy Cơ Ứng Biến (Water-Like Adaptation)", "Water-Like Adaptation", "major",
                             "When hit, gain +5% evade for 4 s (stacks up to 3); when you evade, gain +15% damage for 3 s."),
                "minors": [
                    eff("Tay Áo Nhẹ (Loose Robe)", "Loose Robe", "minor", "+6% evade."),
                    eff("Duyên Tới (Serendipity)", "Serendipity", "minor", "Spot fortunate chances more easily in world events."),
                ],
            },
            {
                "id": "tu_tai", "name": "Tự Tại", "gloss": "Unbound Ease",
                "small_name": "Tự Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Bước Tiêu Dao (Carefree Step)", [("evade_pct", [], 2.0), ("basic_speed_pct", [], 1.5)]),
                    ("Tâm An (Quiet Ease)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Ý Tự Nhiên (Unforced Mind)", [("art_speed_pct", [], 2.0), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Tự Tại Liên Phát (Spontaneous Volley)", "Spontaneous Volley", "major",
                             "Every 3rd art you fire halves the linh lực cost of your next art and grants +15% opening haste."),
                "minors": [
                    eff("Tiêu Dao Bộ (Heart-Free Stride)", "Heart-Free Stride", "minor", "Travel lightly across paths without tiring."),
                    eff("An Nhiên (Quiet Ease)", "Quiet Ease", "minor", "+10% health regeneration."),
                ],
            },
        ],
        "capstones": [
            {"facet": "vo_nien", "name": "Vô Tâm Vô Phí (Formless Heart, Zero Cost)", "effect": "Formless Heart, Zero Cost", "tier": "keystone",
             "rule": "Reduce art linh lực cost by 28% and gain +20% art cast speed; your crit damage is reduced by 15%.",
             "closes": "Crit damage reduced by 15%"},
            {"facet": "chuyen_the", "name": "Âm Dương Tùy Chuyển (Yin-Yang Flowing Stance)", "effect": "Yin-Yang Flowing Stance", "tier": "keystone",
             "rule": "Firing an art grants a 9% max health shield and +15 block rating for 3 s; landing a hit grants +15% damage and +12% basic speed; resist is reduced by 12%.",
             "closes": "Resist reduced by 12%"},
            {"facet": "thuan_khi", "name": "Lưu Thủy Bất Tức (Endless Spontaneous Stream)", "effect": "Endless Spontaneous Stream", "tier": "keystone",
             "rule": "Whenever you fire an art, unleash a free hit and restore 5% max linh lực (once per 1.5 s); max health is reduced by 12%.",
             "closes": "Max health reduced by 12%"},
        ],
    },

    # ------------------------------------------------------------------
    # 293. Linh Mạch Đạo — Way of Earthly Leylines (element)
    # ------------------------------------------------------------------
    {
        "id": "linh_mach",
        "name": "Linh Mạch Đạo",
        "title": "Địa Mạch Trường Lưu",
        "gloss": "Way of Earthly Leylines",
        "summary": "Tapping subterranean spirit veins for deep linh lực reservoirs, steady regen, and overflow wards.",
        "category": "element",
        "accent": "#4EC99B",
        "req": {},
        "silhouette": "sil_linh_mach",
        "road_name": "Địa Mạch Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Ngộ Mạch (First Glimpse of Earthly Leylines)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct", "element_affinity_pct",
            "health_regen_pct", "cultivation_speed_pct", "herb_growth_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "dia_mach", "name": "Địa Mạch", "gloss": "Earth Vein",
                "small_name": "Mạch Khí", "small": [("linh_luc_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Ống Đá (Stone Conduit)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hồ Ngầm (Subterranean Pool)", [("linh_luc_pct", [], 2.5)]),
                    ("Khơi Mạch (Tap the Vein)", [("linh_luc_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thâm Địa Khai Mạch (Deep Leyline Tap)", "Deep Leyline Tap", "major",
                             "At fight start, restore 15% max linh lực and gain +18% linh lực regeneration."),
                "minors": [
                    eff("Đá Dẫn Khí (Stone Conduit)", "Stone Conduit", "minor", "+12% linh lực regeneration."),
                    eff("Đầm Ngầm (Subterranean Pool)", "Subterranean Pool", "minor", "+10% ward capacity."),
                ],
            },
            {
                "id": "tuan_hoan", "name": "Tuần Hoàn", "gloss": "Vein Circulation",
                "small_name": "Lưu Khí", "small": [("linh_luc_regen_inc_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Suối Ngọc (Jade Spring)", [("health_regen_pct", [], 2.5)]),
                    ("Dòng Đều (Steady Flow)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Sinh Tức (Living Breath)", [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Mạch Tuần Hoàn (Living Vein Pulse)", "Living Vein Pulse", "major",
                             "On pulse every 3 s while above 50% linh lực, restore 3% max health and 4% max linh lực."),
                "minors": [
                    eff("Ngọc Tuyền (Jade Spring)", "Jade Spring", "minor", "+12% health regeneration."),
                    eff("Mạch Chảy Đều (Steady Vein Current)", "Steady Vein Current", "minor", "+12% incoming health regeneration."),
                ],
            },
            {
                "id": "ngu_khai", "name": "Ngũ Khai", "gloss": "Elemental Conduit",
                "small_name": "Nguyên Khí", "small": [("element_affinity_pct", [], 1.5), ("herb_growth_pct", [], 1.5)],
                "notables": [
                    ("Rễ Đất (Earth-Rooted)", [("element_affinity_pct", [], 2.5)]),
                    ("Đất Linh (Spirit Soil)", [("herb_growth_pct", [], 2.5)]),
                    ("Ngũ Khí Hợp (Five-Vein Union)", [("element_affinity_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Linh Mạch Hội Tụ (Leyline Convergence)", "Leyline Convergence", "major",
                             "Whenever your linh lực overflows, convert the excess into a 6% max health shield and +12% damage for 4 s (once per 2 s)."),
                "minors": [
                    eff("Cắm Rễ Sâu (Earth-Rooted)", "Earth-Rooted", "minor", "+10% resist."),
                    eff("Thổ Nhưỡng (Spirit Soil)", "Spirit Soil", "minor", "Nurtures herb beds along earthly veins (+12% herb growth)."),
                ],
            },
            {
                "id": "tram_tich", "name": "Trầm Tích", "gloss": "Deep Reservoir",
                "small_name": "Tích Khí", "small": [("linh_luc_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Vách Đá (Bedrock Wall)", [("defense_pct", [], 2.5)]),
                    ("Mỏ Linh (Rich Vein)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Trầm Hồ (Deep Basin)", [("linh_luc_pct", [], 2.0), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Uyên Hải Trầm Tích (Abyssal Qi Reservoir)", "Abyssal Qi Reservoir", "major",
                             "On pulse every 4 s, grow your ward by 3% max health and retain shields longer."),
                "minors": [
                    eff("Tầng Đá Gốc (Bedrock Wall)", "Bedrock Wall", "minor", "Reduce incoming damage by 6%."),
                    eff("Long Mạch Tốt (Rich Vein)", "Rich Vein", "minor", "Steady ambient qi speeds quiet cultivation."),
                ],
            },
            {
                "id": "dan_mach", "name": "Dẫn Mạch", "gloss": "Vein Channeling",
                "small_name": "Dẫn Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Kênh Thông (Clear Channel)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Cộng Hưởng (Vein Resonance)", [("element_affinity_pct", [], 2.5)]),
                    ("Dòng Mạnh (Surge Vein)", [("linh_luc_regen_inc_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Địa Mạch Dũng Tuyền (Leyline Surge)", "Leyline Surge", "major",
                             "While above 70% linh lực, your attacks deal +20% damage and gain +12% pierce."),
                "minors": [
                    eff("Thông Mạch (Clear Channel)", "Clear Channel", "minor", "Reduce art linh lực cost by 8%."),
                    eff("Hòa Mạch (Vein Resonance)", "Vein Resonance", "minor", "+12% healing power."),
                ],
            },
        ],
        "capstones": [
            {"facet": "dia_mach", "name": "Vạn Lý Địa Mạch Tâm (Heart of the Ten-Thousand-Li Vein)", "effect": "Heart of the Ten-Thousand-Li Vein", "tier": "keystone",
             "rule": "Gain +30% linh lực regeneration, +5% linh lực on hit, and +3% ward growth on pulse every 4 s; evade is reduced by 15%.",
             "closes": "Evade reduced by 15%"},
            {"facet": "tuan_hoan", "name": "Linh Triều Bất Tận (Overflowing Spirit-Vein Tide)", "effect": "Overflowing Spirit-Vein Tide", "tier": "keystone",
             "rule": "On linh lực overflow, unleash a free hit, heal 5% max health, and gain an 8% max health shield (once per 2 s); crit chance is reduced by 12%.",
             "closes": "Crit chance reduced by 12%"},
            {"facet": "ngu_khai", "name": "Bất Tử Địa Mạch Thân (Immortal Earth-Vein Body)", "effect": "Immortal Earth-Vein Body", "tier": "keystone",
             "rule": "Gain +20% health regeneration, +20% linh lực regeneration, and 12% damage dampening while above 60% linh lực; basic attack speed is reduced by 15%.",
             "closes": "Basic attack speed reduced by 15%"},
        ],
    },

    # ------------------------------------------------------------------
    # 294. Vạn Kiếp Đạo — Way of Ten Thousand Tribulations (heaven)
    # ------------------------------------------------------------------
    {
        "id": "van_kiep",
        "name": "Vạn Kiếp Đạo",
        "title": "Vạn Kiếp Bất Diệt",
        "gloss": "Way of Ten Thousand Tribulations",
        "summary": "Tempering the body in tribulation lightning and self-inflicted trials to emerge unyielding.",
        "category": "heaven",
        "accent": "#F0B44C",
        "req": {},
        "silhouette": "sil_van_kiep",
        "road_name": "Kiếp Lôi Lộ",
        "road_spec": [("resist_pct", [], 2.0)],
        "start_name": "Ngộ Kiếp (First Glimpse of Ten Thousand Tribulations)",
        "theme_stats": [
            "khi_huyet_pct", "resist_pct", "status_resist_pct", "timer_resist_pct",
            "defense_pct", "attack_pct", "crit_damage_pct", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "loi_toi", "name": "Lôi Tôi", "gloss": "Lightning Tempering",
                "small_name": "Lôi Khí", "small": [("resist_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Sẹo Sét (Thunder-Scarred)", [("resist_pct", [], 2.5)]),
                    ("Tủy Sắt (Iron Marrow)", [("khi_huyet_pct", [], 2.5)]),
                    ("Lôi Cốt (Thunder Bone)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Lôi Tôi Thể (Tribulation Body-Forge)", "Tribulation Body-Forge", "major",
                             "Each time you are hit, gain 1 Tempered stack (cap 10); each stack grants +2% resist and +2% damage."),
                "minors": [
                    eff("Dấu Sét (Thunder-Scarred)", "Thunder-Scarred", "minor", "+10% resist."),
                    eff("Cốt Thiết (Iron Marrow)", "Iron Marrow", "minor", "Reduce incoming damage by 6%."),
                ],
            },
            {
                "id": "tu_kiep", "name": "Tự Kiếp", "gloss": "Self-Tribulation",
                "small_name": "Kiếp Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Tia Lửa Kiếp (Spark-Born)", [("crit_damage_pct", [], 2.5)]),
                    ("Tôi Đau (Pain-Tempered)", [("attack_pct", [], 2.5)]),
                    ("Lôi Phạt (Thunder Rebuke)", [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tự Dẫn Thiên Lôi (Self-Lightning Strike)", "Self-Lightning Strike", "major",
                             "When you fire an art, take a 3% max health self-hit to gain +25% damage on that art and inflict 1 Eroded stack."),
                "minors": [
                    eff("Sinh Từ Tia Sét (Spark-Born)", "Spark-Born", "minor", "+20% crit damage."),
                    eff("Chịu Đau Sinh Khí (Pain-Tempered)", "Pain-Tempered", "minor", "Restore 3% max linh lực whenever you are hit (once per 1.5 s)."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unyielding",
                "small_name": "Khuất Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Xương Không Gãy (Unbroken Bone)", [("status_resist_pct", [], 2.5)]),
                    ("Nghịch Thời (Defy the Clock)", [("timer_resist_pct", [], 2.5)]),
                    ("Chí Bất Tử (Undying Will)", [("khi_huyet_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Độ Cửu Trọng Kiếp (Survive the Ninth Bolt)", "Survive the Ninth Bolt", "major",
                             "Once per fight, refuse defeat, heal 22% max health, and gain a 15% max health shield."),
                "minors": [
                    eff("Thiết Cốt (Unbroken Bone)", "Unbroken Bone", "minor", "+12% status resistance."),
                    eff("Chống Hạn (Defy the Clock)", "Defy the Clock", "minor", "+14% timer resistance."),
                ],
            },
            {
                "id": "kiep_van", "name": "Kiếp Vân", "gloss": "Tribulation Cloud",
                "small_name": "Vân Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Mây Đen (Heavy Cloud)", [("defense_pct", [], 2.5)]),
                    ("Cọc Dẫn Lôi (Grounding Rod)", [("resist_pct", [], 2.5)]),
                    ("Tụ Vân (Storm Gathering)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Tụ Vân Giáng Lôi (Gathering Storm-Cloud)", "Gathering Storm-Cloud", "major",
                             "Every 3rd time you are hit, unleash a thunder counter strike and gain an 8% max health shield."),
                "minors": [
                    eff("Mây Nặng (Heavy Cloud)", "Heavy Cloud", "minor", "+12 block rating."),
                    eff("Dẫn Lôi Đài (Grounding Rod)", "Grounding Rod", "minor", "Weather heavenly tribulations with steadier resilience."),
                ],
            },
            {
                "id": "thien_uy", "name": "Thiên Uy", "gloss": "Heaven's Might",
                "small_name": "Uy Khí", "small": [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Vết Sét (Lightning Scar)", [("attack_pct", [], 2.5)]),
                    ("Kiếp Ngộ (Tribulation Insight)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Nghịch Thiên (Heaven-Defying)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Kiếp Lôi Ấn Ký (Tribulation Thunder-Seal)", "Tribulation Thunder-Seal", "major",
                             "While below 50% health, gain +22% damage, +15% art cast speed, and 8% life leech."),
                "minors": [
                    eff("Sét Đánh Dấu (Lightning Scar)", "Lightning Scar", "minor", "+10% armor penetration."),
                    eff("Độ Kiếp Ngộ Đạo (Dao-Tribulation)", "Dao-Tribulation", "minor", "Draw sharper Dao insight when breaking through realms."),
                ],
            },
        ],
        "capstones": [
            {"facet": "loi_toi", "name": "Vạn Kiếp Kim Cang (Ten-Thousand-Tribulation Vajra)", "effect": "Ten-Thousand-Tribulation Vajra", "tier": "keystone",
             "rule": "Each hit taken grants +2% resist and +1% dampening (up to 15 stacks), and at 10+ stacks you become Unmoved; evade is reduced by 15%.",
             "closes": "Evade reduced by 15%"},
            {"facet": "tu_kiep", "name": "Phệ Thiên Tự Kiếp (Heaven-Devouring Self-Bolt)", "effect": "Heaven-Devouring Self-Bolt", "tier": "keystone",
             "rule": "On hit landed, take a 2% max health self-hit (once per 1 s) to gain +28% damage and +20% ward bypass; healing taken is reduced by 20%.",
             "closes": "Healing taken reduced by 20%"},
            {"facet": "bat_khuat", "name": "Cửu Thiên Bất Diệt Kiếp (Undying Nine-Heaven Tribulation)", "effect": "Undying Nine-Heaven Tribulation", "tier": "keystone",
             "rule": "Once per fight, refuse defeat, cleanse 3 debuffs, heal 25% max health, and gain a 30% max health shield; art linh lực cost increases by 15%.",
             "closes": "Art linh lực cost increased by 15%"},
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("kinh_guong", "Ten-Thousand-Facet Mirror"), ("van_kiep", "Heaven-Devouring Self-Bolt")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("phuong_vi", "Void-Bearing Blink")),
    (("xich_chain", "Unbreakable Spirit Shackles"), ("tuy_tam", "Endless Spontaneous Stream")),
    (("hon_giac", "Eternal Lucid Awakening"), ("linh_mach", "Immortal Earth-Vein Body")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("ngoc_ty", "Eternal Earth-Anchor Seal"): ([], ["evade"]),
    ("phuong_vi", "Void-Bearing Blink"): (["evade"], ["block"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 287. kinh_guong ===
    "First-Light Mirror": _dao_eff(
        "kinh_guong",
        "Gain +1 first-hit reflection charge, and +12% resist while holding a shield.",
        [
            {"id": "eff:First-Light Mirror:rf", "on": "always",
             "do": [{"mod": {"reflect_first": 1}}]},
            {"id": "eff:First-Light Mirror:res", "on": "always",
             "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"resist": 12}}]},
        ],
    ),
    "Polished Surface": _dao_eff(
        "kinh_guong", "+10% resist.",
        [{"id": "eff:Polished Surface", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Silvered Backing": _dao_eff(
        "kinh_guong", "+12 block rating.",
        [{"id": "eff:Silvered Backing", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Crit-Echo Glass": _dao_eff(
        "kinh_guong",
        "When struck by a critical hit, return 28% of the damage as spirit damage and restore 6% max linh lực (once per 2 s).",
        [{"id": "eff:Crit-Echo Glass", "on": "was_hit",
          "filter": {"is_crit": True},
          "limit": {"cooldown": 2.0},
          "do": [{"return_damage": {"share": 0.28, "dtype": "soul"}},
                 {"gain_qi": {"share": 0.06}}]}],
    ),
    "Shatter Glint": _dao_eff(
        "kinh_guong",
        "When hit by a critical strike, apply 1 Blinded stack for 3 s (once per 2 s).",
        [{"id": "eff:Shatter Glint", "on": "was_hit",
          "filter": {"is_crit": True},
          "limit": {"cooldown": 2.0},
          "do": [{"status": {"id": "blinded", "stacks": 1, "dur": 3.0}}]}],
    ),
    "Hardened Bevel": _dao_eff(
        "kinh_guong",
        "At fight start, gain a 10% max health shield.",
        [{"id": "eff:Hardened Bevel", "on": "fight_start",
          "do": [{"shield": {"share": 0.10, "of": "hp"}}]}],
    ),
    "Curse-Turning Mirror": _dao_eff(
        "kinh_guong",
        "Reflect 25% of incoming curse and soul effects back to the caster.",
        [{"id": "eff:Curse-Turning Mirror", "on": "always",
          "do": [{"mod": {"curse_reflect": 25, "soul_reflect": 25}}]}],
    ),
    "Clear Glass": _dao_eff(
        "kinh_guong", "+12% status resistance.",
        [{"id": "eff:Clear Glass", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Calm Mirror": _dao_eff(
        "kinh_guong", "+10% soul resistance.",
        [{"id": "eff:Calm Mirror", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Mirror Mirage": _dao_eff(
        "kinh_guong",
        "At fight start, conjure 1 mirror decoy to absorb an incoming blow.",
        [{"id": "eff:Mirror Mirage", "on": "fight_start",
          "do": [{"decoy": {"n": 1}}]}],
    ),
    "Refracted Stride": _dao_eff(
        "kinh_guong", "+6% evade.",
        [{"id": "eff:Refracted Stride", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Mirror Parley": _world_eff(
        "kinh_guong", "Read intentions clearly in social encounters (+8% social rapport).", "world_social",
    ),
    "Unclouded Heart-Mirror": _dao_eff(
        "kinh_guong",
        "Whenever you block an attack, restore 2.5% max health and gain a 4% max health shield (once per 2 s).",
        [{"id": "eff:Unclouded Heart-Mirror", "on": "blocked",
          "limit": {"cooldown": 2.0},
          "do": [{"heal": {"share": 0.025, "of": "hp"}},
                 {"shield": {"share": 0.04, "of": "hp"}}]}],
    ),
    "Still-Water Mirror": _dao_eff(
        "kinh_guong", "+12% timer resistance.",
        [{"id": "eff:Still-Water Mirror", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "True Image": _dao_eff(
        "kinh_guong", "+10% accuracy.",
        [{"id": "eff:True Image", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Ten-Thousand-Facet Mirror": _dao_eff(
        "kinh_guong",
        "Gain +2 first-hit reflection charges and +30% return damage, but your evade is reduced by 12%.",
        [
            {"id": "eff:Ten-Thousand-Facet Mirror:mod", "on": "always",
             "do": [{"mod": {"reflect_first": 2, "evade": -12}}]},
            {"id": "eff:Ten-Thousand-Facet Mirror:ret", "on": "was_hit",
             "if": [{"read": "event.amount", "op": ">", "value": 0}],
             "limit": {"cooldown": 2.0},
             "do": [{"return_damage": {"share": 0.30, "dtype": "soul"}}]},
        ],
    ),
    "Twin-Mirror Shatter Rebound": _dao_eff(
        "kinh_guong",
        "When struck by a critical hit, return 45% damage as spirit damage and apply 2 Blinded stacks (once per 1.5 s); healing taken is reduced by 15%.",
        [
            {"id": "eff:Twin-Mirror Shatter Rebound:hit", "on": "was_hit",
             "filter": {"is_crit": True},
             "limit": {"cooldown": 1.5},
             "do": [{"return_damage": {"share": 0.45, "dtype": "soul"}},
                    {"status": {"id": "blinded", "stacks": 2, "dur": 3.5}}]},
            {"id": "eff:Twin-Mirror Shatter Rebound:mod", "on": "always",
             "do": [{"mod": {"heal_taken": -15}}]},
        ],
    ),
    "Pure Heart Curse-Mirror": _dao_eff(
        "kinh_guong",
        "Gain +35% curse reflection and +35% soul reflection, and cleanse 1 debuff on pulse every 4 s; direct damage dealt is reduced by 10%.",
        [
            {"id": "eff:Pure Heart Curse-Mirror:mod", "on": "always",
             "do": [{"mod": {"curse_reflect": 35, "soul_reflect": 35, "dmg_more": -10}}]},
            {"id": "eff:Pure Heart Curse-Mirror:pulse", "on": "pulse",
             "limit": {"cooldown": 4.0},
             "do": [{"cleanse": {"n": 1}}]},
        ],
    ),

    # === 288. ngoc_ty ===
    "Imperial Seal Imprint": _dao_eff(
        "ngoc_ty",
        "Every 2 arts you fire stamp the arena with an Imperial Seal ground tag and inflict 2 Pressed stacks for 4 s.",
        [
            {"id": "eff:Imperial Seal Imprint:cnt", "on": "art_fired",
             "do": [{"counter": {"id": "ngoc_ty_seal_cnt", "add": 1}}]},
            {"id": "eff:Imperial Seal Imprint:proc", "on": "art_fired",
             "if": [{"read": "own.counter.ngoc_ty_seal_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "ngoc_ty_seal_cnt", "set": 0}},
                    {"ground_tag": {"tag": "imperial_seal"}},
                    {"status": {"id": "pressed", "stacks": 2, "dur": 4.0}}]},
        ],
        counters=[{"id": "ngoc_ty_seal_cnt", "cap": 2}],
    ),
    "Precious Sealstone": _dao_eff(
        "ngoc_ty", "+10% artifact attack.",
        [{"id": "eff:Precious Sealstone", "on": "always", "do": [{"mod": {"dmg_more": 6}}]}],
    ),
    "Vermilion Ink": _dao_eff(
        "ngoc_ty",
        "Deal +12% damage to Pressed foes.",
        [{"id": "eff:Vermilion Ink", "on": "always",
          "if": [{"read": "foe.status.pressed", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Mountain-Crushing Seal": _dao_eff(
        "ngoc_ty",
        "Your arts apply 2 Weighed stacks for 4 s, and deal +18% damage against Pressed targets.",
        [
            {"id": "eff:Mountain-Crushing Seal:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "weighed", "stacks": 2, "dur": 4.0}}]},
            {"id": "eff:Mountain-Crushing Seal:dmg", "on": "always",
             "if": [{"read": "foe.status.pressed", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 18}}]},
        ],
    ),
    "Heavy Stamp": _dao_eff(
        "ngoc_ty", "+12% basic attack coefficient.",
        [{"id": "eff:Heavy Stamp", "on": "always", "do": [{"mod": {"basic_coef": 12}}]}],
    ),
    "Sinking Jade": _dao_eff(
        "ngoc_ty",
        "Your hits apply 1 Pressed stack for 3 s (once per 2 s).",
        [{"id": "eff:Sinking Jade", "on": "hit_landed",
          "limit": {"cooldown": 2.0},
          "do": [{"status": {"id": "pressed", "stacks": 1, "dur": 3.0}}]}],
    ),
    "Unmovable Seal Anchor": _dao_eff(
        "ngoc_ty",
        "You cannot be displaced, and at fight start anchor the ground and gain a 14% max health shield.",
        [
            {"id": "eff:Unmovable Seal Anchor:mod", "on": "always",
             "do": [{"mod": {"unmoved": 1}}]},
            {"id": "eff:Unmovable Seal Anchor:start", "on": "fight_start",
             "do": [{"ground_tag": {"tag": "seal_anchor"}},
                    {"shield": {"share": 0.14, "of": "hp"}}]},
        ],
    ),
    "Jade-Seal Stance": _dao_eff(
        "ngoc_ty", "+15 block rating.",
        [{"id": "eff:Jade-Seal Stance", "on": "always", "do": [{"mod": {"block": 15}}]}],
    ),
    "Jade Bastion": _dao_eff(
        "ngoc_ty", "+10% resist.",
        [{"id": "eff:Jade Bastion", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Sovereign Seal Ward": _dao_eff(
        "ngoc_ty",
        "Whenever you fire an art, gain a 7% max health shield (once per 1.5 s).",
        [{"id": "eff:Sovereign Seal Ward", "on": "art_fired",
          "limit": {"cooldown": 1.5},
          "do": [{"shield": {"share": 0.07, "of": "hp"}}]}],
    ),
    "Seal-Carver Hand": _world_eff(
        "ngoc_ty", "Higher chance of top-grade results when refining artifacts.", "refining",
    ),
    "Imperial Guard": _dao_eff(
        "ngoc_ty", "Reduce incoming damage by 6%.",
        [{"id": "eff:Imperial Guard", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Decree of Suppression": _dao_eff(
        "ngoc_ty",
        "Against Pressed foes, your hits apply 1 Stagnation stack for 3 s (once per 2 s) and gain +14% armor penetration.",
        [
            {"id": "eff:Decree of Suppression:hit", "on": "hit_landed",
             "if": [{"read": "foe.status.pressed", "op": ">=", "value": 1}],
             "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "stagnation", "stacks": 1, "dur": 3.0}}]},
            {"id": "eff:Decree of Suppression:pen", "on": "always",
             "if": [{"read": "foe.status.pressed", "op": ">=", "value": 1}],
             "do": [{"mod": {"pen": 14}}]},
        ],
    ),
    "Iron Edict": _dao_eff(
        "ngoc_ty", "+10% armor penetration.",
        [{"id": "eff:Iron Edict", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Lingering Authority": _dao_eff(
        "ngoc_ty", "+15% status duration.",
        [{"id": "eff:Lingering Authority", "on": "always", "do": [{"mod": {"status_dur": 15}}]}],
    ),
    "Jade Seal of Nine Provinces": _dao_eff(
        "ngoc_ty",
        "Every art you fire anchors the ground and applies 2 Pressed and 2 Weighed stacks for 4 s; your evade is reduced by 15%.",
        [
            {"id": "eff:Jade Seal of Nine Provinces:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"ground_tag": {"tag": "nine_provinces"}},
                    {"status": {"id": "pressed", "stacks": 2, "dur": 4.0}},
                    {"status": {"id": "weighed", "stacks": 2, "dur": 4.0}}]},
            {"id": "eff:Jade Seal of Nine Provinces:mod", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Sky-Crushing Imperial Stamp": _dao_eff(
        "ngoc_ty",
        "Hits against Pressed targets ignore block and deal +25% damage; your basic attack speed is reduced by 12%.",
        [
            {"id": "eff:Sky-Crushing Imperial Stamp:hit", "on": "always",
             "if": [{"read": "foe.status.pressed", "op": ">=", "value": 1}],
             "do": [{"mod": {"ignore_block": 1, "dmg_more": 25}}]},
            {"id": "eff:Sky-Crushing Imperial Stamp:mod", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),
    "Eternal Earth-Anchor Seal": _dao_eff(
        "ngoc_ty",
        "Gain Unmoved, a 15% max health shield floor, and 10% incoming damage dampening; you cannot evade.",
        [{"id": "eff:Eternal Earth-Anchor Seal", "on": "always",
          "do": [{"mod": {"unmoved": 1, "shield_floor": 15, "dampen_taken": 10, "no_evade": 1}}]}],
    ),

    # === 289. xich_chain ===
    "Iron-Link Snare": _dao_eff(
        "xich_chain",
        "Your hits apply 1 Snared stack for 3 s; if the target is already Snared, also apply 1 Bound stack (once per 2 s).",
        [
            {"id": "eff:Iron-Link Snare:bound", "on": "hit_landed",
             "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
             "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "bound", "stacks": 1, "dur": 3.0}}]},
            {"id": "eff:Iron-Link Snare:snare", "on": "hit_landed",
             "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "snared", "stacks": 1, "dur": 3.0}}]},
        ],
    ),
    "True Throw": _dao_eff(
        "xich_chain", "+14% accuracy.",
        [{"id": "eff:True Throw", "on": "always", "do": [{"mod": {"acc": 14}}]}],
    ),
    "Heavy Links": _dao_eff(
        "xich_chain", "+15% status duration.",
        [{"id": "eff:Heavy Links", "on": "always", "do": [{"mod": {"status_dur": 15}}]}],
    ),
    "Barbed Chain-Hook": _dao_eff(
        "xich_chain",
        "Your hits apply 1 Hooked stack for 4 s (once per 1.5 s); critical hits against Hooked targets inflict 2 Bleed stacks.",
        [
            {"id": "eff:Barbed Chain-Hook:hook", "on": "hit_landed",
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "hooked", "stacks": 1, "dur": 4.0}}]},
            {"id": "eff:Barbed Chain-Hook:bleed", "on": "crit",
             "if": [{"read": "foe.status.hooked", "op": ">=", "value": 1}],
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "bleed", "stacks": 2, "dur": 4.0}}]},
        ],
    ),
    "Jagged Barb": _dao_eff(
        "xich_chain", "+10% pierce.",
        [{"id": "eff:Jagged Barb", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Slack Yank": _dao_eff(
        "xich_chain",
        "When an attack of yours is evaded, apply 1 Hooked stack and gain +15% accuracy for 3 s.",
        [
            {"id": "eff:Slack Yank:hook", "on": "was_evaded",
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "hooked", "stacks": 1, "dur": 4.0}},
                    {"counter": {"id": "xich_chain_yank_acc", "set": 1}}]},
            {"id": "eff:Slack Yank:mod", "on": "always",
             "if": [{"read": "own.counter.xich_chain_yank_acc", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 15}}]},
        ],
        counters=[{"id": "xich_chain_yank_acc", "cap": 1}],
    ),
    "No-Escape Shackle": _dao_eff(
        "xich_chain",
        "Lock down fleeing foes and gain +20% accuracy against Snared or Bound targets.",
        [
            {"id": "eff:No-Escape Shackle:lock", "on": "always",
             "do": [{"mod": {"lock": 1}}]},
            {"id": "eff:No-Escape Shackle:acc", "on": "always",
             "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 20}}]},
        ],
    ),
    "Tighten Loop": _world_eff(
        "xich_chain", "Improves success when tracking and hunting spirit beasts.", "hunting",
    ),
    "Swift Reel": _dao_eff(
        "xich_chain", "+10% basic attack speed.",
        [{"id": "eff:Swift Reel", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Chain-Whip Parry": _dao_eff(
        "xich_chain",
        "When you block an attack, apply 1 Snared stack to the attacker and return 18% physical damage (once per 1.5 s).",
        [{"id": "eff:Chain-Whip Parry", "on": "blocked",
          "limit": {"cooldown": 1.5},
          "do": [{"status": {"id": "snared", "stacks": 1, "dur": 3.0}},
                 {"return_damage": {"share": 0.18, "dtype": "phys"}}]}],
    ),
    "Coiled Parry": _dao_eff(
        "xich_chain", "+12 block rating.",
        [{"id": "eff:Coiled Parry", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Tempered Link": _dao_eff(
        "xich_chain", "+10% resist.",
        [{"id": "eff:Tempered Link", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Soul-Fetter Chain": _dao_eff(
        "xich_chain",
        "While your target is Bound, inflict 1 Heavy Breath stack on pulse every 3 s and gain +15% armor penetration.",
        [
            {"id": "eff:Soul-Fetter Chain:pulse", "on": "pulse",
             "if": [{"read": "foe.status.bound", "op": ">=", "value": 1}],
             "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "heavy_breath", "stacks": 1, "dur": 3.5}}]},
            {"id": "eff:Soul-Fetter Chain:pen", "on": "always",
             "if": [{"read": "foe.status.bound", "op": ">=", "value": 1}],
             "do": [{"mod": {"pen": 15}}]},
        ],
    ),
    "Lingering Shackle": _dao_eff(
        "xich_chain", "+15% stack duration.",
        [{"id": "eff:Lingering Shackle", "on": "always", "do": [{"mod": {"stack_dur": 15}}]}],
    ),
    "Cold Link": _dao_eff(
        "xich_chain", "+10% armor penetration.",
        [{"id": "eff:Cold Link", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Nine-Ring Heaven-Locking Chain": _dao_eff(
        "xich_chain",
        "Hits cycle Bound, Snared, and Hooked stacks and deal +22% damage to Bound targets; art cast speed is reduced by 15%.",
        [
            {"id": "eff:Nine-Ring Heaven-Locking Chain:hit", "on": "hit_landed",
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "bound", "stacks": 1, "dur": 3.5}},
                    {"status": {"id": "snared", "stacks": 1, "dur": 3.5}},
                    {"status": {"id": "hooked", "stacks": 1, "dur": 3.5}}]},
            {"id": "eff:Nine-Ring Heaven-Locking Chain:dmg", "on": "always",
             "if": [{"read": "foe.status.bound", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 22}}]},
            {"id": "eff:Nine-Ring Heaven-Locking Chain:mod", "on": "always",
             "do": [{"mod": {"art_speed": -15}}]},
        ],
    ),
    "Blood-Iron Hooked Flail": _dao_eff(
        "xich_chain",
        "Hits against Hooked foes inflict 2 Bleed stacks and Hooked targets with 2+ stacks cannot evade; your resist is reduced by 12%.",
        [
            {"id": "eff:Blood-Iron Hooked Flail:bleed", "on": "hit_landed",
             "if": [{"read": "foe.status.hooked", "op": ">=", "value": 1}],
             "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "bleed", "stacks": 2, "dur": 4.0}}]},
            {"id": "eff:Blood-Iron Hooked Flail:mod", "on": "always",
             "do": [{"mod": {"resist": -12}}]},
        ],
    ),
    "Unbreakable Spirit Shackles": _dao_eff(
        "xich_chain",
        "Lock enemy escape, gain +25% status duration and +25% accuracy; your evade is reduced by 15%.",
        [{"id": "eff:Unbreakable Spirit Shackles", "on": "always",
          "do": [{"mod": {"lock": 1, "status_dur": 25, "acc": 25, "evade": -15}}]}],
    ),

    # === 290. phuong_vi ===
    "Eight-Bearing Shift": _dao_eff(
        "phuong_vi",
        "When you evade an attack, gain +15% accuracy and +12% crit chance for 4 s (stacks up to 2 times).",
        [
            {"id": "eff:Eight-Bearing Shift:ev", "on": "evaded",
             "do": [{"counter": {"id": "phuong_vi_shift_cnt", "add": 1}}]},
            {"id": "eff:Eight-Bearing Shift:mod", "on": "always",
             "scale": {"read": "own.counter.phuong_vi_shift_cnt", "per": 1, "cap": 2},
             "do": [{"mod": {"acc": 15, "crit": 12}}]},
        ],
        counters=[{"id": "phuong_vi_shift_cnt", "cap": 2}],
    ),
    "True North": _dao_eff(
        "phuong_vi", "+12% accuracy.",
        [{"id": "eff:True North", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Side-Step Bearing": _dao_eff(
        "phuong_vi", "+6% evade.",
        [{"id": "eff:Side-Step Bearing", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Spatial Blink Counter": _dao_eff(
        "phuong_vi",
        "When you evade an attack, trigger a counter strike and restore 4% max linh lực (once per 1.5 s).",
        [{"id": "eff:Spatial Blink Counter", "on": "evaded",
          "limit": {"cooldown": 1.5},
          "do": [{"free_hit": {"c_trig": 0.45}},
                 {"gain_qi": {"share": 0.04}}]}],
    ),
    "Shortened Step": _dao_eff(
        "phuong_vi", "+10% art cast speed.",
        [{"id": "eff:Shortened Step", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Slip the Horizon": _world_eff(
        "phuong_vi", "Move faster when traveling across regions.", "travel",
    ),
    "Vector-Locked Strike": _dao_eff(
        "phuong_vi",
        "If an attack of yours is evaded, your next hit gains +25% accuracy and is a guaranteed critical strike.",
        [
            {"id": "eff:Vector-Locked Strike:miss", "on": "was_evaded",
             "do": [{"counter": {"id": "phuong_vi_lock_cnt", "set": 1}}]},
            {"id": "eff:Vector-Locked Strike:mod", "on": "always",
             "if": [{"read": "own.counter.phuong_vi_lock_cnt", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 25, "sure_crit": 1}}]},
            {"id": "eff:Vector-Locked Strike:clr", "on": "hit_landed",
             "if": [{"read": "own.counter.phuong_vi_lock_cnt", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "phuong_vi_lock_cnt", "set": 0}}]},
        ],
        counters=[{"id": "phuong_vi_lock_cnt", "cap": 1}],
    ),
    "Sharp Angle": _dao_eff(
        "phuong_vi", "+10% pierce.",
        [{"id": "eff:Sharp Angle", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Sightline": _dao_eff(
        "phuong_vi", "+8% crit chance.",
        [{"id": "eff:Sightline", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Mirage Bearing": _dao_eff(
        "phuong_vi",
        "At fight start, leave 1 spatial decoy behind and gain +15% evasion against periodic ticks.",
        [
            {"id": "eff:Mirage Bearing:dec", "on": "fight_start",
             "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:Mirage Bearing:mod", "on": "always",
             "do": [{"mod": {"tick_evade": 15}}]},
        ],
    ),
    "Wind-Bearing": _dao_eff(
        "phuong_vi", "+10% basic attack speed.",
        [{"id": "eff:Wind-Bearing", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Elusive Axis": _dao_eff(
        "phuong_vi", "+12% timer resistance.",
        [{"id": "eff:Elusive Axis", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Zero-Point Alignment": _dao_eff(
        "phuong_vi",
        "Every 3rd hit you land deals +20% damage and gains +15% ward bypass.",
        [
            {"id": "eff:Zero-Point Alignment:cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "phuong_vi_zero_cnt", "add": 1}}]},
            {"id": "eff:Zero-Point Alignment:mod", "on": "always",
             "if": [{"read": "own.counter.phuong_vi_zero_cnt", "op": ">=", "value": 2}],
             "do": [{"mod": {"dmg_more": 20, "bypass": 15}}]},
            {"id": "eff:Zero-Point Alignment:rst", "on": "hit_landed",
             "if": [{"read": "own.counter.phuong_vi_zero_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "phuong_vi_zero_cnt", "set": 0}}]},
        ],
        counters=[{"id": "phuong_vi_zero_cnt", "cap": 3}],
    ),
    "Compass Eye": _dao_eff(
        "phuong_vi", "+15% crit damage.",
        [{"id": "eff:Compass Eye", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Star-Chart Path": _world_eff(
        "phuong_vi", "Reveal safer routes while charting the world map.", "world_map",
    ),
    "Nine-Palace Spatial Reversal": _dao_eff(
        "phuong_vi",
        "When you evade, unleash a free hit, gain a 5% max health shield, and restore 5% max linh lực (once per 1.5 s); defense is reduced by 12%.",
        [
            {"id": "eff:Nine-Palace Spatial Reversal:ev", "on": "evaded",
             "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c_trig": 0.4}},
                    {"shield": {"share": 0.05, "of": "hp"}},
                    {"gain_qi": {"share": 0.05}}]},
            {"id": "eff:Nine-Palace Spatial Reversal:mod", "on": "always",
             "do": [{"mod": {"resist": -12}}]},
        ],
    ),
    "Void-Bearing Blink": _dao_eff(
        "phuong_vi",
        "Gain +18% evade, +20% tick evade, and guaranteed escape; you cannot block.",
        [{"id": "eff:Void-Bearing Blink", "on": "always",
          "do": [{"mod": {"evade": 18, "tick_evade": 20, "escape_sure": 1, "no_block": 1}}]}],
    ),
    "Absolute Vector Convergence": _dao_eff(
        "phuong_vi",
        "Gain +30% accuracy, +20% ward bypass, and every 4th hit is a guaranteed crit; healing taken is reduced by 15%.",
        [
            {"id": "eff:Absolute Vector Convergence:mod", "on": "always",
             "do": [{"mod": {"acc": 30, "bypass": 20, "counted_crit": 4, "heal_taken": -15}}]},
        ],
    ),

    # === 291. hon_giac ===
    "Shatter the Dream": _dao_eff(
        "hon_giac",
        "When a status is applied to you, cleanse 1 debuff and gain +15% crit chance for 4 s (once per 3 s).",
        [
            {"id": "eff:Shatter the Dream:cln", "on": "status_applied",
             "limit": {"cooldown": 3.0},
             "do": [{"cleanse": {"n": 1}},
                    {"counter": {"id": "hon_giac_shatter_cnt", "set": 1}}]},
            {"id": "eff:Shatter the Dream:mod", "on": "always",
             "if": [{"read": "own.counter.hon_giac_shatter_cnt", "op": ">=", "value": 1}],
             "do": [{"mod": {"crit": 15}}]},
        ],
        counters=[{"id": "hon_giac_shatter_cnt", "cap": 1}],
    ),
    "Clear Brow": _dao_eff(
        "hon_giac", "+12% soul resistance.",
        [{"id": "eff:Clear Brow", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Unclouded Mind": _dao_eff(
        "hon_giac", "+12% status resistance.",
        [{"id": "eff:Unclouded Mind", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Razor Clarity Crit": _dao_eff(
        "hon_giac",
        "Whenever you cleanse a debuff, your next hit is a guaranteed critical strike with +30% crit damage.",
        [
            {"id": "eff:Razor Clarity Crit:cln", "on": "cleansed",
             "do": [{"counter": {"id": "hon_giac_clarity_cnt", "set": 1}}]},
            {"id": "eff:Razor Clarity Crit:mod", "on": "always",
             "if": [{"read": "own.counter.hon_giac_clarity_cnt", "op": ">=", "value": 1}],
             "do": [{"mod": {"sure_crit": 1, "crit_mult": 30}}]},
            {"id": "eff:Razor Clarity Crit:clr", "on": "hit_landed",
             "if": [{"read": "own.counter.hon_giac_clarity_cnt", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "hon_giac_clarity_cnt", "set": 0}}]},
        ],
        counters=[{"id": "hon_giac_clarity_cnt", "cap": 1}],
    ),
    "Sharp Awakening": _dao_eff(
        "hon_giac", "+8% crit chance.",
        [{"id": "eff:Sharp Awakening", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Lucid Edge": _dao_eff(
        "hon_giac", "+20% crit damage.",
        [{"id": "eff:Lucid Edge", "on": "always", "do": [{"mod": {"crit_mult": 20}}]}],
    ),
    "Awakened Will": _dao_eff(
        "hon_giac",
        "On pulse every 4 s, cleanse 1 debuff and restore 5% max linh lực.",
        [{"id": "eff:Awakened Will", "on": "pulse",
          "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"n": 1}},
                 {"gain_qi": {"share": 0.05}}]}],
    ),
    "Heart-Bell": _world_eff(
        "hon_giac", "Resist heart-demon whispers during cultivation and trials.", "tam_ma",
    ),
    "Steady Gaze": _dao_eff(
        "hon_giac", "+12% accuracy.",
        [{"id": "eff:Steady Gaze", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Lucid Soul-Strike": _dao_eff(
        "hon_giac",
        "Your critical hits gain +12% soul damage scaling and inflict 1 Slackened Soul stack for 4 s (once per 2 s).",
        [
            {"id": "eff:Lucid Soul-Strike:mod", "on": "always",
             "do": [{"mod": {"x_soul": 12}}]},
            {"id": "eff:Lucid Soul-Strike:crit", "on": "crit",
             "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "slackened_soul", "stacks": 1, "dur": 4.0}}]},
        ],
    ),
    "Dream-Sever": _dao_eff(
        "hon_giac", "+10% soul damage scaling.",
        [{"id": "eff:Dream-Sever", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Soul Anchor": _dao_eff(
        "hon_giac", "+12% timer resistance.",
        [{"id": "eff:Soul Anchor", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Dawn-Break Flash": _dao_eff(
        "hon_giac",
        "At fight start, gain +20% opening haste and +15% crit chance for 4 s.",
        [{"id": "eff:Dawn-Break Flash", "on": "always",
          "if": [{"read": "time", "op": "<=", "value": 4.0}],
          "do": [{"mod": {"opening_haste": 20, "crit": 15}}]}],
    ),
    "Waking-Soul Dew": _dao_eff(
        "hon_giac",
        "Critical hits restore 2% max linh lực.",
        [{"id": "eff:Waking-Soul Dew", "on": "crit",
          "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Bright Mind": _world_eff(
        "hon_giac", "Gain deeper clarity during quiet seclusion.", "seclusion",
    ),
    "Eternal Lucid Awakening": _dao_eff(
        "hon_giac",
        "Whenever a debuff is applied to you, immediately cleanse 1 debuff (once per 1.5 s) and gain +20% crit chance and +35% crit damage; evade is reduced by 15%.",
        [
            {"id": "eff:Eternal Lucid Awakening:cln", "on": "status_applied",
             "limit": {"cooldown": 1.5},
             "do": [{"cleanse": {"n": 1}}]},
            {"id": "eff:Eternal Lucid Awakening:mod", "on": "always",
             "do": [{"mod": {"crit": 20, "crit_mult": 35, "evade": -15}}]},
        ],
    ),
    "Dream-Shattering Third Eye": _dao_eff(
        "hon_giac",
        "On critical hit, gain +15% soul damage scaling, cleanse 1 debuff, and restore 4% max linh lực (once per 1.5 s); block rating is reduced by 15.",
        [
            {"id": "eff:Dream-Shattering Third Eye:crit", "on": "crit",
             "limit": {"cooldown": 1.5},
             "do": [{"cleanse": {"n": 1}},
                    {"gain_qi": {"share": 0.04}}]},
            {"id": "eff:Dream-Shattering Third Eye:mod", "on": "always",
             "do": [{"mod": {"x_soul": 15, "block": -15}}]},
        ],
    ),
    "Bell of Ten Thousand Dawns": _dao_eff(
        "hon_giac",
        "On pulse every 3 s, cleanse 1 debuff, heal 4% max health, and deal +15% damage; your resist is reduced by 12%.",
        [
            {"id": "eff:Bell of Ten Thousand Dawns:pulse", "on": "pulse",
             "limit": {"cooldown": 3.0},
             "do": [{"cleanse": {"n": 1}},
                    {"heal": {"share": 0.04, "of": "hp"}}]},
            {"id": "eff:Bell of Ten Thousand Dawns:mod", "on": "always",
             "do": [{"mod": {"dmg_more": 15, "resist": -12}}]},
        ],
    ),

    # === 292. tuy_tam ===
    "Effortless Flow": _dao_eff(
        "tuy_tam",
        "Reduce art linh lực cost by 15% and gain +12% art cast speed.",
        [{"id": "eff:Effortless Flow", "on": "always",
          "do": [{"mod": {"cost_red": 0.15, "art_speed": 12}}]}],
    ),
    "Light Breath": _dao_eff(
        "tuy_tam", "Reduce art linh lực cost by 8%.",
        [{"id": "eff:Light Breath", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Spontaneous Brushstroke": _dao_eff(
        "tuy_tam", "+10% art cast speed.",
        [{"id": "eff:Spontaneous Brushstroke", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Attack-to-Guard Shift": _dao_eff(
        "tuy_tam",
        "Firing an art grants a 6% max health shield (once per 2 s); landing a basic hit grants +12% damage for 3 s.",
        [
            {"id": "eff:Attack-to-Guard Shift:art", "on": "art_fired",
             "limit": {"cooldown": 2.0},
             "do": [{"shield": {"share": 0.06, "of": "hp"}}]},
            {"id": "eff:Attack-to-Guard Shift:hit", "on": "hit_landed",
             "do": [{"counter": {"id": "tuy_tam_shift_dmg", "set": 1}}]},
            {"id": "eff:Attack-to-Guard Shift:mod", "on": "always",
             "if": [{"read": "own.counter.tuy_tam_shift_dmg", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
        counters=[{"id": "tuy_tam_shift_dmg", "cap": 1}],
    ),
    "Yielding Palm": _dao_eff(
        "tuy_tam", "+12 block rating.",
        [{"id": "eff:Yielding Palm", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Flowing Strike": _dao_eff(
        "tuy_tam", "+10% basic attack coefficient.",
        [{"id": "eff:Flowing Strike", "on": "always", "do": [{"mod": {"basic_coef": 10}}]}],
    ),
    "Unforced Meridian": _dao_eff(
        "tuy_tam",
        "When you fire an art, refund 15% of its linh lực cost and gain +12% basic attack speed for 3 s.",
        [
            {"id": "eff:Unforced Meridian:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"refund": {"share": 0.15}},
                    {"counter": {"id": "tuy_tam_meridian_spd", "set": 1}}]},
            {"id": "eff:Unforced Meridian:mod", "on": "always",
             "if": [{"read": "own.counter.tuy_tam_meridian_spd", "op": ">=", "value": 1}],
             "do": [{"mod": {"basic_speed": 12}}]},
        ],
        counters=[{"id": "tuy_tam_meridian_spd", "cap": 1}],
    ),
    "Spring Vein": _dao_eff(
        "tuy_tam", "+12% linh lực regeneration.",
        [{"id": "eff:Spring Vein", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Freehand Flick": _dao_eff(
        "tuy_tam", "+10% basic attack speed.",
        [{"id": "eff:Freehand Flick", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Water-Like Adaptation": _dao_eff(
        "tuy_tam",
        "When hit, gain +5% evade for 4 s (stacks up to 3); when you evade, gain +15% damage for 3 s.",
        [
            {"id": "eff:Water-Like Adaptation:hit", "on": "was_hit",
             "do": [{"counter": {"id": "tuy_tam_adapt_ev", "add": 1}}]},
            {"id": "eff:Water-Like Adaptation:ev", "on": "evaded",
             "do": [{"counter": {"id": "tuy_tam_adapt_dmg", "set": 1}}]},
            {"id": "eff:Water-Like Adaptation:mod1", "on": "always",
             "scale": {"read": "own.counter.tuy_tam_adapt_ev", "per": 1, "cap": 3},
             "do": [{"mod": {"evade": 5}}]},
            {"id": "eff:Water-Like Adaptation:mod2", "on": "always",
             "if": [{"read": "own.counter.tuy_tam_adapt_dmg", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
        counters=[{"id": "tuy_tam_adapt_ev", "cap": 3}, {"id": "tuy_tam_adapt_dmg", "cap": 1}],
    ),
    "Loose Robe": _dao_eff(
        "tuy_tam", "+6% evade.",
        [{"id": "eff:Loose Robe", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Serendipity": _world_eff(
        "tuy_tam", "Spot fortunate chances more easily in world events.", "events",
    ),
    "Spontaneous Volley": _dao_eff(
        "tuy_tam",
        "Every 3rd art you fire halves the linh lực cost of your next art and grants +15% opening haste.",
        [
            {"id": "eff:Spontaneous Volley:cnt", "on": "art_fired",
             "do": [{"counter": {"id": "tuy_tam_volley_cnt", "add": 1}}]},
            {"id": "eff:Spontaneous Volley:proc", "on": "art_fired",
             "if": [{"read": "own.counter.tuy_tam_volley_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tuy_tam_volley_cnt", "set": 0}},
                    {"mod": {"next_art_cost": 50, "opening_haste": 15}}]},
        ],
        counters=[{"id": "tuy_tam_volley_cnt", "cap": 3}],
    ),
    "Heart-Free Stride": _world_eff(
        "tuy_tam", "Travel lightly across paths without tiring.", "travel",
    ),
    "Quiet Ease": _dao_eff(
        "tuy_tam", "+10% health regeneration.",
        [{"id": "eff:Quiet Ease", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Formless Heart, Zero Cost": _dao_eff(
        "tuy_tam",
        "Reduce art linh lực cost by 28% and gain +20% art cast speed; your crit damage is reduced by 15%.",
        [{"id": "eff:Formless Heart, Zero Cost", "on": "always",
          "do": [{"mod": {"cost_red": 0.28, "art_speed": 20, "crit_mult": -15}}]}],
    ),
    "Yin-Yang Flowing Stance": _dao_eff(
        "tuy_tam",
        "Firing an art grants a 9% max health shield and +15 block rating for 3 s; landing a hit grants +15% damage and +12% basic speed; resist is reduced by 12%.",
        [
            {"id": "eff:Yin-Yang Flowing Stance:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"shield": {"share": 0.09, "of": "hp"}}]},
            {"id": "eff:Yin-Yang Flowing Stance:mod", "on": "always",
             "do": [{"mod": {"block": 15, "dmg_more": 15, "basic_speed": 12, "resist": -12}}]},
        ],
    ),
    "Endless Spontaneous Stream": _dao_eff(
        "tuy_tam",
        "Whenever you fire an art, unleash a free hit and restore 5% max linh lực (once per 1.5 s); max health is reduced by 12%.",
        [
            {"id": "eff:Endless Spontaneous Stream:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c_trig": 0.45}},
                    {"gain_qi": {"share": 0.05}}]},
            {"id": "eff:Endless Spontaneous Stream:mod", "on": "always",
             "do": [{"mod": {"dmg_more": 5}}]},
        ],
    ),

    # === 293. linh_mach ===
    "Deep Leyline Tap": _dao_eff(
        "linh_mach",
        "At fight start, restore 15% max linh lực and gain +18% linh lực regeneration.",
        [
            {"id": "eff:Deep Leyline Tap:start", "on": "fight_start",
             "do": [{"gain_qi": {"share": 0.15}}]},
            {"id": "eff:Deep Leyline Tap:mod", "on": "always",
             "do": [{"mod": {"regen": 18}}]},
        ],
    ),
    "Stone Conduit": _dao_eff(
        "linh_mach", "+12% linh lực regeneration.",
        [{"id": "eff:Stone Conduit", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Subterranean Pool": _dao_eff(
        "linh_mach", "+10% ward capacity.",
        [{"id": "eff:Subterranean Pool", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Living Vein Pulse": _dao_eff(
        "linh_mach",
        "On pulse every 3 s while above 50% linh lực, restore 3% max health and 4% max linh lực.",
        [{"id": "eff:Living Vein Pulse", "on": "pulse",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
          "limit": {"cooldown": 3.0},
          "do": [{"heal": {"share": 0.03, "of": "hp"}},
                 {"gain_qi": {"share": 0.04}}]}],
    ),
    "Jade Spring": _dao_eff(
        "linh_mach", "+12% health regeneration.",
        [{"id": "eff:Jade Spring", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Steady Vein Current": _dao_eff(
        "linh_mach", "+12% incoming health regeneration.",
        [{"id": "eff:Steady Vein Current", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Leyline Convergence": _dao_eff(
        "linh_mach",
        "Whenever your linh lực overflows, convert the excess into a 6% max health shield and +12% damage for 4 s (once per 2 s).",
        [
            {"id": "eff:Leyline Convergence:ov", "on": "overflow",
             "limit": {"cooldown": 2.0},
             "do": [{"shield": {"share": 0.06, "of": "hp"}},
                    {"counter": {"id": "linh_mach_ov_dmg", "set": 1}}]},
            {"id": "eff:Leyline Convergence:mod", "on": "always",
             "if": [{"read": "own.counter.linh_mach_ov_dmg", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
        counters=[{"id": "linh_mach_ov_dmg", "cap": 1}],
    ),
    "Earth-Rooted": _dao_eff(
        "linh_mach", "+10% resist.",
        [{"id": "eff:Earth-Rooted", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Spirit Soil": _world_eff(
        "linh_mach", "Nurtures herb beds along earthly veins (+12% herb growth).", "herb_field",
    ),
    "Abyssal Qi Reservoir": _dao_eff(
        "linh_mach",
        "On pulse every 4 s, grow your ward by 3% max health and retain shields longer.",
        [
            {"id": "eff:Abyssal Qi Reservoir:pulse", "on": "pulse",
             "limit": {"cooldown": 4.0},
             "do": [{"ward_grow": {"share": 0.03, "of": "hp"}}]},
            {"id": "eff:Abyssal Qi Reservoir:mod", "on": "always",
             "do": [{"mod": {"shield_hold": 15}}]},
        ],
    ),
    "Bedrock Wall": _dao_eff(
        "linh_mach", "Reduce incoming damage by 6%.",
        [{"id": "eff:Bedrock Wall", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Rich Vein": _world_eff(
        "linh_mach", "Steady ambient qi speeds quiet cultivation.", "cultivation",
    ),
    "Leyline Surge": _dao_eff(
        "linh_mach",
        "While above 70% linh lực, your attacks deal +20% damage and gain +12% pierce.",
        [{"id": "eff:Leyline Surge", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.7}],
          "do": [{"mod": {"dmg_more": 20, "pierce": 12}}]}],
    ),
    "Clear Channel": _dao_eff(
        "linh_mach", "Reduce art linh lực cost by 8%.",
        [{"id": "eff:Clear Channel", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Vein Resonance": _dao_eff(
        "linh_mach", "+12% healing power.",
        [{"id": "eff:Vein Resonance", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Heart of the Ten-Thousand-Li Vein": _dao_eff(
        "linh_mach",
        "Gain +30% linh lực regeneration, +5% linh lực on hit, and +3% ward growth on pulse every 4 s; evade is reduced by 15%.",
        [
            {"id": "eff:Heart of the Ten-Thousand-Li Vein:mod", "on": "always",
             "do": [{"mod": {"regen": 30, "gain_on_hit": 5, "evade": -15}}]},
            {"id": "eff:Heart of the Ten-Thousand-Li Vein:pulse", "on": "pulse",
             "limit": {"cooldown": 4.0},
             "do": [{"ward_grow": {"share": 0.03, "of": "hp"}}]},
        ],
    ),
    "Overflowing Spirit-Vein Tide": _dao_eff(
        "linh_mach",
        "On linh lực overflow, unleash a free hit, heal 5% max health, and gain an 8% max health shield (once per 2 s); crit chance is reduced by 12%.",
        [
            {"id": "eff:Overflowing Spirit-Vein Tide:ov", "on": "overflow",
             "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.45}},
                    {"heal": {"share": 0.05, "of": "hp"}},
                    {"shield": {"share": 0.08, "of": "hp"}}]},
            {"id": "eff:Overflowing Spirit-Vein Tide:mod", "on": "always",
             "do": [{"mod": {"crit": -12}}]},
        ],
    ),
    "Immortal Earth-Vein Body": _dao_eff(
        "linh_mach",
        "Gain +20% health regeneration, +20% linh lực regeneration, and 12% damage dampening while above 60% linh lực; basic attack speed is reduced by 15%.",
        [
            {"id": "eff:Immortal Earth-Vein Body:mod1", "on": "always",
             "do": [{"mod": {"hregen": 20, "regen": 20, "basic_speed": -15}}]},
            {"id": "eff:Immortal Earth-Vein Body:mod2", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}],
             "do": [{"mod": {"dampen_taken": 12}}]},
        ],
    ),

    # === 294. van_kiep ===
    "Tribulation Body-Forge": _dao_eff(
        "van_kiep",
        "Each time you are hit, gain 1 Tempered stack (cap 10); each stack grants +2% resist and +2% damage.",
        [
            {"id": "eff:Tribulation Body-Forge:hit", "on": "was_hit",
             "do": [{"counter": {"id": "van_kiep_forge_cnt", "add": 1}}]},
            {"id": "eff:Tribulation Body-Forge:mod", "on": "always",
             "scale": {"read": "own.counter.van_kiep_forge_cnt", "per": 1, "cap": 10},
             "do": [{"mod": {"resist": 2, "dmg_more": 2}}]},
        ],
        counters=[{"id": "van_kiep_forge_cnt", "cap": 10}],
    ),
    "Thunder-Scarred": _dao_eff(
        "van_kiep", "+10% resist.",
        [{"id": "eff:Thunder-Scarred", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Iron Marrow": _dao_eff(
        "van_kiep", "Reduce incoming damage by 6%.",
        [{"id": "eff:Iron Marrow", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Self-Lightning Strike": _dao_eff(
        "van_kiep",
        "When you fire an art, take a 3% max health self-hit to gain +25% damage on that art and inflict 1 Eroded stack.",
        [
            {"id": "eff:Self-Lightning Strike:art", "on": "art_fired",
             "limit": {"cooldown": 1.5},
             "do": [{"self_hit": {"share": 0.03, "of": "hp"}},
                    {"status": {"id": "eroded", "stacks": 1, "dur": 4.0}}]},
            {"id": "eff:Self-Lightning Strike:mod", "on": "always",
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
    ),
    "Spark-Born": _dao_eff(
        "van_kiep", "+20% crit damage.",
        [{"id": "eff:Spark-Born", "on": "always", "do": [{"mod": {"crit_mult": 20}}]}],
    ),
    "Pain-Tempered": _dao_eff(
        "van_kiep",
        "Restore 3% max linh lực whenever you are hit (once per 1.5 s).",
        [{"id": "eff:Pain-Tempered", "on": "was_hit",
          "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share": 0.03}}]}],
    ),
    "Survive the Ninth Bolt": _dao_eff(
        "van_kiep",
        "Once per fight, refuse defeat, heal 22% max health, and gain a 15% max health shield.",
        [{"id": "eff:Survive the Ninth Bolt", "on": "down",
          "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"hp_share": 0.22}},
                 {"shield": {"share": 0.15, "of": "hp"}}]}],
    ),
    "Unbroken Bone": _dao_eff(
        "van_kiep", "+12% status resistance.",
        [{"id": "eff:Unbroken Bone", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Defy the Clock": _dao_eff(
        "van_kiep", "+14% timer resistance.",
        [{"id": "eff:Defy the Clock", "on": "always", "do": [{"mod": {"timer_resist": 14}}]}],
    ),
    "Gathering Storm-Cloud": _dao_eff(
        "van_kiep",
        "Every 3rd time you are hit, unleash a thunder counter strike and gain an 8% max health shield.",
        [
            {"id": "eff:Gathering Storm-Cloud:cnt", "on": "was_hit",
             "do": [{"counter": {"id": "van_kiep_cloud_cnt", "add": 1}}]},
            {"id": "eff:Gathering Storm-Cloud:proc", "on": "was_hit",
             "if": [{"read": "own.counter.van_kiep_cloud_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "van_kiep_cloud_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45}},
                    {"shield": {"share": 0.08, "of": "hp"}}]},
        ],
        counters=[{"id": "van_kiep_cloud_cnt", "cap": 3}],
    ),
    "Heavy Cloud": _dao_eff(
        "van_kiep", "+12 block rating.",
        [{"id": "eff:Heavy Cloud", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Grounding Rod": _world_eff(
        "van_kiep", "Weather heavenly tribulations with steadier resilience.", "tribulation",
    ),
    "Tribulation Thunder-Seal": _dao_eff(
        "van_kiep",
        "While below 50% health, gain +22% damage, +15% art cast speed, and 8% life leech.",
        [{"id": "eff:Tribulation Thunder-Seal", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"dmg_more": 22, "art_speed": 15, "leech_hp": 8}}]}],
    ),
    "Lightning Scar": _dao_eff(
        "van_kiep", "+10% armor penetration.",
        [{"id": "eff:Lightning Scar", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Dao-Tribulation": _world_eff(
        "van_kiep", "Draw sharper Dao insight when breaking through realms.", "breakthrough",
    ),
    "Ten-Thousand-Tribulation Vajra": _dao_eff(
        "van_kiep",
        "Each hit taken grants +2% resist and +1% dampening (up to 15 stacks), and at 10+ stacks you become Unmoved; evade is reduced by 15%.",
        [
            {"id": "eff:Ten-Thousand-Tribulation Vajra:hit", "on": "was_hit",
             "do": [{"counter": {"id": "van_kiep_vajra_cnt", "add": 1}}]},
            {"id": "eff:Ten-Thousand-Tribulation Vajra:scale", "on": "always",
             "scale": {"read": "own.counter.van_kiep_vajra_cnt", "per": 1, "cap": 15},
             "do": [{"mod": {"resist": 2, "dampen_taken": 1}}]},
            {"id": "eff:Ten-Thousand-Tribulation Vajra:unm", "on": "always",
             "if": [{"read": "own.counter.van_kiep_vajra_cnt", "op": ">=", "value": 10}],
             "do": [{"mod": {"unmoved": 1}}]},
            {"id": "eff:Ten-Thousand-Tribulation Vajra:mod", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
        counters=[{"id": "van_kiep_vajra_cnt", "cap": 15}],
    ),
    "Heaven-Devouring Self-Bolt": _dao_eff(
        "van_kiep",
        "On hit landed, take a 2% max health self-hit (once per 1 s) to gain +28% damage and +20% ward bypass; healing taken is reduced by 20%.",
        [
            {"id": "eff:Heaven-Devouring Self-Bolt:hit", "on": "hit_landed",
             "limit": {"cooldown": 1.0},
             "do": [{"self_hit": {"share": 0.02, "of": "hp"}}]},
            {"id": "eff:Heaven-Devouring Self-Bolt:mod", "on": "always",
             "do": [{"mod": {"dmg_more": 28, "bypass": 20, "heal_taken": -20}}]},
        ],
    ),
    "Undying Nine-Heaven Tribulation": _dao_eff(
        "van_kiep",
        "Once per fight, refuse defeat, cleanse 3 debuffs, heal 25% max health, and gain a 30% max health shield; art linh lực cost increases by 15%.",
        [
            {"id": "eff:Undying Nine-Heaven Tribulation:down", "on": "down",
             "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.25}},
                    {"cleanse": {"n": 3}},
                    {"shield": {"share": 0.30, "of": "hp"}}]},
            {"id": "eff:Undying Nine-Heaven Tribulation:mod", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),
}


# ------------------------------------------------------------------
# L10n Dictionaries (VI & EN)
# ------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "kinh_guong": {
        "name": "Kính Đạo",
        "title": "Linh Kính Phản Chiếu",
        "gloss": "Đạo của Linh Kính",
        "summary": "Tích tầng phản đòn đầu tiên, dội ngược bạo kích và nguyền chú về kẻ thi triển cùng ảo ảnh gương soi.",
    },
    "ngoc_ty": {
        "name": "Ấn Tỷ Đạo",
        "title": "Ngọc Tỷ Trấn Sơn",
        "gloss": "Đạo của Ngọc Tỷ",
        "summary": "Sức nặng pháp bảo ấn tỷ đè nặng, áp đặt Trấn Áp và neo đất bất di bất dịch.",
    },
    "xich_chain": {
        "name": "Tỏa Liêm Đạo",
        "title": "Huyền Xích Tỏa Hồn",
        "gloss": "Đạo của Huyền Xích",
        "summary": "Xiềng xích linh khí khóa chặt kẻ thoắt ẩn thoắt hiện bằng trói buộc, móc câu và cầm chân.",
    },
    "phuong_vi": {
        "name": "Phương Vị Đạo",
        "title": "Bát Phương Di Hình",
        "gloss": "Đạo của Phương Vị",
        "summary": "Xoay chuyển góc né tránh, định chuẩn phương hướng và thuấn bộ phản kích.",
    },
    "hon_giac": {
        "name": "Mộng Tỉnh Đạo",
        "title": "Thanh Tỉnh Phá Mộng",
        "gloss": "Đạo của Mộng Tỉnh",
        "summary": "Phá tan mê ngủ, mê hoặc và kinh hãi để hóa thành bạo kích thanh tỉnh sắc bén.",
    },
    "tuy_tam": {
        "name": "Tùy Tâm Đạo",
        "title": "Vô Niệm Tùy Tâm",
        "gloss": "Đạo của Tùy Tâm",
        "summary": "Bản năng không do dự giúp giảm tiêu hao linh lực pháp quyết và chuyển thế công thủ mượt mà.",
    },
    "linh_mach": {
        "name": "Linh Mạch Đạo",
        "title": "Địa Mạch Trường Lưu",
        "gloss": "Đạo của Địa Mạch",
        "summary": "Khơi thông linh mạch ngầm dưới lòng đất, trữ bể linh lực dồi dào và hồi phục bền bỉ.",
    },
    "van_kiep": {
        "name": "Vạn Kiếp Đạo",
        "title": "Vạn Kiếp Bất Diệt",
        "gloss": "Đạo của Vạn Kiếp",
        "summary": "Tôi luyện thân xác trong thiên lôi và tự kiếp để vươn lên bất khuất trước sinh tử.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    w["id"]: {
        "name": w["name"],
        "title": w["title"],
        "gloss": w["gloss"],
        "summary": w["summary"],
    }
    for w in WAYS
}

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # 287. kinh_guong
    "First-Light Mirror": {"name": "Sơ Quang Phản Kính", "summary": "Nhận thêm 1 tầng phản đòn đầu tiên và tăng 12% kháng tính khi đang có hộ thuẫn."},
    "Polished Surface": {"name": "Đánh Bóng Mặt Kính", "summary": "Tăng 10% kháng tính."},
    "Silvered Backing": {"name": "Lưng Kính Bạc", "summary": "Tăng 12 điểm đỡ đòn."},
    "Crit-Echo Glass": {"name": "Phản Bạo Linh Kính", "summary": "Khi chịu đòn bạo kích, phản lại 28% sát thương linh hồn và hồi 6% linh lực tối đa (mỗi 2 giây)."},
    "Shatter Glint": {"name": "Mảnh Gương Chói", "summary": "Khi chịu đòn bạo kích, gây 1 tầng Mù Lòa trong 3 giây (mỗi 2 giây)."},
    "Hardened Bevel": {"name": "Viền Kính Cứng", "summary": "Đầu trận nhận hộ thuẫn bằng 10% sinh lực tối đa."},
    "Curse-Turning Mirror": {"name": "Chuyển Chú Bảo Kính", "summary": "Phản lại 25% nguyền chú và đòn đánh thần hồn về kẻ thi triển."},
    "Clear Glass": {"name": "Gương Trong", "summary": "Tăng 12% kháng bất lợi."},
    "Calm Mirror": {"name": "Tâm Tĩnh Kính", "summary": "Tăng 10% kháng thần hồn."},
    "Mirror Mirage": {"name": "Kính Hoa Thủy Nguyệt", "summary": "Đầu trận tạo 1 thế thân gương đỡ thay một đòn tấn công."},
    "Refracted Stride": {"name": "Bước Chiết Quang", "summary": "Tăng 6% né tránh."},
    "Mirror Parley": {"name": "Ánh Kính Đàm Đạo", "summary": "Nhìn thấu ý định đối phương khi giao tiếp (+8% hảo cảm)."},
    "Unclouded Heart-Mirror": {"name": "Tâm Kính Vô Trần", "summary": "Mỗi khi đỡ đòn thành công, hồi 2,5% sinh lực tối đa và nhận hộ thuẫn 4% sinh lực tối đa (mỗi 2 giây)."},
    "Still-Water Mirror": {"name": "Mặt Nước Lặng", "summary": "Tăng 12% kháng thời hạn."},
    "True Image": {"name": "Soi Chân Tướng", "summary": "Tăng 10% độ chính xác."},
    "Ten-Thousand-Facet Mirror": {"name": "Vạn Diện Linh Kính", "summary": "Nhận thêm 2 tầng phản đòn đầu tiên và 30% phản sát thương; giảm 12% né tránh."},
    "Twin-Mirror Shatter Rebound": {"name": "Song Kính Phản Sát", "summary": "Khi chịu bạo kích, phản 45% sát thương linh hồn và gây 2 tầng Mù Lòa (mỗi 1,5 giây); giảm 15% hồi phục nhận vào."},
    "Pure Heart Curse-Mirror": {"name": "Tịnh Tâm Hoàn Chú Kính", "summary": "Tăng 35% phản nguyền chú và phản thần hồn, thanh tẩy 1 bất lợi mỗi 4 giây; giảm 10% sát thương gây ra."},

    # 288. ngoc_ty
    "Imperial Seal Imprint": {"name": "Ngọc Tỷ Lạc Ấn", "summary": "Mỗi 2 pháp quyết thi triển tạo ấn ký Ngọc Tỷ lên chiến trường và gây 2 tầng Trấn Áp trong 4 giây."},
    "Precious Sealstone": {"name": "Đá Tỷ Quý", "summary": "Tăng 6% sát thương gây ra."},
    "Vermilion Ink": {"name": "Mực Chu Sa", "summary": "Gây thêm 12% sát thương lên mục tiêu đang bị Trấn Áp."},
    "Mountain-Crushing Seal": {"name": "Thái Sơn Áp Đỉnh Ấn", "summary": "Pháp quyết gây 2 tầng Trĩu Nặng trong 4 giây và gây thêm 18% sát thương lên mục tiêu bị Trấn Áp."},
    "Heavy Stamp": {"name": "Đóng Dấu Nặng", "summary": "Tăng 12% hệ số đòn đánh thường."},
    "Sinking Jade": {"name": "Ngọc Trầm", "summary": "Đòn đánh gây 1 tầng Trấn Áp trong 3 giây (mỗi 2 giây)."},
    "Unmovable Seal Anchor": {"name": "Trấn Địa Thần Tỷ", "summary": "Không thể bị đẩy lùi, đầu trận neo đất và nhận hộ thuẫn 14% sinh lực tối đa."},
    "Jade-Seal Stance": {"name": "Thế Đứng Vững", "summary": "Tăng 15 điểm đỡ đòn."},
    "Jade Bastion": {"name": "Thành Ngọc", "summary": "Tăng 10% kháng tính."},
    "Sovereign Seal Ward": {"name": "Hoàng Tỷ Hộ Thân", "summary": "Mỗi khi thi triển pháp quyết, nhận hộ thuẫn 7% sinh lực tối đa (mỗi 1,5 giây)."},
    "Seal-Carver Hand": {"name": "Tay Khắc Tỷ", "summary": "Tăng xác suất luyện ra pháp bảo phẩm cấp cao."},
    "Imperial Guard": {"name": "Cận Vệ Ấn", "summary": "Giảm 6% sát thương nhận vào."},
    "Decree of Suppression": {"name": "Uy Lệnh Trấn Áp", "summary": "Với mục tiêu bị Trấn Áp, đòn đánh gây 1 tầng Đình Trệ trong 3 giây (mỗi 2 giây) và tăng 14% xuyên giáp."},
    "Iron Edict": {"name": "Chiếu Chỉ Sắt", "summary": "Tăng 10% xuyên giáp."},
    "Lingering Authority": {"name": "Dư Uy", "summary": "Tăng 15% thời lượng bất lợi gây ra."},
    "Jade Seal of Nine Provinces": {"name": "Cửu Châu Ngọc Tỷ", "summary": "Mỗi pháp quyết neo đất và gây 2 tầng Trấn Áp cùng 2 tầng Trĩu Nặng trong 4 giây; giảm 15% né tránh."},
    "Sky-Crushing Imperial Stamp": {"name": "Phá Thiên Trọng Ấn", "summary": "Đòn đánh lên mục tiêu bị Trấn Áp bỏ qua đỡ đòn và gây thêm 25% sát thương; giảm 12% tốc độ đánh thường."},
    "Eternal Earth-Anchor Seal": {"name": "Vạn Thế Trấn Địa Tỷ", "summary": "Nhận trạng thái Bất Động, mức sàn hộ thuẫn 15% sinh lực tối đa và giảm 10% sát thương nhận vào; không thể né tránh."},

    # 289. xich_chain
    "Iron-Link Snare": {"name": "Thiết Hoàn Khóa Tung", "summary": "Đòn đánh gây 1 tầng Trói Chân trong 3 giây; nếu mục tiêu đã bị Trói Chân thì gây thêm 1 tầng Trói Buộc (mỗi 2 giây)."},
    "True Throw": {"name": "Ném Chuẩn Xích", "summary": "Tăng 14% độ chính xác."},
    "Heavy Links": {"name": "Mắt Xích Dày", "summary": "Tăng 15% thời lượng bất lợi gây ra."},
    "Barbed Chain-Hook": {"name": "Độc Câu Tỏa Liêm", "summary": "Đòn đánh gây 1 tầng Móc Câu trong 4 giây (mỗi 1,5 giây); bạo kích lên mục tiêu bị Móc Câu gây 2 tầng Xuất Huyết."},
    "Jagged Barb": {"name": "Lưỡi Ngạnh", "summary": "Tăng 10% xuyên thủng."},
    "Slack Yank": {"name": "Thu Dây Nhanh", "summary": "Khi đòn đánh bị né tránh, gây 1 tầng Móc Câu và tăng 15% độ chính xác trong 3 giây."},
    "No-Escape Shackle": {"name": "Vô Độn Tỏa Tung", "summary": "Khóa chặt đường rút lui của địch và tăng 20% độ chính xác lên mục tiêu đang bị Trói Chân."},
    "Tighten Loop": {"name": "Siết Vòng", "summary": "Tăng hiệu quả truy tung và săn bắt linh thú."},
    "Swift Reel": {"name": "Thu Xích Tốc", "summary": "Tăng 10% tốc độ đánh thường."},
    "Chain-Whip Parry": {"name": "Bàn Xích Phản Chế", "summary": "Khi đỡ đòn thành công, gây 1 tầng Trói Chân và phản lại 18% sát thương vật lý (mỗi 1,5 giây)."},
    "Coiled Parry": {"name": "Vòng Đỡ", "summary": "Tăng 12 điểm đỡ đòn."},
    "Tempered Link": {"name": "Sắt Rèn", "summary": "Tăng 10% kháng tính."},
    "Soul-Fetter Chain": {"name": "Tỏa Hồn Huyền Xích", "summary": "Khi mục tiêu đang bị Trói Buộc, gây 1 tầng Khó Thở mỗi 3 giây và tăng 15% xuyên giáp."},
    "Lingering Shackle": {"name": "Xiềng Lâu Tan", "summary": "Tăng 15% thời lượng tầng cộng dồn."},
    "Cold Link": {"name": "Xích Lạnh", "summary": "Tăng 10% xuyên giáp."},
    "Nine-Ring Heaven-Locking Chain": {"name": "Cửu Hoàn Tỏa Thiên Xích", "summary": "Đòn đánh xoay vòng gây Trói Buộc, Trói Chân, Móc Câu và tăng 22% sát thương lên mục tiêu bị Trói Buộc; giảm 15% tốc độ thi triển."},
    "Blood-Iron Hooked Flail": {"name": "Huyết Thiết Câu Liêm", "summary": "Đòn đánh lên mục tiêu bị Móc Câu gây 2 tầng Xuất Huyết; giảm 12% kháng tính."},
    "Unbreakable Spirit Shackles": {"name": "Bất Phá Huyền Tỏa", "summary": "Khóa đường chạy trốn của địch, tăng 25% thời lượng bất lợi và 25% độ chính xác; giảm 15% né tránh."},

    # 290. phuong_vi
    "Eight-Bearing Shift": {"name": "Bát Phương Chuyển Ảnh", "summary": "Khi né tránh, tăng 15% độ chính xác và 12% bạo kích trong 4 giây (tối đa 2 tầng)."},
    "True North": {"name": "Định Bắc", "summary": "Tăng 12% độ chính xác."},
    "Side-Step Bearing": {"name": "Nghiêng Góc", "summary": "Tăng 6% né tránh."},
    "Spatial Blink Counter": {"name": "Súc Địa Phản Kích", "summary": "Khi né tránh, lập tức phản kích và hồi 4% linh lực tối đa (mỗi 1,5 giây)."},
    "Shortened Step": {"name": "Rút Ngắn Khoảng", "summary": "Tăng 10% tốc độ thi triển."},
    "Slip the Horizon": {"name": "Lách Chân Trời", "summary": "Di chuyển nhanh hơn khi du hành qua các vùng đất."},
    "Vector-Locked Strike": {"name": "Tất Trúng Phương Vị", "summary": "Nếu đòn đánh bị né tránh, đòn kế tiếp tăng 25% độ chính xác và chắc chắn bạo kích."},
    "Sharp Angle": {"name": "Góc Xéo", "summary": "Tăng 10% xuyên thủng."},
    "Sightline": {"name": "Điểm Ngắm", "summary": "Tăng 8% bạo kích."},
    "Mirage Bearing": {"name": "Huyễn Vị Phân Thân", "summary": "Đầu trận lưu lại 1 thế thân không gian và tăng 15% né tránh sát thương theo nhịp."},
    "Wind-Bearing": {"name": "Gió Đổi Chiều", "summary": "Tăng 10% tốc độ đánh thường."},
    "Elusive Axis": {"name": "Trục Lệch", "summary": "Tăng 12% kháng thời hạn."},
    "Zero-Point Alignment": {"name": "Quy Không Định Vị", "summary": "Mỗi đòn trúng thứ 3 gây thêm 20% sát thương và bỏ qua 15% hộ thuẫn."},
    "Compass Eye": {"name": "Tâm Bàn Định", "summary": "Tăng 15% sát thương bạo kích."},
    "Star-Chart Path": {"name": "Tinh Đồ Lộ", "summary": "Phát hiện lộ trình an toàn hơn khi thám hiểm bản đồ."},
    "Nine-Palace Spatial Reversal": {"name": "Cửu Cung Đảo Ảnh", "summary": "Khi né tránh, tung 1 đòn miễn phí, nhận hộ thuẫn 5% sinh lực và hồi 5% linh lực (mỗi 1,5 giây); giảm 12% kháng tính."},
    "Void-Bearing Blink": {"name": "Hư Không Thuấn Bộ", "summary": "Tăng 18% né tránh, 20% né tránh sát thương theo nhịp và thoát thân chắc chắn; không thể đỡ đòn."},
    "Absolute Vector Convergence": {"name": "Vạn Hướng Quy Nhất", "summary": "Tăng 30% độ chính xác, 20% bỏ qua hộ thuẫn và đòn thứ 4 chắc chắn bạo kích; giảm 15% hồi phục nhận vào."},

    # 291. hon_giac
    "Shatter the Dream": {"name": "Phá Mộng Thanh Thần", "summary": "Khi bị áp dụng bất lợi, thanh tẩy 1 bất lợi và tăng 15% bạo kích trong 4 giây (mỗi 3 giây)."},
    "Clear Brow": {"name": "Mi Tâm Tịnh", "summary": "Tăng 12% kháng thần hồn."},
    "Unclouded Mind": {"name": "Tâm Vô Ảnh", "summary": "Tăng 12% kháng bất lợi."},
    "Razor Clarity Crit": {"name": "Minh Tích Đoạn Mộng", "summary": "Mỗi khi thanh tẩy bất lợi, đòn kế tiếp chắc chắn bạo kích và tăng 30% sát thương bạo kích."},
    "Sharp Awakening": {"name": "Mũi Tỉnh", "summary": "Tăng 8% bạo kích."},
    "Lucid Edge": {"name": "Lưỡi Sáng", "summary": "Tăng 20% sát thương bạo kích."},
    "Awakened Will": {"name": "Giác Tâm Trấn Ma", "summary": "Mỗi 4 giây tự thanh tẩy 1 bất lợi và hồi 5% linh lực tối đa."},
    "Heart-Bell": {"name": "Chuông Tâm", "summary": "Chống lại tiếng thì thầm của tâm ma khi tu luyện và khảo nghiệm."},
    "Steady Gaze": {"name": "Ánh Mắt Vững", "summary": "Tăng 12% độ chính xác."},
    "Lucid Soul-Strike": {"name": "Thanh Tỉnh Trảm Hồn", "summary": "Bạo kích tăng 12% sát thương thần hồn và gây 1 tầng Hồn Lơi trong 4 giây (mỗi 2 giây)."},
    "Dream-Sever": {"name": "Cắt Mộng", "summary": "Tăng 10% sát thương thần hồn."},
    "Soul Anchor": {"name": "Neo Thần", "summary": "Tăng 12% kháng thời hạn."},
    "Dawn-Break Flash": {"name": "Thần Hi Phá Hiểu", "summary": "Trong 4 giây đầu trận, tăng 20% tốc độ khai cuộc và 15% bạo kích."},
    "Waking-Soul Dew": {"name": "Sương Sớm", "summary": "Bạo kích hồi 2% linh lực tối đa (mỗi 1 giây)."},
    "Bright Mind": {"name": "Tâm Sáng", "summary": "Ngộ ra huyền cơ sâu sắc hơn khi bế quan tĩnh tọa."},
    "Eternal Lucid Awakening": {"name": "Vạn Cổ Trường Tỉnh", "summary": "Khi bị áp dụng bất lợi, lập tức thanh tẩy 1 bất lợi (mỗi 1,5 giây), tăng 20% bạo kích và 35% sát thương bạo kích; giảm 15% né tránh."},
    "Dream-Shattering Third Eye": {"name": "Phá Mộng Thần Nhãn", "summary": "Khi bạo kích, tăng 15% sát thương thần hồn, thanh tẩy 1 bất lợi và hồi 4% linh lực (mỗi 1,5 giây); giảm 15 điểm đỡ đòn."},
    "Bell of Ten Thousand Dawns": {"name": "Vạn Hiểu Thần Chung", "summary": "Mỗi 3 giây thanh tẩy 1 bất lợi, hồi 4% sinh lực tối đa và tăng 15% sát thương; giảm 12% kháng tính."},

    # 292. tuy_tam
    "Effortless Flow": {"name": "Vô Niệm Hành Vân", "summary": "Giảm 15% tiêu hao linh lực pháp quyết và tăng 12% tốc độ thi triển."},
    "Light Breath": {"name": "Hơi Nhẹ", "summary": "Giảm 8% tiêu hao linh lực pháp quyết."},
    "Spontaneous Brushstroke": {"name": "Nét Bút Nhanh", "summary": "Tăng 10% tốc độ thi triển."},
    "Attack-to-Guard Shift": {"name": "Công Thủ Chuyển Hoàn", "summary": "Thi triển pháp quyết tạo hộ thuẫn 6% sinh lực tối đa (mỗi 2 giây); đòn đánh thường giúp tăng 12% sát thương."},
    "Yielding Palm": {"name": "Chưởng Mềm", "summary": "Tăng 12 điểm đỡ đòn."},
    "Flowing Strike": {"name": "Đòn Thuận", "summary": "Tăng 10% hệ số đòn đánh thường."},
    "Unforced Meridian": {"name": "Thuận Mạch Lưu Chuyển", "summary": "Khi thi triển pháp quyết, hoàn trả 15% linh lực tiêu hao và tăng 12% tốc độ đánh thường."},
    "Spring Vein": {"name": "Suối Nguồn", "summary": "Tăng 12% hồi phục linh lực."},
    "Freehand Flick": {"name": "Khéo Tay", "summary": "Tăng 10% tốc độ đánh thường."},
    "Water-Like Adaptation": {"name": "Tùy Cơ Ứng Biến", "summary": "Khi bị đánh trúng tăng 5% né tránh (tối đa 3 tầng); khi né tránh tăng 15% sát thương."},
    "Loose Robe": {"name": "Tay Áo Nhẹ", "summary": "Tăng 6% né tránh."},
    "Serendipity": {"name": "Duyên Tới", "summary": "Dễ dàng nắm bắt cơ duyên hiếm gặp khi hành tẩu."},
    "Spontaneous Volley": {"name": "Tự Tại Liên Phát", "summary": "Mỗi pháp quyết thứ 3 giảm 50% tiêu hao pháp quyết kế tiếp và tăng 15% tốc độ khai cuộc."},
    "Heart-Free Stride": {"name": "Tiêu Dao Bộ", "summary": "Bước đi nhẹ nhàng không mệt mỏi trên đường dài."},
    "Quiet Ease": {"name": "An Nhiên", "summary": "Tăng 10% hồi phục sinh lực."},
    "Formless Heart, Zero Cost": {"name": "Vô Tâm Vô Phí", "summary": "Giảm 28% tiêu hao linh lực pháp quyết và tăng 20% tốc độ thi triển; giảm 15% sát thương bạo kích."},
    "Yin-Yang Flowing Stance": {"name": "Âm Dương Tùy Chuyển", "summary": "Thi triển pháp quyết tạo hộ thuẫn 9% sinh lực, tăng 15 đỡ đòn, 15% sát thương và 12% tốc độ đánh thường; giảm 12% kháng tính."},
    "Endless Spontaneous Stream": {"name": "Lưu Thủy Bất Tức", "summary": "Khi thi triển pháp quyết, tung thêm 1 đòn miễn phí và hồi 5% linh lực tối đa (mỗi 1,5 giây)."},

    # 293. linh_mach
    "Deep Leyline Tap": {"name": "Thâm Địa Khai Mạch", "summary": "Đầu trận hồi 15% linh lực tối đa và tăng 18% hồi phục linh lực."},
    "Stone Conduit": {"name": "Đá Dẫn Khí", "summary": "Tăng 12% hồi phục linh lực."},
    "Subterranean Pool": {"name": "Đầm Ngầm", "summary": "Tăng 10% dung lượng hộ tráo."},
    "Living Vein Pulse": {"name": "Sinh Mạch Tuần Hoàn", "summary": "Mỗi 3 giây khi linh lực trên 50%, hồi 3% sinh lực tối đa và 4% linh lực tối đa."},
    "Jade Spring": {"name": "Ngọc Tuyền", "summary": "Tăng 12% hồi phục sinh lực."},
    "Steady Vein Current": {"name": "Mạch Chảy Đều", "summary": "Tăng 12% hiệu quả hồi phục sinh lực nhận vào."},
    "Leyline Convergence": {"name": "Linh Mạch Hội Tụ", "summary": "Khi linh lực tràn đầy, chuyển hóa thành hộ thuẫn 6% sinh lực tối đa và tăng 12% sát thương (mỗi 2 giây)."},
    "Earth-Rooted": {"name": "Cắm Rễ Sâu", "summary": "Tăng 10% kháng tính."},
    "Spirit Soil": {"name": "Thổ Nhưỡng", "summary": "Nuôi dưỡng vườn dược liệu dọc theo địa mạch (+12% tốc độ sinh trưởng linh thảo)."},
    "Abyssal Qi Reservoir": {"name": "Uyên Hải Trầm Tích", "summary": "Mỗi 4 giây nuôi dưỡng hộ tráo thêm 3% sinh lực tối đa và giữ hộ thuẫn bền hơn 15%."},
    "Bedrock Wall": {"name": "Tầng Đá Gốc", "summary": "Giảm 6% sát thương nhận vào."},
    "Rich Vein": {"name": "Long Mạch Tốt", "summary": "Linh khí địa mạch dồi dào giúp tu luyện ổn định."},
    "Leyline Surge": {"name": "Địa Mạch Dũng Tuyền", "summary": "Khi linh lực trên 70%, tăng 20% sát thương gây ra và 12% xuyên thủng."},
    "Clear Channel": {"name": "Thông Mạch", "summary": "Giảm 8% tiêu hao linh lực pháp quyết."},
    "Vein Resonance": {"name": "Hòa Mạch", "summary": "Tăng 12% hiệu quả trị thương."},
    "Heart of the Ten-Thousand-Li Vein": {"name": "Vạn Lý Địa Mạch Tâm", "summary": "Tăng 30% hồi phục linh lực, hồi 5% linh lực mỗi đòn đánh và nuôi dưỡng hộ tráo 3% mỗi 4 giây; giảm 15% né tránh."},
    "Overflowing Spirit-Vein Tide": {"name": "Linh Triều Bất Tận", "summary": "Khi linh lực tràn đầy, tung 1 đòn miễn phí, hồi 5% sinh lực và nhận hộ thuẫn 8% sinh lực (mỗi 2 giây); giảm 12% bạo kích."},
    "Immortal Earth-Vein Body": {"name": "Bất Tử Địa Mạch Thân", "summary": "Tăng 20% hồi phục sinh lực và linh lực, giảm 12% sát thương nhận vào khi trên 60% linh lực; giảm 15% tốc độ đánh thường."},

    # 294. van_kiep
    "Tribulation Body-Forge": {"name": "Thiên Lôi Tôi Thể", "summary": "Mỗi khi bị đánh trúng, tích 1 tầng Tôi Luyện (tối đa 10); mỗi tầng tăng 2% kháng tính và 2% sát thương."},
    "Thunder-Scarred": {"name": "Dấu Sét", "summary": "Tăng 10% kháng tính."},
    "Iron Marrow": {"name": "Cốt Thiết", "summary": "Giảm 6% sát thương nhận vào."},
    "Self-Lightning Strike": {"name": "Tự Dẫn Thiên Lôi", "summary": "Khi thi triển pháp quyết, tự chịu 3% sinh lực tối đa để tăng 12% sát thương và gây 1 tầng Xói Mòn."},
    "Spark-Born": {"name": "Sinh Từ Tia Sét", "summary": "Tăng 20% sát thương bạo kích."},
    "Pain-Tempered": {"name": "Chịu Đau Sinh Khí", "summary": "Mỗi khi bị đánh trúng, hồi 3% linh lực tối đa (mỗi 1,5 giây)."},
    "Survive the Ninth Bolt": {"name": "Độ Cửu Trọng Kiếp", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 22% sinh lực tối đa và nhận hộ thuẫn 15% sinh lực tối đa."},
    "Unbroken Bone": {"name": "Thiết Cốt", "summary": "Tăng 12% kháng bất lợi."},
    "Defy the Clock": {"name": "Chống Hạn", "summary": "Tăng 14% kháng thời hạn."},
    "Gathering Storm-Cloud": {"name": "Tụ Vân Giáng Lôi", "summary": "Mỗi 3 lần bị đánh trúng, phóng sét phản kích và nhận hộ thuẫn 8% sinh lực tối đa."},
    "Heavy Cloud": {"name": "Mây Nặng", "summary": "Tăng 12 điểm đỡ đòn."},
    "Grounding Rod": {"name": "Dẫn Lôi Đài", "summary": "Vững vàng hơn khi độ thiên kiếp."},
    "Tribulation Thunder-Seal": {"name": "Kiếp Lôi Ấn Ký", "summary": "Khi sinh lực dưới 50%, tăng 22% sát thương, 15% tốc độ thi triển và 8% hút sinh lực."},
    "Lightning Scar": {"name": "Sét Đánh Dấu", "summary": "Tăng 10% xuyên giáp."},
    "Dao-Tribulation": {"name": "Độ Kiếp Ngộ Đạo", "summary": "Lĩnh ngộ đạo ý sắc bén hơn khi đột phá cảnh giới."},
    "Ten-Thousand-Tribulation Vajra": {"name": "Vạn Kiếp Kim Cang", "summary": "Mỗi đòn chịu đựng tăng 2% kháng tính và 1% giảm sát thương (tối đa 15 tầng); từ 10 tầng trở lên đạt Bất Động; giảm 15% né tránh."},
    "Heaven-Devouring Self-Bolt": {"name": "Phệ Thiên Tự Kiếp", "summary": "Khi đánh trúng, tự chịu 2% sinh lực tối đa (mỗi 1 giây) để tăng 28% sát thương và 20% bỏ qua hộ thuẫn; giảm 20% hồi phục nhận vào."},
    "Undying Nine-Heaven Tribulation": {"name": "Cửu Thiên Bất Diệt Kiếp", "summary": "Mỗi trận một lần từ chối gục ngã, thanh tẩy 3 bất lợi, hồi 25% sinh lực và nhận hộ thuẫn 30% sinh lực; tăng 15% tiêu hao linh lực pháp quyết."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
