#!/usr/bin/env python3
"""Wave 4A modular Dao Way bundle for export_dao.py and merge_waves.py.

Contains 12 Ways (alphabetical by id):
  dao_arm, dieu, dong_tinh, hieu, hoang_tuyen, hong_tran,
  huyet, ky_go, menh, mi, nhan, phong.
"""
from __future__ import annotations

from typing import Any, Callable

from export_dao import cap, eff
import silhouette_lib


def _make_sil(archetype: str, **kwargs: Any) -> Callable[[dict[str, Any]], dict[str, Any]]:
    """Build a deterministic planar silhouette layout callback from silhouette_lib."""
    def _layout(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(archetype, **kwargs)
    return _layout


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    "sil_dao_arm": _make_sil(
        "halberd_sweep", rotate_deg=14.0, mirror_x=False, r_scale=1.03, bend_delta=2.0, shape_variant=0,
    ),
    "sil_dieu": _make_sil(
        "downward_cascade", rotate_deg=-8.0, mirror_x=False, r_scale=1.04, bend_delta=-2.0, shape_variant=1,
    ),
    "sil_dong_tinh": _make_sil(
        "hourglass_split", rotate_deg=10.0, mirror_x=False, r_scale=1.02, bend_delta=2.0, shape_variant=2,
    ),
    "sil_hieu": _make_sil(
        "pagoda_tiers", rotate_deg=0.0, mirror_x=True, r_scale=1.02, bend_delta=0.0, shape_variant=3,
    ),
    "sil_hoang_tuyen": _make_sil(
        "lantern_halo", rotate_deg=180.0, mirror_x=False, r_scale=1.03, bend_delta=-2.0, shape_variant=4,
    ),
    "sil_hong_tran": _make_sil(
        "gourd_vessel", rotate_deg=12.0, mirror_x=False, r_scale=1.02, bend_delta=2.0, shape_variant=5,
    ),
    "sil_huyet": _make_sil(
        "cauldron_tripod", rotate_deg=-10.0, mirror_x=False, r_scale=1.04, bend_delta=2.0, shape_variant=6,
    ),
    "sil_ky_go": _make_sil(
        "compass_cross", rotate_deg=22.0, mirror_x=False, r_scale=1.03, bend_delta=0.0, shape_variant=7,
    ),
    "sil_menh": _make_sil(
        "lotus_bloom", rotate_deg=18.0, mirror_x=False, r_scale=1.03, bend_delta=2.0, shape_variant=0,
    ),
    "sil_mi": _make_sil(
        "twin_wings", rotate_deg=8.0, mirror_x=True, r_scale=1.04, bend_delta=2.0, shape_variant=1,
    ),
    "sil_nhan": _make_sil(
        "bastion_arch", rotate_deg=6.0, mirror_x=False, r_scale=1.03, bend_delta=0.0, shape_variant=2,
    ),
    "sil_phong": _make_sil(
        "radial_swirl", rotate_deg=24.0, mirror_x=False, r_scale=1.04, bend_delta=3.0, shape_variant=3,
    ),
}


