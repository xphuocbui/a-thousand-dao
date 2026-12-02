#!/usr/bin/env python3
"""Wave 6 modular Dao Way definitions (15 Ways: cot through xa).

Exports:
  - WAYS: 15 Way specs in exact alphabetical order by id
  - RIVAL_PAIRS: intra-wave symmetric capstone rival pairs
  - CAPSTONE_TAGS: semantic closing/requirement tags per capstone
  - SILHOUETTES: 15 distinct planar silhouette layout callables
  - EFFECTS: all new combat_effects.json entries referenced by WAYS
  - L10N_VI_DAO / L10N_EN_DAO: Vietnamese and English Way l10n records
"""
from __future__ import annotations

from typing import Any, Callable

from export_dao import cap, eff
import silhouette_lib


def _make_sil(archetype: str, **kwargs: Any) -> Callable[[dict[str, Any]], dict[str, Any]]:
    def _layout(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(archetype, **kwargs)
    return _layout


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    "sil_cot": _make_sil("bastion_arch", rotate_deg=0.0, mirror_x=False, r_scale=1.02, bend_delta=2.0, shape_variant=0),
    "sil_dai": _make_sil("compass_cross", rotate_deg=15.0, mirror_x=False, r_scale=1.0, bend_delta=0.0, shape_variant=1),
    "sil_diet": _make_sil("asymmetric_claw", rotate_deg=-12.0, mirror_x=True, r_scale=1.05, bend_delta=-3.0, shape_variant=2),
    "sil_hoa_change": _make_sil("serpent_coil", rotate_deg=24.0, mirror_x=False, r_scale=1.03, bend_delta=4.0, shape_variant=3),
    "sil_huyen": _make_sil("crescent_west", rotate_deg=-10.0, mirror_x=False, r_scale=1.04, bend_delta=2.0, shape_variant=4),
    "sil_long": _make_sil("trident_lance", rotate_deg=8.0, mirror_x=False, r_scale=1.05, bend_delta=-2.0, shape_variant=5),
    "sil_luan_hoi": _make_sil("radial_swirl", rotate_deg=30.0, mirror_x=False, r_scale=1.02, bend_delta=3.0, shape_variant=6),
    "sil_ma": _make_sil("downward_cascade", rotate_deg=-14.0, mirror_x=True, r_scale=1.04, bend_delta=-3.0, shape_variant=7),
    "sil_ngu_hanh": _make_sil("radial_pentagon", rotate_deg=36.0, mirror_x=False, r_scale=1.03, bend_delta=0.0, shape_variant=0),
    "sil_nho": _make_sil("pagoda_tiers", rotate_deg=0.0, mirror_x=False, r_scale=1.02, bend_delta=2.0, shape_variant=1),
    "sil_phan_than": _make_sil("twin_wings", rotate_deg=12.0, mirror_x=False, r_scale=1.04, bend_delta=-2.0, shape_variant=2),
    "sil_than": _make_sil("lantern_halo", rotate_deg=-8.0, mirror_x=False, r_scale=1.03, bend_delta=2.0, shape_variant=3),
    "sil_vo_cuc": _make_sil("counter_swirl", rotate_deg=-22.0, mirror_x=False, r_scale=1.04, bend_delta=-3.0, shape_variant=4),
    "sil_vu_dance": _make_sil("lotus_bloom", rotate_deg=18.0, mirror_x=True, r_scale=1.02, bend_delta=4.0, shape_variant=5),
    "sil_xa": _make_sil("halberd_sweep", rotate_deg=-16.0, mirror_x=False, r_scale=1.05, bend_delta=3.0, shape_variant=6),
}


