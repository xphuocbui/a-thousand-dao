#!/usr/bin/env python3
"""Wave 5 modular Way definitions for The Way (Đạo) — 16 Ways.

Assigned Ways (strict alphabetical order by `id`):
  1. bi_ngan     (30-bi-ngan.md)
  2. chuong      (56-chuong.md)
  3. co          (92-co.md)
  4. hoa_lac     (51-hoa-petals.md)
  5. hoang       (82-hoang.md)
  6. kiep        (87-kiep.md)
  7. lien        (37-lien.md)
  8. phe         (60-phe.md)
  9. quy         (32-quy.md)
 10. tam         (40-tam.md)
 11. thai_duong  (02-thai-duong.md)
 12. the_oath    (79-the.md)
 13. ti          (70-ti.md)
 14. tinh_cam    (38-tinh-feeling.md)
 15. vo_tinh     (39-vo-tinh.md)
 16. vuc         (93-vuc.md)

Auto-discovered by `tools/design/dao/export_dao.py` and `tools/design/dao/merge_waves.py`.
"""
from __future__ import annotations

from typing import Any, Callable

from export_dao import cap, eff
import silhouette_lib


def _make_sil(
    archetype: str,
    *,
    rotate_deg: float = 0.0,
    mirror_x: bool = False,
    r_scale: float = 1.0,
    bend_delta: float = 0.0,
    shape_variant: int = 0,
) -> Callable[[dict[str, Any]], dict[str, Any]]:
    """Bind a deterministic planar silhouette generator around silhouette_lib.make_layout."""
    def _gen(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(
            archetype,
            rotate_deg=rotate_deg,
            mirror_x=mirror_x,
            r_scale=r_scale,
            bend_delta=bend_delta,
            shape_variant=shape_variant,
        )
    return _gen


SILHOUETTES: dict[str, Callable[[dict[str, Any]], dict[str, Any]]] = {
    "sil_bi_ngan": _make_sil("downward_cascade", rotate_deg=-12.0, mirror_x=False, r_scale=1.02, bend_delta=2.0, shape_variant=0),
    "sil_chuong": _make_sil("upward_crown", rotate_deg=6.0, mirror_x=False, r_scale=1.04, bend_delta=-2.0, shape_variant=1),
    "sil_co": _make_sil("asymmetric_claw", rotate_deg=18.0, mirror_x=False, r_scale=1.03, bend_delta=3.0, shape_variant=2),
    "sil_hoa_lac": _make_sil("radial_swirl", rotate_deg=24.0, mirror_x=False, r_scale=1.02, bend_delta=4.0, shape_variant=3),
    "sil_hoang": _make_sil("pagoda_tiers", rotate_deg=0.0, mirror_x=False, r_scale=1.03, bend_delta=0.0, shape_variant=4),
    "sil_kiep": _make_sil("trident_lance", rotate_deg=-14.0, mirror_x=True, r_scale=1.04, bend_delta=2.0, shape_variant=5),
    "sil_lien": _make_sil("lotus_bloom", rotate_deg=12.0, mirror_x=False, r_scale=1.05, bend_delta=0.0, shape_variant=6),
    "sil_phe": _make_sil("counter_swirl", rotate_deg=-20.0, mirror_x=False, r_scale=1.04, bend_delta=-3.0, shape_variant=7),
    "sil_quy": _make_sil("crescent_west", rotate_deg=10.0, mirror_x=False, r_scale=1.03, bend_delta=-2.0, shape_variant=0),
    "sil_tam": _make_sil("lantern_halo", rotate_deg=0.0, mirror_x=False, r_scale=1.04, bend_delta=0.0, shape_variant=1),
    "sil_thai_duong": _make_sil("twin_wings", rotate_deg=0.0, mirror_x=False, r_scale=1.05, bend_delta=2.0, shape_variant=2),
    "sil_the_oath": _make_sil("scales_balance", rotate_deg=8.0, mirror_x=False, r_scale=1.03, bend_delta=0.0, shape_variant=3),
    "sil_ti": _make_sil("radial_pentagon", rotate_deg=36.0, mirror_x=False, r_scale=1.05, bend_delta=0.0, shape_variant=4),
    "sil_tinh_cam": _make_sil("serpent_coil", rotate_deg=14.0, mirror_x=False, r_scale=1.03, bend_delta=2.0, shape_variant=5),
    "sil_vo_tinh": _make_sil("bastion_arch", rotate_deg=0.0, mirror_x=False, r_scale=1.02, bend_delta=-2.0, shape_variant=6),
    "sil_vuc": _make_sil("compass_cross", rotate_deg=22.0, mirror_x=False, r_scale=1.04, bend_delta=0.0, shape_variant=7),
}


WAYS: list[dict[str, Any]] = [
    # 1. Bỉ Ngạn Đạo (30-bi-ngan.md) — open
    {
        "id": "bi_ngan",
        "name": "Bỉ Ngạn Đạo",
        "title": "Bỉ Ngạn Hoa Khai",
        "gloss": "The Other Shore — the Far-Shore Flower Blooms",
        "summary": "Fire-and-Chaos spider lily bursts, Red Petals grown from lost health, River of Forgetting Silences, and sure escapes.",
        "category": "soul",
        "accent": "#D94B62",
        "req": {},
        "silhouette": "sil_bi_ngan",
        "road_name": "Bỉ Ngạn Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Kiến Bỉ Ngạn (Glimpse of the Other Shore)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "escape_pct", "evade_pct",
            "health_regen_pct", "khi_huyet_pct", "ngo_tinh", "resist_pen_pct",
            "soul_res_pct", "status_duration_pct", "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "bi_ngan_hoa", "name": "Bỉ Ngạn Hoa", "gloss": "Spider Lily",
                "small_name": "Hoa Khí", "small": [("attack_pct", ["fire"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Huyết Lan (Red Lily)", [("attack_pct", ["fire"], 1.0), ("attack_pct", ["chaos"], 1.0)]),
                    ("Cọng Không Lá (Leafless Stem)", [("crit_damage_pct", [], 2.0)]),
                    ("Đỏ Tang (Funeral Red)", [("resist_pen_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Hoa Lá Bất Tương Kiến (Flower without Leaves)", "Flower without Leaves", "major",
                             "Your Fire and Chaos hits adapt toward the foe's weaker defence, converting pressure across both types."),
                "minors": [
                    eff("Rễ Lan (Lily Root)", "Lily Root", "minor",
                        "Your Chaos hits apply 2 Burn stacks for 6 pulses and your Fire hits apply 2 Poison stacks for 6 pulses."),
                    eff("Nở Mùa Thu (Blooming in Autumn)", "Blooming in Autumn", "minor",
                        "After 30 s of fight, your Fire and Chaos hits deal L5 +12."),
                ],
            },
            {
                "id": "do", "name": "Độ", "gloss": "Crossing",
                "small_name": "Độ Khí", "small": [("escape_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Đò Ngang (Ferry)", [("escape_pct", [], 2.0)]),
                    ("Bờ Xa (Far Bank)", [("khi_huyet_pct", [], 2.0)]),
                    ("Người Chèo (Oarsman)", [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff("Đáo Bỉ Ngạn (To the Other Shore)", "To the Other Shore", "major",
                             "Once per fight at 15% health, your escape channel fires automatically with +30 pp escape chance."),
                "minors": [
                    eff("Tiền Đò (Ferryman's Fee)", "Ferryman's Fee", "minor",
                        "A failed escape restores 10% of max health."),
                    eff("Sương Sông (Mist on the River)", "Mist on the River", "minor",
                        "Pursuers cannot push your escape chance down; gain +12 pp escape chance."),
                ],
            },
            {
                "id": "vong_xuyen", "name": "Vong Xuyên", "gloss": "River of Forgetting",
                "small_name": "Vong Xuyên Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["soul"], 1.0)],
                "notables": [
                    ("Nước Xám (Grey Water)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Chén Quên (Forgetful Cup)", [("attack_pct", ["soul"], 2.0)]),
                    ("Ký Ức Chìm (Drowned Memory)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Lãng Quên (Forget)", "Forget", "major",
                             "Every 9 s, Silence the foe's most-slotted art form for 2 pulses."),
                "minors": [
                    eff("Mất Mạch (Lost Thread)", "Lost Thread", "minor",
                        "Your soul hits delay the foe's next art timer by 0.3 s (with falloff)."),
                    eff("Canh Quên (Meng's Soup)", "Meng's Soup", "minor",
                        "The first curse you place each fight lasts 2 pulses longer."),
                ],
            },
            {
                "id": "giac_ngo", "name": "Giác Ngộ", "gloss": "Enlightenment",
                "small_name": "Giác Ngộ Ý", "small": [("ngo_tinh", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Bờ Trong (Clear Shore)", [("ngo_tinh", [], 2.0)]),
                    ("Tâm Tĩnh (Still Mind)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Niệm Sen (Lotus Thought)", [("ngo_tinh", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": eff("Lâm Tử Ngộ Đạo (Enlightened at the Edge)", "Enlightened at the Edge", "major",
                             "Each fight won after falling below 15% health grants comprehension progress and removes 5 heart demon."),
                "minors": [
                    eff("Vô Úy (Unafraid)", "Unafraid", "minor",
                        "Below 30% health, Silence and fear curses on you end sooner (+20 status resistance)."),
                    eff("Kiến Ngạn (See the Shore)", "See the Shore", "minor",
                        "Breakthrough chance +1 pp after winning a fight below 15% health."),
                ],
            },
            {
                "id": "hong_hoa", "name": "Hồng Hoa", "gloss": "Red Petals",
                "small_name": "Hồng Hoa Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Cánh Rơi (Petal Fall)", [("attack_pct", [], 2.0)]),
                    ("Đồng Đỏ (Crimson Field)", [("crit_damage_pct", [], 2.0)]),
                    ("Ngàn Cánh (Thousand Petals)", [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": eff("Hồng Hoa Tán (Red Petals)", "Red Petals", "major",
                             "Each 10% max health lost grows 1 Petal; at Down each Petal bursts as Fire damage to the foe."),
                "minors": [
                    eff("Thuẫn Cánh (Petal Shield)", "Petal Shield", "minor",
                        "Each grown Petal grants a body shield of 2% max health."),
                    eff("Nở Sớm (Early Bloom)", "Early Bloom", "minor",
                        "Once per fight at 5 Petals, release 2 Petals immediately as a Fire burst."),
                ],
            },
        ],
        "capstones": [
            cap("hong_hoa", "Sinh Tử Nhất Ngạn (Death and Awakening, One Shore)", "Death and Awakening, One Shore", "keystone",
                "Red Petals burst at a Down refusal instead of the last act and save you once.",
                "Your health regeneration is dampened by 100 (halved)."),
            cap("hong_hoa", "Bỉ Ngạn Hoa Khai (The Far-Shore Flower Blooms)", "The Far-Shore Flower Blooms", "keystone",
                "Red Petals grow twice as fast (per 5% max health lost) and hit harder.",
                "Your max health is 30% lower."),
            cap("vong_xuyen", "Bất Quy Xuyên (River without Return)", "River without Return", "keystone",
                "Forget fires every 6 s instead of every 9 s.",
                "You apply no curse other than Forget's Silence."),
            cap("do", "Bỉ Ngạn (The Other Shore)", "The Other Shore", "keystone",
                "To the Other Shore always succeeds when triggered.",
                "Fights you flee count as defeats for heart demon, doubled."),
        ],
    },
    # 2. Chưởng Đạo (56-chuong.md) — open
    {
        "id": "chuong",
        "name": "Chưởng Đạo",
        "title": "Thiên Thủ",
        "gloss": "Palm — a Thousand Hands",
        "summary": "Shield-bypassing Internal Injury, rapid Palm Wind strikes, block-ignoring Force palms, and Burn-accelerated hands.",
        "category": "arms",
        "accent": "#D88A56",
        "req": {},
        "silhouette": "sil_chuong",
        "road_name": "Chưởng Lộ",
        "road_spec": [("attack_pct", ["palm"], 2.0)],
        "start_name": "Kiến Thiên Thủ (Glimpse of the Palm)",
        "theme_stats": [
            "art_cost_pct", "art_speed_pct", "attack_pct", "block_rating",
            "crit_chance_pct", "evade_pct", "khi_huyet_pct", "resist_pen_pct",
            "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "trong_chuong", "name": "Trọng Chưởng", "gloss": "Heavy Palm",
                "small_name": "Trọng Chưởng Lực", "small": [("attack_pct", ["force"], 1.1), ("attack_pct", ["palm"], 0.9)],
                "notables": [
                    ("Chưởng Núi (Mountain Palm)", [("attack_pct", ["force"], 2.0)]),
                    ("Thiết Chưởng (Iron Palm)", [("attack_pct", ["palm"], 2.0)]),
                    ("Sập (Collapse)", [("resist_pen_pct", ["force"], 2.0)]),
                ],
                "major": eff("Nhất Chưởng Đảo Sơn (One Palm Fells a Mountain)", "One Palm Fells a Mountain", "major",
                             "Your Force palm hits ignore block and push the foe's next art timer back 0.5 s (once per 3 s)."),
                "minors": [
                    eff("Nặng Nề (Weighty)", "Weighty", "minor",
                        "Your slow palm arts deal L5 +12."),
                    eff("Sóng Xung (Shockwave)", "Shockwave", "minor",
                        "When your palm hit breaks a ward shield, apply 1 Qi Disruption stack."),
                ],
            },
            {
                "id": "chuong_phong", "name": "Chưởng Phong", "gloss": "Palm Wind",
                "small_name": "Chưởng Phong Khí", "small": [("art_speed_pct", ["palm"], 1.1), ("stack_effect_pct", ["phong", "buff"], 0.9)],
                "notables": [
                    ("Gió Chưởng (Palm Gust)", [("art_speed_pct", ["palm"], 2.0)]),
                    ("Phong Nhận Chưởng (Air Blade)", [("attack_pct", ["palm"], 2.0)]),
                    ("Gió Đẩy (Pushing Wind)", [("evade_pct", [], 1.0), ("attack_pct", ["palm"], 1.0)]),
                ],
                "major": eff("Chưởng Phong (Palm Wind)", "Palm Wind", "major",
                             "Each palm art hit grants 1 Wind buff stack for 4 pulses; at 10+ Wind buffs, palm hits also apply 2 Wind debuff stacks."),
                "minors": [
                    eff("Phong Áp (Wind Pressure)", "Wind Pressure", "minor",
                        "Your palm hits pierce through enemy evade (+8 accuracy on palm hits)."),
                    eff("Chưởng Nhẹ (Light Palm)", "Light Palm", "minor",
                        "Your quick palm arts cost 20% less linh lực while you hold 5+ Wind buff stacks."),
                ],
            },
            {
                "id": "noi_kinh", "name": "Nội Kình", "gloss": "Inner Strike",
                "small_name": "Nội Kình Lực", "small": [("attack_pct", ["force"], 1.1), ("resist_pen_pct", ["force"], 0.9)],
                "notables": [
                    ("Lực Ẩn (Hidden Force)", [("resist_pen_pct", ["force"], 2.0)]),
                    ("Chấn Động (Vibration)", [("attack_pct", ["force"], 2.0)]),
                    ("Kích Mạch (Meridian Strike)", [("crit_chance_pct", ["palm"], 1.0), ("attack_pct", ["force"], 1.0)]),
                ],
                "major": eff("Nội Thương (Internal Injury)", "Internal Injury", "major",
                             "Your palm hits lodge Internal Injury past shields, bursting every 3 s as unblocked Force damage."),
                "minors": [
                    eff("Chấn Mạch (Shaken Meridians)", "Shaken Meridians", "minor",
                        "When Internal Injury bursts, apply 2 Stagnation stacks to the target."),
                    eff("Chưởng Sâu (Deep Palm)", "Deep Palm", "minor",
                        "Your palm hits on a foe bearing Internal Injury penetrate +10 Force resistance."),
                ],
            },
            {
                "id": "hoa_chuong", "name": "Hỏa Chưởng", "gloss": "Burning Palm",
                "small_name": "Hỏa Chưởng Khí", "small": [("attack_pct", ["fire"], 1.0), ("attack_pct", ["palm"], 1.0)],
                "notables": [
                    ("Chưởng Đỏ (Red Palm)", [("attack_pct", ["fire"], 2.0)]),
                    ("Chưởng Khói (Smoke Palm)", [("stack_effect_pct", ["hoa", "debuff"], 2.0)]),
                    ("Nắm Lò (Furnace Grip)", [("resist_pen_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Liệt Hỏa Chưởng (Burning Palm)", "Burning Palm", "major",
                             "Your palm hits apply 3 Burn stacks for 6 pulses and gain +1% palm art speed per 5 Burn stacks on the foe (cap +30%)."),
                "minors": [
                    eff("Tay Nóng Chưởng (Hot Palm Hands)", "Hot Palm Hands", "minor",
                        "Your palm crits apply 5 extra Burn stacks for 6 pulses."),
                    eff("Dấu Lửa (Branded)", "Branded", "minor",
                        "A target bearing 30+ Burn stacks takes L5 +12 from your palm hits."),
                ],
            },
            {
                "id": "thien_chuong", "name": "Thiên Chưởng", "gloss": "a Thousand Palms",
                "small_name": "Thiên Chưởng Ý", "small": [("attack_pct", ["palm"], 1.1), ("art_cost_pct", ["palm"], 0.9)],
                "notables": [
                    ("Đa Thủ (Many Hands)", [("attack_pct", ["palm"], 2.0)]),
                    ("Chưởng Vô Tận (Endless Palms)", [("art_cost_pct", ["palm"], 2.0)]),
                    ("Liên Kích (Rapid Strikes)", [("crit_chance_pct", ["palm"], 2.0)]),
                ],
                "major": eff("Thiên Thủ (A Thousand Hands)", "A Thousand Hands", "major",
                             "Every 5th palm hit lands an extra Force palm trigger strike (c_trig 0.6)."),
                "minors": [
                    eff("Nhịp Chưởng (Rhythm of Palms)", "Rhythm of Palms", "minor",
                        "Consecutive palm hits within 2 s build momentum: L5 +2 per stack (cap +20)."),
                    eff("Tay Mở (Open Hand)", "Open Hand", "minor",
                        "Your basic attack strikes as a palm blow (+15% basic damage and speed)."),
                ],
            },
        ],
        "capstones": [
            cap("noi_kinh", "Nhất Chưởng (One Palm, a Mountain Falls)", "One Palm, a Mountain Falls", "keystone",
                "Internal Injury bursts every 2 s for double stored Force damage past shields.",
                "Your palm hits deal 30% less direct damage (L2 -30)."),
            cap("thien_chuong", "Thiên Thủ Thân (Thousand-Hand Body)", "Thousand-Hand Body", "keystone",
                "You may slot 2 extra quick palm arts and gain +25% quick palm speed.",
                "Your slow arts cannot be slotted and your basic attack deals 50% less."),
            cap("hoa_chuong", "Lô Chưởng (Palm of the Furnace)", "Palm of the Furnace", "keystone",
                "Hitting with a palm every 3 s freezes Burn batch timers on the target (cap 60).",
                "Your non-palm Fire hits deal 30% less (L2 -30)."),
            cap("trong_chuong", "Không Thủ Chưởng (Empty Hand)", "Empty Hand", "keystone",
                "Your palm hits deal L5 +15 per empty art slot (modeled at +30 L5 barehanded).",
                "You cannot equip a weapon artifact."),
        ],
    },
    # 3. Cô Đạo (92-co.md) — open
    {
        "id": "co",
        "name": "Cô Đạo",
        "title": "Thiên Sát Cô Tinh",
        "gloss": "Solitude — the Lone Star of Calamity",
        "summary": "Power priced from walking alone: no companion, no sect, a single bonded weapon, and a cold heart immune to mind games.",
        "category": "life",
        "accent": "#8B9BB4",
        "req": {},
        "silhouette": "sil_co",
        "road_name": "Độc Hành Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Cô Tinh (Glimpse of Solitude)",
        "theme_stats": [
            "artifact_attack_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "evade_pct", "khi_huyet_pct", "ngo_tinh", "status_resist_pct",
            "tam_ma_resist_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "doc_hanh", "name": "Độc Hành", "gloss": "Walking Alone",
                "small_name": "Độc Hành Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Một Bóng (One Shadow)", [("attack_pct", [], 2.0)]),
                    ("Chân Mình (Own Feet)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tự Lực (Self-Reliant)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Độc Hành (Walk Alone)", "Walk Alone", "major",
                             "With no companion attached, your hits deal L5 +15."),
                "minors": [
                    eff("Sói Cô Độc (Lone Wolf)", "Lone Wolf", "minor",
                        "With no companion attached, gain +10% art speed."),
                    eff("Không Ai Cứu (No One to Save)", "No One to Save", "minor",
                        "With no companion attached, at low health unleash a final retaliation strike."),
                ],
            },
            {
                "id": "vo_mon_phai", "name": "Vô Môn Phái", "gloss": "No Sect",
                "small_name": "Tán Tu Khí", "small": [("attack_pct", [], 1.0), ("travel_speed_pct", [], 1.0)],
                "notables": [
                    ("Tán Tu (Rogue Cultivator)", [("attack_pct", [], 2.0)]),
                    ("Đường Tự Do (Free Road)", [("travel_speed_pct", [], 2.0)]),
                    ("Tự Học (Self-Taught)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Tán Tu Chi Đạo (Rogue Cultivator)", "Rogue Cultivator", "major",
                             "With no sect, technique learning is 20% faster and your hits deal +10% damage."),
                "minors": [
                    eff("Đệ Tử Của Không Ai (Nobody's Disciple)", "Nobody's Disciple", "minor",
                        "With no sect, market prices are never raised by sect enmities."),
                    eff("May Kẻ Lang Thang (Wanderer's Luck)", "Wanderer's Luck", "minor",
                        "With no sect, gain +10% fortunate encounters on the road."),
                ],
            },
            {
                "id": "co_tinh", "name": "Cô Tinh", "gloss": "the Lone Star",
                "small_name": "Cô Tinh Khí", "small": [("crit_chance_pct", [], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Sao Lẻ (Lone Star)", [("crit_chance_pct", [], 2.0)]),
                    ("Sáng Một Mình (Bright Alone)", [("crit_damage_pct", [], 2.0)]),
                    ("Sao Sát (Star of Calamity)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Sát Cô Tinh (The Lone Star)", "The Lone Star", "major",
                             "Seasons spent without companion or sect build Loneliness (cap 40): +0.5% crit damage and +0.1 pp crit chance each."),
                "minors": [
                    eff("Mùa Cô Độc (Solitary Season)", "Solitary Season", "minor",
                        "Loneliness accumulates twice as fast during seasons of seclusion."),
                    eff("Sao Xấu Chiếu (Ill-Starred)", "Ill-Starred", "minor",
                        "Your crits deal +15% crit damage against foes backed by allies or companions."),
                ],
            },
            {
                "id": "co_kiem", "name": "Cô Kiếm", "gloss": "the Lone Blade",
                "small_name": "Cô Kiếm Ý", "small": [("artifact_attack_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Một Lưỡi (One Blade)", [("artifact_attack_pct", [], 2.0)]),
                    ("Thép Kết (Bonded Steel)", [("attack_pct", [], 2.0)]),
                    ("Lưỡi Đơn (Edge Alone)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Cô Kiếm (The Lone Blade)", "The Lone Blade", "major",
                             "With exactly one weapon artifact equipped, double its artifact attack bonus (+20 L1)."),
                "minors": [
                    eff("Hành Trang Nhẹ (Light Pack)", "Light Pack", "minor",
                        "With one artifact equipped, unused thần thức bolsters your soul resistance (+10 soul res)."),
                    eff("Kiếm Nhớ (Blade Remembers)", "Blade Remembers", "minor",
                        "Your lone weapon gains +1% attack per defeated cultivator (cap +20%)."),
                ],
            },
            {
                "id": "lanh", "name": "Lạnh", "gloss": "Coldness",
                "small_name": "Lãnh Tâm Khí", "small": [("tam_ma_resist_pct", [], 1.1), ("evade_pct", [], 0.9)],
                "notables": [
                    ("Mắt Lạnh (Cold Eyes)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Xa Cách (Aloof)", [("evade_pct", [], 2.0)]),
                    ("Tâm Không Động (Untouched Heart)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Lãnh Tâm (Cold Heart)", "Cold Heart", "major",
                             "Immune to grief and loss heart demon; fear and charm effects fail against you."),
                "minors": [
                    eff("Thờ Ơ (Indifference)", "Indifference", "minor",
                        "Charmed effects on you are refused."),
                    eff("Ánh Băng (Frost Gaze)", "Frost Gaze", "minor",
                        "The foe's opening burst is blunted (-15% damage taken for the first 3 s)."),
                ],
            },
        ],
        "capstones": [
            cap("doc_hanh", "Thiên Hạ Độc Hành (Alone under Heaven)", "Alone under Heaven", "keystone",
                "Walk Alone rises to L5 +35 and grants +10% max health.",
                "You can never attach a companion or join a sect."),
            cap("co_tinh", "Thiên Sát (Lone Star of Calamity)", "Lone Star of Calamity", "keystone",
                "Loneliness has no cap, granting enduring crit mastery.",
                "Friendly NPC fortune encounters are halved."),
            cap("co_kiem", "Kiếm Ảnh (Blade and Shadow)", "Blade and Shadow", "keystone",
                "The Lone Blade's attack bonus rises to +200% (+40 L1).",
                "You can equip only one artifact of any role (no armour)."),
        ],
    },
    # 4. Hoa Đạo (51-hoa-petals.md) — open
    {
        "id": "hoa_lac",
        "name": "Hoa Đạo",
        "title": "Lạc Hoa",
        "gloss": "Falling Petals — Petals with Intent",
        "summary": "Swirling Petal Rain trigger hits, phase-shifting Intent and Indifference, Fading Bloom buff payouts, and Lingering Scents.",
        "category": "arts",
        "accent": "#F29CB8",
        "req": {},
        "silhouette": "sil_hoa_lac",
        "road_name": "Lạc Hoa Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Kiến Lạc Hoa (Glimpse of Falling Petals)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "evade_pct", "healing_pct", "khi_huyet_pct", "soul_res_pct",
            "stack_duration_pct", "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "huu_y", "name": "Hữu Ý", "gloss": "Petals with Intent",
                "small_name": "Hữu Ý Khí", "small": [("crit_chance_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Cánh Nhắm (Aimed Petal)", [("crit_chance_pct", [], 2.0)]),
                    ("Nhát Duyên (Graceful Cut)", [("attack_pct", [], 2.0)]),
                    ("Viền Hoa (Blossom Edge)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Lạc Hoa Hữu Ý (Falling with Intent)", "Falling with Intent", "major",
                             "For the first 20 s, your crits scatter 3 Petal trigger hits (c_trig 0.15 each)."),
                "minors": [
                    eff("Cánh Đầu (First Petal)", "First Petal", "minor",
                        "Your first art hit each fight crits for certain."),
                    eff("Ý Lộ (Intent Shown)", "Intent Shown", "minor",
                        "Each crit grants +1% crit damage for the fight (cap +20%)."),
                ],
            },
            {
                "id": "luu_thuy", "name": "Lưu Thủy Vô Tình", "gloss": "Water without Intent",
                "small_name": "Lưu Thủy Khí", "small": [("evade_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Dòng Hờ Hững (Indifferent Stream)", [("evade_pct", [], 2.0)]),
                    ("Nước Mát (Cool Water)", [("healing_pct", [], 2.0)]),
                    ("Không Vương (Unattached)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Lưu Thủy Vô Tình (Water Flows On)", "Water Flows On", "major",
                             "After 20 s, gain +10 pp evade and each evade heals 1% of max health."),
                "minors": [
                    eff("Thả Trôi (Let It Go)", "Let It Go", "minor",
                        "After 20 s, gain +20 status resistance as curses slide past you."),
                    eff("Hai Nửa (Two Halves)", "Two Halves", "minor",
                        "With Falling with Intent and Water Flows On, tune the switch time and gain +6% art speed."),
                ],
            },
            {
                "id": "hoa_vu", "name": "Hoa Vũ", "gloss": "Petal Rain",
                "small_name": "Hoa Vũ Khí", "small": [("art_speed_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Bão Cánh (Storm of Petals)", [("art_speed_pct", [], 2.0)]),
                    ("Ngàn Cánh Hoa (Thousand Petals)", [("attack_pct", [], 2.0)]),
                    ("Lưỡi Cánh (Petal Edge)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Hoa Vũ (Petal Rain)", "Petal Rain", "major",
                             "Each art hit scatters Petal trigger hits scaled to its cooldown (c_trig 0.12 each, inside trig_budget)."),
                "minors": [
                    eff("Gió Mang (Wind-Borne)", "Wind-Borne", "minor",
                        "Your Petal art hits apply 1 Wind debuff stack for 4 pulses."),
                    eff("Cánh Có Gai (Thorned Petals)", "Thorned Petals", "minor",
                        "Every 3rd hit applies 1 Bleed stack to the foe."),
                ],
            },
            {
                "id": "tan_hoa", "name": "Tàn Hoa", "gloss": "Fading",
                "small_name": "Tàn Hoa Khí", "small": [("stack_duration_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Héo Chậm (Slow Wilt)", [("stack_duration_pct", [], 2.0)]),
                    ("Màu Cuối (Last Colour)", [("attack_pct", [], 2.0)]),
                    ("Hoa Khô (Dry Bloom)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Tàn Hoa (Fading Bloom)", "Fading Bloom", "major",
                             "When your timed buff batches end or fade, each lost stack charges L5 +1 on your next hit (cap +30)."),
                "minors": [
                    eff("Sắc Lưu (Lingering Colour)", "Lingering Colour", "minor",
                        "Your buff batches last +25% longer before beginning to fade."),
                    eff("Cánh Rơi Nhẹ (Petals Fall Softly)", "Petals Fall Softly", "minor",
                        "When a buff batch ends, restore 1% of max health."),
                ],
            },
            {
                "id": "huong_tan", "name": "Hương Tàn", "gloss": "Lingering Scent",
                "small_name": "Dư Hương Khí", "small": [("status_duration_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Hương Lâu (Long Fragrance)", [("status_duration_pct", [], 2.0)]),
                    ("Khí Ngọt (Sweet Air)", [("healing_pct", [], 2.0)]),
                    ("Dư Hương (After-Scent)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Dư Hương (Lingering Scent)", "Lingering Scent", "major",
                             "Debuffs and curses you apply linger after expiry (+35% status duration and lingering haze)."),
                "minors": [
                    eff("Vết Hương (Faint Trace)", "Faint Trace", "minor",
                        "Your curses last +25% longer (within the 5-pulse clamp)."),
                    eff("Hương Xuân (Scent of Spring)", "Scent of Spring", "minor",
                        "Over-healing lingers as +0.5% max health regeneration for 2 pulses."),
                ],
            },
        ],
        "capstones": [
            cap("hoa_vu", "Hoa Lạc Tri Mỹ (Beautiful Because It Falls)", "Beautiful Because It Falls", "keystone",
                "Petal Rain scatters extra Petal trigger hits on every art firing outside normal cadence.",
                "Your arts' direct hits deal 40% less (L2 -40)."),
            cap("huong_tan", "Hương Bất Tán (Never Quite Gone)", "Never Quite Gone", "keystone",
                "Lingering Scent holds +70% status duration and re-applies fading curses.",
                "Your direct hits deal 15% less (L2 -15) as initial shock softens."),
            cap("tan_hoa", "Tàn Hoa Tối Hậu (The Last Bloom)", "The Last Bloom", "keystone",
                "Fading Bloom's L5 charge loses its cap and stacks freely as buffs decay.",
                "Your newly gained buff stacks start 30% smaller."),
        ],
    },
    # 5. Hoàng Đạo (82-hoang.md) — open
    {
        "id": "hoang",
        "name": "Hoàng Đạo",
        "title": "Nhân Hoàng",
        "gloss": "Sovereignty — Emperor of Men",
        "summary": "Imperial majesty that weakens lesser rivals, pre-fight Decrees, a growing treasury, regional tributes, and the Dragon Throne.",
        "category": "rules",
        "accent": "#E5BD4F",
        "req": {},
        "silhouette": "sil_hoang",
        "road_name": "Hoàng Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Nhân Hoàng (Glimpse of the Emperor)",
        "theme_stats": [
            "artifact_power_pct", "attack_pct", "co_duyen_pct", "dao_tam",
            "defense_pct", "formation_power_pct", "khi_huyet_pct", "khi_van",
            "mission_income_pct", "resist_pct", "status_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "uy_nghiem", "name": "Uy Nghiêm", "gloss": "Authority",
                "small_name": "Long Uy Khí", "small": [("status_resist_pct", [], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Long Uy (Imperial Bearing)", [("status_resist_pct", [], 2.0)]),
                    ("Long Bào (Dragon Robe)", [("defense_pct", [], 2.0)]),
                    ("Thiên Mệnh Đế (Mandate)", [("khi_van", [], 2.0)]),
                ],
                "major": eff("Đế Uy (Imperial Majesty)", "Imperial Majesty", "major",
                             "Foes of lesser renown deal 10% dampened damage to you and suffer Slowed Time for the first 10 s."),
                "minors": [
                    eff("Quỳ Xuống (Bow Before Me)", "Bow Before Me", "minor",
                        "The foe's first hit each fight is dampened by 30%."),
                    eff("Vương Miện Không Cúi (Unbending Crown)", "Unbending Crown", "minor",
                        "Fear and charm effects on you are refused."),
                ],
            },
            {
                "id": "quoc_kho", "name": "Quốc Khố", "gloss": "the Treasury",
                "small_name": "Quốc Khố Ý", "small": [("mission_income_pct", [], 1.2), ("co_duyen_pct", [], 0.8)],
                "notables": [
                    ("Kho Đầy (Full Coffers)", [("mission_income_pct", [], 2.0)]),
                    ("Sổ Thuế (Tax Roll)", [("co_duyen_pct", [], 2.0)]),
                    ("Kho Lúa (Granary)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Quốc Khố (The Treasury)", "The Treasury", "major",
                             "Collect 10% of earned spirit stones into a personal treasury growing 5% a year."),
                "minors": [
                    eff("Tín Dụng Hoàng Gia (Royal Credit)", "Royal Credit", "minor",
                        "Shops extend credit to you up to a full season's income."),
                    eff("Chi Để Trị (Spend to Rule)", "Spend to Rule", "minor",
                        "Spending treasury funds before a fight grants L4 +12."),
                ],
            },
            {
                "id": "thanh_chi", "name": "Thánh Chỉ", "gloss": "Decrees",
                "small_name": "Chiếu Chỉ Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Chiếu Chỉ (Edict)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Ngọc Tỷ (Imperial Seal)", [("attack_pct", [], 2.0)]),
                    ("Sứ Giả (Herald)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff("Thánh Chỉ (Decree)", "Decree", "major",
                             "At fight start issue an Imperial Decree: slow the foe (3 Slowed Time) and delay its opening art by 1.5 s."),
                "minors": [
                    eff("Chiếu Nhanh (Quick Decree)", "Quick Decree", "minor",
                        "Your Decrees fire even in ambushes and apply Withering at fight start."),
                    eff("Chiếu Dài (Long Decree)", "Long Decree", "minor",
                        "Your Decrees endure longer (+25% curse duration)."),
                ],
            },
            {
                "id": "cong_pham", "name": "Cống Phẩm", "gloss": "Tribute",
                "small_name": "Cống Phẩm Ý", "small": [("mission_income_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Lễ Vật Chư Hầu (Vassal Gifts)", [("mission_income_pct", [], 2.0)]),
                    ("Cống Phẩm Quý (Rare Tribute)", [("co_duyen_pct", [], 2.0)]),
                    ("Cống Ngọc (Jade Tribute)", [("artifact_power_pct", [], 2.0)]),
                ],
                "major": eff("Thu Cống (Receive Tribute)", "Receive Tribute", "major",
                             "Each region where you hold supremacy sends an annual tribute item."),
                "minors": [
                    eff("Cống Nhỏ (Lesser Tribute)", "Lesser Tribute", "minor",
                        "Protected villages deliver spirit herbs each season."),
                    eff("Cống Thuật (Tribute of Arts)", "Tribute of Arts", "minor",
                        "Once per realm, regional tribute includes a rare technique scroll."),
                ],
            },
            {
                "id": "long_y", "name": "Long Ỷ", "gloss": "the Throne",
                "small_name": "Long Ỷ Khí", "small": [("formation_power_pct", [], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Ngai Rồng (Dragon Throne)", [("formation_power_pct", [], 2.0)]),
                    ("Tường Cung (Palace Walls)", [("defense_pct", [], 2.0)]),
                    ("Trận Ngự Lâm (Imperial Guard Array)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Ngự Tọa (The Seat of Power)", "The Seat of Power", "major",
                             "At your seat of power, damage taken is dampened by 25%."),
                "minors": [
                    eff("Trận Cung (Palace Array)", "Palace Array", "minor",
                        "Formations guarding your seat require zero upkeep."),
                    eff("Thiết Triều (Audience)", "Audience", "minor",
                        "Travelling NPCs visit your seat bearing trade and quest offers."),
                ],
            },
        ],
        "capstones": [
            cap("uy_nghiem", "Phổ Thiên Chi Hạ (All under Heaven)", "All under Heaven", "keystone",
                "Imperial Majesty dampens all same-realm foes by 20% regardless of renown.",
                "Higher-realm foes deal 15% more damage to you (you refuse to bow)."),
            cap("thanh_chi", "Thiên Tử (Son of Heaven)", "Son of Heaven", "keystone",
                "Issue two Decrees at once, opening fights with Slowed Time, Withering, and Exposed.",
                "Every defeat forfeits 20% of your treasury."),
        ],
    },
    # 6. Kiếp Đạo (87-kiep.md) — open
    {
        "id": "kiep",
        "name": "Kiếp Đạo",
        "title": "Độ Kiếp",
        "gloss": "Calamity — Crossing the Calamity",
        "summary": "Self-imposed combat Trials, high-stakes breakthrough gambles, permanent Calamity Marks, and Calamity Qi forged from surviving disasters.",
        "category": "heaven",
        "accent": "#C46BD6",
        "req": {},
        "silhouette": "sil_kiep",
        "road_name": "Độ Kiếp Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Kiến Độ Kiếp (Glimpse of Calamity)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "dao_tam", "health_regen_pct",
            "khi_huyet_pct", "ngo_tinh", "resist_pct", "status_resist_pct",
            "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tu_chuoc", "name": "Tự Chuốc", "gloss": "Courting Disaster",
                "small_name": "Tự Chuốc Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Liều (Reckless)", [("attack_pct", [], 2.0)]),
                    ("Thần Kinh Thép (Iron Nerve)", [("khi_huyet_pct", [], 2.0)]),
                    ("Thách (Dare)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Tự Chuốc Họa (Court Disaster)", "Court Disaster", "major",
                             "Take up to 3 pre-fight Trials; winning against equal or higher realm earns permanent Calamity Marks."),
                "minors": [
                    eff("Thử Nhẹ (Easy Trial)", "Easy Trial", "minor",
                        "Your first Trial handicap each fight is half as harsh."),
                    eff("Tâm Dũng (Brave Heart)", "Brave Heart", "minor",
                        "Fighting under self-imposed Trials grants L5 +16."),
                ],
            },
            {
                "id": "hiem_pha", "name": "Hiểm Phá", "gloss": "Risky Breakthroughs",
                "small_name": "Hiểm Phá Ý", "small": [("tam_ma_resist_pct", [], 1.1), ("dao_tam", [], 0.9)],
                "notables": [
                    ("Tâm Thép (Steel Mind)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Kinh Mạch Sạch (Clean Channels)", [("dao_tam", [], 2.0)]),
                    ("Nhảy Vọt (Leap)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Được Ăn Cả Ngã Về Không (All or Nothing)", "All or Nothing", "major",
                             "Gamble on a breakthrough at -10 pp chance to claim 3 bonus skill points on success."),
                "minors": [
                    eff("Ngã Nhẹ (Fall Softly)", "Fall Softly", "minor",
                        "Failed breakthroughs cost 25% less lifespan."),
                    eff("Thử Lại Sớm (Try Again Sooner)", "Try Again Sooner", "minor",
                        "Cooldown after a failed breakthrough is 30% shorter."),
                ],
            },
            {
                "id": "kiep_hau", "name": "Kiếp Hậu", "gloss": "After the Calamity",
                "small_name": "Kiếp Hậu Khí", "small": [("health_regen_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Mô Sẹo (Scar Tissue)", [("status_resist_pct", [], 2.0)]),
                    ("Hồi Phục (Recovered)", [("health_regen_pct", [], 2.0)]),
                    ("Khó Khăn Mới Có (Hard-Won)", [("attack_pct", [], 2.0)]),
                ],
                "major": eff("Đại Nạn Bất Tử (What Does Not Kill)", "What Does Not Kill", "major",
                             "Winning a fight below 10% health against an equal or higher realm foe grants a permanent Calamity Mark."),
                "minors": [
                    eff("Sau Bão (Aftermath Calm)", "Aftermath Calm", "minor",
                        "After surviving a tribulation, gain a season of +10% cultivation speed."),
                    eff("Bài Học (Lessons)", "Lessons", "minor",
                        "After surviving a defeat, deal +15% damage in your rematch against that foe."),
                ],
            },
            {
                "id": "kiep_khi", "name": "Kiếp Khí", "gloss": "Calamity Qi",
                "small_name": "Kiếp Lôi Khí", "small": [("resist_pct", ["lightning"], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Ăn Bão (Storm-Fed)", [("resist_pct", ["lightning"], 2.0)]),
                    ("Khí Tai Ương (Disaster Qi)", [("attack_pct", [], 2.0)]),
                    ("Gió Độc (Ill Wind)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Kiếp Khí (Calamity Qi)", "Calamity Qi", "major",
                             "Surviving near-death (<25% HP), Down refusals, or tribulation waves grants Calamity stacks (cap 9): -4% art cost and L5 +5 each."),
                "minors": [
                    eff("Uống Sét Kiếp (Tribulation Drinker)", "Tribulation Drinker", "minor",
                        "In a tribulation fight, each lightning hit survived refills 5% max linh lực."),
                    eff("Hộ Tai (Disaster Ward)", "Disaster Ward", "minor",
                        "At 5+ Calamity stacks, gain +25 status resistance."),
                ],
            },
            {
                "id": "van_kiep", "name": "Vạn Kiếp", "gloss": "Ten Thousand Trials",
                "small_name": "Vạn Kiếp Cốt", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Hồn Dày Dạn (Weathered Soul)", [("khi_huyet_pct", [], 2.0)]),
                    ("Rèn Bởi Kiếp (Tempered by Trials)", [("attack_pct", [], 2.0)]),
                    ("Chưa Gãy (Unbroken)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Kiếp Bất Ma (Ten Thousand Trials)", "Ten Thousand Trials", "major",
                             "Calamity Marks cap rises to 60; at 30+ Marks gain broad all-damage resistance (+12 resist)."),
                "minors": [
                    eff("Dấu Sống Sót (Mark of Survival)", "Mark of Survival", "minor",
                        "Each tribulation survived grants 2 Calamity Marks instead of 1."),
                    eff("Nhớ Kiếp (Trial Memory)", "Trial Memory", "minor",
                        "Calamity Marks are never lost when a breakthrough fails."),
                ],
            },
        ],
        "capstones": [
            cap("van_kiep", "Kiếp Kiếp Tăng Cường (Every Calamity Makes You Stronger)", "Every Calamity Makes You Stronger", "keystone",
                "Calamity Marks grant +0.5% damage each (modeled as L2 +15 when battle-scarred).",
                "You lose 6 Calamity Marks for each fight you lose."),
            cap("tu_chuoc", "Nhập Kiếp (Walk Into the Storm)", "Walk Into the Storm", "keystone",
                "Take up to 5 Trials per fight for L5 +30 and rapid Calamity Mark growth.",
                "You must accept at least 1 Trial in every foreseen fight."),
            cap("hiem_pha", "Thiên Đổ (Heaven's Gambler)", "Heaven's Gambler", "keystone",
                "All or Nothing rewards 5 free skill points on breakthrough success.",
                "A failed Gamble costs 10% of your Calamity Marks."),
            cap("kiep_khi", "Kiếp Thân (Calamity Incarnate)", "Calamity Incarnate", "keystone",
                "Every Calamity Qi event grants 2 stacks and raises the stack cap to 18.",
                "Your max health is 25% lower."),
        ],
    },
    # 7. Liên Đạo (37-lien.md) — open
    {
        "id": "lien",
        "name": "Liên Đạo",
        "title": "Thanh Liên",
        "gloss": "Lotus — Blue Lotus",
        "summary": "Cleansing debuffs into L5 power, a patient Lotus Throne ward of petals, stored Lotus Seed heals, and calming lotus scent.",
        "category": "defense",
        "accent": "#5CC9C2",
        "req": {},
        "silhouette": "sil_lien",
        "road_name": "Thanh Liên Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Thanh Liên (Glimpse of the Blue Lotus)",
        "theme_stats": [
            "attack_pct", "cast_ward_duration_pct", "defense_pct", "healing_pct",
            "health_regen_pct", "khi_huyet_pct", "resist_pct", "soul_res_pct",
            "status_resist_pct", "tam_ma_resist_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "xuat_bun", "name": "Xuất Bùn", "gloss": "Out of the Mud",
                "small_name": "Xuất Bùn Khí", "small": [("status_resist_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thân Sạch (Clean Stem)", [("status_resist_pct", [], 2.0)]),
                    ("Vươn Lên (Rise Up)", [("attack_pct", [], 2.0)]),
                    ("Không Vấy (Unstained)", [("resist_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Xuất Ứ Nê Nhi Bất Nhiễm (Out of the Mud)", "Out of the Mud", "major",
                             "Each cleanse event grants L5 +4 for 10 s (stacking up to +40)."),
                "minors": [
                    eff("Bất Nhiễm (Untouched)", "Untouched", "minor",
                        "Each cleanse you perform removes 1 additional debuff stack."),
                    eff("Nở Trong Bùn (Bloom in Dirt)", "Bloom in Dirt", "minor",
                        "While you carry 3+ distinct statuses, your health regeneration is 50% higher."),
                ],
            },
            {
                "id": "tinh_thuy", "name": "Tịnh Thủy", "gloss": "Pure Water",
                "small_name": "Tịnh Thủy Khí", "small": [("healing_pct", [], 1.1), ("status_resist_pct", [], 0.9)],
                "notables": [
                    ("Suối Tịnh (Pure Spring)", [("healing_pct", [], 2.0)]),
                    ("Ao Trong (Clear Pond)", [("status_resist_pct", [], 2.0)]),
                    ("Rửa Sạch (Wash Clean)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Tịnh Thủy (Pure Water)", "Pure Water", "major",
                             "Every 8 s, automatically cleanse up to 15 debuff stacks from yourself."),
                "minors": [
                    eff("Trị Tịnh (Purifying Heal)", "Purifying Heal", "minor",
                        "Heals restoring 5%+ max health also cleanse 2 debuff stacks."),
                    eff("Hơi Sạch (Clean Breath)", "Clean Breath", "minor",
                        "Immune to Stagnation dampening your recovery."),
                ],
            },
            {
                "id": "lien_dai", "name": "Liên Đài", "gloss": "the Lotus Throne",
                "small_name": "Liên Đài Khí", "small": [("defense_pct", [], 1.0), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Đài Ngàn Cánh (Thousand-Petal Seat)", [("defense_pct", [], 2.0)]),
                    ("Hộ Sen (Lotus Ward)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Đài Nổi (Floating Throne)", [("defense_pct", [], 1.0), ("cast_ward_duration_pct", [], 1.0)]),
                ],
                "major": eff("Liên Đài (Lotus Throne)", "Lotus Throne", "major",
                             "Each pulse untouched grows 1 Lotus Petal (cap 9), growing ward shields each pulse; direct health hits shed 2 Petals."),
                "minors": [
                    eff("Cánh Nở (Opening Petals)", "Opening Petals", "minor",
                        "Start each fight with 3 Lotus Throne Petals already open."),
                    eff("Nụ Khép (Closed Bud)", "Closed Bud", "minor",
                        "At 9 Lotus Petals, gain +25 status resistance."),
                ],
            },
            {
                "id": "lien_tu", "name": "Liên Tử", "gloss": "Lotus Seeds",
                "small_name": "Liên Tử Khí", "small": [("health_regen_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Gương Sen (Seed Pod)", [("healing_pct", [], 2.0)]),
                    ("Tim Sen (Lotus Heart)", [("health_regen_pct", [], 2.0)]),
                    ("Hạt Xanh (Green Seed)", [("healing_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": eff("Liên Tử (Lotus Seeds)", "Lotus Seeds", "major",
                             "Every 6 s grow 1 Seed (cap 5); dropping below 35% health eats a Seed to heal 12% max health (up to 3 per fight)."),
                "minors": [
                    eff("Hạt Sẵn (Seed Ready)", "Seed Ready", "minor",
                        "Start each fight with 1 Lotus Seed ready."),
                    eff("Tâm Đắng (Bitter Heart)", "Bitter Heart", "minor",
                        "Eating a Lotus Seed also cleanses 3 debuff stacks."),
                ],
            },
            {
                "id": "huong_lien", "name": "Hương Liên", "gloss": "Lotus Scent",
                "small_name": "Hương Liên Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Hương Thoảng (Faint Scent)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Nước Lặng (Calm Water)", [("status_resist_pct", [], 2.0)]),
                    ("Nhang Sen (Incense of Lotus)", [("tam_ma_resist_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": eff("Hương Định Tâm (Calming Scent)", "Calming Scent", "major",
                             "Every 3 s, apply 1 Slowed Time stack to the foe to calm its tempo."),
                "minors": [
                    eff("Chiến Tâm Thanh (Clear Mind in Battle)", "Clear Mind in Battle", "minor",
                        "Heart demon gained from fights is 30% lower."),
                    eff("Xoa Dịu (Soothing)", "Soothing", "minor",
                        "Fear and charm effects cannot take hold on you."),
                ],
            },
        ],
        "capstones": [
            cap("xuat_bun", "Xuất Nê Bất Nhiễm (Untouched by the Mud)", "Untouched by the Mud", "keystone",
                "Cleanse 3 debuff stacks every pulse automatically, feeding Out of the Mud.",
                "Your hits deal 25% less (L2 -25)."),
            cap("lien_dai", "Thanh Liên Bảo Tọa (Blue Lotus Throne)", "Blue Lotus Throne", "keystone",
                "Lotus Throne grows 2 Petals per untouched pulse up to cap 15.",
                "Your arts cost 20% more linh lực."),
            cap("lien_tu", "Liên Tử Tái Sinh (Seed of Rebirth)", "Seed of Rebirth", "keystone",
                "At the Down step, consume all grown Seeds to refuse Down and heal 12% per Seed.",
                "Lotus Seeds grow slower (every 9 s instead of 6 s)."),
            cap("huong_lien", "Liên Tâm (Heart of the Lotus)", "Heart of the Lotus", "keystone",
                "Immune to heart demon in fights and gain +40 status resistance.",
                "Your hits deal 15% less (L2 -15)."),
        ],
    },
    # 8. Phệ Đạo (60-phe.md) — open
    {
        "id": "phe",
        "name": "Phệ Đạo",
        "title": "Thôn Thiên",
        "gloss": "Devouring — Swallowing Heaven",
        "summary": "Linh lực drains that starve enemy wards, starve-and-gorge Hunger bursts, pill toxicity turned to fuel, and soul-devouring maws.",
        "category": "rules",
        "accent": "#A84B78",
        "req": {},
        "silhouette": "sil_phe",
        "road_name": "Thôn Thiên Lộ",
        "road_spec": [("linh_luc_regen_pct", [], 2.0)],
        "start_name": "Kiến Thôn Thiên (Glimpse of Devouring)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "dan_doc_resist_pct", "healing_pct",
            "health_regen_pct", "khi_huyet_pct", "linh_luc_on_crit_pct", "linh_luc_pct",
            "linh_luc_regen_pct", "pill_effect_pct", "resist_pen_pct", "soul_res_pct",
            "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "thon", "name": "Thôn", "gloss": "Swallow",
                "small_name": "Thôn Phệ Khí", "small": [("linh_luc_regen_pct", [], 1.0), ("attack_pct", ["force"], 1.0)],
                "notables": [
                    ("Họng Mở (Open Throat)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Nuốt Ực (Gulp)", [("attack_pct", ["force"], 2.0)]),
                    ("Hít Vào (Inhale)", [("resist_pen_pct", ["force"], 2.0)]),
                ],
                "major": eff("Thôn Thiên (Swallow Heaven)", "Swallow Heaven", "major",
                             "Your Force hits siphon 1.5% of the foe's max linh lực directly to you (once per pulse)."),
                "minors": [
                    eff("Nhấp (Sip)", "Sip", "minor",
                        "Hits on a foe above 80% linh lực burn an extra 1% of its max linh lực to you."),
                    eff("Sũng Nước Phệ (Waterlogged Prey)", "Waterlogged Prey", "minor",
                        "A target at 0 linh lực takes L5 +15 from your hits."),
                ],
            },
            {
                "id": "hoa", "name": "Hóa", "gloss": "Digest",
                "small_name": "Tiêu Hóa Khí", "small": [("linh_luc_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Dạ Sắt (Iron Stomach)", [("linh_luc_pct", [], 2.0)]),
                    ("Tiêu Chậm (Slow Digest)", [("khi_huyet_pct", [], 2.0)]),
                    ("Bột Xương (Bone Meal)", [("linh_luc_on_crit_pct", [], 1.0), ("health_regen_pct", [], 1.0)]),
                ],
                "major": eff("Tiêu Hóa (Digest)", "Digest", "major",
                             "Each equal-or-higher cultivator defeated permanently grants +1% to your highest core stat (cap +10% per realm)."),
                "minors": [
                    eff("Dư Vị (Aftertaste)", "Aftertaste", "minor",
                        "For the first 10 s of a fight, your linh lực regeneration gains +0.01/s."),
                    eff("Ăn Nội Đan (Eat the Core)", "Eat the Core", "minor",
                        "Beast cores consumed yield 25% more nourishment."),
                ],
            },
            {
                "id": "doi", "name": "Đói", "gloss": "Hunger",
                "small_name": "Cơn Đói Khí", "small": [("attack_pct", [], 1.2), ("healing_pct", [], 0.8)],
                "notables": [
                    ("Gặm (Gnawing)", [("attack_pct", [], 2.0)]),
                    ("Thèm Khát (Ravenous)", [("healing_pct", [], 2.0)]),
                    ("Cơn Thèm (Craving)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Cơn Đói (Hunger)", "Hunger", "major",
                             "Each pulse without landing an art hit builds 1 Hunger (cap 15); your next art hit spends it for L5 +4 and +1% health leech each."),
                "minors": [
                    eff("Đói Lả (Starved)", "Starved", "minor",
                        "While your linh lực is below 30%, gain +8% health leech."),
                    eff("Ăn Cuồng (Feeding Frenzy)", "Feeding Frenzy", "minor",
                        "After spending 8+ Hunger, gain L5 +15 for 4 s."),
                ],
            },
            {
                "id": "nuot_dan", "name": "Nuốt Đan", "gloss": "Consume Pills",
                "small_name": "Độc Đan Khí", "small": [("pill_effect_pct", [], 1.0), ("dan_doc_resist_pct", [], 1.0)],
                "notables": [
                    ("Tham Đan (Pill Glutton)", [("pill_effect_pct", [], 2.0)]),
                    ("Bụng Chì (Lead Belly)", [("dan_doc_resist_pct", [], 2.0)]),
                    ("Rễ Đắng (Bitter Root)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Độc Là Thực (Poison Is Food)", "Poison Is Food", "major",
                             "Turn accumulated pill toxicity into combat L5 (up to +25 L5) while keeping the toxins inside."),
                "minors": [
                    eff("Quen Liều (Overdose Tolerance)", "Overdose Tolerance", "minor",
                        "Your pill toxicity penalty threshold rises by 15%."),
                    eff("Nhai Bã (Chew the Dregs)", "Chew the Dregs", "minor",
                        "Failed pills you brew can still be eaten for half effect."),
                ],
            },
            {
                "id": "hac_khau", "name": "Hắc Khẩu", "gloss": "the Maw",
                "small_name": "Hắc Khẩu Khí", "small": [("than_thuc_pct", [], 1.0), ("attack_pct", ["soul"], 1.0)],
                "notables": [
                    ("Miệng Đen (Black Mouth)", [("than_thuc_pct", [], 2.0)]),
                    ("Răng Hồn (Soul Teeth)", [("attack_pct", ["soul"], 2.0)]),
                    ("Họng Ma (Ghost Gullet)", [("than_thuc_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                ],
                "major": eff("Phệ Hồn (Devour Soul)", "Devour Soul", "major",
                             "Each soul hit erodes the foe's soul resistance by -3 (stacking up to -24) and strengthens your soul strikes."),
                "minors": [
                    eff("Ợ Hồn (Soul Belch)", "Soul Belch", "minor",
                        "After 4+ soul hits landed, gain +12% art speed."),
                    eff("Vị Sợ (Taste of Fear)", "Taste of Fear", "minor",
                        "Every 3rd soul hit applies 1 Slackened Soul stack."),
                ],
            },
        ],
        "capstones": [
            cap("doi", "Vạn Vật Giai Thực (Everything Is Food)", "Everything Is Food", "keystone",
                "Gain +15% health leech on all attacks as every wound feeds you.",
                "You cannot regenerate health or receive external heals (-100% healing taken)."),
            cap("thon", "Thôn Thiên Đại Pháp (Swallowing Heaven)", "Swallowing Heaven", "keystone",
                "When the foe falls below 10% linh lực, bypass 40% of its ward shields and drain its remaining reserves.",
                "Your own wards bill 30% more linh lực."),
            cap("doi", "Cơ Bất Tận (Bottomless Hunger)", "Bottomless Hunger", "keystone",
                "Hunger's cap rises from 15 to 25 for massive gorge bursts.",
                "While Hunger exceeds 10, your health regeneration is dampened by 75%."),
            cap("nuot_dan", "Độc Thánh Tạng (The Poison Saint's Gut)", "The Poison Saint's Gut", "keystone",
                "Pill toxicity ceases to harm you and Poison Is Food surges to L5 +45.",
                "Your max health and max linh lực are 25% lower from carrying raw toxins."),
        ],
    },
]


WAYS.extend([
    # 9. Quỷ Đạo (32-quy.md) — open
    {
        "id": "quy",
        "name": "Quỷ Đạo",
        "title": "U Minh",
        "gloss": "Ghosts — the Netherworld",
        "summary": "Soul-striking ghost companions, Possession that turns enemy arts on themselves, lingering Haunts, Ghost Fire, and the Ghost Gate.",
        "category": "soul",
        "accent": "#5EA6B0",
        "req": {},
        "silhouette": "sil_quy",
        "road_name": "U Minh Lộ",
        "road_spec": [("attack_pct", ["soul"], 2.0)],
        "start_name": "Kiến U Minh (Glimpse of the Netherworld)",
        "theme_stats": [
            "attack_pct", "companion_power_pct", "companion_speed_pct", "evade_pct",
            "healing_pct", "soul_res_pct", "status_duration_pct", "status_resist_pct",
            "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "quy_boc", "name": "Quỷ Bộc", "gloss": "Ghost Servants",
                "small_name": "Quỷ Bộc Khí", "small": [("companion_power_pct", [], 1.1), ("than_thuc_pct", [], 0.9)],
                "notables": [
                    ("Quỷ Trói (Bound Ghost)", [("companion_power_pct", [], 2.0)]),
                    ("Gia Nhân Đêm (Night Retainer)", [("companion_power_pct", [], 1.0), ("soul_res_pct", [], 1.0)]),
                    ("Xích Mộ (Grave Leash)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Quỷ Bộc (Ghost Servant)", "Ghost Servant", "major",
                             "Bind a ghost companion whose attacks strike as Soul blows bypassing standard wards."),
                "minors": [
                    eff("Bộc Bất An (Restless Servant)", "Restless Servant", "minor",
                        "Your companion launches into combat early (+15% companion speed)."),
                    eff("Hàn Thủ (Chill Touch)", "Chill Touch", "minor",
                        "Every 4th companion hit applies 1 Slackened Soul stack."),
                ],
            },
            {
                "id": "nhap_xac", "name": "Nhập Xác", "gloss": "Possession",
                "small_name": "Nhập Xác Khí", "small": [("attack_pct", ["soul"], 1.1), ("status_duration_pct", [], 0.9)],
                "notables": [
                    ("Cưỡi Xác (Ride the Flesh)", [("attack_pct", ["soul"], 2.0)]),
                    ("Lẻn Vào (Slip Inside)", [("status_duration_pct", [], 2.0)]),
                    ("Dây Rối Quỷ (Puppet Strings)", [("attack_pct", ["soul"], 1.0), ("status_duration_pct", ["curse"], 1.0)]),
                ],
                "major": eff("Nhập (Possess)", "Possess", "major",
                             "Your soul hits Possess the foe (8 s cooldown), reflecting 30% of its next strike back upon itself."),
                "minors": [
                    eff("Ám Ảnh (Lingering Presence)", "Lingering Presence", "minor",
                        "Possessed foes suffer +25% longer curse duration."),
                    eff("Rối Vụng (Puppet's Fumble)", "Puppet's Fumble", "minor",
                        "When you land a soul hit, apply Heavy Breath so the foe's arts cost 25% more."),
                ],
            },
            {
                "id": "oan_hon", "name": "Oán Hồn", "gloss": "Haunting",
                "small_name": "Oán Hồn Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Oán (Grudge)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Than Khóc (Wailing)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Oán Đen (Black Grudge)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Ám Hồn (Haunt)", "Haunt", "major",
                             "A defeat leaves a haunting curse on the victor: -5% fortune for a year and opening health drain."),
                "minors": [
                    eff("Rủa Kẻ Giết (Curse on the Killer)", "Curse on the Killer", "minor",
                        "Curses you apply resist cleansing (curse_fast)."),
                    eff("Tiếng Than (Ghostly Wail)", "Ghostly Wail", "minor",
                        "When you fall below 30% health, inflict Withering on the foe (once per fight)."),
                ],
            },
            {
                "id": "quy_hoa", "name": "Quỷ Hỏa", "gloss": "Ghost Fire",
                "small_name": "Quỷ Hỏa Khí", "small": [("attack_pct", ["soul"], 1.1), ("soul_res_pct", [], 0.9)],
                "notables": [
                    ("Ma Trơi (Will-o'-Wisp)", [("attack_pct", ["soul"], 2.0)]),
                    ("Lửa Xanh (Blue Flame)", [("attack_pct", ["soul"], 1.0), ("attack_pct", ["fire"], 1.0)]),
                    ("Lửa Lạnh (Cold Fire)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Quỷ Hỏa (Ghost Fire)", "Ghost Fire", "major",
                             "Your soul hits kindle Ghost Fire, searing the target with follow-up soul pulses (once per 3 s)."),
                "minors": [
                    eff("Ánh Lạnh (Cold Glow)", "Cold Glow", "minor",
                        "After landing a soul hit, gain +10 soul resistance for 4 s."),
                    eff("Ma Trơi Dụ (Will-o'-Wisp Lure)", "Will-o'-Wisp Lure", "minor",
                        "Your soul hits apply Off Guard for 1 pulse, stripping enemy evade."),
                ],
            },
            {
                "id": "quy_mon", "name": "Quỷ Môn", "gloss": "the Ghost Gate",
                "small_name": "Quỷ Môn Khí", "small": [("evade_pct", [], 1.0), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Mở Cửa (Open Gate)", [("companion_power_pct", [], 2.0)]),
                    ("Giữ Cửa (Gatekeeper)", [("evade_pct", [], 2.0)]),
                    ("Tháng Bảy (Seventh Month)", [("x_soul", [], 2.0)]),
                ],
                "major": eff("Khai Quỷ Môn (Open the Ghost Gate)", "Open the Ghost Gate", "major",
                             "Every 5 s a wandering spirit emerges from the Ghost Gate to deal a soul trigger strike (c_trig 0.35)."),
                "minors": [
                    eff("Tháng Cô Hồn (Ghost Month)", "Ghost Month", "minor",
                        "During the seventh month, your soul attacks gain +15% power."),
                    eff("Đóng Cửa (Shut the Gate)", "Shut the Gate", "minor",
                        "Soul damage you take is dampened by 15%."),
                ],
            },
        ],
        "capstones": [
            cap("quy_boc", "Quỷ Binh (The Dead Fight for You)", "The Dead Fight for You", "enabler",
                "Your ghost companion's power share rises (+30% companion power) and its strikes trigger Possession.",
                "You cannot slot soul arts yourself."),
            cap("quy_hoa", "U Minh (Netherworld)", "Netherworld", "keystone",
                "Ghost Gate and companion strikes kindle Ghost Fire freely (+25% x_soul).",
                "Your non-soul hits deal 30% less (L2 -30)."),
            cap("nhap_xac", "Hồn Khôi (Puppet of the Dead)", "Puppet of the Dead", "keystone",
                "Possession reflects 60% of enemy strikes back onto the attacker.",
                "Possession's reapply lockout lengthens to 12 s."),
            cap("oan_hon", "Oán Bất Tán (Undying Grudge)", "Undying Grudge", "keystone",
                "Haunt triggers even on flight or draw and drains 2% max health; at Down unleash a final soul curse.",
                "Your max health is 25% lower."),
        ],
    },
    # 10. Tâm Đạo (40-tam.md) — open
    {
        "id": "tam",
        "name": "Tâm Đạo",
        "title": "Vấn Tâm",
        "gloss": "The Heart — Questioning the Heart",
        "summary": "Turning heart-demon trials into permanent strength, forging an unshakable Dao Heart, seclusion clarity, and iron combat resolve.",
        "category": "life",
        "accent": "#E0B88A",
        "req": {},
        "silhouette": "sil_tam",
        "road_name": "Vấn Tâm Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Kiến Vấn Tâm (Glimpse of the Heart)",
        "theme_stats": [
            "accuracy_pct", "cultivation_speed_pct", "dao_tam", "health_regen_pct",
            "khi_huyet_pct", "ngo_tinh", "soul_res_pct", "status_resist_pct",
            "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tam_ma", "name": "Tâm Ma", "gloss": "Heart Demons",
                "small_name": "Vấn Ma Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Đối Diện Bóng (Face the Shadow)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Tự Biết (Know Thyself)", [("soul_res_pct", [], 2.0)]),
                    ("Kẻ Thuần Ma (Demon Tamer)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Chuyển Ma (Turn the Demon)", "Turn the Demon", "major",
                             "Fight your mirror heart demon directly to strip 30 heart demon and claim a permanent Turned Demon bonus (cap 10)."),
                "minors": [
                    eff("Biết Ma Mình (Know Your Demon)", "Know Your Demon", "minor",
                        "Reveal your exact heart demon count and upcoming trial thresholds."),
                    eff("Ma Dạy (Demon's Lesson)", "Demon's Lesson", "minor",
                        "Each Turned Demon grants +2% comprehension."),
                ],
            },
            {
                "id": "dao_tam", "name": "Đạo Tâm", "gloss": "the Dao Heart",
                "small_name": "Đạo Tâm Ý", "small": [("status_resist_pct", [], 1.0), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Tâm Vững (Firm Heart)", [("status_resist_pct", [], 2.0)]),
                    ("Tâm Thật (True Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Bất Động Tâm (Unshakable)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Đạo Tâm Kiên Cố (Dao Heart)", "Dao Heart", "major",
                             "Your Dao Heart strengthens breakthrough demon checks and adds +15 soul resistance in battle."),
                "minors": [
                    eff("Tâm Ổn (Steady Heart)", "Steady Heart", "minor",
                        "No single event can raise your heart demon by more than 10."),
                    eff("Hộ Tâm (Heart Ward)", "Heart Ward", "minor",
                        "While your Dao Heart holds steady, Charmed effects are refused."),
                ],
            },
            {
                "id": "tu_van", "name": "Tự Vấn", "gloss": "Self-Questioning",
                "small_name": "Tự Vấn Ý", "small": [("ngo_tinh", [], 1.1), ("than_thuc_pct", [], 0.9)],
                "notables": [
                    ("Hỏi Lại (Ask Again)", [("ngo_tinh", [], 2.0)]),
                    ("Nhìn Vào (Look Within)", [("than_thuc_pct", [], 2.0)]),
                    ("Gương Thật (Honest Mirror)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Vấn Tâm (Question the Heart)", "Question the Heart", "major",
                             "Once per season in seclusion, reflect on past choices for a seasonal comprehension, speed, or breakthrough boon."),
                "minors": [
                    eff("Giải Nghi (Clear Doubts)", "Clear Doubts", "minor",
                        "Gain +5% comprehension while your heart demon stays below 20."),
                    eff("Câu Hỏi Đúng (Right Question)", "Right Question", "minor",
                        "Question the Heart unlocks a fourth enlightened answer."),
                ],
            },
            {
                "id": "kien_dinh", "name": "Kiên Định", "gloss": "Resolve",
                "small_name": "Kiên Định Khí", "small": [("status_resist_pct", [], 1.1), ("khi_huyet_pct", [], 0.9)],
                "notables": [
                    ("Ý Sắt (Iron Resolve)", [("status_resist_pct", [], 2.0)]),
                    ("Đứng Vững (Stand Firm)", [("khi_huyet_pct", [], 2.0)]),
                    ("Ý Sống (Will to Live)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Kiên Định (Resolve)", "Resolve", "major",
                             "Above 50% health gain +15 status resistance and steady cleansing; below 50% health gain +25 status resistance."),
                "minors": [
                    eff("Không Nao Núng (Unwavering)", "Unwavering", "minor",
                        "Reflect and refuse the first curse directed at you each fight."),
                    eff("Kiên Định Được Thưởng (Resolve Rewarded)", "Resolve Rewarded", "minor",
                        "Winning a fight while bearing 3+ curses grants +1 permanent Dao Heart."),
                ],
            },
            {
                "id": "minh_ngo", "name": "Minh Ngộ", "gloss": "Clarity",
                "small_name": "Minh Ngộ Ý", "small": [("ngo_tinh", [], 1.1), ("accuracy_pct", [], 0.9)],
                "notables": [
                    ("Ánh Trong (Clear Light)", [("ngo_tinh", [], 2.0)]),
                    ("Tâm Thức Tỉnh (Awakened Mind)", [("cultivation_speed_pct", [], 1.0), ("ngo_tinh", [], 1.0)]),
                    ("Lưỡi Ngộ (Insight's Edge)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Đốn Minh (Sudden Clarity)", "Sudden Clarity", "major",
                             "Winning against a higher realm or below 20% health grants Clarity (+15% next seclusion progress)."),
                "minors": [
                    eff("Sáng Trong Lành (Clear Morning)", "Clear Morning", "minor",
                        "Seclusion progress gains an extra +5% in the season following Clarity."),
                    eff("Tỉnh Táo Khi Chiến (Clear in Battle)", "Clear in Battle", "minor",
                        "While heart demon is below 20, gain +5 pp accuracy."),
                ],
            },
        ],
        "capstones": [
            cap("tam_ma", "Tâm Vô Ma (No Demon Left Inside)", "No Demon Left Inside", "keystone",
                "Turn the Demon applies to every heart-demon trial and Turned Demons cap at 20 (+20 soul res).",
                "You can never draw combat power from heart demon."),
            cap("dao_tam", "Tâm Như Minh Kính (Heart Like a Mirror)", "Heart Like a Mirror", "keystone",
                "Dao Heart's breakthrough bonus rises to +8 pp and grants +15% dampen against soul strikes.",
                "Heart demon gained from defeats is doubled."),
            cap("tu_van", "Vấn Tất Đáp (Ask and Be Answered)", "Ask and Be Answered", "keystone",
                "Question the Heart triggers once per month instead of once per season.",
                "Your seclusion time per season is reduced by 20%."),
        ],
    },
    # 11. Thái Dương Đạo (02-thai-duong.md) — Fire >= 30
    {
        "id": "thai_duong",
        "name": "Thái Dương Đạo",
        "title": "Kim Ô",
        "gloss": "The Great Sun — the Golden Crow",
        "summary": "The arc of the solar day (Sunrise burst, High Noon peak, Sunset blaze), Fire-on-Light Exposed synergies, and the burning Corona aura.",
        "category": "element",
        "accent": "#F5A623",
        "req": {"elements": {"hoa": 30}},
        "silhouette": "sil_thai_duong",
        "road_name": "Kim Ô Lộ",
        "road_spec": [("attack_pct", ["fire"], 1.0), ("attack_pct", ["light"], 1.0)],
        "start_name": "Kiến Kim Ô (Glimpse of the Great Sun)",
        "theme_stats": [
            "accuracy_pct", "art_speed_pct", "attack_pct", "crit_chance_pct",
            "crit_damage_pct", "defense_pct", "khi_huyet_pct", "resist_pct",
            "resist_pen_pct", "stack_duration_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "binh_minh", "name": "Bình Minh", "gloss": "Sunrise",
                "small_name": "Bình Minh Khí", "small": [("art_speed_pct", [], 1.0), ("attack_pct", ["fire"], 1.0)],
                "notables": [
                    ("Tia Đầu (First Rays)", [("art_speed_pct", [], 2.0)]),
                    ("Rạng Đông Đỏ (Red Dawn)", [("attack_pct", ["fire"], 2.0)]),
                    ("Gà Gáy (Cockcrow)", [("crit_chance_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Nhật Xuất (Sunrise)", "Sunrise", "major",
                             "For the first 8 s, your Fire hits deal L5 +35 and apply 3 extra Burn stacks for 6 pulses."),
                "minors": [
                    eff("Ô Cất Cánh (Crow Takes Wing)", "Crow Takes Wing", "minor",
                        "Gain +40% opening haste at fight start so your first Fire art lands fast."),
                    eff("Ấm Sớm (Early Warmth)", "Early Warmth", "minor",
                        "Start each fight with 10 Fire buff stacks for 8 pulses."),
                ],
            },
            {
                "id": "chinh_ngo", "name": "Chính Ngọ", "gloss": "Noon",
                "small_name": "Chính Ngọ Khí", "small": [("attack_pct", ["fire"], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Nắng Đỉnh (Overhead Sun)", [("attack_pct", ["fire"], 2.0)]),
                    ("Không Bóng (Shadowless)", [("crit_damage_pct", [], 2.0)]),
                    ("Nóng Trắng (White Heat)", [("resist_pen_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Chính Ngọ (High Noon)", "High Noon", "major",
                             "From 15 s to 25 s, your hits deal L5 +50 and cannot be evaded."),
                "minors": [
                    eff("Trưa Dài (Long Noon)", "Long Noon", "minor",
                        "High Noon's zenith carries into 25-28 s with L5 +35."),
                    eff("Say Nắng (Sunstroke)", "Sunstroke", "minor",
                        "During High Noon (15-28 s), your crits inflict Exposed."),
                ],
            },
            {
                "id": "liet_nhat", "name": "Liệt Nhật", "gloss": "Scorching Sun",
                "small_name": "Liệt Nhật Khí", "small": [("attack_pct", ["light"], 1.0), ("attack_pct", ["fire"], 1.0)],
                "notables": [
                    ("Quang Cháy (Burning Light)", [("attack_pct", ["fire"], 1.0), ("attack_pct", ["light"], 1.0)]),
                    ("Thiêu Đốt Sáng (Searing)", [("resist_pen_pct", ["light"], 2.0)]),
                    ("Hơi Nóng (Heat Shimmer)", [("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Liệt Nhật (Scorching Sun)", "Scorching Sun", "major",
                             "Your Fire hits inflict Exposed (once per 3 s), while your Light hits kindle 4 Burn stacks for 6 pulses."),
                "minors": [
                    eff("Phai Nắng (Sun-Bleached)", "Sun-Bleached", "minor",
                        "Against an Exposed foe, your Fire hits penetrate +20 Fire resistance."),
                    eff("Quang Dưỡng Hỏa (Light Feeds Fire)", "Light Feeds Fire", "minor",
                        "Each Light hit grants 1 Fire buff stack for 6 pulses."),
                ],
            },
            {
                "id": "nhat_mien", "name": "Nhật Miện", "gloss": "Corona",
                "small_name": "Nhật Miện Khí", "small": [("stack_effect_pct", ["hoa", "buff"], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Vòng Lửa (Ring of Fire)", [("stack_effect_pct", ["hoa", "buff"], 2.0)]),
                    ("Quầng Nóng (Halo of Heat)", [("defense_pct", [], 2.0)]),
                    ("Thuẫn Quầng (Corona Shield)", [("resist_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Nhật Miện (Corona)", "Corona", "major",
                             "While holding 20+ Fire buff stacks, each pulse radiates Burn stacks onto the foe (1 per 10 Fire buffs, 4 pulses)."),
                "minors": [
                    eff("Sóng Nhiệt (Heat Haze)", "Heat Haze", "minor",
                        "While holding 20+ Fire buff stacks, your Fire hits apply 2 Earth accuracy-haze stacks for 3 pulses."),
                    eff("Thân Phát Sáng (Radiant Body)", "Radiant Body", "minor",
                        "Each 2 Fire buff stacks you hold grant +1 Fire resistance."),
                ],
            },
            {
                "id": "hoang_hon", "name": "Hoàng Hôn", "gloss": "Sunset",
                "small_name": "Hoàng Hôn Khí", "small": [("khi_huyet_pct", [], 0.9), ("attack_pct", ["fire"], 1.1)],
                "notables": [
                    ("Trời Đỏ (Red Sky)", [("attack_pct", ["fire"], 2.0)]),
                    ("Bóng Dài (Long Shadows)", [("khi_huyet_pct", [], 2.0)]),
                    ("Trời Than (Ember Sky)", [("crit_damage_pct", ["fire"], 2.0)]),
                ],
                "major": eff("Hồi Quang Phản Chiếu (Last Blaze)", "Last Blaze", "major",
                             "Below 30% health, your Fire and Light hits gain L5 +45 and your Fire buffs surge."),
                "minors": [
                    eff("Mặt Trời Lặn (Setting Sun)", "Setting Sun", "minor",
                        "Once per fight upon falling below 30% health, gain 20 Fire buff stacks for 10 pulses."),
                    eff("Ráng Chiều (Afterglow)", "Afterglow", "minor",
                        "Once per fight after enduring 5 s below 30% health, restore 10% max health."),
                ],
            },
        ],
        "capstones": [
            cap("chinh_ngo", "Bất Lạc Nhật (A Sun That Never Sets)", "A Sun That Never Sets", "keystone",
                "High Noon extends across 10-30 s with L5 +50 and unevadable strikes.",
                "Before 10 s your hits deal 30% less (L2 -30)."),
            cap("nhat_mien", "Kim Ô (Golden Crow)", "Golden Crow", "enabler",
                "Corona activates at just 10 Fire buff stacks and radiates double Burn stacks every pulse.",
                "Your direct Fire hits deal 20% less (L2 -20)."),
            cap("liet_nhat", "Thập Nhật (Ten Suns)", "Ten Suns", "keystone",
                "Scorching Sun's Exposed lasts 2 pulses and Light hits apply double Burn stacks.",
                "Your max health is 20% lower."),
            cap("hoang_hon", "Hoàng Hôn Đế (Twilight Sovereign)", "Twilight Sovereign", "keystone",
                "Last Blaze ignites early at 50% health instead of 30%.",
                "You cannot heal above 60% health."),
        ],
    },
    # 12. Thệ Đạo (79-the.md) — open
    {
        "id": "the_oath",
        "name": "Thệ Đạo",
        "title": "Thiên Thệ",
        "gloss": "Oaths — Oath to Heaven",
        "summary": "Lifelong self-oaths granting permanent power, heaven-enforced NPC contracts, sworn siblings, debts called in, and wrath on oath-breakers.",
        "category": "rules",
        "accent": "#C9A66B",
        "req": {},
        "silhouette": "sil_the_oath",
        "road_name": "Thiên Thệ Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Thiên Thệ (Glimpse of the Oath)",
        "theme_stats": [
            "attack_pct", "co_duyen_pct", "dao_tam", "khi_huyet_pct",
            "khi_van", "mission_income_pct", "status_resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tu_the", "name": "Tự Thệ", "gloss": "Self-Oaths",
                "small_name": "Tự Thệ Khí", "small": [("attack_pct", [], 1.1), ("status_resist_pct", [], 0.9)],
                "notables": [
                    ("Lời Sắt (Iron Word)", [("attack_pct", [], 2.0)]),
                    ("Giữ Lời (Kept Promise)", [("status_resist_pct", [], 2.0)]),
                    ("Thân Đã Thề (Sworn Body)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Thệ (Oath to Heaven)", "Oath to Heaven", "major",
                             "Swear up to 3 lifelong self-oaths; each kept oath grants permanent damage (+10 L5) and resolve."),
                "minors": [
                    eff("Thề Có Chứng (Witnessed Oath)", "Witnessed Oath", "minor",
                        "Your first kept oath yields +50% stronger combat blessing (+5 L5)."),
                    eff("Sức Lời Thề (Oath Strength)", "Oath Strength", "minor",
                        "Gain +10 status resistance while your oaths stand unbroken."),
                ],
            },
            {
                "id": "khe_uoc", "name": "Khế Ước", "gloss": "Contracts",
                "small_name": "Khế Ước Ý", "small": [("co_duyen_pct", [], 1.0), ("mission_income_pct", [], 1.0)],
                "notables": [
                    ("Điều Khoản Công Bằng (Fair Terms)", [("mission_income_pct", [], 2.0)]),
                    ("Thỏa Thuận Có Ấn (Sealed Deal)", [("co_duyen_pct", [], 2.0)]),
                    ("Mực Ràng Buộc (Binding Ink)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Khế (Heaven-Bound Contract)", "Heaven-Bound Contract", "major",
                             "NPC contracts are enforced by heaven: breakers suffer a year-long curse while you gain a fortunate encounter."),
                "minors": [
                    eff("Điều Kiện Tốt (Good Terms)", "Good Terms", "minor",
                        "Mission rewards earned from formal contracts pay +15%."),
                    eff("Đọc Kỹ (Read the Fine Print)", "Read the Fine Print", "minor",
                        "Reveal hidden costs and strings attached in event offers."),
                ],
            },
            {
                "id": "thien_chung", "name": "Thiên Chứng", "gloss": "Heaven as Witness",
                "small_name": "Thiên Chứng Khí", "small": [("attack_pct", [], 1.1), ("tam_ma_resist_pct", [], 0.9)],
                "notables": [
                    ("Trời Chứng (Heaven Watches)", [("attack_pct", [], 2.0)]),
                    ("Lương Tâm Sạch (Clean Conscience)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Sấm Chứng (Thunder of Witness)", [("attack_pct", ["lightning"], 2.0)]),
                ],
                "major": eff("Thiên Địa Chứng Giám (Heaven Witnesses)", "Heaven Witnesses", "major",
                             "Foes who have broken an oath or contract take +20% damage from your strikes."),
                "minors": [
                    eff("Hồ Sơ Sạch (Clear Record)", "Clear Record", "minor",
                        "While you have never broken an oath, heart demon gain is 15% lower."),
                    eff("Khắc Kẻ Bội Thề (Perjurer's Bane)", "Perjurer's Bane", "minor",
                        "Curses you lay on oath-breakers resist cleansing (curse_fast)."),
                ],
            },
            {
                "id": "ket_nghia", "name": "Kết Nghĩa", "gloss": "Sworn Bonds",
                "small_name": "Kết Nghĩa Ý", "small": [("khi_van", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Vườn Đào (Peach Garden)", [("khi_van", [], 2.0)]),
                    ("Máu Anh Em (Brother's Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Bạn Trung Thành (Loyal Friend)", [("co_duyen_pct", [], 2.0)]),
                ],
                "major": eff("Kết Nghĩa Kim Lan (Sworn Siblings)", "Sworn Siblings", "major",
                             "Swear brotherhood with up to 3 NPCs who aid you with items, rumours, and rescues in world events."),
                "minors": [
                    eff("Quà Anh Em (Sibling's Gift)", "Sibling's Gift", "minor",
                        "Each sworn sibling sends a yearly gift."),
                    eff("Báo Thù Cho Anh Em (Avenge)", "Avenge", "minor",
                        "Against a sworn sibling's killer, deal +25% damage."),
                ],
            },
            {
                "id": "no_an", "name": "Nợ Ân", "gloss": "Debts",
                "small_name": "Nợ Ân Ý", "small": [("attack_pct", [], 1.0), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Được Nợ (Owed)", [("attack_pct", [], 2.0)]),
                    ("Đòi Nợ (Called In)", [("co_duyen_pct", [], 2.0)]),
                    ("Chủ Nợ Kiên Nhẫn (Patient Creditor)", [("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff("Đòi Ân (Call In a Debt)", "Call In a Debt", "major",
                             "Call in favours from NPCs you saved or spared for items, technique copies, or safe shelter."),
                "minors": [
                    eff("Kẻ Được Tha (Spared Foe)", "Spared Foe", "minor",
                        "Sparing a defeated NPC binds them in a debt of gratitude."),
                    eff("Tiền Lãi (Interest)", "Interest", "minor",
                        "Uncollected debts older than 5 years pay double when called in."),
                ],
            },
        ],
        "capstones": [
            cap("tu_the", "Nhất Ngôn Cửu Đỉnh (A Word Is Law)", "A Word Is Law", "keystone",
                "Swear up to 5 lifelong oaths for L2 +16 permanent combat authority.",
                "Breaking any oath forfeits 10 years of lifespan on top of normal penalties."),
            cap("thien_chung", "Thiên Chứng Ngã Tâm (Heaven Is My Witness)", "Heaven Is My Witness", "keystone",
                "Heaven Witnesses' wrath doubles (+20 L5 against dishonourable or cursed foes).",
                "You can never take deceitful contract choices in world events."),
        ],
    },
    # 13. Ti Đạo (70-ti.md) — open
    {
        "id": "ti",
        "name": "Ti Đạo",
        "title": "Hồng Tuyến",
        "gloss": "Threads — the Red Thread",
        "summary": "Prepared Web traps firing on enemy arts, stacking Bound threads, puppet-string counter strikes, silk body shields, and red threads of fate.",
        "category": "arts",
        "accent": "#D96B78",
        "req": {},
        "silhouette": "sil_ti",
        "road_name": "Hồng Tuyến Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Kiến Hồng Tuyến (Glimpse of Threads)",
        "theme_stats": [
            "art_speed_pct", "artifact_defense_pct", "attack_pct", "body_shield_pct",
            "co_duyen_pct", "formation_power_pct", "khi_van", "resist_pct",
            "resist_pen_pct", "soul_res_pct", "status_duration_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "soi_duyen", "name": "Sợi Duyên", "gloss": "Fate Threads",
                "small_name": "Hồng Tuyến Ý", "small": [("co_duyen_pct", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Chỉ Đỏ (Red Thread)", [("co_duyen_pct", [], 2.0)]),
                    ("Dệt Mệnh (Fate's Weave)", [("than_thuc_pct", [], 2.0)]),
                    ("Nguyệt Lão (Matchmaker)", [("khi_van", [], 2.0)]),
                ],
                "major": eff("Hồng Tuyến (The Red Thread)", "The Red Thread", "major",
                             "Tie a red thread of fate to an NPC once a year to guarantee fortunate encounters and read their destiny."),
                "minors": [
                    eff("Nút May (Lucky Knot)", "Lucky Knot", "minor",
                        "Fortunate encounters through a Red Thread NPC grant an extra reward roll."),
                    eff("Chỉ Về (Thread of Return)", "Thread of Return", "minor",
                        "Once per season, follow your silk thread straight back to your cave abode."),
                ],
            },
            {
                "id": "troi", "name": "Trói", "gloss": "Binding",
                "small_name": "Trói Tơ Khí", "small": [("status_duration_pct", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Tơ Chặt (Tight Silk)", [("status_duration_pct", [], 2.0)]),
                    ("Chỉ Cắt (Cutting Thread)", [("attack_pct", ["physical"], 2.0)]),
                    ("Tơ Thép (Steel Silk)", [("resist_pen_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Trói (Bind)", "Bind", "major",
                             "Your hits snare the foe with Bound and Slowed Time, locking escape and slowing enemy tempo."),
                "minors": [
                    eff("Vướng (Snag)", "Snag", "minor",
                        "Your first hit each fight immediately applies Bound and 2 Slowed Time stacks."),
                    eff("Siết Thêm (Tighten)", "Tighten", "minor",
                        "A Bound or heavily slowed foe takes L5 +12 from your Physical hits."),
                ],
            },
            {
                "id": "mang_nhen", "name": "Mạng Nhện", "gloss": "the Web",
                "small_name": "Mạng Nhện Khí", "small": [("formation_power_pct", [], 1.1), ("attack_pct", [], 0.9)],
                "notables": [
                    ("Mạng Rộng (Wide Web)", [("formation_power_pct", [], 2.0)]),
                    ("Sợi Dính (Sticky Strand)", [("attack_pct", [], 2.0)]),
                    ("Nhện Kiên Nhẫn (Spider Patience)", [("status_duration_pct", [], 2.0)]),
                ],
                "major": eff("Giăng Mạng (Webs)", "Webs", "major",
                             "Lay 3 prepared Webs that snap when struck (3 charges), unleashing Physical trigger strikes and binding the foe."),
                "minors": [
                    eff("Mạng Nhanh (Quick Web)", "Quick Web", "minor",
                        "Lay +1 Web at fight start even when caught in a blind fight."),
                    eff("Mạng Nhớ (Web Remembers)", "Web Remembers", "minor",
                        "After 10 s, a snapped Web re-weaves itself once."),
                ],
            },
            {
                "id": "day_roi", "name": "Dây Rối", "gloss": "Puppet Strings",
                "small_name": "Dây Rối Khí", "small": [("than_thuc_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Tay Rối (Puppeteer's Hand)", [("than_thuc_pct", [], 2.0)]),
                    ("Dây Nhanh (Quick Strings)", [("art_speed_pct", [], 2.0)]),
                    ("Nụ Cười Gỗ (Wooden Smile)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Buộc Dây (Strings Attached)", "Strings Attached", "major",
                             "Tether a string to enemy tempo: when struck (once per 3 s), your tied thread snaps back for a free Physical hit (c_trig 0.5)."),
                "minors": [
                    eff("Giật Dây (Jerk the String)", "Jerk the String", "minor",
                        "After Strings Attached fires, your hits deal L5 +10 for 2 s."),
                    eff("Cắt Dây (Cut Strings)", "Cut Strings", "minor",
                        "Immune to enemy Silence cutting off your tethered string."),
                ],
            },
            {
                "id": "thien_y", "name": "Thiên Y", "gloss": "Silk Armour",
                "small_name": "Thiên Y Khí", "small": [("body_shield_pct", [], 1.0), ("artifact_defense_pct", [], 1.0)],
                "notables": [
                    ("Lụa Trời (Heavenly Silk)", [("body_shield_pct", [], 2.0)]),
                    ("Áo Dệt (Woven Ward)", [("artifact_defense_pct", [], 2.0)]),
                    ("Tơ Nhện (Spider Silk)", [("resist_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Thiên Y Vô Phùng (Seamless Robe)", "Seamless Robe", "major",
                             "Every time your Webs or Strings snap (once per 3 s), weave 3% max health back into your body shield."),
                "minors": [
                    eff("Lót Lụa (Silk Lining)", "Silk Lining", "minor",
                        "While unfired Webs remain standing, your body shield holds +15% stronger."),
                    eff("Bẫy Tơ (Thread Snare)", "Thread Snare", "minor",
                        "When your body shield breaks, ensnare the attacker with Bound and 3 Slowed Time stacks."),
                ],
            },
        ],
        "capstones": [
            cap("mang_nhen", "Vạn Tuyến Quy Nhất (Every Thread Leads to You)", "Every Thread Leads to You", "keystone",
                "Weave 6 Webs instead of 3 at fight start for relentless trap volleys.",
                "Your own arts deal 25% less (L2 -25)."),
            cap("troi", "Nhện Chúa (The Spider Queen)", "The Spider Queen", "keystone",
                "Bind applies double Slowed Time stacks and strips enemy evade (-10 pp evade).",
                "Your curses last half as long (-50% status duration)."),
            cap("day_roi", "Thao Túng (Master of Strings)", "Master of Strings", "keystone",
                "Strings Attached doubles its snap cadence (once per 1.5 s) with two tethered threads.",
                "You cannot slot more than 3 arts."),
        ],
    },
    # 14. Tình Đạo (38-tinh-feeling.md) — open
    {
        "id": "tinh_cam",
        "name": "Tình Đạo",
        "title": "Thất Tình",
        "gloss": "Feeling — the Seven Feelings",
        "summary": "Swinging emotional moods — Joy haste on crits/heals, stacking Anger when struck, Sorrow curses, protective Love, and Fear hesitation.",
        "category": "soul",
        "accent": "#E87898",
        "req": {},
        "silhouette": "sil_tinh_cam",
        "road_name": "Thất Tình Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Kiến Thất Tình (Glimpse of Feeling)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "companion_power_pct", "crit_chance_pct",
            "crit_damage_pct", "evade_pct", "healing_pct", "khi_huyet_pct",
            "soul_res_pct", "status_duration_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "hy", "name": "Hỷ", "gloss": "Joy",
                "small_name": "Hỷ Khí", "small": [("art_speed_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Tiếng Cười (Laughter)", [("art_speed_pct", [], 2.0)]),
                    ("Lòng Vui (Glad Heart)", [("healing_pct", [], 2.0)]),
                    ("Tâm Trạng Tươi (Bright Mood)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Hỷ (Joy)", "Joy", "major",
                             "Each crit or 3%+ heal puts you into Joy for 4 s: +20% art speed and +15% healing."),
                "minors": [
                    eff("Phấn Chấn (Good Spirits)", "Good Spirits", "minor",
                        "Begin every fight already in the Joy mood for 4 s."),
                    eff("Chia Vui (Shared Joy)", "Shared Joy", "minor",
                        "While in Joy, your companion attacks 15% faster."),
                ],
            },
            {
                "id": "no", "name": "Nộ", "gloss": "Anger",
                "small_name": "Nộ Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Thịnh Nộ (Rage)", [("attack_pct", [], 2.0)]),
                    ("Máu Nóng (Hot Blood)", [("khi_huyet_pct", [], 2.0)]),
                    ("Sương Đỏ (Red Mist)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Nộ (Anger)", "Anger", "major",
                             "Each significant hit taken builds 1 Anger (cap 15), granting L5 +3 per Anger stack."),
                "minors": [
                    eff("Nóng Tính (Quick Temper)", "Quick Temper", "minor",
                        "The first hit you take each fight immediately grants 3 Anger stacks."),
                    eff("Giận Lạnh (Cold Fury)", "Cold Fury", "minor",
                        "At 10+ Anger, your fury holds steady and grants +10% crit damage."),
                ],
            },
            {
                "id": "ai_sorrow", "name": "Ai", "gloss": "Sorrow",
                "small_name": "Ai Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["cold"], 1.0)],
                "notables": [
                    ("Đau Buồn (Grief)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Nước Mắt (Tears)", [("attack_pct", ["cold"], 2.0)]),
                    ("Lòng Nặng (Heavy Heart)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Ai (Sorrow)", "Sorrow", "major",
                             "Taking a heavy hit enters Sorrow for 6 s: inflicts Withering once and extends curse duration +25%."),
                "minors": [
                    eff("Khóc (Weep)", "Weep", "minor",
                        "Entering Sorrow cleanses 3 debuff stacks from yourself."),
                    eff("Sầu Chung (Shared Grief)", "Shared Grief", "minor",
                        "While in Sorrow, your Cold hits apply 2 Ice stacks for 6 pulses."),
                ],
            },
            {
                "id": "ai_love", "name": "Ái", "gloss": "Love",
                "small_name": "Ái Khí", "small": [("companion_power_pct", [], 1.1), ("healing_pct", [], 0.9)],
                "notables": [
                    ("Tận Tình (Devotion)", [("companion_power_pct", [], 2.0)]),
                    ("Dịu Dàng (Tender)", [("healing_pct", [], 2.0)]),
                    ("Chung Thủy (Faithful)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Ái (Love)", "Love", "major",
                             "Companion strikes grow stronger with your missing health (+1% per 5% missing, cap +20%) and heal you 0.5% max health."),
                "minors": [
                    eff("Cùng Nhau (Together)", "Together", "minor",
                        "Your companion opens battle swiftly (+15% companion speed)."),
                    eff("Che Chở (Protective)", "Protective", "minor",
                        "While in Love, incoming hits on you are dampened by 8%."),
                ],
            },
            {
                "id": "cu", "name": "Cụ", "gloss": "Fear",
                "small_name": "Cụ Khí", "small": [("status_duration_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Khiếp Sợ (Dread)", [("status_duration_pct", [], 2.0)]),
                    ("Đe Dọa (Looming)", [("attack_pct", [], 2.0)]),
                    ("Kinh Hoàng (Terror)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Cụ (Fear)", "Fear", "major",
                             "Your crits shake the foe's nerve, delaying its next art timer by 0.5 s and applying Slowed Time."),
                "minors": [
                    eff("Địch Run (Nervous Foe)", "Nervous Foe", "minor",
                        "At fight start, delay the foe's first art timer by 0.5 s."),
                    eff("Mùi Sợ (Smell of Fear)", "Smell of Fear", "minor",
                        "Your hits on a frightened or slowed foe deal L5 +12."),
                ],
            },
        ],
        "capstones": [
            cap("hy", "Thất Tình Tự Tại (Every Feeling, Mastered)", "Every Feeling, Mastered", "keystone",
                "Hold Joy, Anger, Sorrow, and Love simultaneously at 40% harmonious resonance (+8% speed, +12 L5, +8% healing).",
                "No individual mood ever reaches full peak value."),
            cap("no", "Nộ Hỏa Thiêu Thân (Burning Anger)", "Burning Anger", "keystone",
                "Anger's cap rises to 25 and never decays once built.",
                "You can never enter Joy or Love, and your heals are halved (-50% healing)."),
            cap("ai_love", "Ái Đến Chết (Love Unto Death)", "Love Unto Death", "keystone",
                "Love's companion power bonus doubles (+1% per 2% missing health, cap +40%).",
                "You cannot heal yourself with healing arts (-100% healing from arts)."),
        ],
    },
    # 15. Vô Tình Đạo (39-vo-tinh.md) — open
    {
        "id": "vo_tinh",
        "name": "Vô Tình Đạo",
        "title": "Thái Thượng Vong Tình",
        "gloss": "Heartless — the Highest Forget Feeling",
        "summary": "Unwavering flat Steady Power immune to combat swings, total immunity to heart demons and mind games, solitary strength, and stone resolve.",
        "category": "defense",
        "accent": "#93A8B8",
        "req": {},
        "silhouette": "sil_vo_tinh",
        "road_name": "Vong Tình Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Kiến Vong Tình (Glimpse of the Heartless Way)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "crit_chance_pct", "cultivation_speed_pct",
            "defense_pct", "khi_huyet_pct", "ngo_tinh", "resist_pct",
            "soul_res_pct", "status_resist_pct", "tam_ma_resist_pct", "than_thuc_pct",
            "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "doan_tinh", "name": "Đoạn Tình", "gloss": "Cutting Ties",
                "small_name": "Đoạn Tình Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Đã Cắt (Severed)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Không Ràng (Unbound)", [("status_resist_pct", [], 2.0)]),
                    ("Phòng Không (Empty Room)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Trảm Tình (Cut All Ties)", "Cut All Ties", "major",
                             "Gain zero heart demon in fights; charm, fear, and mood-reading effects cannot affect you."),
                "minors": [
                    eff("Không Hối (No Regrets)", "No Regrets", "minor",
                        "Heart demon gained from world events decays twice as fast."),
                    eff("Không Động Lòng (Unmoved by Pleas)", "Unmoved by Pleas", "minor",
                        "Charmed effects directed at you are always refused."),
                ],
            },
            {
                "id": "lanh_lung", "name": "Lạnh Lùng", "gloss": "Cold Heart",
                "small_name": "Lạnh Lùng Khí", "small": [("attack_pct", [], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Mạch Đều (Even Pulse)", [("attack_pct", [], 2.0)]),
                    ("Vững (Steady)", [("defense_pct", [], 2.0)]),
                    ("Chính Xác (Exact)", [("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Bình Ổn Chi Lực (Steady Power)", "Steady Power", "major",
                             "Replace volatile swings with an always-on flat L5 +15 bonus from the first instant to the last."),
                "minors": [
                    eff("Đo Lường (Measured)", "Measured", "minor",
                        "Your strikes stay exact (+5 pp accuracy and +3 pp crit chance)."),
                    eff("Không Đỉnh (No Peaks)", "No Peaks", "minor",
                        "Blunt enemy spikes and execute surges (+10% dampen taken while wounded)."),
                ],
            },
            {
                "id": "thai_thuong", "name": "Thái Thượng", "gloss": "Above Feeling",
                "small_name": "Thái Thượng Ý", "small": [("ngo_tinh", [], 1.1), ("soul_res_pct", [], 0.9)],
                "notables": [
                    ("Ngôi Cao (High Seat)", [("ngo_tinh", [], 2.0)]),
                    ("Tâm Xa (Detached Mind)", [("cultivation_speed_pct", [], 1.0), ("ngo_tinh", [], 1.0)]),
                    ("Ngộ Lạnh (Cold Insight)", [("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Vong Tình Đắc Đạo (Forget Feeling, Find the Way)", "Forget Feeling, Find the Way", "major",
                             "Detachment sharpens study: gain +1% comprehension per 10 heart demon below 50 (cap +5%)."),
                "minors": [
                    eff("Xa Xôi (Distant)", "Distant", "minor",
                        "Interrupted seclusion loses half as much cultivation progress."),
                    eff("Trên Hết (Above It All)", "Above It All", "minor",
                        "Gain +1 pp on breakthrough heart-demon checks."),
                ],
            },
            {
                "id": "co_doc", "name": "Cô Độc", "gloss": "Alone",
                "small_name": "Cô Độc Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Cô Tịch (Solitude)", [("attack_pct", [], 2.0)]),
                    ("Chỉ Mình (Self Only)", [("khi_huyet_pct", [], 2.0)]),
                    ("Không Vướng Bận (No Ties)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Vô Tình Lực (Heartless Strength)", "Heartless Strength", "major",
                             "With no companion attached, deal L5 +15 and gain +10% x_soul."),
                "minors": [
                    eff("Đi Nhẹ (Travel Light)", "Travel Light", "minor",
                        "With no companion attached, travel 10% faster across the world."),
                    eff("Không Ai Để Mất (No One to Lose)", "No One to Lose", "minor",
                        "With no companion attached, heart demon from loss events is 0."),
                ],
            },
            {
                "id": "nhu_da", "name": "Như Đá", "gloss": "Like Stone",
                "small_name": "Như Đá Khí", "small": [("status_resist_pct", [], 1.1), ("defense_pct", [], 0.9)],
                "notables": [
                    ("Mặt Đá (Stone Face)", [("status_resist_pct", [], 2.0)]),
                    ("Ý Đá (Granite Will)", [("defense_pct", [], 2.0)]),
                    ("Đá Lạnh (Cold Stone)", [("resist_pct", [], 2.0)]),
                ],
                "major": eff("Tâm Như Thạch (Heart of Stone)", "Heart of Stone", "major",
                             "Immune to Silence and halve the burden of incoming curses (+30 status resistance)."),
                "minors": [
                    eff("Không Chớp (Unblinking)", "Unblinking", "minor",
                        "Shrug off Exposed armour shreds (+35 resist while Exposed)."),
                    eff("Không Lay (Unshaken)", "Unshaken", "minor",
                        "Incoming timer pushbacks are halved (+50 timer resistance)."),
                ],
            },
        ],
        "capstones": [
            cap("lanh_lung", "Thiên Đạo Vô Tình (Heaven Has No Heart)", "Heaven Has No Heart", "keystone",
                "Steady Power's always-on flat bonus rises to L5 +25.",
                "Your conditional L5 effects from other Ways do nothing."),
            cap("doan_tinh", "Thái Thượng Vong Tình (The Highest Forget Feeling)", "The Highest Forget Feeling", "keystone",
                "Curses on you are cut short (+50 status resistance and Charmed/Silence immunity).",
                "You cannot form bonds (Dao partners, sworn siblings, disciples, or companions)."),
            cap("nhu_da", "Thạch Tâm Thiết Thủ (Stone Heart, Iron Hand)", "Stone Heart, Iron Hand", "keystone",
                "Heart of Stone grants immunity to rule-altering curses (Silence, Sealed Meridian, Slowed Time, Bound).",
                "Your heals are halved (-50% healing taken)."),
        ],
    },
    # 16. Vực Đạo (93-vuc.md) — open
    {
        "id": "vuc",
        "name": "Vực Đạo",
        "title": "Lĩnh Vực",
        "gloss": "Domain — the Unfolded Realm",
        "summary": "Mid-fight unfolded Domains bringing L4 ground anywhere, sovereign Domain Rules, crushing Slowed Time/Sundered pressure, and Sanctuary wards.",
        "category": "heaven",
        "accent": "#6B8CE6",
        "req": {},
        "silhouette": "sil_vuc",
        "road_name": "Lĩnh Vực Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Kiến Lĩnh Vực (Glimpse of the Domain)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "defense_pct", "formation_power_pct",
            "health_regen_pct", "linh_luc_pct", "soul_res_pct", "status_duration_pct",
            "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "trien_vuc", "name": "Triển Vực", "gloss": "Unfolding",
                "small_name": "Triển Vực Khí", "small": [("than_thuc_pct", [], 1.0), ("linh_luc_pct", [], 1.0)],
                "notables": [
                    ("Mở Cõi (Open the Realm)", [("than_thuc_pct", [], 2.0)]),
                    ("Dự Trữ Sâu (Deep Reserve)", [("linh_luc_pct", [], 2.0)]),
                    ("Triển Nhanh (Swift Unfolding)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": eff("Triển Khai Lĩnh Vực (Unfold the Domain)", "Unfold the Domain", "major",
                             "At 10 s unfold your Domain for 12 s (costing 20% linh lực): gain L4 +20 while standing inside."),
                "minors": [
                    eff("Triển Tốc (Quick Unfolding)", "Quick Unfolding", "minor",
                        "Your Domain opens earlier (from 7 s onward, adding L4 +10 early)."),
                    eff("Vực Lưu (Lingering Domain)", "Lingering Domain", "minor",
                        "Your Domain holds for 3 s longer (extending L4 +15 to 25 s)."),
                ],
            },
            {
                "id": "vuc_quy", "name": "Vực Quy", "gloss": "Domain Rules",
                "small_name": "Vực Quy Ý", "small": [("status_duration_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Luật Đất (Law of the Land)", [("status_duration_pct", [], 2.0)]),
                    ("Lời Chủ (Lord's Word)", [("attack_pct", [], 2.0)]),
                    ("Chiếu Lệnh (Edict)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Vực Quy (Domain Rules)", "Domain Rules", "major",
                             "While your Domain is unfolded (10-22 s), impose Bright Ground (Exposed) and Heavy Air (0.5 s timer delay)."),
                "minors": [
                    eff("Quy Thứ Ba (Third Rule)", "Third Rule", "minor",
                        "Impose a third Rule inside your Domain: your hits cannot be evaded."),
                    eff("Quy Vọng (Rule Echo)", "Rule Echo", "minor",
                        "Domain Rules echo 2 s after folding (applying Exposed at 22 s)."),
                ],
            },
            {
                "id": "vuc_ap", "name": "Vực Áp", "gloss": "Domain Pressure",
                "small_name": "Vực Áp Lực", "small": [("attack_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Khí Đè (Crushing Air)", [("attack_pct", [], 2.0)]),
                    ("Sức Nặng Cõi (Weight of the Realm)", [("art_speed_pct", [], 2.0)]),
                    ("Trời Nặng (Heavy Sky)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": eff("Vực Áp (Domain Pressure)", "Domain Pressure", "major",
                             "Each pulse the foe stands inside your Domain (10-22 s), apply 1 Slowed Time and 1 Sundered stack."),
                "minors": [
                    eff("Điểm Áp (Pressure Point)", "Pressure Point", "minor",
                        "The opening pulse of your Domain inflicts Sealed Meridian on the foe."),
                    eff("Ngột Ngạt (No Room to Breathe)", "No Room to Breathe", "minor",
                        "Inside your Domain, suffocate enemy regeneration with Stagnation."),
                ],
            },
            {
                "id": "vuc_ho", "name": "Vực Hộ", "gloss": "Domain Ward",
                "small_name": "Vực Hộ Khí", "small": [("defense_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Thánh Địa (Sanctuary)", [("defense_pct", [], 2.0)]),
                    ("Đất Lành (Safe Ground)", [("health_regen_pct", [], 2.0)]),
                    ("Chủ Che (Lord's Shelter)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Vực Hộ (Sanctuary)", "Sanctuary", "major",
                             "Inside your Domain (10-22 s), damage taken is dampened 20% and regeneration of both pools doubles."),
                "minors": [
                    eff("Triển An (Safe Unfolding)", "Safe Unfolding", "minor",
                        "Unfolding your Domain at 10 s cleanses 5 debuff stacks."),
                    eff("Thuẫn Vực (Domain Shield)", "Domain Shield", "minor",
                        "When your Domain folds at 22 s, restore a 4% max health body shield."),
                ],
            },
            {
                "id": "vuc_than", "name": "Vực Thần", "gloss": "Domain Lord",
                "small_name": "Vực Chủ Khí", "small": [("formation_power_pct", [], 1.1), ("than_thuc_pct", [], 0.9)],
                "notables": [
                    ("Chủ Đất (Lord of the Ground)", [("formation_power_pct", [], 2.0)]),
                    ("Cõi Bám Rễ (Rooted Realm)", [("than_thuc_pct", [], 2.0)]),
                    ("Ngai Đất (Throne of Earth)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Vực Chủ (Domain Lord)", "Domain Lord", "major",
                             "Your Domain counts as your chosen home ground even in blind fights (+12 L4 inside the Domain)."),
                "minors": [
                    eff("Mang Đất (Carry the Ground)", "Carry the Ground", "minor",
                        "In blind encounters, unfold early at 6 s with +8 L4."),
                    eff("Đất Nhớ (Ground Memory)", "Ground Memory", "minor",
                        "Formations laid this season lend +8 L4 power inside your Domain."),
                ],
            },
        ],
        "capstones": [
            cap("vuc_quy", "Vực Trung Ngã Chủ (Within My Domain, I Decide)", "Within My Domain, I Decide", "keystone",
                "Unfold your Domain twice per fight (10-22 s and 28-40 s) with L4 +25 and full Rules.",
                "Outside your Domain, your hits deal 25% less (L2 -25)."),
            cap("trien_vuc", "Vô Biên Lĩnh Vực (Endless Domain)", "Endless Domain", "keystone",
                "Once unfolded at 15 s, your Domain never folds for the rest of the fight (permanent L4 +25).",
                "Costs 40% max linh lực to unfold and cannot open before 15 s."),
            cap("vuc_ap", "Thiên Áp Vực (Domain of Crushing Heaven)", "Domain of Crushing Heaven", "keystone",
                "Domain Pressure doubles its curse application (2 Slowed Time and 2 Sundered per pulse).",
                "You cannot evade or escape while inside your Domain."),
        ],
    },
])


RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    # Weapon artifact vs barehanded palm
    (("chuong", "Empty Hand"), ("co", "Blade and Shadow")),
    # Companion-forbidding solo Ways vs companion-requiring capstones
    (("co", "Alone under Heaven"), ("quy", "The Dead Fight for You")),
    (("co", "Alone under Heaven"), ("quy", "Netherworld")),
    (("co", "Alone under Heaven"), ("tinh_cam", "Love Unto Death")),
    (("vo_tinh", "The Highest Forget Feeling"), ("quy", "The Dead Fight for You")),
    (("vo_tinh", "The Highest Forget Feeling"), ("quy", "Netherworld")),
    (("vo_tinh", "The Highest Forget Feeling"), ("tinh_cam", "Love Unto Death")),
    # River without Return closes non-Forget curses vs curse-amplifying capstones
    (("bi_ngan", "River without Return"), ("quy", "Puppet of the Dead")),
    (("bi_ngan", "River without Return"), ("ti", "The Spider Queen")),
    (("bi_ngan", "River without Return"), ("vuc", "Domain of Crushing Heaven")),
    # Intra-Way mutually exclusive philosophies
    (("tinh_cam", "Every Feeling, Mastered"), ("tinh_cam", "Burning Anger")),
    (("tinh_cam", "Burning Anger"), ("tinh_cam", "Love Unto Death")),
    (("vuc", "Within My Domain, I Decide"), ("vuc", "Endless Domain")),
]


CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("bi_ngan", "River without Return"): (["non_forget_curses"], []),
    ("chuong", "Thousand-Hand Body"): (["slow_arts"], []),
    ("chuong", "Empty Hand"): (["weapon_artifact"], []),
    ("co", "Alone under Heaven"): (["companion_carry", "sect_member"], []),
    ("co", "Blade and Shadow"): (["armour_artifact"], ["weapon_artifact"]),
    ("phe", "Everything Is Food"): (["standard_healing"], []),
    ("quy", "The Dead Fight for You"): (["self_soul_arts"], ["companion_carry"]),
    ("quy", "Netherworld"): ([], ["companion_carry"]),
    ("quy", "Puppet of the Dead"): ([], ["non_forget_curses"]),
    ("tam", "No Demon Left Inside"): (["heart_demon_fuel"], []),
    ("thai_duong", "Twilight Sovereign"): (["full_hp_healing"], []),
    ("ti", "The Spider Queen"): ([], ["non_forget_curses"]),
    ("tinh_cam", "Burning Anger"): (["love_mood", "joy_mood"], []),
    ("tinh_cam", "Love Unto Death"): (["art_healing"], ["companion_carry", "love_mood"]),
    ("vo_tinh", "The Highest Forget Feeling"): (["companion_carry", "npc_bonds"], []),
    ("vuc", "Domain of Crushing Heaven"): (["domain_evade_escape"], ["non_forget_curses"]),
}


L10N_VI_DAO: dict[str, dict[str, str]] = {
    "bi_ngan": {
        "name": "Bỉ Ngạn Đạo",
        "title": "Bỉ Ngạn Hoa Khai",
        "gloss": "Bờ Bên Kia — Bỉ Ngạn Hoa Nở",
        "summary": "Hoa bỉ ngạn Hỏa và Hỗn Độn, Hồng Hoa tích cánh theo sinh lực đã mất, Vong Xuyên khóa chiêu và Độ Bỉ Ngạn thoát hiểm chắc chắn.",
    },
    "chuong": {
        "name": "Chưởng Đạo",
        "title": "Thiên Thủ",
        "gloss": "Chưởng Pháp — Ngàn Tay",
        "summary": "Nội Thương xuyên hộ thuẫn bùng nổ theo chu kỳ, Chưởng Phong tích tốc độ, Trọng Chưởng xuyên đỡ đòn và Liệt Hỏa Chưởng tăng tốc theo Thiêu Đốt.",
    },
    "co": {
        "name": "Cô Đạo",
        "title": "Thiên Sát Cô Tinh",
        "gloss": "Cô Độc — Sao Lẻ Độc Hành",
        "summary": "Sức mạnh từ bước đi đơn độc: không linh thú, không tông môn, một thanh Cô Kiếm duy nhất và Lãnh Tâm miễn nhiễm tâm ma.",
    },
    "hoa_lac": {
        "name": "Hoa Đạo",
        "title": "Lạc Hoa",
        "gloss": "Hoa Rơi — Lạc Hoa Hữu Ý",
        "summary": "Mưa cánh Hoa Vũ kích hoạt đa đòn, chuyển nhịp Hữu Ý và Lưu Thủy Vô Tình, Tàn Hoa chuyển tầng phai thành uy lực và Dư Hương kéo dài.",
    },
    "hoang": {
        "name": "Hoàng Đạo",
        "title": "Nhân Hoàng",
        "gloss": "Đế Vương — Nhân Hoàng Tại Thế",
        "summary": "Đế Uy áp chế kẻ kém danh vọng, Thánh Chỉ mở trận trói nhịp, Quốc Khố sinh lợi, Thu Cống khắp vùng và Long Ỷ hộ vệ động phủ.",
    },
    "kiep": {
        "name": "Kiếp Đạo",
        "title": "Độ Kiếp",
        "gloss": "Kiếp Nạn — Vượt Qua Thiên Kiếp",
        "summary": "Tự Chuốc thử thách trước trận, Hiểm Phá đánh cược đột phá, Vạn Kiếp tích dấu ấn vĩnh viễn và Kiếp Khí chuyển sinh tử thành lực đánh.",
    },
    "lien": {
        "name": "Liên Đạo",
        "title": "Thanh Liên",
        "gloss": "Hoa Sen — Thanh Liên Xuất Bùn",
        "summary": "Xuất Bùn biến thanh tẩy thành uy lực, Liên Đài kết cánh hộ thuẫn, Liên Tử trữ trị liệu khi nguy cấp và Hương Liên định tâm địch.",
    },
    "phe": {
        "name": "Phệ Đạo",
        "title": "Thôn Thiên",
        "gloss": "Thôn Phệ — Nuốt Trời",
        "summary": "Thôn Thiên hút cạn linh lực phá hộ thuẫn, Cơn Đói tích dồn rồi bùng nổ hút huyết, Độc Là Thực hóa đan độc thành lực và Phệ Hồn đoạt thần.",
    },
    "quy": {
        "name": "Quỷ Đạo",
        "title": "U Minh",
        "gloss": "Quỷ Hồn — Cõi U Minh",
        "summary": "Quỷ Bộc công kích trực tiếp Thần Hồn, Nhập Xác khiến chiêu địch phản ngược tự thương, Ám Hồn đeo bám, Quỷ Hỏa và Khai Quỷ Môn.",
    },
    "tam": {
        "name": "Tâm Đạo",
        "title": "Vấn Tâm",
        "gloss": "Tâm Cảnh — Tự Vấn Bản Tâm",
        "summary": "Chuyển Ma biến tâm ma thành thực lực vĩnh viễn, rèn Đạo Tâm vững vàng, Vấn Tâm trong bế quan, Kiên Định kháng nguyền và Đốn Minh ngộ đạo.",
    },
    "thai_duong": {
        "name": "Thái Dương Đạo",
        "title": "Kim Ô",
        "gloss": "Thái Dương — Thần Điểu Kim Ô",
        "summary": "Nhịp ngày Bình Minh — Chính Ngọ — Hoàng Hôn, song hệ Hỏa Quang phối hợp Liệt Nhật và vòng lửa Nhật Miện tự thiêu đốt địch.",
    },
    "the_oath": {
        "name": "Thệ Đạo",
        "title": "Thiên Thệ",
        "gloss": "Lời Thề — Thiên Địa Chứng Giám",
        "summary": "Tự Thệ trọn đời đổi lấy uy lực vĩnh viễn, Thiên Khế ràng buộc nhân vật, Kết Nghĩa đồng hành, Đòi Ân và trừng phạt kẻ bội thề.",
    },
    "ti": {
        "name": "Ti Đạo",
        "title": "Hồng Tuyến",
        "gloss": "Tơ Lụa — Hồng Tuyến Duyên Định",
        "summary": "Giăng Mạng đón đánh chiêu địch, Trói hãm nhịp và khóa thoát, Dây Rối kéo đòn phản công, Thiên Y dệt hộ thân và Hồng Tuyến định duyên.",
    },
    "tinh_cam": {
        "name": "Tình Đạo",
        "title": "Thất Tình",
        "gloss": "Tình Cảm — Bảy Cung Bậc Tình",
        "summary": "Chuyển hóa tâm trạng trong trận: Hỷ tăng tốc khi bạo kích và hồi phục, Nộ tích uy lực khi chịu đòn, Ai kéo dài nguyền, Ái hộ linh thú và Cụ gây sợ.",
    },
    "vo_tinh": {
        "name": "Vô Tình Đạo",
        "title": "Thái Thượng Vong Tình",
        "gloss": "Vô Tình — Thái Thượng Vong Tình",
        "summary": "Bình Ổn Chi Lực ổn định suốt trận, Trảm Tình miễn nhiễm tâm ma và mị hoặc, Vô Tình Lực đơn độc mạnh mẽ và Tâm Như Thạch kháng khóa chiêu.",
    },
    "vuc": {
        "name": "Vực Đạo",
        "title": "Lĩnh Vực",
        "gloss": "Lĩnh Vực — Mở Cõi Làm Chủ",
        "summary": "Triển Khai Lĩnh Vực mang địa thế L4 vào mọi trận chiến, đặt Vực Quy áp luật, Vực Áp đè chậm và phá giáp cùng Vực Hộ giảm thương hồi phục.",
    },
}


L10N_EN_DAO: dict[str, dict[str, str]] = {
    "bi_ngan": {
        "name": "Bỉ Ngạn Đạo",
        "title": "Bỉ Ngạn Hoa Khai",
        "gloss": "The Other Shore — the Far-Shore Flower Blooms",
        "summary": "Fire-and-Chaos spider lily bursts, Red Petals grown from lost health, River of Forgetting Silences, and sure escapes.",
    },
    "chuong": {
        "name": "Chưởng Đạo",
        "title": "Thiên Thủ",
        "gloss": "Palm — a Thousand Hands",
        "summary": "Shield-bypassing Internal Injury, rapid Palm Wind strikes, block-ignoring Force palms, and Burn-accelerated hands.",
    },
    "co": {
        "name": "Cô Đạo",
        "title": "Thiên Sát Cô Tinh",
        "gloss": "Solitude — the Lone Star of Calamity",
        "summary": "Power priced from walking alone: no companion, no sect, a single bonded weapon, and a cold heart immune to mind games.",
    },
    "hoa_lac": {
        "name": "Hoa Đạo",
        "title": "Lạc Hoa",
        "gloss": "Falling Petals — Petals with Intent",
        "summary": "Swirling Petal Rain trigger hits, phase-shifting Intent and Indifference, Fading Bloom buff payouts, and Lingering Scents.",
    },
    "hoang": {
        "name": "Hoàng Đạo",
        "title": "Nhân Hoàng",
        "gloss": "Sovereignty — Emperor of Men",
        "summary": "Imperial majesty that weakens lesser rivals, pre-fight Decrees, a growing treasury, regional tributes, and the Dragon Throne.",
    },
    "kiep": {
        "name": "Kiếp Đạo",
        "title": "Độ Kiếp",
        "gloss": "Calamity — Crossing the Calamity",
        "summary": "Self-imposed combat Trials, high-stakes breakthrough gambles, permanent Calamity Marks, and Calamity Qi forged from surviving disasters.",
    },
    "lien": {
        "name": "Liên Đạo",
        "title": "Thanh Liên",
        "gloss": "Lotus — Blue Lotus",
        "summary": "Cleansing debuffs into L5 power, a patient Lotus Throne ward of petals, stored Lotus Seed heals, and calming lotus scent.",
    },
    "phe": {
        "name": "Phệ Đạo",
        "title": "Thôn Thiên",
        "gloss": "Devouring — Swallowing Heaven",
        "summary": "Linh lực drains that starve enemy wards, starve-and-gorge Hunger bursts, pill toxicity turned to fuel, and soul-devouring maws.",
    },
    "quy": {
        "name": "Quỷ Đạo",
        "title": "U Minh",
        "gloss": "Ghosts — the Netherworld",
        "summary": "Soul-striking ghost companions, Possession that turns enemy arts on themselves, lingering Haunts, Ghost Fire, and the Ghost Gate.",
    },
    "tam": {
        "name": "Tâm Đạo",
        "title": "Vấn Tâm",
        "gloss": "The Heart — Questioning the Heart",
        "summary": "Turning heart-demon trials into permanent strength, forging an unshakable Dao Heart, seclusion clarity, and iron combat resolve.",
    },
    "thai_duong": {
        "name": "Thái Dương Đạo",
        "title": "Kim Ô",
        "gloss": "The Great Sun — the Golden Crow",
        "summary": "The arc of the solar day (Sunrise burst, High Noon peak, Sunset blaze), Fire-on-Light Exposed synergies, and the burning Corona aura.",
    },
    "the_oath": {
        "name": "Thệ Đạo",
        "title": "Thiên Thệ",
        "gloss": "Oaths — Oath to Heaven",
        "summary": "Lifelong self-oaths granting permanent power, heaven-enforced NPC contracts, sworn siblings, debts called in, and wrath on oath-breakers.",
    },
    "ti": {
        "name": "Ti Đạo",
        "title": "Hồng Tuyến",
        "gloss": "Threads — the Red Thread",
        "summary": "Prepared Web traps firing on enemy arts, stacking Bound threads, puppet-string counter strikes, silk body shields, and red threads of fate.",
    },
    "tinh_cam": {
        "name": "Tình Đạo",
        "title": "Thất Tình",
        "gloss": "Feeling — the Seven Feelings",
        "summary": "Swinging emotional moods — Joy haste on crits/heals, stacking Anger when struck, Sorrow curses, protective Love, and Fear hesitation.",
    },
    "vo_tinh": {
        "name": "Vô Tình Đạo",
        "title": "Thái Thượng Vong Tình",
        "gloss": "Heartless — the Highest Forget Feeling",
        "summary": "Unwavering flat Steady Power immune to combat swings, total immunity to heart demons and mind games, solitary strength, and stone resolve.",
    },
    "vuc": {
        "name": "Vực Đạo",
        "title": "Lĩnh Vực",
        "gloss": "Domain — the Unfolded Realm",
        "summary": "Mid-fight unfolded Domains bringing L4 ground anywhere, sovereign Domain Rules, crushing Slowed Time/Sundered pressure, and Sanctuary wards.",
    },
}



def _ce(
    way_id: str,
    rule: str,
    records: list[dict[str, Any]],
    *,
    counters: list[dict[str, Any]] | None = None,
    pool_more: dict[str, float] | None = None,
    approx: str | None = None,
    free_slots: dict[str, int] | None = None,
) -> dict[str, Any]:
    out: dict[str, Any] = {
        "rule": rule,
        "source": "The Way",
        "hosts": ["dao"],
        "host_dao": [way_id],
    }
    if approx:
        out["approx"] = approx
    if pool_more:
        out["pool_more"] = pool_more
    if counters:
        out["counters"] = counters
    if free_slots:
        out["free_slots"] = free_slots
    out["records"] = records
    return out


def _ce_out(way_id: str, rule: str, host: str) -> dict[str, Any]:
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
    # ---- 1. bi_ngan (19 effects) ----
    "Flower without Leaves": _ce(
        "bi_ngan",
        "Your Fire and Chaos hits adapt toward the foe's weaker defence, converting pressure across both types.",
        [
            {"id": "eff:Flower without Leaves fire", "on": "always",
             "do": [{"mod": {"convert_least_resisted": 0.5, "dtype": "fire"}}]},
            {"id": "eff:Flower without Leaves chaos", "on": "always",
             "do": [{"mod": {"convert_least_resisted": 0.5, "dtype": "chaos"}}]},
        ],
    ),
    "Lily Root": _ce(
        "bi_ngan",
        "Your Chaos hits apply 2 Burn stacks for 6 pulses and your Fire hits apply 2 Poison stacks for 6 pulses.",
        [
            {"id": "eff:Lily Root chaos", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "fire", "n": 2, "for": 6, "side": "foe"}}]},
            {"id": "eff:Lily Root fire", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "wood", "n": 2, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Blooming in Autumn": _ce(
        "bi_ngan",
        "After 30 s of fight, your Fire and Chaos hits deal L5 +12.",
        [
            {"id": "eff:Blooming in Autumn fire", "on": "always", "if": [{"read": "time", "op": ">=", "value": 30.0}],
             "do": [{"mod": {"L5": 12, "dtype": "fire"}}]},
            {"id": "eff:Blooming in Autumn chaos", "on": "always", "if": [{"read": "time", "op": ">=", "value": 30.0}],
             "do": [{"mod": {"L5": 12, "dtype": "chaos"}}]},
        ],
    ),
    "To the Other Shore": _ce(
        "bi_ngan",
        "Once per fight at 15% health, your escape channel fires automatically with +30 pp escape chance.",
        [
            {"id": "eff:To the Other Shore", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.15}],
             "do": [{"mod": {"escape": 30, "escape_instant": 1}}]},
        ],
    ),
    "Ferryman's Fee": _ce(
        "bi_ngan",
        "A failed escape restores 10% of max health.",
        [
            {"id": "eff:Ferryman's Fee", "on": "escape_failed", "limit": {"per_fight": 3},
             "do": [{"heal": {"share": 0.1}}]},
        ],
    ),
    "Mist on the River": _ce(
        "bi_ngan",
        "Pursuers cannot push your escape chance down; gain +12 pp escape chance.",
        [
            {"id": "eff:Mist on the River", "on": "always", "do": [{"mod": {"escape": 12}}]},
        ],
    ),
    "Forget": _ce(
        "bi_ngan",
        "Every 9 s, Silence the foe's most-slotted art form for 2 pulses.",
        [
            {"id": "eff:Forget", "on": "pulse", "limit": {"cooldown": 9.0},
             "if": [{"read": "time", "op": ">=", "value": 9.0}],
             "do": [{"status": {"id": "silence", "stacks": 1, "dur": 2, "no_lockout": True, "side": "foe"}}]},
        ],
    ),
    "Lost Thread": _ce(
        "bi_ngan",
        "Your soul hits delay the foe's next art timer by 0.3 s (with falloff).",
        [
            {"id": "eff:Lost Thread", "on": "soul_hit", "limit": {"cooldown": 2.0},
             "do": [{"timer": {"side": "foe", "which": "next", "by": 0.3}}]},
        ],
    ),
    "Meng's Soup": _ce(
        "bi_ngan",
        "The first curse you place each fight lasts 2 pulses longer.",
        [
            {"id": "eff:Meng's Soup", "on": "always", "if": [{"read": "time", "op": "<", "value": 15.0}],
             "do": [{"mod": {"status_dur": 50}}]},
        ],
    ),
    "Enlightened at the Edge": _ce_out(
        "bi_ngan",
        "Each fight won after falling below 15% health grants comprehension progress and removes 5 heart demon.",
        "tam_ma",
    ),
    "Unafraid": _ce(
        "bi_ngan",
        "Below 30% health, Silence and fear curses on you end sooner (+20 status resistance).",
        [
            {"id": "eff:Unafraid", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"mod": {"status_resist": 20}},
                    {"mod": {"status_immune": 1, "status": "silence"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "See the Shore": _ce_out(
        "bi_ngan",
        "Breakthrough chance +1 pp after winning a fight below 15% health.",
        "breakthrough",
    ),
    "Red Petals": _ce(
        "bi_ngan",
        "Each 10% max health lost grows 1 Petal; at Down each Petal bursts as Fire damage to the foe.",
        [
            {"id": "eff:Red Petals grow", "on": "was_hit", "if": [{"read": "own.hp_missing_share", "op": ">=", "value": 0.1}],
             "limit": {"per_pulse": 1}, "do": [{"counter": {"id": "bi_ngan_petals", "add": 1}}]},
            {"id": "eff:Red Petals burst", "on": "down", "limit": {"per_fight": 1},
             "if": [{"read": "own.counter.bi_ngan_petals", "op": ">=", "value": 1}],
             "do": [{"last_act_window": {"seconds": 3, "every": 1.0, "spend": "bi_ngan_petals", "hits": [{"c": 0.35, "dtype": "fire"}]}}]},
        ],
        counters=[{"id": "bi_ngan_petals", "cap": 10, "growing": True}],
    ),
    "Petal Shield": _ce(
        "bi_ngan",
        "Each grown Petal grants a body shield of 2% max health.",
        [
            {"id": "eff:Petal Shield", "on": "was_hit", "limit": {"cooldown": 3.0},
             "if": [{"read": "own.hp_missing_share", "op": ">=", "value": 0.1}],
             "do": [{"shield": {"body": 0.02}}]},
        ],
    ),
    "Early Bloom": _ce(
        "bi_ngan",
        "Once per fight at 5 Petals, release 2 Petals immediately as a Fire burst.",
        [
            {"id": "eff:Early Bloom", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "own.hp_missing_share", "op": ">=", "value": 0.5}],
             "do": [{"free_hit": {"c": 0.55, "dtype": "fire"}}]},
        ],
    ),
    "Death and Awakening, One Shore": _ce(
        "bi_ngan",
        "Red Petals burst at a Down refusal instead of the last act and save you once. Closes: Your health regeneration is dampened by 100 (halved).",
        [
            {"id": "eff:Death and Awakening, One Shore save", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.05}}, {"free_hit": {"c": 0.8, "dtype": "fire"}}]},
            {"id": "eff:Death and Awakening, One Shore closes", "on": "always", "fixed": True,
             "do": [{"mod": {"hregen_inc": -50}}]},
        ],
    ),
    "The Far-Shore Flower Blooms": _ce(
        "bi_ngan",
        "Red Petals grow twice as fast (per 5% max health lost) and hit harder. Closes: Your max health is 30% lower.",
        [
            {"id": "eff:The Far-Shore Flower Blooms", "on": "always",
             "scale": {"read": "own.hp_missing_share", "per": 0.05, "cap": 15},
             "do": [{"mod": {"L5": 3, "dtype": "fire"}}]},
        ],
        pool_more={"n_body": 0.7},
    ),
    "River without Return": _ce(
        "bi_ngan",
        "Forget fires every 6 s instead of every 9 s. Closes: You apply no curse other than Forget's Silence.",
        [
            {"id": "eff:River without Return", "on": "pulse", "limit": {"cooldown": 6.0},
             "if": [{"read": "time", "op": ">=", "value": 6.0}],
             "do": [{"status": {"id": "silence", "stacks": 1, "dur": 2, "no_lockout": True, "side": "foe"}}]},
        ],
    ),
    "The Other Shore": _ce(
        "bi_ngan",
        "To the Other Shore always succeeds when triggered. Closes: Fights you flee count as defeats for heart demon, doubled.",
        [
            {"id": "eff:The Other Shore", "on": "always", "do": [{"mod": {"escape_sure": 1, "escape_instant": 1}}]},
        ],
    ),

    # ---- 2. chuong (19 effects) ----
    "One Palm Fells a Mountain": _ce(
        "chuong",
        "Your Force palm hits ignore block and push the foe's next art timer back 0.5 s (once per 3 s).",
        [
            {"id": "eff:One Palm Fells a Mountain blk", "on": "always", "do": [{"mod": {"ignore_block": 1, "dtype": "force"}}]},
            {"id": "eff:One Palm Fells a Mountain delay", "on": "hit_landed", "filter": {"dtype": "force"},
             "limit": {"cooldown": 3.0}, "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}]},
        ],
    ),
    "Weighty": _ce(
        "chuong",
        "Your slow palm arts deal L5 +12.",
        [
            {"id": "eff:Weighty", "on": "always", "do": [{"mod": {"L5": 12, "tags": ["slow"]}}]},
        ],
    ),
    "Shockwave": _ce(
        "chuong",
        "When your palm hit breaks a ward shield, apply 1 Qi Disruption stack.",
        [
            {"id": "eff:Shockwave", "on": "hit_landed", "filter": {"dtype": "force"}, "limit": {"cooldown": 4.0},
             "if": [{"read": "foe.ward_share", "op": "<=", "value": 0.01}],
             "do": [{"status": {"id": "qi_disruption", "stacks": 1, "side": "foe"}}]},
        ],
    ),
    "Palm Wind": _ce(
        "chuong",
        "Each palm art hit grants 1 Wind buff stack for 4 pulses; at 10+ Wind buffs, palm hits also apply 2 Wind debuff stacks.",
        [
            {"id": "eff:Palm Wind gain", "on": "hit_landed", "filter": {"tags": ["palm"]}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "wind", "n": 1, "for": 4, "side": "own"}}]},
            {"id": "eff:Palm Wind gust", "on": "hit_landed", "filter": {"tags": ["palm"]}, "limit": {"per_pulse": 2},
             "if": [{"read": "own.buff.wind", "op": ">=", "value": 10}],
             "do": [{"stacks": {"el": "wind", "n": 2, "for": 4, "side": "foe"}}]},
        ],
    ),
    "Wind Pressure": _ce(
        "chuong",
        "Your palm hits pierce through enemy evade (+8 accuracy on palm hits).",
        [
            {"id": "eff:Wind Pressure", "on": "always", "do": [{"mod": {"acc": 8, "tags": ["palm"]}}]},
        ],
    ),
    "Light Palm": _ce(
        "chuong",
        "Your quick palm arts cost 20% less linh lực while you hold 5+ Wind buff stacks.",
        [
            {"id": "eff:Light Palm", "on": "always", "if": [{"read": "own.buff.wind", "op": ">=", "value": 5}],
             "do": [{"mod": {"cost_red": 0.2, "tags": ["palm"]}}]},
        ],
    ),
    "Internal Injury": _ce(
        "chuong",
        "Your palm hits lodge Internal Injury past shields, bursting every 3 s as unblocked Force damage.",
        [
            {"id": "eff:Internal Injury store", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "do": [{"store_damage": {"share": 0.3, "every": 3}}]},
        ],
    ),
    "Shaken Meridians": _ce(
        "chuong",
        "When Internal Injury bursts, apply 2 Stagnation stacks to the target.",
        [
            {"id": "eff:Shaken Meridians", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "foe.status.internal_injury", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "stagnation", "stacks": 2, "side": "foe"}}]},
        ],
    ),
    "Deep Palm": _ce(
        "chuong",
        "Your palm hits on a foe bearing Internal Injury penetrate +10 Force resistance.",
        [
            {"id": "eff:Deep Palm", "on": "always",
             "if": [{"read": "foe.status.internal_injury", "op": ">=", "value": 1}],
             "do": [{"mod": {"pen": 10, "dtype": "force", "tags": ["palm"]}}]},
        ],
    ),
    "Burning Palm": _ce(
        "chuong",
        "Your palm hits apply 3 Burn stacks for 6 pulses and gain +1% palm art speed per 5 Burn stacks on the foe (cap +30%).",
        [
            {"id": "eff:Burning Palm burn", "on": "hit_landed", "filter": {"tags": ["palm"]}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "fire", "n": 3, "for": 6, "side": "foe"}}]},
            {"id": "eff:Burning Palm speed", "on": "always",
             "scale": {"read": "foe.debuff.fire", "per": 5, "cap": 30},
             "do": [{"mod": {"art_speed": 1, "tags": ["palm"]}}]},
        ],
    ),
    "Hot Palm Hands": _ce(
        "chuong",
        "Your palm crits apply 5 extra Burn stacks for 6 pulses.",
        [
            {"id": "eff:Hot Palm Hands", "on": "crit", "filter": {"tags": ["palm"]}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "fire", "n": 5, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Branded": _ce(
        "chuong",
        "A target bearing 30+ Burn stacks takes L5 +12 from your palm hits.",
        [
            {"id": "eff:Branded", "on": "always", "if": [{"read": "foe.debuff.fire", "op": ">=", "value": 30}],
             "do": [{"mod": {"L5": 12, "tags": ["palm"]}}]},
        ],
    ),
    "A Thousand Hands": _ce(
        "chuong",
        "Every 5th palm hit lands an extra Force palm trigger strike (c_trig 0.6).",
        [
            {"id": "eff:A Thousand Hands count", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "do": [{"counter": {"id": "thien_thu_cnt", "add": 1}}]},
            {"id": "eff:A Thousand Hands strike", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "if": [{"read": "own.counter.thien_thu_cnt", "op": ">=", "value": 5}],
             "do": [{"free_hit": {"c": 0.6, "dtype": "force"}}, {"counter": {"id": "thien_thu_cnt", "set": 0}}]},
        ],
        counters=[{"id": "thien_thu_cnt", "cap": 5}],
    ),
    "Rhythm of Palms": _ce(
        "chuong",
        "Consecutive palm hits within 2 s build momentum: L5 +2 per stack (cap +20).",
        [
            {"id": "eff:Rhythm of Palms gain", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "do": [{"counter": {"id": "palm_rhythm", "add": 1}}]},
            {"id": "eff:Rhythm of Palms mod", "on": "always",
             "scale": {"read": "own.counter.palm_rhythm", "per": 1, "cap": 10},
             "do": [{"mod": {"L5": 2, "tags": ["palm"]}}]},
        ],
        counters=[{"id": "palm_rhythm", "cap": 10, "each_for": 2.0}],
    ),
    "Open Hand": _ce(
        "chuong",
        "Your basic attack strikes as a palm blow (+15% basic damage and speed).",
        [
            {"id": "eff:Open Hand", "on": "always", "do": [{"mod": {"basic_coef": 0.15, "basic_speed": 15}}]},
        ],
    ),
    "One Palm, a Mountain Falls": _ce(
        "chuong",
        "Internal Injury bursts every 2 s for double stored Force damage past shields. Closes: Your palm hits deal 30% less direct damage (L2 -30).",
        [
            {"id": "eff:One Palm, a Mountain Falls burst", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "do": [{"status": {"id": "internal_injury", "every": 2, "side": "foe"}},
                    {"store_damage": {"share": 0.3, "every": 2}}]},
            {"id": "eff:One Palm, a Mountain Falls closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -30, "tags": ["palm"]}}]},
        ],
    ),
    "Thousand-Hand Body": _ce(
        "chuong",
        "You may slot 2 extra quick palm arts and gain +25% quick palm speed. Closes: Your slow arts cannot be slotted and your basic attack deals 50% less.",
        [
            {"id": "eff:Thousand-Hand Body speed", "on": "always", "do": [{"mod": {"art_speed": 25, "tags": ["palm"]}}]},
            {"id": "eff:Thousand-Hand Body closes", "on": "always", "fixed": True, "do": [{"mod": {"basic_coef": -0.5}}]},
        ],
        free_slots={"palm": 2},
    ),
    "Palm of the Furnace": _ce(
        "chuong",
        "Hitting with a palm every 3 s freezes Burn batch timers on the target (cap 60). Closes: Your non-palm Fire hits deal 30% less (L2 -30).",
        [
            {"id": "eff:Palm of the Furnace hold", "on": "hit_landed", "filter": {"tags": ["palm"]},
             "limit": {"per_pulse": 1}, "do": [{"refresh": {"el": "fire", "side": "foe", "kind": "debuff", "hold": True}}]},
            {"id": "eff:Palm of the Furnace closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -30, "dtype": "fire", "not_tags": ["palm"]}}]},
        ],
    ),
    "Empty Hand": _ce(
        "chuong",
        "Your palm hits deal L5 +15 per empty art slot (modeled at +30 L5 barehanded). Closes: You cannot equip a weapon artifact.",
        [
            {"id": "eff:Empty Hand", "on": "always", "do": [{"mod": {"L5": 30, "tags": ["palm"]}}]},
            {"id": "eff:Empty Hand closes", "on": "always", "fixed": True, "do": [{"mod": {"L3": -50}}]},
        ],
    ),

    # ---- 3. co (18 effects) ----
    "Walk Alone": _ce(
        "co",
        "With no companion attached, your hits deal L5 +15.",
        [
            {"id": "eff:Walk Alone", "on": "always", "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Lone Wolf": _ce(
        "co",
        "With no companion attached, gain +10% art speed.",
        [
            {"id": "eff:Lone Wolf", "on": "always", "do": [{"mod": {"art_speed": 10}}]},
        ],
    ),
    "No One to Save": _ce(
        "co",
        "With no companion attached, at low health unleash a final retaliation strike.",
        [
            {"id": "eff:No One to Save", "on": "down", "limit": {"per_fight": 1},
             "do": [{"free_hit": {"c": 0.9, "dtype": "phys"}}]},
        ],
    ),
    "Rogue Cultivator": _ce(
        "co",
        "With no sect, technique learning is 20% faster and your hits deal +10% damage.",
        [
            {"id": "eff:Rogue Cultivator", "on": "always", "do": [{"mod": {"L5": 10}}]},
        ],
    ),
    "Nobody's Disciple": _ce_out(
        "co",
        "With no sect, market prices are never raised by sect enmities.",
        "sects",
    ),
    "Wanderer's Luck": _ce_out(
        "co",
        "With no sect, gain +10% fortunate encounters on the road.",
        "events",
    ),
    "The Lone Star": _ce(
        "co",
        "Seasons spent without companion or sect build Loneliness (cap 40): +0.5% crit damage and +0.1 pp crit chance each.",
        [
            {"id": "eff:The Lone Star", "on": "always", "do": [{"mod": {"crit": 4, "crit_mult": 20}}]},
        ],
    ),
    "Solitary Season": _ce_out(
        "co",
        "Loneliness accumulates twice as fast during seasons of seclusion.",
        "season_buff",
    ),
    "Ill-Starred": _ce(
        "co",
        "Your crits deal +15% crit damage against foes backed by allies or companions.",
        [
            {"id": "eff:Ill-Starred", "on": "always", "do": [{"mod": {"crit_mult": 15}}]},
        ],
    ),
    "The Lone Blade": _ce(
        "co",
        "With exactly one weapon artifact equipped, double its artifact attack bonus (+20 L1).",
        [
            {"id": "eff:The Lone Blade", "on": "always", "do": [{"mod": {"L1": 20}}]},
        ],
    ),
    "Light Pack": _ce(
        "co",
        "With one artifact equipped, unused thần thức bolsters your soul resistance (+10 soul res).",
        [
            {"id": "eff:Light Pack", "on": "always", "do": [{"mod": {"soul_res": 10}}]},
        ],
    ),
    "Blade Remembers": _ce(
        "co",
        "Your lone weapon gains +1% attack per defeated cultivator (cap +20%).",
        [
            {"id": "eff:Blade Remembers", "on": "always",
             "scale": {"read": "own.life.kill_count", "per": 1, "cap": 20},
             "do": [{"mod": {"L1": 1}}]},
        ],
    ),
    "Cold Heart": _ce(
        "co",
        "Immune to grief and loss heart demon; fear and charm effects fail against you.",
        [
            {"id": "eff:Cold Heart", "on": "always",
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "Indifference": _ce(
        "co",
        "Charmed effects on you are refused.",
        [
            {"id": "eff:Indifference", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "charmed"}}]},
        ],
    ),
    "Frost Gaze": _ce(
        "co",
        "The foe's opening burst is blunted (-15% damage taken for the first 3 s).",
        [
            {"id": "eff:Frost Gaze", "on": "always", "if": [{"read": "time", "op": "<", "value": 3.0}],
             "do": [{"mod": {"dampen_taken": 15}}]},
        ],
    ),
    "Alone under Heaven": _ce(
        "co",
        "Walk Alone rises to L5 +35 and grants +10% max health. Closes: You can never attach a companion or join a sect.",
        [
            {"id": "eff:Alone under Heaven", "on": "always", "do": [{"mod": {"L5": 35}}]},
            {"id": "eff:Alone under Heaven closes", "on": "always", "fixed": True, "do": [{"mod": {"companion_power": -100}}]},
        ],
        pool_more={"n_body": 1.1},
    ),
    "Lone Star of Calamity": _ce(
        "co",
        "Loneliness has no cap, granting enduring crit mastery. Closes: Friendly NPC fortune encounters are halved.",
        [
            {"id": "eff:Lone Star of Calamity", "on": "always", "do": [{"mod": {"crit": 8, "crit_mult": 40}}]},
        ],
    ),
    "Blade and Shadow": _ce(
        "co",
        "The Lone Blade's attack bonus rises to +200% (+40 L1). Closes: You can equip only one artifact of any role (no armour).",
        [
            {"id": "eff:Blade and Shadow", "on": "always", "do": [{"mod": {"L1": 40}}]},
            {"id": "eff:Blade and Shadow closes", "on": "always", "fixed": True, "do": [{"mod": {"no_body_shield": 1}}]},
        ],
    ),

    # ---- 4. hoa_lac (18 effects) ----
    "Falling with Intent": _ce(
        "hoa_lac",
        "For the first 20 s, your crits scatter 3 Petal trigger hits (c_trig 0.15 each).",
        [
            {"id": "eff:Falling with Intent", "on": "crit", "limit": {"per_pulse": 1},
             "if": [{"read": "time", "op": "<=", "value": 20.0}],
             "do": [{"free_hit": {"c": 0.45, "dtype": "same"}}]},
        ],
    ),
    "First Petal": _ce(
        "hoa_lac",
        "Your first art hit each fight crits for certain.",
        [
            {"id": "eff:First Petal", "on": "fight_start", "do": [{"mod": {"sure_crit": 1, "for": 5}}]},
        ],
    ),
    "Intent Shown": _ce(
        "hoa_lac",
        "Each crit grants +1% crit damage for the fight (cap +20%).",
        [
            {"id": "eff:Intent Shown gain", "on": "crit", "do": [{"counter": {"id": "intent_crits", "add": 1}}]},
            {"id": "eff:Intent Shown mod", "on": "always",
             "scale": {"read": "own.counter.intent_crits", "per": 1, "cap": 20},
             "do": [{"mod": {"crit_mult": 1}}]},
        ],
        counters=[{"id": "intent_crits", "cap": 20}],
    ),
    "Water Flows On": _ce(
        "hoa_lac",
        "After 20 s, gain +10 pp evade and each evade heals 1% of max health.",
        [
            {"id": "eff:Water Flows On evade", "on": "always", "if": [{"read": "time", "op": ">=", "value": 20.0}],
             "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Water Flows On heal", "on": "evaded", "limit": {"per_pulse": 2},
             "if": [{"read": "time", "op": ">=", "value": 20.0}],
             "do": [{"heal": {"share": 0.01}}]},
        ],
    ),
    "Let It Go": _ce(
        "hoa_lac",
        "After 20 s, gain +20 status resistance as curses slide past you.",
        [
            {"id": "eff:Let It Go", "on": "always", "if": [{"read": "time", "op": ">=", "value": 20.0}],
             "do": [{"mod": {"status_resist": 20}}]},
        ],
    ),
    "Two Halves": _ce(
        "hoa_lac",
        "With Falling with Intent and Water Flows On, tune the switch time and gain +6% art speed.",
        [
            {"id": "eff:Two Halves", "on": "always", "do": [{"mod": {"art_speed": 6}}]},
        ],
    ),
    "Petal Rain": _ce(
        "hoa_lac",
        "Each art hit scatters Petal trigger hits scaled to its cooldown (c_trig 0.12 each, inside trig_budget).",
        [
            {"id": "eff:Petal Rain", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_pulse": 2},
             "do": [{"free_hit": {"c": 0.24, "dtype": "same"}}]},
        ],
    ),
    "Wind-Borne": _ce(
        "hoa_lac",
        "Your Petal art hits apply 1 Wind debuff stack for 4 pulses.",
        [
            {"id": "eff:Wind-Borne", "on": "hit_landed", "filter": {"kind": "art"}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "wind", "n": 1, "for": 4, "side": "foe"}}]},
        ],
    ),
    "Thorned Petals": _ce(
        "hoa_lac",
        "Every 3rd hit applies 1 Bleed stack to the foe.",
        [
            {"id": "eff:Thorned Petals count", "on": "hit_landed", "do": [{"counter": {"id": "thorned_cnt", "add": 1}}]},
            {"id": "eff:Thorned Petals bleed", "on": "hit_landed",
             "if": [{"read": "own.counter.thorned_cnt", "op": ">=", "value": 3}],
             "do": [{"status": {"id": "bleed", "stacks": 1, "side": "foe"}}, {"counter": {"id": "thorned_cnt", "set": 0}}]},
        ],
        counters=[{"id": "thorned_cnt", "cap": 3}],
    ),
    "Fading Bloom": _ce(
        "hoa_lac",
        "When your timed buff batches end or fade, each lost stack charges L5 +1 on your next hit (cap +30).",
        [
            {"id": "eff:Fading Bloom decay", "on": "always",
             "do": [{"mod": {"batch_decay_share": 0.15, "kind": "buff"}}]},
            {"id": "eff:Fading Bloom gain", "on": "batch_ended", "filter": {"kind": "buff"},
             "scale": {"read": "event.stacks", "per": 1},
             "do": [{"counter": {"id": "fading_charge", "add": 1}}]},
            {"id": "eff:Fading Bloom mod", "on": "always",
             "scale": {"read": "own.counter.fading_charge", "per": 1, "cap": 30},
             "do": [{"mod": {"L5": 1}}]},
            {"id": "eff:Fading Bloom spend", "on": "hit_landed", "filter": {"kind": "art"},
             "if": [{"read": "own.counter.fading_charge", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "fading_charge", "set": 0}}]},
        ],
        counters=[{"id": "fading_charge", "cap": 30}],
    ),
    "Lingering Colour": _ce(
        "hoa_lac",
        "Your buff batches last +25% longer before beginning to fade.",
        [
            {"id": "eff:Lingering Colour", "on": "always", "do": [{"mod": {"stack_dur": 25}}]},
        ],
    ),
    "Petals Fall Softly": _ce(
        "hoa_lac",
        "When a buff batch ends, restore 1% of max health.",
        [
            {"id": "eff:Petals Fall Softly", "on": "batch_ended", "limit": {"per_pulse": 2},
             "do": [{"heal": {"share": 0.01}}]},
        ],
    ),
    "Lingering Scent": _ce(
        "hoa_lac",
        "Debuffs and curses you apply linger after expiry (+35% status duration and lingering haze).",
        [
            {"id": "eff:Lingering Scent", "on": "always", "do": [{"mod": {"status_dur": 35}}]},
        ],
    ),
    "Faint Trace": _ce(
        "hoa_lac",
        "Your curses last +25% longer (within the 5-pulse clamp).",
        [
            {"id": "eff:Faint Trace", "on": "always", "do": [{"mod": {"status_dur": 25}}]},
        ],
    ),
    "Scent of Spring": _ce(
        "hoa_lac",
        "Over-healing lingers as +0.5% max health regeneration for 2 pulses.",
        [
            {"id": "eff:Scent of Spring", "on": "heal_overflow", "limit": {"per_pulse": 1},
             "do": [{"mod": {"hregen": 0.005, "for": 2}}]},
        ],
    ),
    "Beautiful Because It Falls": _ce(
        "hoa_lac",
        "Petal Rain scatters extra Petal trigger hits on every art firing outside normal cadence. Closes: Your arts' direct hits deal 40% less (L2 -40).",
        [
            {"id": "eff:Beautiful Because It Falls petals", "on": "art_fired", "limit": {"per_pulse": 3},
             "do": [{"free_hit": {"c": 0.45, "dtype": "phys"}}]},
            {"id": "eff:Beautiful Because It Falls closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -40}}]},
        ],
    ),
    "Never Quite Gone": _ce(
        "hoa_lac",
        "Lingering Scent holds +70% status duration and re-applies fading curses. Closes: Your direct hits deal 15% less (L2 -15) as initial shock softens.",
        [
            {"id": "eff:Never Quite Gone", "on": "always", "do": [{"mod": {"status_dur": 70}}]},
            {"id": "eff:Never Quite Gone closes", "on": "always", "fixed": True, "do": [{"mod": {"L2": -15}}]},
        ],
    ),
    "The Last Bloom": _ce(
        "hoa_lac",
        "Fading Bloom's L5 charge loses its cap and stacks freely as buffs decay. Closes: Your newly gained buff stacks start 30% smaller.",
        [
            {"id": "eff:The Last Bloom gain", "on": "batch_ended", "filter": {"kind": "buff"},
             "scale": {"read": "event.stacks", "per": 1},
             "do": [{"counter": {"id": "last_bloom_charge", "add": 1}}]},
            {"id": "eff:The Last Bloom mod", "on": "always",
             "scale": {"read": "own.counter.last_bloom_charge", "per": 1},
             "do": [{"mod": {"L5": 1}}]},
            {"id": "eff:The Last Bloom spend", "on": "hit_landed", "filter": {"kind": "art"},
             "if": [{"read": "own.counter.last_bloom_charge", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "last_bloom_charge", "set": 0}}]},
            {"id": "eff:The Last Bloom closes", "on": "always", "fixed": True, "do": [{"mod": {"stack_more": -30}}]},
        ],
        counters=[{"id": "last_bloom_charge"}],
    ),

    # ---- 5. hoang (17 effects) ----
    "Imperial Majesty": _ce(
        "hoang",
        "Foes of lesser renown deal 10% dampened damage to you and suffer Slowed Time for the first 10 s.",
        [
            {"id": "eff:Imperial Majesty aura", "on": "always",
             "if": [{"read": "own.life.renown", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 10}}]},
            {"id": "eff:Imperial Majesty slow", "on": "fight_start",
             "if": [{"read": "own.life.renown", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "slowed_time", "stacks": 2, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Bow Before Me": _ce(
        "hoang",
        "The foe's first hit each fight is dampened by 30%.",
        [
            {"id": "eff:Bow Before Me", "on": "fight_start", "do": [{"mod": {"dampen_taken": 30, "for": 3}}]},
        ],
    ),
    "Unbending Crown": _ce(
        "hoang",
        "Fear and charm effects on you are refused.",
        [
            {"id": "eff:Unbending Crown", "on": "always",
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "The Treasury": _ce_out(
        "hoang",
        "Collect 10% of earned spirit stones into a personal treasury growing 5% a year.",
        "economy",
    ),
    "Royal Credit": _ce_out(
        "hoang",
        "Shops extend credit to you up to a full season's income.",
        "economy",
    ),
    "Spend to Rule": _ce(
        "hoang",
        "Spending treasury funds before a fight grants L4 +12.",
        [
            {"id": "eff:Spend to Rule", "on": "always", "do": [{"mod": {"L4": 12}}]},
        ],
    ),
    "Decree": _ce(
        "hoang",
        "At fight start issue an Imperial Decree: slow the foe (3 Slowed Time) and delay its opening art by 1.5 s.",
        [
            {"id": "eff:Decree no_haste", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.no_haste", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "slowed_time", "stacks": 3, "dur": 5, "side": "foe"}},
                    {"timer": {"side": "foe", "which": "next", "by": 1.5}}]},
            {"id": "eff:Decree no_mercy", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.no_mercy", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "withering", "stacks": 1, "dur": 5, "side": "foe"}}]},
            {"id": "eff:Decree no_retreat", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.no_retreat", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "bound", "stacks": 1, "dur": 5, "side": "foe"}}]},
            {"id": "eff:Decree no_retreat lock", "on": "always",
             "if": [{"read": "own.life.prep.hoang_decree.no_retreat", "op": ">=", "value": 1}],
             "do": [{"mod": {"lock": 1}}]},
            {"id": "eff:Decree kneel", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.kneel", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 4, "side": "foe"}},
                    {"status": {"id": "weighed", "stacks": 1, "dur": 4, "side": "foe"}}]},
            {"id": "eff:Decree", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.count", "op": "<=", "value": 0}],
             "do": [{"status": {"id": "slowed_time", "stacks": 3, "dur": 5, "side": "foe"}},
                    {"timer": {"side": "foe", "which": "next", "by": 1.5}}]},
        ],
    ),
    "Quick Decree": _ce(
        "hoang",
        "Your Decrees fire even in ambushes and apply Withering at fight start.",
        [
            {"id": "eff:Quick Decree", "on": "fight_start",
             "do": [{"status": {"id": "withering", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Long Decree": _ce(
        "hoang",
        "Your Decrees endure longer (+25% curse duration).",
        [
            {"id": "eff:Long Decree", "on": "always", "do": [{"mod": {"status_dur": 25}}]},
        ],
    ),
    "Receive Tribute": _ce_out(
        "hoang",
        "Each region where you hold supremacy sends an annual tribute item.",
        "world_db",
    ),
    "Lesser Tribute": _ce_out(
        "hoang",
        "Protected villages deliver spirit herbs each season.",
        "world_map",
    ),
    "Tribute of Arts": _ce_out(
        "hoang",
        "Once per realm, regional tribute includes a rare technique scroll.",
        "loot",
    ),
    "The Seat of Power": _ce(
        "hoang",
        "At your seat of power, damage taken is dampened by 25%.",
        [
            {"id": "eff:The Seat of Power", "on": "always", "if": [{"read": "own.field_up", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 25}}]},
        ],
    ),
    "Palace Array": _ce_out(
        "hoang",
        "Formations guarding your seat require zero upkeep.",
        "formation_upkeep",
    ),
    "Audience": _ce_out(
        "hoang",
        "Travelling NPCs visit your seat bearing trade and quest offers.",
        "events",
    ),
    "All under Heaven": _ce(
        "hoang",
        "Imperial Majesty dampens all same-realm foes by 20% regardless of renown. Closes: Higher-realm foes deal 15% more damage to you (you refuse to bow).",
        [
            {"id": "eff:All under Heaven", "on": "always", "do": [{"mod": {"dampen_taken": 20}}]},
        ],
    ),
    "Son of Heaven": _ce(
        "hoang",
        "Issue two Decrees at once, opening fights with Slowed Time, Withering, and Exposed. Closes: Every defeat forfeits 20% of your treasury.",
        [
            {"id": "eff:Son of Heaven dual", "on": "always",
             "if": [{"read": "own.life.prep.hoang_decree.count", "op": ">=", "value": 2}],
             "do": [{"mod": {"L5": 8}}]},
            {"id": "eff:Son of Heaven", "on": "fight_start",
             "if": [{"read": "own.life.prep.hoang_decree.count", "op": "<", "value": 2}],
             "do": [{"status": {"id": "slowed_time", "stacks": 3, "dur": 5, "side": "foe"}},
                    {"status": {"id": "withering", "stacks": 1, "dur": 4, "side": "foe"}},
                    {"status": {"id": "exposed", "stacks": 1, "dur": 3, "side": "foe"}}]},
        ],
    ),

    # ---- 6. kiep (19 effects) ----
    "Court Disaster": _ce(
        "kiep",
        "Take up to 3 pre-fight Trials; winning against equal or higher realm earns permanent Calamity Marks.",
        [
            {"id": "eff:Court Disaster", "on": "always",
             "scale": {"read": "own.life.calamity_marks", "per": 1, "cap": 30},
             "do": [{"mod": {"L2": 0.3}}]},
            {"id": "eff:Court Disaster trials", "on": "always",
             "scale": {"read": "own.life.prep.kiep_trials.count", "per": 1, "cap": 5},
             "do": [{"mod": {"L5": 4}}]},
            {"id": "eff:Court Disaster trials_n", "on": "always",
             "scale": {"read": "own.life.prep.kiep_trials", "per": 1, "cap": 5},
             "do": [{"mod": {"L5": 4}}]},
            {"id": "eff:Court Disaster half_qi", "on": "always",
             "if": [{"read": "own.life.prep.kiep_trials.half_qi", "op": ">=", "value": 1}],
             "do": [{"mod": {"cost_red": -0.5}}]},
            {"id": "eff:Court Disaster no_wards", "on": "always",
             "if": [{"read": "own.life.prep.kiep_trials.no_wards", "op": ">=", "value": 1}],
             "do": [{"mod": {"ward_pct": -100}}]},
            {"id": "eff:Court Disaster seventy_hp", "on": "always",
             "if": [{"read": "own.life.prep.kiep_trials.seventy_hp", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": -30}}]},
            {"id": "eff:Court Disaster foe_buffs", "on": "fight_start",
             "if": [{"read": "own.life.prep.kiep_trials.foe_buffs", "op": ">=", "value": 1}],
             "do": [{"stacks": {"el": "fire", "n": 5, "for": 8, "side": "foe", "kind": "buff"}}]},
            {"id": "eff:Court Disaster realm_up", "on": "always",
             "if": [{"read": "own.life.prep.kiep_trials.realm_up", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": -10, "L2": -10}}]},
        ],
    ),
    "Easy Trial": _ce(
        "kiep",
        "Your first Trial handicap each fight is half as harsh.",
        [
            {"id": "eff:Easy Trial", "on": "always",
             "if": [{"any": [
                 {"read": "own.life.prep.kiep_trials.count", "op": ">=", "value": 1},
                 {"read": "own.life.prep.kiep_trials", "op": ">=", "value": 1},
             ]}],
             "do": [{"mod": {"dampen_taken": 10, "ward_pct": 25}}]},
        ],
    ),
    "Brave Heart": _ce(
        "kiep",
        "Fighting under self-imposed Trials grants L5 +16.",
        [
            {"id": "eff:Brave Heart", "on": "always",
             "scale": {"read": "own.life.prep.kiep_trials.count", "per": 1, "cap": 5},
             "do": [{"mod": {"L5": 8}}]},
            {"id": "eff:Brave Heart n", "on": "always",
             "scale": {"read": "own.life.prep.kiep_trials", "per": 1, "cap": 5},
             "do": [{"mod": {"L5": 8}}]},
        ],
    ),
    "All or Nothing": _ce_out(
        "kiep",
        "Gamble on a breakthrough at -10 pp chance to claim 3 bonus skill points on success.",
        "breakthrough",
    ),
    "Fall Softly": _ce_out(
        "kiep",
        "Failed breakthroughs cost 25% less lifespan.",
        "lifespan",
    ),
    "Try Again Sooner": _ce_out(
        "kiep",
        "Cooldown after a failed breakthrough is 30% shorter.",
        "breakthrough",
    ),
    "What Does Not Kill": _ce_out(
        "kiep",
        "Winning a fight below 10% health against an equal or higher realm foe grants a permanent Calamity Mark.",
        "world_db",
    ),
    "Aftermath Calm": _ce_out(
        "kiep",
        "After surviving a tribulation, gain a season of +10% cultivation speed.",
        "season_buff",
    ),
    "Lessons": _ce_out(
        "kiep",
        "After surviving a defeat, deal +15% damage in your rematch against that foe.",
        "world_db",
    ),
    "Calamity Qi": _ce(
        "kiep",
        "Surviving near-death (<25% HP), Down refusals, or tribulation waves grants Calamity stacks (cap 9): -4% art cost and L5 +5 each.",
        [
            {"id": "eff:Calamity Qi wounded", "on": "wounded", "do": [{"counter": {"id": "calamity_qi", "add": 2}}]},
            {"id": "eff:Calamity Qi refused", "on": "refused", "do": [{"counter": {"id": "calamity_qi", "add": 2}}]},
            {"id": "eff:Calamity Qi trib", "on": "was_hit", "limit": {"cooldown": 4.0},
             "if": [{"read": "tag.tribulation", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "calamity_qi", "add": 1}}]},
            {"id": "eff:Calamity Qi mod", "on": "always",
             "scale": {"read": "own.counter.calamity_qi", "per": 1, "cap": 9},
             "do": [{"mod": {"L5": 5, "cost_red": 0.03}}]},
        ],
        counters=[{"id": "calamity_qi", "cap": 9, "growing": True}],
    ),
    "Tribulation Drinker": _ce(
        "kiep",
        "In a tribulation fight, each lightning hit survived refills 5% max linh lực.",
        [
            {"id": "eff:Tribulation Drinker", "on": "was_hit", "filter": {"dtype": "lightning"}, "limit": {"per_pulse": 1},
             "if": [{"read": "tag.tribulation", "op": ">=", "value": 1}],
             "do": [{"gain_qi": {"share": 0.05}}]},
        ],
    ),
    "Disaster Ward": _ce(
        "kiep",
        "At 5+ Calamity stacks, gain +25 status resistance.",
        [
            {"id": "eff:Disaster Ward", "on": "always", "if": [{"read": "own.counter.calamity_qi", "op": ">=", "value": 5}],
             "do": [{"mod": {"status_resist": 25}}]},
        ],
        counters=[{"id": "calamity_qi", "cap": 18, "growing": True}],
    ),
    "Ten Thousand Trials": _ce(
        "kiep",
        "Calamity Marks cap rises to 60; at 30+ Marks gain broad all-damage resistance (+12 resist).",
        [
            {"id": "eff:Ten Thousand Trials", "on": "always",
             "if": [{"read": "own.life.calamity_marks", "op": ">=", "value": 30}],
             "scale": {"read": "own.life.calamity_marks", "per": 1, "cap": 60},
             "do": [{"mod": {"resist": 0.2}}]},
        ],
    ),
    "Mark of Survival": _ce(
        "kiep",
        "Each tribulation survived grants 2 Calamity Marks instead of 1.",
        [
            {"id": "eff:Mark of Survival", "on": "always",
             "scale": {"read": "own.life.tribulations_survived", "per": 1, "cap": 30},
             "do": [{"mod": {"L2": 0.3}}]},
        ],
    ),
    "Trial Memory": _ce_out(
        "kiep",
        "Calamity Marks are never lost when a breakthrough fails.",
        "breakthrough",
    ),
    "Every Calamity Makes You Stronger": _ce(
        "kiep",
        "Calamity Marks grant +0.5% damage each (modeled as L2 +15 when battle-scarred). Closes: You lose 6 Calamity Marks for each fight you lose.",
        [
            {"id": "eff:Every Calamity Makes You Stronger", "on": "always",
             "scale": {"read": "own.life.calamity_marks", "per": 1, "cap": 60},
             "do": [{"mod": {"L2": 0.5}}]},
        ],
    ),
    "Walk Into the Storm": _ce(
        "kiep",
        "Take up to 5 Trials per fight for L5 +30 and rapid Calamity Mark growth. Closes: You must accept at least 1 Trial in every foreseen fight.",
        [
            {"id": "eff:Walk Into the Storm", "on": "always",
             "if": [{"any": [
                 {"read": "own.life.prep.kiep_trials.count", "op": ">=", "value": 1},
                 {"read": "own.life.prep.kiep_trials", "op": ">=", "value": 1},
             ]}],
             "do": [{"mod": {"L5": 30}}]},
        ],
    ),
    "Heaven's Gambler": _ce_out(
        "kiep",
        "All or Nothing rewards 5 free skill points on breakthrough success. Closes: A failed Gamble costs 10% of your Calamity Marks.",
        "breakthrough",
    ),
    "Calamity Incarnate": _ce(
        "kiep",
        "Every Calamity Qi event grants 2 stacks and raises the stack cap to 18. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:Calamity Incarnate gain", "on": "was_hit", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"counter": {"id": "calamity_qi", "add": 2}}]},
            {"id": "eff:Calamity Incarnate mod", "on": "always",
             "scale": {"read": "own.counter.calamity_qi", "per": 1, "cap": 18},
             "do": [{"mod": {"L5": 4}}]},
        ],
        counters=[{"id": "calamity_qi", "cap": 18, "growing": True}],
        pool_more={"n_body": 0.75},
    ),

    # ---- 7. lien (19 effects) ----
    "Out of the Mud": _ce(
        "lien",
        "Each cleanse event grants L5 +4 for 10 s (stacking up to +40).",
        [
            {"id": "eff:Out of the Mud gain", "on": "cleansed", "do": [{"counter": {"id": "mud_bloom", "add": 1}}]},
            {"id": "eff:Out of the Mud mod", "on": "always",
             "scale": {"read": "own.counter.mud_bloom", "per": 1, "cap": 10},
             "do": [{"mod": {"L5": 4}}]},
        ],
        counters=[{"id": "mud_bloom", "cap": 10, "each_for": 10.0}],
    ),
    "Untouched": _ce(
        "lien",
        "Each cleanse you perform removes 1 additional debuff stack.",
        [
            {"id": "eff:Untouched", "on": "cleansed", "limit": {"per_pulse": 1},
             "do": [{"cleanse": {"n": 1}}]},
        ],
    ),
    "Bloom in Dirt": _ce(
        "lien",
        "While you carry 3+ distinct statuses, your health regeneration is 50% higher.",
        [
            {"id": "eff:Bloom in Dirt", "on": "always", "if": [{"read": "own.distinct_statuses", "op": ">=", "value": 3}],
             "do": [{"mod": {"hregen_inc": 50}}]},
        ],
    ),
    "Pure Water": _ce(
        "lien",
        "Every 8 s, automatically cleanse up to 15 debuff stacks from yourself.",
        [
            {"id": "eff:Pure Water", "on": "pulse", "limit": {"cooldown": 8.0},
             "if": [{"read": "time", "op": ">=", "value": 8.0}],
             "do": [{"cleanse": {"n": 15}}]},
        ],
    ),
    "Purifying Heal": _ce(
        "lien",
        "Heals restoring 5%+ max health also cleanse 2 debuff stacks.",
        [
            {"id": "eff:Purifying Heal", "on": "heal_restored", "limit": {"per_pulse": 2},
             "if": [{"read": "event.share", "op": ">=", "value": 0.05}],
             "do": [{"cleanse": {"n": 2}}]},
        ],
    ),
    "Clean Breath": _ce(
        "lien",
        "Immune to Stagnation dampening your recovery.",
        [
            {"id": "eff:Clean Breath", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "stagnation"}}]},
        ],
    ),
    "Lotus Throne": _ce(
        "lien",
        "Each pulse untouched grows 1 Lotus Petal (cap 9), growing ward shields each pulse; direct health hits shed 2 Petals.",
        [
            {"id": "eff:Lotus Throne grow", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 1.0}],
             "do": [{"counter": {"id": "lotus_petals", "add": 1}}, {"ward_grow": {"share": 0.02, "of": "hp"}}]},
            {"id": "eff:Lotus Throne shed", "on": "was_hit", "if": [{"read": "event.amount", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "lotus_petals", "add": -2}}]},
        ],
        counters=[{"id": "lotus_petals", "cap": 9, "growing": True}],
    ),
    "Opening Petals": _ce(
        "lien",
        "Start each fight with 3 Lotus Throne Petals already open.",
        [
            {"id": "eff:Opening Petals", "on": "fight_start",
             "do": [{"counter": {"id": "lotus_petals", "add": 3}}, {"ward_grow": {"share": 0.04, "of": "hp"}}]},
        ],
        counters=[{"id": "lotus_petals", "cap": 15, "growing": True}],
    ),
    "Closed Bud": _ce(
        "lien",
        "At 9 Lotus Petals, gain +25 status resistance.",
        [
            {"id": "eff:Closed Bud", "on": "always", "if": [{"read": "own.counter.lotus_petals", "op": ">=", "value": 9}],
             "do": [{"mod": {"status_resist": 25}}]},
        ],
        counters=[{"id": "lotus_petals", "cap": 15, "growing": True}],
    ),
    "Lotus Seeds": _ce(
        "lien",
        "Every 6 s grow 1 Seed (cap 5); dropping below 35% health eats a Seed to heal 12% max health (up to 3 per fight).",
        [
            {"id": "eff:Lotus Seeds grow", "on": "pulse", "limit": {"cooldown": 6.0},
             "if": [{"read": "time", "op": ">=", "value": 6.0}],
             "do": [{"counter": {"id": "lotus_seeds", "add": 1}}]},
            {"id": "eff:Lotus Seeds eat", "on": "was_hit", "limit": {"per_fight": 3, "cooldown": 2.0},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.35}, {"read": "own.counter.lotus_seeds", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "lotus_seeds", "add": -1}}, {"heal": {"share": 0.12}}]},
        ],
        counters=[{"id": "lotus_seeds", "cap": 5}],
    ),
    "Seed Ready": _ce(
        "lien",
        "Start each fight with 1 Lotus Seed ready.",
        [
            {"id": "eff:Seed Ready", "on": "fight_start", "do": [{"counter": {"id": "lotus_seeds", "add": 1}}]},
        ],
        counters=[{"id": "lotus_seeds", "cap": 5}],
    ),
    "Bitter Heart": _ce(
        "lien",
        "Eating a Lotus Seed also cleanses 3 debuff stacks.",
        [
            {"id": "eff:Bitter Heart", "on": "heal_restored", "limit": {"per_pulse": 1},
             "if": [{"read": "event.share", "op": ">=", "value": 0.1}],
             "do": [{"cleanse": {"n": 3}}]},
        ],
    ),
    "Calming Scent": _ce(
        "lien",
        "Every 3 s, apply 1 Slowed Time stack to the foe to calm its tempo.",
        [
            {"id": "eff:Calming Scent", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "time", "op": ">=", "value": 3.0}],
             "do": [{"status": {"id": "slowed_time", "stacks": 1, "dur": 5, "side": "foe"}},
                    {"counter": {"side": "foe", "tag": "growing", "add": -1}}]},
        ],
    ),
    "Clear Mind in Battle": _ce_out(
        "lien",
        "Heart demon gained from fights is 30% lower.",
        "tam_ma",
    ),
    "Soothing": _ce(
        "lien",
        "Fear and charm effects cannot take hold on you.",
        [
            {"id": "eff:Soothing", "on": "always",
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "Untouched by the Mud": _ce(
        "lien",
        "Cleanse 3 debuff stacks every pulse automatically, feeding Out of the Mud. Closes: Your hits deal 25% less (L2 -25).",
        [
            {"id": "eff:Untouched by the Mud cleanse", "on": "pulse", "do": [{"cleanse": {"n": 3}}]},
            {"id": "eff:Untouched by the Mud closes", "on": "always", "fixed": True, "do": [{"mod": {"L2": -25}}]},
        ],
    ),
    "Blue Lotus Throne": _ce(
        "lien",
        "Lotus Throne grows 2 Petals per untouched pulse up to cap 15. Closes: Your arts cost 20% more linh lực.",
        [
            {"id": "eff:Blue Lotus Throne grow", "on": "pulse", "if": [{"read": "own.since_hit", "op": ">=", "value": 1.0}],
             "do": [{"counter": {"id": "lotus_petals", "add": 2}}, {"ward_grow": {"share": 0.03, "of": "hp"}}]},
            {"id": "eff:Blue Lotus Throne closes", "on": "always", "fixed": True, "do": [{"mod": {"cost_red": -0.2}}]},
        ],
        counters=[{"id": "lotus_petals", "cap": 15, "growing": True}],
    ),
    "Seed of Rebirth": _ce(
        "lien",
        "At the Down step, consume all grown Seeds to refuse Down and heal 12% per Seed. Closes: Lotus Seeds grow slower (every 9 s instead of 6 s).",
        [
            {"id": "eff:Seed of Rebirth", "on": "down", "limit": {"per_fight": 1},
             "if": [{"read": "own.counter.lotus_seeds", "op": ">=", "value": 1}],
             "do": [{"refuse_down": {"hp_share": 0.05}}, {"heal": {"share": 0.25}}, {"counter": {"id": "lotus_seeds", "set": 0}}]},
        ],
        counters=[{"id": "lotus_seeds", "cap": 5}],
    ),
    "Heart of the Lotus": _ce(
        "lien",
        "Immune to heart demon in fights and gain +40 status resistance. Closes: Your hits deal 15% less (L2 -15).",
        [
            {"id": "eff:Heart of the Lotus", "on": "always", "do": [{"mod": {"status_resist": 40}}]},
            {"id": "eff:Heart of the Lotus closes", "on": "always", "fixed": True, "do": [{"mod": {"L2": -15}}]},
        ],
    ),

    # ---- 8. phe (19 effects) ----
    "Swallow Heaven": _ce(
        "phe",
        "Your Force hits siphon 1.5% of the foe's max linh lực directly to you (once per pulse).",
        [
            {"id": "eff:Swallow Heaven", "on": "hit_landed", "filter": {"dtype": "force"}, "limit": {"per_pulse": 1},
             "do": [{"burn_qi": {"of": "qi_max", "share": 0.015, "to_self": 1.0}}]},
        ],
    ),
    "Sip": _ce(
        "phe",
        "Hits on a foe above 80% linh lực burn an extra 1% of its max linh lực to you.",
        [
            {"id": "eff:Sip", "on": "hit_landed", "limit": {"per_pulse": 1},
             "if": [{"read": "foe.qi_share", "op": ">=", "value": 0.8}],
             "do": [{"burn_qi": {"of": "qi_max", "share": 0.01, "to_self": 1.0}}]},
        ],
    ),
    "Waterlogged Prey": _ce(
        "phe",
        "A target at 0 linh lực takes L5 +15 from your hits.",
        [
            {"id": "eff:Waterlogged Prey", "on": "always", "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.02}],
             "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Digest": _ce(
        "phe",
        "Each equal-or-higher cultivator defeated permanently grants +1% to your highest core stat (cap +10% per realm).",
        [
            {"id": "eff:Digest", "on": "always",
             "scale": {"read": "own.life.kill_count", "per": 1, "cap": 10},
             "do": [{"mod": {"L1": 1}}]},
        ],
    ),
    "Aftertaste": _ce(
        "phe",
        "For the first 10 s of a fight, your linh lực regeneration gains +0.01/s.",
        [
            {"id": "eff:Aftertaste", "on": "always", "if": [{"read": "time", "op": "<=", "value": 10.0}],
             "do": [{"mod": {"regen": 0.01}}]},
        ],
    ),
    "Eat the Core": _ce_out(
        "phe",
        "Beast cores consumed yield 25% more nourishment.",
        "spirit_beast",
    ),
    "Hunger": _ce(
        "phe",
        "Each pulse without landing an art hit builds 1 Hunger (cap 15); your next art hit spends it for L5 +4 and +1% health leech each.",
        [
            {"id": "eff:Hunger build", "on": "pulse", "if": [{"read": "own.since_act", "op": ">=", "value": 1.0}],
             "do": [{"counter": {"id": "phe_hunger", "add": 1}}]},
            {"id": "eff:Hunger mod", "on": "always",
             "scale": {"read": "own.counter.phe_hunger", "per": 1, "cap": 15},
             "do": [{"mod": {"L5": 4, "leech_hp": 1}}]},
            {"id": "eff:Hunger spend", "on": "hit_landed", "filter": {"kind": "art"},
             "if": [{"read": "own.counter.phe_hunger", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "phe_hunger", "set": 0}}]},
        ],
        counters=[{"id": "phe_hunger", "cap": 15, "growing": True}],
    ),
    "Starved": _ce(
        "phe",
        "While your linh lực is below 30%, gain +8% health leech.",
        [
            {"id": "eff:Starved", "on": "always", "if": [{"read": "own.qi_share", "op": "<=", "value": 0.3}],
             "do": [{"mod": {"leech_hp": 8}}]},
        ],
    ),
    "Feeding Frenzy": _ce(
        "phe",
        "After spending 8+ Hunger, gain L5 +15 for 4 s.",
        [
            {"id": "eff:Feeding Frenzy", "on": "hit_landed", "filter": {"kind": "art"},
             "if": [{"read": "own.counter.phe_hunger", "op": ">=", "value": 8}],
             "do": [{"mod": {"L5": 15, "for": 4}}]},
        ],
        counters=[{"id": "phe_hunger", "cap": 25, "growing": True}],
    ),
    "Poison Is Food": _ce(
        "phe",
        "Turn accumulated pill toxicity into combat L5 (up to +25 L5) while keeping the toxins inside.",
        [
            {"id": "eff:Poison Is Food", "on": "always",
             "scale": {"read": "own.life.dan_doc", "per": 2, "cap": 40},
             "do": [{"mod": {"L5": 1}}]},
        ],
    ),
    "Overdose Tolerance": _ce_out(
        "phe",
        "Your pill toxicity penalty threshold rises by 15%.",
        "alchemy",
    ),
    "Chew the Dregs": _ce_out(
        "phe",
        "Failed pills you brew can still be eaten for half effect.",
        "alchemy",
    ),
    "Devour Soul": _ce(
        "phe",
        "Each soul hit erodes the foe's soul resistance by -3 (stacking up to -24) and strengthens your soul strikes.",
        [
            {"id": "eff:Devour Soul stack", "on": "soul_hit", "do": [{"counter": {"id": "soul_eaten", "add": 1}}]},
            {"id": "eff:Devour Soul mod", "on": "always",
             "scale": {"read": "own.counter.soul_eaten", "per": 1, "cap": 8},
             "do": [{"mod": {"foe_soul_res": -3, "x_soul": 2}}]},
        ],
        counters=[{"id": "soul_eaten", "cap": 8}],
    ),
    "Soul Belch": _ce(
        "phe",
        "After 4+ soul hits landed, gain +12% art speed.",
        [
            {"id": "eff:Soul Belch", "on": "always", "if": [{"read": "own.counter.soul_eaten", "op": ">=", "value": 4}],
             "do": [{"mod": {"art_speed": 12}}]},
        ],
        counters=[{"id": "soul_eaten", "cap": 8}],
    ),
    "Taste of Fear": _ce(
        "phe",
        "Every 3rd soul hit applies 1 Slackened Soul stack.",
        [
            {"id": "eff:Taste of Fear count", "on": "soul_hit", "do": [{"counter": {"id": "fear_taste_cnt", "add": 1}}]},
            {"id": "eff:Taste of Fear apply", "on": "soul_hit",
             "if": [{"read": "own.counter.fear_taste_cnt", "op": ">=", "value": 3}],
             "do": [{"status": {"id": "slackened_soul", "stacks": 1, "side": "foe"}},
                    {"counter": {"id": "fear_taste_cnt", "set": 0}}]},
        ],
        counters=[{"id": "fear_taste_cnt", "cap": 3}],
    ),
    "Everything Is Food": _ce(
        "phe",
        "Gain +15% health leech on all attacks as every wound feeds you. Closes: You cannot regenerate health or receive external heals (-100% healing taken).",
        [
            {"id": "eff:Everything Is Food leech", "on": "always", "do": [{"mod": {"leech_hp": 15}}]},
            {"id": "eff:Everything Is Food closes", "on": "always", "fixed": True,
             "do": [{"mod": {"heal_taken": -100, "hregen_inc": -100}}]},
        ],
    ),
    "Swallowing Heaven": _ce(
        "phe",
        "When the foe falls below 10% linh lực, bypass 40% of its ward shields and drain its remaining reserves. Closes: Your own wards bill 30% more linh lực.",
        [
            {"id": "eff:Swallowing Heaven bypass", "on": "always", "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.1}],
             "do": [{"mod": {"bypass": 0.4}}]},
            {"id": "eff:Swallowing Heaven closes", "on": "always", "fixed": True, "do": [{"mod": {"ward_bill": 30}}]},
        ],
    ),
    "Bottomless Hunger": _ce(
        "phe",
        "Hunger's cap rises from 15 to 25 for massive gorge bursts. Closes: While Hunger exceeds 10, your health regeneration is dampened by 75%.",
        [
            {"id": "eff:Bottomless Hunger mod", "on": "always",
             "scale": {"read": "own.counter.phe_hunger", "per": 1, "cap": 25},
             "do": [{"mod": {"L5": 4}}]},
            {"id": "eff:Bottomless Hunger closes", "on": "always", "fixed": True,
             "if": [{"read": "own.counter.phe_hunger", "op": ">", "value": 10}],
             "do": [{"mod": {"hregen_inc": -75}}]},
        ],
        counters=[{"id": "phe_hunger", "cap": 25, "growing": True}],
    ),
    "The Poison Saint's Gut": _ce(
        "phe",
        "Pill toxicity ceases to harm you and Poison Is Food surges to L5 +45. Closes: Your max health and max linh lực are 25% lower from carrying raw toxins.",
        [
            {"id": "eff:The Poison Saint's Gut", "on": "always", "do": [{"mod": {"L5": 45}}]},
        ],
        pool_more={"n_body": 0.75, "n_qi": 0.75},
    ),
}


EFFECTS.update({
    # ---- 9. quy (19 effects) ----
    "Ghost Servant": _ce(
        "quy",
        "Bind a ghost companion whose attacks strike as Soul blows bypassing standard wards.",
        [
            {"id": "eff:Ghost Servant", "on": "always", "do": [{"mod": {"companion_power": 15, "x_soul": 8}}]},
            {"id": "eff:Ghost Servant vs ghost", "on": "always",
             "if": [{"any": [{"read": "foe.has_tag.ghost", "op": ">=", "value": 1},
                             {"read": "foe.has_tag.undead", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"L5": 10, "dtype": "soul"}}]},
        ],
    ),
    "Restless Servant": _ce(
        "quy",
        "Your companion launches into combat early (+15% companion speed).",
        [
            {"id": "eff:Restless Servant", "on": "always", "do": [{"mod": {"companion_speed": 15}}]},
        ],
    ),
    "Chill Touch": _ce(
        "quy",
        "Every 4th companion hit applies 1 Slackened Soul stack.",
        [
            {"id": "eff:Chill Touch count", "on": "hit_landed", "filter": {"kind": "companion"},
             "do": [{"counter": {"id": "chill_touch_cnt", "add": 1}}]},
            {"id": "eff:Chill Touch apply", "on": "hit_landed", "filter": {"kind": "companion"},
             "if": [{"read": "own.counter.chill_touch_cnt", "op": ">=", "value": 4}],
             "do": [{"status": {"id": "slackened_soul", "stacks": 1, "side": "foe"}},
                    {"counter": {"id": "chill_touch_cnt", "set": 0}}]},
        ],
        counters=[{"id": "chill_touch_cnt", "cap": 4}],
    ),
    "Possess": _ce(
        "quy",
        "Your soul hits Possess the foe (8 s cooldown), reflecting 30% of its next strike back upon itself.",
        [
            {"id": "eff:Possess", "on": "soul_hit", "limit": {"cooldown": 8.0},
             "do": [{"status": {"id": "possessed", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Lingering Presence": _ce(
        "quy",
        "Possessed foes suffer +25% longer curse duration.",
        [
            {"id": "eff:Lingering Presence", "on": "always", "do": [{"mod": {"status_dur": 25}}]},
        ],
    ),
    "Puppet's Fumble": _ce(
        "quy",
        "When you land a soul hit, apply Heavy Breath so the foe's arts cost 25% more.",
        [
            {"id": "eff:Puppet's Fumble", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "foe.status.possessed", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "heavy_breath", "stacks": 1, "dur": 2, "side": "foe"}}]},
        ],
    ),
    "Haunt": _ce_out(
        "quy",
        "A defeat leaves a haunting curse on the victor: -5% fortune for a year and opening health drain.",
        "world_db",
    ),
    "Curse on the Killer": _ce(
        "quy",
        "Curses you apply resist cleansing (curse_fast).",
        [
            {"id": "eff:Curse on the Killer", "on": "always", "do": [{"mod": {"curse_fast": 1, "cleanse_resist": 1.0}}]},
        ],
    ),
    "Ghostly Wail": _ce(
        "quy",
        "When you fall below 30% health, inflict Withering on the foe (once per fight).",
        [
            {"id": "eff:Ghostly Wail", "on": "was_hit", "limit": {"per_fight": 1},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"status": {"id": "withering", "stacks": 1, "side": "foe"}}]},
        ],
    ),
    "Ghost Fire": _ce(
        "quy",
        "Your soul hits kindle Ghost Fire, searing the target with follow-up soul pulses (once per 3 s).",
        [
            {"id": "eff:Ghost Fire", "on": "soul_hit", "limit": {"cooldown": 1.0},
             "do": [{"status": {"id": "ghost_fire", "stacks": 1, "dur": 3, "side": "foe"}}]},
        ],
    ),
    "Cold Glow": _ce(
        "quy",
        "After landing a soul hit, gain +10 soul resistance for 4 s.",
        [
            {"id": "eff:Cold Glow", "on": "always",
             "if": [{"read": "foe.status.ghost_fire", "op": ">=", "value": 1}],
             "do": [{"mod": {"soul_res": 10}}]},
        ],
    ),
    "Will-o'-Wisp Lure": _ce(
        "quy",
        "Your soul hits apply Off Guard for 1 pulse, stripping enemy evade.",
        [
            {"id": "eff:Will-o'-Wisp Lure", "on": "soul_hit", "limit": {"cooldown": 4.0},
             "do": [{"status": {"id": "off_guard", "stacks": 1, "dur": 1, "side": "foe"}}]},
            {"id": "eff:Will-o'-Wisp Lure glare", "on": "always",
             "if": [{"read": "foe.status.ghost_fire", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 5}}]},
        ],
    ),
    "Open the Ghost Gate": _ce(
        "quy",
        "Every 5 s a wandering spirit emerges from the Ghost Gate to deal a soul trigger strike (c_trig 0.35).",
        [
            {"id": "eff:Open the Ghost Gate", "on": "pulse", "limit": {"cooldown": 5.0},
             "if": [{"read": "time", "op": ">=", "value": 5.0}],
             "do": [{"free_hit": {"c": 0.35, "dtype": "soul"}}]},
        ],
    ),
    "Ghost Month": _ce(
        "quy",
        "During the seventh month, your soul attacks gain +15% power.",
        [
            {"id": "eff:Ghost Month", "on": "always",
             "if": [{"read": "own.life.world_season", "op": "==", "value": 2}],
             "do": [{"mod": {"L5": 15, "dtype": "soul"}}]},
        ],
    ),
    "Shut the Gate": _ce(
        "quy",
        "Soul damage you take is dampened by 15%.",
        [
            {"id": "eff:Shut the Gate", "on": "always", "do": [{"mod": {"dampen_taken": 15, "dtype": "soul"}}]},
            {"id": "eff:Shut the Gate vs ghost", "on": "always",
             "if": [{"any": [{"read": "foe.has_tag.ghost", "op": ">=", "value": 1},
                             {"read": "foe.has_tag.undead", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dampen_taken": 10}}]},
        ],
    ),
    "The Dead Fight for You": _ce(
        "quy",
        "Your ghost companion's power share rises (+30% companion power) and its strikes trigger Possession. Closes: You cannot slot soul arts yourself.",
        [
            {"id": "eff:The Dead Fight for You power", "on": "always", "do": [{"mod": {"companion_power": 30}}]},
            {"id": "eff:The Dead Fight for You possess", "on": "hit_landed", "filter": {"kind": "companion"},
             "limit": {"cooldown": 8.0},
             "do": [{"status": {"id": "possessed", "stacks": 1, "dur": 5, "side": "foe"}}]},
            {"id": "eff:The Dead Fight for You closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -40, "dtype": "soul"}}]},
        ],
    ),
    "Netherworld": _ce(
        "quy",
        "Ghost Gate and companion strikes kindle Ghost Fire freely (+25% x_soul). Closes: Your non-soul hits deal 30% less (L2 -30).",
        [
            {"id": "eff:Netherworld", "on": "always", "do": [{"mod": {"x_soul": 25}}]},
            {"id": "eff:Netherworld fire", "on": "hit_landed", "filter": {"kind": "companion"},
             "limit": {"per_pulse": 2},
             "do": [{"status": {"id": "ghost_fire", "stacks": 1, "dur": 3, "side": "foe"}}]},
            {"id": "eff:Netherworld closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -30, "not_tags": ["soul"]}}]},
        ],
    ),
    "Puppet of the Dead": _ce(
        "quy",
        "Possession reflects 60% of enemy strikes back onto the attacker. Closes: Possession's reapply lockout lengthens to 12 s.",
        [
            {"id": "eff:Puppet of the Dead echo", "on": "always",
             "do": [{"mod": {"curse_effect": 100, "status": "possessed"}}]},
            {"id": "eff:Puppet of the Dead", "on": "soul_hit", "limit": {"cooldown": 12.0},
             "do": [{"status": {"id": "possessed", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
    ),
    "Undying Grudge": _ce(
        "quy",
        "Haunt triggers even on flight or draw and drains 2% max health; at Down unleash a final soul curse. Closes: Your max health is 25% lower.",
        [
            {"id": "eff:Undying Grudge", "on": "down", "limit": {"per_fight": 1},
             "do": [{"free_hit": {"c": 0.7, "dtype": "soul"}},
                    {"status": {"id": "withering", "stacks": 1, "side": "foe"}}]},
        ],
        pool_more={"n_body": 0.75},
    ),

    # ---- 10. tam (18 effects) ----
    "Turn the Demon": _ce_out(
        "tam",
        "Fight your mirror heart demon directly to strip 30 heart demon and claim a permanent Turned Demon bonus (cap 10).",
        "tam_ma",
    ),
    "Know Your Demon": _ce_out(
        "tam",
        "Reveal your exact heart demon count and upcoming trial thresholds.",
        "tam_ma",
    ),
    "Demon's Lesson": _ce_out(
        "tam",
        "Each Turned Demon grants +2% comprehension.",
        "tam_ma",
    ),
    "Dao Heart": _ce(
        "tam",
        "Your Dao Heart strengthens breakthrough demon checks and adds +15 soul resistance in battle.",
        [
            {"id": "eff:Dao Heart", "on": "always",
             "scale": {"read": "own.life.dao_tam", "per": 10, "cap": 10},
             "do": [{"mod": {"soul_res": 5}}]},
        ],
    ),
    "Steady Heart": _ce_out(
        "tam",
        "No single event can raise your heart demon by more than 10.",
        "tam_ma",
    ),
    "Heart Ward": _ce(
        "tam",
        "While your Dao Heart holds steady, Charmed effects are refused.",
        [
            {"id": "eff:Heart Ward", "on": "always",
             "if": [{"read": "own.life.dao_tam", "op": ">=", "value": 50}],
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "Question the Heart": _ce_out(
        "tam",
        "Once per season in seclusion, reflect on past choices for a seasonal comprehension, speed, or breakthrough boon.",
        "events",
    ),
    "Clear Doubts": _ce_out(
        "tam",
        "Gain +5% comprehension while your heart demon stays below 20.",
        "tam_ma",
    ),
    "Right Question": _ce_out(
        "tam",
        "Question the Heart unlocks a fourth enlightened answer.",
        "events",
    ),
    "Resolve": _ce(
        "tam",
        "Above 50% health gain +15 status resistance and steady cleansing; below 50% health gain +25 status resistance.",
        [
            {"id": "eff:Resolve high", "on": "always", "if": [{"read": "own.hp_share", "op": ">", "value": 0.5}],
             "do": [{"mod": {"status_resist": 15}}]},
            {"id": "eff:Resolve low", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"status_resist": 25}}]},
        ],
    ),
    "Unwavering": _ce(
        "tam",
        "Reflect and refuse the first curse directed at you each fight.",
        [
            {"id": "eff:Unwavering", "on": "fight_start", "do": [{"mod": {"curse_reflect": 1}}]},
        ],
    ),
    "Resolve Rewarded": _ce_out(
        "tam",
        "Winning a fight while bearing 3+ curses grants +1 permanent Dao Heart.",
        "tam_ma",
    ),
    "Sudden Clarity": _ce_out(
        "tam",
        "Winning against a higher realm or below 20% health grants Clarity (+15% next seclusion progress).",
        "season_buff",
    ),
    "Clear Morning": _ce_out(
        "tam",
        "Seclusion progress gains an extra +5% in the season following Clarity.",
        "season_buff",
    ),
    "Clear in Battle": _ce(
        "tam",
        "While heart demon is below 20, gain +5 pp accuracy.",
        [
            {"id": "eff:Clear in Battle", "on": "always", "if": [{"read": "own.tam_ma", "op": "<", "value": 20}],
             "do": [{"mod": {"acc": 5}}]},
        ],
    ),
    "No Demon Left Inside": _ce(
        "tam",
        "Turn the Demon applies to every heart-demon trial and Turned Demons cap at 20 (+20 soul res). Closes: You can never draw combat power from heart demon.",
        [
            {"id": "eff:No Demon Left Inside", "on": "always", "do": [{"mod": {"soul_res": 20, "status_resist": 15}}]},
        ],
    ),
    "Heart Like a Mirror": _ce(
        "tam",
        "Dao Heart's breakthrough bonus rises to +8 pp and grants +15% dampen against soul strikes. Closes: Heart demon gained from defeats is doubled.",
        [
            {"id": "eff:Heart Like a Mirror", "on": "always", "do": [{"mod": {"dampen_taken": 15, "dtype": "soul"}}]},
        ],
    ),
    "Ask and Be Answered": _ce_out(
        "tam",
        "Question the Heart triggers once per month instead of once per season. Closes: Your seclusion time per season is reduced by 20%.",
        "events",
    ),

    # ---- 11. thai_duong (19 effects) ----
    "Sunrise": _ce(
        "thai_duong",
        "For the first 8 s, your Fire hits deal L5 +35 and apply 3 extra Burn stacks for 6 pulses.",
        [
            {"id": "eff:Sunrise mod", "on": "always", "if": [{"read": "time", "op": "<=", "value": 8.0}],
             "do": [{"mod": {"L5": 35, "dtype": "fire"}}]},
            {"id": "eff:Sunrise burn", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"per_pulse": 2},
             "if": [{"read": "time", "op": "<=", "value": 8.0}],
             "do": [{"stacks": {"el": "fire", "n": 3, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Crow Takes Wing": _ce(
        "thai_duong",
        "Gain +40% opening haste at fight start so your first Fire art lands fast.",
        [
            {"id": "eff:Crow Takes Wing", "on": "always", "do": [{"mod": {"opening_haste": 40}}]},
        ],
    ),
    "Early Warmth": _ce(
        "thai_duong",
        "Start each fight with 10 Fire buff stacks for 8 pulses.",
        [
            {"id": "eff:Early Warmth", "on": "fight_start",
             "do": [{"stacks": {"el": "fire", "n": 10, "for": 8, "side": "own"}}]},
        ],
    ),
    "High Noon": _ce(
        "thai_duong",
        "From 15 s to 25 s, your hits deal L5 +50 and cannot be evaded.",
        [
            {"id": "eff:High Noon", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 15.0}, {"read": "time", "op": "<=", "value": 25.0}],
             "do": [{"mod": {"L5": 50, "acc": 500}}]},
        ],
    ),
    "Long Noon": _ce(
        "thai_duong",
        "High Noon's zenith carries into 25-28 s with L5 +35.",
        [
            {"id": "eff:Long Noon", "on": "always",
             "if": [{"read": "time", "op": ">", "value": 25.0}, {"read": "time", "op": "<=", "value": 28.0}],
             "do": [{"mod": {"L5": 35, "acc": 500}}]},
        ],
    ),
    "Sunstroke": _ce(
        "thai_duong",
        "During High Noon (15-28 s), your crits inflict Exposed.",
        [
            {"id": "eff:Sunstroke", "on": "crit", "limit": {"cooldown": 3.0},
             "if": [{"read": "time", "op": ">=", "value": 15.0}, {"read": "time", "op": "<=", "value": 28.0}],
             "do": [{"status": {"id": "exposed", "stacks": 1, "side": "foe"}}]},
        ],
    ),
    "Scorching Sun": _ce(
        "thai_duong",
        "Your Fire hits inflict Exposed (once per 3 s), while your Light hits kindle 4 Burn stacks for 6 pulses.",
        [
            {"id": "eff:Scorching Sun expose", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 1, "side": "foe"}}]},
            {"id": "eff:Scorching Sun burn", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "fire", "n": 4, "for": 6, "side": "foe"}}]},
        ],
    ),
    "Sun-Bleached": _ce(
        "thai_duong",
        "Against an Exposed foe, your Fire hits penetrate +20 Fire resistance.",
        [
            {"id": "eff:Sun-Bleached", "on": "always", "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
             "do": [{"mod": {"pen": 20, "dtype": "fire"}}]},
        ],
    ),
    "Light Feeds Fire": _ce(
        "thai_duong",
        "Each Light hit grants 1 Fire buff stack for 6 pulses.",
        [
            {"id": "eff:Light Feeds Fire", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"per_pulse": 3},
             "do": [{"stacks": {"el": "fire", "n": 1, "for": 6, "side": "own"}}]},
        ],
    ),
    "Corona": _ce(
        "thai_duong",
        "While holding 20+ Fire buff stacks, each pulse radiates Burn stacks onto the foe (1 per 10 Fire buffs, 4 pulses).",
        [
            {"id": "eff:Corona", "on": "pulse",
             "if": [{"read": "own.buff.fire", "op": ">=", "value": 20}],
             "scale": {"read": "own.buff.fire", "per": 10, "cap": 10},
             "do": [{"stacks": {"el": "fire", "n": 1, "for": 4, "side": "foe"}}]},
        ],
    ),
    "Heat Haze": _ce(
        "thai_duong",
        "While holding 20+ Fire buff stacks, your Fire hits apply 2 Earth accuracy-haze stacks for 3 pulses.",
        [
            {"id": "eff:Heat Haze", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"per_pulse": 1},
             "if": [{"read": "own.buff.fire", "op": ">=", "value": 20}],
             "do": [{"status": {"id": "heat_haze", "stacks": 1, "dur": 2, "side": "foe"}}]},
        ],
    ),
    "Radiant Body": _ce(
        "thai_duong",
        "Each 2 Fire buff stacks you hold grant +1 Fire resistance.",
        [
            {"id": "eff:Radiant Body", "on": "always",
             "scale": {"read": "own.buff.fire", "per": 2, "cap": 40},
             "do": [{"mod": {"resist": 1, "dtype": "fire"}}]},
        ],
    ),
    "Last Blaze": _ce(
        "thai_duong",
        "Below 30% health, your Fire and Light hits gain L5 +45 and your Fire buffs surge.",
        [
            {"id": "eff:Last Blaze fire", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"mod": {"L5": 45, "dtype": "fire"}}]},
            {"id": "eff:Last Blaze light", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"mod": {"L5": 45, "dtype": "light"}}]},
        ],
    ),
    "Setting Sun": _ce(
        "thai_duong",
        "Once per fight upon falling below 30% health, gain 20 Fire buff stacks for 10 pulses.",
        [
            {"id": "eff:Setting Sun", "on": "was_hit", "limit": {"per_fight": 1},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"stacks": {"el": "fire", "n": 20, "for": 10, "side": "own"}}]},
        ],
    ),
    "Afterglow": _ce(
        "thai_duong",
        "Once per fight after enduring 5 s below 30% health, restore 10% max health.",
        [
            {"id": "eff:Afterglow tick", "on": "pulse", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
             "do": [{"counter": {"id": "afterglow_sec", "add": 1}}]},
            {"id": "eff:Afterglow heal", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "own.counter.afterglow_sec", "op": ">=", "value": 5}],
             "do": [{"heal": {"share": 0.1}}]},
        ],
        counters=[{"id": "afterglow_sec", "cap": 10}],
    ),
    "A Sun That Never Sets": _ce(
        "thai_duong",
        "High Noon extends across 10-30 s with L5 +50 and unevadable strikes. Closes: Before 10 s your hits deal 30% less (L2 -30).",
        [
            {"id": "eff:A Sun That Never Sets noon", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 10.0}, {"read": "time", "op": "<=", "value": 30.0}],
             "do": [{"mod": {"L5": 50, "acc": 500}}]},
            {"id": "eff:A Sun That Never Sets closes", "on": "always", "fixed": True,
             "if": [{"read": "time", "op": "<", "value": 10.0}],
             "do": [{"mod": {"L2": -30}}]},
        ],
    ),
    "Golden Crow": _ce(
        "thai_duong",
        "Corona activates at just 10 Fire buff stacks and radiates double Burn stacks every pulse. Closes: Your direct Fire hits deal 20% less (L2 -20).",
        [
            {"id": "eff:Golden Crow corona", "on": "pulse",
             "if": [{"read": "own.buff.fire", "op": ">=", "value": 10}],
             "scale": {"read": "own.buff.fire", "per": 5, "cap": 15},
             "do": [{"stacks": {"el": "fire", "n": 1, "for": 4, "side": "foe"}}]},
            {"id": "eff:Golden Crow closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -20, "dtype": "fire"}}]},
        ],
    ),
    "Ten Suns": _ce(
        "thai_duong",
        "Scorching Sun's Exposed lasts 2 pulses and Light hits apply double Burn stacks. Closes: Your max health is 20% lower.",
        [
            {"id": "eff:Ten Suns expose", "on": "hit_landed", "filter": {"dtype": "fire"}, "limit": {"cooldown": 3.0},
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 2, "side": "foe"}}]},
            {"id": "eff:Ten Suns burn", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"per_pulse": 2},
             "do": [{"stacks": {"el": "fire", "n": 4, "for": 6, "side": "foe"}}]},
        ],
        pool_more={"n_body": 0.8},
    ),
    "Twilight Sovereign": _ce(
        "thai_duong",
        "Last Blaze ignites early at 50% health instead of 30%. Closes: You cannot heal above 60% health.",
        [
            {"id": "eff:Twilight Sovereign fire", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"L5": 45, "dtype": "fire"}}]},
            {"id": "eff:Twilight Sovereign light", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"L5": 45, "dtype": "light"}}]},
            {"id": "eff:Twilight Sovereign closes", "on": "always", "fixed": True,
             "do": [{"mod": {"heal_cap": 0.6}}]},
        ],
    ),

    # ---- 12. the_oath (17 effects) ----
    "Oath to Heaven": _ce(
        "the_oath",
        "Swear up to 3 lifelong self-oaths; each kept oath grants permanent damage (+10 L5) and resolve.",
        [
            {"id": "eff:Oath to Heaven", "on": "always", "do": [{"mod": {"L5": 10}}]},
        ],
    ),
    "Witnessed Oath": _ce(
        "the_oath",
        "Your first kept oath yields +50% stronger combat blessing (+5 L5).",
        [
            {"id": "eff:Witnessed Oath", "on": "always", "do": [{"mod": {"L5": 5}}]},
        ],
    ),
    "Oath Strength": _ce(
        "the_oath",
        "Gain +10 status resistance while your oaths stand unbroken.",
        [
            {"id": "eff:Oath Strength", "on": "always", "do": [{"mod": {"status_resist": 10}}]},
        ],
    ),
    "Heaven-Bound Contract": _ce_out(
        "the_oath",
        "NPC contracts are enforced by heaven: breakers suffer a year-long curse while you gain a fortunate encounter.",
        "events",
    ),
    "Good Terms": _ce_out(
        "the_oath",
        "Mission rewards earned from formal contracts pay +15%.",
        "missions",
    ),
    "Read the Fine Print": _ce_out(
        "the_oath",
        "Reveal hidden costs and strings attached in event offers.",
        "events",
    ),
    "Heaven Witnesses": _ce(
        "the_oath",
        "Foes who have broken an oath or contract take +20% damage from your strikes.",
        [
            {"id": "eff:Heaven Witnesses", "on": "always", "if": [{"read": "foe.curses", "op": ">=", "value": 1}],
             "do": [{"mod": {"L5": 15}}]},
        ],
    ),
    "Clear Record": _ce_out(
        "the_oath",
        "While you have never broken an oath, heart demon gain is 15% lower.",
        "tam_ma",
    ),
    "Perjurer's Bane": _ce(
        "the_oath",
        "Curses you lay on oath-breakers resist cleansing (curse_fast).",
        [
            {"id": "eff:Perjurer's Bane", "on": "always", "do": [{"mod": {"curse_fast": 1, "cleanse_resist": 1.0}}]},
        ],
    ),
    "Sworn Siblings": _ce_out(
        "the_oath",
        "Swear brotherhood with up to 3 NPCs who aid you with items, rumours, and rescues in world events.",
        "npc_ties",
    ),
    "Sibling's Gift": _ce_out(
        "the_oath",
        "Each sworn sibling sends a yearly gift.",
        "npc_ties",
    ),
    "Avenge": _ce_out(
        "the_oath",
        "Against a sworn sibling's killer, deal +25% damage.",
        "npc_ties",
    ),
    "Call In a Debt": _ce_out(
        "the_oath",
        "Call in favours from NPCs you saved or spared for items, technique copies, or safe shelter.",
        "npc_ties",
    ),
    "Spared Foe": _ce_out(
        "the_oath",
        "Sparing a defeated NPC binds them in a debt of gratitude.",
        "npc_ties",
    ),
    "Interest": _ce_out(
        "the_oath",
        "Uncollected debts older than 5 years pay double when called in.",
        "npc_ties",
    ),
    "A Word Is Law": _ce(
        "the_oath",
        "Swear up to 5 lifelong oaths for L2 +16 permanent combat authority. Closes: Breaking any oath forfeits 10 years of lifespan on top of normal penalties.",
        [
            {"id": "eff:A Word Is Law", "on": "always", "do": [{"mod": {"L2": 16}}]},
        ],
    ),
    "Heaven Is My Witness": _ce(
        "the_oath",
        "Heaven Witnesses' wrath doubles (+20 L5 against dishonourable or cursed foes). Closes: You can never take deceitful contract choices in world events.",
        [
            {"id": "eff:Heaven Is My Witness", "on": "always", "if": [{"read": "foe.curses", "op": ">=", "value": 1}],
             "do": [{"mod": {"L5": 20}}]},
        ],
    ),

    # ---- 13. ti (18 effects) ----
    "The Red Thread": _ce_out(
        "ti",
        "Tie a red thread of fate to an NPC once a year to guarantee fortunate encounters and read their destiny.",
        "npc_ties",
    ),
    "Lucky Knot": _ce_out(
        "ti",
        "Fortunate encounters through a Red Thread NPC grant an extra reward roll.",
        "events",
    ),
    "Thread of Return": _ce_out(
        "ti",
        "Once per season, follow your silk thread straight back to your cave abode.",
        "travel",
    ),
    "Bind": _ce(
        "ti",
        "Your hits snare the foe with Bound and Slowed Time, locking escape and slowing enemy tempo.",
        [
            {"id": "eff:Bind", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "snared", "stacks": 1, "dur": 3, "cap": 5, "side": "foe"}}]},
        ],
    ),
    "Snag": _ce(
        "ti",
        "Your first hit each fight immediately applies Bound and 2 Slowed Time stacks.",
        [
            {"id": "eff:Snag", "on": "hit_landed", "limit": {"per_fight": 1},
             "do": [{"status": {"id": "snared", "stacks": 3, "dur": 3, "cap": 5, "side": "foe"}}]},
        ],
    ),
    "Tighten": _ce(
        "ti",
        "A Bound or heavily slowed foe takes L5 +12 from your Physical hits.",
        [
            {"id": "eff:Tighten", "on": "always", "if": [{"read": "foe.status.snared", "op": ">=", "value": 5}],
             "do": [{"mod": {"L5": 12, "dtype": "phys"}}]},
        ],
    ),
    "Webs": _ce(
        "ti",
        "Lay 3 prepared Webs that snap when struck (3 charges), unleashing Physical trigger strikes and binding the foe.",
        [
            {"id": "eff:Webs init", "on": "fight_start",
             "if": [{"read": "own.life.prep.ti_webs", "op": ">=", "value": 1}],
             "scale": {"read": "own.life.prep.ti_webs", "per": 1, "cap": 6},
             "do": [{"counter": {"id": "ti_webs", "add": 1}}]},
            {"id": "eff:Webs init default", "on": "fight_start",
             "if": [{"read": "own.life.prep.ti_webs", "op": "<=", "value": 0}],
             "do": [{"counter": {"id": "ti_webs", "set": 3}}]},
            {"id": "eff:Webs snap", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.ti_webs", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "ti_webs", "add": -1}},
                    {"free_hit": {"c": 0.65, "dtype": "phys"}},
                    {"status": {"id": "snared", "stacks": 3, "dur": 3, "cap": 5, "side": "foe"}}]},
        ],
        counters=[{"id": "ti_webs", "cap": 6}],
    ),
    "Quick Web": _ce(
        "ti",
        "Lay +1 Web at fight start even when caught in a blind fight.",
        [
            {"id": "eff:Quick Web", "on": "fight_start", "do": [{"counter": {"id": "ti_webs", "add": 1}}]},
        ],
        counters=[{"id": "ti_webs", "cap": 6}],
    ),
    "Web Remembers": _ce(
        "ti",
        "After 10 s, a snapped Web re-weaves itself once.",
        [
            {"id": "eff:Web Remembers", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"counter": {"id": "ti_webs", "add": 1}}]},
        ],
        counters=[{"id": "ti_webs", "cap": 6}],
    ),
    "Strings Attached": _ce(
        "ti",
        "Tether a string to enemy tempo: when struck (once per 3 s), your tied thread snaps back for a free Physical hit (c_trig 0.5).",
        [
            {"id": "eff:Strings Attached", "on": "was_hit", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c": 0.5, "dtype": "phys"}}]},
        ],
    ),
    "Jerk the String": _ce(
        "ti",
        "After Strings Attached fires, your hits deal L5 +10 for 2 s.",
        [
            {"id": "eff:Jerk the String", "on": "was_hit", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"L5": 10, "for": 2}}]},
        ],
    ),
    "Cut Strings": _ce(
        "ti",
        "Immune to enemy Silence cutting off your tethered string.",
        [
            {"id": "eff:Cut Strings", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "silence"}}]},
        ],
    ),
    "Seamless Robe": _ce(
        "ti",
        "Every time your Webs or Strings snap (once per 3 s), weave 3% max health back into your body shield.",
        [
            {"id": "eff:Seamless Robe", "on": "was_hit", "limit": {"cooldown": 3.0},
             "do": [{"shield": {"body": 0.03}}]},
        ],
    ),
    "Silk Lining": _ce(
        "ti",
        "While unfired Webs remain standing, your body shield holds +15% stronger.",
        [
            {"id": "eff:Silk Lining", "on": "always", "if": [{"read": "own.counter.ti_webs", "op": ">=", "value": 1}],
             "do": [{"mod": {"shield_hold": 0.15}}]},
        ],
        counters=[{"id": "ti_webs", "cap": 6}],
    ),
    "Thread Snare": _ce(
        "ti",
        "When your body shield breaks, ensnare the attacker with Bound and 3 Slowed Time stacks.",
        [
            {"id": "eff:Thread Snare", "on": "shield_broken", "limit": {"cooldown": 4.0},
             "do": [{"status": {"id": "snared", "stacks": 5, "dur": 3, "cap": 5, "side": "foe"}}]},
        ],
    ),
    "Every Thread Leads to You": _ce(
        "ti",
        "Weave 6 Webs instead of 3 at fight start for relentless trap volleys. Closes: Your own arts deal 25% less (L2 -25).",
        [
            {"id": "eff:Every Thread Leads to You webs", "on": "fight_start",
             "if": [{"read": "own.life.prep.ti_webs", "op": "<=", "value": 0}],
             "do": [{"counter": {"id": "ti_webs", "set": 6}}]},
            {"id": "eff:Every Thread Leads to You closes", "on": "always", "fixed": True, "do": [{"mod": {"L2": -25}}]},
        ],
        counters=[{"id": "ti_webs", "cap": 6}],
    ),
    "The Spider Queen": _ce(
        "ti",
        "Bind applies double Slowed Time stacks and strips enemy evade (-10 pp evade). Closes: Your curses last half as long (-50% status duration).",
        [
            {"id": "eff:The Spider Queen", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "snared", "stacks": 2, "dur": 3, "cap": 10, "side": "foe"}}]},
            {"id": "eff:The Spider Queen closes", "on": "always", "fixed": True, "do": [{"mod": {"status_dur": -50}}]},
        ],
    ),
    "Master of Strings": _ce(
        "ti",
        "Strings Attached doubles its snap cadence (once per 1.5 s) with two tethered threads. Closes: You cannot slot more than 3 arts.",
        [
            {"id": "eff:Master of Strings", "on": "was_hit", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.55, "dtype": "phys"}}]},
        ],
    ),

    # ---- 14. tinh_cam (18 effects) ----
    "Joy": _ce(
        "tinh_cam",
        "Each crit or 3%+ heal puts you into Joy for 4 s: +20% art speed and +15% healing.",
        [
            {"id": "eff:Joy crit", "on": "crit",
             "do": [{"counter": {"id": "mood_joy", "set": 1}}, {"mod": {"art_speed": 20, "healing": 15, "for": 4}}]},
            {"id": "eff:Joy heal", "on": "heal_restored", "if": [{"read": "event.share", "op": ">=", "value": 0.03}],
             "do": [{"counter": {"id": "mood_joy", "set": 1}}, {"mod": {"art_speed": 20, "healing": 15, "for": 4}}]},
        ],
        counters=[{"id": "mood_joy", "cap": 1, "each_for": 4.0}],
    ),
    "Good Spirits": _ce(
        "tinh_cam",
        "Begin every fight already in the Joy mood for 4 s.",
        [
            {"id": "eff:Good Spirits", "on": "fight_start",
             "do": [{"counter": {"id": "mood_joy", "set": 1}}, {"mod": {"art_speed": 20, "healing": 15, "for": 4}}]},
        ],
        counters=[{"id": "mood_joy", "cap": 1, "each_for": 4.0}],
    ),
    "Shared Joy": _ce(
        "tinh_cam",
        "While in Joy, your companion attacks 15% faster.",
        [
            {"id": "eff:Shared Joy", "on": "always", "if": [{"read": "own.counter.mood_joy", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_speed": 15}}]},
        ],
        counters=[{"id": "mood_joy", "cap": 1, "each_for": 4.0}],
    ),
    "Anger": _ce(
        "tinh_cam",
        "Each significant hit taken builds 1 Anger (cap 15), granting L5 +3 per Anger stack.",
        [
            {"id": "eff:Anger gain", "on": "was_hit", "limit": {"per_pulse": 2},
             "if": [{"read": "event.amount", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "mood_anger", "add": 1}}]},
            {"id": "eff:Anger mod", "on": "always",
             "scale": {"read": "own.counter.mood_anger", "per": 1, "cap": 15},
             "do": [{"mod": {"L5": 3}}]},
        ],
        counters=[{"id": "mood_anger", "cap": 15, "growing": True}],
    ),
    "Quick Temper": _ce(
        "tinh_cam",
        "The first hit you take each fight immediately grants 3 Anger stacks.",
        [
            {"id": "eff:Quick Temper", "on": "was_hit", "limit": {"per_fight": 1},
             "do": [{"counter": {"id": "mood_anger", "add": 3}}]},
        ],
        counters=[{"id": "mood_anger", "cap": 25, "growing": True}],
    ),
    "Cold Fury": _ce(
        "tinh_cam",
        "At 10+ Anger, your fury holds steady and grants +10% crit damage.",
        [
            {"id": "eff:Cold Fury", "on": "always", "if": [{"read": "own.counter.mood_anger", "op": ">=", "value": 10}],
             "do": [{"mod": {"crit_mult": 10}}]},
        ],
        counters=[{"id": "mood_anger", "cap": 25, "growing": True}],
    ),
    "Sorrow": _ce(
        "tinh_cam",
        "Taking a heavy hit enters Sorrow for 6 s: inflicts Withering once and extends curse duration +25%.",
        [
            {"id": "eff:Sorrow enter", "on": "was_hit", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.hp_missing_share", "op": ">=", "value": 0.1}],
             "do": [{"counter": {"id": "mood_sorrow", "set": 1}},
                    {"status": {"id": "withering", "stacks": 1, "side": "foe"}},
                    {"mod": {"status_dur": 25, "for": 6}}]},
        ],
        counters=[{"id": "mood_sorrow", "cap": 1, "each_for": 6.0}],
    ),
    "Weep": _ce(
        "tinh_cam",
        "Entering Sorrow cleanses 3 debuff stacks from yourself.",
        [
            {"id": "eff:Weep", "on": "was_hit", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.counter.mood_sorrow", "op": ">=", "value": 1}],
             "do": [{"cleanse": {"n": 3}}]},
        ],
        counters=[{"id": "mood_sorrow", "cap": 1, "each_for": 6.0}],
    ),
    "Shared Grief": _ce(
        "tinh_cam",
        "While in Sorrow, your Cold hits apply 2 Ice stacks for 6 pulses.",
        [
            {"id": "eff:Shared Grief", "on": "hit_landed", "filter": {"dtype": "cold"}, "limit": {"per_pulse": 2},
             "if": [{"read": "own.counter.mood_sorrow", "op": ">=", "value": 1}],
             "do": [{"stacks": {"el": "ice", "n": 2, "for": 6, "side": "foe"}}]},
        ],
        counters=[{"id": "mood_sorrow", "cap": 1, "each_for": 6.0}],
    ),
    "Love": _ce(
        "tinh_cam",
        "Companion strikes grow stronger with your missing health (+1% per 5% missing, cap +20%) and heal you 0.5% max health.",
        [
            {"id": "eff:Love scale", "on": "always",
             "scale": {"read": "own.hp_missing_share", "per": 0.05, "cap": 20},
             "do": [{"mod": {"companion_power": 1}}]},
            {"id": "eff:Love heal", "on": "hit_landed", "filter": {"kind": "companion"}, "limit": {"per_pulse": 4},
             "do": [{"counter": {"id": "mood_love", "set": 1}}, {"heal": {"share": 0.005}}]},
        ],
        counters=[{"id": "mood_love", "cap": 1, "each_for": 4.0}],
    ),
    "Together": _ce(
        "tinh_cam",
        "Your companion opens battle swiftly (+15% companion speed).",
        [
            {"id": "eff:Together", "on": "always", "do": [{"mod": {"companion_speed": 15}}]},
        ],
    ),
    "Protective": _ce(
        "tinh_cam",
        "While in Love, incoming hits on you are dampened by 8%.",
        [
            {"id": "eff:Protective", "on": "always", "if": [{"read": "own.counter.mood_love", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 8}}]},
        ],
        counters=[{"id": "mood_love", "cap": 1, "each_for": 4.0}],
    ),
    "Fear": _ce(
        "tinh_cam",
        "Your crits shake the foe's nerve, delaying its next art timer by 0.5 s and applying Slowed Time.",
        [
            {"id": "eff:Fear", "on": "crit", "limit": {"cooldown": 2.5},
             "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}},
                    {"status": {"id": "afraid", "stacks": 1, "dur": 2, "side": "foe"}}]},
        ],
    ),
    "Nervous Foe": _ce(
        "tinh_cam",
        "At fight start, delay the foe's first art timer by 0.5 s.",
        [
            {"id": "eff:Nervous Foe", "on": "fight_start",
             "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}]},
        ],
    ),
    "Smell of Fear": _ce(
        "tinh_cam",
        "Your hits on a frightened or slowed foe deal L5 +12.",
        [
            {"id": "eff:Smell of Fear", "on": "always", "if": [{"read": "foe.status.afraid", "op": ">=", "value": 1}],
             "do": [{"mod": {"L5": 12}}]},
        ],
    ),
    "Every Feeling, Mastered": _ce(
        "tinh_cam",
        "Hold Joy, Anger, Sorrow, and Love simultaneously at 40% harmonious resonance (+8% speed, +12 L5, +8% healing). Closes: No individual mood ever reaches full peak value.",
        [
            {"id": "eff:Every Feeling, Mastered", "on": "always",
             "do": [{"mod": {"art_speed": 8, "L5": 12, "healing": 8, "status_dur": 10}}]},
        ],
    ),
    "Burning Anger": _ce(
        "tinh_cam",
        "Anger's cap rises to 25 and never decays once built. Closes: You can never enter Joy or Love, and your heals are halved (-50% healing).",
        [
            {"id": "eff:Burning Anger", "on": "always",
             "scale": {"read": "own.counter.mood_anger", "per": 1, "cap": 25},
             "do": [{"mod": {"L5": 3}}]},
            {"id": "eff:Burning Anger closes", "on": "always", "fixed": True,
             "do": [{"mod": {"healing": -50}}]},
        ],
        counters=[{"id": "mood_anger", "cap": 25, "growing": True}],
    ),
    "Love Unto Death": _ce(
        "tinh_cam",
        "Love's companion power bonus doubles (+1% per 2% missing health, cap +40%). Closes: You cannot heal yourself with healing arts (-100% healing from arts).",
        [
            {"id": "eff:Love Unto Death", "on": "always",
             "scale": {"read": "own.hp_missing_share", "per": 0.02, "cap": 40},
             "do": [{"mod": {"companion_power": 1}}]},
            {"id": "eff:Love Unto Death closes", "on": "always", "fixed": True,
             "do": [{"mod": {"healing": -100}}]},
        ],
    ),

    # ---- 15. vo_tinh (18 effects) ----
    "Cut All Ties": _ce(
        "vo_tinh",
        "Gain zero heart demon in fights; charm, fear, and mood-reading effects cannot affect you.",
        [
            {"id": "eff:Cut All Ties", "on": "always",
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
        ],
    ),
    "No Regrets": _ce_out(
        "vo_tinh",
        "Heart demon gained from world events decays twice as fast.",
        "tam_ma",
    ),
    "Unmoved by Pleas": _ce(
        "vo_tinh",
        "Charmed effects directed at you are always refused.",
        [
            {"id": "eff:Unmoved by Pleas", "on": "always",
             "do": [{"mod": {"status_immune": 1, "status": "charmed"}}]},
        ],
    ),
    "Steady Power": _ce(
        "vo_tinh",
        "Replace volatile swings with an always-on flat L5 +15 bonus from the first instant to the last.",
        [
            {"id": "eff:Steady Power", "on": "always", "do": [{"mod": {"L5": 15, "no_conditional_l5": 1}}]},
        ],
    ),
    "Measured": _ce(
        "vo_tinh",
        "Your strikes stay exact (+5 pp accuracy and +3 pp crit chance).",
        [
            {"id": "eff:Measured", "on": "always", "do": [{"mod": {"acc": 5, "crit": 3}}]},
        ],
    ),
    "No Peaks": _ce(
        "vo_tinh",
        "Blunt enemy spikes and execute surges (+10% dampen taken while wounded).",
        [
            {"id": "eff:No Peaks", "on": "always", "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"dampen_taken": 10}}]},
        ],
    ),
    "Forget Feeling, Find the Way": _ce_out(
        "vo_tinh",
        "Detachment sharpens study: gain +1% comprehension per 10 heart demon below 50 (cap +5%).",
        "tam_ma",
    ),
    "Distant": _ce_out(
        "vo_tinh",
        "Interrupted seclusion loses half as much cultivation progress.",
        "season_buff",
    ),
    "Above It All": _ce_out(
        "vo_tinh",
        "Gain +1 pp on breakthrough heart-demon checks.",
        "breakthrough",
    ),
    "Heartless Strength": _ce(
        "vo_tinh",
        "With no companion attached, deal L5 +15 and gain +10% x_soul.",
        [
            {"id": "eff:Heartless Strength", "on": "always", "do": [{"mod": {"L5": 15, "x_soul": 10}}]},
        ],
    ),
    "Travel Light": _ce_out(
        "vo_tinh",
        "With no companion attached, travel 10% faster across the world.",
        "travel",
    ),
    "No One to Lose": _ce_out(
        "vo_tinh",
        "With no companion attached, heart demon from loss events is 0.",
        "tam_ma",
    ),
    "Heart of Stone": _ce(
        "vo_tinh",
        "Immune to Silence and halve the burden of incoming curses (+30 status resistance).",
        [
            {"id": "eff:Heart of Stone", "on": "always",
             "do": [{"mod": {"status_resist": 30}},
                    {"mod": {"status_immune": 1, "status": "silence"}}]},
        ],
    ),
    "Unblinking": _ce(
        "vo_tinh",
        "Shrug off Exposed armour shreds (+35 resist while Exposed).",
        [
            {"id": "eff:Unblinking", "on": "always", "if": [{"read": "own.status.exposed", "op": ">=", "value": 1}],
             "do": [{"mod": {"resist": 35}}]},
        ],
    ),
    "Unshaken": _ce(
        "vo_tinh",
        "Incoming timer pushbacks are halved (+50 timer resistance).",
        [
            {"id": "eff:Unshaken", "on": "always", "do": [{"mod": {"timer_resist": 50}}]},
        ],
    ),
    "Heaven Has No Heart": _ce(
        "vo_tinh",
        "Steady Power's always-on flat bonus rises to L5 +25. Closes: Your conditional L5 effects from other Ways do nothing.",
        [
            {"id": "eff:Heaven Has No Heart", "on": "always", "do": [{"mod": {"L5": 25}}]},
            {"id": "eff:Heaven Has No Heart closes", "on": "always", "fixed": True,
             "do": [{"mod": {"no_conditional_l5": 1}}]},
        ],
    ),
    "The Highest Forget Feeling": _ce(
        "vo_tinh",
        "Curses on you are cut short (+50 status resistance and Charmed/Silence immunity). Closes: You cannot form bonds (Dao partners, sworn siblings, disciples, or companions).",
        [
            {"id": "eff:The Highest Forget Feeling", "on": "always",
             "do": [{"mod": {"status_resist": 50}},
                    {"mod": {"status_immune": 1, "status": "silence"}},
                    {"mod": {"status_immune": 1, "status": "charmed"}},
                    {"mod": {"status_immune": 1, "status": "afraid"}}]},
            {"id": "eff:The Highest Forget Feeling closes", "on": "always", "fixed": True,
             "do": [{"mod": {"companion_power": -100}}]},
        ],
    ),
    "Stone Heart, Iron Hand": _ce(
        "vo_tinh",
        "Heart of Stone grants immunity to rule-altering curses (Silence, Sealed Meridian, Slowed Time, Bound). Closes: Your heals are halved (-50% healing taken).",
        [
            {"id": "eff:Stone Heart, Iron Hand sil", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "silence"}}]},
            {"id": "eff:Stone Heart, Iron Hand seal", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "sealed_meridian"}}]},
            {"id": "eff:Stone Heart, Iron Hand slow", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "slowed_time"}}]},
            {"id": "eff:Stone Heart, Iron Hand bound", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "bound"}}]},
            {"id": "eff:Stone Heart, Iron Hand afraid", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "afraid"}}]},
            {"id": "eff:Stone Heart, Iron Hand poss", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "possessed"}}]},
            {"id": "eff:Stone Heart, Iron Hand sqi", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "sealed_qi"}}]},
            {"id": "eff:Stone Heart, Iron Hand snare", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "snared"}}]},
            {"id": "eff:Stone Heart, Iron Hand hook", "on": "always", "do": [{"mod": {"status_immune": 1, "status": "hooked"}}]},
            {"id": "eff:Stone Heart, Iron Hand closes", "on": "always", "fixed": True, "do": [{"mod": {"heal_taken": -50}}]},
        ],
    ),

    # ---- 16. vuc (18 effects) ----
    "Unfold the Domain": _ce(
        "vuc",
        "At 10 s unfold your Domain for 12 s (costing 20% linh lực): gain L4 +20 while standing inside.",
        [
            {"id": "eff:Unfold the Domain open", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"ground_tag": {"tag": "domain", "for": 12.0, "cost_qi_share": 0.20}},
                    {"counter": {"id": "vuc_active", "set": 1}}]},
            {"id": "eff:Unfold the Domain mod", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"mod": {"L4": 20}}]},
        ],
        counters=[{"id": "vuc_active", "cap": 1, "each_for": 12.0}],
    ),
    "Quick Unfolding": _ce(
        "vuc",
        "Your Domain opens earlier (from 7 s onward, adding L4 +10 early).",
        [
            {"id": "eff:Quick Unfolding", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 7.0}, {"read": "time", "op": "<", "value": 10.0}],
             "do": [{"mod": {"L4": 15}}]},
        ],
    ),
    "Lingering Domain": _ce(
        "vuc",
        "Your Domain holds for 3 s longer (extending L4 +15 to 25 s).",
        [
            {"id": "eff:Lingering Domain", "on": "always",
             "if": [{"read": "time", "op": ">", "value": 22.0}, {"read": "time", "op": "<=", "value": 25.0}],
             "do": [{"mod": {"L4": 15}}]},
        ],
    ),
    "Domain Rules": _ce(
        "vuc",
        "While your Domain is unfolded (10-22 s), impose Bright Ground (Exposed) and Heavy Air (0.5 s timer delay).",
        [
            {"id": "eff:Domain Rules no_evade", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.no_evade", "op": ">=", "value": 1}],
             "do": [{"mod": {"no_evade": 1, "acc": 500}}]},
            {"id": "eff:Domain Rules heavy_air", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.heavy_air", "op": ">=", "value": 1}],
             "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}]},
            {"id": "eff:Domain Rules lords_stacks", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.lords_stacks", "op": ">=", "value": 1}],
             "do": [{"mod": {"stack_more": 25}}]},
            {"id": "eff:Domain Rules silent_ground", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.silent_ground", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "silence", "stacks": 1, "dur": 2, "side": "foe"}}]},
            {"id": "eff:Domain Rules bright_ground", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.bright_ground", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 3, "side": "foe"}}]},
            {"id": "eff:Domain Rules", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "tag.domain", "op": ">=", "value": 1},
                    {"read": "own.life.prep.vuc_rules.count", "op": "<=", "value": 0}],
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 3, "side": "foe"}},
                    {"timer": {"side": "foe", "which": "next", "by": 0.5}}]},
        ],
    ),
    "Third Rule": _ce(
        "vuc",
        "Impose a third Rule inside your Domain: your hits cannot be evaded.",
        [
            {"id": "eff:Third Rule", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 500}}]},
        ],
    ),
    "Rule Echo": _ce(
        "vuc",
        "Domain Rules echo 2 s after folding (applying Exposed at 22 s).",
        [
            {"id": "eff:Rule Echo", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 22.0}],
             "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 2, "side": "foe"}}]},
        ],
    ),
    "Domain Pressure": _ce(
        "vuc",
        "Each pulse the foe stands inside your Domain (10-22 s), apply 1 Slowed Time and 1 Sundered stack.",
        [
            {"id": "eff:Domain Pressure", "on": "pulse",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"status": {"id": "slowed_time", "stacks": 1, "dur": 3, "side": "foe"}},
                    {"status": {"id": "sundered", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Pressure Point": _ce(
        "vuc",
        "The opening pulse of your Domain inflicts Sealed Meridian on the foe.",
        [
            {"id": "eff:Pressure Point", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"status": {"id": "sealed_meridian", "stacks": 1, "dur": 2, "side": "foe"}}]},
        ],
    ),
    "No Room to Breathe": _ce(
        "vuc",
        "Inside your Domain, suffocate enemy regeneration with Stagnation.",
        [
            {"id": "eff:No Room to Breathe", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "time", "op": ">=", "value": 10.0}, {"read": "time", "op": "<=", "value": 22.0}],
             "do": [{"status": {"id": "stagnation", "stacks": 1, "dur": 3, "side": "foe"}}]},
        ],
    ),
    "Sanctuary": _ce(
        "vuc",
        "Inside your Domain (10-22 s), damage taken is dampened 20% and regeneration of both pools doubles.",
        [
            {"id": "eff:Sanctuary", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 20, "hregen_inc": 100, "regen": 0.035}}]},
        ],
    ),
    "Safe Unfolding": _ce(
        "vuc",
        "Unfolding your Domain at 10 s cleanses 5 debuff stacks.",
        [
            {"id": "eff:Safe Unfolding", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"cleanse": {"n": 5}}]},
        ],
    ),
    "Domain Shield": _ce(
        "vuc",
        "When your Domain folds at 22 s, restore a 4% max health body shield.",
        [
            {"id": "eff:Domain Shield", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 22.0}],
             "do": [{"shield": {"body": 0.04}}]},
        ],
    ),
    "Domain Lord": _ce(
        "vuc",
        "Your Domain counts as your chosen home ground even in blind fights (+12 L4 inside the Domain).",
        [
            {"id": "eff:Domain Lord ground", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"ground_tag": {"tag": "home_ground", "for": 12.0}}]},
            {"id": "eff:Domain Lord", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"mod": {"L4": 12}}]},
        ],
    ),
    "Carry the Ground": _ce(
        "vuc",
        "In blind encounters, unfold early at 6 s with +8 L4.",
        [
            {"id": "eff:Carry the Ground", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 6.0}, {"read": "time", "op": "<=", "value": 18.0}],
             "do": [{"mod": {"L4": 8}}]},
        ],
    ),
    "Ground Memory": _ce(
        "vuc",
        "Formations laid this season lend +8 L4 power inside your Domain.",
        [
            {"id": "eff:Ground Memory", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 10.0}, {"read": "time", "op": "<=", "value": 22.0}],
             "do": [{"mod": {"L4": 8}}]},
        ],
    ),
    "Within My Domain, I Decide": _ce(
        "vuc",
        "Unfold your Domain twice per fight (10-22 s and 28-40 s) with L4 +25 and full Rules. Closes: Outside your Domain, your hits deal 25% less (L2 -25).",
        [
            {"id": "eff:Within My Domain, I Decide open1", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"ground_tag": {"tag": "domain", "for": 12.0, "cost_qi_share": 0.20}}]},
            {"id": "eff:Within My Domain, I Decide open2", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 28.0}],
             "do": [{"ground_tag": {"tag": "domain", "for": 12.0, "cost_qi_share": 0.20}}]},
            {"id": "eff:Within My Domain, I Decide mod", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}],
             "do": [{"mod": {"L4": 25}}]},
            {"id": "eff:Within My Domain, I Decide closes", "on": "always", "fixed": True,
             "if": [{"read": "tag.domain", "op": "<", "value": 1}],
             "do": [{"mod": {"L2": -25}}]},
        ],
    ),
    "Endless Domain": _ce(
        "vuc",
        "Once unfolded at 15 s, your Domain never folds for the rest of the fight (permanent L4 +25). Closes: Costs 40% max linh lực to unfold and cannot open before 15 s.",
        [
            {"id": "eff:Endless Domain open", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "time", "op": ">=", "value": 15.0}],
             "do": [{"ground_tag": {"tag": "domain", "cost_qi_share": 0.40}}]},
            {"id": "eff:Endless Domain", "on": "always",
             "if": [{"read": "tag.domain", "op": ">=", "value": 1}, {"read": "time", "op": ">=", "value": 15.0}],
             "do": [{"mod": {"L4": 25}}]},
            {"id": "eff:Endless Domain closes", "on": "always", "fixed": True,
             "if": [{"read": "time", "op": "<", "value": 15.0}],
             "do": [{"mod": {"L4": -20}}]},
        ],
    ),
    "Domain of Crushing Heaven": _ce(
        "vuc",
        "Domain Pressure doubles its curse application (2 Slowed Time and 2 Sundered per pulse). Closes: You cannot evade or escape while inside your Domain.",
        [
            {"id": "eff:Domain of Crushing Heaven", "on": "pulse",
             "if": [{"read": "time", "op": ">=", "value": 10.0}, {"read": "time", "op": "<=", "value": 22.0}],
             "do": [{"status": {"id": "slowed_time", "stacks": 2, "dur": 3, "side": "foe"}},
                    {"status": {"id": "sundered", "stacks": 2, "dur": 4, "side": "foe"}}]},
            {"id": "eff:Domain of Crushing Heaven closes", "on": "always", "fixed": True,
             "if": [{"read": "time", "op": ">=", "value": 10.0}, {"read": "time", "op": "<=", "value": 22.0}],
             "do": [{"mod": {"no_evade": 1, "escape": -100}}]},
        ],
    ),
})