WAYS: list[dict[str, Any]] = [
    # 1. Đao Đạo (53-dao.md) — open
    {
        "id": "dao_arm",
        "name": "Đao Đạo",
        "title": "Cuồng Đao",
        "gloss": "The Saber — the Mad Saber",
        "summary": "Momentum-building Fury stacks, ward-splitting sweeping cuts, blood-paid Bleed sabers, and blocking return strokes.",
        "category": "arms",
        "accent": "#D96B43",
        "req": {},
        "silhouette": "sil_dao_arm",
        "road_name": "Cuồng Đao Lộ",
        "road_spec": [("attack_pct", ["physical"], 2.0)],
        "start_name": "Kiến Cuồng Đao (Glimpse of the Saber)",
        "theme_stats": [
            "accuracy_pct", "artifact_attack_pct", "attack_pct", "block_rating",
            "crit_chance_pct", "crit_damage_pct", "healing_pct", "khi_huyet_pct",
            "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "trong_dao", "name": "Trọng Đao", "gloss": "Heavy Saber",
                "small_name": "Trọng Đao Khí",
                "small": [("attack_pct", ["physical"], 1.0), ("crit_damage_pct", ["physical"], 1.0)],
                "notables": [
                    ("Sống Dày (Broad Back)", [("attack_pct", ["physical"], 2.0)]),
                    ("Dao Phay (Cleaver)", [("crit_damage_pct", ["physical"], 2.0)]),
                    ("Chẻ Xương (Split Bone)", [("resist_pen_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Nhất Đao Khai Thiên (One Cut Splits the Sky)", "One Cut Splits the Sky", "major",
                    "Your saber arts with a cooldown of 6 s or more deal L5 +4 per second above 5 s (cap +40).",
                ),
                "minors": [
                    eff(
                        "Nặng Tay (Heft)", "Heft", "minor",
                        "Your slow-tagged saber arts ignore 15 Physical resistance points against foes above 50% health.",
                    ),
                    eff(
                        "Chém Xuyên (Cleave Through)", "Cleave Through", "minor",
                        "A ward shield your saber hit breaks cannot recharge for 5 s.",
                    ),
                ],
            },
            {
                "id": "hoanh_tao", "name": "Hoành Tảo", "gloss": "Sweeping Cut",
                "small_name": "Hoành Tảo Khí",
                "small": [("attack_pct", ["physical"], 1.0), ("artifact_attack_pct", ["weapon"], 1.0)],
                "notables": [
                    ("Vòng Rộng (Wide Arc)", [("attack_pct", ["physical"], 2.0)]),
                    ("Tầm Xa (Long Reach)", [("attack_pct", ["physical"], 1.0), ("accuracy_pct", [], 1.0)]),
                    ("Lưỡi Xoáy (Spinning Edge)", [("crit_chance_pct", ["physical"], 1.0), ("artifact_attack_pct", ["weapon"], 1.0)]),
                ],
                "major": eff(
                    "Hoành Tảo (Sweep)", "Sweep", "major",
                    "Your saber hits deal 30% of their damage across every active ward shield on the target.",
                ),
                "minors": [
                    eff(
                        "Dọn Trận (Clear the Field)", "Clear the Field", "minor",
                        "Your saber hits strip 1 buff stack from the target's largest pile (once per pulse).",
                    ),
                    eff(
                        "Thế Rộng (Wide Stance)", "Wide Stance", "minor",
                        "Gain +5 block rating per slotted saber art.",
                    ),
                ],
            },
            {
                "id": "dao_y", "name": "Đao Ý", "gloss": "Saber Intent",
                "small_name": "Đao Ý Khí",
                "small": [("attack_pct", ["physical"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Cuồng Dâng (Rising Madness)", [("attack_pct", ["physical"], 2.0)]),
                    ("Máu Chiến (Battle Blood)", [("khi_huyet_pct", [], 1.0), ("attack_pct", ["physical"], 1.0)]),
                    ("Không Ngớt (Unrelenting)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Cuồng Ý (Fury)", "Fury", "major",
                    "Each saber hit grants 1 Fury (cap 20): L5 +2 per Fury on saber hits; decays after 3 s without a saber hit.",
                ),
                "minors": [
                    eff(
                        "Hống (Roar)", "Roar", "minor",
                        "At 20 Fury, your next saber hit crits for certain and resets Fury to 10.",
                    ),
                    eff(
                        "Khởi Nóng (Hot Start)", "Hot Start", "minor",
                        "Begin each fight with 5 Fury, and Fury never falls below 5.",
                    ),
                ],
            },
            {
                "id": "huyet_dao", "name": "Huyết Đao", "gloss": "Blood Saber",
                "small_name": "Huyết Đao Khí",
                "small": [("attack_pct", ["bleed"], 1.2), ("healing_pct", [], 0.8)],
                "notables": [
                    ("Lưỡi Đỏ (Red Edge)", [("healing_pct", [], 2.0)]),
                    ("Nhỏ Giọt (Drip)", [("attack_pct", ["bleed"], 2.0)]),
                    ("Trả Máu (Pay in Red)", [("khi_huyet_pct", [], 1.0), ("healing_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Huyết Đao (Blood Saber)", "Blood Saber", "major",
                    "Your saber arts may be paid in health (1:1), and each Bleed tick you deal heals you for 30% of its damage.",
                ),
                "minors": [
                    eff(
                        "Mở Mạch (Opened Vein)", "Opened Vein", "minor",
                        "Your saber crits apply 2 Bleed stacks.",
                    ),
                    eff(
                        "Mùi Máu (Smell of Blood)", "Smell of Blood", "minor",
                        "Your saber hits deal L5 +10 to a Bleeding target.",
                    ),
                ],
            },
            {
                "id": "hoi_dao", "name": "Hồi Đao", "gloss": "Return Stroke",
                "small_name": "Hồi Đao Khí",
                "small": [("block_rating", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Đỡ Gạt (Parry)", [("block_rating", [], 2.0)]),
                    ("Phản Đòn (Riposte)", [("attack_pct", ["physical"], 2.0)]),
                    ("Lưỡi Ngược (Turned Blade)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Hồi Đao (Return Stroke)", "Return Stroke", "major",
                    "When your block reduces an incoming hit, counter with a saber trigger hit (c_trig 0.5, once per 0.75 s).",
                ),
                "minors": [
                    eff(
                        "Đọc Chiêu (Read the Blow)", "Read the Blow", "minor",
                        "After you block a hit, your next saber art fires 0.3 s sooner.",
                    ),
                    eff(
                        "Giữ Thế (Stand Your Ground)", "Stand Your Ground", "minor",
                        "Gain +10% block rating while you hold Fury.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "trong_dao", "Khai Thiên Nhất Đao (Heaven-Splitting Edge)", "Heaven-Splitting Edge", "keystone",
                "Your one slotted slow saber art gains L5 +60, cannot be evaded, and always crits.",
                "You may slot only one damaging art.",
            ),
            cap(
                "dao_y", "Cuồng Đao (Mad Saber)", "Mad Saber", "keystone",
                "Fury has no cap and does not decay.",
                "Your ward strength is halved and your evade is 0.",
            ),
            cap(
                "huyet_dao", "Huyết Hải Đao (Sea of Blood Saber)", "Sea of Blood Saber", "keystone",
                "Every Bleed stack on the target adds L5 +3 to your saber hits.",
                "You cannot heal from any source except Bleed and leech.",
            ),
            cap(
                "hoi_dao", "Hữu Kích Tất Ứng (Answer Every Blow)", "Answer Every Blow", "keystone",
                "Return Stroke has no cooldown limit (bounded by trig_cap) and strikes at c_trig 0.7.",
                "You cannot slot more than 2 arts.",
            ),
        ],
    },
    # 2. Điếu Đạo (71-dieu.md) — open
    {
        "id": "dieu",
        "name": "Điếu Đạo",
        "title": "Hàn Giang Độc Điếu",
        "gloss": "Angling — Lone Angler on the Cold River",
        "summary": "Guard-timed Line weight bursts, opening Lure tempo traps, river fortune catches, Hooked locks, and calm-lake sustain.",
        "category": "life",
        "accent": "#5D9AB8",
        "req": {},
        "silhouette": "sil_dieu",
        "road_name": "Hàn Giang Lộ",
        "road_spec": [("crit_damage_pct", [], 2.0)],
        "start_name": "Kiến Hàn Giang (Glimpse of Angling)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "crit_chance_pct", "crit_damage_pct",
            "health_regen_pct", "khi_huyet_pct", "linh_luc_regen_pct", "mission_income_pct",
            "resist_pct", "status_duration_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "cho", "name": "Chờ", "gloss": "Patience",
                "small_name": "Chờ Đợi Khí",
                "small": [("crit_damage_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Cần Yên (Still Rod)", [("crit_damage_pct", [], 2.0)]),
                    ("Chờ Lâu (Long Wait)", [("health_regen_pct", [], 2.0)]),
                    ("Sáng Lạnh (Cold Morning)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Thả Câu (Cast the Line)", "Cast the Line", "major",
                    "Cast a Line at fight start gaining 1 Weight/s (cap 40); reeling in on your art consumes Weight for L5 +2 each.",
                ),
                "minors": [
                    eff(
                        "Cắn Sớm (Early Bite)", "Early Bite", "minor",
                        "Your Line starts each fight with 5 Weight.",
                    ),
                    eff(
                        "Thả Lại (Recast)", "Recast", "minor",
                        "After a reel-in, your Line is immediately recast.",
                    ),
                ],
            },
            {
                "id": "moi", "name": "Mồi", "gloss": "The Lure",
                "small_name": "Mồi Câu Khí",
                "small": [("attack_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Mồi Sáng (Bright Lure)", [("attack_pct", [], 2.0)]),
                    ("Mồi Ngọt (Sweet Bait)", [("co_duyen_pct", [], 2.0)]),
                    ("Vệt Mùi (Scent Trail)", [("status_duration_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Cắn Câu (Take the Bait)", "Take the Bait", "major",
                    "Delay the foe's first art by 1.5 s; that first firing costs 25% more linh lực and deals 20% less.",
                ),
                "minors": [
                    eff(
                        "Mồi Thả (Chum)", "Chum", "minor",
                        "The foe's first art each fight costs 50% more linh lực.",
                    ),
                    eff(
                        "Sự Đến Tìm (Events Come to You)", "Events Come to You", "minor",
                        "Once a season, an event of your chosen type comes to you without travel.",
                    ),
                ],
            },
            {
                "id": "phuc_thuy", "name": "Phúc Thủy", "gloss": "Fortune of the Water",
                "small_name": "Phúc Thủy Khí",
                "small": [("co_duyen_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("May Sông (River Luck)", [("co_duyen_pct", [], 2.0)]),
                    ("Quà Nước (Water's Gift)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Ngọc Trai Sông (River Pearl)", [("mission_income_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Sông Cho (The River Gives)", "The River Gives", "major",
                    "Fishing at rivers and lakes yields spirit materials and a guaranteed treasure every 10th catch.",
                ),
                "minors": [
                    eff(
                        "Lần Thả May (Lucky Cast)", "Lucky Cast", "minor",
                        "Gain +5% cơ duyên fortune near water.",
                    ),
                    eff(
                        "Cá Chép Vượt Vũ Môn (Carp Leaps the Gate)", "Carp Leaps the Gate", "minor",
                        "Once per realm, a rare catch grants +2 pp breakthrough chance.",
                    ),
                ],
            },
            {
                "id": "cau_moc", "name": "Câu Móc", "gloss": "Line and Hook",
                "small_name": "Câu Móc Khí",
                "small": [("attack_pct", [], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Lưỡi Câu Ngạnh (Barbed Hook)", [("attack_pct", [], 2.0)]),
                    ("Dây Bền (Strong Line)", [("status_duration_pct", [], 2.0)]),
                    ("Cuộn Dây (Reel)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Mắc Câu (Hooked)", "Hooked", "major",
                    "Your reel-in hit applies Hooked for 3 pulses: foe escape chance -40 pp and evade set to 0.",
                ),
                "minors": [
                    eff(
                        "Cầm Chắc (Firm Grip)", "Firm Grip", "minor",
                        "While your Line holds 20+ Weight, the foe's escape chance is -20 pp.",
                    ),
                    eff(
                        "Dây Bật (Line Snaps Back)", "Line Snaps Back", "minor",
                        "If the foe cleanses Hooked, strike back with a trigger hit (c_trig 0.5).",
                    ),
                ],
            },
            {
                "id": "ho_lang", "name": "Hồ Lặng", "gloss": "The Calm Lake",
                "small_name": "Hồ Lặng Khí",
                "small": [("tam_ma_resist_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Hồ Gương (Mirror Lake)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Nghỉ Bờ Hồ (Lakeside Rest)", [("health_regen_pct", [], 2.0)]),
                    ("Tuyết Trên Sông (Snow on the River)", [("resist_pct", ["cold"], 2.0)]),
                ],
                "major": eff(
                    "Độc Điếu (Lone Angler)", "Lone Angler", "major",
                    "While your Line holds 10+ Weight, double both pool regenerations and gain +10 all resist (decays past 40 s).",
                ),
                "minors": [
                    eff(
                        "Ngày Lặng (Quiet Days)", "Quiet Days", "minor",
                        "A season spent fishing removes 15 heart demon.",
                    ),
                    eff(
                        "Nón Tuyết (Snow Hat)", "Snow Hat", "minor",
                        "Ice debuff stacks on you are 25% weaker.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "cho", "Nguyện Giả Thượng Câu (The Fish Comes to the Hook)", "The Fish Comes to the Hook", "keystone",
                "Cast the Line caps at 75 Weight and the reel-in hit may reach L5 +150.",
                "Your other hits deal 30% less (L2 -30).",
            ),
            cap(
                "ho_lang", "Hàn Giang (Cold River)", "Cold River", "keystone",
                "Lone Angler activates at 5 Weight and shortens curses on you by 1 pulse.",
                "Your art speed is -30%.",
            ),
            cap(
                "moi", "Trực Câu (The Straight Hook)", "The Straight Hook", "keystone",
                "Take the Bait delays by 3 s, and until the foe's first art fires your hits gain 15% ward bypass.",
                "You cannot reel in before 15 s.",
            ),
        ],
    },
    # 3. Động Tĩnh Đạo (13-dong-tinh.md) — open
    {
        "id": "dong_tinh",
        "name": "Động Tĩnh Đạo",
        "title": "Tĩnh Như Xử Nữ, Động Như Thoát Thố",
        "gloss": "Motion and Stillness — Still as a Maiden, Swift as a Fleeing Hare",
        "summary": "Alternating Motion and Stillness stances, coiled-spring L5 bursts, unmoving basic-attack scaling, and pure-stance keystones.",
        "category": "rules",
        "accent": "#7EA6D9",
        "req": {},
        "silhouette": "sil_dong_tinh",
        "road_name": "Động Tĩnh Lộ",
        "road_spec": [("attack_pct", [], 1.0), ("defense_pct", [], 1.0)],
        "start_name": "Kiến Động Tĩnh (Glimpse of Motion and Stillness)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "block_rating", "crit_chance_pct",
            "crit_damage_pct", "defense_pct", "evade_pct", "health_regen_pct",
            "linh_luc_regen_pct",
        ],
        "facets": [
            {
                "id": "dong", "name": "Động", "gloss": "Motion",
                "small_name": "Động Thế Khí",
                "small": [("art_speed_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tốc Thỏ (Hare's Speed)", [("art_speed_pct", [], 2.0)]),
                    ("Ra Tay Trước (Strike First)", [("attack_pct", [], 2.0)]),
                    ("Chẳng Ngừng (Never Still)", [("art_speed_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Động Thế (Motion)", "Motion", "major",
                    "In Motion stance: +25% art speed and L5 +15 on hits, while pool regeneration is halved.",
                ),
                "minors": [
                    eff(
                        "Xoay Nhanh (Quick Turn)", "Quick Turn", "minor",
                        "Switching into Motion fires your next ready art immediately.",
                    ),
                    eff(
                        "Đà Động (Momentum)", "Momentum", "minor",
                        "Each art fired in Motion grants +2% art speed until you switch (cap +20%).",
                    ),
                ],
            },
            {
                "id": "tinh", "name": "Tĩnh", "gloss": "Stillness",
                "small_name": "Tĩnh Thế Khí",
                "small": [("defense_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Tĩnh Nữ (Maiden's Calm)", [("defense_pct", [], 2.0)]),
                    ("Nước Lặng (Still Water)", [("health_regen_pct", [], 2.0)]),
                    ("Hơi Lặng (Quiet Breath)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Tĩnh Thế (Stillness)", "Stillness", "major",
                    "In Stillness stance: arts pause while basic attack runs, pool regeneration triples, and damage taken is dampened 25%.",
                ),
                "minors": [
                    eff(
                        "Lắng Xuống (Settle)", "Settle", "minor",
                        "Switching into Stillness cleanses 3 debuff stacks.",
                    ),
                    eff(
                        "Mắt Tĩnh (Calm Eye)", "Calm Eye", "minor",
                        "While in Stillness stance, gain +10 pp evade.",
                    ),
                ],
            },
            {
                "id": "chuyen_the", "name": "Chuyển Thế", "gloss": "Switching Stances",
                "small_name": "Chuyển Thế Khí",
                "small": [("art_speed_pct", [], 0.7), ("defense_pct", [], 0.7), ("evade_pct", [], 0.6)],
                "notables": [
                    ("Điểm Xoay (Turning Point)", [("art_speed_pct", [], 1.0), ("defense_pct", [], 1.0)]),
                    ("Linh Hoạt (Fluid)", [("evade_pct", [], 2.0)]),
                    ("Trục Xoay (Pivot)", [("block_rating", [], 2.0)]),
                ],
                "major": eff(
                    "Chuyển Thế (Change of Stance)", "Change of Stance", "major",
                    "Start in your chosen stance and switch on your guard (minimum 4 s per stance; default every 8 s).",
                ),
                "minors": [
                    eff(
                        "Chuyển Gọn (Clean Switch)", "Clean Switch", "minor",
                        "Switching stance grants +20 pp evade for 1 s.",
                    ),
                    eff(
                        "Nhớ Thế (Stance Memory)", "Stance Memory", "minor",
                        "Each stance switch grants L5 +5 for 4 s (cap +15).",
                    ),
                ],
            },
            {
                "id": "tinh_cuc", "name": "Tĩnh Cực Sinh Động", "gloss": "Stillness Bursting into Motion",
                "small_name": "Thỏ Thoát Khí",
                "small": [("attack_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Cuộn Mình (Coiled)", [("attack_pct", [], 2.0)]),
                    ("Vồ (Pounce)", [("crit_damage_pct", [], 2.0)]),
                    ("Lò Xo (Spring Loaded)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Thỏ Thoát (The Hare Bolts)", "The Hare Bolts", "major",
                    "Each second in Stillness stores L5 +6 (cap +60), split evenly across your first 3 art hits in Motion.",
                ),
                "minors": [
                    eff(
                        "Thế Phục (Ambush Stance)", "Ambush Stance", "minor",
                        "Your first hit after entering Motion crits for certain.",
                    ),
                    eff(
                        "Chờ Lâu (Long Wait)", "Long Wait", "minor",
                        "After 10 s straight in Stillness, The Hare Bolts cap rises to +80.",
                    ),
                ],
            },
            {
                "id": "bat_dong", "name": "Bất Động", "gloss": "Unmoving",
                "small_name": "Bất Động Khí",
                "small": [("defense_pct", [], 1.0), ("block_rating", [], 1.0)],
                "notables": [
                    ("Tượng Đá (Statue)", [("defense_pct", [], 2.0)]),
                    ("Neo (Anchor)", [("block_rating", [], 2.0)]),
                    ("Kiên Nhẫn (Patience)", [("health_regen_pct", [], 1.0), ("crit_chance_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Bất Động Như Sơn (Unmoving)", "Unmoving", "major",
                    "In Stillness, your basic attack gains L5 +3 per second spent there (cap +45) and block counts double.",
                ),
                "minors": [
                    eff(
                        "Ngồi Nặng (Heavy Seat)", "Heavy Seat", "minor",
                        "Timer delays on you do nothing while in Stillness.",
                    ),
                    eff(
                        "Nhẫn Được Đền (Patience Repaid)", "Patience Repaid", "minor",
                        "After 20 s in Stillness, switching into Motion restores 30% max linh lực.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "chuyen_the", "Lưỡng Thế Nhất Chủ (Two Stances, One Master)", "Two Stances, One Master", "keystone",
                "Each stance retains 40% of the other stance's bonuses.",
                "Your minimum time in each stance is 8 s.",
            ),
            cap(
                "dong", "Động Như Thoát Thố (Swift as a Fleeing Hare)", "Swift as a Fleeing Hare", "keystone",
                "You remain permanently in Motion and Motion grants +40% art speed.",
                "Motion's regeneration penalty stays and all healing received is halved.",
            ),
            cap(
                "tinh", "Tĩnh Như Xử Nữ (Still as a Maiden)", "Still as a Maiden", "keystone",
                "You remain permanently in Stillness, and your arts may fire in Stillness at half damage.",
                "You can never enter Motion.",
            ),
            cap(
                "tinh_cuc", "Tĩnh Cực Sinh Động Đại (Stillness Gives Birth to Motion)", "Stillness Gives Birth to Motion", "keystone",
                "The Hare Bolts stores L5 +10 per second (cap +100).",
                "Each Motion stint lasts at most 4 s.",
            ),
        ],
    },
    # 4. Hiếu Đạo (77-hieu.md) — open
    {
        "id": "hieu",
        "name": "Hiếu Đạo",
        "title": "Ẩm Thủy Tư Nguyên",
        "gloss": "Filial Piety — Drinking Water, Remember the Source",
        "summary": "Ancestral shrine blessings, house rules, loyal sect backing, master inheritances, and permanent power from repaying kindness.",
        "category": "life",
        "accent": "#C4A46B",
        "req": {},
        "silhouette": "sil_hieu",
        "road_name": "Tư Nguyên Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Kiến Tư Nguyên (Glimpse of Filial Piety)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "dao_tam", "khi_huyet_pct",
            "ngo_tinh", "refining_success", "status_resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "to_tien", "name": "Tổ Tiên", "gloss": "Ancestors",
                "small_name": "Tổ Tiên Khí",
                "small": [("tam_ma_resist_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Từ Đường (Ancestral Shrine)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Máu Tổ (Old Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Họ (Family Name)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff(
                    "Tổ Ấm (Ancestors' Blessing)", "Ancestors' Blessing", "major",
                    "Once per season, an ancestral shrine rite grants a +5% blessing to one chosen stat line for the season.",
                ),
                "minors": [
                    eff(
                        "Nhớ Nguồn (Remember the Source)", "Remember the Source", "minor",
                        "Heart demon gained from family events is reduced by 30%.",
                    ),
                    eff(
                        "Tổ Phù Hộ (Ancestral Guard)", "Ancestral Guard", "minor",
                        "Once per year outside fights, a fatal event leaves you alive at 1 health.",
                    ),
                ],
            },
            {
                "id": "gia_phong", "name": "Gia Phong", "gloss": "House Rules",
                "small_name": "Gia Phong Khí",
                "small": [("status_resist_pct", [], 1.0), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Gia Giáo (Family Teaching)", [("ngo_tinh", [], 2.0)]),
                    ("Nhà Nề Nếp (Upright House)", [("status_resist_pct", [], 2.0)]),
                    ("Nghề Nhà (Family Craft)", [("refining_success", [], 2.0)]),
                ],
                "major": eff(
                    "Gia Phong (House Rules)", "House Rules", "major",
                    "Choose a lasting family rule at the glimpse: diligence, thrift, martial (+5% damage), or scholarship.",
                ),
                "minors": [
                    eff(
                        "Công Thức Nhà (Family Recipe)", "Family Recipe", "minor",
                        "Your first craft each season gains a bonus quality-step chance.",
                    ),
                    eff(
                        "Giữ Tiếng (Honour the Name)", "Honour the Name", "minor",
                        "Renown losses from events and defeats are halved.",
                    ),
                ],
            },
            {
                "id": "trung_mon", "name": "Trung Môn", "gloss": "Sect Loyalty",
                "small_name": "Trung Môn Khí",
                "small": [("dao_tam", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Đệ Tử Trung Thành (Loyal Disciple)", [("dao_tam", [], 2.0)]),
                    ("Áo Môn Phái (Sect Robe)", [("khi_huyet_pct", [], 2.0)]),
                    ("Võ Học Môn Phái (Sect Arts)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Vì Tông Môn (For the Sect)", "For the Sect", "major",
                    "Earn +30% sect contribution and deal +10% damage against your sect's enemies.",
                ),
                "minors": [
                    eff(
                        "Ơn Trưởng Lão (Elder's Favour)", "Elder's Favour", "minor",
                        "Sect market prices are 10% lower.",
                    ),
                    eff(
                        "Môn Che Chở (Sect Shelter)", "Sect Shelter", "minor",
                        "Hostile NPCs who recognize your sect attack you 20% less often.",
                    ),
                ],
            },
            {
                "id": "truyen_thua", "name": "Truyền Thừa", "gloss": "Inheritance",
                "small_name": "Truyền Thừa Khí",
                "small": [("ngo_tinh", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Di Sản Thầy (Master's Legacy)", [("ngo_tinh", [], 2.0)]),
                    ("Duyên Truyền Thừa (Inheritance Luck)", [("co_duyen_pct", [], 2.0)]),
                    ("Bí Kíp Cũ (Old Manual)", [("ngo_tinh", [], 1.0), ("co_duyen_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Kế Thừa (Inherit)", "Inherit", "major",
                    "Techniques learned from masters or inheritances start at layer 2, and inheritances yield one extra reward.",
                ),
                "minors": [
                    eff(
                        "Ghi Chép Thầy (Master's Notes)", "Master's Notes", "minor",
                        "Gain +10% technique mastery speed.",
                    ),
                    eff(
                        "Truyền Nhân (Successor)", "Successor", "minor",
                        "When a master NPC passes away, they leave you a keepsake item.",
                    ),
                ],
            },
            {
                "id": "bao_an", "name": "Báo Ân", "gloss": "Repaying Kindness",
                "small_name": "Báo Ân Khí",
                "small": [("dao_tam", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Nợ Ân (Debt of Gratitude)", [("dao_tam", [], 2.0)]),
                    ("Đáp Lễ (Returned Favour)", [("attack_pct", [], 2.0)]),
                    ("Nhớ Ơn (Remembered Kindness)", [("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Báo Ân (Repay Kindness)", "Repay Kindness", "major",
                    "Each kindness received and repaid grants +1% permanent damage (cap +10%).",
                ),
                "minors": [
                    eff(
                        "Cảm Tạ (Thank You)", "Thank You", "minor",
                        "Repaying a kindness removes 5 heart demon.",
                    ),
                    eff(
                        "Kẻ Vô Ơn (Ungrateful Foe)", "Ungrateful Foe", "minor",
                        "Your hits against an NPC who betrayed a kindness deal +20% damage.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "to_tien", "Phúc Ấm Tổ Tông (Lineage Blessing)", "Lineage Blessing", "keystone",
                "Ancestors' Blessing may be invoked monthly and grants +8%.",
                "You cannot change your sect, and leaving it forfeits the blessing permanently.",
            ),
            cap(
                "bao_an", "Ẩm Thủy Tư Nguyên (Drink Water, Remember the Source)", "Drink Water, Remember the Source", "keystone",
                "Repay Kindness raises its permanent damage cap to +20%.",
                "Unrepaid kindnesses older than 10 years add heart demon every year.",
            ),
        ],
    },
    # 5. Hoàng Tuyền Đạo (31-hoang-tuyen.md) — open
    {
        "id": "hoang_tuyen",
        "name": "Hoàng Tuyền Đạo",
        "title": "Hoàng Tuyền Lộ",
        "gloss": "The Yellow Springs — the Road to the Yellow Springs",
        "summary": "Voluntary Nine Springs max-health gambits, health-paid Last Words casts, carried Soul Lantern charges, and Cold-Chaos Dark Water.",
        "category": "soul",
        "accent": "#A88E46",
        "req": {},
        "silhouette": "sil_hoang_tuyen",
        "road_name": "Hoàng Tuyền Lộ",
        "road_spec": [("attack_pct", ["chaos"], 2.0)],
        "start_name": "Kiến Hoàng Tuyền (Glimpse of the Yellow Springs)",
        "theme_stats": [
            "art_cost_pct", "attack_pct", "crit_damage_pct", "healing_pct",
            "health_regen_pct", "khi_huyet_pct", "resist_pct", "resist_pen_pct",
            "soul_res_pct", "stack_effect_pct", "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "cuu_tuyen", "name": "Cửu Tuyền", "gloss": "The Nine Springs",
                "small_name": "Cửu Tuyền Khí",
                "small": [("attack_pct", ["chaos"], 1.0), ("attack_pct", ["cold"], 1.0)],
                "notables": [
                    ("Suối Sâu (Deeper Spring)", [("attack_pct", [], 2.0)]),
                    ("Nước Vàng (Yellow Water)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Đá Âm (Underworld Rock)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Hạ Tuyền (Descend)", "Descend", "major",
                    "Before a fight choose depth 0-9: each depth lowers max health 5% and grants L5 +6 on all hits.",
                ),
                "minors": [
                    eff(
                        "Quen Âm (Used to the Dark)", "Used to the Dark", "minor",
                        "Each Descend depth also grants +3 Chaos and Cold resistance.",
                    ),
                    eff(
                        "Nước Suối (Spring Water)", "Spring Water", "minor",
                        "Each Descend depth grants +2% healing.",
                    ),
                ],
            },
            {
                "id": "di_ngon", "name": "Di Ngôn", "gloss": "Last Words",
                "small_name": "Di Ngôn Khí",
                "small": [("attack_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Hơi Cuối (Final Breath)", [("attack_pct", [], 2.0)]),
                    ("Nói Hai Lần (Spoken Twice)", [("crit_damage_pct", [], 2.0)]),
                    ("Dở Dang (Unfinished)", [("art_cost_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Di Ngôn (Last Words)", "Last Words", "major",
                    "Ready arts you cannot pay in linh lực fire anyway in health (1.5% health per 1% cost, once per art per 6 s).",
                ),
                "minors": [
                    eff(
                        "Nguyện Cuối (Dying Wish)", "Dying Wish", "minor",
                        "At the Down step's last act, every ready art fires.",
                    ),
                    eff(
                        "Lời Còn (Words Remain)", "Words Remain", "minor",
                        "Arts fired via Last Words deal L5 +15.",
                    ),
                ],
            },
            {
                "id": "dan_hon", "name": "Dẫn Hồn", "gloss": "Leading Souls",
                "small_name": "Dẫn Hồn Khí",
                "small": [("than_thuc_pct", [], 1.0), ("x_soul", [], 1.0)],
                "notables": [
                    ("Đèn Hồn (Soul Lantern)", [("than_thuc_pct", [], 2.0)]),
                    ("Chuông Dẫn (Guide's Bell)", [("x_soul", [], 2.0)]),
                    ("Dầu Đèn (Lantern Oil)", [("soul_res_pct", [], 1.0), ("than_thuc_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Dẫn Hồn Đăng (Lantern of Souls)", "Lantern of Souls", "major",
                    "Defeated cultivators grant Soul charges (cap 9); spend them pre-fight for +4% x_soul each.",
                ),
                "minors": [
                    eff(
                        "Dẫn Nhẹ (Lead Gently)", "Lead Gently", "minor",
                        "While holding 5+ Soul charges, your soul lockout is 0.2 s shorter.",
                    ),
                    eff(
                        "Hồn Không Yên (Restless Souls)", "Restless Souls", "minor",
                        "Defeated creatures grant a Soul charge one time in four.",
                    ),
                ],
            },
            {
                "id": "hoan_duong", "name": "Hoàn Dương", "gloss": "Return to the Living",
                "small_name": "Hoàn Dương Khí",
                "small": [("healing_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Ấm Lại (Warm Again)", [("healing_pct", [], 2.0)]),
                    ("Hơi Về (Breath Returns)", [("health_regen_pct", [], 2.0)]),
                    ("Hồng Hào (Living Colour)", [("resist_pct", ["fire"], 2.0)]),
                ],
                "major": eff(
                    "Hoàn Dương (Return to the Living)", "Return to the Living", "major",
                    "Up to twice per fight, rising above 50% health from below 25% grants L5 +30 for 6 s and cleanses 5 debuff stacks.",
                ),
                "minors": [
                    eff(
                        "Leo Lên (Climb Out)", "Climb Out", "minor",
                        "Healing received while below 25% health is 40% stronger.",
                    ),
                    eff(
                        "Rũ Đất (Shed the Grave)", "Shed the Grave", "minor",
                        "Triggering Return to the Living also cleanses 1 curse.",
                    ),
                ],
            },
            {
                "id": "am_thuy", "name": "Âm Thủy", "gloss": "Dark Water",
                "small_name": "Âm Thủy Khí",
                "small": [("attack_pct", ["cold"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Lạnh Mồ (Grave Chill)", [("stack_effect_pct", ["bang", "debuff"], 2.0)]),
                    ("Bùn Đáy (Silt)", [("resist_pen_pct", ["chaos"], 2.0)]),
                    ("Tối Lặng (Still Dark)", [("resist_pen_pct", ["cold"], 2.0)]),
                ],
                "major": eff(
                    "Âm Thủy (Dark Water)", "Dark Water", "major",
                    "Your hits carrying Cold and Chaos apply 3 Ice stacks and 3 Poison stacks for 6 pulses each.",
                ),
                "minors": [
                    eff(
                        "Dòng Ngầm (Underflow)", "Underflow", "minor",
                        "Your Cold hits convert 25% of their damage to Chaos.",
                    ),
                    eff(
                        "Uống Suối Vàng (Drink of the Springs)", "Drink of the Springs", "minor",
                        "Foes bearing 20+ Ice and 20+ Poison stacks have their linh lực regeneration halved.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "cuu_tuyen", "Nhất Cước Đạp Âm (One Foot Already Below)", "One Foot Already Below", "keystone",
                "Each Descend depth grants L5 +8 instead of +6.",
                "Your healing received is -30%.",
            ),
            cap(
                "di_ngon", "Hoàng Tuyền Lộ (The Road to the Springs)", "The Road to the Springs", "keystone",
                "Last Words has no per-art cooldown and costs 1% health per 1% linh lực.",
                "Your max health is 20% lower.",
            ),
            cap(
                "dan_hon", "Cửu Đăng (Ninefold Lantern)", "Ninefold Lantern", "keystone",
                "Soul charges cap at 18 and each spent charge grants +5% x_soul.",
                "Your non-soul hits deal 30% less (L2 -30).",
            ),
            cap(
                "hoan_duong", "Lưỡng Tuyền (The Springs Run Both Ways)", "The Springs Run Both Ways", "keystone",
                "Return to the Living triggers whenever you cross 50% health upward with no lower threshold.",
                "Your max health is 20% lower.",
            ),
        ],
    },
    # 6. Hồng Trần Đạo (45-hong-tran.md) — open
    {
        "id": "hong_tran",
        "name": "Hồng Trần Đạo",
        "title": "Vạn Trượng Hồng Trần",
        "gloss": "Red Dust — Ten Thousand Fathoms of Red Dust",
        "summary": "Spirit-stone preparation power, mortal NPC bonds, comprehension tempered by sorrow, and town-life heart-demon calm.",
        "category": "life",
        "accent": "#D98C78",
        "req": {},
        "silhouette": "sil_hong_tran",
        "road_name": "Hồng Trần Lộ",
        "road_spec": [("co_duyen_pct", [], 2.0)],
        "start_name": "Kiến Hồng Trần (Glimpse of Red Dust)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "dao_tam", "health_regen_pct",
            "khi_huyet_pct", "mission_income_pct", "ngo_tinh", "status_resist_pct",
            "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "the_gian", "name": "Thế Gian", "gloss": "The Mortal World",
                "small_name": "Thế Gian Khí",
                "small": [("mission_income_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Mắt Chợ (Market Sense)", [("mission_income_pct", [], 2.0)]),
                    ("Quen Phố (Known in Town)", [("dao_tam", [], 2.0)]),
                    ("Đường Buôn (Trade Roads)", [("mission_income_pct", [], 1.0), ("co_duyen_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Tiền Là Khí (Coin Is Qi)", "Coin Is Qi", "major",
                    "Before a fight, spend spirit stones for L4 +1 per 1% monthly income spent (cap +20).",
                ),
                "minors": [
                    eff(
                        "Khách Quen (Good Customer)", "Good Customer", "minor",
                        "Shops in towns visited three times give -5% prices.",
                    ),
                    eff(
                        "Bạn Phường Hội (Guild Friend)", "Guild Friend", "minor",
                        "Missions from mortal guilds pay 20% more.",
                    ),
                ],
            },
            {
                "id": "duyen_phan", "name": "Duyên Phận", "gloss": "Bonds",
                "small_name": "Duyên Phận Khí",
                "small": [("co_duyen_pct", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Bạn Cũ (Old Friends)", [("co_duyen_pct", [], 2.0)]),
                    ("Hàng Xóm Tốt (Kind Neighbours)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Mâm Cơm (Family Table)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Duyên Trần (Bonds of the World)", "Bonds of the World", "major",
                    "Each mortal NPC bond kept grants +1% max health and -1 heart demon per event (cap 10).",
                ),
                "minors": [
                    eff(
                        "Thư Nhà (Letters Home)", "Letters Home", "minor",
                        "Visiting a bonded NPC once a year removes 10 heart demon.",
                    ),
                    eff(
                        "Bạn Giúp (Help from Friends)", "Help from Friends", "minor",
                        "Once per season, a bonded NPC gifts an item or rumour.",
                    ),
                ],
            },
            {
                "id": "that_kho", "name": "Thất Khổ", "gloss": "The Sorrows",
                "small_name": "Thất Khổ Khí",
                "small": [("ngo_tinh", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Bài Học Mất Mát (Lessons of Loss)", [("ngo_tinh", [], 2.0)]),
                    ("Đã Chịu (Endured)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Sẹo Cũ (Old Scars)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Khổ Trung Ngộ Đạo (Insight from Loss)", "Insight from Loss", "major",
                    "Each sorrowful event (lost bond, defeat, failed breakthrough) yields comprehension progress alongside heart demon.",
                ),
                "minors": [
                    eff(
                        "Chịu Đựng (Bear It)", "Bear It", "minor",
                        "Heart demon gained from sorrowful events is reduced by 25%.",
                    ),
                    eff(
                        "Nhớ Thương (Grief Remembered)", "Grief Remembered", "minor",
                        "Each lost bond grants +0.5% soul resistance permanently (cap +10%).",
                    ),
                ],
            },
            {
                "id": "pham_tam", "name": "Phàm Tâm", "gloss": "A Mortal Heart",
                "small_name": "Phàm Tâm Khí",
                "small": [("tam_ma_resist_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Vui Giản Dị (Simple Joys)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Cơm Rau (Plain Food)", [("khi_huyet_pct", [], 2.0)]),
                    ("Rượu Gạo (Rice Wine)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Phàm Tâm (Mortal Heart)", "Mortal Heart", "major",
                    "Heart demon decays 2/month while living in a mortal town, and breakthrough checks gain +1 pp below 20 heart demon.",
                ),
                "minors": [
                    eff(
                        "Cơm Nhà (Home Cooking)", "Home Cooking", "minor",
                        "Eating in a town before a fight grants +5% max health for that fight.",
                    ),
                    eff(
                        "Áo Thường Dân (Ordinary Clothes)", "Ordinary Clothes", "minor",
                        "Hostile cultivators detect you 20% less often in towns.",
                    ),
                ],
            },
            {
                "id": "luyen_tam", "name": "Hồng Trần Luyện Tâm", "gloss": "Tempered by the World",
                "small_name": "Luyện Tâm Khí",
                "small": [("ngo_tinh", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Từng Trải (World-Wise)", [("ngo_tinh", [], 2.0)]),
                    ("Võ Phố (Street Fighter)", [("attack_pct", [], 2.0)]),
                    ("Bụi Trên Áo (Dust on the Robe)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Hồng Trần Luyện Tâm (Tempered by Red Dust)", "Tempered by Red Dust", "major",
                    "For each 10 years lived among mortals in towns, gain +1% max health and +1% comprehension (cap +8%).",
                ),
                "minors": [
                    eff(
                        "Lẽ Thường (Common Sense)", "Common Sense", "minor",
                        "Event choices requiring wisdom are always unlocked for you.",
                    ),
                    eff(
                        "Phố Lặng (Quiet Streets)", "Quiet Streets", "minor",
                        "Heart demon above 50 decays twice as fast while in towns.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "pham_tam", "Đại Ẩn Ẩn Ư Thị (Cultivated among Mortals)", "Cultivated among Mortals", "keystone",
                "Living in a mortal town counts as seclusion cultivation at 80% rate.",
                "You cannot live in a sect or a cave dwelling.",
            ),
            cap(
                "the_gian", "Vạn Trượng (Ten Thousand Fathoms)", "Ten Thousand Fathoms", "keystone",
                "Coin Is Qi's preparation bonus cap doubles to L4 +40.",
                "Your spirit stones lose 2% a month to living well.",
            ),
            cap(
                "duyen_phan", "Mỗi Duyên Một Rễ (Every Bond a Root)", "Every Bond a Root", "keystone",
                "Bonds of the World has no cap on counted mortal bonds.",
                "Losing a bond inflicts double heart demon.",
            ),
        ],
    },
    # 7. Huyết Đạo (35-huyet.md) — open
    {
        "id": "huyet",
        "name": "Huyết Đạo",
        "title": "Huyết Hải",
        "gloss": "Blood — Sea of Blood",
        "summary": "Health-paid art economy, uncapped healing Bleed stacks, Blood Shields forged from spent life, and Bloodline Purity.",
        "category": "rules",
        "accent": "#C43B4D",
        "req": {},
        "silhouette": "sil_huyet",
        "road_name": "Huyết Hải Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Huyết Hải (Glimpse of Blood)",
        "theme_stats": [
            "attack_pct", "body_shield_pct", "crit_damage_pct", "healing_pct",
            "health_regen_pct", "khi_huyet_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "huyet_gia", "name": "Huyết Giá", "gloss": "Blood Price",
                "small_name": "Huyết Giá Khí",
                "small": [("khi_huyet_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Đồng Đỏ (Red Coin)", [("healing_pct", [], 2.0)]),
                    ("Mạch Sâu (Deep Veins)", [("khi_huyet_pct", [], 2.0)]),
                    ("Mực Máu (Blood Ink)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Huyết Giá (Blood Price)", "Blood Price", "major",
                    "Below 50% linh lực, pay arts in health (1:1) for L5 +10, dampening health regen by 25 for 5 s.",
                ),
                "minors": [
                    eff(
                        "Đông Máu (Clot)", "Clot", "minor",
                        "Health paid for arts is cushioned over 1 pulse instead of lost instantly.",
                    ),
                    eff(
                        "Máu Đổi Máu (Blood for Blood)", "Blood for Blood", "minor",
                        "After paying health for an art, your next hit leeches +3% health.",
                    ),
                ],
            },
            {
                "id": "xuat_huyet", "name": "Xuất Huyết", "gloss": "Bleeding",
                "small_name": "Xuất Huyết Khí",
                "small": [("attack_pct", ["bleed"], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Vết Hở (Open Wounds)", [("attack_pct", ["bleed"], 2.0)]),
                    ("Chảy Dài (Long Bleed)", [("status_duration_pct", [], 2.0)]),
                    ("Răng Cưa (Serrated)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Băng Huyết (Haemorrhage)", "Haemorrhage", "major",
                    "Your Bleed stacks up to 10 (not 5) and heals you each pulse for 20% of Bleed damage dealt.",
                ),
                "minors": [
                    eff(
                        "Cứa (Nick)", "Nick", "minor",
                        "Your Physical crits apply 2 Bleed stacks.",
                    ),
                    eff(
                        "Máu Loãng (Thin Blood)", "Thin Blood", "minor",
                        "Targets bearing 5+ Bleed stacks regenerate 25% less health.",
                    ),
                ],
            },
            {
                "id": "huyet_thuan", "name": "Huyết Thuẫn", "gloss": "Blood Shield",
                "small_name": "Huyết Thuẫn Khí",
                "small": [("body_shield_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Vảy Máu (Scab)", [("body_shield_pct", [], 2.0)]),
                    ("Huyết Sắt (Iron Blood)", [("healing_pct", [], 2.0)]),
                    ("Áo Đỏ (Red Mantle)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Huyết Thuẫn (Blood Shield)", "Blood Shield", "major",
                    "Health spent on arts converts at 30% into a Blood Shield lasting 6 s (up to 15% max health).",
                ),
                "minors": [
                    eff(
                        "Huyết Đặc (Thick Blood)", "Thick Blood", "minor",
                        "Bleed ticks on you are 40% weaker.",
                    ),
                    eff(
                        "Thuẫn Sinh (Shield of Life)", "Shield of Life", "minor",
                        "Heals exceeding 5% max health add 25% of their amount as Blood Shield.",
                    ),
                ],
            },
            {
                "id": "sinh_luc", "name": "Sinh Lực", "gloss": "Vitality",
                "small_name": "Sinh Lực Khí",
                "small": [("health_regen_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Tim Khỏe (Strong Heart)", [("health_regen_pct", [], 2.0)]),
                    ("Đủ Máu (Full Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Suối Đỏ (Red Spring)", [("health_regen_pct", [], 1.0), ("healing_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Tâm Như Cổ (Heart Like a Drum)", "Heart Like a Drum", "major",
                    "Gain +1% health regeneration per 1% max health paid for arts in the last 10 s (cap +50%).",
                ),
                "minors": [
                    eff(
                        "Tim Thứ Hai (Second Heart)", "Second Heart", "minor",
                        "Your vitality fraction counts 20% higher for starting health.",
                    ),
                    eff(
                        "Hơi Đỏ (Red Breath)", "Red Breath", "minor",
                        "While above 90% health, your hits gain L5 +10.",
                    ),
                ],
            },
            {
                "id": "huyet_mach", "name": "Huyết Mạch", "gloss": "Bloodline",
                "small_name": "Huyết Mạch Khí",
                "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Máu Xưa (Old Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Mạch Thức (Awakened Line)", [("attack_pct", [], 2.0)]),
                    ("Máu Thú (Beast Blood)", [("attack_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Huyết Mạch Thức Tỉnh (Awaken the Bloodline)", "Awaken the Bloodline", "major",
                    "Each fight won below 30% health adds 1 Blood Purity (cap 100): +0.3% max health and +0.2% attack each.",
                ),
                "minors": [
                    eff(
                        "Máu Nhớ (Blood Remembers)", "Blood Remembers", "minor",
                        "Winning below 30% health with heart demon under 20 grants +1 extra Blood Purity.",
                    ),
                    eff(
                        "Vết Long Huyết (Dragon Blood Trace)", "Dragon Blood Trace", "minor",
                        "While holding Long Đạo, Blood Purity grows twice as fast.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "huyet_gia", "Huyết Tức Tiền (Life Is the Only Currency)", "Life Is the Only Currency", "keystone",
                "All arts are paid in health and reserved wards reserve to cap without costing casts.",
                "Your max health is 20% lower and Blood Price's L5 does not apply.",
            ),
            cap(
                "xuat_huyet", "Huyết Hải (Sea of Blood)", "Sea of Blood", "keystone",
                "Haemorrhage removes your Bleed stack cap completely.",
                "Your non-Bleed damage deals 30% less (L2 -30).",
            ),
            cap(
                "huyet_thuan", "Huyết Khải (Crimson Aegis)", "Crimson Aegis", "keystone",
                "Blood Shield converts 50% of spent health up to 25% max health.",
                "You cannot slot wards in ward slots.",
            ),
            cap(
                "huyet_mach", "Huyết Mạch Chí Tôn (Bloodline Sovereign)", "Bloodline Sovereign", "keystone",
                "Blood Purity also adds 1:1 to your highest element's stack purity (cap +60).",
                "Your heart demon gain is +25%.",
            ),
        ],
    },
    # 8. Kỳ Đạo (68-ky-go.md) — open
    {
        "id": "ky_go",
        "name": "Kỳ Đạo",
        "title": "Nhất Cục Thiên Hạ",
        "gloss": "Go — the World in One Game",
        "summary": "Sequenced Opening Book bursts, reactive Answer Move foresight, strategic art sacrifices, feint punishes, and endgame counting.",
        "category": "arts",
        "accent": "#647B8C",
        "req": {},
        "silhouette": "sil_ky_go",
        "road_name": "Kỳ Cục Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Kiến Kỳ Cục (Glimpse of Go)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "crit_damage_pct",
            "defense_pct", "khi_huyet_pct", "ngo_tinh", "tam_ma_resist_pct",
            "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tien_tri", "name": "Tiên Tri", "gloss": "Foresight",
                "small_name": "Tiên Tri Khí",
                "small": [("than_thuc_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Đọc Bàn Cờ (Read the Board)", [("than_thuc_pct", [], 2.0)]),
                    ("Trước Hai Nước (Two Moves Ahead)", [("defense_pct", [], 2.0)]),
                    ("Kỳ Thủ Bình Tĩnh (Calm Player)", [("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Ứng Thủ (Answer Move)", "Answer Move", "major",
                    "Name one foe art pre-fight; your paired art fires immediately when it fires at 70% damage.",
                ),
                "minors": [
                    eff(
                        "Nhìn Cờ (See the Board)", "See the Board", "minor",
                        "Reveal the foe's slot order and guards before the fight begins.",
                    ),
                    eff(
                        "Nước Ép (Forced Move)", "Forced Move", "minor",
                        "Delay the foe's first art each fight by 0.5 s.",
                    ),
                ],
            },
            {
                "id": "bo_cuc", "name": "Bố Cục", "gloss": "The Opening",
                "small_name": "Bố Cục Khí",
                "small": [("art_speed_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Sách Khai Cuộc (Opening Book)", [("art_speed_pct", [], 2.0)]),
                    ("Khai Cuộc Mạnh (Strong Start)", [("attack_pct", [], 2.0)]),
                    ("Chiếm Góc (Corner First)", [("art_cost_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Bố Cục (The Opening)", "The Opening", "major",
                    "Your first 3 damaging non-talisman arts fire in sequence from 1 s, 0.4 s apart, once per fight.",
                ),
                "minors": [
                    eff(
                        "Quân Đầu (First Stone)", "First Stone", "minor",
                        "Your first art in slot order costs zero linh lực on its first firing.",
                    ),
                    eff(
                        "Thế Cờ (Shape)", "Shape", "minor",
                        "Arts in slots 1 to 3 deal L2 +8.",
                    ),
                ],
            },
            {
                "id": "hu_chieu_ky", "name": "Hư Chiêu Kỳ", "gloss": "Feints in Play",
                "small_name": "Hư Chiêu Khí",
                "small": [("art_cost_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thăm Dò (Probe)", [("art_cost_pct", [], 2.0)]),
                    ("Thang (Ladder)", [("attack_pct", [], 2.0)]),
                    ("Diệu Thủ (Tesuji)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Thăm Rồi Phạt (Probe and Punish)", "Probe and Punish", "major",
                    "When your hit triggers a foe counter, reflect, or thorns, your next art within 2 s gains L5 +30.",
                ),
                "minors": [
                    eff(
                        "Nước Thử (Test Move)", "Test Move", "minor",
                        "Your cheapest slotted art costs 50% less linh lực.",
                    ),
                    eff(
                        "Tranh Cướp (Ko Fight)", "Ko Fight", "minor",
                        "When the foe reapplies a curse you just cleansed, become immune to it for 2 s.",
                    ),
                ],
            },
            {
                "id": "khi_tu", "name": "Khí Tử", "gloss": "Sacrifice",
                "small_name": "Khí Tử Khí",
                "small": [("art_cost_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Bỏ Quân (Give a Stone)", [("art_cost_pct", [], 2.0)]),
                    ("Thế Dày (Thick Shape)", [("khi_huyet_pct", [], 2.0)]),
                    ("Nhóm Mạnh (Strong Group)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Khí Tử Tranh Tiên (Sacrifice)", "Sacrifice", "major",
                    "Unslot one 6 s+ art at its guard to refund 30% max linh lực and grant other arts +12% damage and -10% cost.",
                ),
                "minors": [
                    eff(
                        "Mất Ít (Small Loss)", "Small Loss", "minor",
                        "A sacrificed art's slot fires your basic attack one extra time.",
                    ),
                    eff(
                        "Nhóm Sống (Living Group)", "Living Group", "minor",
                        "After a sacrifice, curses on you last 1 pulse less.",
                    ),
                ],
            },
            {
                "id": "tan_cuc", "name": "Tàn Cục", "gloss": "Endgame",
                "small_name": "Tàn Cục Khí",
                "small": [("attack_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Tàn Cục Chính Xác (Endgame Precision)", [("attack_pct", [], 2.0)]),
                    ("Đếm Điểm (Count the Score)", [("defense_pct", [], 2.0)]),
                    ("Quân Cuối (Last Stone)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Đếm Mục (Counting)", "Counting", "major",
                    "After 20 s, gain L5 +10 per affordable art lead you hold over the foe (cap +40).",
                ),
                "minors": [
                    eff(
                        "Tàn Cục Kiên Nhẫn (Patient Endgame)", "Patient Endgame", "minor",
                        "After 20 s of fighting, your art costs are 10% lower.",
                    ),
                    eff(
                        "Đầu Hàng (Resign)", "Resign", "minor",
                        "Once per fight after 20 s, if foe health share is 3x yours, your slotted escape succeeds for certain.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "tien_tri", "Mỗi Nước Đều Tính (Every Move Was Planned)", "Every Move Was Planned", "keystone",
                "Set two guards per art and name 2 foe arts with Answer Move.",
                "Your art speed bonuses count at half.",
            ),
            cap(
                "bo_cuc", "Nhất Cục Thiên Hạ (The World in One Game)", "The World in One Game", "keystone",
                "The Opening fires 5 arts in sequence instead of 3.",
                "After the opening, your arts cost 20% more.",
            ),
            cap(
                "khi_tu", "Thí Long (Sacrifice the Dragon)", "Sacrifice the Dragon", "keystone",
                "Sacrifice may be triggered twice in one fight.",
                "Your max linh lực is -10%.",
            ),
        ],
    },
    # 9. Mệnh Đạo (12-menh.md) — open
    {
        "id": "menh",
        "name": "Mệnh Đạo",
        "title": "Thiên Cơ",
        "gloss": "Fate — Heaven's Secret",
        "summary": "Deterministic counted crits and dodges, amplified khí vận fortune shifts, omen divination, star signs, and Ill Star hexes.",
        "category": "heaven",
        "accent": "#D4B66A",
        "req": {},
        "silhouette": "sil_menh",
        "road_name": "Thiên Cơ Lộ",
        "road_spec": [("khi_van", [], 2.0)],
        "start_name": "Kiến Thiên Cơ (Glimpse of Fate)",
        "theme_stats": [
            "co_duyen_pct", "crit_chance_pct", "crit_damage_pct", "escape_pct",
            "evade_pct", "khi_huyet_pct", "khi_van", "status_duration_pct",
            "status_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tinh_tuong", "name": "Tinh Tượng", "gloss": "Star Signs",
                "small_name": "Tinh Tượng Khí",
                "small": [("khi_van", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Sinh Sao Tốt (Born Under a Good Star)", [("khi_van", [], 2.0)]),
                    ("Dấu Sao (Star Mark)", [("crit_chance_pct", [], 2.0)]),
                    ("Cung Mệnh (Ascendant)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Bản Mệnh Tinh (Your Star)", "Your Star", "major",
                    "Receive one of 12 Star Signs granting a fixed +8% stat blessing tied to your birth chart.",
                ),
                "minors": [
                    eff(
                        "Giờ Hoàng Đạo (Lucky Hour)", "Lucky Hour", "minor",
                        "Breakthroughs attempted during your Star Sign's month gain +1 pp.",
                    ),
                    eff(
                        "Sao Che (Star's Shelter)", "Star's Shelter", "minor",
                        "The first crit aimed at you each fight is negated into a normal hit.",
                    ),
                ],
            },
            {
                "id": "khi_van", "name": "Khí Vận", "gloss": "Fortune",
                "small_name": "Khí Vận Khí",
                "small": [("khi_van", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Thiên Sủng (Heaven's Favour)", [("khi_van", [], 2.0)]),
                    ("Kỳ Ngộ (Chance Meeting)", [("co_duyen_pct", [], 2.0)]),
                    ("Cốt May (Lucky Bones)", [("khi_van", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Thiên Mệnh Sở Quy (Favoured by Heaven)", "Favoured by Heaven", "major",
                    "Your khí vận fortune's favourable shift on combat rolls is doubled.",
                ),
                "minors": [
                    eff(
                        "Thoát Hiểm May (Lucky Escape)", "Lucky Escape", "minor",
                        "Your khí vận fortune also shifts your escape chance upward.",
                    ),
                    eff(
                        "Lộc Trời (Windfall)", "Windfall", "minor",
                        "Fights you win yield 10% more spirit stones and materials.",
                    ),
                ],
            },
            {
                "id": "boi_toan", "name": "Bói Toán", "gloss": "Divination",
                "small_name": "Bói Toán Khí",
                "small": [("co_duyen_pct", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Cỏ Thi (Yarrow Stalks)", [("co_duyen_pct", [], 2.0)]),
                    ("Mai Rùa (Tortoise Shell)", [("than_thuc_pct", [], 2.0)]),
                    ("Đọc Điềm (Omen Reader)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Xem Quẻ (Read the Omens)", "Read the Omens", "major",
                    "Once per season, foresee the next world event and choose to meet or avoid it.",
                ),
                "minors": [
                    eff(
                        "Biết Trước (Foreknowledge)", "Foreknowledge", "minor",
                        "At fight start, reveal the foe's guards and art slot order.",
                    ),
                    eff(
                        "Tránh Hung (Ill Omen Avoided)", "Ill Omen Avoided", "minor",
                        "The first event each year that would cost lifespan costs half.",
                    ),
                ],
            },
            {
                "id": "dinh_menh", "name": "Định Mệnh", "gloss": "Destiny",
                "small_name": "Định Mệnh Khí",
                "small": [("crit_chance_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Kích Định (Fated Strike)", [("crit_chance_pct", [], 2.0)]),
                    ("Né Định (Fated Dodge)", [("evade_pct", [], 2.0)]),
                    ("Tay Số Mệnh (Destiny's Hand)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Số Kích (Fated Blow)", "Fated Blow", "major",
                    "Every 8th hit you land is a guaranteed crit on a deterministic counter.",
                ),
                "minors": [
                    eff(
                        "Số Né (Fated Dodge)", "Fated Dodge", "minor",
                        "Every 8th hit aimed at you is evaded on a deterministic counter.",
                    ),
                    eff(
                        "Lề Số Mệnh (Fate's Margin)", "Fate's Margin", "minor",
                        "Your Fated counters begin each fight pre-charged at 4.",
                    ),
                ],
            },
            {
                "id": "hung_tinh", "name": "Hung Tinh", "gloss": "Ill Star",
                "small_name": "Hung Tinh Khí",
                "small": [("khi_van", [], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Sao Xấu (Ill Star)", [("status_duration_pct", [], 2.0)]),
                    ("Điềm Đen (Black Omen)", [("khi_van", [], 2.0)]),
                    ("Ngày Xui (Unlucky Day)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Hung Tinh Chiếu (Ill Star)", "Ill Star", "major",
                    "Your hits hex the foe with Ill Star for 3 pulses, shifting its crit, evade, status, and escape rolls downward.",
                ),
                "minors": [
                    eff(
                        "Xui Xẻo (Jinx)", "Jinx", "minor",
                        "The foe's first status application against you each fight fails.",
                    ),
                    eff(
                        "Vận Xui Lan (Bad Luck Spreads)", "Bad Luck Spreads", "minor",
                        "Your curses gain +10 pp status chance against foes with lower fortune.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "dinh_menh", "Thiên Tùy Nhân Nguyện (The Heavens Bend)", "The Heavens Bend", "keystone",
                "Convert one chosen chance (crit, evade, or status) into a deterministic counted meter.",
                "Fortune does nothing for you.",
            ),
            cap(
                "boi_toan", "Thiên Cơ (Heaven's Secret)", "Heaven's Secret", "keystone",
                "Read the Omens may be cast once per month instead of once per season.",
                "Each omen read inflicts 3 heart demon.",
            ),
            cap(
                "khi_van", "Thiên Mệnh Chi Tử (Child of Fortune)", "Child of Fortune", "keystone",
                "Fortune's favourable shift on your rolls is tripled.",
                "Your counted chances cannot be used: you live by the roll.",
            ),
            cap(
                "tinh_tuong", "Cải Tinh (Change Your Star)", "Change Your Star", "keystone",
                "Claim a second Star Sign blessing alongside your first.",
                "Your fortune is halved.",
            ),
        ],
    },
    # 10. Mị Đạo (48-mi.md) — open
    {
        "id": "mi",
        "name": "Mị Đạo",
        "title": "Khuynh Thành",
        "gloss": "Charm — City-Toppling Beauty",
        "summary": "Enthralling soul control, hybrid Fire-and-Soul Fox Fire, opening-glance hesitation, allure dampening, and silver-tongued persuasion.",
        "category": "soul",
        "accent": "#E06CA8",
        "req": {},
        "silhouette": "sil_mi",
        "road_name": "Khuynh Thành Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Kiến Khuynh Thành (Glimpse of Charm)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "dao_tam", "evade_pct",
            "mission_income_pct", "soul_res_pct", "stack_effect_pct",
            "status_duration_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "mi_luc", "name": "Mị Lực", "gloss": "Allure",
                "small_name": "Mị Lực Khí",
                "small": [("dao_tam", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Nhan Sắc (Grace of Face)", [("dao_tam", [], 2.0)]),
                    ("Khó Nắm (Elusive)", [("evade_pct", [], 2.0)]),
                    ("Hương Thơm Tỏa (Fragrance)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Mị Lực (Allure)", "Allure", "major",
                    "Foes not above your realm deal 10% less to you, and their crits against you deal 20% less.",
                ),
                "minors": [
                    eff(
                        "Ánh Mắt Dịu (Soft Gaze)", "Soft Gaze", "minor",
                        "The foe's first hit each fight is dampened by 30%.",
                    ),
                    eff(
                        "Quyến Rũ (Captivating)", "Captivating", "minor",
                        "World events with persuasion paths always unlock one for you.",
                    ),
                ],
            },
            {
                "id": "thuyet_phuc", "name": "Thuyết Phục", "gloss": "Persuasion",
                "small_name": "Thuyết Phục Khí",
                "small": [("mission_income_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Lời Ngọt (Honeyed Words)", [("mission_income_pct", [], 2.0)]),
                    ("Nhiều Bạn (Many Friends)", [("co_duyen_pct", [], 2.0)]),
                    ("Lưỡi Bạc (Silver Tongue)", [("mission_income_pct", [], 1.0), ("dao_tam", [], 1.0)]),
                ],
                "major": eff(
                    "Hóa Địch Thành Bạn (Turn Enemies)", "Turn Enemies", "major",
                    "Once per season, talk down a hostile NPC encounter into neutrality without fighting.",
                ),
                "minors": [
                    eff(
                        "Bớt Giá (Discount)", "Discount", "minor",
                        "Enjoy -5% purchase prices at every shop.",
                    ),
                    eff(
                        "Nợ Ân Tình (Favour Owed)", "Favour Owed", "minor",
                        "Hostile NPCs you talk down owe you a future favour event.",
                    ),
                ],
            },
            {
                "id": "me_hoac", "name": "Mê Hoặc", "gloss": "Enthral",
                "small_name": "Mê Hoặc Khí",
                "small": [("status_duration_pct", [], 1.0), ("x_soul", [], 1.0)],
                "notables": [
                    ("Mê Mẩn (Spellbound)", [("status_duration_pct", [], 2.0)]),
                    ("Giọng Ma Mị (Siren)", [("x_soul", [], 2.0)]),
                    ("Độc Ngọt (Sweet Poison)", [("attack_pct", ["poison"], 2.0)]),
                ],
                "major": eff(
                    "Mê Hoặc (Enthral)", "Enthral", "major",
                    "Your soul hits apply Heavy Breath and Sealed Meridian together as Enthral (6 s reapply lockout).",
                ),
                "minors": [
                    eff(
                        "Mê Lâu (Lingering Charm)", "Lingering Charm", "minor",
                        "Enthral curses last 1 pulse longer (clamped 1-5).",
                    ),
                    eff(
                        "Vết Thương Ngọt (Charmed Wound)", "Charmed Wound", "minor",
                        "Your hits against an Enthralled foe leech 3% health.",
                    ),
                ],
            },
            {
                "id": "ho_hoa", "name": "Hồ Hỏa", "gloss": "Fox Fire",
                "small_name": "Hồ Hỏa Khí",
                "small": [("attack_pct", ["fire"], 1.0), ("x_soul", [], 1.0)],
                "notables": [
                    ("Cửu Vĩ (Nine Tails)", [("attack_pct", ["fire"], 1.0), ("x_soul", [], 1.0)]),
                    ("Lửa Ma Cáo (Will-o'-Fox)", [("stack_effect_pct", ["hoa", "buff"], 2.0)]),
                    ("Cáo Khôn (Fox's Cunning)", [("evade_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Hồ Hỏa (Fox Fire)", "Fox Fire", "major",
                    "Your Fire arts gain an added Soul part equal to 15% of their damage (sharing soul lockout).",
                ),
                "minors": [
                    eff(
                        "Ánh Cáo (Fox Light)", "Fox Light", "minor",
                        "Every 4th Fire hit applies 1 Slackened Soul stack.",
                    ),
                    eff(
                        "Chín Mạng (Nine Lives)", "Nine Lives", "minor",
                        "Once per fight, refuse Down at 1 health.",
                    ),
                ],
            },
            {
                "id": "liec_mat", "name": "Liếc Mắt", "gloss": "The Glance",
                "small_name": "Liếc Mắt Khí",
                "small": [("evade_pct", [], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Liếc Ngang (Sidelong Look)", [("evade_pct", [], 2.0)]),
                    ("Mi Cụp (Lowered Lashes)", [("status_duration_pct", [], 2.0)]),
                    ("Khuynh Thành (City-Toppling)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff(
                    "Nhất Cố Khuynh Thành (One Glance Topples a City)", "One Glance Topples a City", "major",
                    "At fight start, Enthral the foe for 3 s and delay its first art by 1 s.",
                ),
                "minors": [
                    eff(
                        "Tái Cố (Second Glance)", "Second Glance", "minor",
                        "Your opening Enthral lasts 1 s longer.",
                    ),
                    eff(
                        "Quay Đi (Look Away)", "Look Away", "minor",
                        "While Enthralled, the foe cannot land critical hits.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "me_hoac", "Vô Nhân Nhẫn Kích (No One Will Strike You)", "No One Will Strike You", "keystone",
                "Enthral's reapply lockout halves to 3 s.",
                "Your own hits deal 30% less (L2 -30).",
            ),
            cap(
                "ho_hoa", "Cửu Vĩ Hồ (Nine-Tailed Fox)", "Nine-Tailed Fox", "keystone",
                "Fox Fire's added Soul part rises to 30%.",
                "You cannot slot soul arts.",
            ),
            cap(
                "mi_luc", "Khuynh Quốc Khuynh Thành (City-Toppling Beauty)", "City-Toppling Beauty", "keystone",
                "Allure also dampens foes one realm above you.",
                "Rivals' grudges against you are doubled.",
            ),
        ],
    },
    # 11. Nhẫn Đạo (49-nhan.md) — open
    {
        "id": "nhan",
        "name": "Nhẫn Đạo",
        "title": "Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh",
        "gloss": "Forbearance — Endure a Moment, and Wind and Waves Fall Still",
        "summary": "Damage-taken Endured Strength stores, uncapped Patience late-fight scaling, Iron Will curse fueling, and Slow Burn regeneration.",
        "category": "defense",
        "accent": "#829B79",
        "req": {},
        "silhouette": "sil_nhan",
        "road_name": "Nhẫn Nại Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Nhẫn Nại (Glimpse of Forbearance)",
        "theme_stats": [
            "attack_pct", "block_rating", "body_shield_pct", "crit_damage_pct",
            "health_regen_inc_pct", "health_regen_pct", "khi_huyet_pct",
            "soul_res_pct", "status_resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "kien_nhan", "name": "Kiên Nhẫn", "gloss": "Patience",
                "small_name": "Kiên Nhẫn Khí",
                "small": [("attack_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Chờ Đợi (Wait)", [("attack_pct", [], 2.0)]),
                    ("Hơi Dài (Long Breath)", [("health_regen_pct", [], 2.0)]),
                    ("Thời Gian Là Của Ta (Time Is Mine)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Kiên Nhẫn (Patience)", "Patience", "major",
                    "Past 15 s, gain L5 +2 per second (cap +60); before 15 s, your hits deal 15% less.",
                ),
                "minors": [
                    eff(
                        "Khởi Chậm (Patient Start)", "Patient Start", "minor",
                        "During the first 15 s, damage you take is dampened by 15%.",
                    ),
                    eff(
                        "Bền Hơn (Outlast)", "Outlast", "minor",
                        "After 45 s of fight, gain +30% regeneration to both pools.",
                    ),
                ],
            },
            {
                "id": "chiu_dung", "name": "Chịu Đựng", "gloss": "Bear It",
                "small_name": "Chịu Đựng Khí",
                "small": [("khi_huyet_pct", [], 1.0), ("block_rating", [], 1.0)],
                "notables": [
                    ("Chịu Đòn (Take the Blow)", [("khi_huyet_pct", [], 2.0)]),
                    ("Gồng (Brace)", [("block_rating", [], 2.0)]),
                    ("Nuốt Đau (Swallow Pain)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Nhẫn Lực (Endured Strength)", "Endured Strength", "major",
                    "Store 20% of health damage taken (cap 50% max health); each art spends up to 5% for up to L5 +25.",
                ),
                "minors": [
                    eff(
                        "Cắn Môi (Bite the Lip)", "Bite the Lip", "minor",
                        "The first 3 hits against you each fight are dampened by 15%.",
                    ),
                    eff(
                        "Tràn Đau (Overflow of Pain)", "Overflow of Pain", "minor",
                        "When your Endured Strength store is full, your basic attack spends from it too.",
                    ),
                ],
            },
            {
                "id": "y_chi", "name": "Ý Chí", "gloss": "Iron Will",
                "small_name": "Ý Chí Khí",
                "small": [("status_resist_pct", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Ý Sắt Đá (Will of Iron)", [("status_resist_pct", [], 2.0)]),
                    ("Tâm Không Cong (Unbent Mind)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Nghiến Răng (Clenched Teeth)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Ý Chí Sắt (Iron Will)", "Iron Will", "major",
                    "Each curse placed on you adds 3% max health to Endured Strength (or heals 2% without it).",
                ),
                "minors": [
                    eff(
                        "Nhún Vai (Shrug)", "Shrug", "minor",
                        "Curses on you last 1 pulse less (clamped 1-5).",
                    ),
                    eff(
                        "Ý Vững (Will Holds)", "Will Holds", "minor",
                        "Fear and Charm effects on you are refused.",
                    ),
                ],
            },
            {
                "id": "tu_thu", "name": "Tử Thủ", "gloss": "Last Stand",
                "small_name": "Tử Thủ Khí",
                "small": [("body_shield_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Giữ Tuyến (Hold the Line)", [("body_shield_pct", [], 2.0)]),
                    ("Tựa Cổng (Back to the Gate)", [("attack_pct", [], 2.0)]),
                    ("Cơn Giận Cuối (Dying Fury)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Tử Thủ (Last Stand)", "Last Stand", "major",
                    "Once per fight below 20% health, release your entire store as a Force trigger and gain half as body shield.",
                ),
                "minors": [
                    eff(
                        "Bám Trụ (Dig In)", "Dig In", "minor",
                        "While below 30% health, gain +20 block rating.",
                    ),
                    eff(
                        "Đứng Đến Sáng (Stand Until Dawn)", "Stand Until Dawn", "minor",
                        "After Last Stand triggers, double your health regeneration for 6 s.",
                    ),
                ],
            },
            {
                "id": "am_i", "name": "Âm Ỉ", "gloss": "Slow Burn",
                "small_name": "Âm Ỉ Khí",
                "small": [("health_regen_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Than Trong (Embers Within)", [("health_regen_pct", [], 2.0)]),
                    ("Lửa Đều (Steady Flame)", [("khi_huyet_pct", [], 2.0)]),
                    ("Âm Ỉ Cháy (Smoulder)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": eff(
                    "Âm Ỉ (Slow Burn)", "Slow Burn", "major",
                    "Each pulse adds +0.01 pp flat health regeneration for the fight (cap +0.6 pp).",
                ),
                "minors": [
                    eff(
                        "Than Ấm (Warm Coals)", "Warm Coals", "minor",
                        "Begin each fight with +20% health regeneration from Slow Burn.",
                    ),
                    eff(
                        "Không Tắt (Never Out)", "Never Out", "minor",
                        "Stagnation cannot reduce regeneration gained from Slow Burn.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "kien_nhan", "Nhẫn Giả Thắng (Whoever Lasts, Wins)", "Whoever Lasts, Wins", "keystone",
                "Patience has no cap and begins scaling from 10 s instead of 15 s.",
                "Before 10 s, your hits deal 40% less.",
            ),
            cap(
                "chiu_dung", "Nhẫn Nhất Thời (Endure a Moment)", "Endure a Moment", "keystone",
                "Endured Strength stores 40% of damage taken up to 100% of max health.",
                "Your ward strength is halved.",
            ),
            cap(
                "am_i", "Phong Bình Lãng Tĩnh (Wind and Waves Fall Still)", "Wind and Waves Fall Still", "keystone",
                "Slow Burn adds +0.02 pp flat health regeneration per pulse (cap +1.0 pp).",
                "Your hits deal 20% less (L2 -20).",
            ),
        ],
    },
    # 12. Phong Đạo (21-phong.md) — variant Wind >= 30
    {
        "id": "phong",
        "name": "Phong Đạo",
        "title": "Thanh Phong",
        "gloss": "Wind — Clear Breeze",
        "summary": "Speed past cooldown_min converted to damage, evade-fuelled Wind stacks, rapid Bleed wind blades, Thunder-crit tempests, and instant escape.",
        "category": "element",
        "accent": "#6EE0B8",
        "req": {"variants": {"phong": 30}},
        "silhouette": "sil_phong",
        "road_name": "Thanh Phong Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Kiến Thanh Phong (Glimpse of Wind)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "crit_chance_pct",
            "crit_damage_pct", "escape_pct", "evade_pct", "stack_duration_pct",
            "stack_effect_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "cuong_phong", "name": "Cuồng Phong", "gloss": "Gale",
                "small_name": "Cuồng Phong Khí",
                "small": [("art_speed_pct", [], 1.0), ("stack_effect_pct", ["phong", "buff"], 1.0)],
                "notables": [
                    ("Gào Thét (Howling)", [("art_speed_pct", [], 2.0)]),
                    ("Gió Xuôi (Tailwind)", [("stack_effect_pct", ["phong", "buff"], 2.0)]),
                    ("Cơn Gió (Gust)", [("art_speed_pct", [], 1.0), ("art_cost_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Quá Hạn (Over the Limit)", "Over the Limit", "major",
                    "Art speed clipped by cooldown_min converts to L5 +1 per 10% clipped (cap +40).",
                ),
                "minors": [
                    eff(
                        "Tăng Tốc (Quickening)", "Quickening", "minor",
                        "Each art you fire grants 1 Wind buff stack for 4 pulses.",
                    ),
                    eff(
                        "Hồi Phong (Second Wind)", "Second Wind", "minor",
                        "When linh lực falls below 25%, spend half your Wind stacks to restore 0.5% max linh lực each.",
                    ),
                ],
            },
            {
                "id": "phieu", "name": "Phiêu", "gloss": "Drift",
                "small_name": "Phiêu Diêu Khí",
                "small": [("evade_pct", [], 1.0), ("stack_duration_pct", ["phong", "buff"], 1.0)],
                "notables": [
                    ("Bông Lau (Thistledown)", [("evade_pct", [], 2.0)]),
                    ("Bước Lông (Feather Step)", [("evade_pct", [], 1.0), ("escape_pct", [], 1.0)]),
                    ("Bước Mây (Cloud Walk)", [("stack_duration_pct", ["phong", "buff"], 2.0)]),
                ],
                "major": eff(
                    "Diệp Tùy Phong (Leaf in the Wind)", "Leaf in the Wind", "major",
                    "Each hit you evade grants 2 Wind buff stacks for 6 pulses and restores 0.4% max linh lực.",
                ),
                "minors": [
                    eff(
                        "Trượt (Slip)", "Slip", "minor",
                        "After you evade a hit, your next hit cannot be evaded.",
                    ),
                    eff(
                        "Thân Nhẹ (Light Body)", "Light Body", "minor",
                        "Gain +1 pp evade per 10 Wind buff stacks held (cap +6).",
                    ),
                ],
            },
            {
                "id": "phong_nhan", "name": "Phong Nhận", "gloss": "Wind Blades",
                "small_name": "Phong Nhận Khí",
                "small": [("attack_pct", ["physical"], 1.0), ("attack_pct", ["phong"], 1.0)],
                "notables": [
                    ("Lưỡi Mỏng (Thin Blade)", [("attack_pct", ["physical"], 2.0)]),
                    ("Gió Cắt (Razor Wind)", [("attack_pct", ["phong"], 2.0)]),
                    ("Rít (Keening)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff(
                    "Thiên Đao Vạn Quả (A Thousand Cuts)", "A Thousand Cuts", "major",
                    "Quick-tagged Wind arts apply 1 Bleed and 1 Wind debuff stack (4 pulses); Bleed stacks up to 8.",
                ),
                "minors": [
                    eff(
                        "Phong Tiễn (Wind Shear)", "Wind Shear", "minor",
                        "Your Physical hits deal L5 +12 to a foe that has evaded you this fight.",
                    ),
                    eff(
                        "Không Khí Cắt (Cutting Air)", "Cutting Air", "minor",
                        "Your basic attack applies 1 Wind debuff stack for 4 pulses.",
                    ),
                ],
            },
            {
                "id": "bao_tap", "name": "Bão Táp", "gloss": "Tempest",
                "small_name": "Bão Táp Khí",
                "small": [("crit_chance_pct", ["phong"], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Giông (Squall)", [("crit_chance_pct", ["phong"], 2.0)]),
                    ("Hắc Phong (Black Wind)", [("art_speed_pct", [], 1.0), ("crit_damage_pct", [], 1.0)]),
                    ("Hạ Áp (Pressure Drop)", [("stack_effect_pct", ["phong", "buff"], 2.0)]),
                ],
                "major": eff(
                    "Tốc Tức Lôi (Speed Is Lightning)", "Speed Is Lightning", "major",
                    "Each Wind buff stack you hold also counts as 0.5 Thunder buff stacks for crit chance and accuracy.",
                ),
                "minors": [
                    eff(
                        "Gió Giật Xuống (Downburst)", "Downburst", "minor",
                        "When your art lands a crit, gain 2 Wind buff stacks for 4 pulses.",
                    ),
                    eff(
                        "Mắt Lặng (Eye of Calm)", "Eye of Calm", "minor",
                        "While holding 30+ Wind buff stacks, 15% of your evade also applies to ticks.",
                    ),
                ],
            },
            {
                "id": "lang_du", "name": "Lãng Du", "gloss": "The Wanderer",
                "small_name": "Lãng Du Khí",
                "small": [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Đường Xa (Long Road)", [("travel_speed_pct", [], 2.0)]),
                    ("Cuốn Theo Gió (Gone with the Wind)", [("escape_pct", [], 2.0)]),
                    ("Chân Rảnh (Footloose)", [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff(
                    "Vô Định Xứ (Never in One Place)", "Never in One Place", "major",
                    "Your escape art has zero channel time and fires instantly at its guard; if it fails, its cooldown halves.",
                ),
                "minors": [
                    eff(
                        "Gió Sau Lưng (Wind at the Back)", "Wind at the Back", "minor",
                        "Fights ended by fleeing do not count as defeats for heart demon.",
                    ),
                    eff(
                        "Biết Trời (Weather Sense)", "Weather Sense", "minor",
                        "Storm travel events unlock an extra choice for you.",
                    ),
                ],
            },
        ],
        "capstones": [
            cap(
                "phieu", "Lưu Phong (Flowing Wind)", "Flowing Wind", "keystone",
                "Each 1 pp of evade above evade_cap converts into +2 block rating.",
                "Your max health is 30% lower.",
            ),
            cap(
                "cuong_phong", "Phong Vô Để (The Wind Has No Floor)", "The Wind Has No Floor", "keystone",
                "Your cooldown_min is 20% lower.",
                "Your arts cost 40% more.",
            ),
            cap(
                "phong_nhan", "Vạn Nhận (Ten Thousand Blades)", "Ten Thousand Blades", "keystone",
                "Your quick arts strike twice at 50% damage each per firing.",
                "Your slow arts cannot be slotted.",
            ),
            cap(
                "bao_tap", "Thanh Phong (Clear Breeze)", "Clear Breeze", "keystone",
                "Your Wind buff stacks never expire while you have evaded in the last 4 s.",
                "You cannot slot a ward with a block payload.",
            ),
        ],
    },
]


RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    # Intra-Way rivals
    (("dong_tinh", "Swift as a Fleeing Hare"), ("dong_tinh", "Still as a Maiden")),
    (("dong_tinh", "Swift as a Fleeing Hare"), ("dong_tinh", "Two Stances, One Master")),
    (("dong_tinh", "Still as a Maiden"), ("dong_tinh", "Two Stances, One Master")),
    (("dong_tinh", "Swift as a Fleeing Hare"), ("dong_tinh", "Stillness Gives Birth to Motion")),
    (("dong_tinh", "Still as a Maiden"), ("dong_tinh", "Stillness Gives Birth to Motion")),
    (("huyet", "Life Is the Only Currency"), ("huyet", "Crimson Aegis")),
    (("menh", "The Heavens Bend"), ("menh", "Child of Fortune")),
    # Intra-wave cross-Way rivals (matching CAPSTONE_TAGS exclusions)
    (("dao_arm", "Answer Every Blow"), ("ky_go", "The World in One Game")),
    (("dao_arm", "Heaven-Splitting Edge"), ("ky_go", "The World in One Game")),
    (("dao_arm", "Heaven-Splitting Edge"), ("phong", "Ten Thousand Blades")),
    (("dao_arm", "Mad Saber"), ("phong", "Flowing Wind")),
    (("dao_arm", "Mad Saber"), ("phong", "Clear Breeze")),
    (("dieu", "Cold River"), ("phong", "The Wind Has No Floor")),
    (("hieu", "Lineage Blessing"), ("hong_tran", "Cultivated among Mortals")),
    (("hoang_tuyen", "Ninefold Lantern"), ("mi", "Nine-Tailed Fox")),
    (("ky_go", "Every Move Was Planned"), ("phong", "The Wind Has No Floor")),
]


CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("dao_arm", "Heaven-Splitting Edge"): (["multi_damaging_art"], ["slow_saber_art"]),
    ("dao_arm", "Mad Saber"): (["evade_build"], []),
    ("dao_arm", "Sea of Blood Saber"): (["direct_heal"], ["bleed_build"]),
    ("dao_arm", "Answer Every Blow"): (["multi_art_3plus"], []),
    ("dieu", "The Fish Comes to the Hook"): (["sustained_hit_dmg"], []),
    ("dieu", "Cold River"): (["high_art_speed"], []),
    ("dieu", "The Straight Hook"): (["early_reel"], []),
    ("dong_tinh", "Two Stances, One Master"): (["fast_stance_switch"], ["stance_switching"]),
    ("dong_tinh", "Swift as a Fleeing Hare"): (["stillness_stance", "stance_switching"], ["motion_stance"]),
    ("dong_tinh", "Still as a Maiden"): (["motion_stance", "stance_switching"], ["stillness_stance"]),
    ("dong_tinh", "Stillness Gives Birth to Motion"): (["long_motion"], ["stance_switching"]),
    ("hieu", "Lineage Blessing"): (["sect_switching"], ["sect_member"]),
    ("hieu", "Drink Water, Remember the Source"): (["unpaid_debts"], []),
    ("hoang_tuyen", "One Foot Already Below"): (["healing_focused"], []),
    ("hoang_tuyen", "The Road to the Springs"): (["max_hp_scaling"], []),
    ("hoang_tuyen", "Ninefold Lantern"): (["non_soul_dmg"], ["soul_art"]),
    ("hoang_tuyen", "The Springs Run Both Ways"): (["max_hp_scaling"], []),
    ("hong_tran", "Cultivated among Mortals"): (["sect_member", "cave_abode_home"], []),
    ("hong_tran", "Ten Thousand Fathoms"): (["stone_hoarding"], []),
    ("hong_tran", "Every Bond a Root"): (["bond_loss_safe"], []),
    ("huyet", "Life Is the Only Currency"): (["max_hp_scaling"], ["ward_slot"]),
    ("huyet", "Sea of Blood"): (["non_bleed_dmg"], ["bleed_build"]),
    ("huyet", "Crimson Aegis"): (["ward_slot"], []),
    ("huyet", "Bloodline Sovereign"): (["low_tam_ma"], []),
    ("ky_go", "Every Move Was Planned"): (["high_art_speed"], []),
    ("ky_go", "The World in One Game"): (["low_cost_late"], ["multi_art_3plus", "multi_damaging_art"]),
    ("ky_go", "Sacrifice the Dragon"): (["max_qi_scaling"], []),
    ("menh", "The Heavens Bend"): (["fortune_rolls"], ["counted_chance"]),
    ("menh", "Heaven's Secret"): (["zero_tam_ma"], []),
    ("menh", "Child of Fortune"): (["counted_chance"], ["fortune_rolls"]),
    ("menh", "Change Your Star"): (["full_fortune"], []),
    ("mi", "No One Will Strike You"): (["direct_hit_carry"], []),
    ("mi", "Nine-Tailed Fox"): (["soul_art"], ["fire_art"]),
    ("mi", "City-Toppling Beauty"): (["peaceful_rivals"], []),
    ("nhan", "Whoever Lasts, Wins"): (["early_burst"], []),
    ("nhan", "Endure a Moment"): (["ward_tank"], []),
    ("nhan", "Wind and Waves Fall Still"): (["direct_hit_carry"], []),
    ("phong", "Flowing Wind"): (["max_hp_scaling"], ["evade_build"]),
    ("phong", "The Wind Has No Floor"): (["cheap_art_loop"], ["high_art_speed"]),
    ("phong", "Ten Thousand Blades"): (["slow_saber_art", "slow_art"], ["quick_art"]),
    ("phong", "Clear Breeze"): (["block_ward"], ["evade_build"]),
}


L10N_VI_DAO: dict[str, dict[str, str]] = {
    "dao_arm": {
        "name": "Đao Đạo",
        "title": "Cuồng Đao",
        "gloss": "Đao — Cuồng Đao",
        "summary": "Tích Cuồng Ý theo đà chém, Hoành Tảo phá mọi hộ thuẫn, Huyết Đao trả máu hồi sinh từ Chảy Máu và Hồi Đao phản kích khi đỡ đòn.",
    },
    "dieu": {
        "name": "Điếu Đạo",
        "title": "Hàn Giang Độc Điếu",
        "gloss": "Câu cá — Hàn Giang Độc Điếu",
        "summary": "Thả Câu tích trọng lượng chờ thời điểm giật cần, Cắn Câu bẫy nhịp mở đầu, cơ duyên sông nước, Mắc Câu khóa chân và tĩnh dưỡng bên hồ.",
    },
    "dong_tinh": {
        "name": "Động Tĩnh Đạo",
        "title": "Tĩnh Như Xử Nữ, Động Như Thoát Thố",
        "gloss": "Động Tĩnh — Tĩnh Như Xử Nữ, Động Như Thoát Thố",
        "summary": "Chuyển hóa hai thế Động và Tĩnh theo điều kiện đặt trước, tích lực trong Tĩnh bùng nổ khi Động và phát huy đòn đánh thường bất động.",
    },
    "hieu": {
        "name": "Hiếu Đạo",
        "title": "Ẩm Thủy Tư Nguyên",
        "gloss": "Hiếu — Ẩm Thủy Tư Nguyên",
        "summary": "Phúc ấm tổ tiên theo mùa, gia phong lập nền, trung thành tông môn, kế thừa công pháp từ sư phụ và báo ân tích lũy sức mạnh bền lâu.",
    },
    "hoang_tuyen": {
        "name": "Hoàng Tuyền Đạo",
        "title": "Hoàng Tuyền Lộ",
        "gloss": "Hoàng Tuyền — Đường Xuống Hoàng Tuyền",
        "summary": "Hạ Tuyền đánh đổi khí huyết lấy uy lực, Di Ngôn xuất chiêu bằng máu, Dẫn Hồn Đăng tích hồn lực và Âm Thủy kết hợp Băng cùng Độc.",
    },
    "hong_tran": {
        "name": "Hồng Trần Đạo",
        "title": "Vạn Trượng Hồng Trần",
        "gloss": "Hồng Trần — Vạn Trượng Hồng Trần",
        "summary": "Lấy linh thạch đổi uy lực trước trận, duyên phận phàm nhân bảo hộ khí huyết, ngộ đạo từ thất khổ và Phàm Tâm tĩnh hóa tâm ma nơi thị thành.",
    },
    "huyet": {
        "name": "Huyết Đạo",
        "title": "Huyết Hải",
        "gloss": "Huyết — Huyết Hải",
        "summary": "Huyết Giá xuất chiêu bằng khí huyết, Băng Huyết phá trần Chảy Máu kiêm hồi phục, Huyết Thuẫn hóa máu đã chi thành giáp và thức tỉnh Huyết Mạch.",
    },
    "ky_go": {
        "name": "Kỳ Đạo",
        "title": "Nhất Cục Thiên Hạ",
        "gloss": "Cờ Vây — Nhất Cục Thiên Hạ",
        "summary": "Bố Cục xuất chuỗi khai cuộc chính xác, Ứng Thủ đánh chặn chiêu thức đối thủ, Khí Tử thí chiêu lấy nhịp, thăm dò phản phạt và tính toán tàn cục.",
    },
    "menh": {
        "name": "Mệnh Đạo",
        "title": "Thiên Cơ",
        "gloss": "Mệnh — Thiên Cơ",
        "summary": "Biến tỉ lệ bạo kích và né tránh thành nhịp đếm xác định, khuếch đại khí vận, xem quẻ tránh hung, Bản Mệnh Tinh và nguyền rủa Hung Tinh.",
    },
    "mi": {
        "name": "Mị Đạo",
        "title": "Khuynh Thành",
        "gloss": "Mị — Khuynh Thành",
        "summary": "Mê Hoặc kiềm chế thần hồn đối thủ, Hồ Hỏa kết hợp Hỏa và Hồn, Nhất Cố Khuynh Thành đoạt tiên cơ, Mị Lực giảm sát thương và thuyết phục hóa địch.",
    },
    "nhan": {
        "name": "Nhẫn Đạo",
        "title": "Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh",
        "gloss": "Nhẫn — Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh",
        "summary": "Nhẫn Lực tích sát thương chịu đựng thành đòn trả, Kiên Nhẫn càng đánh lâu càng mạnh, Ý Chí Sắt hóa nguyền thành lực và Âm Ỉ tăng hồi phục theo nhịp.",
    },
    "phong": {
        "name": "Phong Đạo",
        "title": "Thanh Phong",
        "gloss": "Phong — Thanh Phong",
        "summary": "Quá Hạn biến tốc độ vượt ngưỡng thành sát thương, Diệp Tùy Phong né đòn tích tầng Phong, Thiên Đao Vạn Quả chém chảy máu, Tốc Tức Lôi và thoát thân tức thì.",
    },
}


L10N_EN_DAO: dict[str, dict[str, str]] = {
    "dao_arm": {
        "name": "Đao Đạo",
        "title": "Cuồng Đao",
        "gloss": "The Saber — the Mad Saber",
        "summary": "Momentum-building Fury stacks, ward-splitting sweeping cuts, blood-paid Bleed sabers, and blocking return strokes.",
    },
    "dieu": {
        "name": "Điếu Đạo",
        "title": "Hàn Giang Độc Điếu",
        "gloss": "Angling — Lone Angler on the Cold River",
        "summary": "Guard-timed Line weight bursts, opening Lure tempo traps, river fortune catches, Hooked locks, and calm-lake sustain.",
    },
    "dong_tinh": {
        "name": "Động Tĩnh Đạo",
        "title": "Tĩnh Như Xử Nữ, Động Như Thoát Thố",
        "gloss": "Motion and Stillness — Still as a Maiden, Swift as a Fleeing Hare",
        "summary": "Alternating Motion and Stillness stances, coiled-spring L5 bursts, unmoving basic-attack scaling, and pure-stance keystones.",
    },
    "hieu": {
        "name": "Hiếu Đạo",
        "title": "Ẩm Thủy Tư Nguyên",
        "gloss": "Filial Piety — Drinking Water, Remember the Source",
        "summary": "Ancestral shrine blessings, house rules, loyal sect backing, master inheritances, and permanent power from repaying kindness.",
    },
    "hoang_tuyen": {
        "name": "Hoàng Tuyền Đạo",
        "title": "Hoàng Tuyền Lộ",
        "gloss": "The Yellow Springs — the Road to the Yellow Springs",
        "summary": "Voluntary Nine Springs max-health gambits, health-paid Last Words casts, carried Soul Lantern charges, and Cold-Chaos Dark Water.",
    },
    "hong_tran": {
        "name": "Hồng Trần Đạo",
        "title": "Vạn Trượng Hồng Trần",
        "gloss": "Red Dust — Ten Thousand Fathoms of Red Dust",
        "summary": "Spirit-stone preparation power, mortal NPC bonds, comprehension tempered by sorrow, and town-life heart-demon calm.",
    },
    "huyet": {
        "name": "Huyết Đạo",
        "title": "Huyết Hải",
        "gloss": "Blood — Sea of Blood",
        "summary": "Health-paid art economy, uncapped healing Bleed stacks, Blood Shields forged from spent life, and Bloodline Purity.",
    },
    "ky_go": {
        "name": "Kỳ Đạo",
        "title": "Nhất Cục Thiên Hạ",
        "gloss": "Go — the World in One Game",
        "summary": "Sequenced Opening Book bursts, reactive Answer Move foresight, strategic art sacrifices, feint punishes, and endgame counting.",
    },
    "menh": {
        "name": "Mệnh Đạo",
        "title": "Thiên Cơ",
        "gloss": "Fate — Heaven's Secret",
        "summary": "Deterministic counted crits and dodges, amplified khí vận fortune shifts, omen divination, star signs, and Ill Star hexes.",
    },
    "mi": {
        "name": "Mị Đạo",
        "title": "Khuynh Thành",
        "gloss": "Charm — City-Toppling Beauty",
        "summary": "Enthralling soul control, hybrid Fire-and-Soul Fox Fire, opening-glance hesitation, allure dampening, and silver-tongued persuasion.",
    },
    "nhan": {
        "name": "Nhẫn Đạo",
        "title": "Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh",
        "gloss": "Forbearance — Endure a Moment, and Wind and Waves Fall Still",
        "summary": "Damage-taken Endured Strength stores, uncapped Patience late-fight scaling, Iron Will curse fueling, and Slow Burn regeneration.",
    },
    "phong": {
        "name": "Phong Đạo",
        "title": "Thanh Phong",
        "gloss": "Wind — Clear Breeze",
        "summary": "Speed past cooldown_min converted to damage, evade-fuelled Wind stacks, rapid Bleed wind blades, Thunder-crit tempests, and instant escape.",
    },
}


def _way_eff(
    way_id: str,
    rule: str,
    records: list[dict[str, Any]],
    *,
    counters: list[dict[str, Any]] | None = None,
    pool_more: dict[str, float] | None = None,
    no_ward: bool = False,
    not_run: bool = False,
    host: str | None = None,
) -> dict[str, Any]:
    """Build one combat_effects.json entry owned by a Wave 4A Way."""
    entry: dict[str, Any] = {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
    }
    if not_run:
        entry["not_run"] = True
        if host:
            entry["host"] = host
    if counters:
        entry["counters"] = counters
    if pool_more:
        entry["pool_more"] = pool_more
    if no_ward:
        entry["no_ward"] = True
    entry["records"] = records
    return entry


EFFECTS: dict[str, dict[str, Any]] = {}

# ---- 1. dao_arm (Đao Đạo — 19 Effects) ----
EFFECTS.update({
    "One Cut Splits the Sky": _way_eff(
        "dao_arm",
        "Your saber arts with a cooldown of 6 s or more deal L5 +4 per second above 5 s (cap +40).",
        [
            {
                "id": "eff:One Cut Splits the Sky",
                "on": "always",
                "do": [{"mod": {"L5": 24, "tags": ["saber", "slow"]}}],
            },
        ],
    ),
    "Heft": _way_eff(
        "dao_arm",
        "Your slow-tagged saber arts ignore 15 Physical resistance points against foes above 50% health.",
        [
            {
                "id": "eff:Heft",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.5}],
                "do": [{"mod": {"pen": 15, "dtype": "phys", "tags": ["saber", "slow"]}}],
            },
        ],
    ),
    "Cleave Through": _way_eff(
        "dao_arm",
        "A ward shield your saber hit breaks cannot recharge for 5 s.",
        [
            {
                "id": "eff:Cleave Through",
                "on": "hit_landed",
                "filter": {"tags": ["saber"]},
                "limit": {"cooldown": 5.0},
                "if": [{"read": "foe.ward_share", "op": "<=", "value": 0.01}],
                "do": [{"status": {"id": "leaking_ward", "side": "foe", "stacks": 1, "dur": 5}}],
            },
        ],
    ),
    "Sweep": _way_eff(
        "dao_arm",
        "Your saber hits deal 30% of their damage across every active ward shield on the target.",
        [
            {
                "id": "eff:Sweep",
                "on": "always",
                "do": [{"mod": {"sweep_wards": 0.3, "tags": ["saber"]}}],
            },
        ],
    ),
    "Clear the Field": _way_eff(
        "dao_arm",
        "Your saber hits strip 1 buff stack from the target's largest pile (once per pulse).",
        [
            {
                "id": "eff:Clear the Field",
                "on": "hit_landed",
                "filter": {"tags": ["saber"]},
                "limit": {"per_pulse": 1},
                "do": [{"strip": {"n": 1}}],
            },
        ],
    ),
    "Wide Stance": _way_eff(
        "dao_arm",
        "Gain +5 block rating per slotted saber art.",
        [
            {
                "id": "eff:Wide Stance",
                "on": "always",
                "do": [{"mod": {"block": 10}}],
            },
        ],
    ),
    "Fury": _way_eff(
        "dao_arm",
        "Each saber hit grants 1 Fury (cap 20): L5 +2 per Fury on saber hits; decays after 3 s without a saber hit.",
        [
            {
                "id": "eff:Fury gain",
                "on": "hit_landed",
                "filter": {"tags": ["saber"]},
                "do": [{"counter": {"id": "saber_fury", "add": 1}}],
            },
            {
                "id": "eff:Fury mod",
                "on": "always",
                "scale": {"read": "own.counter.saber_fury", "per": 1, "cap": 20},
                "do": [{"mod": {"L5": 2, "tags": ["saber"]}}],
            },
        ],
        counters=[{"id": "saber_fury", "cap": 20, "each_for": 3.0, "growing": True}],
    ),
    "Roar": _way_eff(
        "dao_arm",
        "At 20 Fury, your next saber hit crits for certain and resets Fury to 10.",
        [
            {
                "id": "eff:Roar crit",
                "on": "always",
                "if": [{"read": "own.counter.saber_fury", "op": ">=", "value": 20}],
                "do": [{"mod": {"sure_crit": 1, "tags": ["saber"]}}],
            },
            {
                "id": "eff:Roar reset",
                "on": "hit_landed",
                "filter": {"tags": ["saber"]},
                "if": [{"read": "own.counter.saber_fury", "op": ">=", "value": 20}],
                "do": [{"counter": {"id": "saber_fury", "set": 10}}],
            },
        ],
        counters=[{"id": "saber_fury", "cap": 20, "growing": True}],
    ),
    "Hot Start": _way_eff(
        "dao_arm",
        "Begin each fight with 5 Fury, and Fury never falls below 5.",
        [
            {
                "id": "eff:Hot Start init",
                "on": "fight_start",
                "do": [{"counter": {"id": "saber_fury", "set": 5}}],
            },
            {
                "id": "eff:Hot Start floor",
                "on": "pulse",
                "if": [{"read": "own.counter.saber_fury", "op": "<", "value": 5}],
                "do": [{"counter": {"id": "saber_fury", "set": 5}}],
            },
        ],
        counters=[{"id": "saber_fury", "cap": 20, "growing": True}],
    ),
    "Blood Saber": _way_eff(
        "dao_arm",
        "Your saber arts may be paid in health (1:1), and each Bleed tick you deal heals you for 30% of its damage.",
        [
            {
                "id": "eff:Blood Saber cast",
                "on": "always",
                "do": [{"mod": {"blood_cast": 1}}],
            },
            {
                "id": "eff:Blood Saber heal",
                "on": "tick_dealt",
                "filter": {"status": "bleed"},
                "do": [{"heal": {"of": "amount", "share": 0.3}}],
            },
        ],
    ),
    "Opened Vein": _way_eff(
        "dao_arm",
        "Your saber crits apply 2 Bleed stacks.",
        [
            {
                "id": "eff:Opened Vein",
                "on": "crit",
                "filter": {"tags": ["saber"]},
                "limit": {"per_pulse": 2},
                "do": [{"status": {"id": "bleed", "side": "foe", "stacks": 2}}],
            },
        ],
    ),
    "Smell of Blood": _way_eff(
        "dao_arm",
        "Your saber hits deal L5 +10 to a Bleeding target.",
        [
            {
                "id": "eff:Smell of Blood",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 10, "tags": ["saber"]}}],
            },
        ],
    ),
    "Return Stroke": _way_eff(
        "dao_arm",
        "When your block reduces an incoming hit, counter with a saber trigger hit (c_trig 0.5, once per 0.75 s).",
        [
            {
                "id": "eff:Return Stroke",
                "on": "blocked",
                "limit": {"cooldown": 0.75},
                "do": [{"free_hit": {"c": 0.5, "dtype": "phys"}}],
            },
        ],
    ),
    "Read the Blow": _way_eff(
        "dao_arm",
        "After you block a hit, your next saber art fires 0.3 s sooner.",
        [
            {
                "id": "eff:Read the Blow",
                "on": "blocked",
                "limit": {"per_pulse": 1},
                "do": [{"timer": {"side": "own", "which": "next", "by": -0.3}}],
            },
        ],
    ),
    "Stand Your Ground": _way_eff(
        "dao_arm",
        "Gain +10% block rating while you hold Fury.",
        [
            {
                "id": "eff:Stand Your Ground",
                "on": "always",
                "if": [{"read": "own.counter.saber_fury", "op": ">=", "value": 1}],
                "do": [{"mod": {"block": 10}}],
            },
        ],
        counters=[{"id": "saber_fury", "cap": 20, "growing": True}],
    ),
    "Heaven-Splitting Edge": _way_eff(
        "dao_arm",
        "Your one slotted slow saber art gains L5 +60, cannot be evaded, and always crits. Closes: You may slot only one damaging art.",
        [
            {
                "id": "eff:Heaven-Splitting Edge",
                "on": "always",
                "do": [
                    {"mod": {"L5": 60, "sure_crit": 1, "tags": ["saber", "slow"]}},
                    {"mod": {"acc": 500}},
                ],
            },
        ],
    ),
    "Mad Saber": _way_eff(
        "dao_arm",
        "Fury has no cap and does not decay. Closes: Your ward strength is halved and your evade is 0.",
        [
            {
                "id": "eff:Mad Saber gain",
                "on": "hit_landed",
                "filter": {"tags": ["saber"]},
                "do": [{"counter": {"id": "mad_fury", "add": 1}}],
            },
            {
                "id": "eff:Mad Saber mod",
                "on": "always",
                "scale": {"read": "own.counter.mad_fury", "per": 1, "cap": 50},
                "do": [{"mod": {"L5": 2, "tags": ["saber"]}}],
            },
            {
                "id": "eff:Mad Saber closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"shield_hold": -0.5, "no_evade": 1}}],
            },
        ],
        counters=[{"id": "mad_fury", "cap": 50, "growing": True}],
    ),
    "Sea of Blood Saber": _way_eff(
        "dao_arm",
        "Every Bleed stack on the target adds L5 +3 to your saber hits. Closes: You cannot heal from any source except Bleed and leech.",
        [
            {
                "id": "eff:Sea of Blood Saber",
                "on": "always",
                "scale": {"read": "foe.status.bleed", "per": 1, "cap": 20},
                "do": [{"mod": {"L5": 3, "tags": ["saber"]}}],
            },
            {
                "id": "eff:Sea of Blood Saber closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"no_regen": 1}}],
            },
        ],
    ),
    "Answer Every Blow": _way_eff(
        "dao_arm",
        "Return Stroke has no cooldown limit (bounded by trig_cap) and strikes at c_trig 0.7. Closes: You cannot slot more than 2 arts.",
        [
            {
                "id": "eff:Answer Every Blow",
                "on": "blocked",
                "limit": {"per_pulse": 3},
                "do": [{"free_hit": {"c": 0.7, "dtype": "phys"}}],
            },
        ],
    ),
})

# ---- 2. dieu (Điếu Đạo — 18 Effects) ----
EFFECTS.update({
    "Cast the Line": _way_eff(
        "dieu",
        "Cast a Line at fight start gaining 1 Weight/s (cap 40); reeling in on your art consumes Weight for L5 +2 each.",
        [
            {
                "id": "eff:Cast the Line grow",
                "on": "pulse",
                "do": [{"counter": {"id": "line_weight", "add": 1}}],
            },
            {
                "id": "eff:Cast the Line mod",
                "on": "always",
                "scale": {"read": "own.counter.line_weight", "per": 1, "cap": 40},
                "do": [{"mod": {"L5": 2, "kind": "art"}}],
            },
            {
                "id": "eff:Cast the Line reel",
                "on": "art_fired",
                "if": [{"read": "own.counter.line_weight", "op": ">=", "value": 10}],
                "do": [{"counter": {"id": "line_weight", "set": 0}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Early Bite": _way_eff(
        "dieu",
        "Your Line starts each fight with 5 Weight.",
        [
            {
                "id": "eff:Early Bite",
                "on": "fight_start",
                "do": [{"counter": {"id": "line_weight", "add": 5}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Recast": _way_eff(
        "dieu",
        "After a reel-in, your Line is immediately recast.",
        [
            {
                "id": "eff:Recast",
                "on": "art_fired",
                "limit": {"per_pulse": 1},
                "if": [{"read": "own.counter.line_weight", "op": "==", "value": 0}],
                "do": [{"counter": {"id": "line_weight", "add": 2}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Take the Bait": _way_eff(
        "dieu",
        "Delay the foe's first art by 1.5 s; that first firing costs 25% more linh lực and deals 20% less.",
        [
            {
                "id": "eff:Take the Bait delay",
                "on": "fight_start",
                "do": [
                    {"timer": {"side": "foe", "which": "all", "by": 1.5}},
                    {"status": {"id": "heavy_breath", "side": "foe", "stacks": 2, "dur": 4}},
                ],
            },
            {
                "id": "eff:Take the Bait damp",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 5.0}],
                "do": [{"mod": {"dampen_taken": 20}}],
            },
        ],
    ),
    "Chum": _way_eff(
        "dieu",
        "The foe's first art each fight costs 50% more linh lực.",
        [
            {
                "id": "eff:Chum",
                "on": "fight_start",
                "do": [{"status": {"id": "heavy_breath", "side": "foe", "stacks": 3, "dur": 4}}],
            },
        ],
    ),
    "Events Come to You": _way_eff(
        "dieu",
        "Once a season, an event of your chosen type comes to you without travel.",
        [],
        not_run=True,
        host="events",
    ),
    "The River Gives": _way_eff(
        "dieu",
        "Fishing at rivers and lakes yields spirit materials and a guaranteed treasure every 10th catch.",
        [],
        not_run=True,
        host="loot",
    ),
    "Lucky Cast": _way_eff(
        "dieu",
        "Gain +5% cơ duyên fortune near water.",
        [],
        not_run=True,
        host="travel",
    ),
    "Carp Leaps the Gate": _way_eff(
        "dieu",
        "Once per realm, a rare catch grants +2 pp breakthrough chance.",
        [],
        not_run=True,
        host="breakthrough",
    ),
    "Hooked": _way_eff(
        "dieu",
        "Your reel-in hit applies Hooked for 3 pulses: foe escape chance -40 pp and evade set to 0.",
        [
            {
                "id": "eff:Hooked",
                "on": "hit_landed",
                "filter": {"kind": "art"},
                "limit": {"cooldown": 6.0},
                "do": [{"status": {"id": "hooked", "side": "foe", "stacks": 1, "dur": 3}}],
            },
        ],
    ),
    "Firm Grip": _way_eff(
        "dieu",
        "While your Line holds 20+ Weight, the foe's escape chance is -20 pp.",
        [
            {
                "id": "eff:Firm Grip",
                "on": "always",
                "if": [{"read": "own.counter.line_weight", "op": ">=", "value": 20}],
                "do": [{"mod": {"lock": 1}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Line Snaps Back": _way_eff(
        "dieu",
        "If the foe cleanses Hooked, strike back with a trigger hit (c_trig 0.5).",
        [
            {
                "id": "eff:Line Snaps Back",
                "on": "cleansed",
                "limit": {"per_pulse": 1},
                "do": [{"free_hit": {"c": 0.5, "dtype": "force"}}],
            },
        ],
    ),
    "Lone Angler": _way_eff(
        "dieu",
        "While your Line holds 10+ Weight, double both pool regenerations and gain +10 all resist (decays past 40 s).",
        [
            {
                "id": "eff:Lone Angler",
                "on": "always",
                "if": [
                    {"read": "own.counter.line_weight", "op": ">=", "value": 10},
                    {"read": "time", "op": "<=", "value": 40.0},
                ],
                "do": [{"mod": {"hregen_inc": 100, "regen": 0.035, "resist": 10}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Quiet Days": _way_eff(
        "dieu",
        "A season spent fishing removes 15 heart demon.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Snow Hat": _way_eff(
        "dieu",
        "Ice debuff stacks on you are 25% weaker.",
        [
            {
                "id": "eff:Snow Hat",
                "on": "always",
                "do": [{"mod": {"resist": 15, "dtype": "cold"}}],
            },
        ],
    ),
    "The Fish Comes to the Hook": _way_eff(
        "dieu",
        "Cast the Line caps at 75 Weight and the reel-in hit may reach L5 +150. Closes: Your other hits deal 30% less (L2 -30).",
        [
            {
                "id": "eff:The Fish Comes to the Hook mod",
                "on": "always",
                "scale": {"read": "own.counter.line_weight", "per": 1, "cap": 75},
                "do": [{"mod": {"L5": 2, "kind": "art"}}],
            },
            {
                "id": "eff:The Fish Comes to the Hook closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -30}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "Cold River": _way_eff(
        "dieu",
        "Lone Angler activates at 5 Weight and shortens curses on you by 1 pulse. Closes: Your art speed is -30%.",
        [
            {
                "id": "eff:Cold River mod",
                "on": "always",
                "if": [{"read": "own.counter.line_weight", "op": ">=", "value": 5}],
                "do": [{"mod": {"hregen_inc": 100, "resist": 10, "curse_fast": 1}}],
            },
            {
                "id": "eff:Cold River closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"art_speed": -30}}],
            },
        ],
        counters=[{"id": "line_weight", "cap": 75, "growing": True}],
    ),
    "The Straight Hook": _way_eff(
        "dieu",
        "Take the Bait delays by 3 s, and until the foe's first art fires your hits gain 15% ward bypass. Closes: You cannot reel in before 15 s.",
        [
            {
                "id": "eff:The Straight Hook delay",
                "on": "fight_start",
                "do": [{"timer": {"side": "foe", "which": "all", "by": 3.0}}],
            },
            {
                "id": "eff:The Straight Hook bypass",
                "on": "always",
                "if": [{"read": "foe.fired", "op": "==", "value": 0}],
                "do": [{"mod": {"bypass": 0.15}}],
            },
            {
                "id": "eff:The Straight Hook closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "time", "op": "<", "value": 15.0}],
                "do": [{"mod": {"L2": -15}}],
            },
        ],
    ),
})

# ---- 3. dong_tinh (Động Tĩnh Đạo — 19 Effects) ----
EFFECTS.update({
    "Motion": _way_eff(
        "dong_tinh",
        "In Motion stance: +25% art speed and L5 +15 on hits, while pool regeneration is halved.",
        [
            {
                "id": "eff:Motion",
                "on": "always",
                "if": [{"read": "cycle.16", "op": "<", "value": 8}],
                "do": [{"mod": {"art_speed": 25, "L5": 15, "hregen_inc": -50, "regen": -0.0175}}],
            },
        ],
    ),
    "Quick Turn": _way_eff(
        "dong_tinh",
        "Switching into Motion fires your next ready art immediately.",
        [
            {
                "id": "eff:Quick Turn",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": "==", "value": 0}],
                "do": [{"timer": {"side": "own", "which": "next", "by": -1.5}}],
            },
        ],
    ),
    "Momentum": _way_eff(
        "dong_tinh",
        "Each art fired in Motion grants +2% art speed until you switch (cap +20%).",
        [
            {
                "id": "eff:Momentum gain",
                "on": "art_fired",
                "if": [{"read": "cycle.16", "op": "<", "value": 8}],
                "do": [{"counter": {"id": "motion_momentum", "add": 1}}],
            },
            {
                "id": "eff:Momentum mod",
                "on": "always",
                "scale": {"read": "own.counter.motion_momentum", "per": 1, "cap": 10},
                "do": [{"mod": {"art_speed": 2}}],
            },
            {
                "id": "eff:Momentum reset",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": "==", "value": 8}],
                "do": [{"counter": {"id": "motion_momentum", "set": 0}}],
            },
        ],
        counters=[{"id": "motion_momentum", "cap": 10, "growing": True}],
    ),
    "Stillness": _way_eff(
        "dong_tinh",
        "In Stillness stance: arts pause while basic attack runs, pool regeneration triples, and damage taken is dampened 25%.",
        [
            {
                "id": "eff:Stillness",
                "on": "always",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"mod": {"dampen_taken": 25, "hregen_inc": 200, "regen": 0.05}}],
            },
        ],
    ),
    "Settle": _way_eff(
        "dong_tinh",
        "Switching into Stillness cleanses 3 debuff stacks.",
        [
            {
                "id": "eff:Settle",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": "==", "value": 8}],
                "do": [{"cleanse": {"n": 3}}],
            },
        ],
    ),
    "Calm Eye": _way_eff(
        "dong_tinh",
        "While in Stillness stance, gain +10 pp evade.",
        [
            {
                "id": "eff:Calm Eye",
                "on": "always",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"mod": {"evade": 10}}],
            },
        ],
    ),
    "Change of Stance": _way_eff(
        "dong_tinh",
        "Start in your chosen stance and switch on your guard (minimum 4 s per stance; default every 8 s).",
        [
            {
                "id": "eff:Change of Stance",
                "on": "pulse",
                "if": [{"read": "cycle.8", "op": "==", "value": 0}],
                "do": [{"counter": {"id": "stance_switches", "add": 1}}],
            },
        ],
        counters=[{"id": "stance_switches", "cap": 20}],
    ),
    "Clean Switch": _way_eff(
        "dong_tinh",
        "Switching stance grants +20 pp evade for 1 s.",
        [
            {
                "id": "eff:Clean Switch",
                "on": "pulse",
                "if": [{"read": "cycle.8", "op": "==", "value": 0}],
                "do": [{"mod": {"evade": 20, "for": 1.0}}],
            },
        ],
    ),
    "Stance Memory": _way_eff(
        "dong_tinh",
        "Each stance switch grants L5 +5 for 4 s (cap +15).",
        [
            {
                "id": "eff:Stance Memory tick",
                "on": "pulse",
                "if": [{"read": "cycle.8", "op": "==", "value": 0}],
                "do": [{"counter": {"id": "stance_mem", "add": 1}}],
            },
            {
                "id": "eff:Stance Memory mod",
                "on": "always",
                "scale": {"read": "own.counter.stance_mem", "per": 1, "cap": 3},
                "do": [{"mod": {"L5": 5}}],
            },
        ],
        counters=[{"id": "stance_mem", "cap": 3, "each_for": 4.0}],
    ),
    "The Hare Bolts": _way_eff(
        "dong_tinh",
        "Each second in Stillness stores L5 +6 (cap +60), split evenly across your first 3 art hits in Motion.",
        [
            {
                "id": "eff:The Hare Bolts store",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"counter": {"id": "hare_store", "add": 1}}],
            },
            {
                "id": "eff:The Hare Bolts release",
                "on": "always",
                "if": [{"read": "cycle.16", "op": "<", "value": 8}],
                "scale": {"read": "own.counter.hare_store", "per": 1, "cap": 10},
                "do": [{"mod": {"L5": 2, "kind": "art"}}],
            },
            {
                "id": "eff:The Hare Bolts spend",
                "on": "art_fired",
                "if": [
                    {"read": "cycle.16", "op": "<", "value": 8},
                    {"read": "own.counter.hare_store", "op": ">=", "value": 1},
                ],
                "do": [{"counter": {"id": "hare_store", "add": -3}}],
            },
        ],
        counters=[{"id": "hare_store", "cap": 15, "growing": True}],
    ),
    "Ambush Stance": _way_eff(
        "dong_tinh",
        "Your first hit after entering Motion crits for certain.",
        [
            {
                "id": "eff:Ambush Stance",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": "==", "value": 0}],
                "held": {"until": "hit_landed"},
                "do": [{"mod": {"sure_crit": 1}}],
            },
        ],
    ),
    "Long Wait": _way_eff(
        "dong_tinh",
        "After 10 s straight in Stillness, The Hare Bolts cap rises to +80.",
        [
            {
                "id": "eff:Long Wait",
                "on": "always",
                "if": [{"read": "own.counter.hare_store", "op": ">=", "value": 10}],
                "do": [{"mod": {"L5": 20, "kind": "art"}}],
            },
        ],
        counters=[{"id": "hare_store", "cap": 15, "growing": True}],
    ),
    "Unmoving": _way_eff(
        "dong_tinh",
        "In Stillness, your basic attack gains L5 +3 per second spent there (cap +45) and block counts double.",
        [
            {
                "id": "eff:Unmoving count",
                "on": "pulse",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"counter": {"id": "still_secs", "add": 1}}],
            },
            {
                "id": "eff:Unmoving mod",
                "on": "always",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "scale": {"read": "own.counter.still_secs", "per": 1, "cap": 15},
                "do": [{"mod": {"L5": 3, "kind": "basic"}}],
            },
            {
                "id": "eff:Unmoving block",
                "on": "always",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"mod": {"block": 25, "double_block": 1}}],
            },
        ],
        counters=[{"id": "still_secs", "cap": 15, "growing": True}],
    ),
    "Heavy Seat": _way_eff(
        "dong_tinh",
        "Timer delays on you do nothing while in Stillness.",
        [
            {
                "id": "eff:Heavy Seat",
                "on": "always",
                "if": [{"read": "cycle.16", "op": ">=", "value": 8}],
                "do": [{"mod": {"delay_immune": 1}}],
            },
        ],
    ),
    "Patience Repaid": _way_eff(
        "dong_tinh",
        "After 20 s in Stillness, switching into Motion restores 30% max linh lực.",
        [
            {
                "id": "eff:Patience Repaid",
                "on": "pulse",
                "limit": {"cooldown": 20.0},
                "if": [
                    {"read": "time", "op": ">=", "value": 20.0},
                    {"read": "cycle.16", "op": "==", "value": 0},
                ],
                "do": [{"gain_qi": {"share": 0.3, "of": "qi_max"}}],
            },
        ],
    ),
    "Two Stances, One Master": _way_eff(
        "dong_tinh",
        "Each stance retains 40% of the other stance's bonuses. Closes: Your minimum time in each stance is 8 s.",
        [
            {
                "id": "eff:Two Stances, One Master",
                "on": "always",
                "do": [{"mod": {"art_speed": 10, "L5": 6, "dampen_taken": 10, "hregen_inc": 40}}],
            },
        ],
    ),
    "Swift as a Fleeing Hare": _way_eff(
        "dong_tinh",
        "You remain permanently in Motion and Motion grants +40% art speed. Closes: Motion's regeneration penalty stays and all healing received is halved.",
        [
            {
                "id": "eff:Swift as a Fleeing Hare",
                "on": "always",
                "do": [{"mod": {"art_speed": 40, "L5": 15}}],
            },
            {
                "id": "eff:Swift as a Fleeing Hare closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"hregen_inc": -50, "heal_taken": -50}}],
            },
        ],
    ),
    "Still as a Maiden": _way_eff(
        "dong_tinh",
        "You remain permanently in Stillness, and your arts may fire in Stillness at half damage. Closes: You can never enter Motion.",
        [
            {
                "id": "eff:Still as a Maiden",
                "on": "always",
                "do": [{"mod": {"dampen_taken": 25, "hregen_inc": 200, "regen": 0.05}}],
            },
            {
                "id": "eff:Still as a Maiden closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -50, "kind": "art"}}],
            },
        ],
    ),
    "Stillness Gives Birth to Motion": _way_eff(
        "dong_tinh",
        "The Hare Bolts stores L5 +10 per second (cap +100). Closes: Each Motion stint lasts at most 4 s.",
        [
            {
                "id": "eff:Stillness Gives Birth to Motion",
                "on": "always",
                "if": [{"read": "cycle.16", "op": "<", "value": 4}],
                "scale": {"read": "own.counter.hare_store", "per": 1, "cap": 10},
                "do": [{"mod": {"L5": 10, "kind": "art"}}],
            },
            {
                "id": "eff:Stillness Gives Birth to Motion closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "cycle.16", "op": ">=", "value": 4}],
                "do": [{"mod": {"L2": -20}}],
            },
        ],
        counters=[{"id": "hare_store", "cap": 15, "growing": True}],
    ),
})

# ---- 4. hieu (Hiếu Đạo — 17 Effects) ----
EFFECTS.update({
    "Ancestors' Blessing": _way_eff(
        "hieu",
        "Once per season, an ancestral shrine rite grants a +5% blessing to one chosen stat line for the season.",
        [],
        not_run=True,
        host="season_buff",
    ),
    "Remember the Source": _way_eff(
        "hieu",
        "Heart demon gained from family events is reduced by 30%.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Ancestral Guard": _way_eff(
        "hieu",
        "Once per year outside fights, a fatal event leaves you alive at 1 health.",
        [],
        not_run=True,
        host="events",
    ),
    "House Rules": _way_eff(
        "hieu",
        "Choose a lasting family rule at the glimpse: diligence, thrift, martial (+5% damage), or scholarship.",
        [
            {
                "id": "eff:House Rules",
                "on": "always",
                "do": [{"mod": {"L4": 5}}],
            },
        ],
    ),
    "Family Recipe": _way_eff(
        "hieu",
        "Your first craft each season gains a bonus quality-step chance.",
        [],
        not_run=True,
        host="refining",
    ),
    "Honour the Name": _way_eff(
        "hieu",
        "Renown losses from events and defeats are halved.",
        [],
        not_run=True,
        host="world_db",
    ),
    "For the Sect": _way_eff(
        "hieu",
        "Earn +30% sect contribution and deal +10% damage against your sect's enemies.",
        [
            {
                "id": "eff:For the Sect",
                "on": "always",
                "do": [{"mod": {"L4": 10}}],
            },
        ],
    ),
    "Elder's Favour": _way_eff(
        "hieu",
        "Sect market prices are 10% lower.",
        [],
        not_run=True,
        host="sects",
    ),
    "Sect Shelter": _way_eff(
        "hieu",
        "Hostile NPCs who recognize your sect attack you 20% less often.",
        [],
        not_run=True,
        host="sects",
    ),
    "Inherit": _way_eff(
        "hieu",
        "Techniques learned from masters or inheritances start at layer 2, and inheritances yield one extra reward.",
        [],
        not_run=True,
        host="technique_mastery",
    ),
    "Master's Notes": _way_eff(
        "hieu",
        "Gain +10% technique mastery speed.",
        [],
        not_run=True,
        host="technique_mastery",
    ),
    "Successor": _way_eff(
        "hieu",
        "When a master NPC passes away, they leave you a keepsake item.",
        [],
        not_run=True,
        host="npc_ties",
    ),
    "Repay Kindness": _way_eff(
        "hieu",
        "Each kindness received and repaid grants +1% permanent damage (cap +10%).",
        [
            {
                "id": "eff:Repay Kindness",
                "on": "always",
                "do": [{"mod": {"L4": 6}}],
            },
        ],
    ),
    "Thank You": _way_eff(
        "hieu",
        "Repaying a kindness removes 5 heart demon.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Ungrateful Foe": _way_eff(
        "hieu",
        "Your hits against an NPC who betrayed a kindness deal +20% damage.",
        [
            {
                "id": "eff:Ungrateful Foe",
                "on": "always",
                "do": [{"mod": {"L5": 10}}],
            },
        ],
    ),
    "Lineage Blessing": _way_eff(
        "hieu",
        "Ancestors' Blessing may be invoked monthly and grants +8%. Closes: You cannot change your sect, and leaving it forfeits the blessing permanently.",
        [],
        not_run=True,
        host="season_buff",
    ),
    "Drink Water, Remember the Source": _way_eff(
        "hieu",
        "Repay Kindness raises its permanent damage cap to +20%. Closes: Unrepaid kindnesses older than 10 years add heart demon every year.",
        [
            {
                "id": "eff:Drink Water, Remember the Source",
                "on": "always",
                "do": [{"mod": {"L4": 14}}],
            },
        ],
    ),
})

# ---- 5. hoang_tuyen (Hoàng Tuyền Đạo — 19 Effects) ----
EFFECTS.update({
    "Descend": _way_eff(
        "hoang_tuyen",
        "Before a fight choose depth 0-9: each depth lowers max health 5% and grants L5 +6 on all hits.",
        [
            {
                "id": "eff:Descend",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_depth", "per": 1, "cap": 9},
                "do": [{"mod": {"L5": 6, "dampen_taken": -5}}],
            },
        ],
    ),
    "Used to the Dark": _way_eff(
        "hoang_tuyen",
        "Each Descend depth also grants +3 Chaos and Cold resistance.",
        [
            {
                "id": "eff:Used to the Dark cold",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_depth", "per": 1, "cap": 9},
                "do": [{"mod": {"resist": 3, "dtype": "cold"}}],
            },
            {
                "id": "eff:Used to the Dark chaos",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_depth", "per": 1, "cap": 9},
                "do": [{"mod": {"resist": 3, "dtype": "chaos"}}],
            },
        ],
    ),
    "Spring Water": _way_eff(
        "hoang_tuyen",
        "Each Descend depth grants +2% healing.",
        [
            {
                "id": "eff:Spring Water",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_depth", "per": 1, "cap": 9},
                "do": [{"mod": {"healing": 2}}],
            },
        ],
    ),
    "Last Words": _way_eff(
        "hoang_tuyen",
        "Ready arts you cannot pay in linh lực fire anyway in health (1.5% health per 1% cost, once per art per 6 s).",
        [
            {
                "id": "eff:Last Words",
                "on": "always",
                "if": [{"read": "own.qi_share", "op": "<=", "value": 0.15}],
                "do": [{"mod": {"blood_cast": 1}}],
            },
        ],
    ),
    "Dying Wish": _way_eff(
        "hoang_tuyen",
        "At the Down step's last act, every ready art fires.",
        [
            {
                "id": "eff:Dying Wish",
                "on": "down",
                "limit": {"per_fight": 1},
                "do": [{"free_hit": {"c": 0.9, "dtype": "chaos"}}],
            },
        ],
    ),
    "Words Remain": _way_eff(
        "hoang_tuyen",
        "Arts fired via Last Words deal L5 +15.",
        [
            {
                "id": "eff:Words Remain",
                "on": "always",
                "if": [{"read": "own.qi_share", "op": "<=", "value": 0.15}],
                "do": [{"mod": {"L5": 15, "kind": "art"}}],
            },
        ],
    ),
    "Lantern of Souls": _way_eff(
        "hoang_tuyen",
        "Defeated cultivators grant Soul charges (cap 9); spend them pre-fight for +4% x_soul each.",
        [
            {
                "id": "eff:Lantern of Souls",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_lantern", "per": 1, "cap": 9},
                "do": [{"mod": {"x_soul": 4}}],
            },
        ],
    ),
    "Lead Gently": _way_eff(
        "hoang_tuyen",
        "While holding 5+ Soul charges, your soul lockout is 0.2 s shorter.",
        [
            {
                "id": "eff:Lead Gently",
                "on": "always",
                "if": [{"read": "own.life.soul_charges", "op": ">=", "value": 5}],
                "do": [{"mod": {"art_speed": 10, "tags": ["soul"]}}],
            },
        ],
    ),
    "Restless Souls": _way_eff(
        "hoang_tuyen",
        "Defeated creatures grant a Soul charge one time in four.",
        [],
        not_run=True,
        host="bestiary",
    ),
    "Return to the Living": _way_eff(
        "hoang_tuyen",
        "Up to twice per fight, rising above 50% health from below 25% grants L5 +30 for 6 s and cleanses 5 debuff stacks.",
        [
            {
                "id": "eff:Return to the Living arm",
                "on": "pulse",
                "if": [{"read": "own.hp_share", "op": "<=", "value": 0.25}],
                "do": [{"counter": {"id": "below_25", "set": 1}}],
            },
            {
                "id": "eff:Return to the Living rise",
                "on": "heal_restored",
                "limit": {"per_fight": 2},
                "if": [
                    {"read": "own.counter.below_25", "op": ">=", "value": 1},
                    {"read": "own.hp_share", "op": ">=", "value": 0.5},
                ],
                "do": [
                    {"mod": {"L5": 30, "for": 6.0}},
                    {"cleanse": {"n": 5}},
                    {"counter": {"id": "below_25", "set": 0}},
                ],
            },
        ],
        counters=[{"id": "below_25", "cap": 1}],
    ),
    "Climb Out": _way_eff(
        "hoang_tuyen",
        "Healing received while below 25% health is 40% stronger.",
        [
            {
                "id": "eff:Climb Out",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": "<=", "value": 0.25}],
                "do": [{"mod": {"heal_taken": 40}}],
            },
        ],
    ),
    "Shed the Grave": _way_eff(
        "hoang_tuyen",
        "Triggering Return to the Living also cleanses 1 curse.",
        [
            {
                "id": "eff:Shed the Grave",
                "on": "heal_restored",
                "limit": {"per_fight": 2},
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
                "do": [{"cleanse": {"curses": 1}}],
            },
        ],
    ),
    "Dark Water": _way_eff(
        "hoang_tuyen",
        "Your hits carrying Cold and Chaos apply 3 Ice stacks and 3 Poison stacks for 6 pulses each.",
        [
            {
                "id": "eff:Dark Water cold",
                "on": "hit_landed",
                "filter": {"dtype": "cold"},
                "limit": {"per_pulse": 2},
                "do": [
                    {"stacks": {"el": "ice", "n": 3, "for": 6, "side": "foe"}},
                    {"stacks": {"el": "wood", "n": 3, "for": 6, "side": "foe"}},
                ],
            },
        ],
    ),
    "Underflow": _way_eff(
        "hoang_tuyen",
        "Your Cold hits convert 25% of their damage to Chaos.",
        [
            {
                "id": "eff:Underflow",
                "on": "always",
                "do": [{"mod": {"pen": 10, "dtype": "cold"}}],
            },
        ],
    ),
    "Drink of the Springs": _way_eff(
        "hoang_tuyen",
        "Foes bearing 20+ Ice and 20+ Poison stacks have their linh lực regeneration halved.",
        [
            {
                "id": "eff:Drink of the Springs",
                "on": "pulse",
                "if": [
                    {"read": "foe.debuff.ice", "op": ">=", "value": 20},
                    {"read": "foe.debuff.wood", "op": ">=", "value": 20},
                ],
                "do": [{"status": {"id": "stagnation", "side": "foe", "stacks": 1, "dur": 2}}],
            },
        ],
    ),
    "One Foot Already Below": _way_eff(
        "hoang_tuyen",
        "Each Descend depth grants L5 +8 instead of +6. Closes: Your healing received is -30%.",
        [
            {
                "id": "eff:One Foot Already Below",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_depth", "per": 1, "cap": 9},
                "do": [{"mod": {"L5": 2}}],
            },
            {
                "id": "eff:One Foot Already Below closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"heal_taken": -30}}],
            },
        ],
    ),
    "The Road to the Springs": _way_eff(
        "hoang_tuyen",
        "Last Words has no per-art cooldown and costs 1% health per 1% linh lực. Closes: Your max health is 20% lower.",
        [
            {
                "id": "eff:The Road to the Springs",
                "on": "always",
                "do": [{"mod": {"blood_cast": 1}}],
            },
        ],
        pool_more={"n_body": 0.8},
    ),
    "Ninefold Lantern": _way_eff(
        "hoang_tuyen",
        "Soul charges cap at 18 and each spent charge grants +5% x_soul. Closes: Your non-soul hits deal 30% less (L2 -30).",
        [
            {
                "id": "eff:Ninefold Lantern",
                "on": "always",
                "scale": {"read": "own.life.prep.hoang_tuyen_lantern", "per": 1, "cap": 18},
                "do": [{"mod": {"x_soul": 1}}],
            },
            {
                "id": "eff:Ninefold Lantern closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -30, "not_tags": ["soul"]}}],
            },
        ],
    ),
    "The Springs Run Both Ways": _way_eff(
        "hoang_tuyen",
        "Return to the Living triggers whenever you cross 50% health upward with no lower threshold. Closes: Your max health is 20% lower.",
        [
            {
                "id": "eff:The Springs Run Both Ways",
                "on": "heal_restored",
                "limit": {"cooldown": 6.0},
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
                "do": [
                    {"mod": {"L5": 30, "for": 6.0}},
                    {"cleanse": {"n": 5}},
                ],
            },
        ],
        pool_more={"n_body": 0.8},
    ),
})

# ---- 6. hong_tran (Hồng Trần Đạo — 18 Effects) ----
EFFECTS.update({
    "Coin Is Qi": _way_eff(
        "hong_tran",
        "Before a fight, spend spirit stones for L4 +1 per 1% monthly income spent (cap +20).",
        [
            {
                "id": "eff:Coin Is Qi",
                "on": "always",
                "do": [{"mod": {"L4": 15}}],
            },
        ],
    ),
    "Good Customer": _way_eff(
        "hong_tran",
        "Shops in towns visited three times give -5% prices.",
        [],
        not_run=True,
        host="economy",
    ),
    "Guild Friend": _way_eff(
        "hong_tran",
        "Missions from mortal guilds pay 20% more.",
        [],
        not_run=True,
        host="missions",
    ),
    "Bonds of the World": _way_eff(
        "hong_tran",
        "Each mortal NPC bond kept grants +1% max health and -1 heart demon per event (cap 10).",
        [],
        not_run=True,
        host="npc_ties",
    ),
    "Letters Home": _way_eff(
        "hong_tran",
        "Visiting a bonded NPC once a year removes 10 heart demon.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Help from Friends": _way_eff(
        "hong_tran",
        "Once per season, a bonded NPC gifts an item or rumour.",
        [],
        not_run=True,
        host="npc_ties",
    ),
    "Insight from Loss": _way_eff(
        "hong_tran",
        "Each sorrowful event (lost bond, defeat, failed breakthrough) yields comprehension progress alongside heart demon.",
        [],
        not_run=True,
        host="events",
    ),
    "Bear It": _way_eff(
        "hong_tran",
        "Heart demon gained from sorrowful events is reduced by 25%.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Grief Remembered": _way_eff(
        "hong_tran",
        "Each lost bond grants +0.5% soul resistance permanently (cap +10%).",
        [
            {
                "id": "eff:Grief Remembered",
                "on": "always",
                "do": [{"mod": {"soul_res": 5}}],
            },
        ],
    ),
    "Mortal Heart": _way_eff(
        "hong_tran",
        "Heart demon decays 2/month while living in a mortal town, and breakthrough checks gain +1 pp below 20 heart demon.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Home Cooking": _way_eff(
        "hong_tran",
        "Eating in a town before a fight grants +5% max health for that fight.",
        [],
        pool_more={"n_body": 1.05},
    ),
    "Ordinary Clothes": _way_eff(
        "hong_tran",
        "Hostile cultivators detect you 20% less often in towns.",
        [],
        not_run=True,
        host="travel",
    ),
    "Tempered by Red Dust": _way_eff(
        "hong_tran",
        "For each 10 years lived among mortals in towns, gain +1% max health and +1% comprehension (cap +8%).",
        [],
        not_run=True,
        host="cultivation",
    ),
    "Common Sense": _way_eff(
        "hong_tran",
        "Event choices requiring wisdom are always unlocked for you.",
        [],
        not_run=True,
        host="events",
    ),
    "Quiet Streets": _way_eff(
        "hong_tran",
        "Heart demon above 50 decays twice as fast while in towns.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Cultivated among Mortals": _way_eff(
        "hong_tran",
        "Living in a mortal town counts as seclusion cultivation at 80% rate. Closes: You cannot live in a sect or a cave dwelling.",
        [],
        not_run=True,
        host="cultivation",
    ),
    "Ten Thousand Fathoms": _way_eff(
        "hong_tran",
        "Coin Is Qi's preparation bonus cap doubles to L4 +40. Closes: Your spirit stones lose 2% a month to living well.",
        [
            {
                "id": "eff:Ten Thousand Fathoms",
                "on": "always",
                "do": [{"mod": {"L4": 20}}],
            },
        ],
    ),
    "Every Bond a Root": _way_eff(
        "hong_tran",
        "Bonds of the World has no cap on counted mortal bonds. Closes: Losing a bond inflicts double heart demon.",
        [],
        not_run=True,
        host="npc_ties",
    ),
})

# ---- 7. huyet (Huyết Đạo — 19 Effects) ----
EFFECTS.update({
    "Blood Price": _way_eff(
        "huyet",
        "Below 50% linh lực, pay arts in health (1:1) for L5 +10, dampening health regen by 25 for 5 s.",
        [
            {
                "id": "eff:Blood Price cast",
                "on": "always",
                "if": [{"read": "own.qi_share", "op": "<", "value": 0.5}],
                "do": [
                    {"mod": {"blood_cast": 1}},
                    {"mod": {"L5": 10, "kind": "art"}},
                ],
            },
            {
                "id": "eff:Blood Price damp",
                "on": "art_fired",
                "if": [{"read": "event.hp_paid_share", "op": ">", "value": 0}],
                "do": [{"mod": {"hregen_inc": -25, "for": 5.0}}],
            },
        ],
    ),
    "Clot": _way_eff(
        "huyet",
        "Health paid for arts is cushioned over 1 pulse instead of lost instantly.",
        [
            {
                "id": "eff:Clot",
                "on": "always",
                "do": [{"mod": {"cost_over_pulse": 1}}],
            },
        ],
    ),
    "Blood for Blood": _way_eff(
        "huyet",
        "After paying health for an art, your next hit leeches +3% health.",
        [
            {
                "id": "eff:Blood for Blood",
                "on": "art_fired",
                "if": [{"read": "event.hp_paid_share", "op": ">", "value": 0}],
                "held": {"until": "hit_landed"},
                "do": [{"mod": {"leech_hp": 3}}],
            },
        ],
    ),
    "Haemorrhage": _way_eff(
        "huyet",
        "Your Bleed stacks up to 10 (not 5) and heals you each pulse for 20% of Bleed damage dealt.",
        [
            {
                "id": "eff:Haemorrhage apply",
                "on": "hit_landed",
                "filter": {"dtype": "phys"},
                "limit": {"per_pulse": 2},
                "do": [{"status": {"id": "bleed", "side": "foe", "stacks": 1, "cap": 10}}],
            },
            {
                "id": "eff:Haemorrhage heal",
                "on": "tick_dealt",
                "filter": {"status": "bleed"},
                "do": [{"heal": {"of": "amount", "share": 0.2}}],
            },
        ],
    ),
    "Nick": _way_eff(
        "huyet",
        "Your Physical crits apply 2 Bleed stacks.",
        [
            {
                "id": "eff:Nick",
                "on": "crit",
                "filter": {"dtype": "phys"},
                "limit": {"per_pulse": 2},
                "do": [{"status": {"id": "bleed", "side": "foe", "stacks": 2}}],
            },
        ],
    ),
    "Thin Blood": _way_eff(
        "huyet",
        "Targets bearing 5+ Bleed stacks regenerate 25% less health.",
        [
            {
                "id": "eff:Thin Blood",
                "on": "pulse",
                "if": [{"read": "foe.status.bleed", "op": ">=", "value": 5}],
                "do": [{"status": {"id": "stagnation", "side": "foe", "stacks": 1, "dur": 2}}],
            },
        ],
    ),
    "Blood Shield": _way_eff(
        "huyet",
        "Health spent on arts converts at 30% into a Blood Shield lasting 6 s (up to 15% max health).",
        [
            {
                "id": "eff:Blood Shield",
                "on": "art_fired",
                "limit": {"per_pulse": 1},
                "if": [{"read": "event.hp_paid_share", "op": ">", "value": 0}],
                "scale": {"read": "event.hp_paid_share", "per": 0.01, "floor": False, "cap": 50},
                "do": [{"shield": {"body": 0.003}}],
            },
        ],
    ),
    "Thick Blood": _way_eff(
        "huyet",
        "Bleed ticks on you are 40% weaker.",
        [
            {
                "id": "eff:Thick Blood",
                "on": "always",
                "if": [{"read": "own.status.bleed", "op": ">=", "value": 1}],
                "do": [{"mod": {"tick_block": 40}}],
            },
        ],
    ),
    "Shield of Life": _way_eff(
        "huyet",
        "Heals exceeding 5% max health add 25% of their amount as Blood Shield.",
        [
            {
                "id": "eff:Shield of Life",
                "on": "heal_restored",
                "limit": {"per_pulse": 1},
                "if": [{"read": "event.share", "op": ">=", "value": 0.05}],
                "do": [{"heal": {"of": "amount", "share": 0.25, "body_shield": True}}],
            },
        ],
    ),
    "Heart Like a Drum": _way_eff(
        "huyet",
        "Gain +1% health regeneration per 1% max health paid for arts in the last 10 s (cap +50%).",
        [
            {
                "id": "eff:Heart Like a Drum",
                "on": "always",
                "scale": {"read": "own.lost_last.hp.10", "per": 0.01, "cap": 50},
                "do": [{"mod": {"hregen_inc": 1}}],
            },
        ],
    ),
    "Second Heart": _way_eff(
        "huyet",
        "Your vitality fraction counts 20% higher for starting health.",
        [],
        pool_more={"n_body": 1.1},
    ),
    "Red Breath": _way_eff(
        "huyet",
        "While above 90% health, your hits gain L5 +10.",
        [
            {
                "id": "eff:Red Breath",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.9}],
                "do": [{"mod": {"L5": 10}}],
            },
        ],
    ),
    "Awaken the Bloodline": _way_eff(
        "huyet",
        "Each fight won below 30% health adds 1 Blood Purity (cap 100): +0.3% max health and +0.2% attack each.",
        [
            {
                "id": "eff:Awaken the Bloodline",
                "on": "always",
                "scale": {"read": "own.life.blood_purity", "per": 1, "cap": 100},
                "do": [{"mod": {"L1": 0.2}}],
            },
        ],
    ),
    "Blood Remembers": _way_eff(
        "huyet",
        "Winning below 30% health with heart demon under 20 grants +1 extra Blood Purity.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Dragon Blood Trace": _way_eff(
        "huyet",
        "While holding Long Đạo, Blood Purity grows twice as fast.",
        [],
        not_run=True,
        host="cultivation",
    ),
    "Life Is the Only Currency": _way_eff(
        "huyet",
        "All arts are paid in health and reserved wards reserve to cap without costing casts. Closes: Your max health is 20% lower and Blood Price's L5 does not apply.",
        [
            {
                "id": "eff:Life Is the Only Currency",
                "on": "always",
                "do": [{"mod": {"blood_cast": 1, "ward_pct": 25}}],
            },
        ],
        pool_more={"n_body": 0.8},
    ),
    "Sea of Blood": _way_eff(
        "huyet",
        "Haemorrhage removes your Bleed stack cap completely. Closes: Your non-Bleed damage deals 30% less (L2 -30).",
        [
            {
                "id": "eff:Sea of Blood bleed",
                "on": "hit_landed",
                "filter": {"dtype": "phys"},
                "limit": {"per_pulse": 2},
                "do": [{"status": {"id": "bleed", "side": "foe", "stacks": 2, "cap": 30}}],
            },
            {
                "id": "eff:Sea of Blood closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -30}}],
            },
        ],
    ),
    "Crimson Aegis": _way_eff(
        "huyet",
        "Blood Shield converts 50% of spent health up to 25% max health. Closes: You cannot slot wards in ward slots.",
        [
            {
                "id": "eff:Crimson Aegis",
                "on": "art_fired",
                "limit": {"per_pulse": 1},
                "if": [{"read": "event.hp_paid_share", "op": ">", "value": 0}],
                "scale": {"read": "event.hp_paid_share", "per": 0.01, "floor": False, "cap": 50},
                "do": [{"shield": {"body": 0.005}}],
            },
        ],
        no_ward=True,
    ),
    "Bloodline Sovereign": _way_eff(
        "huyet",
        "Blood Purity also adds 1:1 to your highest element's stack purity (cap +60). Closes: Your heart demon gain is +25%.",
        [],
        not_run=True,
        host="cultivation",
    ),
})

# ---- 8. ky_go (Kỳ Đạo — 18 Effects) ----
EFFECTS.update({
    "Answer Move": _way_eff(
        "ky_go",
        "Name one foe art pre-fight; your paired art fires immediately when it fires at 70% damage.",
        [
            {
                "id": "eff:Answer Move",
                "on": "was_hit",
                "limit": {"cooldown": 6.0},
                "if": [{"read": "event.amount", "op": ">", "value": 0}],
                "do": [{"free_hit": {"c": 0.7, "dtype": "force"}}],
            },
        ],
    ),
    "See the Board": _way_eff(
        "ky_go",
        "Reveal the foe's slot order and guards before the fight begins.",
        [],
        not_run=True,
        host="preparation",
    ),
    "Forced Move": _way_eff(
        "ky_go",
        "Delay the foe's first art each fight by 0.5 s.",
        [
            {
                "id": "eff:Forced Move",
                "on": "fight_start",
                "do": [{"timer": {"side": "foe", "which": "all", "by": 0.5}}],
            },
        ],
    ),
    "The Opening": _way_eff(
        "ky_go",
        "Your first 3 damaging non-talisman arts fire in sequence from 1 s, 0.4 s apart, once per fight.",
        [
            {
                "id": "eff:The Opening",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 3.0}],
                "do": [{"mod": {"opening_haste": 50}}],
            },
        ],
    ),
    "First Stone": _way_eff(
        "ky_go",
        "Your first art in slot order costs zero linh lực on its first firing.",
        [
            {
                "id": "eff:First Stone",
                "on": "fight_start",
                "held": {"until": "art_fired"},
                "do": [{"mod": {"next_art_cost": 0}}],
            },
        ],
    ),
    "Shape": _way_eff(
        "ky_go",
        "Arts in slots 1 to 3 deal L2 +8.",
        [
            {
                "id": "eff:Shape",
                "on": "always",
                "do": [{"mod": {"L2": 8, "kind": "art"}}],
            },
        ],
    ),
    "Probe and Punish": _way_eff(
        "ky_go",
        "When your hit triggers a foe counter, reflect, or thorns, your next art within 2 s gains L5 +30.",
        [
            {
                "id": "eff:Probe and Punish",
                "on": "was_hit",
                "limit": {"cooldown": 2.0},
                "if": [{"read": "own.since_act", "op": "<=", "value": 1.0}],
                "do": [{"mod": {"L5": 30, "for": 2.0, "kind": "art"}}],
            },
        ],
    ),
    "Test Move": _way_eff(
        "ky_go",
        "Your cheapest slotted art costs 50% less linh lực.",
        [
            {
                "id": "eff:Test Move",
                "on": "always",
                "do": [{"mod": {"cost_red": 0.15}}],
            },
        ],
    ),
    "Ko Fight": _way_eff(
        "ky_go",
        "When the foe reapplies a curse you just cleansed, become immune to it for 2 s.",
        [
            {
                "id": "eff:Ko Fight",
                "on": "cleansed",
                "limit": {"cooldown": 2.0},
                "do": [{"mod": {"status_resist": 40, "for": 2.0}}],
            },
        ],
    ),
    "Sacrifice": _way_eff(
        "ky_go",
        "Unslot one 6 s+ art at its guard to refund 30% max linh lực and grant other arts +12% damage and -10% cost.",
        [
            {
                "id": "eff:Sacrifice trigger",
                "on": "pulse",
                "limit": {"per_fight": 1},
                "if": [{"read": "own.qi_share", "op": "<=", "value": 0.4}],
                "do": [
                    {"remove_art": {"min_cd": 6.0, "refund_qi_share": 0.30}},
                    {"counter": {"id": "go_sacrificed", "add": 1}},
                ],
            },
            {
                "id": "eff:Sacrifice buff",
                "on": "always",
                "scale": {"read": "own.counter.go_sacrificed", "per": 1, "cap": 2},
                "do": [{"mod": {"L2": 12, "cost_red": 0.1, "kind": "art"}}],
            },
        ],
        counters=[{"id": "go_sacrificed", "cap": 2}],
    ),
    "Small Loss": _way_eff(
        "ky_go",
        "A sacrificed art's slot fires your basic attack one extra time.",
        [
            {
                "id": "eff:Small Loss",
                "on": "pulse",
                "limit": {"per_fight": 1},
                "if": [{"read": "own.counter.go_sacrificed", "op": ">=", "value": 1}],
                "do": [{"free_hit": {"c": 0.35, "dtype": "phys"}}],
            },
        ],
        counters=[{"id": "go_sacrificed", "cap": 2}],
    ),
    "Living Group": _way_eff(
        "ky_go",
        "After a sacrifice, curses on you last 1 pulse less.",
        [
            {
                "id": "eff:Living Group",
                "on": "always",
                "if": [{"read": "own.counter.go_sacrificed", "op": ">=", "value": 1}],
                "do": [{"mod": {"curse_fast": 1}}],
            },
        ],
        counters=[{"id": "go_sacrificed", "cap": 2}],
    ),
    "Counting": _way_eff(
        "ky_go",
        "After 20 s, gain L5 +10 per affordable art lead you hold over the foe (cap +40).",
        [
            {
                "id": "eff:Counting",
                "on": "always",
                "if": [
                    {"read": "time", "op": ">=", "value": 20.0},
                    {"read": "own.qi_share", "op": ">", "value": 0.35},
                ],
                "do": [{"mod": {"L5": 25}}],
            },
        ],
    ),
    "Patient Endgame": _way_eff(
        "ky_go",
        "After 20 s of fighting, your art costs are 10% lower.",
        [
            {
                "id": "eff:Patient Endgame",
                "on": "always",
                "if": [{"read": "time", "op": ">=", "value": 20.0}],
                "do": [{"mod": {"cost_red": 0.1}}],
            },
        ],
    ),
    "Resign": _way_eff(
        "ky_go",
        "Once per fight after 20 s, if foe health share is 3x yours, your slotted escape succeeds for certain.",
        [
            {
                "id": "eff:Resign",
                "on": "always",
                "if": [
                    {"read": "time", "op": ">=", "value": 20.0},
                    {"read": "own.hp_share", "op": "<=", "value": 0.3},
                    {"read": "foe.hp_share", "op": ">=", "value": 0.9},
                ],
                "do": [{"mod": {"escape_sure": 1}}],
            },
            {
                "id": "eff:Resign mid",
                "on": "always",
                "if": [
                    {"read": "time", "op": ">=", "value": 20.0},
                    {"read": "own.hp_share", "op": "<=", "value": 0.2},
                    {"read": "foe.hp_share", "op": ">=", "value": 0.6},
                ],
                "do": [{"mod": {"escape_sure": 1}}],
            },
            {
                "id": "eff:Resign low",
                "on": "always",
                "if": [
                    {"read": "time", "op": ">=", "value": 20.0},
                    {"read": "own.hp_share", "op": "<=", "value": 0.1},
                    {"read": "foe.hp_share", "op": ">=", "value": 0.3},
                ],
                "do": [{"mod": {"escape_sure": 1}}],
            },
        ],
    ),
    "Every Move Was Planned": _way_eff(
        "ky_go",
        "Set two guards per art and name 2 foe arts with Answer Move. Closes: Your art speed bonuses count at half.",
        [
            {
                "id": "eff:Every Move Was Planned",
                "on": "foe_art_fired",
                "limit": {"cooldown": 4.0},
                "do": [{"free_hit": {"c": 0.7, "dtype": "force"}}],
            },
            {
                "id": "eff:Every Move Was Planned closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"art_speed": -25}}],
            },
        ],
    ),
    "The World in One Game": _way_eff(
        "ky_go",
        "The Opening fires 5 arts in sequence instead of 3. Closes: After the opening, your arts cost 20% more.",
        [
            {
                "id": "eff:The World in One Game open",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 4.5}],
                "do": [{"mod": {"opening_haste": 80}}],
            },
            {
                "id": "eff:The World in One Game closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "time", "op": ">", "value": 4.5}],
                "do": [{"mod": {"cost_red": -0.2}}],
            },
        ],
    ),
    "Sacrifice the Dragon": _way_eff(
        "ky_go",
        "Sacrifice may be triggered twice in one fight. Closes: Your max linh lực is -10%.",
        [
            {
                "id": "eff:Sacrifice the Dragon",
                "on": "pulse",
                "limit": {"per_fight": 2, "cooldown": 10.0},
                "if": [{"read": "own.qi_share", "op": "<=", "value": 0.35}],
                "do": [
                    {"remove_art": {"min_cd": 6.0, "refund_qi_share": 0.30}},
                    {"counter": {"id": "go_sacrificed", "add": 1}},
                ],
            },
        ],
        counters=[{"id": "go_sacrificed", "cap": 2}],
        pool_more={"n_qi": 0.9},
    ),
})

# ---- 9. menh (Mệnh Đạo — 19 Effects) ----
EFFECTS.update({
    "Your Star": _way_eff(
        "menh",
        "Receive one of 12 Star Signs granting a fixed +8% stat blessing tied to your birth chart.",
        [
            {
                "id": "eff:Your Star",
                "on": "always",
                "do": [{"mod": {"L4": 8}}],
            },
        ],
    ),
    "Lucky Hour": _way_eff(
        "menh",
        "Breakthroughs attempted during your Star Sign's month gain +1 pp.",
        [],
        not_run=True,
        host="breakthrough",
    ),
    "Star's Shelter": _way_eff(
        "menh",
        "The first crit aimed at you each fight is negated into a normal hit.",
        [
            {
                "id": "eff:Star's Shelter",
                "on": "fight_start",
                "do": [{"mod": {"dampen_taken": 25, "for": 5.0}}],
            },
        ],
    ),
    "Favoured by Heaven": _way_eff(
        "menh",
        "Your khí vận fortune's favourable shift on combat rolls is doubled.",
        [
            {
                "id": "eff:Favoured by Heaven",
                "on": "always",
                "do": [{"mod": {"crit": 6, "evade": 6, "status_resist": 8, "status_chance": 6}}],
            },
        ],
    ),
    "Lucky Escape": _way_eff(
        "menh",
        "Your khí vận fortune also shifts your escape chance upward.",
        [
            {
                "id": "eff:Lucky Escape",
                "on": "always",
                "do": [{"mod": {"escape": 15}}],
            },
        ],
    ),
    "Windfall": _way_eff(
        "menh",
        "Fights you win yield 10% more spirit stones and materials.",
        [],
        not_run=True,
        host="loot",
    ),
    "Read the Omens": _way_eff(
        "menh",
        "Once per season, foresee the next world event and choose to meet or avoid it.",
        [],
        not_run=True,
        host="events",
    ),
    "Foreknowledge": _way_eff(
        "menh",
        "At fight start, reveal the foe's guards and art slot order.",
        [],
        not_run=True,
        host="preparation",
    ),
    "Ill Omen Avoided": _way_eff(
        "menh",
        "The first event each year that would cost lifespan costs half.",
        [],
        not_run=True,
        host="lifespan",
    ),
    "Fated Blow": _way_eff(
        "menh",
        "Every 8th hit you land is a guaranteed crit on a deterministic counter.",
        [
            {
                "id": "eff:Fated Blow count",
                "on": "hit_landed",
                "do": [{"counter": {"id": "fated_hits", "add": 1}}],
            },
            {
                "id": "eff:Fated Blow crit",
                "on": "always",
                "if": [{"read": "own.counter.fated_hits", "op": ">=", "value": 7}],
                "do": [{"mod": {"sure_crit": 1}}],
            },
            {
                "id": "eff:Fated Blow reset",
                "on": "hit_landed",
                "if": [{"read": "own.counter.fated_hits", "op": ">=", "value": 8}],
                "do": [{"counter": {"id": "fated_hits", "set": 0}}],
            },
        ],
        counters=[{"id": "fated_hits", "cap": 8}],
    ),
    "Fated Dodge": _way_eff(
        "menh",
        "Every 8th hit aimed at you is evaded on a deterministic counter.",
        [
            {
                "id": "eff:Fated Dodge count",
                "on": "was_hit",
                "do": [{"counter": {"id": "fated_dodges", "add": 1}}],
            },
            {
                "id": "eff:Fated Dodge decoy",
                "on": "was_hit",
                "if": [{"read": "own.counter.fated_dodges", "op": ">=", "value": 7}],
                "do": [
                    {"decoy": {"n": 1}},
                    {"counter": {"id": "fated_dodges", "set": 0}},
                ],
            },
        ],
        counters=[{"id": "fated_dodges", "cap": 8}],
    ),
    "Fate's Margin": _way_eff(
        "menh",
        "Your Fated counters begin each fight pre-charged at 4.",
        [
            {
                "id": "eff:Fate's Margin",
                "on": "fight_start",
                "do": [
                    {"counter": {"id": "fated_hits", "set": 4}},
                    {"counter": {"id": "fated_dodges", "set": 4}},
                ],
            },
        ],
        counters=[{"id": "fated_hits", "cap": 8}, {"id": "fated_dodges", "cap": 8}],
    ),
    "Ill Star": _way_eff(
        "menh",
        "Your hits hex the foe with Ill Star for 3 pulses, shifting its crit, evade, status, and escape rolls downward.",
        [
            {
                "id": "eff:Ill Star",
                "on": "hit_landed",
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "off_guard", "side": "foe", "stacks": 1, "dur": 3}}],
            },
        ],
    ),
    "Jinx": _way_eff(
        "menh",
        "The foe's first status application against you each fight fails.",
        [
            {
                "id": "eff:Jinx",
                "on": "status_applied",
                "limit": {"per_fight": 1},
                "do": [{"cleanse": {"curses": 1}}],
            },
        ],
    ),
    "Bad Luck Spreads": _way_eff(
        "menh",
        "Your curses gain +10 pp status chance against foes with lower fortune.",
        [
            {
                "id": "eff:Bad Luck Spreads",
                "on": "always",
                "do": [{"mod": {"status_chance": 10, "kind": "curse"}}],
            },
        ],
    ),
    "The Heavens Bend": _way_eff(
        "menh",
        "Convert one chosen chance (crit, evade, or status) into a deterministic counted meter. Closes: Fortune does nothing for you.",
        [
            {
                "id": "eff:The Heavens Bend",
                "on": "always",
                "do": [{"mod": {"counted_crit": 1}}],
            },
        ],
    ),
    "Heaven's Secret": _way_eff(
        "menh",
        "Read the Omens may be cast once per month instead of once per season. Closes: Each omen read inflicts 3 heart demon.",
        [],
        not_run=True,
        host="events",
    ),
    "Child of Fortune": _way_eff(
        "menh",
        "Fortune's favourable shift on your rolls is tripled. Closes: Your counted chances cannot be used: you live by the roll.",
        [
            {
                "id": "eff:Child of Fortune",
                "on": "always",
                "do": [{"mod": {"crit": 10, "evade": 10, "status_resist": 15, "status_chance": 10}}],
            },
        ],
    ),
    "Change Your Star": _way_eff(
        "menh",
        "Claim a second Star Sign blessing alongside your first. Closes: Your fortune is halved.",
        [
            {
                "id": "eff:Change Your Star",
                "on": "always",
                "do": [{"mod": {"L4": 8}}],
            },
        ],
    ),
})

# ---- 10. mi (Mị Đạo — 18 Effects) ----
EFFECTS.update({
    "Allure": _way_eff(
        "mi",
        "Foes not above your realm deal 10% less to you, and their crits against you deal 20% less.",
        [
            {
                "id": "eff:Allure",
                "on": "always",
                "do": [
                    {"mod": {"dampen_taken": 10}},
                    {"mod": {"dampen_taken": 10, "is_crit": True}},
                ],
            },
        ],
    ),
    "Soft Gaze": _way_eff(
        "mi",
        "The foe's first hit each fight is dampened by 30%.",
        [
            {
                "id": "eff:Soft Gaze",
                "on": "fight_start",
                "held": {"until": "was_hit"},
                "do": [{"mod": {"dampen_taken": 30}}],
            },
        ],
    ),
    "Captivating": _way_eff(
        "mi",
        "World events with persuasion paths always unlock one for you.",
        [],
        not_run=True,
        host="events",
    ),
    "Turn Enemies": _way_eff(
        "mi",
        "Once per season, talk down a hostile NPC encounter into neutrality without fighting.",
        [],
        not_run=True,
        host="events",
    ),
    "Discount": _way_eff(
        "mi",
        "Enjoy -5% purchase prices at every shop.",
        [],
        not_run=True,
        host="economy",
    ),
    "Favour Owed": _way_eff(
        "mi",
        "Hostile NPCs you talk down owe you a future favour event.",
        [],
        not_run=True,
        host="npc_ties",
    ),
    "Enthral": _way_eff(
        "mi",
        "Your soul hits apply Heavy Breath and Sealed Meridian together as Enthral (6 s reapply lockout).",
        [
            {
                "id": "eff:Enthral",
                "on": "soul_hit",
                "limit": {"cooldown": 6.0},
                "do": [
                    {"status": {"id": "heavy_breath", "side": "foe", "stacks": 1, "dur": 3}},
                    {"status": {"id": "sealed_meridian", "side": "foe", "stacks": 1, "dur": 3, "layer": 2}},
                ],
            },
        ],
    ),
    "Lingering Charm": _way_eff(
        "mi",
        "Enthral curses last 1 pulse longer (clamped 1-5).",
        [
            {
                "id": "eff:Lingering Charm",
                "on": "always",
                "do": [
                    {"mod": {"status_dur": 34, "status": "heavy_breath"}},
                    {"mod": {"status_dur": 34, "status": "sealed_meridian"}},
                ],
            },
        ],
    ),
    "Charmed Wound": _way_eff(
        "mi",
        "Your hits against an Enthralled foe leech 3% health.",
        [
            {
                "id": "eff:Charmed Wound",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "foe.status.sealed_meridian", "op": ">=", "value": 1},
                            {"read": "foe.status.heavy_breath", "op": ">=", "value": 1},
                            {"read": "foe.status.charmed", "op": ">=", "value": 1},
                        ],
                    },
                ],
                "do": [{"mod": {"leech_hp": 3}}],
            },
        ],
    ),
    "Fox Fire": _way_eff(
        "mi",
        "Your Fire arts gain an added Soul part equal to 15% of their damage (sharing soul lockout).",
        [
            {
                "id": "eff:Fox Fire",
                "on": "hit_landed",
                "filter": {"dtype": "fire", "kind": "art"},
                "limit": {"cooldown": 1.0},
                "do": [{"free_hit": {"c": 0.15, "dtype": "soul"}}],
            },
            {
                "id": "eff:Fox Fire x_soul",
                "on": "always",
                "do": [{"mod": {"x_soul": 15, "element": "fire"}}],
            },
        ],
    ),
    "Fox Light": _way_eff(
        "mi",
        "Every 4th Fire hit applies 1 Slackened Soul stack.",
        [
            {
                "id": "eff:Fox Light count",
                "on": "hit_landed",
                "filter": {"dtype": "fire"},
                "do": [{"counter": {"id": "fox_light_hits", "add": 1}}],
            },
            {
                "id": "eff:Fox Light proc",
                "on": "hit_landed",
                "filter": {"dtype": "fire"},
                "if": [{"read": "own.counter.fox_light_hits", "op": ">=", "value": 4}],
                "do": [
                    {"status": {"id": "slackened_soul", "side": "foe", "stacks": 1, "dur": 3}},
                    {"counter": {"id": "fox_light_hits", "set": 0}},
                ],
            },
        ],
        counters=[{"id": "fox_light_hits", "cap": 4}],
    ),
    "Nine Lives": _way_eff(
        "mi",
        "Once per fight, refuse Down at 1 health.",
        [
            {
                "id": "eff:Nine Lives",
                "on": "down",
                "limit": {"per_fight": 1},
                "do": [{"refuse_down": {"hp_share": 0.001}}],
            },
        ],
    ),
    "One Glance Topples a City": _way_eff(
        "mi",
        "At fight start, Enthral the foe for 3 s and delay its first art by 1 s.",
        [
            {
                "id": "eff:One Glance Topples a City",
                "on": "fight_start",
                "do": [
                    {"status": {"id": "heavy_breath", "side": "foe", "stacks": 1, "dur": 3, "no_lockout": True}},
                    {"status": {"id": "sealed_meridian", "side": "foe", "stacks": 1, "dur": 3, "layer": 2, "no_lockout": True}},
                    {"timer": {"side": "foe", "which": "all", "by": 1.0}},
                ],
            },
        ],
    ),
    "Second Glance": _way_eff(
        "mi",
        "Your opening Enthral lasts 1 s longer.",
        [
            {
                "id": "eff:Second Glance",
                "on": "fight_start",
                "do": [
                    {"status": {"id": "heavy_breath", "side": "foe", "stacks": 1, "dur": 4, "no_lockout": True}},
                    {"status": {"id": "sealed_meridian", "side": "foe", "stacks": 1, "dur": 4, "layer": 2, "no_lockout": True}},
                ],
            },
        ],
    ),
    "Look Away": _way_eff(
        "mi",
        "While Enthralled, the foe cannot land critical hits.",
        [
            {
                "id": "eff:Look Away",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "foe.status.sealed_meridian", "op": ">=", "value": 1},
                            {"read": "foe.status.heavy_breath", "op": ">=", "value": 1},
                            {"read": "foe.status.charmed", "op": ">=", "value": 1},
                        ],
                    },
                ],
                "do": [{"mod": {"dampen_taken": 70, "is_crit": True}}],
            },
        ],
    ),
    "No One Will Strike You": _way_eff(
        "mi",
        "Enthral's reapply lockout halves to 3 s. Closes: Your own hits deal 30% less (L2 -30).",
        [
            {
                "id": "eff:No One Will Strike You",
                "on": "soul_hit",
                "limit": {"cooldown": 3.0},
                "do": [
                    {"status": {"id": "heavy_breath", "side": "foe", "stacks": 1, "dur": 3}},
                    {"status": {"id": "sealed_meridian", "side": "foe", "stacks": 1, "dur": 3, "layer": 2}},
                ],
            },
            {
                "id": "eff:No One Will Strike You closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -30}}],
            },
        ],
    ),
    "Nine-Tailed Fox": _way_eff(
        "mi",
        "Fox Fire's added Soul part rises to 30%. Closes: You cannot slot soul arts.",
        [
            {
                "id": "eff:Nine-Tailed Fox",
                "on": "hit_landed",
                "filter": {"dtype": "fire", "kind": "art"},
                "limit": {"cooldown": 1.0},
                "do": [{"free_hit": {"c": 0.3, "dtype": "soul"}}],
            },
            {
                "id": "eff:Nine-Tailed Fox x_soul",
                "on": "always",
                "do": [{"mod": {"x_soul": 30, "element": "fire"}}],
            },
        ],
    ),
    "City-Toppling Beauty": _way_eff(
        "mi",
        "Allure also dampens foes one realm above you. Closes: Rivals' grudges against you are doubled.",
        [
            {
                "id": "eff:City-Toppling Beauty",
                "on": "always",
                "do": [{"mod": {"dampen_taken": 15}}],
            },
        ],
    ),
})

# ---- 11. nhan (Nhẫn Đạo — 18 Effects) ----
EFFECTS.update({
    "Patience": _way_eff(
        "nhan",
        "Past 15 s, gain L5 +2 per second (cap +60); before 15 s, your hits deal 15% less.",
        [
            {
                "id": "eff:Patience early",
                "on": "always",
                "fixed": True,
                "if": [{"read": "time", "op": "<", "value": 15.0}],
                "do": [{"mod": {"L2": -15}}],
            },
            {
                "id": "eff:Patience tick",
                "on": "pulse",
                "if": [{"read": "time", "op": ">=", "value": 15.0}],
                "do": [{"counter": {"id": "patience_secs", "add": 1}}],
            },
            {
                "id": "eff:Patience scale",
                "on": "always",
                "scale": {"read": "own.counter.patience_secs", "per": 1, "cap": 30},
                "do": [{"mod": {"L5": 2}}],
            },
        ],
        counters=[{"id": "patience_secs", "cap": 60, "growing": True}],
    ),
    "Patient Start": _way_eff(
        "nhan",
        "During the first 15 s, damage you take is dampened by 15%.",
        [
            {
                "id": "eff:Patient Start",
                "on": "always",
                "if": [{"read": "time", "op": "<", "value": 15.0}],
                "do": [{"mod": {"dampen_taken": 15}}],
            },
        ],
    ),
    "Outlast": _way_eff(
        "nhan",
        "After 45 s of fight, gain +30% regeneration to both pools.",
        [
            {
                "id": "eff:Outlast",
                "on": "always",
                "if": [{"read": "time", "op": ">=", "value": 45.0}],
                "do": [{"mod": {"hregen_inc": 30, "regen": 0.015}}],
            },
        ],
    ),
    "Endured Strength": _way_eff(
        "nhan",
        "Store 20% of health damage taken (cap 50% max health); each art spends up to 5% for up to L5 +25.",
        [
            {
                "id": "eff:Endured Strength store",
                "on": "was_hit",
                "if": [{"read": "event.amount", "op": ">", "value": 0}],
                "do": [{"counter": {"id": "endured_store", "add": 2}}],
            },
            {
                "id": "eff:Endured Strength mod",
                "on": "always",
                "scale": {"read": "own.counter.endured_store", "per": 1, "cap": 25},
                "do": [{"mod": {"L5": 1, "kind": "art"}}],
            },
            {
                "id": "eff:Endured Strength spend",
                "on": "art_fired",
                "if": [{"read": "own.counter.endured_store", "op": ">=", "value": 5}],
                "do": [{"counter": {"id": "endured_store", "add": -5}}],
            },
        ],
        counters=[{"id": "endured_store", "cap": 50, "growing": True}],
    ),
    "Bite the Lip": _way_eff(
        "nhan",
        "The first 3 hits against you each fight are dampened by 15%.",
        [
            {
                "id": "eff:Bite the Lip count",
                "on": "was_hit",
                "do": [{"counter": {"id": "bite_hits", "add": 1}}],
            },
            {
                "id": "eff:Bite the Lip damp",
                "on": "always",
                "if": [{"read": "own.counter.bite_hits", "op": "<", "value": 3}],
                "do": [{"mod": {"dampen_taken": 15}}],
            },
        ],
        counters=[{"id": "bite_hits", "cap": 3}],
    ),
    "Overflow of Pain": _way_eff(
        "nhan",
        "When your Endured Strength store is full, your basic attack spends from it too.",
        [
            {
                "id": "eff:Overflow of Pain",
                "on": "always",
                "if": [{"read": "own.counter.endured_store", "op": ">=", "value": 45}],
                "do": [{"mod": {"L5": 25, "kind": "basic"}}],
            },
        ],
        counters=[{"id": "endured_store", "cap": 50, "growing": True}],
    ),
    "Iron Will": _way_eff(
        "nhan",
        "Each curse placed on you adds 3% max health to Endured Strength (or heals 2% without it).",
        [
            {
                "id": "eff:Iron Will",
                "on": "status_applied",
                "limit": {"per_pulse": 2},
                "do": [
                    {"counter": {"id": "endured_store", "add": 3}},
                    {"heal": {"share": 0.02}},
                ],
            },
        ],
        counters=[{"id": "endured_store", "cap": 50, "growing": True}],
    ),
    "Shrug": _way_eff(
        "nhan",
        "Curses on you last 1 pulse less (clamped 1-5).",
        [
            {
                "id": "eff:Shrug",
                "on": "always",
                "do": [{"mod": {"curse_fast": 1}}],
            },
        ],
    ),
    "Will Holds": _way_eff(
        "nhan",
        "Fear and Charm effects on you are refused.",
        [
            {
                "id": "eff:Will Holds",
                "on": "always",
                "do": [
                    {"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}},
                ],
            },
        ],
    ),
    "Last Stand": _way_eff(
        "nhan",
        "Once per fight below 20% health, release your entire store as a Force trigger and gain half as body shield.",
        [
            {
                "id": "eff:Last Stand",
                "on": "was_hit",
                "limit": {"per_fight": 1},
                "if": [{"read": "own.hp_share", "op": "<=", "value": 0.2}],
                "do": [
                    {"free_hit": {"c": 1.2, "dtype": "force"}},
                    {"shield": {"body": 0.15}},
                    {"counter": {"id": "last_stand_used", "set": 1}},
                ],
            },
        ],
        counters=[{"id": "last_stand_used", "cap": 1}],
    ),
    "Dig In": _way_eff(
        "nhan",
        "While below 30% health, gain +20 block rating.",
        [
            {
                "id": "eff:Dig In",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
                "do": [{"mod": {"block": 20}}],
            },
        ],
    ),
    "Stand Until Dawn": _way_eff(
        "nhan",
        "After Last Stand triggers, double your health regeneration for 6 s.",
        [
            {
                "id": "eff:Stand Until Dawn",
                "on": "pulse",
                "limit": {"per_fight": 1},
                "if": [{"read": "own.counter.last_stand_used", "op": ">=", "value": 1}],
                "do": [{"mod": {"hregen_inc": 100, "for": 6.0}}],
            },
        ],
        counters=[{"id": "last_stand_used", "cap": 1}],
    ),
    "Slow Burn": _way_eff(
        "nhan",
        "Each pulse adds +0.01 pp flat health regeneration for the fight (cap +0.6 pp).",
        [
            {
                "id": "eff:Slow Burn tick",
                "on": "pulse",
                "do": [{"counter": {"id": "slow_burn_pulses", "add": 1}}],
            },
            {
                "id": "eff:Slow Burn mod",
                "on": "always",
                "scale": {"read": "own.counter.slow_burn_pulses", "per": 1, "cap": 60},
                "do": [{"mod": {"hregen": 0.0001}}],
            },
        ],
        counters=[{"id": "slow_burn_pulses", "cap": 60, "growing": True}],
    ),
    "Warm Coals": _way_eff(
        "nhan",
        "Begin each fight with +20% health regeneration from Slow Burn.",
        [
            {
                "id": "eff:Warm Coals",
                "on": "always",
                "do": [{"mod": {"hregen_inc": 20}}],
            },
        ],
    ),
    "Never Out": _way_eff(
        "nhan",
        "Stagnation cannot reduce regeneration gained from Slow Burn.",
        [
            {
                "id": "eff:Never Out",
                "on": "always",
                "do": [{"mod": {"status_immune": 1, "status": "stagnation"}}],
            },
        ],
    ),
    "Whoever Lasts, Wins": _way_eff(
        "nhan",
        "Patience has no cap and begins scaling from 10 s instead of 15 s. Closes: Before 10 s, your hits deal 40% less.",
        [
            {
                "id": "eff:Whoever Lasts, Wins tick",
                "on": "pulse",
                "if": [{"read": "time", "op": ">=", "value": 10.0}],
                "do": [{"counter": {"id": "patience_uncapped", "add": 1}}],
            },
            {
                "id": "eff:Whoever Lasts, Wins scale",
                "on": "always",
                "scale": {"read": "own.counter.patience_uncapped", "per": 1, "cap": 60},
                "do": [{"mod": {"L5": 2}}],
            },
            {
                "id": "eff:Whoever Lasts, Wins closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "time", "op": "<", "value": 10.0}],
                "do": [{"mod": {"L2": -40}}],
            },
        ],
        counters=[{"id": "patience_uncapped", "cap": 60, "growing": True}],
    ),
    "Endure a Moment": _way_eff(
        "nhan",
        "Endured Strength stores 40% of damage taken up to 100% of max health. Closes: Your ward strength is halved.",
        [
            {
                "id": "eff:Endure a Moment store",
                "on": "was_hit",
                "if": [{"read": "event.amount", "op": ">", "value": 0}],
                "do": [{"counter": {"id": "endured_store", "add": 2}}],
            },
            {
                "id": "eff:Endure a Moment closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"shield_hold": -0.5}}],
            },
        ],
        counters=[{"id": "endured_store", "cap": 100, "growing": True}],
    ),
    "Wind and Waves Fall Still": _way_eff(
        "nhan",
        "Slow Burn adds +0.02 pp flat health regeneration per pulse (cap +1.0 pp). Closes: Your hits deal 20% less (L2 -20).",
        [
            {
                "id": "eff:Wind and Waves Fall Still mod",
                "on": "always",
                "scale": {"read": "own.counter.slow_burn_pulses", "per": 1, "cap": 50},
                "do": [{"mod": {"hregen": 0.0002}}],
            },
            {
                "id": "eff:Wind and Waves Fall Still closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -20}}],
            },
        ],
        counters=[{"id": "slow_burn_pulses", "cap": 60, "growing": True}],
    ),
})

# ---- 12. phong (Phong Đạo — 19 Effects) ----
EFFECTS.update({
    "Over the Limit": _way_eff(
        "phong",
        "Art speed clipped by cooldown_min converts to L5 +1 per 10% clipped (cap +40).",
        [
            {
                "id": "eff:Over the Limit",
                "on": "always",
                "scale": {"read": "own.buff.wind", "per": 3, "cap": 40},
                "do": [{"mod": {"L5": 1, "kind": "art"}}],
            },
        ],
    ),
    "Quickening": _way_eff(
        "phong",
        "Each art you fire grants 1 Wind buff stack for 4 pulses.",
        [
            {
                "id": "eff:Quickening",
                "on": "art_fired",
                "limit": {"per_pulse": 3},
                "do": [{"stacks": {"el": "wind", "n": 1, "for": 4, "side": "own"}}],
            },
        ],
    ),
    "Second Wind": _way_eff(
        "phong",
        "When linh lực falls below 25%, spend half your Wind stacks to restore 0.5% max linh lực each.",
        [
            {
                "id": "eff:Second Wind",
                "on": "pulse",
                "limit": {"cooldown": 8.0},
                "if": [
                    {"read": "own.qi_share", "op": "<", "value": 0.25},
                    {"read": "own.buff.wind", "op": ">=", "value": 10},
                ],
                "do": [
                    {
                        "consume": {
                            "el": "wind",
                            "side": "own",
                            "kind": "buff",
                            "n": 10,
                            "per": 10,
                            "then": [{"gain_qi": {"share": 0.05, "of": "qi_max"}}],
                        },
                    },
                ],
            },
        ],
    ),
    "Leaf in the Wind": _way_eff(
        "phong",
        "Each hit you evade grants 2 Wind buff stacks for 6 pulses and restores 0.4% max linh lực.",
        [
            {
                "id": "eff:Leaf in the Wind",
                "on": "evaded",
                "limit": {"per_pulse": 3},
                "do": [
                    {"stacks": {"el": "wind", "n": 2, "for": 6, "side": "own"}},
                    {"gain_qi": {"share": 0.004, "of": "qi_max"}},
                ],
            },
        ],
    ),
    "Slip": _way_eff(
        "phong",
        "After you evade a hit, your next hit cannot be evaded.",
        [
            {
                "id": "eff:Slip",
                "on": "evaded",
                "held": {"until": "hit_landed"},
                "do": [{"mod": {"acc": 500}}],
            },
        ],
    ),
    "Light Body": _way_eff(
        "phong",
        "Gain +1 pp evade per 10 Wind buff stacks held (cap +6).",
        [
            {
                "id": "eff:Light Body",
                "on": "always",
                "scale": {"read": "own.buff.wind", "per": 10, "cap": 6},
                "do": [{"mod": {"evade": 1}}],
            },
        ],
    ),
    "A Thousand Cuts": _way_eff(
        "phong",
        "Quick-tagged Wind arts apply 1 Bleed and 1 Wind debuff stack (4 pulses); Bleed stacks up to 8.",
        [
            {
                "id": "eff:A Thousand Cuts",
                "on": "hit_landed",
                "filter": {"element": "wind", "kind": "art", "tags": ["quick"]},
                "limit": {"per_pulse": 3},
                "do": [
                    {"status": {"id": "bleed", "side": "foe", "stacks": 1, "cap": 8}},
                    {"stacks": {"el": "wind", "n": 1, "for": 4, "side": "foe"}},
                ],
            },
        ],
    ),
    "Wind Shear": _way_eff(
        "phong",
        "Your Physical hits deal L5 +12 to a foe that has evaded you this fight.",
        [
            {
                "id": "eff:Wind Shear mark",
                "on": "was_evaded",
                "do": [{"counter": {"id": "foe_evaded_once", "set": 1}}],
            },
            {
                "id": "eff:Wind Shear mod",
                "on": "always",
                "if": [{"read": "own.counter.foe_evaded_once", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 12, "dtype": "phys"}}],
            },
        ],
        counters=[{"id": "foe_evaded_once", "cap": 1}],
    ),
    "Cutting Air": _way_eff(
        "phong",
        "Your basic attack applies 1 Wind debuff stack for 4 pulses.",
        [
            {
                "id": "eff:Cutting Air",
                "on": "hit_landed",
                "filter": {"kind": "basic"},
                "limit": {"per_pulse": 2},
                "do": [{"stacks": {"el": "wind", "n": 1, "for": 4, "side": "foe"}}],
            },
        ],
    ),
    "Speed Is Lightning": _way_eff(
        "phong",
        "Each Wind buff stack you hold also counts as 0.5 Thunder buff stacks for crit chance and accuracy.",
        [
            {
                "id": "eff:Speed Is Lightning",
                "on": "always",
                "scale": {"read": "own.buff.wind", "per": 2, "cap": 20},
                "do": [{"mod": {"crit": 1, "acc": 1}}],
            },
        ],
    ),
    "Downburst": _way_eff(
        "phong",
        "When your art lands a crit, gain 2 Wind buff stacks for 4 pulses.",
        [
            {
                "id": "eff:Downburst",
                "on": "crit",
                "filter": {"kind": "art"},
                "limit": {"per_pulse": 2},
                "do": [{"stacks": {"el": "wind", "n": 2, "for": 4, "side": "own"}}],
            },
        ],
    ),
    "Eye of Calm": _way_eff(
        "phong",
        "While holding 30+ Wind buff stacks, 15% of your evade also applies to ticks.",
        [
            {
                "id": "eff:Eye of Calm",
                "on": "always",
                "if": [{"read": "own.buff.wind", "op": ">=", "value": 30}],
                "do": [{"mod": {"tick_evade": 15}}],
            },
        ],
    ),
    "Never in One Place": _way_eff(
        "phong",
        "Your escape art has zero channel time and fires instantly at its guard; if it fails, its cooldown halves.",
        [
            {
                "id": "eff:Never in One Place instant",
                "on": "always",
                "do": [{"mod": {"escape_instant": 1}}],
            },
            {
                "id": "eff:Never in One Place retry",
                "on": "escape_failed",
                "do": [{"mod": {"art_speed": 100, "tags": ["escape"], "for": 10.0}}],
            },
        ],
    ),
    "Wind at the Back": _way_eff(
        "phong",
        "Fights ended by fleeing do not count as defeats for heart demon.",
        [],
        not_run=True,
        host="tam_ma",
    ),
    "Weather Sense": _way_eff(
        "phong",
        "Storm travel events unlock an extra choice for you.",
        [],
        not_run=True,
        host="travel",
    ),
    "Flowing Wind": _way_eff(
        "phong",
        "Each 1 pp of evade above evade_cap converts into +2 block rating. Closes: Your max health is 30% lower.",
        [
            {
                "id": "eff:Flowing Wind",
                "on": "always",
                "if": [{"read": "own.evade", "op": ">=", "value": 0.45}],
                "do": [{"mod": {"block": 24}}],
            },
        ],
        pool_more={"n_body": 0.7},
    ),
    "The Wind Has No Floor": _way_eff(
        "phong",
        "Your cooldown_min is 20% lower. Closes: Your arts cost 40% more.",
        [
            {
                "id": "eff:The Wind Has No Floor",
                "on": "always",
                "do": [{"mod": {"art_speed": 30}}],
            },
            {
                "id": "eff:The Wind Has No Floor closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"cost_red": -0.4}}],
            },
        ],
    ),
    "Ten Thousand Blades": _way_eff(
        "phong",
        "Your quick arts strike twice at 50% damage each per firing. Closes: Your slow arts cannot be slotted.",
        [
            {
                "id": "eff:Ten Thousand Blades",
                "on": "art_fired",
                "filter": {"not_tags": ["slow"]},
                "limit": {"per_pulse": 2},
                "do": [{"free_hit": {"c": 0.35, "dtype": "phys"}}],
            },
        ],
    ),
    "Clear Breeze": _way_eff(
        "phong",
        "Your Wind buff stacks never expire while you have evaded in the last 4 s. Closes: You cannot slot a ward with a block payload.",
        [
            {
                "id": "eff:Clear Breeze",
                "on": "evaded",
                "limit": {"per_pulse": 1},
                "do": [{"refresh": {"el": "wind", "side": "own", "kind": "buff", "at_least": 6}}],
            },
            {
                "id": "eff:Clear Breeze closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"no_block": 1}}],
            },
        ],
    ),
})