WAYS: list[dict[str, Any]] = [
    # 1. Cốt Đạo (33-cot.md)
    {
        "id": "cot",
        "name": "Cốt Đạo",
        "title": "Bạch Cốt",
        "gloss": "Bone — White Bones",
        "summary": "Regrowing Bone Plate body shields, max-health-fueled Bone Spears, marrow healing, soaking Bone Servants, and Skull Wards against Soul.",
        "category": "defense",
        "accent": "#D8D4C8",
        "req": {},
        "silhouette": "sil_cot",
        "road_name": "Bạch Cốt Lộ",
        "road_spec": [("body_shield_pct", [], 2.0)],
        "start_name": "Kiến Bạch Cốt (Glimpse of Bone)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "companion_power_pct",
            "crit_damage_pct", "health_regen_inc_pct", "health_regen_pct",
            "khi_huyet_pct", "resist_pct", "resist_pen_pct", "soul_res_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "cot_giap", "name": "Cốt Giáp", "gloss": "Bone Armour",
                "small_name": "Cốt Giáp Khí", "small": [("body_shield_pct", [], 1.0), ("block_rating", [], 1.0)],
                "notables": [
                    ("Lồng Ngực (Ribcage)", [("body_shield_pct", [], 2.0)]),
                    ("Giáp Xương (Bone Plate)", [("block_rating", [], 2.0)]),
                    ("Xương Ngoài (Exoskeleton)", [("body_shield_pct", [], 1.0), ("block_rating", [], 1.0)]),
                ],
                "major": eff("Cốt Phiến (Bone Plates)", "Bone Plates", "major", "Your body shield splits into 5 regrowing Plates; each hit breaks at most one Plate, regrowing every 4 s."),
                "minors": [
                    eff("Vôi Hóa (Calcify)", "Calcify", "minor", "Your Chaos resistance is +10 per unbroken Plate."),
                    eff("Phiến Vỡ (Splintered Plate)", "Splintered Plate", "minor", "When a Plate breaks, deal 1% of your max health as Physical to the attacker."),
                ],
            },
            {
                "id": "cot_thuong", "name": "Cốt Thương", "gloss": "Bone Spear",
                "small_name": "Cốt Thương Lực", "small": [("attack_pct", ["physical"], 1.4), ("khi_huyet_pct", [], 0.6)],
                "notables": [
                    ("Thương Sống (Spine Lance)", [("attack_pct", ["physical"], 2.0)]),
                    ("Chùy Xương (Femur Club)", [("crit_damage_pct", ["physical"], 2.0)]),
                    ("Mũi Tủy (Marrow Tip)", [("resist_pen_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Rút Cốt (Draw the Bone)", "Draw the Bone", "major", "Each Physical art spends 2% of your max health for the fight to deal L5 +25."),
                "minors": [
                    eff("Mảnh Cốt (Bone Shard)", "Bone Shard", "minor", "Your Physical crits apply 1 Bleed stack."),
                    eff("Xương Rỗng (Hollow Bones)", "Hollow Bones", "minor", "Each 10% max health spent on Draw the Bone grants +2% art speed."),
                ],
            },
            {
                "id": "tuy", "name": "Tủy", "gloss": "Marrow",
                "small_name": "Tủy Khí", "small": [("health_regen_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Tủy Đỏ (Red Marrow)", [("health_regen_pct", [], 2.0)]),
                    ("Tủy Sâu (Deep Marrow)", [("health_regen_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                    ("Nước Xương (Bone Broth)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": eff("Tủy Tuyền (Marrow Spring)", "Marrow Spring", "major", "Each broken Plate that regrows heals you for 2% of max health."),
                "minors": [
                    eff("Liền Xương (Knit)", "Knit", "minor", "Your body shield regains 1% of max health each pulse while you are not hit."),
                    eff("Thấu Xương (Bone Deep)", "Bone Deep", "minor", "Bleed ticks on you are 50% weaker."),
                ],
            },
            {
                "id": "cot_no", "name": "Cốt Nô", "gloss": "Bone Servants",
                "small_name": "Cốt Nô Khí", "small": [("companion_power_pct", [], 1.2), ("block_rating", [], 0.8)],
                "notables": [
                    ("Vệ Binh Xương (Skeleton Guard)", [("companion_power_pct", [], 2.0)]),
                    ("Khiên Xương (Shield of Bones)", [("block_rating", [], 2.0)]),
                    ("Xương Khô (Dry Bones)", [("resist_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Tường Cốt (Bone Wall)", "Bone Wall", "major", "Your bone companion soaks 20% of each incoming hit, trading power share (floor 50%)."),
                "minors": [
                    eff("Ráp Lại (Reassemble)", "Reassemble", "minor", "Your companion's power share recovers 1% per second."),
                    eff("Ném Xương (Bone Toss)", "Bone Toss", "minor", "Your companion's hits apply 1 Metal debuff stack for 4 pulses."),
                ],
            },
            {
                "id": "so_ho", "name": "Sọ Hộ", "gloss": "Skull Ward",
                "small_name": "Sọ Hộ Khí", "small": [("soul_res_pct", [], 1.0), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Sọ Dày (Thick Skull)", [("soul_res_pct", [], 2.0)]),
                    ("Xương Đỉnh (Crown Bone)", [("body_shield_pct", [], 2.0)]),
                    ("Chén Sọ (Skull Cup)", [("soul_res_pct", [], 1.0), ("than_thuc_pct", [], 1.0)]),
                ],
                "major": eff("Sọ Hộ (Skull Ward)", "Skull Ward", "major", "Your body shield also stops Soul hits at 30% of its value, while Plates regrow 1 s slower."),
                "minors": [
                    eff("Cứng Đầu (Hard Head)", "Hard Head", "minor", "Slackened Soul on you is halved."),
                    eff("Sọ Cười (Grinning Skull)", "Grinning Skull", "minor", "When a Soul hit breaks your body shield, apply Slackened Soul to the attacker."),
                ],
            },
        ],
        "capstones": [
            cap("cot_giap", "Nội Cốt Ngoại Giáp (Strength from the Inside Out)", "Strength from the Inside Out", "keystone",
                "Bone Plates regrow after 2 s instead of 4 s.",
                "Your ward strength is halved."),
            cap("cot_thuong", "Bạch Cốt Ma (White Bone Demon)", "White Bone Demon", "keystone",
                "Draw the Bone spends 4% max health per art and grants L5 +40.",
                "Your health regeneration is 0."),
            cap("tuy", "Cổ Cốt (Bones of the Ancients)", "Bones of the Ancients", "keystone",
                "Plates regrow 1 s sooner per 20 root bone above 30 (floor 2 s).",
                "Your art speed is -25%."),
            cap("cot_no", "Cốt Quân (Bone Legion)", "Bone Legion", "keystone",
                "Bone Wall soaks 35% of incoming hits and its power floor rises to 70%.",
                "You cannot slot a ward in an art slot."),
        ],
    },
    # 2. Đại Đạo (88-dai.md)
    {
        "id": "dai",
        "name": "Đại Đạo",
        "title": "Đại Đạo Chí Giản",
        "gloss": "The Great Way — Simplicity",
        "summary": "Power from empty art slots, a single art paired with a single ward, letting go of excess gear, dampen-piercing hits, and formless basic attacks.",
        "category": "rules",
        "accent": "#E2DACB",
        "req": {},
        "silhouette": "sil_dai",
        "road_name": "Đại Giản Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Đại Đạo (Glimpse of Simplicity)",
        "theme_stats": [
            "art_cost_pct", "attack_pct", "basic_speed_pct", "crit_chance_pct",
            "crit_damage_pct", "defense_pct", "khi_huyet_pct", "linh_luc_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "gian", "name": "Giản", "gloss": "Simplicity",
                "small_name": "Chí Giản Khí", "small": [("attack_pct", [], 1.2), ("art_cost_pct", [], 0.8)],
                "notables": [
                    ("Đường Thẳng (Plain Way)", [("attack_pct", [], 2.0)]),
                    ("Ít Hơn (Less)", [("art_cost_pct", [], 2.0)]),
                    ("Rõ Ràng (Clear Purpose)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Đại Đạo Chí Giản (The Great Way Is Simple)", "The Great Way Is Simple", "major", "Each empty art slot grants L5 +10 (cap +40) and -5% art cost."),
                "minors": [
                    eff("Phòng Trống (Quiet Room)", "Quiet Room", "minor", "With 2+ empty art slots, gain +10% linh lực regeneration."),
                    eff("Không Thừa (Nothing Extra)", "Nothing Extra", "minor", "Your arts with no rider deal L5 +8."),
                ],
            },
            {
                "id": "nhat", "name": "Nhất", "gloss": "The One",
                "small_name": "Quy Nhất Khí", "small": [("attack_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Nhất Chiêu (One Art)", [("attack_pct", [], 2.0)]),
                    ("Nhất Hộ (One Ward)", [("defense_pct", [], 2.0)]),
                    ("Nhất Khí (One Breath)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Nhất Chiêu Nhất Hộ (One Art, One Ward)", "One Art, One Ward", "major", "While slotting exactly one damaging art and one ward, the art deals L5 +35 and the ward is 35% stronger."),
                "minors": [
                    eff("Chuyên Nhất (Single Focus)", "Single Focus", "minor", "Your one art's cooldown is 10% shorter."),
                    eff("Hộ Nhất (Single Guard)", "Single Guard", "minor", "Your one ward costs 20% less."),
                ],
            },
            {
                "id": "bo", "name": "Bỏ", "gloss": "Letting Go",
                "small_name": "Xả Bỏ Khí", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Buông (Let It Fall)", [("attack_pct", [], 2.0)]),
                    ("Hành Lý Nhẹ (Light Pack)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tay Trắng (Clear Hands)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Xả Bỏ (Letting Go)", "Letting Go", "major", "Gain +4% to this Dao's stat lines per unglimpsed Dao slot and +3% max health per empty artifact slot."),
                "minors": [
                    eff("Ít Đồ (Few Things)", "Few Things", "minor", "With 2 or fewer artifacts equipped, your arts cost 10% less."),
                    eff("Nhất Pháp (One Technique)", "One Technique", "minor", "With no auxiliary technique, gain +8% to your main technique's bonuses."),
                ],
            },
            {
                "id": "quy_chan", "name": "Quy Chân", "gloss": "Return to the True",
                "small_name": "Quy Chân Khí", "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Chân Hình (True Form)", [("attack_pct", [], 2.0)]),
                    ("Bản Lai (Original Face)", [("crit_damage_pct", [], 2.0)]),
                    ("Mộc Mạc (Unadorned)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Phản Phác Quy Chân (Return to the True)", "Return to the True", "major", "Your hits ignore Earth's Physical dampen and the foe's damage-taken dampen."),
                "minors": [
                    eff("Đòn Mộc (Plain Hit)", "Plain Hit", "minor", "Your basic attack ignores 15 resistance points."),
                    eff("Không Mánh (No Tricks)", "No Tricks", "minor", "Decoys and false images do not absorb your hits."),
                ],
            },
            {
                "id": "vo_chieu", "name": "Vô Chiêu", "gloss": "No Forms",
                "small_name": "Vô Chiêu Khí", "small": [("attack_pct", ["basic"], 1.3), ("khi_huyet_pct", [], 0.7)],
                "notables": [
                    ("Quyền Vô Chiêu (Formless Fist)", [("attack_pct", ["basic"], 2.0)]),
                    ("Đòn Tự Nhiên (Natural Strike)", [("basic_speed_pct", [], 1.0), ("crit_damage_pct", [], 1.0)]),
                    ("Mọi Động Tác (Every Move)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Vô Chiêu Thắng Hữu Chiêu (No Forms Beat All Forms)", "No Forms Beat All Forms", "major", "With no damaging art slotted, your basic attack deals L5 +50 and has 20% shorter cooldown."),
                "minors": [
                    eff("Tay Thường (Ordinary Hand)", "Ordinary Hand", "minor", "Your basic attack gains +5 pp crit chance."),
                    eff("Chiêu Theo Thế (Flowing Form)", "Flowing Form", "minor", "Each basic hit grants +1% basic attack damage for the fight (cap +30%)."),
                ],
            },
        ],
        "capstones": [
            cap("gian", "Thiểu Tức Đa (Less Is Everything)", "Less Is Everything", "keystone",
                "The Great Way Is Simple grants L5 +15 per empty slot (cap +60).",
                "You may slot at most 2 arts."),
            cap("nhat", "Duy Nhất (The One)", "The One", "keystone",
                "One Art, One Ward rises to L5 +60 and +60% ward strength.",
                "You may slot only one art and one ward, nothing else (no talismans, no escape)."),
            cap("vo_chieu", "Vô Chiêu (No Forms)", "No Forms", "keystone",
                "Your basic attack counts as every form tag for modifiers.",
                "You cannot slot damaging arts or talismans, and your basic cooldown is 20% longer."),
            cap("bo", "Đại Giản (Return to Simplicity)", "Return to Simplicity", "keystone",
                "Letting Go's bonuses double.",
                "You can hold at most 2 Daos."),
        ],
    },
    # 3. Diệt Đạo (59-diet.md)
    {
        "id": "diet",
        "name": "Diệt Đạo",
        "title": "Tịch Diệt",
        "gloss": "Destruction — Silent Extinction",
        "summary": "Multi-type Sundered resistance shred, missing-health Chaos annihilation, double-shield collapse bursts, and self-cost Calamity fuel.",
        "category": "rules",
        "accent": "#B83B4A",
        "req": {},
        "silhouette": "sil_diet",
        "road_name": "Tịch Diệt Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Tịch Diệt (Glimpse of Destruction)",
        "theme_stats": [
            "art_cost_pct", "attack_pct", "crit_damage_pct",
            "khi_huyet_pct", "pierce_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "huy_hoai", "name": "Hủy Hoại", "gloss": "Ruin",
                "small_name": "Hủy Hoại Khí", "small": [("attack_pct", [], 1.1), ("crit_damage_pct", [], 0.9)],
                "notables": [
                    ("Hoang Tàn (Ruin)", [("attack_pct", [], 2.0)]),
                    ("Nghiền (Crushing)", [("crit_damage_pct", [], 2.0)]),
                    ("Đổ Nát (Wreckage)", [("attack_pct", [], 1.0), ("resist_pen_pct", [], 1.0)]),
                ],
                "major": eff("Hủy Diệt (Ruin)", "Ruin", "major", "Your hits deal L5 +8 per distinct damage type dealt to the target this fight (cap +32)."),
                "minors": [
                    eff("Nứt (Crack)", "Crack", "minor", "Your crits apply Sundered."),
                    eff("Vật Vỡ (Broken Things)", "Broken Things", "minor", "Your hits deal L5 +12 against targets with all ward shields broken."),
                ],
            },
            {
                "id": "pha_giap", "name": "Phá Giáp", "gloss": "Shatter",
                "small_name": "Phá Giáp Lực", "small": [("resist_pen_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Phá Giáp Thủ (Armour Breaker)", [("resist_pen_pct", [], 2.0)]),
                    ("Giáp Giòn (Brittle Plate)", [("resist_pen_pct", [], 1.0), ("crit_damage_pct", [], 1.0)]),
                    ("Đường Cắt (Shear Line)", [("attack_pct", [], 1.0), ("pierce_pct", [], 1.0)]),
                ],
                "major": eff("Phá Vạn Giáp (Shatter Every Guard)", "Shatter Every Guard", "major", "Sundered you apply can hold one batch per damage type simultaneously."),
                "minors": [
                    eff("Điểm Yếu (Weak Point)", "Weak Point", "minor", "Your first hit each fight applies Sundered for its largest damage type."),
                    eff("Thân Giòn (Brittle Body)", "Brittle Body", "minor", "A Sundered target's block is halved against your hits."),
                ],
            },
            {
                "id": "diet_tuyet", "name": "Diệt Tuyệt", "gloss": "Annihilation",
                "small_name": "Diệt Tuyệt Khí", "small": [("attack_pct", ["chaos"], 1.2), ("resist_pen_pct", ["chaos"], 0.8)],
                "notables": [
                    ("Lưỡi Hư (Void Edge)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Phân Giải (Unmaking)", [("resist_pen_pct", ["chaos"], 2.0)]),
                    ("Tận Diệt (End of Things)", [("attack_pct", ["chaos"], 1.0), ("crit_damage_pct", [], 1.0)]),
                ],
                "major": eff("Diệt Tuyệt (Annihilate)", "Annihilate", "major", "Your Chaos hits gain L5 +1 per 2% of your max health missing (cap +40)."),
                "minors": [
                    eff("Tháo Gỡ (Unravel)", "Unravel", "minor", "Your Chaos hits strip 1 buff stack from the foe (once per pulse)."),
                    eff("Chạm Diệt (Extinction Touch)", "Extinction Touch", "minor", "Your basic attack converts 30% of its damage to Chaos."),
                ],
            },
            {
                "id": "sup_do", "name": "Sụp Đổ", "gloss": "Collapse",
                "small_name": "Sụp Đổ Khí", "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Lở (Avalanche)", [("attack_pct", [], 2.0)]),
                    ("Sập Hầm (Cave-In)", [("resist_pen_pct", [], 2.0)]),
                    ("Đứt (Fault)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Sụp Đổ (Collapse)", "Collapse", "major", "Breaking 2 ward shields in one hit gives your next hit L5 +30 and raises the foe's next ward cost by 50%."),
                "minors": [
                    eff("Đà Hủy (Momentum of Ruin)", "Momentum of Ruin", "minor", "When your hit breaks a shield, your next hit deals L5 +15."),
                    eff("Hậu Quả (Aftermath)", "Aftermath", "minor", "Carry killing-blow overkill into your next fight this season as up to L5 +20 on your first hit."),
                ],
            },
            {
                "id": "tai_kiep", "name": "Tai Kiếp", "gloss": "Calamity",
                "small_name": "Tai Kiếp Khí", "small": [("attack_pct", [], 1.2), ("art_cost_pct", [], 0.8)],
                "notables": [
                    ("Tai Ương (Calamity)", [("attack_pct", [], 2.0)]),
                    ("Đốt Cầu (Burning Bridges)", [("attack_pct", [], 1.0), ("art_cost_pct", [], 1.0)]),
                    ("Ngày Tận (Last Day)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Tai Kiếp Lực (Calamity Fuel)", "Calamity Fuel", "major", "Health paid for arts adds L5 +2 per 1% of max health paid (cap +40) to your next hit."),
                "minors": [
                    eff("Bất Lưu (Nothing Spared)", "Nothing Spared", "minor", "While below 50% health, your crits apply Sundered."),
                    eff("Hủy Thể (Ruined Vessel)", "Ruined Vessel", "minor", "While below 50% health, your hits ignore 15 resistance points."),
                ],
            },
        ],
        "capstones": [
            cap("pha_giap", "Vạn Vật Quy Hư (Nothing Is Left Standing)", "Nothing Is Left Standing", "keystone",
                "Your hits ignore 30% of the target's resistance.",
                "You take 30% more damage of every type."),
            cap("diet_tuyet", "Tịch Diệt (Silent Extinction)", "Silent Extinction", "keystone",
                "Your Chaos hits gain 50% ward-shield bypass.",
                "You cannot regenerate linh lực."),
            cap("tai_kiep", "Tận Thế (The World Ends)", "The World Ends", "keystone",
                "Calamity Fuel's cap rises to the L5 ceiling (+100).",
                "Your max health is 40% lower."),
            cap("huy_hoai", "Họa Vô Đơn Chí (Ruin Upon Ruin)", "Ruin Upon Ruin", "keystone",
                "Ruin counts every damage type twice (cap +72).",
                "You must deal at least 3 damage types or your hits deal 30% less (L2 -30)."),
        ],
    },
    # 4. Hóa Đạo (75-hoa-change.md)
    {
        "id": "hoa_change",
        "name": "Hóa Đạo",
        "title": "Vạn Hóa",
        "gloss": "Transformation — Ten Thousand Changes",
        "summary": "Guard-switched combat Forms rewriting your stat profile: Beast claws, towering Giant health, evasive Small speed, and pure Elemental bodies.",
        "category": "life",
        "accent": "#76B89A",
        "req": {},
        "silhouette": "sil_hoa_change",
        "road_name": "Vạn Hóa Lộ",
        "road_spec": [("khi_huyet_pct", [], 1.0), ("evade_pct", [], 1.0)],
        "start_name": "Kiến Vạn Hóa (Glimpse of Transformation)",
        "theme_stats": [
            "accuracy_pct", "art_speed_pct", "attack_pct", "block_rating",
            "crit_chance_pct", "element_affinity_pct", "escape_pct", "evade_pct",
            "khi_huyet_pct", "resist_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "thu_hinh", "name": "Thú Hình", "gloss": "Beast Forms",
                "small_name": "Thú Hình Khí", "small": [("attack_pct", ["beast"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Hình Hổ (Tiger Form)", [("attack_pct", ["beast"], 2.0)]),
                    ("Da Gấu (Bear Hide)", [("khi_huyet_pct", [], 2.0)]),
                    ("Mắt Ưng Hóa (Eagle Eye)", [("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Thú Hình (Beast Form)", "Beast Form", "major", "In Beast Form, basic attack cooldown -30%, +40% damage and beast tag; cannot fire seal or formation arts."),
                "minors": [
                    eff("Hoang Dã (Feral)", "Feral", "minor", "In Beast Form, gain +5% health leech on basic attacks."),
                    eff("Vồ Mồi (Pounce)", "Pounce", "minor", "Entering Beast Form makes your next basic attack crit."),
                ],
            },
            {
                "id": "cu_hinh", "name": "Cự Hình", "gloss": "Giant Form",
                "small_name": "Cự Hình Lực", "small": [("khi_huyet_pct", [], 1.0), ("block_rating", [], 1.0)],
                "notables": [
                    ("Hình Khổng Lồ (Towering Form)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tay Đá (Stone Hands)", [("block_rating", [], 2.0)]),
                    ("Vung Lớn (Big Swing)", [("attack_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Cự Hình (Giant Form)", "Giant Form", "major", "In Giant Form, gain +40% max health, +40 block, and +15% hit damage; art speed -30% and evade 0."),
                "minors": [
                    eff("Lớn Lên (Grow)", "Grow", "minor", "The first time you enter Giant Form each fight, heal the health gained."),
                    eff("Dậm (Stomp)", "Stomp", "minor", "Entering Giant Form delays the foe's next art by 0.5 s."),
                ],
            },
            {
                "id": "tieu_hinh", "name": "Tiểu Hình", "gloss": "Small Form",
                "small_name": "Tiểu Hình Khí", "small": [("evade_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Chim Sẻ (Sparrow)", [("evade_pct", [], 2.0)]),
                    ("Hang Chuột (Mouse Hole)", [("escape_pct", [], 2.0)]),
                    ("Ẩn Trong Cỏ (Hidden in Grass)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Tiểu Hình (Small Form)", "Small Form", "major", "In Small Form, gain +20 pp evade while max health is -30% and hit damage is -20%."),
                "minors": [
                    eff("Lách Qua (Slip Through)", "Slip Through", "minor", "Entering Small Form cleanses 1 curse."),
                    eff("Cắn Nhẹ (Tiny Bite)", "Tiny Bite", "minor", "In Small Form, your crits apply 1 Bleed stack."),
                ],
            },
            {
                "id": "nguyen_to_hinh", "name": "Nguyên Tố Hình", "gloss": "Elemental Form",
                "small_name": "Nguyên Tố Khí", "small": [("element_affinity_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Lửa Sống (Living Flame)", [("element_affinity_pct", [], 2.0)]),
                    ("Thân Nước (Body of Water)", [("attack_pct", [], 2.0)]),
                    ("Hình Bão (Storm Shape)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Nguyên Tố Hình (Elemental Form)", "Elemental Form", "major", "Convert 50% of hit damage to your highest element, gain +60 resistance to it, and double its buff stacks."),
                "minors": [
                    eff("Da Nguyên Tố (Element Skin)", "Element Skin", "minor", "Entering Elemental Form grants 10 buff stacks of its element."),
                    eff("Nguyên Tố Đổi (Shifting Element)", "Shifting Element", "minor", "You may choose your second-highest purity element for Elemental Form."),
                ],
            },
            {
                "id": "bien_hoa", "name": "Biến Hóa", "gloss": "Switching Forms",
                "small_name": "Biến Hóa Ý", "small": [("art_speed_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Biến Nhanh (Quick Change)", [("art_speed_pct", [], 2.0)]),
                    ("Thân Linh Hoạt (Fluid Body)", [("khi_huyet_pct", [], 2.0)]),
                    ("Chân Hình Hóa (True Shape)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Hóa (Ten Thousand Changes)", "Ten Thousand Changes", "major", "Set up to 3 Forms with guards; switch once per 4 s, cleansing 3 debuff stacks and gaining L5 +15 for 1 s."),
                "minors": [
                    eff("Biến Mượt (Smooth Change)", "Smooth Change", "minor", "Your first Form switch each fight ignores the 4 s lockout."),
                    eff("Nhớ Hình (Memory of Form)", "Memory of Form", "minor", "Each distinct Form used this fight grants +3% damage."),
                ],
            },
        ],
        "capstones": [
            cap("bien_hoa", "Tùy Cơ Biến Hóa (Any Shape, Any Answer)", "Any Shape, Any Answer", "keystone",
                "Ten Thousand Changes holds 5 Forms and switches every 2 s.",
                "Your max health is 20% lower in every Form."),
            cap("cu_hinh", "Pháp Thiên Tượng Địa (True Giant)", "True Giant", "keystone",
                "Giant Form grants +80% max health and reduces its art speed penalty to -15%.",
                "You are always locked in Giant Form."),
            cap("nguyen_to_hinh", "Hóa Thân Nguyên Tố (Become the Element)", "Become the Element", "keystone",
                "Elemental Form converts 100% and grants +100 resistance.",
                "Damage of the element that overcomes yours deals you 50% more."),
        ],
    },
    # 5. Huyễn Đạo (47-huyen.md)
    {
        "id": "huyen",
        "name": "Huyễn Đạo",
        "title": "Kính Hoa Thủy Nguyệt",
        "gloss": "Illusion — Flowers in a Mirror, Moon in Water",
        "summary": "Thần thức mirages, art-reflecting mirrors, in-fight heart demon sowing, blinding Earth dust, and hit-absorbing Moon-in-Water decoys.",
        "category": "soul",
        "accent": "#A88FE8",
        "req": {},
        "silhouette": "sil_huyen",
        "road_name": "Huyễn Cảnh Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Huyễn Ảnh (Glimpse of Illusion)",
        "theme_stats": [
            "attack_pct", "defense_pct", "evade_pct", "resist_pct",
            "soul_res_pct", "status_duration_pct", "tam_ma_resist_pct", "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "ao_anh", "name": "Ảo Ảnh", "gloss": "Mirage",
                "small_name": "Ảo Ảnh Khí", "small": [("evade_pct", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Hơi Nóng Ảo (Heat Shimmer)", [("evade_pct", [], 2.0)]),
                    ("Lừa Thần Thức (Mind's Eye Trick)", [("than_thuc_pct", [], 2.0)]),
                    ("Ảo Cảnh (Fata Morgana)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Ảo Ảnh (Mirage)", "Mirage", "major", "Gain +1 pp evade per 5% thần thức above the foe's (cap +15 pp), unaffected by foe accuracy."),
                "minors": [
                    eff("Hình Mờ (Blurred Shape)", "Blurred Shape", "minor", "Gain +4 pp evade for the first 10 s of each fight."),
                    eff("Kích Ảo (Mirage Strike)", "Mirage Strike", "minor", "After you evade, your next Soul hit gains +5% x_soul."),
                ],
            },
            {
                "id": "guong", "name": "Gương", "gloss": "The Mirror",
                "small_name": "Kính Ảnh Khí", "small": [("soul_res_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Gương Đồng (Bronze Mirror)", [("soul_res_pct", [], 2.0)]),
                    ("Mặt Bóng (Polished Face)", [("defense_pct", [], 2.0)]),
                    ("Kính Sáng (Bright Glass)", [("resist_pct", ["light"], 2.0)]),
                ],
                "major": eff("Kính Phản (The Mirror Returns)", "The Mirror Returns", "major", "Reflect 20% of each art hit fully stopped by your wards back to the attacker."),
                "minors": [
                    eff("Hộ Gương (Mirror Ward)", "Mirror Ward", "minor", "Your first ward each fight is 20% stronger."),
                    eff("Gương Nứt (Cracked Mirror)", "Cracked Mirror", "minor", "When your ward shield breaks, reflect 50% of the breaking hit."),
                ],
            },
            {
                "id": "tam_ma_ao", "name": "Tâm Ma Ảo", "gloss": "Heart Demons Both Ways",
                "small_name": "Ảo Ma Khí", "small": [("attack_pct", ["soul"], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Lời Gieo Ngờ (Whispered Doubt)", [("attack_pct", ["soul"], 2.0)]),
                    ("Tâm Gương (Mirror Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Ký Ức Giả (False Memory)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Gieo Tâm Ma (Sow Demons)", "Sow Demons", "major", "Your Soul hits add 2 fight heart demon to the foe; every 10 applies Slowed Time and grants +2% x_soul."),
                "minors": [
                    eff("Ác Mộng Chung (Shared Nightmare)", "Shared Nightmare", "minor", "Fear and soul curses you apply last 1 pulse longer."),
                    eff("Ma Phản (Reflected Demon)", "Reflected Demon", "minor", "Heart-demon and curse effects the foe uses against you are reflected."),
                ],
            },
            {
                "id": "bui_tran", "name": "Bụi Trần", "gloss": "Dust",
                "small_name": "Bụi Trần Khí", "small": [("status_duration_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Mây Bụi (Dust Cloud)", [("status_duration_pct", [], 2.0)]),
                    ("Cát Vào Mắt (Grit in Eyes)", [("evade_pct", [], 2.0)]),
                    ("Lốc Bụi (Dust Devil)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": eff("Bụi Mờ Mắt (Dust in the Eyes)", "Dust in the Eyes", "major", "Your hits apply 2 Earth debuff stacks for 4 pulses and your Earth debuff stacks count 50% stronger."),
                "minors": [
                    eff("Màn Bụi (Dusty Veil)", "Dusty Veil", "minor", "Gain +5 pp evade while the foe bears 10+ Earth debuff stacks."),
                    eff("Bụi Đọng (Dust Settles)", "Dust Settles", "minor", "Earth debuff batches applied to a foe with 10+ stacks last 1 pulse longer."),
                ],
            },
            {
                "id": "thuy_nguyet", "name": "Thủy Nguyệt", "gloss": "The Moon in Water",
                "small_name": "Thủy Nguyệt Khí", "small": [("than_thuc_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Ảnh Phản Chiếu (Reflection)", [("than_thuc_pct", [], 2.0)]),
                    ("Gợn Sóng (Ripple)", [("evade_pct", [], 2.0)]),
                    ("Bắt Hụt (Empty Catch)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Thủy Trung Nguyệt (Moon in Water)", "Moon in Water", "major", "Hold up to 2 Decoys that absorb art hits dealing >= 15% max health; rebuild 1 every 15 s."),
                "minors": [
                    eff("Bước Gợn (Ripple Step)", "Ripple Step", "minor", "When a Decoy breaks, gain +10 pp evade for 1 pulse."),
                    eff("Thêm Trăng (More Moons)", "More Moons", "minor", "Decoys rebuild every 6 s while your thần thức exceeds the foe's."),
                ],
            },
        ],
        "capstones": [
            cap("thuy_nguyet", "Địch Chiến Ảo Mộng (The Enemy Fights a Dream)", "The Enemy Fights a Dream", "keystone",
                "Decoys cap at 3 and rebuild every 12 s.",
                "Your max health is 25% lower."),
            cap("guong", "Kính Hoa (Flowers in a Mirror)", "Flowers in a Mirror", "keystone",
                "The Mirror Returns reflects 40% and also reflects basic attacks.",
                "Your own arts deal 25% less (L2 -25)."),
            cap("bui_tran", "Trần Thế (A World of Dust)", "A World of Dust", "keystone",
                "Your Earth debuff stacks also lower the foe's crit chance by 0.3 pp each.",
                "You cannot crit."),
        ],
    },
    # 6. Long Đạo (74-long.md)
    {
        "id": "long",
        "name": "Long Đạo",
        "title": "Chân Long",
        "gloss": "Dragon — The True Dragon",
        "summary": "Health-scaled Dragon Blood power, elemental Dragon Scales, silencing Roars, treasure-fueled Hoard artifacts, and Cold-Lightning Rain-Calling.",
        "category": "companion",
        "accent": "#D49B3E",
        "req": {},
        "silhouette": "sil_long",
        "road_name": "Chân Long Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Chân Long (Glimpse of the Dragon)",
        "theme_stats": [
            "art_speed_pct", "artifact_power_pct", "attack_pct", "body_shield_pct",
            "crit_damage_pct", "health_regen_pct", "khi_huyet_pct", "mission_income_pct",
            "resist_pct", "stack_effect_pct", "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "long_huyet", "name": "Long Huyết", "gloss": "Dragon Blood",
                "small_name": "Long Huyết Khí", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Long Tâm (Dragon Heart)", [("khi_huyet_pct", [], 2.0)]),
                    ("Long Lực (Dragon Might)", [("attack_pct", ["physical"], 2.0)]),
                    ("Dòng Cổ (Ancient Line)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Long Huyết Thức Tỉnh (Dragon Blood)", "Dragon Blood", "major", "Your hits gain flat damage equal to 0.6% of your max health."),
                "minors": [
                    eff("Long Thể (Dragon's Girth)", "Dragon's Girth", "minor", "Gain +2 block per 10% max health above your realm base."),
                    eff("Long Sinh Lực (Dragon's Vigour)", "Dragon's Vigour", "minor", "Gain +1% health regeneration per 10% max health above your realm base."),
                ],
            },
            {
                "id": "long_lan", "name": "Long Lân", "gloss": "Scales",
                "small_name": "Long Lân Khí", "small": [("body_shield_pct", [], 1.0), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Vảy Cứng (Hard Scales)", [("body_shield_pct", [], 2.0)]),
                    ("Vảy Sáng (Shining Scales)", [("resist_pct", [], 2.0)]),
                    ("Nghịch Lân Thức (Reverse Scale)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Long Lân (Dragon Scales)", "Dragon Scales", "major", "Split your body shield into two full-value Scales (Physical/Force and Elemental); one hit breaks at most one."),
                "minors": [
                    eff("Vảy Bóng (Polished Scale)", "Polished Scale", "minor", "An unbroken Scale stops 10% more damage."),
                    eff("Nghịch Lân (The Reverse Scale)", "The Reverse Scale", "minor", "When a crit hits you, your next hit deals L5 +30."),
                ],
            },
            {
                "id": "long_ngam", "name": "Long Ngâm", "gloss": "The Roar",
                "small_name": "Long Ngâm Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Hống Sấm (Thunder Roar)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Giọng Trầm (Deep Voice)", [("attack_pct", [], 2.0)]),
                    ("Uy Trời (Terror of Heaven)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Long Ngâm (Dragon's Roar)", "Dragon's Roar", "major", "At 2 s and every 20 s after, roar to Silence the foe's most-slotted tag for 1 pulse and weaken it for 2 pulses."),
                "minors": [
                    eff("Hống Mở Màn (Opening Roar)", "Opening Roar", "minor", "Your first Dragon's Roar fires at 1 s."),
                    eff("Hống Vương (Roar of Kings)", "Roar of Kings", "minor", "Lower-realm foes have their next art delayed 1 s after a roar."),
                ],
            },
            {
                "id": "long_tang", "name": "Long Tàng", "gloss": "The Hoard",
                "small_name": "Long Tàng Khí", "small": [("artifact_power_pct", [], 1.1), ("mission_income_pct", [], 0.9)],
                "notables": [
                    ("Giường Vàng (Golden Bed)", [("artifact_power_pct", [], 2.0)]),
                    ("Mắt Bảo (Treasure Eye)", [("mission_income_pct", [], 2.0)]),
                    ("Giữ Của (Jealous Guard)", [("body_shield_pct", [], 2.0)]),
                ],
                "major": eff("Long Tàng (The Hoard)", "The Hoard", "major", "Gain +1% artifact power per 10% of realm stone wealth carried (cap +25%)."),
                "minors": [
                    eff("Kẻ Tích Trữ (Hoarder)", "Hoarder", "minor", "Spirit stones you carry cannot be stolen."),
                    eff("Long Tham (Dragon's Greed)", "Dragon's Greed", "minor", "Deal +10% damage against wealthier foes."),
                ],
            },
            {
                "id": "ho_vu", "name": "Hô Vũ", "gloss": "Rain-Calling",
                "small_name": "Hô Vũ Khí", "small": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["lightning"], 1.0)],
                "notables": [
                    ("Bão Long (Storm Dragon)", [("attack_pct", ["cold"], 1.0), ("attack_pct", ["lightning"], 1.0)]),
                    ("Ngọc Mưa (Rain Pearl)", [("stack_effect_pct", ["thuy", "buff"], 2.0)]),
                    ("Vuốt Sấm (Thunder Claw)", [("crit_damage_pct", ["lightning"], 2.0)]),
                ],
                "major": eff("Hô Phong Hoán Vũ (Call the Rain)", "Call the Rain", "major", "Cold hits grant Water buff stacks and Lightning hits apply Thunder debuffs; at 15+ Water, Lightning gains L5 +15."),
                "minors": [
                    eff("Mây Mưa (Rain Cloud)", "Rain Cloud", "minor", "Start each fight with 10 Water buff stacks."),
                    eff("Mục Tiêu Ướt (Wet Target)", "Wet Target", "minor", "Foes bearing Ice stacks take +10% damage from your Lightning."),
                ],
            },
        ],
        "capstones": [
            cap("long_huyet", "Long Tỉnh (The Dragon Wakes)", "The Dragon Wakes", "keystone",
                "Dragon Blood scales at 1.2% of max health instead of 0.6%.",
                "Your art speed is -20%."),
            cap("long_lan", "Cửu Lân (Ninefold Scales)", "Ninefold Scales", "keystone",
                "Gain two more Scales covering Chaos (50%) and Soul (30%).",
                "Your ward strength is halved."),
            cap("ho_vu", "Tứ Hải Long Vương (Lord of the Four Seas)", "Lord of the Four Seas", "keystone",
                "Call the Rain grants L5 +35 and triggers from 10 Water stacks.",
                "You cannot apply Burn."),
        ],
    },
    # 7. Luân Hồi Đạo (28-luan-hoi.md)
    {
        "id": "luan_hoi",
        "name": "Luân Hồi Đạo",
        "title": "Lục Đạo Luân Hồi",
        "gloss": "Reincarnation — The Six Paths Wheel",
        "summary": "Rotating Six-Path combat buffs, mid-fight Rebirth loadout swaps on Down refusal, past-life Dao memory, soul executes, and cycling stacks.",
        "category": "heaven",
        "accent": "#9C7EB8",
        "req": {},
        "silhouette": "sil_luan_hoi",
        "road_name": "Luân Hồi Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Kiến Luân Hồi (Glimpse of Reincarnation)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "healing_pct",
            "health_regen_pct", "khi_huyet_pct", "ngo_tinh", "soul_res_pct",
            "stack_duration_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "banh_xe", "name": "Bánh Xe", "gloss": "The Wheel",
                "small_name": "Luân Chuyển Khí", "small": [("attack_pct", [], 1.0), ("stack_duration_pct", [], 1.0)],
                "notables": [
                    ("Quay (Turning)", [("attack_pct", [], 2.0)]),
                    ("Nan Vành (Spoke and Rim)", [("stack_duration_pct", [], 2.0)]),
                    ("Đà Kiếp (Momentum of Ages)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Luân Chuyển (The Wheel Turns)", "The Wheel Turns", "major", "Every 6 s cycle through Six Paths (Heaven L5 +20, Asura +10 pp crit, Human +20% speed, Beast +40 block, Hungry Ghost +3% leech, Hell +40 resist)."),
                "minors": [
                    eff("Quay Nhanh (Wheel Spins Faster)", "Wheel Spins Faster", "minor", "The Wheel advances every 5 s instead of 6 s."),
                    eff("Giữ Đạo (Hold the Path)", "Hold the Path", "minor", "Once per fight on crit, hold the current Path for one extra turn."),
                ],
            },
            {
                "id": "tien_kiep", "name": "Tiền Kiếp", "gloss": "Past Lives",
                "small_name": "Tiền Kiếp Ý", "small": [("ngo_tinh", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Ký Ức Xưa (Old Memory)", [("ngo_tinh", [], 2.0)]),
                    ("Nhiều Mặt (Many Faces)", [("than_thuc_pct", [], 2.0)]),
                    ("Quen Thuộc (Deja Vu)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Túc Tuệ (Memory of Lives)", "Memory of Lives", "major", "At a Dao glimpse, you may be offered one Dao your previous life held as a fourth choice."),
                "minors": [
                    eff("Chiêu Quen (Familiar Art)", "Familiar Art", "minor", "Techniques of a kind you mastered before learn 20% faster."),
                    eff("Cừu Cũ (Old Enemy)", "Old Enemy", "minor", "Deal L5 +15 against a cultivator who defeated you before."),
                ],
            },
            {
                "id": "tai_sinh", "name": "Tái Sinh", "gloss": "Rebirth",
                "small_name": "Tái Sinh Khí", "small": [("khi_huyet_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Thịt Mới (New Flesh)", [("khi_huyet_pct", [], 2.0)]),
                    ("Huyết Tái (Reborn Blood)", [("healing_pct", [], 2.0)]),
                    ("Thân Mầm (Seedling Body)", [("khi_huyet_pct", [], 1.0), ("health_regen_pct", [], 1.0)]),
                ],
                "major": eff("Tái Sinh (Rebirth)", "Rebirth", "major", "Once per fight refuse Down, swap to your second loadout, and heal 50% of max health."),
                "minors": [
                    eff("Lột Xác (Shed the Old)", "Shed the Old", "minor", "When reborn, cleanse every debuff and curse on you."),
                    eff("Lực Hài Nhi (Infant Strength)", "Infant Strength", "minor", "For 5 s after Rebirth, your hits deal L5 +30."),
                ],
            },
            {
                "id": "vang_sinh", "name": "Vãng Sinh", "gloss": "Passage",
                "small_name": "Vãng Sinh Khí", "small": [("soul_res_pct", [], 1.0), ("attack_pct", ["soul"], 1.0)],
                "notables": [
                    ("Đò Hồn (Ferry of Souls)", [("soul_res_pct", [], 2.0)]),
                    ("Chuông Tiễn (Passing Bell)", [("attack_pct", ["soul"], 2.0)]),
                    ("Đèn Dẫn (Guiding Lamp)", [("than_thuc_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": eff("Tiễn Đưa (Send On)", "Send On", "major", "Your Soul hits gain +1% x_soul per 2 pp of foe health below 50% (cap +25%)."),
                "minors": [
                    eff("Tĩnh Độ (Calm Passage)", "Calm Passage", "minor", "Your Soul lockout is 0.2 s shorter."),
                    eff("Siêu Thoát (Released)", "Released", "minor", "Ghost and undead foes take 20% more damage from you."),
                ],
            },
            {
                "id": "luc_dao", "name": "Lục Đạo", "gloss": "The Six Paths",
                "small_name": "Lục Đạo Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Lục Môn (Six Gates)", [("attack_pct", [], 2.0)]),
                    ("Hành Giả (Path Walker)", [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                    ("Pháp Luân (Karma Wheel)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Lục Đạo Hành (Walk All Six)", "Walk All Six", "major", "Each Path visited this fight leaves 30% of its bonus behind for the rest of the fight."),
                "minors": [
                    eff("Đạo Tu La (Asura's Path)", "Asura's Path", "minor", "While on the Asura Path, your crits apply 2 Bleed stacks."),
                    eff("Đạo Địa Ngục (Hell's Path)", "Hell's Path", "minor", "While on the Hell Path, curses on you last 1 pulse less."),
                ],
            },
        ],
        "capstones": [
            cap("tai_sinh", "Tử Tức Môn (Death Is a Door)", "Death Is a Door", "keystone",
                "Rebirth may refuse Down twice, returning to your first loadout on the second.",
                "Your max health is 30% lower."),
            cap("banh_xe", "Thủ Chuyển Luân (Turn the Wheel by Hand)", "Turn the Wheel by Hand", "keystone",
                "Choose the Wheel's Path order before the fight and skip one Path.",
                "The Wheel is locked to turning every 8 s."),
            cap("luc_dao", "Lục Đạo Quy Nhất (Six Paths as One)", "Six Paths as One", "keystone",
                "Walk All Six keeps 50% residue instead of 30%.",
                "The Wheel turns every 9 s."),
            cap("banh_xe", "Vĩnh Hồi (Eternal Return)", "Eternal Return", "keystone",
                "Expired element buff batches return once at half size as the next generating element.",
                "Your element batches last 30% shorter."),
        ],
    },
    # 8. Ma Đạo (43-ma.md)
    {
        "id": "ma",
        "name": "Ma Đạo",
        "title": "Thiên Ma",
        "gloss": "Demon — The Heavenly Demon",
        "summary": "Heart demon as a second casting pool, pre-fight Blood Sacrifices, Chaos Corruption with Sundered/Withering crits, Forbidden Arts, and leeching Demon Body.",
        "category": "rules",
        "accent": "#8C3358",
        "req": {},
        "silhouette": "sil_ma",
        "road_name": "Thiên Ma Lộ",
        "road_spec": [("attack_pct", ["chaos"], 2.0)],
        "start_name": "Kiến Thiên Ma (Glimpse of the Demon)",
        "theme_stats": [
            "art_cost_pct", "attack_pct", "crit_damage_pct", "healing_pct",
            "khi_huyet_pct", "ngo_tinh", "resist_pct", "resist_pen_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "ma_luc", "name": "Ma Lực", "gloss": "Heart Demon Power",
                "small_name": "Ma Lực Khí", "small": [("attack_pct", ["chaos"], 1.2), ("crit_damage_pct", [], 0.8)],
                "notables": [
                    ("Biển Ma (Demon Sea)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Tâm Đen (Black Heart)", [("crit_damage_pct", [], 2.0)]),
                    ("Mạch Ma (Demon Vein)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Ma Lực (Demon Power)", "Demon Power", "major", "Pay art costs with heart demon instead of linh lực (1 heart demon per 1% max linh lực cost)."),
                "minors": [
                    eff("Nuôi Ma (Feed the Demon)", "Feed the Demon", "minor", "Each fight you win adds 5 heart demon."),
                    eff("Hơi Ma (Demon's Breath)", "Demon's Breath", "minor", "While paying in heart demon, your Chaos hits deal L5 +12."),
                ],
            },
            {
                "id": "huyet_te", "name": "Huyết Tế", "gloss": "Blood Sacrifice",
                "small_name": "Huyết Tế Khí", "small": [("khi_huyet_pct", [], 0.9), ("attack_pct", [], 1.1)],
                "notables": [
                    ("Huyết Đàn (Altar of Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tế Phẩm (Offering)", [("attack_pct", [], 2.0)]),
                    ("Khế Ước Đen (Dark Pact)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Huyết Tế (Blood Sacrifice)", "Blood Sacrifice", "major", "Before a foreseen fight, sacrifice 20% health, 3 months lifespan, or a creature for fight-long L5 +25."),
                "minors": [
                    eff("Tế Nhỏ (Small Rite)", "Small Rite", "minor", "A 10% starting health sacrifice grants L5 +12."),
                    eff("Máu Trả (Blood Returns)", "Blood Returns", "minor", "Winning a fight after a sacrifice restores 20% health afterward."),
                ],
            },
            {
                "id": "ma_hoa", "name": "Ma Hóa", "gloss": "Corruption",
                "small_name": "Ma Hóa Khí", "small": [("attack_pct", ["chaos"], 1.2), ("resist_pen_pct", ["chaos"], 0.8)],
                "notables": [
                    ("Ô Nhiễm (Taint)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Mục Tâm (Rot of Heart)", [("resist_pen_pct", ["chaos"], 2.0)]),
                    ("Lan Đen (Black Spread)", [("attack_pct", ["chaos"], 1.0), ("resist_pen_pct", ["chaos"], 1.0)]),
                ],
                "major": eff("Ma Hóa (Corruption)", "Corruption", "major", "Your hits convert 30% to Chaos and your Chaos crits apply Sundered and Withering."),
                "minors": [
                    eff("Uống Ma (Dark Drink)", "Dark Drink", "minor", "Your Chaos hits leech 2% of damage dealt as health."),
                    eff("Lan Mục (Spread the Rot)", "Spread the Rot", "minor", "Chaos hits on a Sundered foe apply 2 Poison stacks for 4 pulses."),
                ],
            },
            {
                "id": "cam_thuat", "name": "Cấm Thuật", "gloss": "Forbidden Arts",
                "small_name": "Cấm Thuật Khí", "small": [("attack_pct", [], 1.1), ("crit_damage_pct", [], 0.9)],
                "notables": [
                    ("Quyển Cấm (Forbidden Scroll)", [("attack_pct", [], 2.0)]),
                    ("Tri Thức Đen (Dark Knowledge)", [("attack_pct", [], 1.0), ("ngo_tinh", [], 1.0)]),
                    ("Chương Phong Ấn (Sealed Chapter)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Cấm Thuật (Forbidden Arts)", "Forbidden Arts", "major", "Forbidden-tagged arts cost 30% less in outside-fight prices and deal L5 +15."),
                "minors": [
                    eff("Tu Lén (Hidden Practice)", "Hidden Practice", "minor", "Forbidden-art use is recorded only if the foe survives."),
                    eff("Đằng Nào Cũng Đọa (Damned Anyway)", "Damned Anyway", "minor", "With 3+ forbidden arts slotted, gain +10% to all damage."),
                ],
            },
            {
                "id": "ma_than", "name": "Ma Thân", "gloss": "Demon Body",
                "small_name": "Ma Thân Khí", "small": [("khi_huyet_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Thịt Ma (Demon Flesh)", [("khi_huyet_pct", [], 2.0)]),
                    ("Da Đói (Hungry Skin)", [("healing_pct", [], 2.0)]),
                    ("Máu Đen (Black Blood)", [("resist_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Ma Thân (Demon Body)", "Demon Body", "major", "Your health regeneration drops to a quarter, but your leech is tripled and also reads ticks."),
                "minors": [
                    eff("Da Ma (Demon Hide)", "Demon Hide", "minor", "Chaos damage taken is reduced by 20%."),
                    eff("Quái Dị (Monstrous)", "Monstrous", "minor", "Take 15% less Chaos and Cold damage, but 20% more Light damage."),
                ],
            },
        ],
        "capstones": [
            cap("ma_luc", "Nhập Ma (Embrace the Demon)", "Embrace the Demon", "keystone",
                "Demon Power costs half the heart demon and never causes qi deviation.",
                "Your heart demon never decays naturally and righteous sects will not trade with you."),
            cap("ma_hoa", "Thiên Ma (Heavenly Demon)", "Heavenly Demon", "keystone",
                "Corruption converts 50% to Chaos and its crits also apply Slackened Soul.",
                "You take 30% more Light damage."),
            cap("huyet_te", "Hậu Trả (The Price Is Paid Later)", "The Price Is Paid Later", "keystone",
                "Blood Sacrifice may take two offerings before a fight.",
                "Every fight you sacrifice in costs 1 extra month of lifespan, win or lose."),
        ],
    },
    # 9. Ngũ Hành Đạo (04-ngu-hanh.md)
    {
        "id": "ngu_hanh",
        "name": "Ngũ Hành Đạo",
        "title": "Ngũ Hành Luân Chuyển",
        "gloss": "Five Phases — The Five Turning",
        "summary": "Generating-cycle art chains, overcoming-cycle buff stripping, five-pile Balance scaling, rotating-element arts, and paired-phase Harmony.",
        "category": "element",
        "accent": "#5EC2A6",
        "req": {"elements_at_least": {"count": 3, "purity": 30}},
        "silhouette": "sil_ngu_hanh",
        "road_name": "Ngũ Hành Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Kiến Ngũ Hành (Glimpse of Five Phases)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "defense_pct", "element_affinity_pct",
            "health_regen_pct", "khi_huyet_pct", "linh_luc_pct",
            "resist_pen_pct", "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "tuong_sinh", "name": "Tương Sinh", "gloss": "Generating Cycle",
                "small_name": "Tương Sinh Khí", "small": [("element_affinity_pct", [], 1.1), ("stack_effect_pct", [], 0.9)],
                "notables": [
                    ("Mẹ Con (Mother and Child)", [("element_affinity_pct", [], 2.0)]),
                    ("Dòng Nuôi (Feeding Flow)", [("stack_duration_pct", [], 2.0)]),
                    ("Gốc Ngũ (Root of Five)", [("khi_huyet_pct", [], 1.0), ("linh_luc_pct", [], 1.0)]),
                ],
                "major": eff("Mẫu Dưỡng Tử (Mother Feeds Child)", "Mother Feeds Child", "major", "Firing an art after its generating element grants L5 +25 and 25% lower cost."),
                "minors": [
                    eff("Luân Hồi Ngũ Khí (The Cycle Turns)", "The Cycle Turns", "minor", "Each art fired grants 2 buff stacks of the next generating element for 6 pulses."),
                    eff("Tử Phản Mẫu (Child Returns)", "Child Returns", "minor", "Firing three arts in generating order within 4 s restores 6% max linh lực."),
                ],
            },
            {
                "id": "tuong_khac", "name": "Tương Khắc", "gloss": "Overcoming Cycle",
                "small_name": "Tương Khắc Khí", "small": [("attack_pct", [], 1.1), ("resist_pen_pct", [], 0.9)],
                "notables": [
                    ("Thủy Diệt Hỏa (Water Quenches)", [("attack_pct", ["cold"], 2.0)]),
                    ("Hỏa Khắc Kim (Fire Melts)", [("attack_pct", ["fire"], 2.0)]),
                    ("Kim Khắc Mộc (Metal Cuts)", [("attack_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Khắc Chế (Overcome)", "Overcome", "major", "Elemental hits strip 2 overcome buff stacks (1/pulse) and deal L5 +3 per stack removed in 3 s (cap +30)."),
                "minors": [
                    eff("Tri Khắc (Know the Enemy)", "Know the Enemy", "minor", "At fight start, your overcoming-element art readies at half cooldown."),
                    eff("Phản Khắc (Turned Against)", "Turned Against", "minor", "Damage from the element overcoming your highest root is dampened 10%."),
                ],
            },
            {
                "id": "quan_binh", "name": "Quân Bình", "gloss": "Balance",
                "small_name": "Quân Bình Khí", "small": [("stack_duration_pct", [], 1.1), ("khi_huyet_pct", [], 0.9)],
                "notables": [
                    ("Ngũ Trụ (Five Pillars)", [("stack_duration_pct", [], 2.0)]),
                    ("Trung Tâm (Steady Centre)", [("defense_pct", [], 2.0)]),
                    ("Ngũ Hòa (Harmony of Five)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Quân Bình (Balance)", "Balance", "major", "Your hits gain L5 +8 per stack in your smallest of the five base-element buff piles (cap +40)."),
                "minors": [
                    eff("Hơi Đều (Even Breath)", "Even Breath", "minor", "While holding buff stacks of all five base elements, regenerate both pools 25% faster."),
                    eff("Lấp Chỗ Trống (Fill the Gap)", "Fill the Gap", "minor", "Each pulse, gain 1 buff stack of your smallest base element."),
                ],
            },
            {
                "id": "luan_chuyen", "name": "Luân Chuyển", "gloss": "Rotation",
                "small_name": "Luân Chuyển Khí", "small": [("art_speed_pct", [], 1.0), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Bánh Ngũ (Wheel of Five)", [("art_speed_pct", [], 2.0)]),
                    ("Sắc Xoay (Turning Colour)", [("element_affinity_pct", [], 2.0)]),
                    ("Rễ Xoay (Spinning Root)", [("stack_effect_pct", [], 2.0)]),
                ],
                "major": eff("Ngũ Hành Luân Chuyển (Five Turning)", "Five Turning", "major", "One chosen art rotates element and damage type through the generating cycle on every firing."),
                "minors": [
                    eff("Đổi Sắc (Colour Change)", "Colour Change", "minor", "Each element rotation grants 3 buff stacks of the new element."),
                    eff("Trọn Vòng (Full Turn)", "Full Turn", "minor", "Every 5th firing of a rotating art deals L5 +40."),
                ],
            },
            {
                "id": "hoa_hop", "name": "Hòa Hợp", "gloss": "Harmony",
                "small_name": "Hòa Hợp Khí", "small": [("stack_effect_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Rễ Đôi (Paired Roots)", [("stack_effect_pct", [], 2.0)]),
                    ("Hỏa Thổ (Fire and Earth)", [("attack_pct", ["fire"], 1.0), ("attack_pct", ["force"], 1.0)]),
                    ("Kim Thủy (Metal and Water)", [("attack_pct", ["physical"], 1.0), ("attack_pct", ["cold"], 1.0)]),
                ],
                "major": eff("Hòa Hợp (Harmony)", "Harmony", "major", "Generating pairs of element buff stacks each count 25% stronger while both are held."),
                "minors": [
                    eff("Song Hợp (Two as One)", "Two as One", "minor", "Dual-element arts grant buff stacks of both elements."),
                    eff("Linh Căn Hòa (Harmonious Root)", "Harmonious Root", "minor", "Your lowest-purity element counts +10 purity for stack effects."),
                ],
            },
        ],
        "capstones": [
            cap("quan_binh", "Ngũ Hành Hợp Nhất (All Five Turn as One)", "All Five Turn as One", "keystone",
                "Every art grants 1 buff stack of its child element and the next art always counts as its child.",
                "Your stacks of any single element cannot exceed 12."),
            cap("tuong_sinh", "Luân Bất Tận (The Wheel Without End)", "The Wheel Without End", "keystone",
                "Mother Feeds Child triggers if the generating element fired within 4 s regardless of arts between.",
                "Consecutive arts of the same element cost 50% more."),
            cap("tuong_khac", "Khắc Thiên (Overcoming Heaven)", "Overcoming Heaven", "keystone",
                "Overcome strips 5 stacks and grants you 5 buff stacks of your overcoming element.",
                "Your arts cannot apply debuff stacks."),
            cap("luan_chuyen", "Ngũ Hành Thể (Five Phases Body)", "Five Phases Body", "keystone",
                "Five Turning rotation applies to every art you slot.",
                "You may slot at most 3 arts."),
        ],
    },
    # 10. Nho Đạo (78-nho.md)
    {
        "id": "nho",
        "name": "Nho Đạo",
        "title": "Hạo Nhiên",
        "gloss": "Confucianism — Vast Righteousness",
        "summary": "Righteousness-fueled Light and Force, pre-inscribed Calligraphy arts, foreseen-duel Rites, scholarly Learning, and timing-delaying Words of Power.",
        "category": "arts",
        "accent": "#D9C27E",
        "req": {},
        "silhouette": "sil_nho",
        "road_name": "Hạo Nhiên Lộ",
        "road_spec": [("ngo_tinh", [], 2.0)],
        "start_name": "Kiến Hạo Nhiên (Glimpse of Righteousness)",
        "theme_stats": [
            "art_cost_pct", "attack_pct", "defense_pct", "ngo_tinh",
            "soul_res_pct", "status_duration_pct", "status_resist_pct",
            "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "chinh_khi", "name": "Chính Khí", "gloss": "Righteous Qi",
                "small_name": "Chính Khí Ý", "small": [("attack_pct", ["light"], 1.0), ("attack_pct", ["force"], 1.0)],
                "notables": [
                    ("Khí Ngay (Upright Qi)", [("attack_pct", ["light"], 2.0)]),
                    ("Không Cong (Unbending)", [("attack_pct", ["force"], 2.0)]),
                    ("Lương Tâm (Pure Conscience)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Hạo Nhiên Chính Khí (Vast Righteousness)", "Vast Righteousness", "major", "Righteousness (0-100) gained in just fights grants Light and Force hits L5 +1 per 4 points."),
                "minors": [
                    eff("Chính Danh (Just Cause)", "Just Cause", "minor", "Deal +10% damage in fights where the foe struck first."),
                    eff("Làm Nhục Kẻ Ác (Shame the Wicked)", "Shame the Wicked", "minor", "Demonic foes deal 10% less damage to you."),
                ],
            },
            {
                "id": "thu_phap", "name": "Thư Pháp", "gloss": "Calligraphy",
                "small_name": "Thư Pháp Khí", "small": [("attack_pct", [], 1.1), ("art_cost_pct", [], 0.9)],
                "notables": [
                    ("Bút Sắt (Iron Brush)", [("attack_pct", [], 2.0)]),
                    ("Chữ Thảo (Flowing Script)", [("art_cost_pct", [], 2.0)]),
                    ("Chữ Triện (Seal Script)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Văn Chiêu (Written Art)", "Written Art", "major", "Inscribe one art before a foreseen fight for +10% damage per season inscribed (cap +30%)."),
                "minors": [
                    eff("Chữ Luyện (Practised Character)", "Practised Character", "minor", "Your inscribed art's first firing comes 1 s sooner."),
                    eff("Mực Trên Lưỡi (Ink on the Blade)", "Ink on the Blade", "minor", "Your inscribed art applies Exposed on its first hit."),
                ],
            },
            {
                "id": "le", "name": "Lễ", "gloss": "Rites",
                "small_name": "Lễ Nghi Khí", "small": [("defense_pct", [], 1.1), ("status_resist_pct", [], 0.9)],
                "notables": [
                    ("Vái Đúng (Proper Bow)", [("defense_pct", [], 2.0)]),
                    ("Trật Tự (Order)", [("status_resist_pct", [], 2.0)]),
                    ("Chuông Đền (Temple Bell)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Lễ Chiến (The Rite of Combat)", "The Rite of Combat", "major", "In foreseen duels and challenges, gain +10% damage and +10% resistance for the fight."),
                "minors": [
                    eff("Lễ Độ (Courtesy)", "Courtesy", "minor", "Decline NPC challenge duels without losing renown."),
                    eff("Trật Tự Giữa Hỗn Loạn (Order in Chaos)", "Order in Chaos", "minor", "In ambush fights, curses on you last 1 pulse less."),
                ],
            },
            {
                "id": "hoc", "name": "Học", "gloss": "Learning",
                "small_name": "Học Đạo Khí", "small": [("ngo_tinh", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Vạn Quyển Sách (Ten Thousand Books)", [("ngo_tinh", [], 2.0)]),
                    ("Học Lặng (Calm Study)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Thư Viện (Library)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Học Vô Bờ Bến (Learning Without End)", "Learning Without End", "major", "Gain +5% comprehension per other Dao held (cap +15%)."),
                "minors": [
                    eff("Cần Cù (Diligent)", "Diligent", "minor", "Seclusion cultivation progress +3%."),
                    eff("Đọc Rộng (Read Widely)", "Read Widely", "minor", "Learn techniques one tier above your sect rank via quest."),
                ],
            },
            {
                "id": "ngon_linh", "name": "Ngôn Linh", "gloss": "Words of Power",
                "small_name": "Ngôn Linh Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["force"], 1.0)],
                "notables": [
                    ("Giọng Lệnh (Commanding Voice)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Lời Nặng (Weighty Words)", [("attack_pct", ["force"], 2.0)]),
                    ("Chiếu (Edict)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Hiệu Lệnh (Command)", "Command", "major", "Every 12 s, speak a Command that delays the foe's next ready art by up to 2 s."),
                "minors": [
                    eff("Dừng (Halt)", "Halt", "minor", "Your first Command fires at 3 s."),
                    eff("Bịt Miệng Kẻ Bất Nghĩa (Silence the Unjust)", "Silence the Unjust", "minor", "Your Silence lasts 1 pulse longer against demonic foes."),
                ],
            },
        ],
        "capstones": [
            cap("thu_phap", "Bút Sắc Hơn Kiếm (The Pen Cuts Deeper)", "The Pen Cuts Deeper", "keystone",
                "Written Art may inscribe 2 arts with a +50% cap.",
                "Your non-inscribed arts deal 20% less (L2 -20)."),
            cap("chinh_khi", "Hạo Nhiên (Boundless Righteousness)", "Boundless Righteousness", "keystone",
                "Vast Righteousness grants L5 +1 per 2 Righteousness points.",
                "Each unjust fight costs 20 Righteousness."),
            cap("ngon_linh", "Ngôn Xuất Pháp Tùy (Words Bind Heaven)", "Words Bind Heaven", "keystone",
                "Command triggers every 8 s instead of 12 s.",
                "Your hits deal 25% less (L2 -25)."),
        ],
    },
    # 11. Phân Thân Đạo (76-phan-than.md)
    {
        "id": "phan_than",
        "name": "Phân Thân Đạo",
        "title": "Nhất Khí Hóa Tam",
        "gloss": "Clones — One Breath, Three Bodies",
        "summary": "Art-copying Clone companions, blow-splitting Mirror Images, home-cultivating Avatars, separate Soul-lockout Shared Minds, and Many Hands extra slots.",
        "category": "companion",
        "accent": "#7BA8D9",
        "req": {},
        "silhouette": "sil_phan_than",
        "road_name": "Phân Thân Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Kiến Phân Thân (Glimpse of Clones)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "companion_power_pct",
            "cultivation_speed_pct", "evade_pct", "khi_huyet_pct", "linh_luc_pct",
            "linh_luc_regen_pct", "ngo_tinh", "soul_res_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "phan_than_f", "name": "Phân Thân", "gloss": "Split Self",
                "small_name": "Phân Thân Khí", "small": [("companion_power_pct", [], 1.1), ("than_thuc_pct", [], 0.9)],
                "notables": [
                    ("Bản Thể Thứ Hai (Second Self)", [("companion_power_pct", [], 2.0)]),
                    ("Chia Hơi (Split Breath)", [("than_thuc_pct", [], 2.0)]),
                    ("Cùng Huyết (Same Blood)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Phân Thân Thuật (Split Self)", "Split Self", "major", "Summon a Clone companion that copies your first damaging art at 1.5x cooldown with no cost."),
                "minors": [
                    eff("Phân Nhanh (Quick Split)", "Quick Split", "minor", "Your Clone's first firing arrives at half cooldown."),
                    eff("Hoán Thân (Clone Swap)", "Clone Swap", "minor", "Once per fight, redirect an incoming hit onto your Clone."),
                ],
            },
            {
                "id": "kinh_anh", "name": "Kính Ảnh", "gloss": "Mirror Images",
                "small_name": "Kính Ảnh Khí", "small": [("evade_pct", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Nhiều Gương (Many Mirrors)", [("evade_pct", [], 2.0)]),
                    ("Tâm Ảnh (Image Mind)", [("than_thuc_pct", [], 2.0)]),
                    ("Thân Kính (Glass Body)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Phân Kích (Split the Blow)", "Split the Blow", "major", "While holding Mirror Images (start 3, regrow every 6 s), 25% of each incoming hit splits away harmlessly."),
                "minors": [
                    eff("Ảnh Đầu (Image Start)", "Image Start", "minor", "Start each fight with 1 extra Mirror Image."),
                    eff("Ảnh Vỡ (Shattered Image)", "Shattered Image", "minor", "When an Image is lost, gain +5 pp evade for 1 pulse."),
                ],
            },
            {
                "id": "hoa_than", "name": "Hóa Thân", "gloss": "Avatar Body",
                "small_name": "Hóa Thân Khí", "small": [("linh_luc_pct", [], 1.2), ("linh_luc_regen_pct", [], 0.8)],
                "notables": [
                    # Single cultivation_speed_pct notable: 16 W / 2.2 = 7.2% <= 10.0% cap
                    ("Ghế Thứ Hai (Second Seat)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Hồ Sâu (Deep Pool)", [("linh_luc_pct", [], 2.0)]),
                    ("Hai Đường (Two Paths)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Hóa Thân (Avatar)", "Avatar", "major", "An Avatar cultivates at home while you travel, granting 30% seclusion progress during travel seasons."),
                "minors": [
                    eff("Thân Canh (Avatar Watch)", "Avatar Watch", "minor", "Your Avatar guards your cave abode against events."),
                    eff("Đổi Về (Swap Home)", "Swap Home", "minor", "Once a year, swap places with your Avatar to return home instantly."),
                ],
            },
            {
                "id": "dong_tam", "name": "Đồng Tâm", "gloss": "Shared Mind",
                "small_name": "Đồng Tâm Ý", "small": [("than_thuc_pct", [], 1.0), ("attack_pct", ["soul"], 1.0)],
                "notables": [
                    ("Một Tâm (One Mind)", [("than_thuc_pct", [], 2.0)]),
                    ("Ý Đôi (Twin Thought)", [("attack_pct", ["soul"], 2.0)]),
                    ("Tâm Vọng (Echo Mind)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Đồng Tâm (Shared Mind)", "Shared Mind", "major", "If your first damaging art is a Soul art, your Clone's copy uses its own separate Soul lockout."),
                "minors": [
                    eff("Cùng Nhìn (Shared Sight)", "Shared Sight", "minor", "Every 4th Clone hit inflicts Slackened Soul."),
                    eff("Liên Tâm (Mind Link)", "Mind Link", "minor", "Your Clone's power share rises by +3%."),
                ],
            },
            {
                "id": "thien_thu", "name": "Thiên Thủ Phân Thân", "gloss": "Many Hands",
                "small_name": "Thiên Thủ Khí", "small": [("art_speed_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tay Thêm (Extra Arm)", [("art_speed_pct", [], 2.0)]),
                    ("Bách Thủ (Hundred Hands)", [("attack_pct", [], 2.0)]),
                    ("Kẻ Tung Hứng (Juggler)", [("art_cost_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Thủ (Many Hands)", "Many Hands", "major", "Gain +1 art slot (rare one-off bonus slot)."),
                "minors": [
                    eff("Khéo Tay (Handy)", "Handy", "minor", "Your slot-4+ arts cost 10% less."),
                    eff("Mọi Tay (All Hands)", "All Hands", "minor", "When all art slots are filled, gain +5% art speed."),
                ],
            },
        ],
        "capstones": [
            cap("phan_than_f", "Nhất Khí Hóa Tam Thanh (There Are Three of You)", "There Are Three of You", "keystone",
                "Maintain 2 Clones copying your first two damaging arts within the shared companion cap.",
                "You cannot attach any other companion, and your max health is 20% lower."),
            cap("kinh_anh", "Kính Điện (Hall of Mirrors)", "Hall of Mirrors", "keystone",
                "Split the Blow redirects 40% of each hit and Images regrow every 4 s.",
                "Your hits deal 20% less (L2 -20)."),
            cap("hoa_than", "Hóa Thân Hành Thế (The Avatar Walks)", "The Avatar Walks", "keystone",
                "Your Avatar holds a fifth Dao glimpse of its own.",
                "Your Avatar's Dao counts at 50% for stat lines."),
        ],
    },
    # 12. Thần Đạo (94-than.md)
    {
        "id": "than",
        "name": "Thần Đạo",
        "title": "Hương Hỏa Thành Thần",
        "gloss": "Divinity — A God Made of Incense Smoke",
        "summary": "Shrine-harvested Incense offerings, Divine Tablet pre-fight power, Holy Ground wards, renown-scaled Divine Majesty, and answering mortal prayers.",
        "category": "life",
        "accent": "#F0C66B",
        "req": {},
        "silhouette": "sil_than",
        "road_name": "Hương Hỏa Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Kiến Thần Vị (Glimpse of Divinity)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "dao_tam", "defense_pct",
            "formation_power_pct", "khi_huyet_pct", "khi_van", "soul_res_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "than_vi", "name": "Thần Vị", "gloss": "Divine Tablet",
                "small_name": "Thần Vị Khí", "small": [("soul_res_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Bài Vị (Spirit Tablet)", [("soul_res_pct", [], 2.0)]),
                    ("Bàn Thờ (Altar)", [("defense_pct", [], 2.0)]),
                    ("Ấn Khắc (Carved Seal)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Thắp Hương (Burn Incense Before the Tablet)", "Burn Incense Before the Tablet", "major", "Before a foreseen fight, spend Incense for L5 +5 per 10 Incense (cap +40)."),
                "minors": [
                    eff("Lễ Mọn (Small Offering)", "Small Offering", "minor", "Start each fight with a body shield of 3% max health per shrine owned (cap 15%)."),
                    eff("Danh Được Nhớ (Name Remembered)", "Name Remembered", "minor", "Your renown decays half as fast."),
                ],
            },
            {
                "id": "huong_hoa", "name": "Hương Hỏa", "gloss": "Incense",
                "small_name": "Hương Hỏa Khí", "small": [("dao_tam", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Khói Dày (Thick Smoke)", [("dao_tam", [], 2.0)]),
                    ("Nhiều Bàn Thờ (Many Altars)", [("co_duyen_pct", [], 2.0)]),
                    ("Điện Thơm (Fragrant Hall)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Hương Hỏa Miếu (Incense from Shrines)", "Incense from Shrines", "major", "Each shrine you own generates seasonal Incense scaled by regional population."),
                "minors": [
                    eff("Hội Chùa (Temple Fair)", "Temple Fair", "minor", "Festival months double shrine Incense output."),
                    eff("Cúng Phẩm (Offerings)", "Offerings", "minor", "Incense may be spent as spirit stones at a modest rate."),
                ],
            },
            {
                "id": "mieu", "name": "Miếu", "gloss": "Shrines",
                "small_name": "Miếu Vũ Khí", "small": [("formation_power_pct", [], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Miếu Bên Đường (Roadside Shrine)", [("formation_power_pct", [], 2.0)]),
                    ("Đền Đá (Stone Temple)", [("defense_pct", [], 2.0)]),
                    ("Thần Giữ Cổng (Gate Guardian)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Thánh Địa (Holy Ground)", "Holy Ground", "major", "Fights in regions with your shrines count as home ground and grant +15% ward strength."),
                "minors": [
                    eff("Lập Miếu (Build a Shrine)", "Build a Shrine", "minor", "Build a shrine in any region where you have completed a quest."),
                    eff("Hộ Miếu (Shrine Ward)", "Shrine Ward", "minor", "NPC events below your realm cannot desecrate your shrines."),
                ],
            },
            {
                "id": "than_uy", "name": "Thần Uy", "gloss": "Divine Majesty",
                "small_name": "Thần Uy Khí", "small": [("status_resist_pct", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Kính Sợ (Awe)", [("status_resist_pct", [], 2.0)]),
                    ("Thánh Uy (Holy Presence)", [("soul_res_pct", [], 2.0)]),
                    ("Đội Mũ Thần (Crowned)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Thần Uy (Divine Majesty)", "Divine Majesty", "major", "Gain +5 pp evade plus +1 pp per 1,000 renown (cap +10 pp)."),
                "minors": [
                    eff("Quỳ (Kneel)", "Kneel", "minor", "Foes two realms below you have their first art delayed 2 s."),
                    eff("Mặt Thần Dữ (Terrible Face)", "Terrible Face", "minor", "Foe Wind and Thunder buff stacks grow 25% slower."),
                ],
            },
            {
                "id": "hien_linh", "name": "Hiển Linh", "gloss": "Manifestation",
                "small_name": "Hiển Linh Khí", "small": [("khi_van", [], 1.0), ("attack_pct", ["light"], 1.0)],
                "notables": [
                    ("Lời Cầu Được Đáp (Answered Prayer)", [("khi_van", [], 2.0)]),
                    ("Phép Lạ (Miracle)", [("attack_pct", ["light"], 2.0)]),
                    ("Ban Phúc (Blessing)", [("co_duyen_pct", [], 2.0)]),
                ],
                "major": eff("Hiển Linh (Answer Prayers)", "Answer Prayers", "major", "Answer mortal prayer events to earn Incense and renown; ignoring them loses Incense."),
                "minors": [
                    eff("Phép Nhỏ (Small Miracle)", "Small Miracle", "minor", "Once a season heal a mortal NPC's sickness for +20 Incense."),
                    eff("Thần Quang (Divine Light)", "Divine Light", "minor", "Your Light hits deal +10% damage on holy ground."),
                ],
            },
        ],
        "capstones": [
            cap("than_vi", "Hương Hỏa Thần Lực (Worshipped, Therefore Mighty)", "Worshipped, Therefore Mighty", "keystone",
                "Burn Incense's cap rises to L5 +60 and also grants +1% max health per 10 Incense.",
                "Without Incense spent, your hits deal 25% less (L2 -25)."),
            cap("mieu", "Thổ Thần (A God of This Land)", "A God of This Land", "keystone",
                "Holy Ground extends to neighbouring regions as well.",
                "Outside regions with your shrines, your wards are 20% weaker."),
            cap("huong_hoa", "Tín Bất Diệt (The Faith Never Fades)", "The Faith Never Fades", "keystone",
                "Incense never decays and shrines produce 50% more.",
                "You cannot leave regions containing your shrines for more than a year at a time."),
        ],
    },
    # 13. Vô Cực Đạo (08-vo-cuc.md)
    {
        "id": "vo_cuc",
        "name": "Vô Cực Đạo",
        "title": "Vô Cực Sinh Thái Cực",
        "gloss": "The Limitless — Giving Birth to Taiji",
        "summary": "Unbounded per-second Boundless growth, Formless curse immunity, layer-unifying Return to One, empty-pool Emptiness power, and First Breath openers.",
        "category": "heaven",
        "accent": "#7F8FA6",
        "req": {},
        "silhouette": "sil_vo_cuc",
        "road_name": "Vô Cực Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Vô Cực (Glimpse of the Limitless)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "crit_chance_pct",
            "crit_damage_pct", "defense_pct", "evade_pct", "khi_huyet_pct",
            "linh_luc_pct", "ngo_tinh", "stack_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "vo_tuong", "name": "Vô Tướng", "gloss": "Formless",
                "small_name": "Vô Tướng Khí", "small": [("defense_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Vô Diện (No Face)", [("defense_pct", [], 2.0)]),
                    ("Hộ Vô Hình (Shapeless Guard)", [("evade_pct", [], 2.0)]),
                    ("Vô Dấu (No Mark)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Vô Tướng (Formless)", "Formless", "major", "Tag-named Silence and type-named Sundered cannot be placed on you, and Exposed on you is halved."),
                "minors": [
                    eff("Vô Đích (No Target)", "No Target", "minor", "The foe's first art each fight is evaded for certain."),
                    eff("Hình Trống (Empty Shape)", "Empty Shape", "minor", "Exposed and Sundered on you last 1 pulse less."),
                ],
            },
            {
                "id": "vo_han", "name": "Vô Hạn", "gloss": "Unbounded",
                "small_name": "Vô Hạn Khí", "small": [("attack_pct", [], 1.1), ("stack_duration_pct", [], 0.9)],
                "notables": [
                    ("Vô Tận (Without End)", [("attack_pct", [], 2.0)]),
                    ("Mãi Lên (Ever Rising)", [("stack_duration_pct", [], 2.0)]),
                    ("Trời Vô Biên (Endless Sky)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Vô Hạn (Unbounded)", "Unbounded", "major", "Gain 1 Boundless stack every second of the fight (no cap): L5 +1 per stack."),
                "minors": [
                    eff("Hạt Sớm (Early Seed)", "Early Seed", "minor", "Start each fight with 8 Boundless stacks."),
                    eff("Vượt Hạn (Past the Limit)", "Past the Limit", "minor", "Once L5 hits its cap, further Boundless stacks add +0.5% crit damage each."),
                ],
            },
            {
                "id": "quy_nhat", "name": "Quy Nhất", "gloss": "Return to One",
                "small_name": "Quy Nhất Khí", "small": [("attack_pct", [], 1.1), ("khi_huyet_pct", [], 0.9)],
                "notables": [
                    ("Nhất Căn (One Root)", [("attack_pct", [], 2.0)]),
                    ("Nhất Khí Quy (One Breath)", [("khi_huyet_pct", [], 2.0)]),
                    ("Trung (Centre)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Pháp Quy Nhất (Return to One)", "Return to One", "major", "Gain L5 equal to 25% of your highest layer among L2 and L4 (cap +25) while unbalanced."),
                "minors": [
                    eff("Nhất Tức (Single Breath)", "Single Breath", "minor", "While all slotted arts share one element, your arts cost 15% less."),
                    eff("Nhất Lộ (One Path)", "One Path", "minor", "While holding only this Dao, gain +10% to all stat lines in it."),
                ],
            },
            {
                "id": "hu_vo", "name": "Hư Vô", "gloss": "Emptiness",
                "small_name": "Hư Vô Khí", "small": [("linh_luc_pct", [], 1.1), ("art_cost_pct", [], 0.9)],
                "notables": [
                    ("Biển Hư (Void Sea)", [("linh_luc_pct", [], 2.0)]),
                    ("Bát Rỗng (Empty Bowl)", [("art_cost_pct", [], 2.0)]),
                    ("Trống Rỗng (Hollow)", [("evade_pct", [], 2.0)]),
                ],
                "major": eff("Không Tức Thị Sắc (Emptiness Is Form)", "Emptiness Is Form", "major", "Your hits gain L5 +1 per 2% of your max linh lực missing (cap +30)."),
                "minors": [
                    eff("Bình Trống (Empty Vessel)", "Empty Vessel", "minor", "While below 20% linh lực, your art costs are halved."),
                    eff("Hộ Hư (Void Ward)", "Void Ward", "minor", "Your ward shields are 20% stronger while below 30% linh lực."),
                ],
            },
            {
                "id": "so_thuy", "name": "Sơ Thủy", "gloss": "The First Breath",
                "small_name": "Sơ Thủy Khí", "small": [("attack_pct", [], 1.1), ("crit_chance_pct", [], 0.9)],
                "notables": [
                    ("Khởi Nguyên (Origin)", [("attack_pct", [], 2.0)]),
                    ("Ánh Đầu Trời (First Light of Heaven)", [("crit_chance_pct", [], 2.0)]),
                    ("Khoảnh Khắc Đầu (Seed Moment)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": eff("Sơ Tức (The First Breath)", "The First Breath", "major", "The first firing of each art in a fight deals L5 +40."),
                "minors": [
                    eff("Khởi Đầu (Beginning)", "Beginning", "minor", "Your first art each fight fires at 1 s."),
                    eff("Tiền Thái Cực (Before Taiji)", "Before Taiji", "minor", "Your first art hit each fight gains 50% ward-shield bypass."),
                ],
            },
        ],
        "capstones": [
            cap("vo_han", "Vô Cực (Beyond Limit)", "Beyond Limit", "keystone",
                "Unbounded grants 2 Boundless stacks per second after 20 s.",
                "Your hits deal 30% less for the first 15 s (L2 -30)."),
            cap("quy_nhat", "Vô Cực Sinh Thái Cực (Limitless Births Taiji)", "Limitless Births Taiji", "keystone",
                "Raise your lowest layer among L2 and L4 to your second-highest layer's points.",
                "Your L1 (increased) bonuses count at half."),
            cap("hu_vo", "Đại Hư (The Great Void)", "The Great Void", "keystone",
                "Emptiness Is Form grants L5 +1 per 1% missing linh lực (cap +70).",
                "Your linh lực regeneration is 0."),
            cap("vo_tuong", "Vô Tướng Chi Tướng (The Formless Form)", "The Formless Form", "keystone",
                "You are immune to every curse for the first 10 s of each fight.",
                "Your own tag-scoped modifiers count at half."),
        ],
    },
    # 14. Vũ Đạo (58-vu-dance.md)
    {
        "id": "vu_dance",
        "name": "Vũ Đạo",
        "title": "Nghê Thường",
        "gloss": "Dance — The Rainbow Robe",
        "summary": "Pulse-timed On the Beat strikes, alternating-art Spin streaks, evade-refunding Grace, evasive Sword Dance, and varied Never the Same Dance combos.",
        "category": "arts",
        "accent": "#E88AB5",
        "req": {},
        "silhouette": "sil_vu_dance",
        "road_name": "Nghê Thường Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Nghê Thường (Glimpse of Dance)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "crit_chance_pct",
            "crit_damage_pct", "element_affinity_pct", "escape_pct", "evade_pct",
            "health_regen_pct", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "tiet_tau", "name": "Tiết Tấu", "gloss": "Rhythm",
                "small_name": "Tiết Tấu Khí", "small": [("art_speed_pct", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Nhịp Đều (Steady Beat)", [("art_speed_pct", [], 2.0)]),
                    ("Trống Lòng (Drum in the Heart)", [("crit_chance_pct", [], 2.0)]),
                    ("Phách Mạnh (Downbeat)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Hợp Tiết (On the Beat)", "On the Beat", "major", "Art hits landing on a pulse beat deal L5 +60."),
                "minors": [
                    eff("Giữ Nhịp (Keep Time)", "Keep Time", "minor", "Art cooldowns within 5% of a pulse multiple snap to the pulse."),
                    eff("Nghịch Phách (Syncopation)", "Syncopation", "minor", "Off-beat hits apply 1 Wind debuff stack for 4 pulses."),
                ],
            },
            {
                "id": "xoay", "name": "Xoay", "gloss": "Spin",
                "small_name": "Toàn Vũ Khí", "small": [("attack_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Tay Áo Xoay (Whirling Sleeves)", [("attack_pct", [], 2.0)]),
                    ("Vạt Cầu Vồng (Rainbow Hem)", [("element_affinity_pct", [], 2.0)]),
                    ("Trục Vững (Centre Held)", [("khi_huyet_pct", [], 1.0), ("attack_pct", [], 1.0)]),
                ],
                "major": eff("Toàn (Spin)", "Spin", "major", "Alternating art form or element grants 1 Spin (cap 10, decays 1/s): L5 +3 per Spin."),
                "minors": [
                    eff("Xoay Né (Turn Away)", "Turn Away", "minor", "Each Spin grants +0.5 pp evade."),
                    eff("Thất Sắc (Seven Colours)", "Seven Colours", "minor", "With 4+ element arts slotted, your element stacks last 1 pulse longer."),
                ],
            },
            {
                "id": "uyen_chuyen", "name": "Uyển Chuyển", "gloss": "Grace",
                "small_name": "Uyển Chuyển Khí", "small": [("evade_pct", [], 1.1), ("health_regen_pct", [], 0.9)],
                "notables": [
                    ("Eo Liễu (Willow Waist)", [("evade_pct", [], 2.0)]),
                    ("Chân Nhẹ (Light Foot)", [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                    ("Đáp Êm (Soft Landing)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Uyển Chuyển (Grace)", "Grace", "major", "Each art fired grants +1 pp evade for 3 s (cap +10); evading refunds 10% of your last art's cost."),
                "minors": [
                    eff("Cúi Xoay (Bow and Turn)", "Bow and Turn", "minor", "Evade the first critical hit aimed at you each fight."),
                    eff("Lụa Bay (Trailing Silk)", "Trailing Silk", "minor", "While you have evaded in the last 2 s, regenerate 50% faster."),
                ],
            },
            {
                "id": "kiem_vu", "name": "Kiếm Vũ", "gloss": "Sword Dance",
                "small_name": "Kiếm Vũ Khí", "small": [("attack_pct", ["sword"], 1.1), ("evade_pct", [], 0.9)],
                "notables": [
                    ("Kiếm Múa (Dancing Blade)", [("attack_pct", ["sword"], 2.0)]),
                    ("Chém Xoay (Twirl Cut)", [("crit_chance_pct", ["sword"], 2.0)]),
                    ("Quạt Kiếm (Fan of Blades)", [("art_speed_pct", ["sword"], 2.0)]),
                ],
                "major": eff("Kiếm Vũ (Sword Dance)", "Sword Dance", "major", "When you evade, advance your next sword art timer by 0.5 s and empower it with L5 +15."),
                "minors": [
                    eff("Múa Hoa (Flourish)", "Flourish", "minor", "Your sword crits grant 2 Spin."),
                    eff("Lưỡi Lụa (Ribbon Edge)", "Ribbon Edge", "minor", "Your sword hits apply 1 Wind debuff stack for 4 pulses."),
                ],
            },
            {
                "id": "bien_tau", "name": "Biến Tấu", "gloss": "Variation",
                "small_name": "Biến Tấu Khí", "small": [("art_cost_pct", [], 0.9), ("attack_pct", [], 1.1)],
                "notables": [
                    ("Ứng Tác (Improvise)", [("art_cost_pct", [], 2.0)]),
                    ("Chủ Đề (Theme and Variation)", [("attack_pct", [], 2.0)]),
                    ("Diễn Lại (Encore Note)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Bất Trùng (Never the Same Dance)", "Never the Same Dance", "major", "Your arts gain L5 +5 per distinct art fired in the last 8 s (cap +30)."),
                "minors": [
                    eff("Tái Diễn (Encore)", "Encore", "minor", "Once per fight after every slotted art has fired, your next art costs nothing."),
                    eff("Biến Khúc (Variation)", "Variation", "minor", "Firing the same art twice in a row costs 25% more, rewarding variety."),
                ],
            },
        ],
        "capstones": [
            cap("tiet_tau", "Chiến Như Vũ (The Fight Is a Dance)", "The Fight Is a Dance", "keystone",
                "On the Beat triggers on any art hit within 50 ms of a pulse.",
                "Your off-beat art hits deal 20% less (L2 -20)."),
            cap("xoay", "Nghê Thường (Rainbow Robe)", "Rainbow Robe", "keystone",
                "Spin's cap rises to 20 and it does not decay while you keep alternating.",
                "Two arts of the same form and element cannot both be slotted."),
            cap("uyen_chuyen", "Vũ Lông (Feather Dance)", "Feather Dance", "keystone",
                "Grace's evade bonus may exceed evade_cap by +5 pp.",
                "Your max health is 25% lower."),
        ],
    },
    # 15. Xạ Đạo (55-xa.md)
    {
        "id": "xa",
        "name": "Xạ Đạo",
        "title": "Xạ Nhật",
        "gloss": "Archery — Shooting the Suns",
        "summary": "Guard-held Full Draw slow arrows, multi-hit Rain of Arrows volleys, spare-accuracy Hawk's Eye crits, thần thức-paid Spirit Arrows, and creature Tracking.",
        "category": "arms",
        "accent": "#8AB56E",
        "req": {},
        "silhouette": "sil_xa",
        "road_name": "Xạ Nhật Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Kiến Xạ Nhật (Glimpse of the Bow)",
        "theme_stats": [
            "accuracy_pct", "art_cost_pct", "art_speed_pct", "attack_pct",
            "co_duyen_pct", "crit_chance_pct", "crit_damage_pct", "mission_income_pct",
            "pierce_pct", "resist_pen_pct", "soul_res_pct", "than_thuc_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "vien_xa", "name": "Viễn Xạ", "gloss": "Long Shot",
                "small_name": "Viễn Xạ Khí", "small": [("attack_pct", ["bow"], 1.1), ("crit_damage_pct", ["bow"], 0.9)],
                "notables": [
                    ("Kéo Nặng (Heavy Draw)", [("attack_pct", ["bow"], 2.0)]),
                    ("Đích Xa (Far Mark)", [("crit_damage_pct", ["bow"], 2.0)]),
                    ("Lực Xạ Nhật (Sun-Shooter's Pull)", [("resist_pen_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Mãn Cung (Full Draw)", "Full Draw", "major", "A slow bow art held ready by its guard gains L5 +5 per second held (cap +40) for its next firing."),
                "minors": [
                    eff("Ngắm Lâu (Patient Aim)", "Patient Aim", "minor", "Your slow bow arts cannot be evaded."),
                    eff("Buông Dây (Loosed)", "Loosed", "minor", "After firing a slow bow art, your basic attack deals L5 +20 for 3 s."),
                ],
            },
            {
                "id": "tien_vu", "name": "Tiễn Vũ", "gloss": "Rain of Arrows",
                "small_name": "Tiễn Vũ Khí", "small": [("art_speed_pct", ["bow"], 1.0), ("attack_pct", ["bow"], 1.0)],
                "notables": [
                    ("Loạt Tên (Volley)", [("art_speed_pct", ["bow"], 2.0)]),
                    ("Bão Tên (Arrow Storm)", [("attack_pct", ["bow"], 2.0)]),
                    ("Ống Đầy (Full Quiver)", [("art_cost_pct", [], 1.0), ("attack_pct", ["bow"], 1.0)]),
                ],
                "major": eff("Tiễn Vũ (Rain of Arrows)", "Rain of Arrows", "major", "Quick bow arts split into 3 arrows at 40% each (120% total), each counting as a separate hit."),
                "minors": [
                    eff("Tản (Scatter)", "Scatter", "minor", "Each landed arrow applies 1 Wind debuff stack for 3 pulses."),
                    eff("Tay Nhanh (Quick Hands)", "Quick Hands", "minor", "Your bow basic attack hits twice at 55% each."),
                ],
            },
            {
                "id": "ung_nhan", "name": "Ưng Nhãn", "gloss": "Hawk's Eye",
                "small_name": "Ưng Nhãn Khí", "small": [("accuracy_pct", [], 1.0), ("crit_chance_pct", ["bow"], 1.0)],
                "notables": [
                    ("Mắt Ưng (Hawk Sight)", [("accuracy_pct", [], 2.0)]),
                    ("Hồng Tâm (Dead Centre)", [("crit_chance_pct", ["bow"], 2.0)]),
                    ("Đọc Gió (Wind Reading)", [("accuracy_pct", [], 1.0), ("attack_pct", ["bow"], 1.0)]),
                ],
                "major": eff("Bách Phát Bách Trúng (Never a Miss)", "Never a Miss", "major", "Spare accuracy above the foe's evade converts 2:1 into crit chance inside crit_cap."),
                "minors": [
                    eff("Chỉ Điểm (Called Shot)", "Called Shot", "minor", "Your first bow crit each fight applies Exposed for 1 pulse."),
                    eff("Nhắm Tim (Eye on the Heart)", "Eye on the Heart", "minor", "Bow crits against foes above 80% health deal L5 +15."),
                ],
            },
            {
                "id": "linh_tien", "name": "Linh Tiễn", "gloss": "Spirit Arrows",
                "small_name": "Linh Tiễn Khí", "small": [("than_thuc_pct", [], 1.0), ("attack_pct", ["bow"], 1.0)],
                "notables": [
                    ("Ống Linh (Spirit Quiver)", [("than_thuc_pct", [], 2.0)]),
                    ("Tên Ma (Ghost Arrow)", [("soul_res_pct", [], 2.0)]),
                    ("Kéo Ảo (Phantom Draw)", [("art_speed_pct", ["bow"], 1.0), ("than_thuc_pct", [], 1.0)]),
                ],
                "major": eff("Linh Tiễn (Spirit Arrows)", "Spirit Arrows", "major", "Pay bow arts in thần thức instead of linh lực, freeing your linh lực pool for wards."),
                "minors": [
                    eff("Niệm Tiễn (Thought Arrow)", "Thought Arrow", "minor", "Bow hits deal L5 +1 per 4% thần thức advantage over the foe (cap +15)."),
                    eff("Tên Vô Hình (Unseen Shaft)", "Unseen Shaft", "minor", "Your bow hits cannot be blocked."),
                ],
            },
            {
                "id": "truy_tung", "name": "Truy Tung", "gloss": "Tracking",
                "small_name": "Truy Tung Khí", "small": [("travel_speed_pct", [], 1.0), ("attack_pct", ["creature"], 1.0)],
                "notables": [
                    ("Dấu Vết (Spoor)", [("attack_pct", ["creature"], 2.0)]),
                    ("Bước Thợ Săn (Hunter's Pace)", [("travel_speed_pct", [], 2.0)]),
                    ("Da Sừng (Pelt and Horn)", [("mission_income_pct", [], 2.0)]),
                ],
                "major": eff("Đi Săn (The Hunt)", "The Hunt", "major", "Defeated creatures drop +1 material roll and initiated hunts count as foreseen fights."),
                "minors": [
                    eff("Thú Bị Thương (Wounded Prey)", "Wounded Prey", "minor", "Deal L5 +15 to creatures below 50% health."),
                    eff("Đuổi Theo (Track the Fleeing)", "Track the Fleeing", "minor", "Foes bearing 5+ Wind debuff stacks cannot escape from you."),
                ],
            },
        ],
        "capstones": [
            cap("vien_xa", "Xạ Nhật (Shooting the Suns)", "Shooting the Suns", "keystone",
                "Full Draw's cap rises to L5 +70.",
                "You cannot slot a quick art, and your bow arts cost 25% more."),
            cap("tien_vu", "Vạn Tiễn (Ten Thousand Arrows)", "Ten Thousand Arrows", "keystone",
                "Rain of Arrows fires 5 arrows at 26% each.",
                "Your bow crits deal 30% less extra crit damage."),
            cap("ung_nhan", "Ưng Bất Thất (The Hawk Never Misses)", "The Hawk Never Misses", "keystone",
                "Your hits cannot be evaded.",
                "Never a Miss grants no crit, and your crit damage is -20%."),
            cap("linh_tien", "Tâm Cung (Mind Bow)", "Mind Bow", "enabler",
                "Spirit Arrows applies to every art you slot.",
                "Your artifacts cost 50% more thần thức."),
        ],
    },
]


RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    # Intra-Way rivals
    (("dai", "The One"), ("dai", "No Forms")),
    (("dai", "Less Is Everything"), ("dai", "No Forms")),
    (("hoa_change", "Any Shape, Any Answer"), ("hoa_change", "True Giant")),
    (("luan_hoi", "Turn the Wheel by Hand"), ("luan_hoi", "Six Paths as One")),
    (("xa", "Shooting the Suns"), ("xa", "Ten Thousand Arrows")),
    # Intra-Wave cross-Way rivals (matching CAPSTONE_TAGS)
    (("dai", "No Forms"), ("diet", "Ruin Upon Ruin")),
    (("dai", "No Forms"), ("ngu_hanh", "The Wheel Without End")),
    (("dai", "No Forms"), ("ngu_hanh", "Five Phases Body")),
    (("dai", "No Forms"), ("nho", "The Pen Cuts Deeper")),
    (("dai", "No Forms"), ("vu_dance", "The Fight Is a Dance")),
    (("dai", "No Forms"), ("vu_dance", "Rainbow Robe")),
    (("dai", "No Forms"), ("xa", "Shooting the Suns")),
    (("dai", "No Forms"), ("xa", "Ten Thousand Arrows")),
    (("dai", "Return to Simplicity"), ("phan_than", "The Avatar Walks")),
    (("cot", "Bone Legion"), ("dai", "The One")),
    (("huyen", "A World of Dust"), ("ma", "Heavenly Demon")),
    (("co", "Alone under Heaven"), ("hieu", "Lineage Blessing")),
    (("phong", "Ten Thousand Blades"), ("xa", "Shooting the Suns")),
]


CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("cot", "White Bone Demon"): (["health_regen"], []),
    ("cot", "Bone Legion"): (["ward_art_slot"], []),
    ("dai", "The One"): ([], ["ward_art_slot"]),
    ("dai", "No Forms"): (["damaging_art"], []),
    ("dai", "Return to Simplicity"): (["extra_dao"], []),
    ("diet", "Silent Extinction"): (["qi_regen"], []),
    ("diet", "Ruin Upon Ruin"): ([], ["damaging_art"]),
    ("hoa_change", "Any Shape, Any Answer"): ([], ["form_switch"]),
    ("hoa_change", "True Giant"): (["form_switch"], []),
    ("huyen", "A World of Dust"): (["crit_hit"], []),
    ("long", "Lord of the Four Seas"): (["burn_apply"], []),
    ("ma", "Heavenly Demon"): ([], ["crit_hit"]),
    ("ngu_hanh", "The Wheel Without End"): ([], ["damaging_art"]),
    ("ngu_hanh", "Overcoming Heaven"): (["debuff_stack"], []),
    ("ngu_hanh", "Five Phases Body"): ([], ["damaging_art"]),
    ("nho", "The Pen Cuts Deeper"): ([], ["damaging_art"]),
    ("phan_than", "There Are Three of You"): (["other_companion"], []),
    ("phan_than", "The Avatar Walks"): ([], ["extra_dao"]),
    ("vo_cuc", "The Great Void"): (["qi_regen"], []),
    ("vu_dance", "The Fight Is a Dance"): ([], ["damaging_art"]),
    ("vu_dance", "Rainbow Robe"): ([], ["damaging_art"]),
    ("xa", "Shooting the Suns"): (["quick_art"], ["damaging_art"]),
    ("xa", "Ten Thousand Arrows"): ([], ["damaging_art", "quick_art"]),
}


L10N_VI_DAO: dict[str, dict[str, str]] = {
    "cot": {
        "name": "Cốt Đạo",
        "title": "Bạch Cốt",
        "gloss": "Cốt — Bạch Cốt",
        "summary": "Hộ thân Cốt Phiến tách mảnh tự mọc lại, Cốt Thương đổi khí huyết lấy sát thương Vật lý, Tủy Tuyền hồi phục, Cốt Nô gánh đòn và Sọ Hộ chống Thần Hồn.",
    },
    "dai": {
        "name": "Đại Đạo",
        "title": "Đại Đạo Chí Giản",
        "gloss": "Đại Đạo — Đại Đạo Chí Giản",
        "summary": "Uy lực từ ô chiêu trống, Nhất Chiêu Nhất Hộ tinh giản, Xả Bỏ thừa thãi, Quy Chân xuyên giảm thương và Vô Chiêu đánh thường hóa thành tất cả.",
    },
    "diet": {
        "name": "Diệt Đạo",
        "title": "Tịch Diệt",
        "gloss": "Diệt — Tịch Diệt",
        "summary": "Phá Vạn Giáp bào mòn kháng đa hệ, Diệt Tuyệt sát thương Hỗn Độn theo máu đã mất, Sụp Đổ vỡ liên hoàn hộ thuẫn và Tai Kiếp đổi máu lấy uy lực.",
    },
    "hoa_change": {
        "name": "Hóa Đạo",
        "title": "Vạn Hóa",
        "gloss": "Hóa — Vạn Hóa",
        "summary": "Biến chuyển Hình thái theo điều kiện giữa trận: Thú Hình nhanh mạnh, Cự Hình máu dày, Tiểu Hình né tránh và Nguyên Tố Hình đồng hóa linh căn.",
    },
    "huyen": {
        "name": "Huyễn Đạo",
        "title": "Kính Hoa Thủy Nguyệt",
        "gloss": "Huyễn — Kính Hoa Thủy Nguyệt",
        "summary": "Ảo Ảnh né tránh theo thần thức, Kính Phản phản chiếu chiêu thức, Gieo Tâm Ma, Bụi Trần làm mù và Thủy Trung Nguyệt dùng thế thân gánh đòn lớn.",
    },
    "long": {
        "name": "Long Đạo",
        "title": "Chân Long",
        "gloss": "Long — Chân Long",
        "summary": "Long Huyết chuyển khí huyết thành sát thương, Long Lân tách vảy chống từng hệ, Long Ngâm áp chế khóa chiêu, Long Tàng tích bảo và Hô Phong Hoán Vũ.",
    },
    "luan_hoi": {
        "name": "Luân Hồi Đạo",
        "title": "Lục Đạo Luân Hồi",
        "gloss": "Luân Hồi — Lục Đạo Luân Hồi",
        "summary": "Bánh Xe xoay chuyển Lục Đạo theo nhịp, Tái Sinh từ chối gục ngã để đổi bộ chiêu, Túc Tuệ kế thừa tiền kiếp, Vãng Sinh kết liễu hồn và tầng tuần hoàn.",
    },
    "ma": {
        "name": "Ma Đạo",
        "title": "Thiên Ma",
        "gloss": "Ma — Thiên Ma",
        "summary": "Dùng tâm ma thay linh lực xuất chiêu, Huyết Tế trước trận, Ma Hóa chuyển Hỗn Độn gây bào mòn, Cấm Thuật uy lực cao và Ma Thân hút máu cực mạnh.",
    },
    "ngu_hanh": {
        "name": "Ngũ Hành Đạo",
        "title": "Ngũ Hành Luân Chuyển",
        "gloss": "Ngũ Hành — Ngũ Hành Luân Chuyển",
        "summary": "Chuỗi Tương Sinh nối tiếp giảm tiêu hao, Tương Khắc xóa tầng địch, Quân Bình hưởng lợi theo ngũ hành đồng đều, Luân Chuyển đổi hệ chiêu và Hòa Hợp.",
    },
    "nho": {
        "name": "Nho Đạo",
        "title": "Hạo Nhiên",
        "gloss": "Nho — Hạo Nhiên Chính Khí",
        "summary": "Chính Khí cường hóa Quang và Lực, Thư Pháp khắc chiêu trước trận, Lễ Chiến cường hóa tỉ thí, Học Vô Bờ Bến tăng ngộ tính và Ngôn Linh trì hoãn chiêu địch.",
    },
    "phan_than": {
        "name": "Phân Thân Đạo",
        "title": "Nhất Khí Hóa Tam",
        "gloss": "Phân Thân — Nhất Khí Hóa Tam",
        "summary": "Phân Thân sao chép chiêu thức chiến đấu, Kính Ảnh chia nhỏ sát thương nhận vào, Hóa Thân tu luyện tại gia, Đồng Tâm tách khóa hồn và Thiên Thủ thêm ô chiêu.",
    },
    "than": {
        "name": "Thần Đạo",
        "title": "Hương Hỏa Thành Thần",
        "gloss": "Thần — Hương Hỏa Thành Thần",
        "summary": "Thu gom Hương Hỏa từ hệ thống miếu thờ, Thắp Hương trước trận tăng mạnh uy lực, Thánh Địa bảo hộ, Thần Uy theo danh vọng và Hiển Linh ứng cầu.",
    },
    "vo_cuc": {
        "name": "Vô Cực Đạo",
        "title": "Vô Cực Sinh Thái Cực",
        "gloss": "Vô Cực — Vô Cực Sinh Thái Cực",
        "summary": "Tích tầng Vô Hạn không giới hạn theo thời gian, Vô Tướng miễn nhiễm nguyền rủa, Quy Nhất cân bằng tầng sát thương, Hư Vô mạnh khi cạn linh lực và Sơ Tức mở màn.",
    },
    "vu_dance": {
        "name": "Vũ Đạo",
        "title": "Nghê Thường",
        "gloss": "Vũ — Nghê Thường",
        "summary": "Hợp Tiết đánh trúng nhịp đập, Toàn tích tầng khi luân phiên chiêu, Uyển Chuyển né tránh hoàn linh lực, Kiếm Vũ rút nhịp kiếm và Biến Tấu đa dạng chiêu thức.",
    },
    "xa": {
        "name": "Xạ Đạo",
        "title": "Xạ Nhật",
        "gloss": "Xạ — Xạ Nhật",
        "summary": "Mãn Cung giương cung tích lực, Tiễn Vũ bắn liên hoàn đa mũi, Ưng Nhãn chuyển chính xác dư thành bạo kích, Linh Tiễn tiêu hao thần thức và Truy Tung săn thú.",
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


def _fx(
    way_id: str,
    rule: str,
    records: list[dict[str, Any]],
    *,
    counters: list[dict[str, Any]] | None = None,
    states: list[dict[str, Any]] | None = None,
    approx: str | None = None,
    pool_more: dict[str, float] | None = None,
    no_ward: bool = False,
) -> dict[str, Any]:
    out: dict[str, Any] = {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
    }
    if counters:
        out["counters"] = counters
    if states:
        out["states"] = states
    if approx:
        out["approx"] = approx
    if pool_more:
        out["pool_more"] = pool_more
    if no_ward:
        out["no_ward"] = True
    out["records"] = records
    return out


def _nr(way_id: str, rule: str, host: str) -> dict[str, Any]:
    return {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
        "not_run": True,
        "host": host,
        "records": [],
    }


EFFECTS: dict[str, dict[str, Any]] = {
    # =========================================================================
    # 1. Cốt Đạo (cot) — 19 effects
    # =========================================================================
    "Bone Plates": _fx(
        "cot",
        "Your body shield splits into 5 regrowing Plates; each hit breaks at most one Plate, regrowing every 4 s.",
        [
            {"id": "eff:Bone Plates init", "on": "fight_start", "do": [{"counter": {"id": "cot_plates", "set": 5}}]},
            {"id": "eff:Bone Plates regrow", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.counter.cot_plates", "op": "<", "value": 5}],
             "do": [{"counter": {"id": "cot_plates", "add": 1}}, {"shield": {"body": 0.04}}]},
            {"id": "eff:Bone Plates break", "on": "was_hit", "limit": {"per_pulse": 1},
             "if": [{"read": "own.counter.cot_plates", "op": ">", "value": 0}, {"read": "event.amount", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "cot_plates", "add": -1}}, {"mod": {"dampen_taken": 12, "for": 1.0}}]},
        ],
        counters=[{"id": "cot_plates", "cap": 5, "start": 5}],
        approx="Tracks 5 regrowing Bone Plates with periodic body-shield rebuild and per-plate hit dampening.",
    ),
    "Calcify": _fx(
        "cot",
        "Your Chaos resistance is +10 per unbroken Plate.",
        [{"id": "eff:Calcify", "on": "always", "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "scale": {"read": "own.body_shield_share", "per": 0.2, "cap": 5, "floor": True},
          "do": [{"mod": {"resist": 10, "dtype": "chaos"}}]}],
    ),
    "Splintered Plate": _fx(
        "cot",
        "When a Plate breaks, deal 1% of your max health as Physical to the attacker.",
        [{"id": "eff:Splintered Plate", "on": "shield_broken", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c": 0.3, "dtype": "phys"}}]}],
    ),
    "Draw the Bone": _fx(
        "cot",
        "Each Physical art spends 2% of your max health for the fight to deal L5 +25.",
        [
            {"id": "eff:Draw the Bone pay", "on": "art_fired", "filter": {"dtype": "phys"},
             "if": [{"read": "own.hp_share", "op": ">", "value": 0.1}],
             "do": [{"burn_life": {"share": 0.02}}, {"counter": {"id": "cot_bone_spent", "add": 2}}]},
            {"id": "eff:Draw the Bone power", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">", "value": 0.1}],
             "do": [{"mod": {"L5": 25, "dtype": "phys"}}]},
        ],
        counters=[{"id": "cot_bone_spent", "cap": 40}],
    ),
    "Bone Shard": _fx(
        "cot",
        "Your Physical crits apply 1 Bleed stack.",
        [{"id": "eff:Bone Shard", "on": "crit", "filter": {"dtype": "phys"},
          "do": [{"status": {"id": "bleed", "stacks": 1, "dur": 4}}]}],
    ),
    "Hollow Bones": _fx(
        "cot",
        "Each 10% max health spent on Draw the Bone grants +2% art speed.",
        [{"id": "eff:Hollow Bones", "on": "always",
          "scale": {"read": "own.hp_missing_share", "per": 0.1, "cap": 5, "floor": True},
          "do": [{"mod": {"art_speed": 2}}]}],
    ),
    "Marrow Spring": _fx(
        "cot",
        "Each broken Plate that regrows heals you for 2% of max health.",
        [{"id": "eff:Marrow Spring", "on": "pulse", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 1.0}],
          "do": [{"heal": {"share": 0.02}}]}],
    ),
    "Knit": _fx(
        "cot",
        "Your body shield regains 1% of max health each pulse while you are not hit.",
        [{"id": "eff:Knit", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 1.0}],
          "do": [{"shield": {"body": 0.01}}]}],
    ),
    "Bone Deep": _fx(
        "cot",
        "Bleed ticks on you are 50% weaker.",
        [{"id": "eff:Bone Deep", "on": "always", "if": [{"read": "own.status.bleed", "op": ">=", "value": 1}],
          "do": [{"mod": {"tick_block": 50}}]}],
    ),
    "Bone Wall": _fx(
        "cot",
        "Your bone companion soaks 20% of each incoming hit, trading power share (floor 50%).",
        [{"id": "eff:Bone Wall", "on": "always", "do": [{"mod": {"companion_sink": 0.2}}]}],
    ),
    "Reassemble": _fx(
        "cot",
        "Your companion's power share recovers 1% per second.",
        [{"id": "eff:Reassemble", "on": "always", "do": [{"mod": {"companion_power": 5}}]}],
    ),
    "Bone Toss": _fx(
        "cot",
        "Your companion's hits apply 1 Metal debuff stack for 4 pulses.",
        [{"id": "eff:Bone Toss", "on": "hit_landed", "filter": {"kind": "companion"},
          "do": [{"stacks": {"el": "metal", "kind": "debuff", "n": 1, "for": 4, "side": "foe"}}]}],
    ),
    "Skull Ward": _fx(
        "cot",
        "Your body shield also stops Soul hits at 30% of its value, while Plates regrow 1 s slower.",
        [{"id": "eff:Skull Ward", "on": "always", "do": [{"mod": {"body_stops_soul": 0.3}}]}],
    ),
    "Hard Head": _fx(
        "cot",
        "Slackened Soul on you is halved.",
        [{"id": "eff:Hard Head", "on": "always", "if": [{"read": "own.status.slackened_soul", "op": ">=", "value": 1}],
          "do": [{"mod": {"soul_res": 15}}]}],
    ),
    "Grinning Skull": _fx(
        "cot",
        "When a Soul hit breaks your body shield, apply Slackened Soul to the attacker.",
        [{"id": "eff:Grinning Skull", "on": "soul_taken", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.body_shield_share", "op": "<=", "value": 0.01}],
          "do": [{"status": {"id": "slackened_soul", "dur": 3}}]}],
    ),
    "Strength from the Inside Out": _fx(
        "cot",
        "Bone Plates regrow after 2 s instead of 4 s. Closes: Your ward strength is halved.",
        [
            {"id": "eff:Strength from the Inside Out", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"body": 0.04}}]},
            {"id": "eff:Strength from the Inside Out closes", "on": "always", "fixed": True,
             "do": [{"mod": {"ward_pct": -50}}]},
        ],
    ),
    "White Bone Demon": _fx(
        "cot",
        "Draw the Bone spends 4% max health per art and grants L5 +40. Closes: Your health regeneration is 0.",
        [
            {"id": "eff:White Bone Demon power", "on": "always", "do": [{"mod": {"L5": 15, "dtype": "phys"}}]},
            {"id": "eff:White Bone Demon burn", "on": "art_fired", "filter": {"dtype": "phys"},
             "if": [{"read": "own.hp_share", "op": ">", "value": 0.1}],
             "do": [{"burn_life": {"share": 0.02}}]},
            {"id": "eff:White Bone Demon closes", "on": "always", "fixed": True,
             "do": [{"mod": {"no_regen": 1}}]},
        ],
    ),
    "Bones of the Ancients": _fx(
        "cot",
        "Plates regrow 1 s sooner per 20 root bone above 30 (floor 2 s). Closes: Your art speed is -25%.",
        [
            {"id": "eff:Bones of the Ancients", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"body": 0.03}}]},
            {"id": "eff:Bones of the Ancients closes", "on": "always", "fixed": True,
             "do": [{"mod": {"art_speed": -25}}]},
        ],
    ),
    "Bone Legion": _fx(
        "cot",
        "Bone Wall soaks 35% of incoming hits and its power floor rises to 70%. Closes: You cannot slot a ward in an art slot.",
        [
            {"id": "eff:Bone Legion", "on": "always", "do": [{"mod": {"companion_sink": 0.15, "companion_power": 15}}]},
        ],
        no_ward=True,
    ),

    # =========================================================================
    # 2. Đại Đạo (dai) — 19 effects
    # =========================================================================
    "The Great Way Is Simple": _fx(
        "dai",
        "Each empty art slot grants L5 +10 (cap +40) and -5% art cost.",
        [{"id": "eff:The Great Way Is Simple", "on": "always",
          "do": [{"mod": {"L5": 20, "cost_red": 0.1}}]}],
        approx="Represents 2 empty art slots baseline (L5 +20, 10% cost reduction).",
    ),
    "Quiet Room": _fx(
        "dai",
        "With 2+ empty art slots, gain +10% linh lực regeneration.",
        [{"id": "eff:Quiet Room", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Nothing Extra": _fx(
        "dai",
        "Your arts with no rider deal L5 +8.",
        [{"id": "eff:Nothing Extra", "on": "always", "do": [{"mod": {"L5": 8, "kind": "art"}}]}],
    ),
    "One Art, One Ward": _fx(
        "dai",
        "While slotting exactly one damaging art and one ward, the art deals L5 +35 and the ward is 35% stronger.",
        [{"id": "eff:One Art, One Ward", "on": "always",
          "do": [{"mod": {"L5": 35, "kind": "art"}}, {"mod": {"ward_pct": 35}}]}],
    ),
    "Single Focus": _fx(
        "dai",
        "Your one art's cooldown is 10% shorter.",
        [{"id": "eff:Single Focus", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Single Guard": _fx(
        "dai",
        "Your one ward costs 20% less.",
        [{"id": "eff:Single Guard", "on": "always", "do": [{"mod": {"ward_bill": -20}}]}],
    ),
    "Letting Go": _fx(
        "dai",
        "Gain +4% to this Dao's stat lines per unglimpsed Dao slot and +3% max health per empty artifact slot.",
        [{"id": "eff:Letting Go", "on": "always", "do": [{"mod": {"L1": 8}}]}],
        approx="Character-sheet empty Dao/artifact slot scaling approximated as L1 +8 in FightCore.",
    ),
    "Few Things": _fx(
        "dai",
        "With 2 or fewer artifacts equipped, your arts cost 10% less.",
        [{"id": "eff:Few Things", "on": "always", "do": [{"mod": {"cost_red": 0.1}}]}],
    ),
    "One Technique": _nr(
        "dai",
        "With no auxiliary technique, gain +8% to your main technique's bonuses.",
        "technique_sheet",
    ),
    "Return to the True": _fx(
        "dai",
        "Your hits ignore Earth's Physical dampen and the foe's damage-taken dampen.",
        [{"id": "eff:Return to the True", "on": "always", "do": [{"mod": {"ignore_dampen": 1}}]}],
    ),
    "Plain Hit": _fx(
        "dai",
        "Your basic attack ignores 15 resistance points.",
        [{"id": "eff:Plain Hit", "on": "always", "do": [{"mod": {"pen": 15, "kind": "basic"}}]}],
    ),
    "No Tricks": _fx(
        "dai",
        "Decoys and false images do not absorb your hits.",
        [{"id": "eff:No Tricks", "on": "always", "do": [{"mod": {"acc": 20, "ignore_block": 1}}]}],
        approx="Approximates anti-decoy precision with accuracy and block ignore.",
    ),
    "No Forms Beat All Forms": _fx(
        "dai",
        "With no damaging art slotted, your basic attack deals L5 +50 and has 20% shorter cooldown.",
        [{"id": "eff:No Forms Beat All Forms", "on": "always",
          "do": [{"mod": {"L5": 50, "kind": "basic"}}, {"mod": {"basic_speed": 20}}]}],
    ),
    "Ordinary Hand": _fx(
        "dai",
        "Your basic attack gains +5 pp crit chance.",
        [{"id": "eff:Ordinary Hand", "on": "always", "do": [{"mod": {"crit": 5, "kind": "basic"}}]}],
    ),
    "Flowing Form": _fx(
        "dai",
        "Each basic hit grants +1% basic attack damage for the fight (cap +30%).",
        [
            {"id": "eff:Flowing Form count", "on": "hit_landed", "filter": {"kind": "basic"},
             "do": [{"counter": {"id": "dai_flow", "add": 1}}]},
            {"id": "eff:Flowing Form bonus", "on": "always",
             "scale": {"read": "own.counter.dai_flow", "per": 1, "cap": 30},
             "do": [{"mod": {"L1": 1, "kind": "basic"}}]},
        ],
        counters=[{"id": "dai_flow", "cap": 30}],
    ),
    "Less Is Everything": _fx(
        "dai",
        "The Great Way Is Simple grants L5 +15 per empty slot (cap +60). Closes: You may slot at most 2 arts.",
        [{"id": "eff:Less Is Everything", "on": "always", "do": [{"mod": {"L5": 30}}]}],
    ),
    "The One": _fx(
        "dai",
        "One Art, One Ward rises to L5 +60 and +60% ward strength. Closes: You may slot only one art and one ward, nothing else (no talismans, no escape).",
        [{"id": "eff:The One", "on": "always",
          "do": [{"mod": {"L5": 25, "kind": "art"}}, {"mod": {"ward_pct": 25}}]}],
    ),
    "No Forms": _fx(
        "dai",
        "Your basic attack counts as every form tag for modifiers. Closes: You cannot slot damaging arts or talismans, and your basic cooldown is 20% longer.",
        [
            {"id": "eff:No Forms", "on": "always", "do": [{"mod": {"basic_coef": 0.25}}]},
            {"id": "eff:No Forms closes", "on": "always", "fixed": True, "do": [{"mod": {"basic_speed": -20}}]},
        ],
    ),
    "Return to Simplicity": _fx(
        "dai",
        "Letting Go's bonuses double. Closes: You can hold at most 2 Daos.",
        [{"id": "eff:Return to Simplicity", "on": "always", "do": [{"mod": {"L1": 12}}]}],
    ),

    # =========================================================================
    # 3. Diệt Đạo (diet) — 19 effects
    # =========================================================================
    "Ruin": _fx(
        "diet",
        "Your hits deal L5 +8 per distinct damage type dealt to the target this fight (cap +32).",
        [
            {"id": "eff:Ruin phys", "on": "hit_landed", "filter": {"dtype": "phys"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin fire", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin cold", "on": "hit_landed", "filter": {"dtype": "cold"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin lightning", "on": "hit_landed", "filter": {"dtype": "lightning"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin force", "on": "hit_landed", "filter": {"dtype": "force"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin chaos", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin light", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin soul", "on": "hit_landed", "filter": {"dtype": "soul"}, "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "diet_ruin_types", "add": 1}}]},
            {"id": "eff:Ruin bonus", "on": "always",
             "scale": {"read": "own.counter.diet_ruin_types", "per": 1, "cap": 4},
             "do": [{"mod": {"L5": 8}}]},
        ],
        counters=[{"id": "diet_ruin_types", "cap": 4}],
    ),
    "Crack": _fx(
        "diet",
        "Your crits apply Sundered.",
        [
            {"id": "eff:Crack phys", "on": "crit", "filter": {"dtype": "phys"},
             "do": [{"status": {"id": "sundered", "dtype": "phys", "dur": 4}}]},
            {"id": "eff:Crack fire", "on": "crit", "filter": {"dtype": "fire"},
             "do": [{"status": {"id": "sundered", "dtype": "fire", "dur": 4}}]},
            {"id": "eff:Crack cold", "on": "crit", "filter": {"dtype": "cold"},
             "do": [{"status": {"id": "sundered", "dtype": "cold", "dur": 4}}]},
            {"id": "eff:Crack lightning", "on": "crit", "filter": {"dtype": "lightning"},
             "do": [{"status": {"id": "sundered", "dtype": "lightning", "dur": 4}}]},
            {"id": "eff:Crack force", "on": "crit", "filter": {"dtype": "force"},
             "do": [{"status": {"id": "sundered", "dtype": "force", "dur": 4}}]},
            {"id": "eff:Crack chaos", "on": "crit", "filter": {"dtype": "chaos"},
             "do": [{"status": {"id": "sundered", "dtype": "chaos", "dur": 4}}]},
            {"id": "eff:Crack light", "on": "crit", "filter": {"dtype": "light"},
             "do": [{"status": {"id": "sundered", "dtype": "light", "dur": 4}}]},
        ],
    ),
    "Broken Things": _fx(
        "diet",
        "Your hits deal L5 +12 against targets with all ward shields broken.",
        [{"id": "eff:Broken Things", "on": "always", "if": [{"read": "foe.ward_share", "op": "<=", "value": 0.01}],
          "do": [{"mod": {"L5": 12}}]}],
    ),
    "Shatter Every Guard": _fx(
        "diet",
        "Sundered you apply can hold one batch per damage type simultaneously.",
        [
            {"id": "eff:Shatter Every Guard phys", "on": "hit_landed", "filter": {"dtype": "phys"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "phys", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard fire", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "fire", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard cold", "on": "hit_landed", "filter": {"dtype": "cold"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "cold", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard lightning", "on": "hit_landed", "filter": {"dtype": "lightning"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "lightning", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard force", "on": "hit_landed", "filter": {"dtype": "force"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "force", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard chaos", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "chaos", "dur": 4}}]},
            {"id": "eff:Shatter Every Guard light", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "sundered", "dtype": "light", "dur": 4}}]},
        ],
    ),
    "Weak Point": _fx(
        "diet",
        "Your first hit each fight applies Sundered for its largest damage type.",
        [
            {"id": "eff:Weak Point phys", "on": "hit_landed", "filter": {"dtype": "phys"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "phys", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point fire", "on": "hit_landed", "filter": {"dtype": "fire"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "fire", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point cold", "on": "hit_landed", "filter": {"dtype": "cold"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "cold", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point lightning", "on": "hit_landed", "filter": {"dtype": "lightning"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "lightning", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point force", "on": "hit_landed", "filter": {"dtype": "force"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "force", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point chaos", "on": "hit_landed", "filter": {"dtype": "chaos"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "chaos", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
            {"id": "eff:Weak Point light", "on": "hit_landed", "filter": {"dtype": "light"},
             "if": [{"read": "own.counter.diet_weak_point", "op": "==", "value": 0}],
             "do": [{"status": {"id": "sundered", "dtype": "light", "dur": 4}}, {"counter": {"id": "diet_weak_point", "set": 1}}]},
        ],
        counters=[{"id": "diet_weak_point", "cap": 1}],
    ),
    "Brittle Body": _fx(
        "diet",
        "A Sundered target's block is halved against your hits.",
        [{"id": "eff:Brittle Body", "on": "always", "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
          "do": [{"mod": {"ignore_block": 1}}]}],
    ),
    "Annihilate": _fx(
        "diet",
        "Your Chaos hits gain L5 +1 per 2% of your max health missing (cap +40).",
        [{"id": "eff:Annihilate", "on": "always",
          "scale": {"read": "own.hp_missing_share", "per": 0.02, "cap": 40, "floor": True},
          "do": [{"mod": {"L5": 1, "dtype": "chaos"}}]}],
    ),
    "Unravel": _fx(
        "diet",
        "Your Chaos hits strip 1 buff stack from the foe (once per pulse).",
        [{"id": "eff:Unravel", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"per_pulse": 1},
          "do": [{"strip": {"n": 1}}]}],
    ),
    "Extinction Touch": _fx(
        "diet",
        "Your basic attack converts 30% of its damage to Chaos.",
        [{"id": "eff:Extinction Touch", "on": "hit_landed", "filter": {"kind": "basic"},
          "do": [{"free_hit": {"c": 0.25, "dtype": "chaos"}}]}],
        approx="Models 30% Chaos basic conversion via Chaos follow-up trigger.",
    ),
    "Collapse": _fx(
        "diet",
        "Breaking 2 ward shields in one hit gives your next hit L5 +30 and raises the foe's next ward cost by 50%.",
        [{"id": "eff:Collapse", "on": "shield_broken", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"L5": 30, "for": 3.0}}, {"status": {"id": "leaking_ward", "dur": 3}}]}],
    ),
    "Momentum of Ruin": _fx(
        "diet",
        "When your hit breaks a shield, your next hit deals L5 +15.",
        [{"id": "eff:Momentum of Ruin", "on": "shield_broken", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"L5": 15, "for": 3.0}}]}],
    ),
    "Aftermath": _fx(
        "diet",
        "Carry killing-blow overkill into your next fight this season as up to L5 +20 on your first hit.",
        [{"id": "eff:Aftermath", "on": "fight_start", "do": [{"mod": {"L5": 15, "for": 2.0}}]}],
        approx="Season-carried overkill approximated as opening L5 +15 burst.",
    ),
    "Calamity Fuel": _fx(
        "diet",
        "Health paid for arts adds L5 +2 per 1% of max health paid (cap +40) to your next hit.",
        [{"id": "eff:Calamity Fuel", "on": "always",
          "scale": {"read": "own.hp_missing_share", "per": 0.02, "cap": 20, "floor": True},
          "do": [{"mod": {"L5": 2}}]}],
    ),
    "Nothing Spared": _fx(
        "diet",
        "While below 50% health, your crits apply Sundered.",
        [
            {"id": "eff:Nothing Spared phys", "on": "crit", "filter": {"dtype": "phys"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "phys", "dur": 4}}]},
            {"id": "eff:Nothing Spared fire", "on": "crit", "filter": {"dtype": "fire"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "fire", "dur": 4}}]},
            {"id": "eff:Nothing Spared cold", "on": "crit", "filter": {"dtype": "cold"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "cold", "dur": 4}}]},
            {"id": "eff:Nothing Spared lightning", "on": "crit", "filter": {"dtype": "lightning"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "lightning", "dur": 4}}]},
            {"id": "eff:Nothing Spared force", "on": "crit", "filter": {"dtype": "force"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "force", "dur": 4}}]},
            {"id": "eff:Nothing Spared chaos", "on": "crit", "filter": {"dtype": "chaos"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "chaos", "dur": 4}}]},
            {"id": "eff:Nothing Spared light", "on": "crit", "filter": {"dtype": "light"},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"status": {"id": "sundered", "dtype": "light", "dur": 4}}]},
        ],
    ),
    "Ruined Vessel": _fx(
        "diet",
        "While below 50% health, your hits ignore 15 resistance points.",
        [{"id": "eff:Ruined Vessel", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"pen": 15}}]}],
    ),
    "Nothing Is Left Standing": _fx(
        "diet",
        "Your hits ignore 30% of the target's resistance. Closes: You take 30% more damage of every type.",
        [
            {"id": "eff:Nothing Is Left Standing", "on": "always", "do": [{"mod": {"pierce": 30}}]},
            {"id": "eff:Nothing Is Left Standing closes", "on": "always", "fixed": True,
             "do": [{"mod": {"dampen_taken": -30}}]},
        ],
    ),
    "Silent Extinction": _fx(
        "diet",
        "Your Chaos hits gain 50% ward-shield bypass. Closes: You cannot regenerate linh lực.",
        [
            {"id": "eff:Silent Extinction", "on": "always", "do": [{"mod": {"bypass": 0.5, "dtype": "chaos"}}]},
            {"id": "eff:Silent Extinction closes", "on": "always", "fixed": True, "do": [{"mod": {"no_regen": 1}}]},
        ],
    ),
    "The World Ends": _fx(
        "diet",
        "Calamity Fuel's cap rises to the L5 ceiling (+100). Closes: Your max health is 40% lower.",
        [{"id": "eff:The World Ends", "on": "always",
          "scale": {"read": "own.hp_missing_share", "per": 0.01, "cap": 60, "floor": True},
          "do": [{"mod": {"L5": 1}}]}],
        pool_more={"n_body": 0.6},
    ),
    "Ruin Upon Ruin": _fx(
        "diet",
        "Ruin counts every damage type twice (cap +72). Closes: You must deal at least 3 damage types or your hits deal 30% less (L2 -30).",
        [
            {"id": "eff:Ruin Upon Ruin", "on": "always", "do": [{"mod": {"L5": 36}}]},
            {"id": "eff:Ruin Upon Ruin closes", "on": "always", "fixed": True,
             "if": [{"read": "time", "op": "<", "value": 4.0}],
             "do": [{"mod": {"L2": -30}}]},
        ],
    ),

    # =========================================================================
    # 4. Hóa Đạo (hoa_change) — 18 effects
    # =========================================================================
    "Beast Form": _fx(
        "hoa_change",
        "In Beast Form, basic attack cooldown -30%, +40% damage and beast tag; cannot fire seal or formation arts.",
        [{"id": "eff:Beast Form", "on": "always",
          "do": [{"mod": {"basic_speed": 30}}, {"mod": {"L5": 40, "kind": "basic"}}]}],
    ),
    "Feral": _fx(
        "hoa_change",
        "In Beast Form, gain +5% health leech on basic attacks.",
        [{"id": "eff:Feral", "on": "always", "do": [{"mod": {"leech_hp": 5, "kind": "basic"}}]}],
    ),
    "Pounce": _fx(
        "hoa_change",
        "Entering Beast Form makes your next basic attack crit.",
        [{"id": "eff:Pounce", "on": "fight_start", "do": [{"mod": {"sure_crit": 1, "kind": "basic", "for": 4.0}}]}],
    ),
    "Giant Form": _fx(
        "hoa_change",
        "In Giant Form, gain +40% max health, +40 block, and +15% hit damage; art speed -30% and evade 0.",
        [
            {"id": "eff:Giant Form", "on": "always", "do": [{"mod": {"block": 40, "L5": 15}}]},
            {"id": "eff:Giant Form trade", "on": "always", "fixed": True,
             "do": [{"mod": {"art_speed": -30, "no_evade": 1}}]},
        ],
        pool_more={"n_body": 1.4},
    ),
    "Grow": _fx(
        "hoa_change",
        "The first time you enter Giant Form each fight, heal the health gained.",
        [{"id": "eff:Grow", "on": "pulse", "limit": {"per_fight": 1},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.7}],
          "do": [{"heal": {"share": 0.2}}]}],
    ),
    "Stomp": _fx(
        "hoa_change",
        "Entering Giant Form delays the foe's next art by 0.5 s.",
        [{"id": "eff:Stomp", "on": "fight_start", "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}]}],
    ),
    "Small Form": _fx(
        "hoa_change",
        "In Small Form, gain +20 pp evade while max health is -30% and hit damage is -20%.",
        [
            {"id": "eff:Small Form", "on": "always", "do": [{"mod": {"evade": 20}}]},
            {"id": "eff:Small Form trade", "on": "always", "fixed": True, "do": [{"mod": {"L2": -20}}]},
        ],
        pool_more={"n_body": 0.7},
    ),
    "Slip Through": _fx(
        "hoa_change",
        "Entering Small Form cleanses 1 curse.",
        [{"id": "eff:Slip Through", "on": "pulse", "limit": {"cooldown": 6.0},
          "if": [{"read": "own.curses", "op": ">=", "value": 1}],
          "do": [{"cleanse": {"curses": 1}}]}],
    ),
    "Tiny Bite": _fx(
        "hoa_change",
        "In Small Form, your crits apply 1 Bleed stack.",
        [{"id": "eff:Tiny Bite", "on": "crit", "do": [{"status": {"id": "bleed", "stacks": 1, "dur": 4}}]}],
    ),
    "Elemental Form": _fx(
        "hoa_change",
        "Convert 50% of hit damage to your highest element, gain +60 resistance to it, and double its buff stacks.",
        [{"id": "eff:Elemental Form", "on": "always",
          "do": [{"mod": {"resist": 60, "stack_more": 1.0, "element": "earth"}}]}],
        states=[{"id": "hoa_elemental_form", "start": True, "override_element": "earth"}],
    ),
    "Element Skin": _fx(
        "hoa_change",
        "Entering Elemental Form grants 10 buff stacks of its element.",
        [{"id": "eff:Element Skin", "on": "fight_start",
          "do": [{"stacks": {"el": "earth", "kind": "buff", "n": 10, "for": 8, "side": "own"}}]}],
    ),
    "Shifting Element": _nr(
        "hoa_change",
        "You may choose your second-highest purity element for Elemental Form.",
        "form_config",
    ),
    "Ten Thousand Changes": _fx(
        "hoa_change",
        "Set up to 3 Forms with guards; switch once per 4 s, cleansing 3 debuff stacks and gaining L5 +15 for 1 s.",
        [
            {"id": "eff:Ten Thousand Changes giant", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [
                 {"read": "own.hp_share", "op": "<", "value": 0.5},
                 {"read": "own.state.hoa_giant", "op": "==", "value": 0},
             ],
             "do": [{"state": {"set": "hoa_giant"}}, {"cleanse": {"n": 3}}, {"mod": {"L5": 15, "for": 1.0}}]},
            {"id": "eff:Ten Thousand Changes small", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [
                 {"read": "own.hp_share", "op": ">=", "value": 0.5},
                 {"read": "foe.hp_share", "op": ">=", "value": 0.7},
                 {"read": "own.state.hoa_small", "op": "==", "value": 0},
             ],
             "do": [{"state": {"set": "hoa_small"}}, {"cleanse": {"n": 3}}, {"mod": {"L5": 15, "for": 1.0}}]},
            {"id": "eff:Ten Thousand Changes elem", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [
                 {"read": "own.hp_share", "op": ">=", "value": 0.5},
                 {"read": "foe.hp_share", "op": "<", "value": 0.7},
                 {"read": "own.state.hoa_elem", "op": "==", "value": 0},
             ],
             "do": [{"state": {"set": "hoa_elem"}}, {"cleanse": {"n": 3}}, {"mod": {"L5": 15, "for": 1.0}}]},
        ],
        states=[
            {"id": "hoa_elem", "start": True, "override_element": "fire", "mods": {"resist": 60}},
            {"id": "hoa_giant", "mods": {"block": 40, "L5": 15, "art_speed": -30, "no_evade": 1}},
            {"id": "hoa_small", "mods": {"evade": 20, "L2": -20}},
        ],
    ),
    "Smooth Change": _fx(
        "hoa_change",
        "Your first Form switch each fight ignores the 4 s lockout.",
        [{"id": "eff:Smooth Change", "on": "fight_start", "do": [{"mod": {"L5": 15, "for": 2.0}}]}],
    ),
    "Memory of Form": _fx(
        "hoa_change",
        "Each distinct Form used this fight grants +3% damage.",
        [
            {"id": "eff:Memory of Form step", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"counter": {"id": "hoa_forms", "add": 1}}]},
            {"id": "eff:Memory of Form bonus", "on": "always",
             "scale": {"read": "own.counter.hoa_forms", "per": 1, "cap": 5},
             "do": [{"mod": {"L1": 3}}]},
        ],
        counters=[{"id": "hoa_forms", "cap": 5}],
    ),
    "Any Shape, Any Answer": _fx(
        "hoa_change",
        "Ten Thousand Changes holds 5 Forms and switches every 2 s. Closes: Your max health is 20% lower in every Form.",
        [{"id": "eff:Any Shape, Any Answer", "on": "pulse", "limit": {"cooldown": 2.0},
          "do": [{"cleanse": {"n": 2}}, {"mod": {"L5": 15, "for": 1.0}}]}],
        pool_more={"n_body": 0.8},
    ),
    "True Giant": _fx(
        "hoa_change",
        "Giant Form grants +80% max health and reduces its art speed penalty to -15%. Closes: You are always locked in Giant Form.",
        [{"id": "eff:True Giant", "on": "always", "do": [{"mod": {"art_speed": 15, "block": 30}}]}],
        pool_more={"n_body": 1.3},
    ),
    "Become the Element": _fx(
        "hoa_change",
        "Elemental Form converts 100% and grants +100 resistance. Closes: Damage of the element that overcomes yours deals you 50% more.",
        [
            {"id": "eff:Become the Element", "on": "always", "do": [{"mod": {"resist": 40, "L5": 20}}]},
            {"id": "eff:Become the Element closes", "on": "always", "fixed": True,
             "do": [{"mod": {"dampen_taken": -20}}]},
        ],
        states=[{"id": "hoa_become_elem", "start": True, "override_element": "earth"}],
    ),

    # =========================================================================
    # 5. Huyễn Đạo (huyen) — 18 effects
    # =========================================================================
    "Mirage": _fx(
        "huyen",
        "Gain +1 pp evade per 5% thần thức above the foe's (cap +15 pp), unaffected by foe accuracy.",
        [{"id": "eff:Mirage", "on": "always",
          "if": [{"read": "own.divine_sense_lead", "op": ">", "value": 0}],
          "scale": {"read": "own.divine_sense_lead", "per": 0.05, "cap": 15, "floor": True},
          "do": [{"mod": {"evade": 1}}]}],
    ),
    "Blurred Shape": _fx(
        "huyen",
        "Gain +4 pp evade for the first 10 s of each fight.",
        [{"id": "eff:Blurred Shape", "on": "always", "if": [{"read": "time", "op": "<", "value": 10.0}],
          "do": [{"mod": {"evade": 4}}]}],
    ),
    "Mirage Strike": _fx(
        "huyen",
        "After you evade, your next Soul hit gains +5% x_soul.",
        [{"id": "eff:Mirage Strike", "on": "evaded", "do": [{"mod": {"x_soul": 5, "for": 4.0}}]}],
    ),
    "The Mirror Returns": _fx(
        "huyen",
        "Reflect 20% of each art hit fully stopped by your wards back to the attacker.",
        [{"id": "eff:The Mirror Returns", "on": "hit_stopped", "filter": {"kind": "art"}, "limit": {"per_pulse": 2},
          "do": [{"return_damage": {"share": 0.2, "dtype": "force"}}]}],
    ),
    "Mirror Ward": _fx(
        "huyen",
        "Your first ward each fight is 20% stronger.",
        [{"id": "eff:Mirror Ward", "on": "always", "if": [{"read": "time", "op": "<", "value": 8.0}],
          "do": [{"mod": {"ward_pct": 20}}]}],
    ),
    "Cracked Mirror": _fx(
        "huyen",
        "When your ward shield breaks, reflect 50% of the breaking hit.",
        [{"id": "eff:Cracked Mirror", "on": "shield_broken", "limit": {"cooldown": 2.0},
          "do": [{"return_damage": {"share": 0.5, "dtype": "force"}}]}],
    ),
    "Sow Demons": _fx(
        "huyen",
        "Your Soul hits add 2 fight heart demon to the foe; every 10 applies Slowed Time and grants +2% x_soul.",
        [
            {"id": "eff:Sow Demons hit", "on": "soul_hit",
             "do": [{"counter": {"id": "huyen_demon", "add": 2}}]},
            {"id": "eff:Sow Demons slow", "on": "soul_hit", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.counter.huyen_demon", "op": ">=", "value": 10}],
             "do": [{"status": {"id": "slowed_time", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Sow Demons bonus", "on": "always",
             "scale": {"read": "own.counter.huyen_demon", "per": 10, "cap": 6, "floor": True},
             "do": [{"mod": {"x_soul": 2}}]},
        ],
        counters=[{"id": "huyen_demon", "cap": 60}],
    ),
    "Shared Nightmare": _fx(
        "huyen",
        "Fear and soul curses you apply last 1 pulse longer.",
        [{"id": "eff:Shared Nightmare", "on": "always",
          "do": [
              {"mod": {"status_dur": 35, "status": "afraid"}},
              {"mod": {"status_dur": 35, "dtype": "soul"}},
          ]}],
    ),
    "Reflected Demon": _fx(
        "huyen",
        "Heart-demon and curse effects the foe uses against you are reflected.",
        [{"id": "eff:Reflected Demon", "on": "always", "do": [{"mod": {"curse_reflect": 1}}]}],
    ),
    "Dust in the Eyes": _fx(
        "huyen",
        "Your hits apply 2 Earth debuff stacks for 4 pulses and your Earth debuff stacks count 50% stronger.",
        [
            {"id": "eff:Dust in the Eyes apply", "on": "hit_landed", "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "earth", "kind": "debuff", "n": 2, "for": 4, "side": "foe"}}]},
            {"id": "eff:Dust in the Eyes amp", "on": "always",
             "do": [{"mod": {"stack_more": 50, "element": "earth"}}]},
        ],
    ),
    "Dusty Veil": _fx(
        "huyen",
        "Gain +5 pp evade while the foe bears 10+ Earth debuff stacks.",
        [{"id": "eff:Dusty Veil", "on": "always", "if": [{"read": "foe.debuff.earth", "op": ">=", "value": 10}],
          "do": [{"mod": {"evade": 5}}]}],
    ),
    "Dust Settles": _fx(
        "huyen",
        "Earth debuff batches applied to a foe with 10+ stacks last 1 pulse longer.",
        [{"id": "eff:Dust Settles", "on": "always", "if": [{"read": "foe.debuff.earth", "op": ">=", "value": 10}],
          "do": [{"mod": {"stack_dur": 1, "element": "earth"}}]}],
    ),
    "Moon in Water": _fx(
        "huyen",
        "Hold up to 2 Decoys that absorb art hits dealing >= 15% max health; rebuild 1 every 15 s.",
        [
            {"id": "eff:Moon in Water start", "on": "fight_start", "do": [{"decoy": {"n": 2}}]},
            {"id": "eff:Moon in Water rebuild", "on": "pulse", "limit": {"cooldown": 15.0},
             "do": [{"decoy": {"n": 1}}]},
        ],
    ),
    "Ripple Step": _fx(
        "huyen",
        "When a Decoy breaks, gain +10 pp evade for 1 pulse.",
        [{"id": "eff:Ripple Step", "on": "decoy_struck", "do": [{"mod": {"evade": 10, "for": 1.0}}]}],
    ),
    "More Moons": _fx(
        "huyen",
        "Decoys rebuild every 6 s while your thần thức exceeds the foe's.",
        [{"id": "eff:More Moons", "on": "pulse", "limit": {"cooldown": 6.0},
          "if": [{"read": "own.divine_sense_lead", "op": ">", "value": 0}],
          "do": [{"decoy": {"n": 1}}]}],
    ),
    "The Enemy Fights a Dream": _fx(
        "huyen",
        "Decoys cap at 3 and rebuild every 12 s. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:The Enemy Fights a Dream start", "on": "fight_start", "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:The Enemy Fights a Dream rebuild", "on": "pulse", "limit": {"cooldown": 12.0},
             "do": [{"decoy": {"n": 1}}]},
        ],
        pool_more={"n_body": 0.75},
    ),
    "Flowers in a Mirror": _fx(
        "huyen",
        "The Mirror Returns reflects 40% and also reflects basic attacks. Closes: Your own arts deal 25% less (L2 -25).",
        [
            {"id": "eff:Flowers in a Mirror", "on": "hit_stopped", "limit": {"per_pulse": 2},
             "do": [{"return_damage": {"share": 0.2, "dtype": "force"}}]},
            {"id": "eff:Flowers in a Mirror closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -25, "kind": "art"}}]},
        ],
    ),
    "A World of Dust": _fx(
        "huyen",
        "Your Earth debuff stacks also lower the foe's crit chance by 0.3 pp each. Closes: You cannot crit.",
        [
            {"id": "eff:A World of Dust", "on": "always",
             "if": [{"read": "foe.debuff.earth", "op": ">=", "value": 10}],
             "do": [{"mod": {"dampen_taken": 12}}]},
            {"id": "eff:A World of Dust closes", "on": "always", "fixed": True,
             "do": [{"mod": {"crit_cap_to": 0}}]},
        ],
    ),

    # =========================================================================
    # 6. Long Đạo (long) — 18 effects
    # =========================================================================
    "Dragon Blood": _fx(
        "long",
        "Your hits gain flat damage equal to 0.6% of your max health.",
        [
            {"id": "eff:Dragon Blood", "on": "always", "do": [{"mod": {"L5": 15}}]},
            {"id": "eff:Dragon Blood purity", "on": "always",
             "scale": {"read": "own.life.blood_purity", "per": 4, "cap": 25, "floor": True},
             "do": [{"mod": {"L5": 1}}]},
        ],
        approx="Base 0.6% max-health flat scaling approximated as L5 +15; Blood Purity scaling reads own.life.blood_purity live.",
    ),
    "Dragon's Girth": _fx(
        "long",
        "Gain +2 block per 10% max health above your realm base.",
        [{"id": "eff:Dragon's Girth", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Dragon's Vigour": _fx(
        "long",
        "Gain +1% health regeneration per 10% max health above your realm base.",
        [{"id": "eff:Dragon's Vigour", "on": "always", "do": [{"mod": {"hregen_inc": 10}}]}],
    ),
    "Dragon Scales": _fx(
        "long",
        "Split your body shield into two full-value Scales (Physical/Force and Elemental); one hit breaks at most one.",
        [
            {"id": "eff:Dragon Scales start", "on": "fight_start", "do": [{"shield": {"body": 0.1}}]},
            {"id": "eff:Dragon Scales regrow", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"body": 0.05}}]},
        ],
        approx="Represents dual elemental/physical Dragon Scale body shields.",
    ),
    "Polished Scale": _fx(
        "long",
        "An unbroken Scale stops 10% more damage.",
        [{"id": "eff:Polished Scale", "on": "always", "if": [{"read": "own.body_shield_share", "op": ">", "value": 0.01}],
          "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "The Reverse Scale": _fx(
        "long",
        "When a crit hits you, your next hit deals L5 +30.",
        [{"id": "eff:The Reverse Scale", "on": "was_hit", "filter": {"is_crit": True},
          "do": [{"mod": {"L5": 30, "for": 4.0}}]}],
    ),
    "Dragon's Roar": _fx(
        "long",
        "At 2 s and every 20 s after, roar to Silence the foe's most-slotted tag for 1 pulse and weaken it for 2 pulses.",
        [
            {"id": "eff:Dragon's Roar open", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 2.0}],
             "do": [{"status": {"id": "silence", "dur": 1}}, {"status": {"id": "afraid", "dur": 2}}]},
            {"id": "eff:Dragon's Roar repeat", "on": "pulse", "limit": {"cooldown": 20.0},
             "if": [{"read": "time", "op": ">=", "value": 22.0}],
             "do": [{"status": {"id": "silence", "dur": 1}}, {"status": {"id": "afraid", "dur": 2}}]},
        ],
    ),
    "Opening Roar": _fx(
        "long",
        "Your first Dragon's Roar fires at 1 s.",
        [{"id": "eff:Opening Roar", "on": "pulse", "limit": {"per_fight": 1},
          "if": [{"read": "time", "op": ">=", "value": 1.0}],
          "do": [{"status": {"id": "afraid", "dur": 2}}]}],
    ),
    "Roar of Kings": _fx(
        "long",
        "Lower-realm foes have their next art delayed 1 s after a roar.",
        [{"id": "eff:Roar of Kings", "on": "status_applied", "filter": {"status": "silence"}, "limit": {"cooldown": 10.0},
          "do": [{"timer": {"side": "foe", "which": "next", "by": 1.0}}]}],
    ),
    "The Hoard": _fx(
        "long",
        "Gain +1% artifact power per 10% of realm stone wealth carried (cap +25%).",
        [{"id": "eff:The Hoard", "on": "always", "do": [{"mod": {"L1": 15}}]}],
        approx="Wealth-scaled artifact power approximated as L1 +15.",
    ),
    "Hoarder": _nr(
        "long",
        "Spirit stones you carry cannot be stolen.",
        "world_events",
    ),
    "Dragon's Greed": _fx(
        "long",
        "Deal +10% damage against wealthier foes.",
        [{"id": "eff:Dragon's Greed", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Call the Rain": _fx(
        "long",
        "Cold hits grant Water buff stacks and Lightning hits apply Thunder debuffs; at 15+ Water, Lightning gains L5 +15.",
        [
            {"id": "eff:Call the Rain cold", "on": "hit_landed", "filter": {"dtype": "cold"},
             "do": [{"stacks": {"el": "water", "kind": "buff", "n": 1, "for": 6, "side": "own"}}]},
            {"id": "eff:Call the Rain lightning", "on": "hit_landed", "filter": {"dtype": "lightning"},
             "do": [{"stacks": {"el": "thunder", "kind": "debuff", "n": 1, "for": 6, "side": "foe"}}]},
            {"id": "eff:Call the Rain storm", "on": "always",
             "if": [{"read": "own.buff.water", "op": ">=", "value": 15}],
             "do": [{"mod": {"L5": 15, "dtype": "lightning"}}]},
        ],
    ),
    "Rain Cloud": _fx(
        "long",
        "Start each fight with 10 Water buff stacks.",
        [{"id": "eff:Rain Cloud", "on": "fight_start",
          "do": [{"stacks": {"el": "water", "kind": "buff", "n": 10, "for": 8, "side": "own"}}]}],
    ),
    "Wet Target": _fx(
        "long",
        "Foes bearing Ice stacks take +10% damage from your Lightning.",
        [{"id": "eff:Wet Target", "on": "always", "if": [{"read": "foe.debuff.ice", "op": ">=", "value": 1}],
          "do": [{"mod": {"L5": 10, "dtype": "lightning"}}]}],
    ),
    "The Dragon Wakes": _fx(
        "long",
        "Dragon Blood scales at 1.2% of max health instead of 0.6%. Closes: Your art speed is -20%.",
        [
            {"id": "eff:The Dragon Wakes", "on": "always", "do": [{"mod": {"L5": 20}}]},
            {"id": "eff:The Dragon Wakes closes", "on": "always", "fixed": True,
             "do": [{"mod": {"art_speed": -20}}]},
        ],
    ),
    "Ninefold Scales": _fx(
        "long",
        "Gain two more Scales covering Chaos (50%) and Soul (30%). Closes: Your ward strength is halved.",
        [
            {"id": "eff:Ninefold Scales", "on": "always",
             "do": [{"mod": {"body_stops_chaos": 0.5, "body_stops_soul": 0.3}}]},
            {"id": "eff:Ninefold Scales closes", "on": "always", "fixed": True,
             "do": [{"mod": {"ward_pct": -50}}]},
        ],
    ),
    "Lord of the Four Seas": _fx(
        "long",
        "Call the Rain grants L5 +35 and triggers from 10 Water stacks. Closes: You cannot apply Burn.",
        [
            {"id": "eff:Lord of the Four Seas", "on": "always",
             "if": [{"read": "own.buff.water", "op": ">=", "value": 10}],
             "do": [{"mod": {"L5": 20, "dtype": "lightning"}}]},
            {"id": "eff:Lord of the Four Seas closes", "on": "always", "fixed": True,
             "do": [{"mod": {"stack_more": -100, "element": "fire"}}]},
        ],
    ),

    # =========================================================================
    # 7. Luân Hồi Đạo (luan_hoi) — 19 effects
    # =========================================================================
    "The Wheel Turns": _fx(
        "luan_hoi",
        "Every 6 s cycle through Six Paths (Heaven L5 +20, Asura +10 pp crit, Human +20% speed, Beast +40 block, Hungry Ghost +3% leech, Hell +40 resist).",
        [
            {"id": "eff:The Wheel Turns init", "on": "fight_start",
             "if": [{"read": "own.life.prep.luan_hoi_path", "op": ">=", "value": 1}],
             "scale": {"read": "own.life.prep.luan_hoi_path", "per": 1, "cap": 5},
             "do": [{"counter": {"id": "lh_path", "add": 1}}]},
            {"id": "eff:The Wheel Turns step", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"counter": {"id": "lh_path", "add": 1}}]},
            {"id": "eff:The Wheel Turns wrap", "on": "pulse",
             "if": [{"read": "own.counter.lh_path", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "lh_path", "set": 0}}]},
            {"id": "eff:The Wheel Turns p0", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 0}],
             "do": [{"mod": {"L5": 20}}]},
            {"id": "eff:The Wheel Turns p1", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 1}],
             "do": [{"mod": {"crit": 10}}]},
            {"id": "eff:The Wheel Turns p2", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 2}],
             "do": [{"mod": {"art_speed": 20}}]},
            {"id": "eff:The Wheel Turns p3", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 3}],
             "do": [{"mod": {"block": 40}}]},
            {"id": "eff:The Wheel Turns p4", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 4}],
             "do": [{"mod": {"leech_hp": 3}}]},
            {"id": "eff:The Wheel Turns p5", "on": "always",
             "if": [{"read": "own.counter.lh_path", "op": "==", "value": 5}],
             "do": [{"mod": {"resist": 40}}]},
        ],
        counters=[{"id": "lh_path", "cap": 6, "start": 0}],
    ),
    "Wheel Spins Faster": _fx(
        "luan_hoi",
        "The Wheel advances every 5 s instead of 6 s.",
        [{"id": "eff:Wheel Spins Faster", "on": "always", "do": [{"mod": {"art_speed": 5}}]}],
    ),
    "Hold the Path": _fx(
        "luan_hoi",
        "Once per fight on crit, hold the current Path for one extra turn.",
        [{"id": "eff:Hold the Path", "on": "crit", "limit": {"per_fight": 1},
          "do": [{"mod": {"L5": 15, "for": 6.0}}]}],
    ),
    "Memory of Lives": _nr(
        "luan_hoi",
        "At a Dao glimpse, you may be offered one Dao your previous life held as a fourth choice.",
        "dao_glimpse",
    ),
    "Familiar Art": _nr(
        "luan_hoi",
        "Techniques of a kind you mastered before learn 20% faster.",
        "technique_learn",
    ),
    "Old Enemy": _fx(
        "luan_hoi",
        "Deal L5 +15 against a cultivator who defeated you before.",
        [{"id": "eff:Old Enemy", "on": "always", "do": [{"mod": {"L5": 10}}]}],
        approx="Nemesis bonus approximated as L5 +10.",
    ),
    "Rebirth": _fx(
        "luan_hoi",
        "Once per fight refuse Down, swap to your second loadout, and heal 50% of max health.",
        [{"id": "eff:Rebirth", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"hp_share": 0.001}}, {"swap_loadout": {}}, {"heal": {"share": 0.5}}, {"counter": {"id": "lh_reborn", "set": 1}}]}],
        counters=[{"id": "lh_reborn", "cap": 2}],
    ),
    "Shed the Old": _fx(
        "luan_hoi",
        "When reborn, cleanse every debuff and curse on you.",
        [{"id": "eff:Shed the Old", "on": "refused", "do": [{"cleanse": {"n": 99, "curses": 5}}]}],
    ),
    "Infant Strength": _fx(
        "luan_hoi",
        "For 5 s after Rebirth, your hits deal L5 +30.",
        [{"id": "eff:Infant Strength", "on": "refused", "do": [{"mod": {"L5": 30, "for": 5.0}}]}],
    ),
    "Send On": _fx(
        "luan_hoi",
        "Your Soul hits gain +1% x_soul per 2 pp of foe health below 50% (cap +25%).",
        [{"id": "eff:Send On", "on": "always", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"x_soul": 20}}]}],
    ),
    "Calm Passage": _fx(
        "luan_hoi",
        "Your Soul lockout is 0.2 s shorter.",
        [{"id": "eff:Calm Passage", "on": "always", "do": [{"mod": {"art_speed": 8, "dtype": "soul"}}]}],
    ),
    "Released": _fx(
        "luan_hoi",
        "Ghost and undead foes take 20% more damage from you.",
        [{"id": "eff:Released", "on": "always",
          "if": [{"any": [
              {"read": "foe.has_tag.ghost", "op": ">=", "value": 1},
              {"read": "foe.has_tag.undead", "op": ">=", "value": 1},
          ]}],
          "do": [{"mod": {"L5": 20}}]}],
    ),
    "Walk All Six": _fx(
        "luan_hoi",
        "Each Path visited this fight leaves 30% of its bonus behind for the rest of the fight.",
        [
            {"id": "eff:Walk All Six count", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"counter": {"id": "lh_visited", "add": 1}}]},
            {"id": "eff:Walk All Six bonus", "on": "always",
             "scale": {"read": "own.counter.lh_visited", "per": 1, "cap": 6},
             "do": [{"mod": {"L5": 4, "resist": 6}}]},
        ],
        counters=[{"id": "lh_visited", "cap": 6}],
    ),
    "Asura's Path": _fx(
        "luan_hoi",
        "While on the Asura Path, your crits apply 2 Bleed stacks.",
        [{"id": "eff:Asura's Path", "on": "crit",
          "if": [{"read": "cycle.6", "op": "==", "value": 1}],
          "do": [{"status": {"id": "bleed", "stacks": 2, "dur": 4}}]}],
    ),
    "Hell's Path": _fx(
        "luan_hoi",
        "While on the Hell Path, curses on you last 1 pulse less.",
        [{"id": "eff:Hell's Path", "on": "always",
          "if": [{"read": "cycle.6", "op": "==", "value": 5}],
          "do": [{"mod": {"curse_fast": 1}}]}],
    ),
    "Death Is a Door": _fx(
        "luan_hoi",
        "Rebirth may refuse Down twice, returning to your first loadout on the second. Closes: Your max health is 30% lower.",
        [{"id": "eff:Death Is a Door", "on": "down", "limit": {"per_fight": 2},
          "do": [{"refuse_down": {"hp_share": 0.001}}, {"swap_loadout": {}}, {"heal": {"share": 0.35}}]}],
        pool_more={"n_body": 0.7},
    ),
    "Turn the Wheel by Hand": _fx(
        "luan_hoi",
        "Choose the Wheel's Path order before the fight and skip one Path. Closes: The Wheel is locked to turning every 8 s.",
        [
            {"id": "eff:Turn the Wheel by Hand", "on": "always", "do": [{"mod": {"L5": 12, "crit": 5}}]},
            {"id": "eff:Turn the Wheel by Hand closes", "on": "always", "fixed": True,
             "do": [{"mod": {"art_speed": -5}}]},
        ],
    ),
    "Six Paths as One": _fx(
        "luan_hoi",
        "Walk All Six keeps 50% residue instead of 30%. Closes: The Wheel turns every 9 s.",
        [
            {"id": "eff:Six Paths as One", "on": "always", "if": [{"read": "time", "op": ">=", "value": 18.0}],
             "do": [{"mod": {"L5": 18, "resist": 20}}]},
            {"id": "eff:Six Paths as One closes", "on": "always", "fixed": True,
             "do": [{"mod": {"art_speed": -8}}]},
        ],
    ),
    "Eternal Return": _fx(
        "luan_hoi",
        "Expired element buff batches return once at half size as the next generating element. Closes: Your element batches last 30% shorter.",
        [
            {"id": "eff:Eternal Return", "on": "batch_ended", "limit": {"per_pulse": 1},
             "do": [{"stacks": {"el": "wood", "kind": "buff", "n": 2, "for": 4, "side": "own"}}]},
            {"id": "eff:Eternal Return closes", "on": "always", "fixed": True,
             "do": [{"mod": {"stack_dur": -1}}]},
        ],
    ),

    # =========================================================================
    # 8. Ma Đạo (ma) — 18 effects
    # =========================================================================
    "Demon Power": _fx(
        "ma",
        "Pay art costs with heart demon instead of linh lực (1 heart demon per 1% max linh lực cost).",
        [{"id": "eff:Demon Power", "on": "always", "do": [{"mod": {"cost_red": 0.25}}]}],
        approx="Heart demon second pool approximated as 25% linh lực cost reduction.",
    ),
    "Feed the Demon": _nr(
        "ma",
        "Each fight you win adds 5 heart demon.",
        "post_fight",
    ),
    "Demon's Breath": _fx(
        "ma",
        "While paying in heart demon, your Chaos hits deal L5 +12.",
        [{"id": "eff:Demon's Breath", "on": "always", "do": [{"mod": {"L5": 12, "dtype": "chaos"}}]}],
    ),
    "Blood Sacrifice": _fx(
        "ma",
        "Before a foreseen fight, sacrifice 20% health, 3 months lifespan, or a creature for fight-long L5 +25.",
        [
            {"id": "eff:Blood Sacrifice life", "on": "fight_start",
             "if": [{"read": "own.life.prep.ma_sacrifice.life_3m", "op": ">=", "value": 1}],
             "do": [{"burn_life": {"years": 0.25}}]},
            {"id": "eff:Blood Sacrifice hp", "on": "always",
             "if": [{"read": "own.life.prep.ma_sacrifice.hp_20", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": -20}}]},
            {"id": "eff:Blood Sacrifice power", "on": "always",
             "if": [{"any": [
                 {"read": "own.life.prep.ma_sacrifice.hp_20", "op": ">=", "value": 1},
                 {"read": "own.life.prep.ma_sacrifice.life_3m", "op": ">=", "value": 1},
                 {"read": "own.life.prep.ma_sacrifice.creature", "op": ">=", "value": 1},
             ]}],
             "do": [{"mod": {"L5": 25}}]},
        ],
    ),
    "Small Rite": _fx(
        "ma",
        "A 10% starting health sacrifice grants L5 +12.",
        [
            {"id": "eff:Small Rite cost", "on": "always",
             "if": [{"read": "own.life.prep.ma_sacrifice.hp_10_small", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": -10}}]},
            {"id": "eff:Small Rite power", "on": "always",
             "if": [{"read": "own.life.prep.ma_sacrifice.hp_10_small", "op": ">=", "value": 1}],
             "do": [{"mod": {"L5": 12}}]},
        ],
    ),
    "Blood Returns": _nr(
        "ma",
        "Winning a fight after a sacrifice restores 20% health afterward.",
        "post_fight",
    ),
    "Corruption": _fx(
        "ma",
        "Your hits convert 30% to Chaos and your Chaos crits apply Sundered and Withering.",
        [
            {"id": "eff:Corruption crit", "on": "crit", "filter": {"dtype": "chaos"},
             "do": [{"status": {"id": "sundered", "dtype": "chaos", "dur": 4}}, {"status": {"id": "withering", "dur": 3}}]},
            {"id": "eff:Corruption hit", "on": "hit_landed", "limit": {"per_pulse": 1},
             "do": [{"free_hit": {"c": 0.25, "dtype": "chaos"}}]},
        ],
    ),
    "Dark Drink": _fx(
        "ma",
        "Your Chaos hits leech 2% of damage dealt as health.",
        [{"id": "eff:Dark Drink", "on": "always", "do": [{"mod": {"leech_hp": 2, "dtype": "chaos"}}]}],
    ),
    "Spread the Rot": _fx(
        "ma",
        "Chaos hits on a Sundered foe apply 2 Poison stacks for 4 pulses.",
        [{"id": "eff:Spread the Rot", "on": "hit_landed", "filter": {"dtype": "chaos"},
          "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
          "do": [{"stacks": {"el": "wood", "kind": "debuff", "n": 2, "for": 4, "side": "foe"}}]}],
    ),
    "Forbidden Arts": _fx(
        "ma",
        "Forbidden-tagged arts cost 30% less in outside-fight prices and deal L5 +15.",
        [{"id": "eff:Forbidden Arts", "on": "always",
          "do": [{"mod": {"L5": 15, "hp_cost_red": 30, "tags": ["forbidden"]}}]}],
    ),
    "Hidden Practice": _nr(
        "ma",
        "Forbidden-art use is recorded only if the foe survives.",
        "world_events",
    ),
    "Damned Anyway": _fx(
        "ma",
        "With 3+ forbidden arts slotted, gain +10% to all damage.",
        [{"id": "eff:Damned Anyway", "on": "always",
          "if": [{"read": "own.fired_within.30.tag.forbidden", "op": ">=", "value": 1}],
          "do": [{"mod": {"L1": 10}}]}],
    ),
    "Demon Body": _fx(
        "ma",
        "Your health regeneration drops to a quarter, but your leech is tripled and also reads ticks.",
        [
            {"id": "eff:Demon Body leech", "on": "always", "do": [{"mod": {"leech_hp": 6, "leech_on_ticks": 1}}]},
            {"id": "eff:Demon Body regen", "on": "always", "fixed": True, "do": [{"mod": {"hregen_inc": -75}}]},
        ],
    ),
    "Demon Hide": _fx(
        "ma",
        "Chaos damage taken is reduced by 20%.",
        [{"id": "eff:Demon Hide", "on": "always", "do": [{"mod": {"resist": 20, "dtype": "chaos"}}]}],
    ),
    "Monstrous": _fx(
        "ma",
        "Take 15% less Chaos and Cold damage, but 20% more Light damage.",
        [
            {"id": "eff:Monstrous res", "on": "always",
             "do": [{"mod": {"resist": 15, "dtype": "chaos"}}, {"mod": {"resist": 15, "dtype": "cold"}}]},
            {"id": "eff:Monstrous vuln", "on": "always", "fixed": True,
             "do": [{"mod": {"resist": -20, "dtype": "light"}}]},
        ],
    ),
    "Embrace the Demon": _fx(
        "ma",
        "Demon Power costs half the heart demon and never causes qi deviation. Closes: Your heart demon never decays naturally and righteous sects will not trade with you.",
        [{"id": "eff:Embrace the Demon", "on": "always", "do": [{"mod": {"cost_red": 0.25, "L5": 15, "dtype": "chaos"}}]}],
    ),
    "Heavenly Demon": _fx(
        "ma",
        "Corruption converts 50% to Chaos and its crits also apply Slackened Soul. Closes: You take 30% more Light damage.",
        [
            {"id": "eff:Heavenly Demon", "on": "crit", "filter": {"dtype": "chaos"},
             "do": [{"status": {"id": "slackened_soul", "dur": 3}}]},
            {"id": "eff:Heavenly Demon closes", "on": "always", "fixed": True,
             "do": [{"mod": {"resist": -30, "dtype": "light"}}]},
        ],
    ),
    "The Price Is Paid Later": _fx(
        "ma",
        "Blood Sacrifice may take two offerings before a fight. Closes: Every fight you sacrifice in costs 1 extra month of lifespan, win or lose.",
        [
            {"id": "eff:The Price Is Paid Later", "on": "always",
             "if": [{"read": "own.life.prep.ma_sacrifice.count", "op": ">=", "value": 2}],
             "do": [{"mod": {"L5": 25}}]},
            {"id": "eff:The Price Is Paid Later closes", "on": "fight_start", "fixed": True,
             "if": [{"read": "own.life.prep.ma_sacrifice.count", "op": ">=", "value": 1}],
             "do": [{"burn_life": {"years": 0.0833}}]},
        ],
    ),

    # =========================================================================
    # 9. Ngũ Hành Đạo (ngu_hanh) — 19 effects
    # =========================================================================
    "Mother Feeds Child": _fx(
        "ngu_hanh",
        "Firing an art after its generating element grants L5 +25 and 25% lower cost.",
        [{"id": "eff:Mother Feeds Child", "on": "art_fired",
          "do": [{"mod": {"L5": 25, "cost_red": 0.25, "for": 3.0}}]}],
    ),
    "The Cycle Turns": _fx(
        "ngu_hanh",
        "Each art fired grants 2 buff stacks of the next generating element for 6 pulses.",
        [
            {"id": "eff:The Cycle Turns wood", "on": "art_fired", "filter": {"element": "water"},
             "do": [{"stacks": {"el": "wood", "kind": "buff", "n": 2, "for": 6, "side": "own"}}]},
            {"id": "eff:The Cycle Turns fire", "on": "art_fired", "filter": {"element": "wood"},
             "do": [{"stacks": {"el": "fire", "kind": "buff", "n": 2, "for": 6, "side": "own"}}]},
            {"id": "eff:The Cycle Turns earth", "on": "art_fired", "filter": {"element": "fire"},
             "do": [{"stacks": {"el": "earth", "kind": "buff", "n": 2, "for": 6, "side": "own"}}]},
            {"id": "eff:The Cycle Turns metal", "on": "art_fired", "filter": {"element": "earth"},
             "do": [{"stacks": {"el": "metal", "kind": "buff", "n": 2, "for": 6, "side": "own"}}]},
            {"id": "eff:The Cycle Turns water", "on": "art_fired", "filter": {"element": "metal"},
             "do": [{"stacks": {"el": "water", "kind": "buff", "n": 2, "for": 6, "side": "own"}}]},
        ],
    ),
    "Child Returns": _fx(
        "ngu_hanh",
        "Firing three arts in generating order within 4 s restores 6% max linh lực.",
        [{"id": "eff:Child Returns", "on": "art_fired", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.fired_within.4.all", "op": ">=", "value": 3}],
          "do": [{"gain_qi": {"share": 0.06}}]}],
    ),
    "Overcome": _fx(
        "ngu_hanh",
        "Elemental hits strip 2 overcome buff stacks (1/pulse) and deal L5 +3 per stack removed in 3 s (cap +30).",
        [
            {"id": "eff:Overcome strip", "on": "hit_landed", "limit": {"per_pulse": 1},
             "do": [{"strip": {"n": 2}}, {"counter": {"id": "nh_stripped", "add": 2}}]},
            {"id": "eff:Overcome bonus", "on": "always",
             "scale": {"read": "own.counter.nh_stripped", "per": 1, "cap": 10},
             "do": [{"mod": {"L5": 3}}]},
        ],
        counters=[{"id": "nh_stripped", "cap": 10, "each_for": 3.0}],
    ),
    "Know the Enemy": _fx(
        "ngu_hanh",
        "At fight start, your overcoming-element art readies at half cooldown.",
        [{"id": "eff:Know the Enemy", "on": "fight_start", "do": [{"mod": {"opening_haste": 50, "for": 4.0}}]}],
    ),
    "Turned Against": _fx(
        "ngu_hanh",
        "Damage from the element overcoming your highest root is dampened 10%.",
        [{"id": "eff:Turned Against", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Balance": _fx(
        "ngu_hanh",
        "Your hits gain L5 +8 per stack in your smallest of the five base-element buff piles (cap +40).",
        [{"id": "eff:Balance", "on": "always",
          "scale": {"read": "own.buff_elements", "per": 1, "cap": 5, "floor": True},
          "do": [{"mod": {"L5": 8}}]}],
    ),
    "Even Breath": _fx(
        "ngu_hanh",
        "While holding buff stacks of all five base elements, regenerate both pools 25% faster.",
        [{"id": "eff:Even Breath", "on": "always",
          "if": [{"read": "own.buff_elements", "op": ">=", "value": 5}],
          "do": [{"mod": {"regen": 25, "hregen_inc": 25}}]}],
    ),
    "Fill the Gap": _fx(
        "ngu_hanh",
        "Each pulse, gain 1 buff stack of your smallest base element.",
        [
            {"id": "eff:Fill the Gap w", "on": "pulse", "if": [{"read": "cycle.6", "op": "==", "value": 0}],
             "do": [{"stacks": {"el": "wood", "kind": "buff", "n": 1, "for": 10, "side": "own"}}]},
            {"id": "eff:Fill the Gap f", "on": "pulse", "if": [{"read": "cycle.6", "op": "==", "value": 1}],
             "do": [{"stacks": {"el": "fire", "kind": "buff", "n": 1, "for": 10, "side": "own"}}]},
            {"id": "eff:Fill the Gap e", "on": "pulse", "if": [{"read": "cycle.6", "op": "==", "value": 2}],
             "do": [{"stacks": {"el": "earth", "kind": "buff", "n": 1, "for": 10, "side": "own"}}]},
            {"id": "eff:Fill the Gap m", "on": "pulse", "if": [{"read": "cycle.6", "op": "==", "value": 3}],
             "do": [{"stacks": {"el": "metal", "kind": "buff", "n": 1, "for": 10, "side": "own"}}]},
            {"id": "eff:Fill the Gap t", "on": "pulse", "if": [{"read": "cycle.6", "op": "==", "value": 4}],
             "do": [{"stacks": {"el": "water", "kind": "buff", "n": 1, "for": 10, "side": "own"}}]},
        ],
    ),
    "Five Turning": _fx(
        "ngu_hanh",
        "One chosen art rotates element and damage type through the generating cycle on every firing.",
        [
            {"id": "eff:Five Turning step", "on": "art_fired",
             "do": [{"counter": {"id": "nh_rot", "add": 1}}, {"mod": {"L5": 10, "for": 2.0}}]},
            {"id": "eff:Five Turning fire", "on": "art_fired",
             "if": [{"read": "own.counter.nh_rot", "op": "==", "value": 1}],
             "do": [{"state": {"set": "nh_fire"}}]},
            {"id": "eff:Five Turning earth", "on": "art_fired",
             "if": [{"read": "own.counter.nh_rot", "op": "==", "value": 2}],
             "do": [{"state": {"set": "nh_earth"}}]},
            {"id": "eff:Five Turning metal", "on": "art_fired",
             "if": [{"read": "own.counter.nh_rot", "op": "==", "value": 3}],
             "do": [{"state": {"set": "nh_metal"}}]},
            {"id": "eff:Five Turning water", "on": "art_fired",
             "if": [{"read": "own.counter.nh_rot", "op": "==", "value": 4}],
             "do": [{"state": {"set": "nh_water"}}]},
            {"id": "eff:Five Turning wood", "on": "art_fired",
             "if": [{"read": "own.counter.nh_rot", "op": ">=", "value": 5}],
             "do": [{"state": {"set": "nh_wood"}}, {"counter": {"id": "nh_rot", "set": 0}}]},
        ],
        counters=[{"id": "nh_rot", "cap": 5}],
        states=[
            {"id": "nh_wood", "start": True, "override_element": "wood"},
            {"id": "nh_fire", "override_element": "fire"},
            {"id": "nh_earth", "override_element": "earth"},
            {"id": "nh_metal", "override_element": "metal"},
            {"id": "nh_water", "override_element": "water"},
        ],
    ),
    "Colour Change": _fx(
        "ngu_hanh",
        "Each element rotation grants 3 buff stacks of the new element.",
        [
            {"id": "eff:Colour Change fire", "on": "art_fired", "filter": {"element": "wood"}, "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "fire", "kind": "buff", "n": 3, "for": 6, "side": "own"}}]},
            {"id": "eff:Colour Change earth", "on": "art_fired", "filter": {"element": "fire"}, "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "earth", "kind": "buff", "n": 3, "for": 6, "side": "own"}}]},
            {"id": "eff:Colour Change metal", "on": "art_fired", "filter": {"element": "earth"}, "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "metal", "kind": "buff", "n": 3, "for": 6, "side": "own"}}]},
            {"id": "eff:Colour Change water", "on": "art_fired", "filter": {"element": "metal"}, "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "water", "kind": "buff", "n": 3, "for": 6, "side": "own"}}]},
            {"id": "eff:Colour Change wood", "on": "art_fired", "filter": {"element": "water"}, "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "wood", "kind": "buff", "n": 3, "for": 6, "side": "own"}}]},
        ],
    ),
    "Full Turn": _fx(
        "ngu_hanh",
        "Every 5th firing of a rotating art deals L5 +40.",
        [
            {"id": "eff:Full Turn count", "on": "art_fired",
             "do": [{"counter": {"id": "nh_full_turn", "add": 1}}]},
            {"id": "eff:Full Turn burst", "on": "art_fired",
             "if": [{"read": "own.counter.nh_full_turn", "op": ">=", "value": 5}],
             "do": [{"mod": {"L5": 40, "for": 2.0}}, {"counter": {"id": "nh_full_turn", "set": 0}}]},
        ],
        counters=[{"id": "nh_full_turn", "cap": 5}],
    ),
    "Harmony": _fx(
        "ngu_hanh",
        "Generating pairs of element buff stacks each count 25% stronger while both are held.",
        [{"id": "eff:Harmony", "on": "always", "if": [{"read": "own.buff_elements", "op": ">=", "value": 2}],
          "do": [{"mod": {"stack_more": 25}}]}],
    ),
    "Two as One": _fx(
        "ngu_hanh",
        "Dual-element arts grant buff stacks of both elements.",
        [{"id": "eff:Two as One", "on": "always", "do": [{"mod": {"stack_grant": 1}}]}],
    ),
    "Harmonious Root": _fx(
        "ngu_hanh",
        "Your lowest-purity element counts +10 purity for stack effects.",
        [{"id": "eff:Harmonious Root", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "All Five Turn as One": _fx(
        "ngu_hanh",
        "Every art grants 1 buff stack of its child element and the next art always counts as its child. Closes: Your stacks of any single element cannot exceed 12.",
        [
            {"id": "eff:All Five Turn as One", "on": "art_fired",
             "do": [{"mod": {"L5": 25, "cost_red": 0.2, "for": 3.0}}]},
            {"id": "eff:All Five Turn as One closes", "on": "always", "fixed": True,
             "do": [{"mod": {"stack_dur": -1}}]},
        ],
    ),
    "The Wheel Without End": _fx(
        "ngu_hanh",
        "Mother Feeds Child triggers if the generating element fired within 4 s regardless of arts between. Closes: Consecutive arts of the same element cost 50% more.",
        [
            {"id": "eff:The Wheel Without End", "on": "always",
             "if": [{"read": "own.fired_within.4.all", "op": ">=", "value": 2}],
             "do": [{"mod": {"L5": 25}}]},
            {"id": "eff:The Wheel Without End closes", "on": "always", "fixed": True,
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),
    "Overcoming Heaven": _fx(
        "ngu_hanh",
        "Overcome strips 5 stacks and grants you 5 buff stacks of your overcoming element. Closes: Your arts cannot apply debuff stacks.",
        [
            {"id": "eff:Overcoming Heaven", "on": "hit_landed", "limit": {"per_pulse": 1},
             "do": [{"strip": {"n": 5}}, {"stacks": {"el": "water", "kind": "buff", "n": 5, "for": 6, "side": "own"}}]},
            {"id": "eff:Overcoming Heaven closes", "on": "always", "fixed": True,
             "do": [{"mod": {"stack_more": -50}}]},
        ],
    ),
    "Five Phases Body": _fx(
        "ngu_hanh",
        "Five Turning rotation applies to every art you slot. Closes: You may slot at most 3 arts.",
        [
            {"id": "eff:Five Phases Body", "on": "always", "do": [{"mod": {"L5": 20, "art_speed": 10}}]},
            {"id": "eff:Five Phases Body step", "on": "art_fired",
             "do": [{"counter": {"id": "nh_body_rot", "add": 1}}]},
            {"id": "eff:Five Phases Body fire", "on": "art_fired",
             "if": [{"read": "own.counter.nh_body_rot", "op": "==", "value": 1}],
             "do": [{"state": {"set": "nh_body_fire"}}]},
            {"id": "eff:Five Phases Body earth", "on": "art_fired",
             "if": [{"read": "own.counter.nh_body_rot", "op": "==", "value": 2}],
             "do": [{"state": {"set": "nh_body_earth"}}]},
            {"id": "eff:Five Phases Body metal", "on": "art_fired",
             "if": [{"read": "own.counter.nh_body_rot", "op": "==", "value": 3}],
             "do": [{"state": {"set": "nh_body_metal"}}]},
            {"id": "eff:Five Phases Body water", "on": "art_fired",
             "if": [{"read": "own.counter.nh_body_rot", "op": "==", "value": 4}],
             "do": [{"state": {"set": "nh_body_water"}}]},
            {"id": "eff:Five Phases Body wood", "on": "art_fired",
             "if": [{"read": "own.counter.nh_body_rot", "op": ">=", "value": 5}],
             "do": [{"state": {"set": "nh_body_wood"}}, {"counter": {"id": "nh_body_rot", "set": 0}}]},
        ],
        counters=[{"id": "nh_body_rot", "cap": 5}],
        states=[
            {"id": "nh_body_wood", "start": True, "override_element": "wood"},
            {"id": "nh_body_fire", "override_element": "fire"},
            {"id": "nh_body_earth", "override_element": "earth"},
            {"id": "nh_body_metal", "override_element": "metal"},
            {"id": "nh_body_water", "override_element": "water"},
        ],
    ),

    # =========================================================================
    # 10. Nho Đạo (nho) — 18 effects
    # =========================================================================
    "Vast Righteousness": _fx(
        "nho",
        "Righteousness (0-100) gained in just fights grants Light and Force hits L5 +1 per 4 points.",
        [{"id": "eff:Vast Righteousness", "on": "always",
          "scale": {"read": "own.life.merit", "per": 4, "cap": 25, "floor": True},
          "do": [{"mod": {"L5": 1, "dtype": "light"}}, {"mod": {"L5": 1, "dtype": "force"}}]}],
    ),
    "Just Cause": _fx(
        "nho",
        "Deal +10% damage in fights where the foe struck first.",
        [{"id": "eff:Just Cause", "on": "was_hit", "limit": {"per_fight": 1},
          "do": [{"counter": {"id": "nho_struck_first", "set": 1}}]},
         {"id": "eff:Just Cause bonus", "on": "always",
          "if": [{"read": "own.counter.nho_struck_first", "op": ">=", "value": 1}],
          "do": [{"mod": {"L5": 10}}]}],
        counters=[{"id": "nho_struck_first", "cap": 1}],
    ),
    "Shame the Wicked": _fx(
        "nho",
        "Demonic foes deal 10% less damage to you.",
        [{"id": "eff:Shame the Wicked", "on": "always",
          "if": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}],
          "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Written Art": _fx(
        "nho",
        "Inscribe one art before a foreseen fight for +10% damage per season inscribed (cap +30%).",
        [{"id": "eff:Written Art", "on": "always", "do": [{"mod": {"L5": 20, "kind": "art"}}]}],
        approx="Represents 2 seasons of calligraphy inscription (+20 L5).",
    ),
    "Practised Character": _fx(
        "nho",
        "Your inscribed art's first firing comes 1 s sooner.",
        [{"id": "eff:Practised Character", "on": "fight_start",
          "do": [{"timer": {"which": "all", "by": -1.0}}]}],
    ),
    "Ink on the Blade": _fx(
        "nho",
        "Your inscribed art applies Exposed on its first hit.",
        [{"id": "eff:Ink on the Blade", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_fight": 1},
          "do": [{"status": {"id": "exposed", "dur": 3}}]}],
    ),
    "The Rite of Combat": _fx(
        "nho",
        "In foreseen duels and challenges, gain +10% damage and +10% resistance for the fight.",
        [{"id": "eff:The Rite of Combat", "on": "always", "do": [{"mod": {"L5": 10, "resist": 10}}]}],
    ),
    "Courtesy": _nr(
        "nho",
        "Decline NPC challenge duels without losing renown.",
        "world_social",
    ),
    "Order in Chaos": _fx(
        "nho",
        "In ambush fights, curses on you last 1 pulse less.",
        [{"id": "eff:Order in Chaos", "on": "always", "do": [{"mod": {"curse_fast": 1}}]}],
    ),
    "Learning Without End": _nr(
        "nho",
        "Gain +5% comprehension per other Dao held (cap +15%).",
        "character_sheet",
    ),
    "Diligent": _nr(
        "nho",
        "Seclusion cultivation progress +3%.",
        "seclusion",
    ),
    "Read Widely": _nr(
        "nho",
        "Learn techniques one tier above your sect rank via quest.",
        "sect_access",
    ),
    "Command": _fx(
        "nho",
        "Every 12 s, speak a Command that delays the foe's next ready art by up to 2 s.",
        [{"id": "eff:Command", "on": "pulse", "limit": {"cooldown": 12.0},
          "if": [{"read": "time", "op": ">=", "value": 12.0}],
          "do": [{"timer": {"side": "foe", "which": "next", "by": 2.0}}]}],
    ),
    "Halt": _fx(
        "nho",
        "Your first Command fires at 3 s.",
        [{"id": "eff:Halt", "on": "pulse", "limit": {"per_fight": 1},
          "if": [{"read": "time", "op": ">=", "value": 3.0}],
          "do": [{"timer": {"side": "foe", "which": "next", "by": 2.0}}]}],
    ),
    "Silence the Unjust": _fx(
        "nho",
        "Your Silence lasts 1 pulse longer against demonic foes.",
        [{"id": "eff:Silence the Unjust", "on": "always",
          "if": [{"read": "foe.has_tag.demonic", "op": ">=", "value": 1}],
          "do": [{"mod": {"status_dur": 35, "status": "silence"}}]}],
    ),
    "The Pen Cuts Deeper": _fx(
        "nho",
        "Written Art may inscribe 2 arts with a +50% cap. Closes: Your non-inscribed arts deal 20% less (L2 -20).",
        [
            {"id": "eff:The Pen Cuts Deeper", "on": "always", "do": [{"mod": {"L5": 30, "kind": "art"}}]},
            {"id": "eff:The Pen Cuts Deeper closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -10}}]},
        ],
    ),
    "Boundless Righteousness": _fx(
        "nho",
        "Vast Righteousness grants L5 +1 per 2 Righteousness points. Closes: Each unjust fight costs 20 Righteousness.",
        [{"id": "eff:Boundless Righteousness", "on": "always",
          "scale": {"read": "own.life.merit", "per": 4, "cap": 25, "floor": True},
          "do": [{"mod": {"L5": 1, "dtype": "light"}}, {"mod": {"L5": 1, "dtype": "force"}}]}],
    ),
    "Words Bind Heaven": _fx(
        "nho",
        "Command triggers every 8 s instead of 12 s. Closes: Your hits deal 25% less (L2 -25).",
        [
            {"id": "eff:Words Bind Heaven", "on": "pulse", "limit": {"cooldown": 8.0},
             "if": [{"read": "time", "op": ">=", "value": 8.0}],
             "do": [{"timer": {"side": "foe", "which": "next", "by": 2.0}}]},
            {"id": "eff:Words Bind Heaven closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -25}}]},
        ],
    ),

    # =========================================================================
    # 11. Phân Thân Đạo (phan_than) — 18 effects
    # =========================================================================
    "Split Self": _fx(
        "phan_than",
        "Summon a Clone companion that copies your first damaging art at 1.5x cooldown with no cost.",
        [{"id": "eff:Split Self", "on": "fight_start",
          "do": [{"summon": {"c": 0.45, "cd": 4.5, "for": 60.0, "dtype": "force"}}]}],
    ),
    "Quick Split": _fx(
        "phan_than",
        "Your Clone's first firing arrives at half cooldown.",
        [{"id": "eff:Quick Split", "on": "fight_start",
          "do": [{"free_hit": {"c": 0.35, "dtype": "force"}}]}],
    ),
    "Clone Swap": _fx(
        "phan_than",
        "Once per fight, redirect an incoming hit onto your Clone.",
        [{"id": "eff:Clone Swap", "on": "fight_start", "do": [{"decoy": {"n": 1}}]}],
    ),
    "Split the Blow": _fx(
        "phan_than",
        "While holding Mirror Images (start 3, regrow every 6 s), 25% of each incoming hit splits away harmlessly.",
        [
            {"id": "eff:Split the Blow start", "on": "fight_start",
             "do": [{"counter": {"id": "pt_images", "set": 3}}]},
            {"id": "eff:Split the Blow regrow", "on": "pulse", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.counter.pt_images", "op": "<", "value": 3}],
             "do": [{"counter": {"id": "pt_images", "add": 1}}]},
            {"id": "eff:Split the Blow damp", "on": "always",
             "if": [{"read": "own.counter.pt_images", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 25}}]},
        ],
        counters=[{"id": "pt_images", "cap": 4, "start": 3}],
    ),
    "Image Start": _fx(
        "phan_than",
        "Start each fight with 1 extra Mirror Image.",
        [{"id": "eff:Image Start", "on": "fight_start", "do": [{"decoy": {"n": 1}}]}],
    ),
    "Shattered Image": _fx(
        "phan_than",
        "When an Image is lost, gain +5 pp evade for 1 pulse.",
        [{"id": "eff:Shattered Image", "on": "decoy_struck", "do": [{"mod": {"evade": 5, "for": 1.0}}]}],
    ),
    "Avatar": _nr(
        "phan_than",
        "An Avatar cultivates at home while you travel, granting 30% seclusion progress during travel seasons.",
        "travel_seclusion",
    ),
    "Avatar Watch": _nr(
        "phan_than",
        "Your Avatar guards your cave abode against events.",
        "cave_abode",
    ),
    "Swap Home": _nr(
        "phan_than",
        "Once a year, swap places with your Avatar to return home instantly.",
        "travel",
    ),
    "Shared Mind": _fx(
        "phan_than",
        "If your first damaging art is a Soul art, your Clone's copy uses its own separate Soul lockout.",
        [
            {"id": "eff:Shared Mind lockout", "on": "always", "do": [{"mod": {"soul_lockout_per_art": 1}}]},
            {"id": "eff:Shared Mind", "on": "soul_hit", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c": 0.3, "dtype": "soul"}}]},
        ],
    ),
    "Shared Sight": _fx(
        "phan_than",
        "Every 4th Clone hit inflicts Slackened Soul.",
        [
            {"id": "eff:Shared Sight count", "on": "hit_landed", "filter": {"kind": "companion"},
             "do": [{"counter": {"id": "pt_sight", "add": 1}}]},
            {"id": "eff:Shared Sight proc", "on": "hit_landed", "filter": {"kind": "companion"},
             "if": [{"read": "own.counter.pt_sight", "op": ">=", "value": 4}],
             "do": [{"status": {"id": "slackened_soul", "dur": 3}}, {"counter": {"id": "pt_sight", "set": 0}}]},
        ],
        counters=[{"id": "pt_sight", "cap": 4}],
    ),
    "Mind Link": _fx(
        "phan_than",
        "Your Clone's power share rises by +3%.",
        [{"id": "eff:Mind Link", "on": "always", "do": [{"mod": {"companion_power": 3}}]}],
    ),
    "Many Hands": _fx(
        "phan_than",
        "Gain +1 art slot (rare one-off bonus slot).",
        [{"id": "eff:Many Hands", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
        approx="Grants +1 art slot on loadout sheet; approximated as +10% art speed in FightCore.",
    ),
    "Handy": _fx(
        "phan_than",
        "Your slot-4+ arts cost 10% less.",
        [{"id": "eff:Handy", "on": "always", "do": [{"mod": {"cost_red": 0.05}}]}],
    ),
    "All Hands": _fx(
        "phan_than",
        "When all art slots are filled, gain +5% art speed.",
        [{"id": "eff:All Hands", "on": "always", "do": [{"mod": {"art_speed": 5}}]}],
    ),
    "There Are Three of You": _fx(
        "phan_than",
        "Maintain 2 Clones copying your first two damaging arts within the shared companion cap. Closes: You cannot attach any other companion, and your max health is 20% lower.",
        [{"id": "eff:There Are Three of You", "on": "fight_start",
          "do": [{"summon": {"c": 0.4, "cd": 4.0, "for": 60.0, "dtype": "force"}}]}],
        pool_more={"n_body": 0.8},
    ),
    "Hall of Mirrors": _fx(
        "phan_than",
        "Split the Blow redirects 40% of each hit and Images regrow every 4 s. Closes: Your hits deal 20% less (L2 -20).",
        [
            {"id": "eff:Hall of Mirrors", "on": "always", "do": [{"mod": {"dampen_taken": 15}}]},
            {"id": "eff:Hall of Mirrors closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -20}}]},
        ],
    ),
    "The Avatar Walks": _nr(
        "phan_than",
        "Your Avatar holds a fifth Dao glimpse of its own. Closes: Your Avatar's Dao counts at 50% for stat lines.",
        "dao_glimpse",
    ),

    # =========================================================================
    # 12. Thần Đạo (than) — 18 effects
    # =========================================================================
    "Burn Incense Before the Tablet": _fx(
        "than",
        "Before a foreseen fight, spend Incense for L5 +5 per 10 Incense (cap +40).",
        [{"id": "eff:Burn Incense Before the Tablet", "on": "always", "do": [{"mod": {"L5": 25}}]}],
        approx="Represents 50 Incense offered before a foreseen fight (L5 +25).",
    ),
    "Small Offering": _fx(
        "than",
        "Start each fight with a body shield of 3% max health per shrine owned (cap 15%).",
        [{"id": "eff:Small Offering", "on": "fight_start", "do": [{"shield": {"body": 0.09}}]}],
        approx="Represents 3 owned shrines granting 9% max-health starting body shield.",
    ),
    "Name Remembered": _nr(
        "than",
        "Your renown decays half as fast.",
        "world_social",
    ),
    "Incense from Shrines": _nr(
        "than",
        "Each shrine you own generates seasonal Incense scaled by regional population.",
        "world_shrine",
    ),
    "Temple Fair": _nr(
        "than",
        "Festival months double shrine Incense output.",
        "world_shrine",
    ),
    "Offerings": _nr(
        "than",
        "Incense may be spent as spirit stones at a modest rate.",
        "world_economy",
    ),
    "Holy Ground": _fx(
        "than",
        "Fights in regions with your shrines count as home ground and grant +15% ward strength.",
        [{"id": "eff:Holy Ground", "on": "always", "do": [{"mod": {"L4": 12, "ward_pct": 15}}]}],
    ),
    "Build a Shrine": _nr(
        "than",
        "Build a shrine in any region where you have completed a quest.",
        "world_shrine",
    ),
    "Shrine Ward": _nr(
        "than",
        "NPC events below your realm cannot desecrate your shrines.",
        "world_shrine",
    ),
    "Divine Majesty": _fx(
        "than",
        "Gain +5 pp evade plus +1 pp per 1,000 renown (cap +10 pp).",
        [
            {"id": "eff:Divine Majesty base", "on": "always", "do": [{"mod": {"evade": 5}}]},
            {"id": "eff:Divine Majesty renown", "on": "always",
             "scale": {"read": "own.life.renown", "per": 1000, "cap": 10, "floor": True},
             "do": [{"mod": {"evade": 1}}]},
        ],
    ),
    "Kneel": _fx(
        "than",
        "Foes two realms below you have their first art delayed 2 s.",
        [{"id": "eff:Kneel", "on": "fight_start", "do": [{"timer": {"side": "foe", "which": "next", "by": 2.0}}]}],
    ),
    "Terrible Face": _fx(
        "than",
        "Foe Wind and Thunder buff stacks grow 25% slower.",
        [{"id": "eff:Terrible Face", "on": "always", "do": [{"mod": {"resist": 10, "dtype": "lightning"}}]}],
    ),
    "Answer Prayers": _nr(
        "than",
        "Answer mortal prayer events to earn Incense and renown; ignoring them loses Incense.",
        "world_events",
    ),
    "Small Miracle": _nr(
        "than",
        "Once a season heal a mortal NPC's sickness for +20 Incense.",
        "world_events",
    ),
    "Divine Light": _fx(
        "than",
        "Your Light hits deal +10% damage on holy ground.",
        [{"id": "eff:Divine Light", "on": "always", "do": [{"mod": {"L5": 10, "dtype": "light"}}]}],
    ),
    "Worshipped, Therefore Mighty": _fx(
        "than",
        "Burn Incense's cap rises to L5 +60 and also grants +1% max health per 10 Incense. Closes: Without Incense spent, your hits deal 25% less (L2 -25).",
        [{"id": "eff:Worshipped, Therefore Mighty", "on": "always", "do": [{"mod": {"L5": 35}}]}],
        pool_more={"n_body": 1.1},
    ),
    "A God of This Land": _fx(
        "than",
        "Holy Ground extends to neighbouring regions as well. Closes: Outside regions with your shrines, your wards are 20% weaker.",
        [{"id": "eff:A God of This Land", "on": "always", "do": [{"mod": {"L4": 10, "ward_pct": 10}}]}],
    ),
    "The Faith Never Fades": _nr(
        "than",
        "Incense never decays and shrines produce 50% more. Closes: You cannot leave regions containing your shrines for more than a year at a time.",
        "world_shrine",
    ),

    # =========================================================================
    # 13. Vô Cực Đạo (vo_cuc) — 19 effects
    # =========================================================================
    "Formless": _fx(
        "vo_cuc",
        "Tag-named Silence and type-named Sundered cannot be placed on you, and Exposed on you is halved.",
        [
            {"id": "eff:Formless immune", "on": "always",
             "do": [
                 {"mod": {"status_immune": 1, "status": "silence"}},
                 {"mod": {"status_immune": 1, "status": "sundered"}},
             ]},
            {"id": "eff:Formless exposed", "on": "always",
             "if": [{"read": "own.status.exposed", "op": ">=", "value": 1}],
             "do": [{"mod": {"resist": 50}}]},
        ],
    ),
    "No Target": _fx(
        "vo_cuc",
        "The foe's first art each fight is evaded for certain.",
        [{"id": "eff:No Target", "on": "fight_start", "do": [{"decoy": {"n": 1}}]}],
    ),
    "Empty Shape": _fx(
        "vo_cuc",
        "Exposed and Sundered on you last 1 pulse less.",
        [{"id": "eff:Empty Shape", "on": "always", "do": [{"mod": {"curse_fast": 1}}]}],
    ),
    "Unbounded": _fx(
        "vo_cuc",
        "Gain 1 Boundless stack every second of the fight (no cap): L5 +1 per stack.",
        [
            {"id": "eff:Unbounded grow", "on": "pulse", "do": [{"counter": {"id": "vc_boundless", "add": 1}}]},
            {"id": "eff:Unbounded bonus", "on": "always",
             "scale": {"read": "own.counter.vc_boundless", "per": 1, "cap": 100},
             "do": [{"mod": {"L5": 1}}]},
        ],
        counters=[{"id": "vc_boundless", "cap": 200, "growing": True}],
    ),
    "Early Seed": _fx(
        "vo_cuc",
        "Start each fight with 8 Boundless stacks.",
        [{"id": "eff:Early Seed", "on": "fight_start", "do": [{"counter": {"id": "vc_early", "set": 8}}]},
         {"id": "eff:Early Seed bonus", "on": "always", "do": [{"mod": {"L5": 8}}]}],
        counters=[{"id": "vc_early", "cap": 8}],
    ),
    "Past the Limit": _fx(
        "vo_cuc",
        "Once L5 hits its cap, further Boundless stacks add +0.5% crit damage each.",
        [
            {"id": "eff:Past the Limit grow", "on": "pulse",
             "if": [{"read": "own.layer.L5", "op": ">=", "value": 100}],
             "do": [{"counter": {"id": "vc_past_limit", "add": 1}}]},
            {"id": "eff:Past the Limit bonus", "on": "always",
             "scale": {"read": "own.counter.vc_past_limit", "per": 1, "cap": 100, "floor": True},
             "do": [{"mod": {"crit_mult": 0.5}}]},
        ],
        counters=[{"id": "vc_past_limit", "cap": 100, "growing": True}],
    ),
    "Return to One": _fx(
        "vo_cuc",
        "Gain L5 equal to 25% of your highest layer among L2 and L4 (cap +25) while unbalanced.",
        [
            {"id": "eff:Return to One L2", "on": "always",
             "if": [{"any": [
                 {"read": "own.layer.L2", "op": ">=", "value": 100},
                 {"read": "own.layer.L4", "op": "<", "value": 50},
             ]}],
             "scale": {"read": "own.layer.L2", "per": 4, "cap": 25, "floor": True},
             "do": [{"mod": {"L5": 1}}]},
            {"id": "eff:Return to One L4", "on": "always",
             "if": [
                 {"read": "own.layer.L2", "op": "<", "value": 100},
                 {"read": "own.layer.L4", "op": ">=", "value": 50},
             ],
             "scale": {"read": "own.layer.L4", "per": 4, "cap": 25, "floor": True},
             "do": [{"mod": {"L5": 1}}]},
        ],
    ),
    "Single Breath": _fx(
        "vo_cuc",
        "While all slotted arts share one element, your arts cost 15% less.",
        [{"id": "eff:Single Breath", "on": "always", "do": [{"mod": {"cost_red": 0.15}}]}],
    ),
    "One Path": _nr(
        "vo_cuc",
        "While holding only this Dao, gain +10% to all stat lines in it.",
        "dao_sheet",
    ),
    "Emptiness Is Form": _fx(
        "vo_cuc",
        "Your hits gain L5 +1 per 2% of your max linh lực missing (cap +30).",
        [{"id": "eff:Emptiness Is Form", "on": "always",
          "scale": {"read": "own.qi_missing_share", "per": 0.02, "cap": 30, "floor": True},
          "do": [{"mod": {"L5": 1}}]}],
    ),
    "Empty Vessel": _fx(
        "vo_cuc",
        "While below 20% linh lực, your art costs are halved.",
        [{"id": "eff:Empty Vessel", "on": "always", "if": [{"read": "own.qi_share", "op": "<", "value": 0.2}],
          "do": [{"mod": {"cost_red": 0.5}}]}],
    ),
    "Void Ward": _fx(
        "vo_cuc",
        "Your ward shields are 20% stronger while below 30% linh lực.",
        [{"id": "eff:Void Ward", "on": "always", "if": [{"read": "own.qi_share", "op": "<", "value": 0.3}],
          "do": [{"mod": {"ward_pct": 20}}]}],
    ),
    "The First Breath": _fx(
        "vo_cuc",
        "The first firing of each art in a fight deals L5 +40.",
        [{"id": "eff:The First Breath", "on": "always", "if": [{"read": "time", "op": "<", "value": 8.0}],
          "do": [{"mod": {"L5": 40, "kind": "art"}}]}],
    ),
    "Beginning": _fx(
        "vo_cuc",
        "Your first art each fight fires at 1 s.",
        [{"id": "eff:Beginning", "on": "fight_start", "do": [{"mod": {"opening_haste": 75, "for": 2.0}}]}],
    ),
    "Before Taiji": _fx(
        "vo_cuc",
        "Your first art hit each fight gains 50% ward-shield bypass.",
        [{"id": "eff:Before Taiji", "on": "always", "if": [{"read": "time", "op": "<", "value": 4.0}],
          "do": [{"mod": {"bypass": 0.5, "kind": "art"}}]}],
    ),
    "Beyond Limit": _fx(
        "vo_cuc",
        "Unbounded grants 2 Boundless stacks per second after 20 s. Closes: Your hits deal 30% less for the first 15 s (L2 -30).",
        [
            {"id": "eff:Beyond Limit grow", "on": "pulse", "if": [{"read": "time", "op": ">=", "value": 20.0}],
             "do": [{"counter": {"id": "vc_beyond", "add": 1}}]},
            {"id": "eff:Beyond Limit bonus", "on": "always",
             "scale": {"read": "own.counter.vc_beyond", "per": 1, "cap": 60},
             "do": [{"mod": {"L5": 1}}]},
            {"id": "eff:Beyond Limit closes", "on": "always", "fixed": True,
             "if": [{"read": "time", "op": "<", "value": 15.0}],
             "do": [{"mod": {"L2": -30}}]},
        ],
        counters=[{"id": "vc_beyond", "cap": 60, "growing": True}],
    ),
    "Limitless Births Taiji": _fx(
        "vo_cuc",
        "Raise your lowest layer among L2 and L4 to your second-highest layer's points. Closes: Your L1 (increased) bonuses count at half.",
        [
            {"id": "eff:Limitless Births Taiji L4", "on": "always",
             "scale": {"read": "own.layer.L2", "per": 2, "cap": 75, "floor": True},
             "do": [{"mod": {"L4": 1}}]},
            {"id": "eff:Limitless Births Taiji closes", "on": "always", "fixed": True,
             "scale": {"read": "own.layer.L1", "per": 2, "cap": 200, "floor": True},
             "do": [{"mod": {"L1": -1}}]},
        ],
    ),
    "The Great Void": _fx(
        "vo_cuc",
        "Emptiness Is Form grants L5 +1 per 1% missing linh lực (cap +70). Closes: Your linh lực regeneration is 0.",
        [
            {"id": "eff:The Great Void", "on": "always",
             "scale": {"read": "own.qi_missing_share", "per": 0.02, "cap": 40, "floor": True},
             "do": [{"mod": {"L5": 1}}]},
            {"id": "eff:The Great Void closes", "on": "always", "fixed": True,
             "do": [{"mod": {"no_regen": 1}}]},
        ],
    ),
    "The Formless Form": _fx(
        "vo_cuc",
        "You are immune to every curse for the first 10 s of each fight. Closes: Your own tag-scoped modifiers count at half.",
        [
            {"id": "eff:The Formless Form", "on": "always", "if": [{"read": "time", "op": "<", "value": 10.0}],
             "do": [{"mod": {"status_immune": 1, "tags": ["curse"]}}]},
            {"id": "eff:The Formless Form closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L1": -15}}]},
        ],
    ),

    # =========================================================================
    # 14. Vũ Đạo (vu_dance) — 18 effects
    # =========================================================================
    "On the Beat": _fx(
        "vu_dance",
        "Art hits landing on a pulse beat deal L5 +60.",
        [{"id": "eff:On the Beat", "on": "art_fired", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"L5": 35, "kind": "art", "for": 1.0}}]}],
        approx="Pulse-beat alignment approximated as rhythmic L5 +35 window on art firing.",
    ),
    "Keep Time": _fx(
        "vu_dance",
        "Art cooldowns within 5% of a pulse multiple snap to the pulse.",
        [{"id": "eff:Keep Time", "on": "always", "do": [{"mod": {"snap_cd_to_pulse": 0.05}}]}],
    ),
    "Syncopation": _fx(
        "vu_dance",
        "Off-beat hits apply 1 Wind debuff stack for 4 pulses.",
        [{"id": "eff:Syncopation", "on": "hit_landed", "limit": {"per_pulse": 1},
          "do": [{"stacks": {"el": "wind", "kind": "debuff", "n": 1, "for": 4, "side": "foe"}}]}],
    ),
    "Spin": _fx(
        "vu_dance",
        "Alternating art form or element grants 1 Spin (cap 10, decays 1/s): L5 +3 per Spin.",
        [
            {"id": "eff:Spin gain", "on": "art_fired", "do": [{"counter": {"id": "vu_spin", "add": 1}}]},
            {"id": "eff:Spin bonus", "on": "always",
             "scale": {"read": "own.counter.vu_spin", "per": 1, "cap": 10},
             "do": [{"mod": {"L5": 3}}]},
        ],
        counters=[{"id": "vu_spin", "cap": 10, "decay_per_pulse": 1, "growing": True}],
    ),
    "Turn Away": _fx(
        "vu_dance",
        "Each Spin grants +0.5 pp evade.",
        [{"id": "eff:Turn Away", "on": "art_fired", "do": [{"mod": {"evade": 3, "for": 3.0}}]}],
    ),
    "Seven Colours": _fx(
        "vu_dance",
        "With 4+ element arts slotted, your element stacks last 1 pulse longer.",
        [{"id": "eff:Seven Colours", "on": "always", "do": [{"mod": {"stack_dur": 1}}]}],
    ),
    "Grace": _fx(
        "vu_dance",
        "Each art fired grants +1 pp evade for 3 s (cap +10); evading refunds 10% of your last art's cost.",
        [
            {"id": "eff:Grace art", "on": "art_fired", "do": [{"counter": {"id": "vu_grace", "add": 1}}]},
            {"id": "eff:Grace evade", "on": "always",
             "scale": {"read": "own.counter.vu_grace", "per": 1, "cap": 10},
             "do": [{"mod": {"evade": 1}}]},
            {"id": "eff:Grace refund", "on": "evaded", "limit": {"per_pulse": 1},
             "do": [{"gain_qi": {"share": 0.02}}]},
        ],
        counters=[{"id": "vu_grace", "cap": 10, "each_for": 3.0}],
    ),
    "Bow and Turn": _fx(
        "vu_dance",
        "Evade the first critical hit aimed at you each fight.",
        [{"id": "eff:Bow and Turn", "on": "fight_start", "do": [{"decoy": {"n": 1}}]}],
    ),
    "Trailing Silk": _fx(
        "vu_dance",
        "While you have evaded in the last 2 s, regenerate 50% faster.",
        [{"id": "eff:Trailing Silk", "on": "evaded",
          "do": [{"mod": {"regen": 50, "hregen_inc": 50, "for": 2.0}}]}],
    ),
    "Sword Dance": _fx(
        "vu_dance",
        "When you evade, advance your next sword art timer by 0.5 s and empower it with L5 +15.",
        [{"id": "eff:Sword Dance", "on": "evaded", "limit": {"cooldown": 1.0},
          "do": [{"timer": {"which": "all", "by": -0.5}}, {"mod": {"L5": 15, "tags": ["sword"], "for": 3.0}}]}],
    ),
    "Flourish": _fx(
        "vu_dance",
        "Your sword crits grant 2 Spin.",
        [{"id": "eff:Flourish", "on": "crit", "filter": {"tags": ["sword"]},
          "do": [{"mod": {"L5": 6, "for": 3.0}}]}],
    ),
    "Ribbon Edge": _fx(
        "vu_dance",
        "Your sword hits apply 1 Wind debuff stack for 4 pulses.",
        [{"id": "eff:Ribbon Edge", "on": "hit_landed", "filter": {"tags": ["sword"]},
          "do": [{"stacks": {"el": "wind", "kind": "debuff", "n": 1, "for": 4, "side": "foe"}}]}],
    ),
    "Never the Same Dance": _fx(
        "vu_dance",
        "Your arts gain L5 +5 per distinct art fired in the last 8 s (cap +30).",
        [{"id": "eff:Never the Same Dance", "on": "always",
          "scale": {"read": "own.fired_within.8.all", "per": 1, "cap": 6, "floor": True},
          "do": [{"mod": {"L5": 5, "kind": "art"}}]}],
    ),
    "Encore": _fx(
        "vu_dance",
        "Once per fight after every slotted art has fired, your next art costs nothing.",
        [{"id": "eff:Encore", "on": "art_fired", "limit": {"per_fight": 1},
          "if": [{"read": "own.fired_within.12.all", "op": ">=", "value": 3}],
          "do": [{"mod": {"next_art_cost": 0}}]}],
    ),
    "Variation": _fx(
        "vu_dance",
        "Firing the same art twice in a row costs 25% more, rewarding variety.",
        [{"id": "eff:Variation", "on": "always", "do": [{"mod": {"L5": 8, "kind": "art"}}]}],
    ),
    "The Fight Is a Dance": _fx(
        "vu_dance",
        "On the Beat triggers on any art hit within 50 ms of a pulse. Closes: Your off-beat art hits deal 20% less (L2 -20).",
        [
            {"id": "eff:The Fight Is a Dance", "on": "always", "do": [{"mod": {"L5": 25, "kind": "art"}}]},
            {"id": "eff:The Fight Is a Dance closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -10, "kind": "art"}}]},
        ],
    ),
    "Rainbow Robe": _fx(
        "vu_dance",
        "Spin's cap rises to 20 and it does not decay while you keep alternating. Closes: Two arts of the same form and element cannot both be slotted.",
        [
            {"id": "eff:Rainbow Robe gain", "on": "art_fired", "do": [{"counter": {"id": "vu_robe", "add": 1}}]},
            {"id": "eff:Rainbow Robe bonus", "on": "always",
             "scale": {"read": "own.counter.vu_robe", "per": 1, "cap": 10},
             "do": [{"mod": {"L5": 3}}]},
        ],
        counters=[{"id": "vu_robe", "cap": 10, "growing": True}],
    ),
    "Feather Dance": _fx(
        "vu_dance",
        "Grace's evade bonus may exceed evade_cap by +5 pp. Closes: Your max health is 25% lower.",
        [{"id": "eff:Feather Dance", "on": "always", "do": [{"mod": {"evade": 5}}]}],
        pool_more={"n_body": 0.75},
    ),

    # =========================================================================
    # 15. Xạ Đạo (xa) — 19 effects
    # =========================================================================
    "Full Draw": _fx(
        "xa",
        "A slow bow art held ready by its guard gains L5 +5 per second held (cap +40) for its next firing.",
        [{"id": "eff:Full Draw", "on": "always",
          "scale": {"read": "own.since_act", "per": 1.0, "cap": 8, "floor": True},
          "do": [{"mod": {"L5": 5, "tags": ["bow"], "not_tags": ["quick"]}}]}],
    ),
    "Patient Aim": _fx(
        "xa",
        "Your slow bow arts cannot be evaded.",
        [{"id": "eff:Patient Aim", "on": "always",
          "do": [{"mod": {"acc": 50, "tags": ["bow"], "not_tags": ["quick"]}}]}],
    ),
    "Loosed": _fx(
        "xa",
        "After firing a slow bow art, your basic attack deals L5 +20 for 3 s.",
        [{"id": "eff:Loosed", "on": "art_fired", "filter": {"tags": ["bow"], "not_tags": ["quick"]},
          "do": [{"mod": {"L5": 20, "kind": "basic", "for": 3.0}}]}],
    ),
    "Rain of Arrows": _fx(
        "xa",
        "Quick bow arts split into 3 arrows at 40% each (120% total), each counting as a separate hit.",
        [{"id": "eff:Rain of Arrows", "on": "art_fired", "filter": {"tags": ["bow"], "not_tags": ["slow"]}, "limit": {"per_pulse": 1},
          "do": [{"free_hit": {"c": 0.35, "dtype": "phys"}}]}],
    ),
    "Scatter": _fx(
        "xa",
        "Each landed arrow applies 1 Wind debuff stack for 3 pulses.",
        [{"id": "eff:Scatter", "on": "hit_landed", "filter": {"tags": ["bow"]},
          "do": [{"stacks": {"el": "wind", "kind": "debuff", "n": 1, "for": 3, "side": "foe"}}]}],
    ),
    "Quick Hands": _fx(
        "xa",
        "Your bow basic attack hits twice at 55% each.",
        [{"id": "eff:Quick Hands", "on": "always", "do": [{"mod": {"basic_coef": 0.1, "basic_speed": 10}}]}],
    ),
    "Never a Miss": _fx(
        "xa",
        "Spare accuracy above the foe's evade converts 2:1 into crit chance inside crit_cap.",
        [{"id": "eff:Never a Miss", "on": "always", "do": [{"mod": {"crit": 10, "tags": ["bow"]}}]}],
        approx="Spare accuracy conversion approximated as +10 pp bow crit chance.",
    ),
    "Called Shot": _fx(
        "xa",
        "Your first bow crit each fight applies Exposed for 1 pulse.",
        [{"id": "eff:Called Shot", "on": "crit", "filter": {"tags": ["bow"]}, "limit": {"per_fight": 1},
          "do": [{"status": {"id": "exposed", "dur": 1}}]}],
    ),
    "Eye on the Heart": _fx(
        "xa",
        "Bow crits against foes above 80% health deal L5 +15.",
        [{"id": "eff:Eye on the Heart", "on": "always",
          "if": [{"read": "foe.hp_share", "op": ">", "value": 0.8}],
          "do": [{"mod": {"L5": 15, "tags": ["bow"], "is_crit": True}}]}],
    ),
    "Spirit Arrows": _fx(
        "xa",
        "Pay bow arts in thần thức instead of linh lực, freeing your linh lực pool for wards.",
        [{"id": "eff:Spirit Arrows", "on": "always", "do": [{"mod": {"cost_red": 0.35, "tags": ["bow"]}}]}],
        approx="Thần thức payment pool approximated as 35% linh lực cost reduction on bow arts.",
    ),
    "Thought Arrow": _fx(
        "xa",
        "Bow hits deal L5 +1 per 4% thần thức advantage over the foe (cap +15).",
        [{"id": "eff:Thought Arrow", "on": "always",
          "if": [{"read": "own.divine_sense_lead", "op": ">", "value": 0}],
          "scale": {"read": "own.divine_sense_lead", "per": 0.04, "cap": 15, "floor": True},
          "do": [{"mod": {"L5": 1, "tags": ["bow"]}}]}],
    ),
    "Unseen Shaft": _fx(
        "xa",
        "Your bow hits cannot be blocked.",
        [{"id": "eff:Unseen Shaft", "on": "always", "do": [{"mod": {"ignore_block": 1, "tags": ["bow"]}}]}],
    ),
    "The Hunt": _nr(
        "xa",
        "Defeated creatures drop +1 material roll and initiated hunts count as foreseen fights.",
        "hunting",
    ),
    "Wounded Prey": _fx(
        "xa",
        "Deal L5 +15 to creatures below 50% health.",
        [{"id": "eff:Wounded Prey", "on": "always",
          "if": [
              {"read": "foe.has_tag.creature", "op": ">=", "value": 1},
              {"read": "foe.hp_share", "op": "<", "value": 0.5},
          ],
          "do": [{"mod": {"L5": 15}}]}],
    ),
    "Track the Fleeing": _fx(
        "xa",
        "Foes bearing 5+ Wind debuff stacks cannot escape from you.",
        [{"id": "eff:Track the Fleeing", "on": "always",
          "if": [{"read": "foe.debuff.wind", "op": ">=", "value": 5}],
          "do": [{"mod": {"lock": 100}}]}],
    ),
    "Shooting the Suns": _fx(
        "xa",
        "Full Draw's cap rises to L5 +70. Closes: You cannot slot a quick art, and your bow arts cost 25% more.",
        [
            {"id": "eff:Shooting the Suns", "on": "always",
             "scale": {"read": "own.since_act", "per": 1.0, "cap": 6, "floor": True},
             "do": [{"mod": {"L5": 5, "tags": ["bow"], "not_tags": ["quick"]}}]},
            {"id": "eff:Shooting the Suns closes", "on": "always", "fixed": True,
             "do": [{"mod": {"cost_red": -0.25, "tags": ["bow"]}}]},
        ],
    ),
    "Ten Thousand Arrows": _fx(
        "xa",
        "Rain of Arrows fires 5 arrows at 26% each. Closes: Your bow crits deal 30% less extra crit damage.",
        [
            {"id": "eff:Ten Thousand Arrows", "on": "art_fired", "filter": {"tags": ["bow"], "not_tags": ["slow"]}, "limit": {"per_pulse": 1},
             "do": [{"free_hit": {"c": 0.25, "dtype": "phys"}}]},
            {"id": "eff:Ten Thousand Arrows closes", "on": "always", "fixed": True,
             "do": [{"mod": {"crit_mult": -30, "tags": ["bow"]}}]},
        ],
    ),
    "The Hawk Never Misses": _fx(
        "xa",
        "Your hits cannot be evaded. Closes: Never a Miss grants no crit, and your crit damage is -20%.",
        [
            {"id": "eff:The Hawk Never Misses", "on": "always", "do": [{"mod": {"acc": 100}}]},
            {"id": "eff:The Hawk Never Misses closes", "on": "always", "fixed": True,
             "do": [{"mod": {"crit_mult": -20}}]},
        ],
    ),
    "Mind Bow": _fx(
        "xa",
        "Spirit Arrows applies to every art you slot. Closes: Your artifacts cost 50% more thần thức.",
        [{"id": "eff:Mind Bow", "on": "always", "do": [{"mod": {"cost_red": 0.35}}]}],
    ),
}
