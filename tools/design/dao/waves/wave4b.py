#!/usr/bin/env python3
"""Wave 4b modular Dao Way definitions (12 Open Ways).

Ways (alphabetical by id):
  1. phong_nguyet — Phong Nguyệt Đạo (06-phong-nguyet.md)
  2. quang        — Quang Đạo (25-quang.md)
  3. sat          — Sát Đạo (44-sat.md)
  4. si           — Si Đạo (90-si.md)
  5. sinh_tu      — Sinh Tử Đạo (27-sinh-tu.md)
  6. su           — Sư Đạo (80-su.md)
  7. thau         — Thâu Đạo (72-thau.md)
  8. thien        — Thiền Đạo (41-thien-zen.md)
  9. thuong       — Thương Đạo (54-thuong.md)
 10. tinh         — Tinh Đạo (09-tinh.md)
 11. tran_seal    — Trấn Đạo (61-tran.md)
 12. tu_thoi      — Tứ Thời Đạo (05-tu-thoi.md)
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
import silhouette_lib


def _make_sil(archetype: str, **kwargs: Any):
    def _gen(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(archetype, **kwargs)
    return _gen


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


SILHOUETTES: dict[str, Any] = {
    "sil_phong_nguyet": _make_sil(
        "lotus_bloom", rotate_deg=14.0, r_scale=1.04, bend_delta=4.0, shape_variant=0
    ),
    "sil_quang": _make_sil(
        "lantern_halo", rotate_deg=0.0, r_scale=1.05, bend_delta=-2.0, shape_variant=1
    ),
    "sil_sat": _make_sil(
        "asymmetric_claw", rotate_deg=18.0, mirror_x=False, r_scale=1.06, bend_delta=5.0, shape_variant=2
    ),
    "sil_si": _make_sil(
        "trident_lance", rotate_deg=-12.0, mirror_x=True, r_scale=1.05, bend_delta=3.0, shape_variant=3
    ),
    "sil_sinh_tu": _make_sil(
        "hourglass_split", rotate_deg=10.0, r_scale=1.04, bend_delta=-4.0, shape_variant=4
    ),
    "sil_su": _make_sil(
        "canopy_tree", rotate_deg=-8.0, r_scale=1.04, bend_delta=2.0, shape_variant=5
    ),
    "sil_thau": _make_sil(
        "counter_swirl", rotate_deg=22.0, r_scale=1.06, bend_delta=-3.0, shape_variant=6
    ),
    "sil_thien": _make_sil(
        "pagoda_tiers", rotate_deg=0.0, r_scale=1.04, bend_delta=0.0, shape_variant=7
    ),
    "sil_thuong": _make_sil(
        "halberd_sweep", rotate_deg=-14.0, mirror_x=False, r_scale=1.06, bend_delta=-4.0, shape_variant=0
    ),
    "sil_tinh": _make_sil(
        "compass_cross", rotate_deg=16.0, r_scale=1.05, bend_delta=3.0, shape_variant=1
    ),
    "sil_tran_seal": _make_sil(
        "bastion_arch", rotate_deg=6.0, r_scale=1.05, bend_delta=-3.0, shape_variant=2
    ),
    "sil_tu_thoi": _make_sil(
        "radial_swirl", rotate_deg=-20.0, r_scale=1.05, bend_delta=4.0, shape_variant=3
    ),
}


WAYS: list[dict[str, Any]] = [
    # 1. Phong Nguyệt Đạo (06-phong-nguyet.md)
    {
        "id": "phong_nguyet",
        "name": "Phong Nguyệt Đạo",
        "title": "Phong Hoa Tuyết Nguyệt",
        "gloss": "Wind, Flowers, Snow, Moon",
        "summary": "Four-Beauty breadth set bonuses, healing crits, wind-to-petal tempo chains, and snow-calm Cold/Light grace.",
        "category": "arts",
        "accent": "#F2B8D8",
        "req": {},
        "silhouette": "sil_phong_nguyet",
        "road_name": "Phong Nguyệt Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Kiến Phong Nguyệt (Glimpse of the Four Beauties)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "evade_pct", "healing_pct", "health_regen_pct", "soul_res_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "phong", "name": "Phong", "gloss": "Wind",
                "small_name": "Gió Khí", "small": [("art_speed_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Gió Nhẹ (Breeze)", [("art_speed_pct", [], 2.0)]),
                    ("Liễu Rủ (Willow in Wind)", [("evade_pct", [], 2.0)]),
                    ("Hương Gió (Scent on the Wind)", [("art_speed_pct", [], 1.0), ("healing_pct", [], 1.0)]),
                ],
                "major": eff("Phong Tống Hoa (Wind Carries Petals)", "Wind Carries Petals", "major",
                             "Each art you fire gives your next heal +10% (cap +50%), and each heal gives your next art +5% art speed (cap +25%)."),
                "minors": [
                    eff("Gió Thoảng (Light Breeze)", "Light Breeze", "minor", "+5% art speed while above 70% health."),
                    eff("Phong Cảnh (Wind Beauty)", "Wind Beauty", "minor", "+5% art speed; counts as a Beauty for The Four Beauties."),
                ],
            },
            {
                "id": "hoa", "name": "Hoa", "gloss": "Flowers",
                "small_name": "Hoa Khí", "small": [("healing_pct", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Mai Tuyết (Plum in Snow)", [("healing_pct", [], 2.0)]),
                    ("Mẫu Đơn (Peony)", [("crit_chance_pct", [], 2.0)]),
                    ("Cúc (Chrysanthemum)", [("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff("Hoa Khai Bạo Kích (Flowers Bloom on the Crit)", "Flowers Bloom on the Crit", "major",
                             "Your crits heal you for 1.5% of max health (once per 0.5 s)."),
                "minors": [
                    eff("Hương Thơm (Fragrance)", "Fragrance", "minor", "Your heals over 3% of max health give +2 pp crit chance for 3 s."),
                    eff("Hoa Cảnh (Flower Beauty)", "Flower Beauty", "minor", "+8% healing; counts as a Beauty for The Four Beauties."),
                ],
            },
            {
                "id": "tuyet", "name": "Tuyết", "gloss": "Snow",
                "small_name": "Tuyết Khí", "small": [("attack_pct", ["cold"], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Tuyết Đầu (First Snow)", [("attack_pct", ["cold"], 2.0)]),
                    ("Tuyết Lặng (Snow Calm)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Tuyết Đọng (Drift)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Tuyết Lạc Vô Thanh (Snow Falls Silently)", "Snow Falls Silently", "major",
                             "Your crits deal +1% crit damage per Ice stack on the target (cap +40%)."),
                "minors": [
                    eff("Lạnh Tỉnh (Cold Clarity)", "Cold Clarity", "minor", "Heart demon gain from fights -20%."),
                    eff("Tuyết Cảnh (Snow Beauty)", "Snow Beauty", "minor", "Your Cold hits apply 1 Ice stack for 6 pulses; counts as a Beauty for The Four Beauties."),
                ],
            },
            {
                "id": "nguyet", "name": "Nguyệt", "gloss": "Moon",
                "small_name": "Nguyệt Khí", "small": [("attack_pct", ["light"], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Trăng Nước (Moon on Water)", [("attack_pct", ["light"], 2.0)]),
                    ("Ngắm Trăng (Moon Gaze)", [("crit_chance_pct", [], 2.0)]),
                    ("Lầu Trăng (Moon Pavilion)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Vọng Nguyệt Kích (Moon-Viewing Strike)", "Moon-Viewing Strike", "major",
                             "Your first crit every 5 s deals L5 +40."),
                "minors": [
                    eff("Trông Trăng (Moon Watch)", "Moon Watch", "minor", "While you have not crit for 3 s, +5 pp crit chance."),
                    eff("Nguyệt Cảnh (Moon Beauty)", "Moon Beauty", "minor", "+2 pp crit chance; counts as a Beauty for The Four Beauties."),
                ],
            },
            {
                "id": "tu_canh", "name": "Tứ Cảnh", "gloss": "The Four Beauties",
                "small_name": "Tứ Cảnh Ý", "small": [("crit_damage_pct", [], 1.0), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Tranh Tứ Bình (Scroll of Four)", [("crit_damage_pct", [], 2.0)]),
                    ("Mắt Thi Nhân (Poet's Eye)", [("crit_chance_pct", [], 1.0), ("healing_pct", [], 1.0)]),
                    ("Vườn Bốn Mùa (Four Seasons Garden)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Tứ Cảnh Hợp (The Four Beauties)", "The Four Beauties", "major",
                             "For each Beauty minor you hold, your crits deal L5 +8 (all four: +32) and restore 0.5% max linh lực."),
                "minors": [
                    eff("Song Cảnh (Two Beauties)", "Two Beauties", "minor", "With 2+ Beauties, +3 pp crit chance."),
                    eff("Tứ Cảnh Tề (Four Together)", "Four Together", "minor", "With all 4 Beauties, crit damage you take is dampened 20%."),
                ],
            },
        ],
        "capstones": [
            cap("tu_canh", "Mỹ Tức Phong (Beauty Is the Blade)", "Beauty Is the Blade", "keystone",
                "Your crit multiplier cap is +0.3 higher while you hold all four Beauties.",
                "Your non-crit hits deal 25% less (L2 -25)."),
            cap("tu_canh", "Phong Hoa Tuyết Nguyệt (Wind, Flowers, Snow, Moon)", "Wind, Flowers, Snow, Moon", "keystone",
                "Each Beauty minor you own counts twice for The Four Beauties.",
                "Your heals are 25% weaker and your crit damage -15%."),
            cap("hoa", "Hoa Bạo (Flowers on the Crit)", "Flowers on the Crit", "keystone",
                "Flowers Bloom on the Crit heals 2.5% (once per 0.5 s).",
                "Your max health is 25% lower."),
        ],
    },
    # 2. Quang Đạo (25-quang.md)
    {
        "id": "quang",
        "name": "Quang Đạo",
        "title": "Quang Minh",
        "gloss": "Radiance — Light Laid Bare",
        "summary": "Extended Exposed uptime, buff-stripping Light dispels, Chaos/Soul-stopping Halos, and curse-punishing Judgement.",
        "category": "element",
        "accent": "#FFE896",
        "req": {},
        "silhouette": "sil_quang",
        "road_name": "Quang Minh Lộ",
        "road_spec": [("attack_pct", ["light"], 2.0)],
        "start_name": "Kiến Quang Minh (Glimpse of Radiance)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "defense_pct", "healing_pct", "resist_pct", "resist_pen_pct",
            "soul_res_pct", "status_duration_pct", "status_resist_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "quang", "name": "Quang", "gloss": "Radiance",
                "small_name": "Quang Tia", "small": [("attack_pct", ["light"], 1.2), ("resist_pen_pct", ["light"], 0.8)],
                "notables": [
                    ("Chói Lòa (Blinding)", [("attack_pct", ["light"], 2.0)]),
                    ("Tia Trong (Clear Ray)", [("resist_pen_pct", ["light"], 2.0)]),
                    ("Tia Thuần (Pure Beam)", [("crit_damage_pct", ["light"], 2.0)]),
                ],
                "major": eff("Hiển Lộ (Laid Bare)", "Laid Bare", "major",
                             "Your Light hits apply Exposed; if already Exposed by you, extend it by 1 pulse (up to 6 pulses)."),
                "minors": [
                    eff("Dư Quang (Lingering Light)", "Lingering Light", "minor", "Exposed you apply to an already Exposed target lasts 1 pulse longer."),
                    eff("Tắm Nắng (Sunlit)", "Sunlit", "minor", "Your non-Light hits deal L5 +10 to an Exposed target."),
                ],
            },
            {
                "id": "tinh", "name": "Tịnh", "gloss": "Purity",
                "small_name": "Tịnh Quang", "small": [("status_resist_pct", [], 1.0), ("attack_pct", ["light"], 1.0)],
                "notables": [
                    ("Bạch Hỏa (White Fire)", [("attack_pct", ["light"], 2.0)]),
                    ("Mắt Trong (Clear Eyes)", [("status_resist_pct", [], 2.0)]),
                    ("Nước Thánh (Holy Water)", [("status_resist_pct", [], 1.0), ("healing_pct", [], 1.0)]),
                ],
                "major": eff("Tịnh Trừ (Dispel)", "Dispel", "major",
                             "Each Light hit removes 3 enemy buff stacks (once per pulse); gain L5 +1 per stack removed recently (cap +30)."),
                "minors": [
                    eff("Quang Sạch (Clean Light)", "Clean Light", "minor", "Each Light hit you land cleanses 1 debuff stack from you."),
                    eff("Không Bóng (Unshadowed)", "Unshadowed", "minor", "Darkness and blind accuracy penalties on you are halved."),
                ],
            },
            {
                "id": "thu_quang", "name": "Thự Quang", "gloss": "First Light",
                "small_name": "Thự Tia", "small": [("accuracy_pct", [], 1.0), ("crit_chance_pct", ["light"], 1.0)],
                "notables": [
                    ("Kích Rạng Đông (Dawn Strike)", [("crit_chance_pct", ["light"], 2.0)]),
                    ("Tia Đầu (First Ray)", [("accuracy_pct", [], 2.0)]),
                    ("Sáng Trong (Clear Morning)", [("resist_pen_pct", ["light"], 1.0), ("accuracy_pct", [], 1.0)]),
                ],
                "major": eff("Thự Quang (First Light)", "First Light", "major",
                             "For the first 6 s of a fight, every hit you land applies Exposed and the foe cannot evade."),
                "minors": [
                    eff("Đường Sáng (Lit Path)", "Lit Path", "minor", "Your first Light art each fight fires 1 s sooner."),
                    eff("Bình Minh Lên (Day Breaks)", "Day Breaks", "minor", "Your crits in the first 10 s apply Exposed for 1 pulse."),
                ],
            },
            {
                "id": "hao_quang", "name": "Hào Quang", "gloss": "Halo",
                "small_name": "Quang Vòng", "small": [("defense_pct", [], 1.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Vòng Sáng (Ring of Light)", [("defense_pct", [], 2.0)]),
                    ("Hộ Quang (Halo Ward)", [("ward_efficiency_pct", [], 2.0)]),
                    ("Thuẫn Sáng (Bright Shield)", [("defense_pct", [], 1.0), ("resist_pct", ["chaos"], 1.0)]),
                ],
                "major": eff("Hào Quang (Halo)", "Halo", "major",
                             "Your ward shields also stop Chaos at 40% and Soul at 20%, gaining +1% ward strength per hit fully stopped (cap +30%)."),
                "minors": [
                    eff("Quang Hộ (Radiant Guard)", "Radiant Guard", "minor", "When your ward stops a Chaos hit, apply Exposed to the attacker for 1 pulse."),
                    eff("Ánh Ấm (Warm Light)", "Warm Light", "minor", "Your wards heal you for 1% of max health when cast."),
                ],
            },
            {
                "id": "phan_xet", "name": "Phán Xét", "gloss": "Judgement",
                "small_name": "Phán Khí", "small": [("attack_pct", ["light"], 1.0), ("status_duration_pct", ["curse"], 1.0)],
                "notables": [
                    ("Phán Quyết (Verdict)", [("attack_pct", ["light"], 2.0)]),
                    ("Án Dài (Long Sentence)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Búa Phán (Gavel)", [("crit_damage_pct", ["light"], 2.0)]),
                ],
                "major": eff("Phán Xét (Judgement)", "Judgement", "major",
                             "Gain L5 +6 per curse cleansed from yourself this fight (cap +30), plus L5 +25 against a foe that cursed you."),
                "minors": [
                    eff("Tội Hiện (Sin Revealed by Light)", "Sin Revealed by Light", "minor",
                        "Your Light hits deal L5 +15 to a foe bearing Corpse Rot, Chaos statuses, or a demonic tag."),
                    eff("Không Trốn (No Hiding)", "No Hiding", "minor", "Foes cannot escape from you while Exposed."),
                ],
            },
        ],
        "capstones": [
            cap("quang", "Vô Sở Độn Hình (Nothing Hides)", "Nothing Hides", "keystone",
                "Exposed from you has no refresh limit and adds duration up to 10 pulses.",
                "Your hits deal no damage to a target that is not Exposed for the first 3 s."),
            cap("thu_quang", "Quang Minh (Radiance)", "Radiance", "keystone",
                "Your Light hits cannot be evaded and gain 10% bypass_share on every part.",
                "Your arts cannot be Light and another element at once (no Light conversion)."),
            cap("hao_quang", "Nội Nhật (The Sun Within)", "The Sun Within", "keystone",
                "Your Halo stops Chaos at 50% and Soul at 30% (the caps).",
                "Your hits deal 25% less (L2 -25)."),
            cap("phan_xet", "Thiên Kính (Heaven's Mirror)", "Heaven's Mirror", "keystone",
                "Each curse a foe places on you is also placed on it.",
                "You cannot place curses other than Exposed."),
        ],
    },
    # 3. Sát Đạo (44-sat.md)
    {
        "id": "sat",
        "name": "Sát Đạo",
        "title": "Tu La",
        "gloss": "Killing — the Asura Way",
        "summary": "Executioner culls, consecutive battle streaks, blood-sea mutual ruin, and cold-blooded killing intent.",
        "category": "rules",
        "accent": "#D9434E",
        "req": {},
        "silhouette": "sil_sat",
        "road_name": "Tu La Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Kiến Tu La (Glimpse of the Asura)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "healing_pct", "khi_huyet_pct", "pierce_pct", "status_duration_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "sat_y", "name": "Sát Ý", "gloss": "Killing Intent",
                "small_name": "Sát Khí", "small": [("attack_pct", [], 1.2), ("status_duration_pct", ["curse"], 0.8)],
                "notables": [
                    ("Mắt Sát Thủ (Cold Eyes of a Killer)", [("attack_pct", [], 2.0)]),
                    ("Khí Nhuốm Máu (Bloodstained Aura)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Bóng Tử (Death's Shadow)", [("pierce_pct", [], 2.0)]),
                ],
                "major": eff("Sát Ý Lẫm Lẫm (Killing Intent)", "Killing Intent", "major",
                             "At fight start, the foe gains Thunder debuff stacks equal to 1 per 10 cultivators killed (cap 15)."),
                "minors": [
                    eff("Ánh Mắt Tử (Glare of Death)", "Glare of Death", "minor", "The foe's first art each fight is delayed by 0.5 s."),
                    eff("Danh Sát Thủ (Killer's Name)", "Killer's Name", "minor", "Foes two realms below you may flee before the fight."),
                ],
            },
            {
                "id": "chien_lien", "name": "Chiến Liên", "gloss": "Battle Streak",
                "small_name": "Chiến Khí", "small": [("attack_pct", [], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Bất Bại (Unbeaten)", [("attack_pct", [], 2.0)]),
                    ("Dày Dạn Trận (War-Worn)", [("khi_huyet_pct", [], 2.0)]),
                    ("Khát Chiến (Hunger for Battle)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Chiến Liên (Battle Streak)", "Battle Streak", "major",
                             "Each consecutive fight won grants 1 Streak (cap 20): L1 +1% damage each; a loss or flight resets it."),
                "minors": [
                    eff("Máu Còn Nóng (Warm Blood)", "Warm Blood", "minor", "A fight in the same month as your last win starts with 10% extra linh lực."),
                    eff("Giữ Chuỗi (Streak Guard)", "Streak Guard", "minor", "Your first loss halves your Battle Streak instead of resetting it."),
                ],
            },
            {
                "id": "dao_phu", "name": "Đao Phủ", "gloss": "The Executioner",
                "small_name": "Đao Khí", "small": [("crit_damage_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Đao Phủ Thủ (Headsman)", [("crit_damage_pct", [], 2.0)]),
                    ("Nhát Cuối (Final Stroke)", [("attack_pct", [], 2.0)]),
                    ("Không Tha (Mercy Denied)", [("pierce_pct", [], 2.0)]),
                ],
                "major": eff("Án Tử (Death Sentence)", "Death Sentence", "major",
                             "Your crits on a target below 30% health deal +25% crit damage."),
                "minors": [
                    eff("Ngửi Thấy Yếu (Smell Weakness)", "Smell Weakness", "minor", "Your hits on a target below 30% health deal L5 +15."),
                    eff("Giết Gọn (Clean Kill)", "Clean Kill", "minor", "Your hits on a target below 15% health restore 1% of max linh lực."),
                ],
            },
            {
                "id": "huyet_hai", "name": "Huyết Hải Tu La", "gloss": "The Asura's Sea of Blood",
                "small_name": "Tu La Khí", "small": [("healing_pct", [], 0.8), ("attack_pct", [], 1.2)],
                "notables": [
                    ("Biển Đỏ (Red Sea)", [("healing_pct", [], 2.0)]),
                    ("Tu La Nộ (Asura's Rage)", [("attack_pct", [], 2.0)]),
                    ("Sáu Tay (Six Arms)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Lưỡng Bại Câu Thương (Mutual Ruin)", "Mutual Ruin", "major",
                             "Your hits deal L5 +1 per 8% of total max health lost by both sides this fight (cap +40)."),
                "minors": [
                    eff("Sương Huyết (Blood Haze)", "Blood Haze", "minor", "When both sides are below 50% health, your leech is doubled."),
                    eff("Thế Tu La (Asura's Stance)", "Asura's Stance", "minor", "While below 50% health, gain +15% art speed."),
                ],
            },
            {
                "id": "lanh_huyet", "name": "Lãnh Huyết", "gloss": "Cold Blood",
                "small_name": "Lãnh Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Băng Trong Tim (Ice in the Heart)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Sát Thủ Lặng (Calm Killer)", [("crit_chance_pct", [], 2.0)]),
                    ("Lưỡi Vững (Steady Blade)", [("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Lãnh Huyết (Cold Blood)", "Cold Blood", "major",
                             "Each cultivator you kill removes 2 heart demon."),
                "minors": [
                    eff("Không Ác Mộng (No Nightmares)", "No Nightmares", "minor", "Heart demon gained from grim events is halved."),
                    eff("Lặng Giữa Thảm Sát (Calm in Carnage)", "Calm in Carnage", "minor",
                        "Your crits on a target below 20% health grant +10 pp crit chance on your next hit."),
                ],
            },
        ],
        "capstones": [
            cap("dao_phu", "Thiên Tử Tại Hậu (A Thousand Deaths Behind You)", "A Thousand Deaths Behind You", "keystone",
                "Cull: a non-boss foe at or below 12% max health at the defeat check goes Down outright.",
                "You cannot heal or leech at all."),
            cap("huyet_hai", "Tu La (Asura)", "Asura", "keystone",
                "Mutual Ruin scales at L5 +1 per 5% lost (cap +60).",
                "Your max health is 20% lower and your regeneration is dampened by 100."),
            cap("chien_lien", "Bách Chiến Bất Bại (Hundred Battles Unbeaten)", "Hundred Battles Unbeaten", "keystone",
                "Battle Streak's cap rises to 50.",
                "A loss costs 1 year of lifespan per 10 Streak lost."),
        ],
    },
    # 4. Si Đạo (90-si.md)
    {
        "id": "si",
        "name": "Si Đạo",
        "title": "Si",
        "gloss": "Obsession — One Thought Above All",
        "summary": "Single-tag devotion, resetting Infatuation stacks, heart-demon fueled madness, and a lifelong Peerless Art.",
        "category": "rules",
        "accent": "#C45BE0",
        "req": {},
        "silhouette": "sil_si",
        "road_name": "Nhất Niệm Lộ",
        "road_spec": [("attack_pct", ["art"], 2.0)],
        "start_name": "Kiến Nhất Niệm (Glimpse of Obsession)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "khi_huyet_pct", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "nhat_niem", "name": "Nhất Niệm", "gloss": "One Thought",
                "small_name": "Nhất Niệm Khí", "small": [("attack_pct", ["art"], 1.2), ("crit_damage_pct", ["art"], 0.8)],
                "notables": [
                    ("Một Thứ (One Thing)", [("attack_pct", ["art"], 2.0)]),
                    ("Một Điểm (Single Point)", [("crit_damage_pct", ["art"], 2.0)]),
                    ("Tầm Nhìn Hẹp (Tunnel Vision)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": eff("Nhất Niệm (One Thought)", "One Thought", "major",
                             "Choose one tag at the glimpse: hits with it deal L5 +25; hits without it deal L2 -30."),
                "minors": [
                    eff("Tâm Hẹp (Narrow Mind)", "Narrow Mind", "minor", "Arts with your chosen tag cost 15% less; arts without it cost 25% more."),
                    eff("Chuyên Tâm (Single-Minded)", "Single-Minded", "minor", "Silence on your chosen tag lasts half as long."),
                ],
            },
            {
                "id": "si_me", "name": "Si Mê", "gloss": "Infatuation",
                "small_name": "Si Mê Khí", "small": [("attack_pct", ["art"], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Say Mê (Smitten)", [("attack_pct", ["art"], 2.0)]),
                    ("Tận Tụy (Devotion)", [("art_speed_pct", [], 2.0)]),
                    ("Tương Tư (Lovesick)", [("crit_damage_pct", ["art"], 2.0)]),
                ],
                "major": eff("Si Mê (Infatuation)", "Infatuation", "major",
                             "Each hit with your chosen tag grants 1 Obsession (cap 25, L5 +2 each); hitting without it resets Obsession."),
                "minors": [
                    eff("Mê Lâu (Lingering Obsession)", "Lingering Obsession", "minor", "A hit without your chosen tag halves Obsession instead of resetting it."),
                    eff("Chìm Đắm (Lost in It)", "Lost in It", "minor", "At 25 Obsession, gain +10% art speed."),
                ],
            },
            {
                "id": "quen_minh", "name": "Quên Mình", "gloss": "Self-Forgetting",
                "small_name": "Vong Ngã Khí", "small": [("attack_pct", ["art"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Quên Ăn (Forget to Eat)", [("attack_pct", ["art"], 2.0)]),
                    ("Quên Ngủ (Forget to Sleep)", [("khi_huyet_pct", [], 2.0)]),
                    ("Nhập Tâm (Absorbed)", [("crit_damage_pct", ["art"], 2.0)]),
                ],
                "major": eff("Vong Ngã (Forget the Self)", "Forget the Self", "major",
                             "Each 1% of unscoped damage bonus you hold converts to 1.2% for your chosen tag."),
                "minors": [
                    eff("Đồ Duy Nhất (Single Gear)", "Single Gear", "minor", "Artifacts matching your chosen tag grant +15% artifact power."),
                    eff("Bất Cẩn (Careless)", "Careless", "minor", "Your ward strength -15%, your chosen tag attack +10%."),
                ],
            },
            {
                "id": "dien", "name": "Điên", "gloss": "Madness",
                "small_name": "Cuồng Khí", "small": [("attack_pct", ["art"], 1.0), ("crit_chance_pct", ["art"], 1.0)],
                "notables": [
                    ("Mắt Dại (Wild Eyes)", [("attack_pct", ["art"], 2.0)]),
                    ("Tâm Sốt (Fever Mind)", [("crit_damage_pct", ["art"], 2.0)]),
                    ("Sức Điên (Mad Strength)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Si Cuồng (Madness)", "Madness", "major",
                             "Your hits deal L5 +1 per 2 heart demon (cap +40); qi deviation chance is +50% at breakthroughs."),
                "minors": [
                    eff("Chấp Nhận (Embrace It)", "Embrace It", "minor", "Heart demon above half its limit no longer lowers your fight stats."),
                    eff("Sốt Ruột (Fevered)", "Fevered", "minor", "+10% art speed while heart demon is above half."),
                ],
            },
            {
                "id": "tuyet_ky", "name": "Tuyệt Kỹ", "gloss": "The Peerless Art",
                "small_name": "Tuyệt Kỹ Khí", "small": [("attack_pct", ["art"], 1.0), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Chiêu Luyện (Polished Art)", [("attack_pct", ["art"], 2.0)]),
                    ("Ngộ Thầy (Master's Insight)", [("ngo_tinh", [], 2.0)]),
                    ("Chiêu Riêng (Signature Move)", [("crit_damage_pct", ["art"], 2.0)]),
                ],
                "major": eff("Tuyệt Kỹ (Peerless Art)", "Peerless Art", "major",
                             "Choose one art: each cultivator it defeats grants +1 Mastery (cap 50, +1% damage and -0.5% cost each)."),
                "minors": [
                    eff("Luyện Tập (Practice)", "Practice", "minor", "Peerless Art Mastery also grows by 1 per season of seclusion."),
                    eff("Chiêu Quen (Known Art)", "Known Art", "minor", "Your Peerless Art's first firing comes 1 s sooner."),
                ],
            },
        ],
        "capstones": [
            cap("nhat_niem", "Nhất Si Vạn Không (Master of One Thing, Nothing Else)", "Master of One Thing, Nothing Else", "keystone",
                "One Thought's bonus rises to L5 +50.",
                "Your arts without the chosen tag cannot be slotted."),
            cap("si_me", "Si Vô Tận (Obsession Without End)", "Obsession Without End", "keystone",
                "Infatuation's cap rises to 40 Obsession at L5 +1 each.",
                "Your max health is 25% lower."),
            cap("dien", "Cuồng Thánh (Mad Sage)", "Mad Sage", "keystone",
                "Madness's cap rises to +60 and heart demon cannot cause qi deviation in fights.",
                "Your heart demon never decays."),
            cap("tuyet_ky", "Chiêu Tức Nhân (The Art Is the Man)", "The Art Is the Man", "keystone",
                "Peerless Art's Mastery cap rises to 100.",
                "You may slot only the Peerless Art and wards."),
        ],
    },
    # 5. Sinh Tử Đạo (27-sinh-tu.md)
    {
        "id": "sinh_tu",
        "name": "Sinh Tử Đạo",
        "title": "Sinh Diệt",
        "gloss": "Life and Death — Arising and Passing",
        "summary": "Overflow healing turned into Light damage, anti-heal Withering, Down-step threshold walking, Corpse Rot, and longevity.",
        "category": "heaven",
        "accent": "#68C49E",
        "req": {},
        "silhouette": "sil_sinh_tu",
        "road_name": "Sinh Diệt Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Kiến Sinh Tử (Glimpse of Life and Death)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "healing_pct", "healing_taken_pct",
            "health_regen_inc_pct", "health_regen_pct", "khi_huyet_pct", "lifespan_pct",
            "linh_luc_pct", "resist_pen_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "sinh", "name": "Sinh", "gloss": "Life",
                "small_name": "Sinh Khí", "small": [("healing_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Suối Sống (Spring of Life)", [("healing_pct", [], 2.0)]),
                    ("Mạch Xanh (Green Pulse)", [("health_regen_pct", [], 2.0)]),
                    ("Hồi Xuân (Quickening)", [("health_regen_inc_pct", [], 2.0)]),
                ],
                "major": eff("Sinh Sinh Bất Tức (Life Overflowing)", "Life Overflowing", "major",
                             "Healing you receive past full health is dealt to the foe as Light damage at 60% of the overflow."),
                "minors": [
                    eff("Nước Sống (Living Water)", "Living Water", "minor", "Your heals over 5% of max health also restore 2% of max linh lực."),
                    eff("Sinh Lực (Vigour)", "Vigour", "minor", "+10% healing while above 80% health."),
                ],
            },
            {
                "id": "diet", "name": "Diệt", "gloss": "Death",
                "small_name": "Tử Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Lạnh Mộ (Grave Cold)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Chạm Chết (Death Touch)", [("attack_pct", ["chaos"], 2.0)]),
                    ("Cát Bụi (Dust to Dust)", [("resist_pen_pct", ["chaos"], 2.0)]),
                ],
                "major": eff("Khô Thủ (Withering Hand)", "Withering Hand", "major",
                             "Your Chaos hits apply Withering; each pulse a Withered foe heals, apply 3 Poison stacks for 6 pulses."),
                "minors": [
                    eff("Tử Nhẫn (Death's Patience)", "Death's Patience", "minor", "Withering you apply lasts 2 pulses longer."),
                    eff("Tàn Hơi (Last Breath)", "Last Breath", "minor", "A Withered foe below 30% health has its regeneration dampened by 100."),
                ],
            },
            {
                "id": "ranh_gioi", "name": "Ranh Giới", "gloss": "The Threshold",
                "small_name": "Ranh Khí", "small": [("khi_huyet_pct", [], 1.0), ("healing_taken_pct", [], 1.0)],
                "notables": [
                    ("Bờ Sinh (Edge of Life)", [("khi_huyet_pct", [], 2.0)]),
                    ("Cơ Hội Hai (Second Chance)", [("healing_taken_pct", [], 2.0)]),
                    ("Cửa Tử (Death's Door)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Hành Ranh (Walk the Threshold)", "Walk the Threshold", "major",
                             "Once per fight refuse Down at 1 health and avoid hits for 1 s; each threshold crossed grants +1% permanent max health (cap +10%)."),
                "minors": [
                    eff("Tối Hậu Chiêu (Last Act)", "Last Act", "minor", "At the Down step's last act, your next ready art fires at once with L5 +40."),
                    eff("Cận Tử (Near Death)", "Near Death", "minor", "While below 20% health, healing you receive is 50% stronger."),
                ],
            },
            {
                "id": "thi_khi", "name": "Thi Khí", "gloss": "Corpse Qi",
                "small_name": "Thi Khí Vụ", "small": [("attack_pct", ["over_time"], 1.0), ("attack_pct", ["chaos"], 1.0)],
                "notables": [
                    ("Sương Mộ (Grave Mist)", [("attack_pct", ["over_time"], 2.0)]),
                    ("Uống Thối (Rot Drinker)", [("healing_pct", [], 1.0), ("attack_pct", ["chaos"], 1.0)]),
                    ("Thịt Lạnh (Cold Meat)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Thi Khí (Corpse Qi)", "Corpse Qi", "major",
                             "Your Chaos crits apply Corpse Rot (1% standing fee), and each pulse you heal 50% of the health it removed."),
                "minors": [
                    eff("Thối Lan (Rot Spreads)", "Rot Spreads", "minor", "While your Corpse Rot is on the foe, your Chaos hits apply 2 Poison stacks for 4 pulses."),
                    eff("Gió Mộ (Grave Wind)", "Grave Wind", "minor", "Corpse Rot you apply also applies 5 Stagnation stacks every 3 pulses."),
                ],
            },
            {
                "id": "truong_sinh", "name": "Trường Sinh", "gloss": "Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 1.0), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Năm Dài (Long Years)", [("lifespan_pct", [], 2.0)]),
                    ("Thông Già (Old Pine)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tim Chậm (Slow Heart)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Trường Xuân (Undying Spring)", "Undying Spring", "major",
                             "Your health regeneration increases by 2% per 10 years of remaining lifespan (cap +30%)."),
                "minors": [
                    eff("Gửi Năm (Bank the Years)", "Bank the Years", "minor", "Lifespan costs from Effects are 30% lower."),
                    eff("Bất Lão (Ageless)", "Ageless", "minor", "Your stats do not fall in old age until the last 10% of your lifespan."),
                ],
            },
        ],
        "capstones": [
            cap("diet", "Sinh Tử Lưỡng Giới (Crossing the Line Both Ways)", "Crossing the Line Both Ways", "keystone",
                "While the foe is Withered by you, healing it receives is dealt to it as Chaos damage instead.",
                "You cannot be healed by any source but regeneration."),
            cap("sinh", "Sinh Thương (The Living Wound)", "The Living Wound", "keystone",
                "Life Overflowing deals 100% of overflow healing.",
                "Your direct hits deal 40% less (L2 -40)."),
            cap("ranh_gioi", "Tam Quá Quỷ Môn (Thrice-Crossed)", "Thrice-Crossed", "keystone",
                "Walk the Threshold may refuse Down twice per fight.",
                "Your max health is 35% lower."),
            cap("thi_khi", "Thi Vương (Corpse Lord)", "Corpse Lord", "enabler",
                "You may hold 2 Corpse Rots on a target, each with its own fee.",
                "You cannot apply Poison by hits."),
            cap("truong_sinh", "Vạn Thọ (Ten Thousand Years)", "Ten Thousand Years", "keystone",
                "Undying Spring counts every 5 years of remaining lifespan (cap +50%).",
                "Every breakthrough you attempt costs 2% more lifespan, success or not."),
        ],
    },
    # 6. Sư Đạo (80-su.md)
    {
        "id": "su",
        "name": "Sư Đạo",
        "title": "Truyền Đăng",
        "gloss": "Teaching — Passing the Lamp",
        "summary": "NPC pupils in the world, comprehension through teaching, lineage-boosted arts, breakthrough mentoring, and lasting legacy.",
        "category": "life",
        "accent": "#E8C574",
        "req": {},
        "silhouette": "sil_su",
        "road_name": "Truyền Đăng Lộ",
        "road_spec": [("ngo_tinh", [], 2.0)],
        "start_name": "Kiến Truyền Đăng (Glimpse of Passing the Lamp)",
        "theme_stats": [
            "attack_pct", "dao_tam", "khi_huyet_pct", "mission_income_pct",
            "ngo_tinh", "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "mon_ha", "name": "Môn Hạ", "gloss": "Pupils in the World",
                "small_name": "Môn Hạ Ý", "small": [("mission_income_pct", [], 1.0), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Nhiều Trò (Many Pupils)", [("mission_income_pct", [], 2.0)]),
                    ("Thầy Kiên Nhẫn (Patient Master)", [("ngo_tinh", [], 2.0)]),
                    ("Áo Thầy (Master's Robe)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Thu Đồ (Take Pupils)", "Take Pupils", "major",
                             "Take up to 3 NPC pupils; each gives +2% comprehension and performs seasonal tasks."),
                "minors": [
                    eff("Thầy Giỏi (Good Teacher)", "Good Teacher", "minor", "Your pupils learn 25% faster."),
                    eff("Trò Báo Tin (Pupil's Report)", "Pupil's Report", "minor", "Each pupil brings one rumour a season."),
                ],
            },
            {
                "id": "giang_dao", "name": "Giảng Đạo", "gloss": "Teaching",
                "small_name": "Giảng Đạo Ý", "small": [("ngo_tinh", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Giảng Đường (Lecture Hall)", [("ngo_tinh", [], 2.0)]),
                    ("Lời Rõ (Clear Words)", [("than_thuc_pct", [], 2.0)]),
                    ("Phấn Bảng (Chalk and Slate)", [("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff("Giáo Học Tương Trưởng (Teaching Is Learning)", "Teaching Is Learning", "major",
                             "A season spent teaching grants 60% seclusion progress, +1% technique mastery per pupil (cap +5%), and +1 comprehension (cap +5)."),
                "minors": [
                    eff("Giảng Giải (Explain It)", "Explain It", "minor", "Technique mastery +5%."),
                    eff("Câu Hỏi Của Trò (Question from a Pupil)", "Question from a Pupil", "minor",
                        "Once a year, a pupil's question grants you Clarity."),
                ],
            },
            {
                "id": "dao_thong", "name": "Đạo Thống", "gloss": "The Lineage of Arts",
                "small_name": "Đạo Thống Ý", "small": [("attack_pct", ["art"], 1.0), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Chính Thống (Orthodox Line)", [("ngo_tinh", [], 2.0)]),
                    ("Chiêu Truyền (Handed Down Art)", [("attack_pct", ["art"], 2.0)]),
                    ("Bóng Tổ Sư (Founder's Shadow)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff("Đạo Thống (Lineage of Arts)", "Lineage of Arts", "major",
                             "Each technique taught to a pupil grants its arts +8% damage in your hands (cap +24%)."),
                "minors": [
                    eff("Bản Chép Trung Thành (Faithful Copy)", "Faithful Copy", "minor", "Techniques you teach cost 25% less of a manual's price."),
                    eff("Danh Môn (School Name)", "School Name", "minor", "Your lineage is a World Database fact; NPCs of your lineage are friendly."),
                ],
            },
            {
                "id": "chi_diem", "name": "Chỉ Điểm", "gloss": "Guidance",
                "small_name": "Chỉ Điểm Ý", "small": [("dao_tam", [], 1.0), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Ngón Chỉ (Pointing Finger)", [("dao_tam", [], 2.0)]),
                    ("Người Dẫn Lặng (Calm Guide)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Mắt Người Dẫn (Mentor's Eye)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Chỉ Điểm Đột Phá (Guide the Breakthrough)", "Guide the Breakthrough", "major",
                             "Helping an NPC break through raises its chance and grants you 2 skill points on success (once per realm)."),
                "minors": [
                    eff("Lời Đúng Lúc (A Word in Time)", "A Word in Time", "minor", "Helping NPCs removes 3 heart demon."),
                    eff("Trò Biết Ơn (Grateful Student)", "Grateful Student", "minor", "Guided NPCs owe you a debt."),
                ],
            },
            {
                "id": "di_san", "name": "Di Sản", "gloss": "Legacy",
                "small_name": "Di Sản Ý", "small": [("dao_tam", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Danh Lưu (Lasting Name)", [("dao_tam", [], 2.0)]),
                    ("Gia Bảo (Heirloom)", [("attack_pct", [], 2.0)]),
                    ("Đèn Truyền (Lamp Passed)", [("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Truyền Đăng (Pass the Lamp)", "Pass the Lamp", "major",
                             "On death, one pupil inherits a chosen technique and one artifact for your successor."),
                "minors": [
                    eff("Di Chúc (Will)", "Will", "minor", "You may write a will to direct your goods."),
                    eff("Thầy Được Nhớ (Remembered Master)", "Remembered Master", "minor", "Your renown does not decay after 50."),
                ],
            },
        ],
        "capstones": [
            cap("mon_ha", "Thanh Xuất Ư Lam (The Student Surpasses You)", "The Student Surpasses You", "keystone",
                "Pupils cap at 6, and each gives +3% comprehension.",
                "Seclusion progress is -20%."),
            cap("dao_thong", "Khai Tông Lập Phái (Founder of a School)", "Founder of a School", "keystone",
                "Lineage of Arts gives +15% per taught technique and you may found a minor sect.",
                "You cannot belong to another sect."),
        ],
    },
    # 7. Thâu Đạo (72-thau.md)
    {
        "id": "thau",
        "name": "Thâu Đạo",
        "title": "Diệu Thủ",
        "gloss": "Theft — the Wondrous Hand",
        "summary": "Stealing enemy buff stacks and linh lực, copying fired arts into empty slots, quick hands, and guaranteed escapes.",
        "category": "life",
        "accent": "#6A8EE0",
        "req": {},
        "silhouette": "sil_thau",
        "road_name": "Diệu Thủ Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Kiến Diệu Thủ (Glimpse of the Wondrous Hand)",
        "theme_stats": [
            "art_speed_pct", "co_duyen_pct", "crit_chance_pct", "crit_damage_pct",
            "escape_pct", "evade_pct", "khi_van", "linh_luc_pct",
            "linh_luc_regen_pct", "mission_income_pct", "than_thuc_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "trom_bao", "name": "Trộm Bảo", "gloss": "Steal Treasures",
                "small_name": "Thâu Bảo Ý", "small": [("co_duyen_pct", [], 1.0), ("khi_van", [], 1.0)],
                "notables": [
                    ("Ngón Nhẹ (Light Fingers)", [("khi_van", [], 2.0)]),
                    ("Kẻ Trộm May (Lucky Thief)", [("co_duyen_pct", [], 2.0)]),
                    ("Kẻ Tiêu Thụ (Fence)", [("mission_income_pct", [], 2.0)]),
                ],
                "major": eff("Diệu Thủ Thâu Bảo (Pick the Treasure)", "Pick the Treasure", "major",
                             "Fights won against cultivators give one extra item roll from their carried equipment."),
                "minors": [
                    eff("Móc Túi (Pickpocket)", "Pickpocket", "minor", "Once a season, steal spirit stones in a town (risk of a grudge)."),
                    eff("Nhìn Mặt Hàng (Appraise the Mark)", "Appraise the Mark", "minor", "You see a foe's carried items before the fight."),
                ],
            },
            {
                "id": "trom_khi", "name": "Trộm Khí", "gloss": "Steal Qi",
                "small_name": "Thâu Khí Ý", "small": [("linh_luc_regen_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Đạo Khí (Qi Thief)", [("linh_luc_regen_pct", [], 2.0)]),
                    ("Hơi Mượn (Borrowed Breath)", [("art_speed_pct", [], 2.0)]),
                    ("Mạch Trộm (Thief's Vein)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Thâu Khí (Steal Qi)", "Steal Qi", "major",
                             "Once per pulse, your hit steals 2 enemy buff stacks (or applies 1 Qi Disruption if none)."),
                "minors": [
                    eff("Hút Nhanh (Quick Siphon)", "Quick Siphon", "minor", "Your first steal each fight takes 5 buff stacks instead of 2."),
                    eff("Sũng Nước (Waterlogged Mark)", "Waterlogged Mark", "minor", "Deal L5 +15 against a foe at 0 linh lực."),
                ],
            },
            {
                "id": "trom_thuat", "name": "Trộm Thuật", "gloss": "Steal Arts",
                "small_name": "Thâu Thuật Ý", "small": [("than_thuc_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Mắt Dòm (Watchful Eye)", [("than_thuc_pct", [], 2.0)]),
                    ("Bắt Chước (Copycat)", [("art_speed_pct", [], 2.0)]),
                    ("Nhại (Mimic)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Thâu Thuật (Steal the Art)", "Steal the Art", "major",
                             "Your empty art slots hold copies of the foe's last fired non-ward arts at 70% damage."),
                "minors": [
                    eff("Học Nhanh (Quick Study)", "Quick Study", "minor", "A stolen art's first firing comes at half its cooldown."),
                    eff("Giữ Cái Hay (Keep the Best)", "Keep the Best", "minor", "Once per fight, lock a stolen art so it is not replaced."),
                ],
            },
            {
                "id": "khoai_thu", "name": "Khoái Thủ", "gloss": "Quick Hands",
                "small_name": "Khoái Thủ Ý", "small": [("art_speed_pct", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Lanh Lẹ (Nimble)", [("art_speed_pct", [], 2.0)]),
                    ("Ảo Thuật Tay (Sleight)", [("crit_chance_pct", [], 2.0)]),
                    ("Dao Sắc (Sharp Knife)", [("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Nhanh Hơn Mắt (Faster than the Eye)", "Faster than the Eye", "major",
                             "Evade the foe's first hit each fight for certain, and your first steal grants +10% art speed for 5 s."),
                "minors": [
                    eff("Giật (Snatch)", "Snatch", "minor", "Your quick arts cost 15% less."),
                    eff("Rút Nhanh (Quick Exit)", "Quick Exit", "minor", "After stealing 20 buff stacks in a fight, gain +25% escape chance."),
                ],
            },
            {
                "id": "bien_mat", "name": "Biến Mất", "gloss": "Vanish",
                "small_name": "Ẩn Tung Ý", "small": [("escape_pct", [], 1.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Lẩn Đi (Slip Away)", [("escape_pct", [], 2.0)]),
                    ("Bom Khói (Smoke Bomb)", [("evade_pct", [], 2.0)]),
                    ("Chạy Bóng (Shadow Run)", [("travel_speed_pct", [], 2.0)]),
                ],
                "major": eff("Biến Mất (Vanish)", "Vanish", "major",
                             "Your escape art succeeds for certain if you stole 30+ buff stacks or fired a stolen art this fight."),
                "minors": [
                    eff("Không Dấu Vết (No Trace)", "No Trace", "minor", "Fights you flee leave no World Database grudge."),
                    eff("Chuyện Bịa (Cover Story)", "Cover Story", "minor", "Town guards suspect you 50% less."),
                ],
            },
        ],
        "capstones": [
            cap("trom_khi", "Vật Tha Tức Ngã (Whatever They Have Is Yours)", "Whatever They Have Is Yours", "keystone",
                "Steal Qi steals 5 buff stacks per hit.",
                "You cannot gain buff stacks except by stealing."),
            cap("trom_thuat", "Thiên Thuật Đạo (The Thousand-Art Thief)", "The Thousand-Art Thief", "keystone",
                "Stolen arts deal 100% damage and waive cost up to 20% max linh lực per copy.",
                "You may slot at most 1 art of your own."),
            cap("trom_bao", "Diệu Thủ Không Không (Wondrous Hand)", "Wondrous Hand", "keystone",
                "Pick the Treasure grants 2 extra item rolls.",
                "Every world theft has a counted chance to be discovered."),
        ],
    },
    # 8. Thiền Đạo (41-thien-zen.md)
    {
        "id": "thien",
        "name": "Thiền Đạo",
        "title": "Minh Tâm",
        "gloss": "Zen — the Bright Heart",
        "summary": "Pre-fight Vows that turn self-restriction into power, Chaos-stopping Diamond Body, Emptiness against curses, and seclusion insight.",
        "category": "rules",
        "accent": "#D4C49A",
        "req": {},
        "silhouette": "sil_thien",
        "road_name": "Minh Tâm Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Kiến Minh Tâm (Glimpse of Zen)",
        "theme_stats": [
            "attack_pct", "body_shield_pct", "cultivation_speed_pct", "dao_tam",
            "defense_pct", "khi_huyet_pct", "linh_luc_regen_pct", "ngo_tinh",
            "resist_pct", "soul_res_pct", "status_resist_pct", "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tinh_toa", "name": "Tĩnh Tọa", "gloss": "Stillness",
                "small_name": "Tĩnh Tọa Khí", "small": [("tam_ma_resist_pct", [], 1.0), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Kiết Già (Lotus Seat)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Ngồi Lâu (Long Sitting)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Đếm Hơi (Breath Count)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff("Tĩnh Tọa (Sit Still)", "Sit Still", "major",
                             "Each full season of seclusion grants a Stillness charge (cap 3); spend before a fight for +15% linh lực regen."),
                "minors": [
                    eff("Hơi Lặng (Calm Breath)", "Calm Breath", "minor", "Seclusion interrupted by events loses no progress."),
                    eff("Thiền Chiến (Sitting Fight)", "Sitting Fight", "minor", "In fights, while not hit for 3 s, your regen is +30%."),
                ],
            },
            {
                "id": "khong", "name": "Không", "gloss": "Emptiness",
                "small_name": "Không Khí", "small": [("status_resist_pct", [], 1.0), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Tâm Không (Empty Mind)", [("status_resist_pct", [], 2.0)]),
                    ("Không Chỗ Đánh (Nothing to Hit)", [("resist_pct", [], 2.0)]),
                    ("Bình An Vô Tướng (Formless Peace)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Sắc Tức Thị Không (Form Is Emptiness)", "Form Is Emptiness", "major",
                             "The first curse each foe art would place on you fails, and debuff stacks placed on you are 20% fewer."),
                "minors": [
                    eff("Để Qua (Let It Pass)", "Let It Pass", "minor", "Debuff batches on you are 1 pulse shorter."),
                    eff("Tay Không Lặng (Empty Hand Calm)", "Empty Hand Calm", "minor", "With no damaging art slotted, +20% resist all."),
                ],
            },
            {
                "id": "the_nguyen", "name": "Thệ Nguyện", "gloss": "Vows",
                "small_name": "Giới Khí", "small": [("attack_pct", [], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Giữ Nguyện (Vow Kept)", [("attack_pct", [], 2.0)]),
                    ("Giới (Discipline)", [("defense_pct", [], 2.0)]),
                    ("Hạnh Thanh (Pure Conduct)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Thệ Nguyện (Vows)", "Vows", "major",
                             "Take up to 3 pre-fight Vows forbidding parts of your loadout; each kept Vow grants L5 +10 and +4% resist all."),
                "minors": [
                    eff("Nguyện Dễ (Easy Vow)", "Easy Vow", "minor", "Your first Vow gives +50% of its bonus."),
                    eff("Nguyện Câm (Vow of Silence)", "Vow of Silence", "minor", "Extra Vow (No Curses): while kept, Silence on you lasts 1 pulse less."),
                ],
            },
            {
                "id": "kim_cuong", "name": "Kim Cương", "gloss": "The Diamond Body",
                "small_name": "Kim Cương Khí", "small": [("body_shield_pct", [], 1.0), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Da Kim Cương (Diamond Skin)", [("body_shield_pct", [], 2.0)]),
                    ("Kim Cang (Vajra)", [("resist_pct", [], 2.0)]),
                    ("Cốt Vàng (Golden Bones)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Kim Cương Bất Hoại (Diamond Body)", "Diamond Body", "major",
                             "Your body shield is not worn down by Burn and stops Chaos damage at 30%."),
                "minors": [
                    eff("Tòa Bất Động (Immovable Seat)", "Immovable Seat", "minor", "Timer pushback on you does nothing."),
                    eff("Tâm Kim Cương (Diamond Mind)", "Diamond Mind", "minor", "While your body shield is up, curses on you last 1 pulse less."),
                ],
            },
            {
                "id": "don_ngo", "name": "Đốn Ngộ", "gloss": "Sudden Insight",
                "small_name": "Ngộ Khí", "small": [("ngo_tinh", [], 1.0), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Chớp Chân Lý (Flash of Truth)", [("ngo_tinh", [], 2.0)]),
                    ("Mắt Mở (Open Eye)", [("than_thuc_pct", [], 2.0)]),
                    ("Giác (Awakening)", [("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Đốn Ngộ (Sudden Insight)", "Sudden Insight", "major",
                             "Every 8th season of seclusion brings an Insight: a free technique layer."),
                "minors": [
                    eff("Tâm Sẵn (Ready Mind)", "Ready Mind", "minor", "Your Sudden Insight counter starts at 4."),
                    eff("Ngộ Trong Chiến (Insight in Battle)", "Insight in Battle", "minor", "Winning a fight while holding 3 Vows adds 1 to your Insight counter."),
                ],
            },
        ],
        "capstones": [
            cap("the_nguyen", "Tâm Bất Động (The Mind Does Not Move)", "The Mind Does Not Move", "keystone",
                "Vows grant L5 +14 each and you may take up to 4.",
                "Each fight you break a Vow costs 20 heart demon."),
            cap("kim_cuong", "Kim Cương Bất Hoại Thân (Diamond Never Breaks)", "Diamond Never Breaks", "keystone",
                "Diamond Body stops Chaos at 50% (the cap).",
                "Your art speed is -25%."),
            cap("khong", "Minh Tâm Kiến Tính (Bright Heart)", "Bright Heart", "keystone",
                "While above 80% health, each curse placed on you has its duration halved (floor 1 pulse).",
                "Your max health is 15% lower."),
        ],
    },
    # 9. Thương Đạo (54-thuong.md)
    {
        "id": "thuong",
        "name": "Thương Đạo",
        "title": "Phá Quân",
        "gloss": "The Spear — the Army-Breaker",
        "summary": "Ward-bypassing thrusts, first-strike opening haste, ward-crushing charges, counter-thrust Spear Walls, and Dragon Combo strings.",
        "category": "arms",
        "accent": "#D96B43",
        "req": {},
        "silhouette": "sil_thuong",
        "road_name": "Phá Quân Lộ",
        "road_spec": [("resist_pen_pct", ["physical"], 2.0)],
        "start_name": "Kiến Phá Quân (Glimpse of the Spear)",
        "theme_stats": [
            "accuracy_pct", "art_speed_pct", "attack_pct", "block_rating",
            "crit_chance_pct", "crit_damage_pct", "evade_pct", "khi_huyet_pct",
            "pierce_pct", "resist_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "xuyen_thau", "name": "Xuyên Thấu", "gloss": "Piercing",
                "small_name": "Xuyên Phong", "small": [("resist_pen_pct", ["physical"], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Mũi Kim (Needle Tip)", [("resist_pen_pct", ["physical"], 2.0)]),
                    ("Khắc Giáp (Armour Bane)", [("attack_pct", ["physical"], 2.0)]),
                    ("Mũi Nhọn (Thin Point)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Xuyên Hộ (Through the Ward)", "Through the Ward", "major",
                             "25% of each spear hit skips ward shields (bypass_share 25%)."),
                "minors": [
                    eff("Tìm Kẽ (Find the Seam)", "Find the Seam", "minor", "Your spear crits apply Sundered."),
                    eff("Khoan (Bore In)", "Bore In", "minor", "Consecutive spear hits ignore 3 more resistance points each (cap 15)."),
                ],
            },
            {
                "id": "truong_thuong", "name": "Trường Thương", "gloss": "Reach",
                "small_name": "Trường Cán", "small": [("art_speed_pct", ["physical"], 1.0), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Cán Dài (Long Shaft)", [("art_speed_pct", ["physical"], 2.0)]),
                    ("Chạm Trước (First Touch)", [("accuracy_pct", [], 2.0)]),
                    ("Giữ Xa (Keep Away)", [("evade_pct", [], 1.0), ("art_speed_pct", ["physical"], 1.0)]),
                ],
                "major": eff("Tiên Phát (First Strike)", "First Strike", "major",
                             "Your spear arts' first firing comes after 40% of their cooldown (opening haste +150%)."),
                "minors": [
                    eff("Ngăn Xa (Keep Them Out)", "Keep Them Out", "minor", "Until the foe's first art fires, your hits deal L5 +20."),
                    eff("Đo Tầm (Measured Distance)", "Measured Distance", "minor", "Your spear arts cannot be evaded in the first 5 s."),
                ],
            },
            {
                "id": "xung_phong", "name": "Xung Phong", "gloss": "Charge",
                "small_name": "Xung Khí", "small": [("attack_pct", ["physical"], 1.2), ("khi_huyet_pct", [], 0.8)],
                "notables": [
                    ("Xông Lên (Charge)", [("attack_pct", ["physical"], 2.0)]),
                    ("Phá Tuyến (Break the Line)", [("resist_pen_pct", ["physical"], 1.0), ("attack_pct", ["physical"], 1.0)]),
                    ("Hét Trận (Battle Cry)", [("crit_chance_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Phá Quân (Break the Army)", "Break the Army", "major",
                             "Your first spear hit deals L5 +1 per 2% of the foe's ward shields as max-health share (cap +50)."),
                "minors": [
                    eff("Lấy Đà (Run-Up)", "Run-Up", "minor", "Each spear hit in the first 10 s gives the next L5 +5 (cap +25)."),
                    eff("Giẫm Đạp (Trample)", "Trample", "minor", "Your spear hits in the first 10 s apply 3 Earth debuff stacks for 6 pulses."),
                ],
            },
            {
                "id": "thuong_tran", "name": "Thương Trận", "gloss": "Spear Wall",
                "small_name": "Thương Bích", "small": [("block_rating", [], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Rừng Giáo (Hedge of Points)", [("block_rating", [], 2.0)]),
                    ("Thủ Thế (Brace)", [("resist_pct", ["physical"], 2.0)]),
                    ("Mũi Chờ (Ready Point)", [("crit_damage_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Thương Trận (Spear Wall)", "Spear Wall", "major",
                             "When a quick-tagged hit lands on you, counter-thrust with a spear trigger hit (c_trig 0.45, once per 0.5 s)."),
                "minors": [
                    eff("Chống Xung (Set Against the Charge)", "Set Against the Charge", "minor",
                        "The foe's first hit each fight meets your block rating +30."),
                    eff("Ghim (Pin)", "Pin", "minor", "Your counter-thrusts apply Silence on quick arts for 1 pulse (once per 6 s)."),
                ],
            },
            {
                "id": "long_thuong", "name": "Long Thương", "gloss": "Dragon Spear",
                "small_name": "Long Thương Khí", "small": [("crit_chance_pct", ["physical"], 1.0), ("attack_pct", ["physical"], 1.0)],
                "notables": [
                    ("Cuộn (Coiling)", [("crit_chance_pct", ["physical"], 2.0)]),
                    ("Đuôi Rồng (Dragon Tail)", [("attack_pct", ["physical"], 2.0)]),
                    ("Thất Chuyển (Seven Turns)", [("art_speed_pct", ["physical"], 1.0), ("attack_pct", ["physical"], 1.0)]),
                ],
                "major": eff("Long Liên (Dragon Combo)", "Dragon Combo", "major",
                             "Firing arts within 3 s of your previous art builds Dragon stacks (cap 6); your last-slot art spends them for L5 +8 each."),
                "minors": [
                    eff("Long Hồi (Dragon Turns)", "Dragon Turns", "minor", "Dragon stacks decay by 1 per pulse instead of resetting after 3 s."),
                    eff("Long Tức (Dragon Breath)", "Dragon Breath", "minor", "At 6 Dragon stacks, your next art costs nothing."),
                ],
            },
        ],
        "capstones": [
            cap("xuyen_thau", "Thương Xuyên (The Point Goes Through)", "The Point Goes Through", "keystone",
                "Through the Ward skips 50% of ward shields.",
                "Your spear hits cannot crit."),
            cap("xung_phong", "Phá Quân Thương (Army-Breaker)", "Army-Breaker", "keystone",
                "Break the Army applies to every spear hit while the foe's ward shields exceed 20% of its max health.",
                "Your spear hits on a foe with no ward shield deal 30% less (L2 -30)."),
            cap("long_thuong", "Cửu Long (Nine Dragons)", "Nine Dragons", "keystone",
                "Dragon Combo's cap rises to 12.",
                "You must slot at least 4 arts or Dragon stacks are never gained."),
            cap("thuong_tran", "Tuyến Bất Phá (Unbroken Line)", "Unbroken Line", "keystone",
                "Spear Wall triggers on every hit that lands on you, not only quick ones.",
                "Your arts' cooldowns are 25% longer."),
        ],
    },
    # 10. Tinh Đạo (09-tinh.md)
    {
        "id": "tinh",
        "name": "Tinh Đạo",
        "title": "Tinh Hà",
        "gloss": "Stars — River of Stars",
        "summary": "Carried sky formations that hold in ambushes, seven-hit Falling Star meteors, anti-evade starlight precision, and Dipper navigation.",
        "category": "heaven",
        "accent": "#8FA8FF",
        "req": {},
        "silhouette": "sil_tinh",
        "road_name": "Tinh Hà Lộ",
        "road_spec": [("attack_pct", ["light"], 2.0)],
        "start_name": "Kiến Tinh Hà (Glimpse of the Stars)",
        "theme_stats": [
            "accuracy_pct", "art_speed_pct", "attack_pct", "co_duyen_pct",
            "crit_chance_pct", "crit_damage_pct", "defense_pct", "escape_pct",
            "formation_power_pct", "status_resist_pct", "than_thuc_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "tinh_tran", "name": "Tinh Trận", "gloss": "Star Arrays",
                "small_name": "Tinh Trận Khí", "small": [("formation_power_pct", [], 1.0), ("attack_pct", ["formation"], 1.0)],
                "notables": [
                    ("Thất Tinh Trận (Seven Star Array)", [("formation_power_pct", [], 2.0)]),
                    ("Tinh Đồ (Star Map)", [("than_thuc_pct", [], 2.0)]),
                    ("Neo Bắc Cực (Pole Star Anchor)", [("defense_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Trận (Array in the Sky)", "Array in the Sky", "major",
                             "One laid formation follows you as a carried sky ground: 100% foreseen, 70% ambush, 50% blind."),
                "minors": [
                    eff("Đất Sao (Starlit Ground)", "Starlit Ground", "minor", "Your formations grant L4 +5 at night."),
                    eff("Sao Dời (Shifting Stars)", "Shifting Stars", "minor", "Your formations cost 20% less upkeep."),
                ],
            },
            {
                "id": "tinh_quang", "name": "Tinh Quang", "gloss": "Starlight",
                "small_name": "Tinh Tia", "small": [("attack_pct", ["light"], 1.2), ("accuracy_pct", [], 0.8)],
                "notables": [
                    ("Lửa Sao (Starfire)", [("attack_pct", ["light"], 2.0)]),
                    ("Đêm Trong (Clear Night)", [("accuracy_pct", [], 2.0)]),
                    ("Ánh Sao Lạnh (Cold Starlight)", [("attack_pct", ["cold"], 1.0), ("attack_pct", ["light"], 1.0)]),
                ],
                "major": eff("Tinh Quang Chiếu (Starlight Sees All)", "Starlight Sees All", "major",
                             "Each 1 pp of the foe's evade grants you +1 pp accuracy and +0.5 pp crit chance against it."),
                "minors": [
                    eff("Sao Lóe (Star Glint)", "Star Glint", "minor", "Your Light crits apply Exposed for 1 pulse."),
                    eff("Ánh Xa (Distant Light)", "Distant Light", "minor", "Your Light hits ignore 10 resistance points against a foe that evaded you."),
                ],
            },
            {
                "id": "thien_ly", "name": "Thiên Lý", "gloss": "Distance",
                "small_name": "Thiên Lý Khí", "small": [("travel_speed_pct", [], 1.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Ngàn Dặm (Thousand Li)", [("travel_speed_pct", [], 2.0)]),
                    ("Tầm Xa (Long Reach)", [("art_speed_pct", [], 2.0)]),
                    ("Đường Sao (Star Road)", [("travel_speed_pct", [], 1.0), ("escape_pct", [], 1.0)]),
                ],
                "major": eff("Thiên Lý Nhất Bộ (A Thousand Li in a Step)", "A Thousand Li in a Step", "major",
                             "Travel between known places takes half time; in fights, your first art fires at 50% cooldown."),
                "minors": [
                    eff("Đi Đêm (Night Travel)", "Night Travel", "minor", "Travel at night is 25% faster."),
                    eff("Cổng Sao (Star Gate)", "Star Gate", "minor", "Once a year, travel to any visited place in a single day."),
                ],
            },
            {
                "id": "bac_dau", "name": "Bắc Đẩu", "gloss": "The Dipper",
                "small_name": "Bắc Đẩu Khí", "small": [("co_duyen_pct", [], 1.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Bảy Sao (Seven Stars)", [("co_duyen_pct", [], 2.0)]),
                    ("Sao Chỉ (Pointer Stars)", [("crit_chance_pct", [], 2.0)]),
                    ("Sao Bắc Cực (North Star)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Bắc Đẩu Chỉ Lộ (The Dipper Guides)", "The Dipper Guides", "major",
                             "Once per season, preview which event choice leads to a fortunate encounter."),
                "minors": [
                    eff("Sao May (Lucky Star)", "Lucky Star", "minor", "Your fortune shifts crit rolls by 50% more."),
                    eff("Lỡ Sao (Star-Crossed)", "Star-Crossed", "minor", "A foe with lower fortune has -5 pp crit chance against you."),
                ],
            },
            {
                "id": "luu_tinh", "name": "Lưu Tinh", "gloss": "Falling Stars",
                "small_name": "Lưu Tinh Khí", "small": [("attack_pct", ["light"], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Sao Băng (Meteor)", [("attack_pct", ["light"], 2.0)]),
                    ("Sao Đổi Ngôi (Shooting Star)", [("crit_damage_pct", [], 2.0)]),
                    ("Hố Va (Crater)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": eff("Lưu Tinh Trụy (Falling Stars)", "Falling Stars", "major",
                             "Each art hit adds 1 Star (cap 7); at 7, drop a Light/Force meteor trigger hit (c_trig 1.2) and reset."),
                "minors": [
                    eff("Ước Sao (Wish on a Star)", "Wish on a Star", "minor", "Each meteor restores 4% of max linh lực."),
                    eff("Hố Sao (Starfall Crater)", "Starfall Crater", "minor", "A meteor applies Sundered."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_tran", "Thiên Vi Trận (The Sky Is Your Array)", "The Sky Is Your Array", "keystone",
                "Array in the Sky carries 2 formations into every fight.",
                "You cannot lay a formation on ground in a foreseen fight."),
            cap("luu_tinh", "Tinh Hà (River of Stars)", "River of Stars", "keystone",
                "Falling Stars drops a meteor every 5 Stars instead of 7.",
                "Your non-meteor hits deal 25% less (L2 -25)."),
            cap("bac_dau", "Thất Tinh Liên Châu (Seven Stars Aligned)", "Seven Stars Aligned", "keystone",
                "Gain +1 pp crit chance per Star held (cap +7), and crits add 2 Stars.",
                "Your max health is 20% lower."),
            cap("tinh_quang", "Tinh Nhãn (Starlit Eye)", "Starlit Eye", "keystone",
                "Starlight Sees All grants +1 pp crit chance per 1 pp of the foe's evade.",
                "No spare accuracy above foe evade, and your crit damage is -20%."),
        ],
    },
    # 11. Trấn Đạo (61-tran.md)
    {
        "id": "tran_seal",
        "name": "Trấn Đạo",
        "title": "Trấn Thiên",
        "gloss": "Sealing — Suppressing Heaven",
        "summary": "Lockout-free Silence chains, qi-spending suppression, beast binding, inescapable prisons, and coiled Self-Seal release.",
        "category": "defense",
        "accent": "#6E82B8",
        "req": {},
        "silhouette": "sil_tran_seal",
        "road_name": "Trấn Thiên Lộ",
        "road_spec": [("status_duration_pct", ["curse"], 2.0)],
        "start_name": "Kiến Trấn Thiên (Glimpse of Sealing)",
        "theme_stats": [
            "attack_pct", "defense_pct", "formation_power_pct", "khi_huyet_pct",
            "resist_pen_pct", "status_duration_pct", "status_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "phong_thuat", "name": "Phong Thuật", "gloss": "Seal Arts",
                "small_name": "Phong Ấn Khí", "small": [("status_duration_pct", ["curse"], 1.0), ("attack_pct", ["seal"], 1.0)],
                "notables": [
                    ("Khóa Sắt (Iron Lock)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Bịt Miệng (Gag)", [("attack_pct", ["seal"], 2.0)]),
                    ("Khóa Nặng (Heavy Lock)", [("status_resist_pct", [], 2.0)]),
                ],
                "major": eff("Vĩnh Cấm (Keep Them Silent)", "Keep Them Silent", "major",
                             "Silence you apply has no reapply lockout when a different art reapplies it."),
                "minors": [
                    eff("Định Cấm (Name the Silence)", "Name the Silence", "minor", "Silence you apply targets the foe's most-slotted tag."),
                    eff("Bóp Nghẹt (Muffled)", "Muffled", "minor", "While the foe is Silenced by you, your hits deal L5 +10."),
                ],
            },
            {
                "id": "khoa_khi", "name": "Khóa Khí", "gloss": "Seal Qi",
                "small_name": "Khóa Khí Ý", "small": [("attack_pct", ["force"], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Tắc Dòng (Choke the Flow)", [("attack_pct", ["force"], 2.0)]),
                    ("Cổng Đóng (Closed Gate)", [("status_duration_pct", [], 2.0)]),
                    ("Biển Lặng (Stilled Sea)", [("resist_pen_pct", ["force"], 2.0)]),
                ],
                "major": eff("Phong Khí (Sealed Qi)", "Sealed Qi", "major",
                             "Your Force hits apply Sealed Qi (3 pulses): costly foe arts above 8% max linh lực fire at half cost and half power."),
                "minors": [
                    eff("Điểm Huyệt (Close the Points)", "Close the Points", "minor", "Your Force crits apply 3 Stagnation stacks."),
                    eff("Ứ (Backed Up)", "Backed Up", "minor", "While Sealed Qi holds, the foe's linh lực regeneration is dampened by 50."),
                ],
            },
            {
                "id": "tran_thu", "name": "Trấn Thú", "gloss": "Seal Beasts",
                "small_name": "Trấn Thú Khí", "small": [("attack_pct", ["creature"], 1.0), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Xích Thú (Beast Chain)", [("attack_pct", ["creature"], 2.0)]),
                    ("Vòng Sắt (Iron Collar)", [("defense_pct", [], 2.0)]),
                    ("Lồng (Cage)", [("formation_power_pct", [], 2.0)]),
                ],
                "major": eff("Thu Phục (Bind the Beast)", "Bind the Beast", "major",
                             "A creature defeated while bearing your curse can be bound as a companion without a taming roll (once per season)."),
                "minors": [
                    eff("Thú Sợ Ấn (Beast Fears the Seal)", "Beast Fears the Seal", "minor", "Creatures deal 10% less damage to you."),
                    eff("Rọ Mõm (Muzzled Companion)", "Muzzled Companion", "minor",
                        "Take 30% less damage from a foe's companion while its owner bears your curse."),
                ],
            },
            {
                "id": "lao_nguc", "name": "Lao Ngục", "gloss": "Prison",
                "small_name": "Ngục Khí", "small": [("formation_power_pct", [], 1.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Trận Ngục (Prison Array)", [("formation_power_pct", [], 2.0)]),
                    ("Cửa Khóa (Locked Door)", [("status_duration_pct", ["curse"], 2.0)]),
                    ("Song Khí (Bars of Qi)", [("attack_pct", ["force"], 2.0)]),
                ],
                "major": eff("Bất Thoát (No Escape)", "No Escape", "major",
                             "Foes cannot escape from you (their escape roll is skipped)."),
                "minors": [
                    eff("Tường Ép (Walls Close In)", "Walls Close In", "minor", "Every 10 s apply Cornered (-2 pp evade per stack, cap 5)."),
                    eff("Biệt Giam (Solitary)", "Solitary", "minor", "A foe with no companion takes L5 +10 from your Force hits."),
                ],
            },
            {
                "id": "tu_phong", "name": "Tự Phong", "gloss": "Self-Seal",
                "small_name": "Tự Phong Khí", "small": [("defense_pct", [], 1.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Lực Khóa (Locked Strength)", [("attack_pct", [], 2.0)]),
                    ("Thân Phong (Sealed Body)", [("defense_pct", [], 2.0)]),
                    ("Ấn Nhẫn (Patience Seal)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Phá Phong (Break the Seal)", "Break the Seal", "major",
                             "At fight start your arts are sealed for 6 s, banking L5 +8 per second (cap +48) shared across your first 3 art hits."),
                "minors": [
                    eff("Phòng Phong (Sealed Defence)", "Sealed Defence", "minor", "While your arts are sealed, damage you take is dampened by 33."),
                    eff("Thả Dần (Controlled Release)", "Controlled Release", "minor",
                        "Break the Seal spreads across 5 art hits instead of 3 and stores +20% more."),
                ],
            },
        ],
        "capstones": [
            cap("phong_thuat", "Vô Lệnh Bất Động (Nothing Moves without Leave)", "Nothing Moves without Leave", "keystone",
                "Your curses' reapply lockouts are 0.",
                "You can hold at most 2 curses on a target."),
            cap("khoa_khi", "Trấn Thiên (Suppressing Heaven)", "Suppressing Heaven", "keystone",
                "Sealed Qi's threshold tightens to 5% and also caps enemy ward payments.",
                "Your own arts cost 25% more linh lực."),
            cap("lao_nguc", "Thiên Lao (Heaven Prison)", "Heaven Prison", "keystone",
                "Foes cannot escape, use talismans, or take pills in fights against you.",
                "You cannot escape, use talismans, or take pills either."),
            cap("tu_phong", "Thiên Niên Phong (Thousand-Year Seal)", "Thousand-Year Seal", "keystone",
                "Break the Seal may be held up to 15 s (cap +100).",
                "You take 25% more damage while sealed."),
        ],
    },
    # 12. Tứ Thời Đạo (05-tu-thoi.md)
    {
        "id": "tu_thoi",
        "name": "Tứ Thời Đạo",
        "title": "Xuân Hạ Thu Đông",
        "gloss": "Four Seasons — Spring, Summer, Autumn, Winter",
        "summary": "Calendar-driven seasonal power across Spring growth, Summer fury, Autumn harvest executes, Winter stillness, and years lived.",
        "category": "heaven",
        "accent": "#82C99A",
        "req": {},
        "silhouette": "sil_tu_thoi",
        "road_name": "Tứ Thời Lộ",
        "road_spec": [("herb_growth_pct", [], 2.0)],
        "start_name": "Kiến Tứ Thời (Glimpse of the Four Seasons)",
        "theme_stats": [
            "art_speed_pct", "attack_pct", "crit_damage_pct", "cultivation_speed_pct",
            "defense_pct", "healing_pct", "health_regen_pct", "herb_growth_pct",
            "khi_huyet_pct", "linh_luc_regen_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "xuan", "name": "Xuân", "gloss": "Spring",
                "small_name": "Xuân Khí", "small": [("healing_pct", [], 1.0), ("herb_growth_pct", [], 1.0)],
                "notables": [
                    ("Chồi Non (New Shoots)", [("healing_pct", [], 2.0)]),
                    ("Mưa Xuân (Spring Rain)", [("health_regen_pct", [], 2.0)]),
                    ("Gieo Trồng (Planting)", [("herb_growth_pct", [], 2.0)]),
                ],
                "major": eff("Xuân Sinh (Spring Awakening)", "Spring Awakening", "major",
                             "In Spring, double fight health regen and +25% herb growth; out of Spring, +10% healing."),
                "minors": [
                    eff("Xanh Đầu Mùa (First Green)", "First Green", "minor", "In Spring, start each fight with 10 Wood buff stacks for 10 pulses."),
                    eff("Tan Băng (Spring Thaw)", "Spring Thaw", "minor", "In Spring, Ice stacks on you expire twice as fast."),
                ],
            },
            {
                "id": "ha", "name": "Hạ", "gloss": "Summer",
                "small_name": "Hạ Khí", "small": [("attack_pct", ["fire"], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Ngày Rực (Blazing Day)", [("attack_pct", ["fire"], 2.0)]),
                    ("Mùa Giông (Thunderstorm Season)", [("crit_damage_pct", [], 2.0)]),
                    ("Nắng Dài (Long Light)", [("attack_pct", ["fire"], 1.0), ("art_speed_pct", [], 1.0)]),
                ],
                "major": eff("Hạ Nộ (Summer Fury)", "Summer Fury", "major",
                             "In Summer, your hits deal L5 +30; out of Summer, your first art each fight deals L5 +20."),
                "minors": [
                    eff("Nắng Nóng (Heat Wave)", "Heat Wave", "minor", "In Summer, your Burn batches last 1 pulse longer."),
                    eff("Đêm Ngắn (Short Nights)", "Short Nights", "minor", "In Summer, your art speed is +10%."),
                ],
            },
            {
                "id": "thu", "name": "Thu", "gloss": "Autumn",
                "small_name": "Thu Khí", "small": [("attack_pct", ["physical"], 1.0), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Sương Sát (Killing Frost)", [("attack_pct", ["physical"], 2.0)]),
                    ("Lá Rụng (Falling Leaves)", [("crit_damage_pct", [], 2.0)]),
                    ("Gió Kim (Metal Wind)", [("attack_pct", ["physical"], 1.0), ("resist_pen_pct", ["physical"], 1.0)]),
                ],
                "major": eff("Thu Sát (Autumn's Killing Qi)", "Autumn's Killing Qi", "major",
                             "In Autumn, hits below 35% target health deal L5 +40 and grant +1 material roll; out of Autumn, L5 +15."),
                "minors": [
                    eff("Gặt (Reaping)", "Reaping", "minor", "Herbs harvested in Autumn gain +1 quality step chance."),
                    eff("Cành Trơ (Bare Branches)", "Bare Branches", "minor", "In Autumn, your hits strip 1 enemy buff stack (once per pulse)."),
                ],
            },
            {
                "id": "dong", "name": "Đông", "gloss": "Winter",
                "small_name": "Đông Khí", "small": [("defense_pct", [], 1.0), ("attack_pct", ["cold"], 1.0)],
                "notables": [
                    ("Tuyết Dày (Deep Snow)", [("defense_pct", [], 2.0)]),
                    ("Đông Dài (Long Winter)", [("attack_pct", ["cold"], 2.0)]),
                    ("Ngủ Đông (Hibernation)", [("cultivation_speed_pct", [], 1.0), ("linh_luc_regen_pct", [], 1.0)]),
                ],
                "major": eff("Đông Tàng (Winter Stillness)", "Winter Stillness", "major",
                             "In Winter, seclusion progress +10% and fight damage taken dampened 15%; out of Winter, dampened 5%."),
                "minors": [
                    eff("Đất Đóng Băng (Frozen Ground)", "Frozen Ground", "minor", "In Winter, your Cold hits apply 1 extra Ice stack for 6 pulses."),
                    eff("Tích Trữ (Store for Winter)", "Store for Winter", "minor", "Pills brewed in Autumn are 10% stronger in Winter."),
                ],
            },
            {
                "id": "luan_nien", "name": "Luân Niên", "gloss": "The Turning Year",
                "small_name": "Luân Niên Khí", "small": [("attack_pct", [], 1.0), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Năm Xoay (Turning Year)", [("attack_pct", [], 2.0)]),
                    ("Vòng Năm (Annual Ring)", [("khi_huyet_pct", [], 2.0)]),
                    ("Tứ Phương (Four Corners)", [("defense_pct", [], 1.0), ("attack_pct", [], 1.0)]),
                ],
                "major": eff("Tứ Thời Tích Lũy (Every Season Counts)", "Every Season Counts", "major",
                             "For each season lived holding this Way, gain +0.1% attack and max health (cap +8%)."),
                "minors": [
                    eff("Chuyển Mùa (Season's Turn)", "Season's Turn", "minor",
                        "In the first month of each season, start fights with 10 buff stacks of that season's element."),
                    eff("Thạo Thời Tiết (Weather-Wise)", "Weather-Wise", "minor", "Weather events grant you an extra choice."),
                ],
            },
        ],
        "capstones": [
            cap("xuan", "Tứ Thời Như Ý (Always the Right Season)", "Always the Right Season", "keystone",
                "Choose one season: its facet's in-season Effects apply all year (half strength out of season).",
                "The other three seasonal facets' Effects never apply."),
            cap("ha", "Trường Hạ (Endless Summer)", "Endless Summer", "keystone",
                "Summer Fury's in-season bonus applies in Spring and Autumn too.",
                "Out of those seasons Summer Fury gives nothing, and your regeneration is -25% all year."),
            cap("dong", "Trường Đông (The Long Winter)", "The Long Winter", "keystone",
                "Winter Stillness applies in Autumn and Winter with 25% dampening.",
                "Your regeneration is -25% in every season."),
            cap("luan_nien", "Niên Luân (Wheel of the Year)", "Wheel of the Year", "keystone",
                "Every Season Counts has no cap and counts double in seclusion.",
                "Each failed breakthrough loses 4 seasons of its count."),
        ],
    },
]


RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    # Healing prohibitions vs healing-dependent capstones
    (("sat", "A Thousand Deaths Behind You"), ("phong_nguyet", "Flowers on the Crit")),
    (("sat", "A Thousand Deaths Behind You"), ("sinh_tu", "The Living Wound")),
    (("sinh_tu", "Crossing the Line Both Ways"), ("phong_nguyet", "Flowers on the Crit")),
    (("sinh_tu", "Crossing the Line Both Ways"), ("sinh_tu", "The Living Wound")),
    # Exposed-only curse restriction vs non-Exposed curse capstones
    (("quang", "Heaven's Mirror"), ("sinh_tu", "Crossing the Line Both Ways")),
    (("quang", "Heaven's Mirror"), ("sinh_tu", "Corpse Lord")),
    (("quang", "Heaven's Mirror"), ("tran_seal", "Nothing Moves without Leave")),
    (("quang", "Heaven's Mirror"), ("tran_seal", "Suppressing Heaven")),
    # Single-art slot restrictions vs 4-art Dragon Combo requirement
    (("si", "The Art Is the Man"), ("thuong", "Nine Dragons")),
    (("thau", "The Thousand-Art Thief"), ("thuong", "Nine Dragons")),
    # Sky arrays vs baseline Trận Đạo laid ground arrays
    (("tinh", "The Sky Is Your Array"), ("tran_array", "Wind and Water")),
    # Seasonal opposite capstones within Tứ Thời
    (("tu_thoi", "Endless Summer"), ("tu_thoi", "The Long Winter")),
]


CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("sat", "A Thousand Deaths Behind You"): (["healing"], []),
    ("sinh_tu", "Crossing the Line Both Ways"): (["healing"], ["non_exposed_curse"]),
    ("phong_nguyet", "Flowers on the Crit"): ([], ["healing"]),
    ("sinh_tu", "The Living Wound"): ([], ["healing"]),
    ("quang", "Heaven's Mirror"): (["non_exposed_curse"], []),
    ("sinh_tu", "Corpse Lord"): ([], ["non_exposed_curse"]),
    ("tran_seal", "Nothing Moves without Leave"): ([], ["non_exposed_curse"]),
    ("tran_seal", "Suppressing Heaven"): ([], ["non_exposed_curse"]),
    ("si", "The Art Is the Man"): (["multi_art"], []),
    ("thau", "The Thousand-Art Thief"): (["multi_art"], []),
    ("thuong", "Nine Dragons"): ([], ["multi_art"]),
    ("tinh", "The Sky Is Your Array"): (["laid_formation"], []),
    ("tu_thoi", "Endless Summer"): (["winter_focus"], ["summer_focus"]),
    ("tu_thoi", "The Long Winter"): (["summer_focus"], ["winter_focus"]),
}


EFFECTS: dict[str, dict[str, Any]] = {
    # =========================================================================
    # 1. phong_nguyet (18 Effects)
    # =========================================================================
    "Wind Carries Petals": _dao_eff(
        "phong_nguyet",
        "Each art you fire gives your next heal +10% (cap +50%), and each heal gives your next art +5% art speed (cap +25%).",
        [
            {
                "id": "eff:Wind Carries Petals art",
                "on": "art_fired",
                "do": [{"counter": {"id": "pn_petal_heal", "add": 1}}],
            },
            {
                "id": "eff:Wind Carries Petals heal_mod",
                "on": "always",
                "scale": {"read": "own.counter.pn_petal_heal", "per": 1, "cap": 5},
                "do": [{"mod": {"healing": 10}}],
            },
            {
                "id": "eff:Wind Carries Petals on_heal",
                "on": "heal_restored",
                "if": [{"read": "event.share", "op": ">", "value": 0.005}],
                "do": [
                    {"counter": {"id": "pn_petal_heal", "set": 0}},
                    {"counter": {"id": "pn_wind_speed", "add": 1}},
                ],
            },
            {
                "id": "eff:Wind Carries Petals speed_mod",
                "on": "always",
                "scale": {"read": "own.counter.pn_wind_speed", "per": 1, "cap": 5},
                "do": [{"mod": {"art_speed": 5}}],
            },
        ],
        counters=[
            {"id": "pn_petal_heal", "cap": 5, "growing": True},
            {"id": "pn_wind_speed", "cap": 5, "growing": True},
        ],
    ),
    "Light Breeze": _dao_eff(
        "phong_nguyet",
        "+5% art speed while above 70% health.",
        [
            {
                "id": "eff:Light Breeze",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.7}],
                "do": [{"mod": {"art_speed": 5}}],
            },
        ],
    ),
    "Wind Beauty": _dao_eff(
        "phong_nguyet",
        "+5% art speed; counts as a Beauty for The Four Beauties.",
        [
            {
                "id": "eff:Wind Beauty",
                "on": "always",
                "do": [{"mod": {"art_speed": 5}}],
            },
            {
                "id": "eff:Wind Beauty count",
                "on": "fight_start",
                "do": [{"counter": {"id": "pn_beauties", "add": 1}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Flowers Bloom on the Crit": _dao_eff(
        "phong_nguyet",
        "Your crits heal you for 1.5% of max health (once per 0.5 s).",
        [
            {
                "id": "eff:Flowers Bloom on the Crit",
                "on": "crit",
                "limit": {"cooldown": 0.5},
                "do": [{"heal": {"share": 0.015}}],
            },
        ],
    ),
    "Fragrance": _dao_eff(
        "phong_nguyet",
        "Your heals over 3% of max health give +2 pp crit chance for 3 s.",
        [
            {
                "id": "eff:Fragrance",
                "on": "heal_restored",
                "if": [{"read": "event.share", "op": ">=", "value": 0.03}],
                "do": [{"mod": {"crit": 2, "for": 3}}],
            },
        ],
    ),
    "Flower Beauty": _dao_eff(
        "phong_nguyet",
        "+8% healing; counts as a Beauty for The Four Beauties.",
        [
            {
                "id": "eff:Flower Beauty",
                "on": "always",
                "do": [{"mod": {"healing": 8}}],
            },
            {
                "id": "eff:Flower Beauty count",
                "on": "fight_start",
                "do": [{"counter": {"id": "pn_beauties", "add": 1}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Snow Falls Silently": _dao_eff(
        "phong_nguyet",
        "Your crits deal +1% crit damage per Ice stack on the target (cap +40%).",
        [
            {
                "id": "eff:Snow Falls Silently",
                "on": "always",
                "scale": {"read": "foe.debuff.ice", "per": 1, "cap": 40},
                "do": [{"mod": {"crit_mult": 1}}],
            },
        ],
    ),
    "Cold Clarity": _world_eff(
        "phong_nguyet",
        "Heart demon gain from fights is 20% lower.",
        "tam_ma",
    ),
    "Snow Beauty": _dao_eff(
        "phong_nguyet",
        "Your Cold hits apply 1 Ice stack for 6 pulses; counts as a Beauty for The Four Beauties.",
        [
            {
                "id": "eff:Snow Beauty",
                "on": "hit_landed",
                "filter": {"dtype": "cold"},
                "do": [{"stacks": {"el": "ice", "n": 1, "for": 6, "side": "foe"}}],
            },
            {
                "id": "eff:Snow Beauty count",
                "on": "fight_start",
                "do": [{"counter": {"id": "pn_beauties", "add": 1}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Moon-Viewing Strike": _dao_eff(
        "phong_nguyet",
        "Your first crit every 5 s deals L5 +40.",
        [
            {
                "id": "eff:Moon-Viewing Strike",
                "on": "crit",
                "limit": {"cooldown": 5.0},
                "do": [{"mod": {"L5": 40, "is_crit": True, "for": 0.5}}],
            },
        ],
    ),
    "Moon Watch": _dao_eff(
        "phong_nguyet",
        "While you have not crit for 3 s, +5 pp crit chance.",
        [
            {
                "id": "eff:Moon Watch",
                "on": "always",
                "if": [{"read": "own.since.crit", "op": ">=", "value": 3.0}],
                "do": [{"mod": {"crit": 5}}],
            },
        ],
    ),
    "Moon Beauty": _dao_eff(
        "phong_nguyet",
        "+2 pp crit chance; counts as a Beauty for The Four Beauties.",
        [
            {
                "id": "eff:Moon Beauty",
                "on": "always",
                "do": [{"mod": {"crit": 2}}],
            },
            {
                "id": "eff:Moon Beauty count",
                "on": "fight_start",
                "do": [{"counter": {"id": "pn_beauties", "add": 1}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "The Four Beauties": _dao_eff(
        "phong_nguyet",
        "For each Beauty minor you hold, your crits deal L5 +8 (all four: +32) and restore 0.5% max linh lực.",
        [
            {
                "id": "eff:The Four Beauties dmg",
                "on": "always",
                "scale": {"read": "own.counter.pn_beauties", "per": 1, "cap": 8},
                "do": [{"mod": {"L5": 8, "is_crit": True}}],
            },
            {
                "id": "eff:The Four Beauties qi",
                "on": "crit",
                "limit": {"per_pulse": 2},
                "scale": {"read": "own.counter.pn_beauties", "per": 1, "cap": 8},
                "do": [{"gain_qi": {"share": 0.005}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Two Beauties": _dao_eff(
        "phong_nguyet",
        "With 2+ Beauties, +3 pp crit chance.",
        [
            {
                "id": "eff:Two Beauties",
                "on": "always",
                "if": [{"read": "own.counter.pn_beauties", "op": ">=", "value": 2}],
                "do": [{"mod": {"crit": 3}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Four Together": _dao_eff(
        "phong_nguyet",
        "With all 4 Beauties, crit damage you take is dampened 20%.",
        [
            {
                "id": "eff:Four Together",
                "on": "always",
                "if": [{"read": "own.counter.pn_beauties", "op": ">=", "value": 4}],
                "do": [{"mod": {"dampen_taken": 20, "is_crit": True}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Beauty Is the Blade": _dao_eff(
        "phong_nguyet",
        "Your crit multiplier cap is +0.3 higher while you hold all four Beauties. Closes: Your non-crit hits deal 25% less (L2 -25).",
        [
            {
                "id": "eff:Beauty Is the Blade",
                "on": "always",
                "if": [{"read": "own.counter.pn_beauties", "op": ">=", "value": 4}],
                "do": [{"mod": {"crit_mult": 30}}],
            },
            {
                "id": "eff:Beauty Is the Blade closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -25, "is_crit": False}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Wind, Flowers, Snow, Moon": _dao_eff(
        "phong_nguyet",
        "Each Beauty minor you own counts twice for The Four Beauties. Closes: Your heals are 25% weaker and your crit damage -15%.",
        [
            {
                "id": "eff:Wind, Flowers, Snow, Moon",
                "on": "fight_start",
                "scale": {"read": "own.counter.pn_beauties", "per": 1, "cap": 4},
                "do": [{"counter": {"id": "pn_beauties", "add": 1}}],
            },
            {
                "id": "eff:Wind, Flowers, Snow, Moon closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"healing": -25, "crit_mult": -15}}],
            },
        ],
        counters=[{"id": "pn_beauties", "cap": 8}],
    ),
    "Flowers on the Crit": _dao_eff(
        "phong_nguyet",
        "Flowers Bloom on the Crit heals 2.5% (once per 0.5 s). Closes: Your max health is 25% lower.",
        [
            {
                "id": "eff:Flowers on the Crit",
                "on": "crit",
                "limit": {"cooldown": 0.5},
                "do": [{"heal": {"share": 0.01}}],
            },
        ],
        pool_more={"health": -0.25},
    ),

    # =========================================================================
    # 2. quang (19 Effects)
    # =========================================================================
    "Laid Bare": _dao_eff(
        "quang",
        "Your Light hits apply Exposed; if already Exposed by you, extend it by 1 pulse (up to 6 pulses).",
        [
            {
                "id": "eff:Laid Bare extend",
                "on": "hit_landed",
                "filter": {"dtype": "light"},
                "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "exposed", "dur": 1, "dur_stack": True}}],
            },
            {
                "id": "eff:Laid Bare",
                "on": "hit_landed",
                "filter": {"dtype": "light"},
                "if": [{"read": "foe.status.exposed", "op": "==", "value": 0}],
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "exposed", "dur": 3}}],
            },
        ],
    ),
    "Lingering Light": _dao_eff(
        "quang",
        "Exposed you apply to an already Exposed target lasts 1 pulse longer.",
        [
            {
                "id": "eff:Lingering Light",
                "on": "always",
                "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
                "do": [{"mod": {"status_dur_stack": 1, "status_dur": 33, "status": "exposed"}}],
            },
        ],
    ),
    "Sunlit": _dao_eff(
        "quang",
        "Your non-Light hits deal L5 +10 to an Exposed target.",
        [
            {
                "id": "eff:Sunlit",
                "on": "always",
                "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 10, "not_tags": ["light"]}}],
            },
        ],
    ),
    "Dispel": _dao_eff(
        "quang",
        "Each Light hit removes 3 enemy buff stacks (once per pulse); gain L5 +1 per stack removed recently (cap +30).",
        [
            {
                "id": "eff:Dispel strip",
                "on": "hit_landed",
                "filter": {"dtype": "light"},
                "limit": {"per_pulse": 1},
                "do": [
                    {"strip": {"n": 3}},
                    {"counter": {"id": "quang_dispelled", "add": 3}},
                ],
            },
            {
                "id": "eff:Dispel decay",
                "on": "pulse",
                "if": [{"read": "own.counter.quang_dispelled", "op": ">=", "value": 1}],
                "do": [{"counter": {"id": "quang_dispelled", "add": -1}}],
            },
            {
                "id": "eff:Dispel mod",
                "on": "always",
                "scale": {"read": "own.counter.quang_dispelled", "per": 1, "cap": 30},
                "do": [{"mod": {"L5": 1, "dtype": "light"}}],
            },
        ],
        counters=[{"id": "quang_dispelled", "cap": 30}],
    ),
    "Clean Light": _dao_eff(
        "quang",
        "Each Light hit you land cleanses 1 debuff stack from you.",
        [
            {
                "id": "eff:Clean Light",
                "on": "hit_landed",
                "filter": {"dtype": "light"},
                "limit": {"per_pulse": 2},
                "do": [{"cleanse": {"n": 1}}],
            },
        ],
    ),
    "Unshadowed": _dao_eff(
        "quang",
        "Darkness and blind accuracy penalties on you are halved.",
        [
            {
                "id": "eff:Unshadowed",
                "on": "always",
                "do": [
                    {"mod": {"acc": 8, "status_resist": 10}},
                    {"mod": {"status_resist": 50, "status": "blinded"}},
                ],
            },
        ],
    ),
    "First Light": _dao_eff(
        "quang",
        "For the first 6 s of a fight, every hit you land applies Exposed and the foe cannot evade.",
        [
            {
                "id": "eff:First Light expose",
                "on": "hit_landed",
                "if": [{"read": "time", "op": "<=", "value": 6.0}],
                "do": [{"status": {"id": "exposed", "dur": 3}}],
            },
            {
                "id": "eff:First Light acc",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 6.0}],
                "do": [{"mod": {"acc": 100}}],
            },
        ],
    ),
    "Lit Path": _dao_eff(
        "quang",
        "Your first Light art each fight fires 1 s sooner.",
        [
            {
                "id": "eff:Lit Path",
                "on": "fight_start",
                "do": [{"mod": {"opening_haste": 30, "dtype": "light"}}],
            },
        ],
    ),
    "Day Breaks": _dao_eff(
        "quang",
        "Your crits in the first 10 s apply Exposed for 1 pulse.",
        [
            {
                "id": "eff:Day Breaks",
                "on": "crit",
                "if": [{"read": "time", "op": "<=", "value": 10.0}],
                "do": [{"status": {"id": "exposed", "dur": 1}}],
            },
        ],
    ),
    "Halo": _dao_eff(
        "quang",
        "Your ward shields also stop Chaos at 40% and Soul at 20%, gaining +1% ward strength per hit fully stopped (cap +30%).",
        [
            {
                "id": "eff:Halo stop",
                "on": "hit_stopped",
                "do": [{"counter": {"id": "quang_halo_stops", "add": 1}}],
            },
            {
                "id": "eff:Halo ward",
                "on": "always",
                "scale": {"read": "own.counter.quang_halo_stops", "per": 1, "cap": 30},
                "do": [{"mod": {"ward_pct": 1}}],
            },
            {
                "id": "eff:Halo chaos_soul",
                "on": "always",
                "if": [{"read": "own.ward_share", "op": ">", "value": 0.01}],
                "do": [
                    {"mod": {"dampen_taken": 25, "dtype": "chaos"}},
                    {"mod": {"dampen_taken": 15, "dtype": "soul"}},
                ],
            },
        ],
        counters=[{"id": "quang_halo_stops", "cap": 30}],
    ),
    "Radiant Guard": _dao_eff(
        "quang",
        "When your ward stops a Chaos hit, apply Exposed to the attacker for 1 pulse.",
        [
            {
                "id": "eff:Radiant Guard",
                "on": "ward_absorbed",
                "filter": {"dtype": "chaos"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "exposed", "dur": 1}}],
            },
        ],
    ),
    "Warm Light": _dao_eff(
        "quang",
        "Your wards heal you for 1% of max health when cast.",
        [
            {
                "id": "eff:Warm Light",
                "on": "art_fired",
                "filter": {"tags": ["ward"]},
                "do": [{"heal": {"share": 0.01}}],
            },
        ],
    ),
    "Judgement": _dao_eff(
        "quang",
        "Gain L5 +6 per curse cleansed from yourself this fight (cap +30), plus L5 +25 against a foe that cursed you.",
        [
            {
                "id": "eff:Judgement cleanse",
                "on": "cleansed",
                "do": [{"counter": {"id": "quang_cleansed", "add": 1}}],
            },
            {
                "id": "eff:Judgement scale",
                "on": "always",
                "scale": {"read": "own.counter.quang_cleansed", "per": 1, "cap": 5},
                "do": [{"mod": {"L5": 6}}],
            },
            {
                "id": "eff:Judgement cursed",
                "on": "always",
                "if": [{"read": "own.curses", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 25}}],
            },
        ],
        counters=[{"id": "quang_cleansed", "cap": 5}],
    ),
    "Sin Revealed by Light": _dao_eff(
        "quang",
        "Your Light hits deal L5 +15 to a foe bearing Corpse Rot, Chaos statuses, or a demonic tag.",
        [
            {
                "id": "eff:Sin Revealed by Light",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "foe.status.corpse_rot", "op": ">=", "value": 1},
                            {"read": "foe.debuff.wood", "op": ">=", "value": 1},
                            {"read": "foe.debuff.dark", "op": ">=", "value": 1},
                            {"read": "foe.has_tag.demonic", "op": ">=", "value": 1},
                            {"read": "foe.has_tag.ghost", "op": ">=", "value": 1},
                            {"read": "foe.has_tag.undead", "op": ">=", "value": 1},
                        ]
                    }
                ],
                "do": [{"mod": {"L5": 15, "dtype": "light"}}],
            },
        ],
    ),
    "No Hiding": _dao_eff(
        "quang",
        "Foes cannot escape from you while Exposed.",
        [
            {
                "id": "eff:No Hiding",
                "on": "always",
                "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
                "do": [{"mod": {"lock": 1}}],
            },
        ],
    ),
    "Nothing Hides": _dao_eff(
        "quang",
        "Exposed from you has no refresh limit and adds duration up to 10 pulses. Closes: Your hits deal no damage to a target that is not Exposed for the first 3 s.",
        [
            {
                "id": "eff:Nothing Hides stack",
                "on": "always",
                "do": [{"mod": {"status_dur_stack": 1, "status": "exposed"}}],
            },
            {
                "id": "eff:Nothing Hides",
                "on": "hit_landed",
                "filter": {"dtype": "light"},
                "do": [{"status": {"id": "exposed", "dur": 3, "dur_stack": True, "no_lockout": True}}],
            },
            {
                "id": "eff:Nothing Hides closes",
                "on": "always",
                "fixed": True,
                "if": [
                    {"read": "time", "op": "<=", "value": 3.0},
                    {"read": "foe.status.exposed", "op": "==", "value": 0},
                ],
                "do": [{"mod": {"dmg_more": -0.95}}],
            },
        ],
    ),
    "Radiance": _dao_eff(
        "quang",
        "Your Light hits cannot be evaded and gain 10% bypass_share on every part. Closes: Your arts cannot be Light and another element at once (no Light conversion).",
        [
            {
                "id": "eff:Radiance",
                "on": "always",
                "do": [
                    {"mod": {"acc": 100, "dtype": "light"}},
                    {"mod": {"bypass": 0.1}},
                ],
            },
            {
                "id": "eff:Radiance closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -15, "not_tags": ["light"]}}],
            },
        ],
    ),
    "The Sun Within": _dao_eff(
        "quang",
        "Your Halo stops Chaos at 50% and Soul at 30% (the caps). Closes: Your hits deal 25% less (L2 -25).",
        [
            {
                "id": "eff:The Sun Within",
                "on": "always",
                "if": [{"read": "own.ward_share", "op": ">", "value": 0.01}],
                "do": [
                    {"mod": {"dampen_taken": 20, "dtype": "chaos"}},
                    {"mod": {"dampen_taken": 15, "dtype": "soul"}},
                ],
            },
            {
                "id": "eff:The Sun Within closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -25}}],
            },
        ],
    ),
    "Heaven's Mirror": _dao_eff(
        "quang",
        "Each curse a foe places on you is also placed on it. Closes: You cannot place curses other than Exposed.",
        [
            {
                "id": "eff:Heaven's Mirror",
                "on": "fight_start",
                "do": [{"mod": {"curse_reflect": 1}}],
            },
            {
                "id": "eff:Heaven's Mirror closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"status_dur": -50, "not_tags": ["light"]}}],
            },
        ],
    ),

    # =========================================================================
    # 3. sat (18 Effects)
    # =========================================================================
    "Killing Intent": _dao_eff(
        "sat",
        "At fight start, the foe gains Thunder debuff stacks equal to 1 per 10 cultivators killed (cap 15).",
        [
            {
                "id": "eff:Killing Intent",
                "on": "fight_start",
                "scale": {"read": "own.life.kill_count", "per": 10, "cap": 15},
                "do": [{"stacks": {"el": "thunder", "n": 1, "for": 12, "side": "foe"}}],
            },
        ],
    ),
    "Glare of Death": _dao_eff(
        "sat",
        "The foe's first art each fight is delayed by 0.5 s.",
        [
            {
                "id": "eff:Glare of Death",
                "on": "fight_start",
                "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}],
            },
        ],
    ),
    "Killer's Name": _world_eff(
        "sat",
        "Foes two realms below you may flee before the fight.",
        "events",
    ),
    "Battle Streak": _dao_eff(
        "sat",
        "Each consecutive fight won grants 1 Streak (cap 20): L1 +1% damage each; a loss or flight resets it.",
        [
            {
                "id": "eff:Battle Streak",
                "on": "always",
                "scale": {"read": "own.life.win_streak", "per": 1, "cap": 20},
                "do": [{"mod": {"L1": 1}}],
            },
        ],
    ),
    "Warm Blood": _dao_eff(
        "sat",
        "A fight in the same month as your last win starts with 10% extra linh lực.",
        [
            {
                "id": "eff:Warm Blood",
                "on": "fight_start",
                "do": [{"gain_qi": {"share": 0.1}}],
            },
        ],
    ),
    "Streak Guard": _world_eff(
        "sat",
        "Your first loss halves your Battle Streak instead of resetting it.",
        "events",
    ),
    "Death Sentence": _dao_eff(
        "sat",
        "Your crits on a target below 30% health deal +25% crit damage.",
        [
            {
                "id": "eff:Death Sentence",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": "<", "value": 0.3}],
                "do": [{"mod": {"crit_mult": 25}}],
            },
        ],
    ),
    "Smell Weakness": _dao_eff(
        "sat",
        "Your hits on a target below 30% health deal L5 +15.",
        [
            {
                "id": "eff:Smell Weakness",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": "<", "value": 0.3}],
                "do": [{"mod": {"L5": 15}}],
            },
        ],
    ),
    "Clean Kill": _dao_eff(
        "sat",
        "Your hits on a target below 15% health restore 1% of max linh lực.",
        [
            {
                "id": "eff:Clean Kill",
                "on": "hit_landed",
                "if": [{"read": "foe.hp_share", "op": "<", "value": 0.15}],
                "limit": {"per_pulse": 2},
                "do": [{"gain_qi": {"share": 0.01}}],
            },
        ],
    ),
    "Mutual Ruin": _dao_eff(
        "sat",
        "Your hits deal L5 +1 per 8% of total max health lost by both sides this fight (cap +40).",
        [
            {
                "id": "eff:Mutual Ruin own",
                "on": "always",
                "scale": {"read": "own.hp_missing_share", "per": 0.08, "cap": 20},
                "do": [{"mod": {"L5": 1}}],
            },
            {
                "id": "eff:Mutual Ruin foe",
                "on": "always",
                "scale": {"read": "foe.hp_missing_share", "per": 0.08, "cap": 20},
                "do": [{"mod": {"L5": 1}}],
            },
        ],
    ),
    "Blood Haze": _dao_eff(
        "sat",
        "When both sides are below 50% health, your leech is doubled.",
        [
            {
                "id": "eff:Blood Haze",
                "on": "always",
                "if": [
                    {"read": "own.hp_share", "op": "<", "value": 0.5},
                    {"read": "foe.hp_share", "op": "<", "value": 0.5},
                ],
                "do": [{"mod": {"leech_hp": 0.04}}],
            },
        ],
    ),
    "Asura's Stance": _dao_eff(
        "sat",
        "While below 50% health, gain +15% art speed.",
        [
            {
                "id": "eff:Asura's Stance",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
                "do": [{"mod": {"art_speed": 15}}],
            },
        ],
    ),
    "Cold Blood": _world_eff(
        "sat",
        "Each cultivator you kill removes 2 heart demon.",
        "tam_ma",
    ),
    "No Nightmares": _world_eff(
        "sat",
        "Heart demon gained from grim events is halved.",
        "tam_ma",
    ),
    "Calm in Carnage": _dao_eff(
        "sat",
        "Your crits on a target below 20% health grant +10 pp crit chance on your next hit.",
        [
            {
                "id": "eff:Calm in Carnage",
                "on": "crit",
                "if": [{"read": "foe.hp_share", "op": "<", "value": 0.2}],
                "do": [{"mod": {"crit": 10, "for": 3}}],
            },
        ],
    ),
    "A Thousand Deaths Behind You": _dao_eff(
        "sat",
        "Cull: a non-boss foe at or below 12% max health at the defeat check goes Down outright. Closes: You cannot heal or leech at all.",
        [
            {
                "id": "eff:A Thousand Deaths Behind You",
                "on": "always",
                "do": [{"cull": 0.12}],
            },
            {
                "id": "eff:A Thousand Deaths Behind You closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"heal_taken": -100, "leech_hp": -1.0}}],
            },
        ],
    ),
    "Asura": _dao_eff(
        "sat",
        "Mutual Ruin scales at L5 +1 per 5% lost (cap +60). Closes: Your max health is 20% lower and your regeneration is dampened by 100.",
        [
            {
                "id": "eff:Asura own",
                "on": "always",
                "scale": {"read": "own.hp_missing_share", "per": 0.05, "cap": 30},
                "do": [{"mod": {"L5": 1}}],
            },
            {
                "id": "eff:Asura foe",
                "on": "always",
                "scale": {"read": "foe.hp_missing_share", "per": 0.05, "cap": 30},
                "do": [{"mod": {"L5": 1}}],
            },
            {
                "id": "eff:Asura closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"hregen_inc": -100}}],
            },
        ],
        pool_more={"health": -0.2},
    ),
    "Hundred Battles Unbeaten": _dao_eff(
        "sat",
        "Battle Streak's cap rises to 50. Closes: A loss costs 1 year of lifespan per 10 Streak lost.",
        [
            {
                "id": "eff:Hundred Battles Unbeaten",
                "on": "always",
                "scale": {"read": "own.life.win_streak", "per": 1, "cap": 30},
                "do": [{"mod": {"L1": 1}}],
            },
        ],
    ),

    # =========================================================================
    # 4. si (19 Effects)
    # =========================================================================
    "One Thought": _dao_eff(
        "si",
        "Choose one tag at the glimpse: hits with it deal L5 +25; hits without it deal L2 -30.",
        [
            {
                "id": "eff:One Thought",
                "on": "always",
                "do": [{"mod": {"L5": 25, "kind": "art"}}],
            },
            {
                "id": "eff:One Thought off",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -30, "kind": "basic"}}],
            },
        ],
    ),
    "Narrow Mind": _dao_eff(
        "si",
        "Arts with your chosen tag cost 15% less; arts without it cost 25% more.",
        [
            {
                "id": "eff:Narrow Mind",
                "on": "always",
                "do": [{"mod": {"cost_red": 0.15}}],
            },
        ],
    ),
    "Single-Minded": _dao_eff(
        "si",
        "Silence on your chosen tag lasts half as long.",
        [
            {
                "id": "eff:Single-Minded",
                "on": "always",
                "do": [{"mod": {"curse_fast": 1, "status": "silence"}}],
            },
        ],
    ),
    "Infatuation": _dao_eff(
        "si",
        "Each hit with your chosen tag grants 1 Obsession (cap 25, L5 +2 each); hitting without it resets Obsession.",
        [
            {
                "id": "eff:Infatuation gain",
                "on": "hit_landed",
                "filter": {"kind": "art"},
                "do": [{"counter": {"id": "si_obsession", "add": 1}}],
            },
            {
                "id": "eff:Infatuation mod",
                "on": "always",
                "scale": {"read": "own.counter.si_obsession", "per": 1, "cap": 25},
                "do": [{"mod": {"L5": 2}}],
            },
        ],
        counters=[{"id": "si_obsession", "cap": 40, "growing": True}],
    ),
    "Lingering Obsession": _dao_eff(
        "si",
        "A hit without your chosen tag halves Obsession instead of resetting it.",
        [
            {
                "id": "eff:Lingering Obsession",
                "on": "hit_landed",
                "filter": {"kind": "basic"},
                "if": [{"read": "own.counter.si_obsession", "op": ">=", "value": 2}],
                "do": [{"counter": {"id": "si_obsession", "add": -1}}],
            },
        ],
        counters=[{"id": "si_obsession", "cap": 40, "growing": True}],
    ),
    "Lost in It": _dao_eff(
        "si",
        "At 25 Obsession, gain +10% art speed.",
        [
            {
                "id": "eff:Lost in It",
                "on": "always",
                "if": [{"read": "own.counter.si_obsession", "op": ">=", "value": 25}],
                "do": [{"mod": {"art_speed": 10}}],
            },
        ],
        counters=[{"id": "si_obsession", "cap": 40, "growing": True}],
    ),
    "Forget the Self": _dao_eff(
        "si",
        "Each 1% of unscoped damage bonus you hold converts to 1.2% for your chosen tag.",
        [],
        unscoped_to_scope=1.2,
    ),
    "Single Gear": _dao_eff(
        "si",
        "Artifacts matching your chosen tag grant +15% artifact power.",
        [
            {
                "id": "eff:Single Gear",
                "on": "always",
                "do": [{"mod": {"L1": 10}}],
            },
        ],
    ),
    "Careless": _dao_eff(
        "si",
        "Your ward strength -15%, your chosen tag attack +10%.",
        [
            {
                "id": "eff:Careless",
                "on": "always",
                "do": [{"mod": {"ward_pct": -15, "L1": 10}}],
            },
        ],
    ),
    "Madness": _dao_eff(
        "si",
        "Your hits deal L5 +1 per 2 heart demon (cap +40); qi deviation chance is +50% at breakthroughs.",
        [
            {
                "id": "eff:Madness",
                "on": "always",
                "scale": {"read": "own.tam_ma", "per": 2, "cap": 40},
                "do": [{"mod": {"L5": 1}}],
            },
        ],
    ),
    "Embrace It": _dao_eff(
        "si",
        "Heart demon above half its limit no longer lowers your fight stats.",
        [
            {
                "id": "eff:Embrace It",
                "on": "always",
                "if": [{"read": "own.tam_ma", "op": ">=", "value": 50}],
                "do": [{"mod": {"L1": 8}}],
            },
        ],
    ),
    "Fevered": _dao_eff(
        "si",
        "+10% art speed while heart demon is above half.",
        [
            {
                "id": "eff:Fevered",
                "on": "always",
                "if": [{"read": "own.tam_ma", "op": ">=", "value": 50}],
                "do": [{"mod": {"art_speed": 10}}],
            },
        ],
    ),
    "Peerless Art": _dao_eff(
        "si",
        "Choose one art: each cultivator it defeats grants +1 Mastery (cap 50, +1% damage and -0.5% cost each).",
        [
            {
                "id": "eff:Peerless Art",
                "on": "always",
                "do": [{"mod": {"L2": 18, "cost_red": 0.1}}],
            },
        ],
    ),
    "Practice": _world_eff(
        "si",
        "Peerless Art Mastery also grows by 1 per season of seclusion.",
        "cultivation",
    ),
    "Known Art": _dao_eff(
        "si",
        "Your Peerless Art's first firing comes 1 s sooner.",
        [
            {
                "id": "eff:Known Art",
                "on": "fight_start",
                "do": [{"mod": {"opening_haste": 30}}],
            },
        ],
    ),
    "Master of One Thing, Nothing Else": _dao_eff(
        "si",
        "One Thought's bonus rises to L5 +50. Closes: Your arts without the chosen tag cannot be slotted.",
        [
            {
                "id": "eff:Master of One Thing, Nothing Else",
                "on": "always",
                "do": [{"mod": {"L5": 25, "kind": "art"}}],
            },
            {
                "id": "eff:Master of One Thing, Nothing Else closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -40, "kind": "basic"}}],
            },
        ],
    ),
    "Obsession Without End": _dao_eff(
        "si",
        "Infatuation's cap rises to 40 Obsession at L5 +1 each. Closes: Your max health is 25% lower.",
        [
            {
                "id": "eff:Obsession Without End",
                "on": "always",
                "scale": {"read": "own.counter.si_obsession", "per": 1, "cap": 40},
                "do": [{"mod": {"L5": 1}}],
            },
        ],
        counters=[{"id": "si_obsession", "cap": 40, "growing": True}],
        pool_more={"health": -0.25},
    ),
    "Mad Sage": _dao_eff(
        "si",
        "Madness's cap rises to +60 and heart demon cannot cause qi deviation in fights. Closes: Your heart demon never decays.",
        [
            {
                "id": "eff:Mad Sage",
                "on": "always",
                "scale": {"read": "own.tam_ma", "per": 2, "cap": 60},
                "do": [{"mod": {"L5": 1}}],
            },
        ],
    ),
    "The Art Is the Man": _dao_eff(
        "si",
        "Peerless Art's Mastery cap rises to 100. Closes: You may slot only the Peerless Art and wards.",
        [
            {
                "id": "eff:The Art Is the Man",
                "on": "always",
                "do": [{"mod": {"L5": 35, "cost_red": 0.15}}],
            },
        ],
    ),

    # =========================================================================
    # 5. sinh_tu (20 Effects)
    # =========================================================================
    "Life Overflowing": _dao_eff(
        "sinh_tu",
        "Healing you receive past full health is dealt to the foe as Light damage at 60% of the overflow.",
        [
            {
                "id": "eff:Life Overflowing",
                "on": "heal_overflow",
                "if": [{"read": "event.share", "op": ">", "value": 0.005}],
                "limit": {"per_pulse": 2},
                "do": [{"free_hit": {"c": 0.45, "dtype": "light"}}],
            },
        ],
    ),
    "Living Water": _dao_eff(
        "sinh_tu",
        "Your heals over 5% of max health also restore 2% of max linh lực.",
        [
            {
                "id": "eff:Living Water",
                "on": "heal_restored",
                "if": [{"read": "event.share", "op": ">=", "value": 0.05}],
                "limit": {"per_pulse": 1},
                "do": [{"gain_qi": {"share": 0.02}}],
            },
        ],
    ),
    "Vigour": _dao_eff(
        "sinh_tu",
        "+10% healing while above 80% health.",
        [
            {
                "id": "eff:Vigour",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.8}],
                "do": [{"mod": {"healing": 10}}],
            },
        ],
    ),
    "Withering Hand": _dao_eff(
        "sinh_tu",
        "Your Chaos hits apply Withering; each pulse a Withered foe heals, apply 3 Poison stacks for 6 pulses.",
        [
            {
                "id": "eff:Withering Hand wither",
                "on": "hit_landed",
                "filter": {"dtype": "chaos"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "withering", "dur": 3}}],
            },
            {
                "id": "eff:Withering Hand poison",
                "on": "pulse",
                "if": [{"read": "foe.status.withering", "op": ">=", "value": 1}],
                "do": [{"stacks": {"el": "wood", "n": 3, "for": 6, "side": "foe"}}],
            },
        ],
    ),
    "Death's Patience": _dao_eff(
        "sinh_tu",
        "Withering you apply lasts 2 pulses longer.",
        [
            {
                "id": "eff:Death's Patience",
                "on": "always",
                "do": [{"mod": {"status_dur": 50, "status": "withering"}}],
            },
        ],
    ),
    "Last Breath": _dao_eff(
        "sinh_tu",
        "A Withered foe below 30% health has its regeneration dampened by 100.",
        [
            {
                "id": "eff:Last Breath",
                "on": "always",
                "if": [
                    {"read": "foe.status.withering", "op": ">=", "value": 1},
                    {"read": "foe.hp_share", "op": "<", "value": 0.3},
                ],
                "do": [{"mod": {"L5": 15, "dtype": "chaos"}}],
            },
        ],
    ),
    "Walk the Threshold": _dao_eff(
        "sinh_tu",
        "Once per fight refuse Down at 1 health and avoid hits for 1 s; each threshold crossed grants +1% permanent max health (cap +10%).",
        [
            {
                "id": "eff:Walk the Threshold refuse",
                "on": "down",
                "limit": {"per_fight": 1},
                "do": [{"refuse_down": {"hp_share": 0.001}}],
            },
            {
                "id": "eff:Walk the Threshold hold",
                "on": "refused",
                "do": [{"mod": {"untargetable": 1, "for": 1}}],
            },
        ],
    ),
    "Last Act": _dao_eff(
        "sinh_tu",
        "At the Down step's last act, your next ready art fires at once with L5 +40.",
        [
            {
                "id": "eff:Last Act",
                "on": "down",
                "limit": {"per_fight": 1},
                "do": [{"free_hit": {"c": 0.9, "dtype": "chaos"}}],
            },
        ],
    ),
    "Near Death": _dao_eff(
        "sinh_tu",
        "While below 20% health, healing you receive is 50% stronger.",
        [
            {
                "id": "eff:Near Death",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": "<", "value": 0.2}],
                "do": [{"mod": {"heal_taken": 50}}],
            },
        ],
    ),
    "Corpse Qi": _dao_eff(
        "sinh_tu",
        "Your Chaos crits apply Corpse Rot (1% standing fee), and each pulse you heal 50% of the health it removed.",
        [
            {
                "id": "eff:Corpse Qi apply",
                "on": "crit",
                "filter": {"dtype": "chaos"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "corpse_rot"}}],
            },
            {
                "id": "eff:Corpse Qi heal",
                "on": "pulse",
                "if": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}],
                "do": [{"heal": {"share": 0.015}}],
            },
        ],
    ),
    "Rot Spreads": _dao_eff(
        "sinh_tu",
        "While your Corpse Rot is on the foe, your Chaos hits apply 2 Poison stacks for 4 pulses.",
        [
            {
                "id": "eff:Rot Spreads",
                "on": "hit_landed",
                "filter": {"dtype": "chaos"},
                "if": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}],
                "limit": {"per_pulse": 2},
                "do": [{"stacks": {"el": "wood", "n": 2, "for": 4, "side": "foe"}}],
            },
        ],
    ),
    "Grave Wind": _dao_eff(
        "sinh_tu",
        "Corpse Rot you apply also applies 5 Stagnation stacks every 3 pulses.",
        [
            {
                "id": "eff:Grave Wind",
                "on": "pulse",
                "limit": {"cooldown": 3.0},
                "if": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}],
                "do": [{"status": {"id": "stagnation", "stacks": 5, "dur": 3}}],
            },
        ],
    ),
    "Undying Spring": _dao_eff(
        "sinh_tu",
        "Your health regeneration increases by 2% per 10 years of remaining lifespan (cap +30%).",
        [
            {
                "id": "eff:Undying Spring",
                "on": "always",
                "do": [{"mod": {"hregen_inc": 18}}],
            },
        ],
    ),
    "Bank the Years": _world_eff(
        "sinh_tu",
        "Lifespan costs from Effects are 30% lower.",
        "lifespan",
    ),
    "Ageless": _world_eff(
        "sinh_tu",
        "Your stats do not fall in old age until the last 10% of your lifespan.",
        "lifespan",
    ),
    "Crossing the Line Both Ways": _dao_eff(
        "sinh_tu",
        "While the foe is Withered by you, healing it receives is dealt to it as Chaos damage instead. Closes: You cannot be healed by any source but regeneration.",
        [
            {
                "id": "eff:Crossing the Line Both Ways",
                "on": "hit_landed",
                "filter": {"dtype": "chaos"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "withering", "dur": 4, "crossing": True}}],
            },
            {
                "id": "eff:Crossing the Line Both Ways closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"heal_taken": -100}}],
            },
        ],
    ),
    "The Living Wound": _dao_eff(
        "sinh_tu",
        "Life Overflowing deals 100% of overflow healing. Closes: Your direct hits deal 40% less (L2 -40).",
        [
            {
                "id": "eff:The Living Wound",
                "on": "heal_overflow",
                "if": [{"read": "event.share", "op": ">", "value": 0.005}],
                "limit": {"per_pulse": 2},
                "do": [{"free_hit": {"c": 0.35, "dtype": "light"}}],
            },
            {
                "id": "eff:The Living Wound closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -40}}],
            },
        ],
    ),
    "Thrice-Crossed": _dao_eff(
        "sinh_tu",
        "Walk the Threshold may refuse Down twice per fight. Closes: Your max health is 35% lower.",
        [
            {
                "id": "eff:Thrice-Crossed",
                "on": "down",
                "limit": {"per_fight": 2},
                "do": [
                    {"refuse_down": {"hp_share": 0.001}},
                    {"mod": {"untargetable": 1, "for": 1}},
                ],
            },
        ],
        pool_more={"health": -0.35},
    ),
    "Corpse Lord": _dao_eff(
        "sinh_tu",
        "You may hold 2 Corpse Rots on a target, each with its own fee. Closes: You cannot apply Poison by hits.",
        [
            {
                "id": "eff:Corpse Lord",
                "on": "crit",
                "filter": {"dtype": "chaos"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "corpse_rot", "cap": 2}}],
            },
            {
                "id": "eff:Corpse Lord closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"stack_more": -100, "element": "wood"}}],
            },
        ],
    ),
    "Ten Thousand Years": _dao_eff(
        "sinh_tu",
        "Undying Spring counts every 5 years of remaining lifespan (cap +50%). Closes: Every breakthrough you attempt costs 2% more lifespan, success or not.",
        [
            {
                "id": "eff:Ten Thousand Years",
                "on": "always",
                "do": [{"mod": {"hregen_inc": 32}}],
            },
        ],
    ),

    # =========================================================================
    # 6. su (17 Effects)
    # =========================================================================
    "Take Pupils": _world_eff(
        "su",
        "Take up to 3 NPC pupils; each gives +2% comprehension and performs seasonal tasks.",
        "npc_ties",
    ),
    "Good Teacher": _world_eff(
        "su",
        "Your pupils learn 25% faster.",
        "npc_ties",
    ),
    "Pupil's Report": _world_eff(
        "su",
        "Each pupil brings one rumour a season.",
        "world_db",
    ),
    "Teaching Is Learning": _world_eff(
        "su",
        "A season spent teaching grants 60% seclusion progress, +1% technique mastery per pupil (cap +5%), and +1 comprehension (cap +5).",
        "cultivation",
    ),
    "Explain It": _world_eff(
        "su",
        "Technique mastery +5%.",
        "technique_mastery",
    ),
    "Question from a Pupil": _world_eff(
        "su",
        "Once a year, a pupil's question grants you Clarity.",
        "events",
    ),
    "Lineage of Arts": _dao_eff(
        "su",
        "Each technique taught to a pupil grants its arts +8% damage in your hands (cap +24%).",
        [
            {
                "id": "eff:Lineage of Arts",
                "on": "always",
                "do": [{"mod": {"L2": 16, "kind": "art"}}],
            },
        ],
    ),
    "Faithful Copy": _world_eff(
        "su",
        "Techniques you teach cost 25% less of a manual's price.",
        "economy",
    ),
    "School Name": _world_eff(
        "su",
        "Your lineage is a World Database fact; NPCs of your lineage are friendly.",
        "world_db",
    ),
    "Guide the Breakthrough": _world_eff(
        "su",
        "Helping an NPC break through raises its chance and grants you 2 skill points on success (once per realm).",
        "npc_ties",
    ),
    "A Word in Time": _world_eff(
        "su",
        "Helping NPCs removes 3 heart demon.",
        "tam_ma",
    ),
    "Grateful Student": _world_eff(
        "su",
        "Guided NPCs owe you a debt.",
        "npc_ties",
    ),
    "Pass the Lamp": _world_eff(
        "su",
        "On death, one pupil inherits a chosen technique and one artifact for your successor.",
        "npc_ties",
    ),
    "Will": _world_eff(
        "su",
        "You may write a will to direct your goods.",
        "inventory",
    ),
    "Remembered Master": _world_eff(
        "su",
        "Your renown does not decay after 50.",
        "world_db",
    ),
    "The Student Surpasses You": _world_eff(
        "su",
        "Pupils cap at 6, and each gives +3% comprehension. Closes: Seclusion progress is -20%.",
        "npc_ties",
    ),
    "Founder of a School": _dao_eff(
        "su",
        "Lineage of Arts gives +15% per taught technique and you may found a minor sect. Closes: You cannot belong to another sect.",
        [
            {
                "id": "eff:Founder of a School",
                "on": "always",
                "do": [{"mod": {"L2": 24, "kind": "art"}}],
            },
        ],
    ),

    # =========================================================================
    # 7. thau (18 Effects)
    # =========================================================================
    "Pick the Treasure": _world_eff(
        "thau",
        "Fights won against cultivators give one extra item roll from their carried equipment.",
        "loot",
    ),
    "Pickpocket": _world_eff(
        "thau",
        "Once a season, steal spirit stones in a town (risk of a grudge).",
        "events",
    ),
    "Appraise the Mark": _world_eff(
        "thau",
        "You see a foe's carried items before the fight.",
        "preparation",
    ),
    "Steal Qi": _dao_eff(
        "thau",
        "Once per pulse, your hit steals 2 enemy buff stacks (or applies 1 Qi Disruption if none).",
        [
            {
                "id": "eff:Steal Qi strip",
                "on": "hit_landed",
                "limit": {"per_pulse": 1},
                "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}],
                "do": [
                    {"strip": {"n": 2}},
                    {"stacks": {"el": "wind", "n": 2, "for": 6, "side": "own"}},
                    {"counter": {"id": "thau_stolen", "add": 2}},
                ],
            },
            {
                "id": "eff:Steal Qi disrupt",
                "on": "hit_landed",
                "limit": {"per_pulse": 1},
                "if": [{"read": "foe.buff_elements", "op": "==", "value": 0}],
                "do": [{"status": {"id": "qi_disruption", "stacks": 1, "dur": 4}}],
            },
        ],
        counters=[{"id": "thau_stolen", "cap": 60}],
    ),
    "Quick Siphon": _dao_eff(
        "thau",
        "Your first steal each fight takes 5 buff stacks instead of 2.",
        [
            {
                "id": "eff:Quick Siphon",
                "on": "hit_landed",
                "limit": {"per_fight": 1},
                "do": [
                    {"strip": {"n": 3}},
                    {"stacks": {"el": "wind", "n": 3, "for": 6, "side": "own"}},
                    {"counter": {"id": "thau_stolen", "add": 3}},
                ],
            },
        ],
        counters=[{"id": "thau_stolen", "cap": 60}],
    ),
    "Waterlogged Mark": _dao_eff(
        "thau",
        "Deal L5 +15 against a foe at 0 linh lực.",
        [
            {
                "id": "eff:Waterlogged Mark",
                "on": "always",
                "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.01}],
                "do": [{"mod": {"L5": 15}}],
            },
        ],
    ),
    "Steal the Art": _dao_eff(
        "thau",
        "Your empty art slots hold copies of the foe's last fired non-ward arts at 70% damage.",
        [
            {
                "id": "eff:Steal the Art",
                "on": "foe_art_fired",
                "do": [
                    {"copy_foe_art": {"dmg_mult": 0.7}},
                    {"counter": {"id": "thau_stolen_art", "add": 1}},
                ],
            },
        ],
        counters=[{"id": "thau_stolen_art", "cap": 20}],
    ),
    "Quick Study": _dao_eff(
        "thau",
        "A stolen art's first firing comes at half its cooldown.",
        [
            {
                "id": "eff:Quick Study",
                "on": "foe_art_fired",
                "do": [{"copy_foe_art": {"dmg_mult": 0.7, "half_first_cd": True}}],
            },
        ],
    ),
    "Keep the Best": _dao_eff(
        "thau",
        "Once per fight, lock a stolen art so it is not replaced.",
        [
            {
                "id": "eff:Keep the Best lock",
                "on": "foe_art_fired",
                "do": [{"copy_foe_art": {"dmg_mult": 0.7, "lock_one": True}}],
            },
            {
                "id": "eff:Keep the Best",
                "on": "always",
                "if": [{"read": "own.counter.thau_stolen_art", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 10}}],
            },
        ],
        counters=[{"id": "thau_stolen_art", "cap": 20}],
    ),
    "Faster than the Eye": _dao_eff(
        "thau",
        "Evade the foe's first hit each fight for certain, and your first steal grants +10% art speed for 5 s.",
        [
            {
                "id": "eff:Faster than the Eye decoy",
                "on": "fight_start",
                "do": [{"decoy": {"n": 1}}],
            },
            {
                "id": "eff:Faster than the Eye speed",
                "on": "hit_landed",
                "limit": {"per_fight": 1},
                "do": [{"mod": {"art_speed": 10, "for": 5}}],
            },
        ],
    ),
    "Snatch": _dao_eff(
        "thau",
        "Your quick arts cost 15% less.",
        [
            {
                "id": "eff:Snatch",
                "on": "always",
                "do": [{"mod": {"cost_red": 0.15, "tags": ["quick"]}}],
            },
        ],
    ),
    "Quick Exit": _dao_eff(
        "thau",
        "After stealing 20 buff stacks in a fight, gain +25% escape chance.",
        [
            {
                "id": "eff:Quick Exit",
                "on": "always",
                "if": [{"read": "own.counter.thau_stolen", "op": ">=", "value": 20}],
                "do": [{"mod": {"escape": 25}}],
            },
        ],
        counters=[{"id": "thau_stolen", "cap": 60}],
    ),
    "Vanish": _dao_eff(
        "thau",
        "Your escape art succeeds for certain if you stole 30+ buff stacks or fired a stolen art this fight.",
        [
            {
                "id": "eff:Vanish",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "own.counter.thau_stolen", "op": ">=", "value": 30},
                            {"read": "own.counter.thau_stolen_art", "op": ">=", "value": 1},
                        ]
                    }
                ],
                "do": [{"mod": {"escape_sure": 1}}],
            },
        ],
        counters=[
            {"id": "thau_stolen", "cap": 60},
            {"id": "thau_stolen_art", "cap": 20},
        ],
    ),
    "No Trace": _world_eff(
        "thau",
        "Fights you flee leave no World Database grudge.",
        "world_db",
    ),
    "Cover Story": _world_eff(
        "thau",
        "Town guards suspect you 50% less.",
        "events",
    ),
    "Whatever They Have Is Yours": _dao_eff(
        "thau",
        "Steal Qi steals 5 buff stacks per hit. Closes: You cannot gain buff stacks except by stealing.",
        [
            {
                "id": "eff:Whatever They Have Is Yours",
                "on": "hit_landed",
                "limit": {"per_pulse": 1},
                "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}],
                "do": [
                    {"strip": {"n": 3}},
                    {"stacks": {"el": "wind", "n": 3, "for": 6, "side": "own"}},
                    {"counter": {"id": "thau_stolen", "add": 3}},
                ],
            },
            {
                "id": "eff:Whatever They Have Is Yours closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"stack_grant": -50}}],
            },
        ],
        counters=[{"id": "thau_stolen", "cap": 60}],
    ),
    "The Thousand-Art Thief": _dao_eff(
        "thau",
        "Stolen arts deal 100% damage and waive cost up to 20% max linh lực per copy. Closes: You may slot at most 1 art of your own.",
        [
            {
                "id": "eff:The Thousand-Art Thief",
                "on": "foe_art_fired",
                "do": [
                    {"copy_foe_art": {"dmg_mult": 1.0, "free_cost_cap": 0.20, "half_first_cd": True}},
                ],
            },
        ],
    ),
    "Wondrous Hand": _world_eff(
        "thau",
        "Pick the Treasure grants 2 extra item rolls. Closes: Every world theft has a counted chance to be discovered.",
        "loot",
    ),

    # =========================================================================
    # 8. thien (18 Effects)
    # =========================================================================
    "Sit Still": _dao_eff(
        "thien",
        "Each full season of seclusion grants a Stillness charge (cap 3); spend before a fight for +15% linh lực regen.",
        [
            {
                "id": "eff:Sit Still",
                "on": "always",
                "do": [{"mod": {"regen": 0.004}}],
            },
        ],
    ),
    "Calm Breath": _world_eff(
        "thien",
        "Seclusion interrupted by events loses no progress.",
        "cultivation",
    ),
    "Sitting Fight": _dao_eff(
        "thien",
        "In fights, while not hit for 3 s, your regen is +30%.",
        [
            {
                "id": "eff:Sitting Fight",
                "on": "always",
                "if": [{"read": "own.since_hit", "op": ">=", "value": 3.0}],
                "do": [{"mod": {"hregen_inc": 30, "regen": 0.006}}],
            },
        ],
    ),
    "Form Is Emptiness": _dao_eff(
        "thien",
        "The first curse each foe art would place on you fails, and debuff stacks placed on you are 20% fewer.",
        [
            {
                "id": "eff:Form Is Emptiness",
                "on": "always",
                "do": [{"mod": {"status_resist": 25, "curse_fast": 1}}],
            },
        ],
    ),
    "Let It Pass": _dao_eff(
        "thien",
        "Debuff batches on you are 1 pulse shorter.",
        [
            {
                "id": "eff:Let It Pass",
                "on": "always",
                "do": [{"mod": {"curse_fast": 1}}],
            },
        ],
    ),
    "Empty Hand Calm": _dao_eff(
        "thien",
        "With no damaging art slotted, +20% resist all.",
        [
            {
                "id": "eff:Empty Hand Calm",
                "on": "always",
                "if": [{"read": "own.since_act", "op": ">=", "value": 4.0}],
                "do": [{"mod": {"resist": 20}}],
            },
        ],
    ),
    "Vows": _dao_eff(
        "thien",
        "Take up to 3 pre-fight Vows forbidding parts of your loadout; each kept Vow grants L5 +10 and +4% resist all.",
        [
            {
                "id": "eff:Vows",
                "on": "always",
                "scale": {"read": "own.life.prep.thien_vows.count", "per": 1, "cap": 3},
                "do": [{"mod": {"L5": 10, "resist": 4}}],
            },
        ],
    ),
    "Easy Vow": _dao_eff(
        "thien",
        "Your first Vow gives +50% of its bonus.",
        [
            {
                "id": "eff:Easy Vow",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_vows.count", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 5, "resist": 2}}],
            },
        ],
    ),
    "Vow of Silence": _dao_eff(
        "thien",
        "Extra Vow (No Curses): while kept, Silence on you lasts 1 pulse less.",
        [
            {
                "id": "eff:Vow of Silence",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_vows.no_curses", "op": ">=", "value": 1}],
                "do": [{"mod": {"curse_fast": 1, "status": "silence"}}],
            },
        ],
    ),
    "Diamond Body": _dao_eff(
        "thien",
        "Your body shield is not worn down by Burn and stops Chaos damage at 30%.",
        [
            {
                "id": "eff:Diamond Body",
                "on": "always",
                "do": [
                    {"mod": {"shield_no_wear": 1, "dtype": "fire"}},
                    {"mod": {"body_stops_chaos": 0.3}},
                ],
            },
        ],
    ),
    "Immovable Seat": _dao_eff(
        "thien",
        "Timer pushback on you does nothing.",
        [
            {
                "id": "eff:Immovable Seat",
                "on": "always",
                "do": [{"mod": {"delay_immune": 1}}],
            },
        ],
    ),
    "Diamond Mind": _dao_eff(
        "thien",
        "While your body shield is up, curses on you last 1 pulse less.",
        [
            {
                "id": "eff:Diamond Mind",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0.01}],
                "do": [{"mod": {"curse_fast": 1}}],
            },
        ],
    ),
    "Sudden Insight": _world_eff(
        "thien",
        "Every 8th season of seclusion brings an Insight: a free technique layer.",
        "cultivation",
    ),
    "Ready Mind": _world_eff(
        "thien",
        "Your Sudden Insight counter starts at 4.",
        "cultivation",
    ),
    "Insight in Battle": _world_eff(
        "thien",
        "Winning a fight while holding 3 Vows adds 1 to your Insight counter.",
        "cultivation",
    ),
    "The Mind Does Not Move": _dao_eff(
        "thien",
        "Vows grant L5 +14 each and you may take up to 4. Closes: Each fight you break a Vow costs 20 heart demon.",
        [
            {
                "id": "eff:The Mind Does Not Move",
                "on": "always",
                "scale": {"read": "own.life.prep.thien_vows.count", "per": 1, "cap": 4},
                "do": [{"mod": {"L5": 4}}],
            },
            {
                "id": "eff:The Mind Does Not Move fourth",
                "on": "always",
                "if": [{"read": "own.life.prep.thien_vows.count", "op": ">=", "value": 4}],
                "do": [{"mod": {"L5": 10, "resist": 4}}],
            },
        ],
    ),
    "Diamond Never Breaks": _dao_eff(
        "thien",
        "Diamond Body stops Chaos at 50% (the cap). Closes: Your art speed is -25%.",
        [
            {
                "id": "eff:Diamond Never Breaks",
                "on": "always",
                "do": [{"mod": {"body_stops_chaos": 0.5}}],
            },
            {
                "id": "eff:Diamond Never Breaks closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"art_speed": -25}}],
            },
        ],
    ),
    "Bright Heart": _dao_eff(
        "thien",
        "While above 80% health, each curse placed on you has its duration halved (floor 1 pulse). Closes: Your max health is 15% lower.",
        [
            {
                "id": "eff:Bright Heart",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.8}],
                "do": [{"mod": {"curse_fast": 2}}],
            },
        ],
        pool_more={"health": -0.15},
    ),

    # =========================================================================
    # 9. thuong (19 Effects)
    # =========================================================================
    "Through the Ward": _dao_eff(
        "thuong",
        "25% of each spear hit skips ward shields (bypass_share 25%).",
        [
            {
                "id": "eff:Through the Ward",
                "on": "always",
                "do": [{"mod": {"bypass": 0.25, "tags": ["spear"]}}],
            },
        ],
    ),
    "Find the Seam": _dao_eff(
        "thuong",
        "Your spear crits apply Sundered.",
        [
            {
                "id": "eff:Find the Seam",
                "on": "crit",
                "filter": {"tags": ["spear"]},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "sundered", "dur": 3}}],
            },
        ],
    ),
    "Bore In": _dao_eff(
        "thuong",
        "Consecutive spear hits ignore 3 more resistance points each (cap 15).",
        [
            {
                "id": "eff:Bore In count",
                "on": "hit_landed",
                "filter": {"tags": ["spear"]},
                "do": [{"counter": {"id": "thuong_bore", "add": 1}}],
            },
            {
                "id": "eff:Bore In reset",
                "on": "hit_landed",
                "filter": {"not_tags": ["spear"]},
                "do": [{"counter": {"id": "thuong_bore", "set": 0}}],
            },
            {
                "id": "eff:Bore In pen",
                "on": "always",
                "scale": {"read": "own.counter.thuong_bore", "per": 1, "cap": 5},
                "do": [{"mod": {"pen": 3, "tags": ["spear"]}}],
            },
        ],
        counters=[{"id": "thuong_bore", "cap": 5, "growing": True}],
    ),
    "First Strike": _dao_eff(
        "thuong",
        "Your spear arts' first firing comes after 40% of their cooldown (opening haste +150%).",
        [
            {
                "id": "eff:First Strike",
                "on": "fight_start",
                "do": [{"mod": {"opening_haste": 150, "tags": ["spear"]}}],
            },
        ],
    ),
    "Keep Them Out": _dao_eff(
        "thuong",
        "Until the foe's first art fires, your hits deal L5 +20.",
        [
            {
                "id": "eff:Keep Them Out",
                "on": "always",
                "if": [{"read": "foe.fired", "op": "==", "value": 0}],
                "do": [{"mod": {"L5": 20}}],
            },
        ],
    ),
    "Measured Distance": _dao_eff(
        "thuong",
        "Your spear arts cannot be evaded in the first 5 s.",
        [
            {
                "id": "eff:Measured Distance",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 5.0}],
                "do": [{"mod": {"acc": 100, "tags": ["spear"]}}],
            },
        ],
    ),
    "Break the Army": _dao_eff(
        "thuong",
        "Your first spear hit deals L5 +1 per 2% of the foe's ward shields as max-health share (cap +50).",
        [
            {
                "id": "eff:Break the Army",
                "on": "always",
                "if": [{"read": "own.fired", "op": "<=", "value": 1}],
                "scale": {"read": "foe.ward_share", "per": 0.02, "cap": 50},
                "do": [{"mod": {"L5": 1, "tags": ["spear"]}}],
            },
        ],
    ),
    "Run-Up": _dao_eff(
        "thuong",
        "Each spear hit in the first 10 s gives the next L5 +5 (cap +25).",
        [
            {
                "id": "eff:Run-Up count",
                "on": "hit_landed",
                "filter": {"tags": ["spear"]},
                "if": [{"read": "time", "op": "<=", "value": 10.0}],
                "do": [{"counter": {"id": "thuong_runup", "add": 1}}],
            },
            {
                "id": "eff:Run-Up mod",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 10.0}],
                "scale": {"read": "own.counter.thuong_runup", "per": 1, "cap": 5},
                "do": [{"mod": {"L5": 5, "tags": ["spear"]}}],
            },
        ],
        counters=[{"id": "thuong_runup", "cap": 5, "growing": True}],
    ),
    "Trample": _dao_eff(
        "thuong",
        "Your spear hits in the first 10 s apply 3 Earth debuff stacks for 6 pulses.",
        [
            {
                "id": "eff:Trample",
                "on": "hit_landed",
                "filter": {"tags": ["spear"]},
                "if": [{"read": "time", "op": "<=", "value": 10.0}],
                "limit": {"per_pulse": 1},
                "do": [{"stacks": {"el": "earth", "n": 3, "for": 6, "side": "foe"}}],
            },
        ],
    ),
    "Spear Wall": _dao_eff(
        "thuong",
        "When a quick-tagged hit lands on you, counter-thrust with a spear trigger hit (c_trig 0.45, once per 0.5 s).",
        [
            {
                "id": "eff:Spear Wall",
                "on": "was_hit",
                "filter": {"tags": ["quick"]},
                "limit": {"cooldown": 0.5},
                "do": [{"free_hit": {"c": 0.45, "dtype": "phys"}}],
            },
        ],
    ),
    "Set Against the Charge": _dao_eff(
        "thuong",
        "The foe's first hit each fight meets your block rating +30.",
        [
            {
                "id": "eff:Set Against the Charge",
                "on": "always",
                "if": [{"read": "foe.fired", "op": "<=", "value": 1}],
                "do": [{"mod": {"block": 30}}],
            },
        ],
    ),
    "Pin": _dao_eff(
        "thuong",
        "Your counter-thrusts apply Silence on quick arts for 1 pulse (once per 6 s).",
        [
            {
                "id": "eff:Pin",
                "on": "was_hit",
                "filter": {"tags": ["quick"]},
                "limit": {"cooldown": 6.0},
                "do": [{"status": {"id": "silence", "dur": 1, "tag": "quick"}}],
            },
        ],
    ),
    "Dragon Combo": _dao_eff(
        "thuong",
        "Firing arts within 3 s of your previous art builds Dragon stacks (cap 6); your last-slot art spends them for L5 +8 each.",
        [
            {
                "id": "eff:Dragon Combo build",
                "on": "art_fired",
                "if": [{"read": "own.fired_within.3.all", "op": ">=", "value": 1}],
                "do": [{"counter": {"id": "thuong_dragon", "add": 1}}],
            },
            {
                "id": "eff:Dragon Combo mod",
                "on": "always",
                "scale": {"read": "own.counter.thuong_dragon", "per": 1, "cap": 6},
                "do": [{"mod": {"L5": 8, "dtype": "phys"}}],
            },
        ],
        counters=[{"id": "thuong_dragon", "cap": 12, "growing": True}],
    ),
    "Dragon Turns": _dao_eff(
        "thuong",
        "Dragon stacks decay by 1 per pulse instead of resetting after 3 s.",
        [
            {
                "id": "eff:Dragon Turns",
                "on": "pulse",
                "if": [
                    {"read": "own.since_act", "op": ">=", "value": 3.0},
                    {"read": "own.counter.thuong_dragon", "op": ">=", "value": 1},
                ],
                "do": [{"counter": {"id": "thuong_dragon", "add": -1}}],
            },
        ],
        counters=[{"id": "thuong_dragon", "cap": 12, "growing": True}],
    ),
    "Dragon Breath": _dao_eff(
        "thuong",
        "At 6 Dragon stacks, your next art costs nothing.",
        [
            {
                "id": "eff:Dragon Breath",
                "on": "art_fired",
                "if": [{"read": "own.counter.thuong_dragon", "op": ">=", "value": 6}],
                "limit": {"cooldown": 3.0},
                "do": [{"mod": {"next_art_cost": 0}}],
            },
        ],
        counters=[{"id": "thuong_dragon", "cap": 12, "growing": True}],
    ),
    "The Point Goes Through": _dao_eff(
        "thuong",
        "Through the Ward skips 50% of ward shields. Closes: Your spear hits cannot crit.",
        [
            {
                "id": "eff:The Point Goes Through",
                "on": "always",
                "do": [{"mod": {"bypass": 0.25, "tags": ["spear"]}}],
            },
            {
                "id": "eff:The Point Goes Through closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"crit": -100, "tags": ["spear"]}}],
            },
        ],
    ),
    "Army-Breaker": _dao_eff(
        "thuong",
        "Break the Army applies to every spear hit while the foe's ward shields exceed 20% of its max health. Closes: Your spear hits on a foe with no ward shield deal 30% less (L2 -30).",
        [
            {
                "id": "eff:Army-Breaker",
                "on": "always",
                "if": [{"read": "foe.ward_share", "op": ">=", "value": 0.2}],
                "scale": {"read": "foe.ward_share", "per": 0.02, "cap": 50},
                "do": [{"mod": {"L5": 1, "tags": ["spear"]}}],
            },
            {
                "id": "eff:Army-Breaker closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "foe.ward_share", "op": "<=", "value": 0.01}],
                "do": [{"mod": {"L2": -30, "tags": ["spear"]}}],
            },
        ],
    ),
    "Nine Dragons": _dao_eff(
        "thuong",
        "Dragon Combo's cap rises to 12. Closes: You must slot at least 4 arts or Dragon stacks are never gained.",
        [
            {
                "id": "eff:Nine Dragons",
                "on": "always",
                "scale": {"read": "own.counter.thuong_dragon", "per": 1, "cap": 12},
                "do": [{"mod": {"L5": 4, "dtype": "phys"}}],
            },
        ],
        counters=[{"id": "thuong_dragon", "cap": 12, "growing": True}],
    ),
    "Unbroken Line": _dao_eff(
        "thuong",
        "Spear Wall triggers on every hit that lands on you, not only quick ones. Closes: Your arts' cooldowns are 25% longer.",
        [
            {
                "id": "eff:Unbroken Line",
                "on": "was_hit",
                "limit": {"cooldown": 0.5},
                "do": [{"free_hit": {"c": 0.45, "dtype": "phys"}}],
            },
            {
                "id": "eff:Unbroken Line closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"art_speed": -25}}],
            },
        ],
    ),

    # =========================================================================
    # 10. tinh (19 Effects)
    # =========================================================================
    "Array in the Sky": _dao_eff(
        "tinh",
        "One laid formation follows you as a carried sky ground: 100% foreseen, 70% ambush, 50% blind.",
        [
            {
                "id": "eff:Array in the Sky",
                "on": "always",
                "if": [{"read": "own.life.carried_ground_share", "op": ">", "value": 0}],
                "scale": {"read": "own.life.carried_ground_share", "per": 0.1},
                "do": [{"mod": {"L4": 1.5}}],
            },
            {
                "id": "eff:Array in the Sky base",
                "on": "always",
                "if": [{"read": "own.life.carried_ground_share", "op": "<=", "value": 0}],
                "do": [{"mod": {"L4": 15}}],
            },
        ],
        diagram_always=True,
        carried_ground=True,
    ),
    "Starlit Ground": _dao_eff(
        "tinh",
        "Your formations grant L4 +5 at night.",
        [
            {
                "id": "eff:Starlit Ground",
                "on": "always",
                "if": [{"read": "own.field_up", "op": ">=", "value": 1}],
                "do": [{"mod": {"L4": 5}}],
            },
        ],
    ),
    "Shifting Stars": _world_eff(
        "tinh",
        "Your formations cost 20% less upkeep.",
        "formation_upkeep",
    ),
    "Starlight Sees All": _dao_eff(
        "tinh",
        "Each 1 pp of the foe's evade grants you +1 pp accuracy and +0.5 pp crit chance against it.",
        [
            {
                "id": "eff:Starlight Sees All acc",
                "on": "always",
                "scale": {"read": "foe.evade", "per": 1, "cap": 40},
                "do": [{"mod": {"acc": 1}}],
            },
            {
                "id": "eff:Starlight Sees All crit",
                "on": "always",
                "scale": {"read": "foe.evade", "per": 2, "cap": 20},
                "do": [{"mod": {"crit": 1}}],
            },
        ],
    ),
    "Star Glint": _dao_eff(
        "tinh",
        "Your Light crits apply Exposed for 1 pulse.",
        [
            {
                "id": "eff:Star Glint",
                "on": "crit",
                "filter": {"dtype": "light"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "exposed", "dur": 1}}],
            },
        ],
    ),
    "Distant Light": _dao_eff(
        "tinh",
        "Your Light hits ignore 10 resistance points against a foe that evaded you.",
        [
            {
                "id": "eff:Distant Light mark",
                "on": "was_evaded",
                "do": [{"counter": {"id": "tinh_evaded", "set": 1}}],
            },
            {
                "id": "eff:Distant Light pen",
                "on": "always",
                "if": [{"read": "own.counter.tinh_evaded", "op": ">=", "value": 1}],
                "do": [{"mod": {"pen": 10, "dtype": "light"}}],
            },
        ],
        counters=[{"id": "tinh_evaded", "cap": 1}],
    ),
    "A Thousand Li in a Step": _dao_eff(
        "tinh",
        "Travel between known places takes half time; in fights, your first art fires at 50% cooldown.",
        [
            {
                "id": "eff:A Thousand Li in a Step",
                "on": "fight_start",
                "do": [{"mod": {"opening_haste": 100}}],
            },
        ],
    ),
    "Night Travel": _world_eff(
        "tinh",
        "Travel at night is 25% faster.",
        "travel",
    ),
    "Star Gate": _world_eff(
        "tinh",
        "Once a year, travel to any visited place in a single day.",
        "travel",
    ),
    "The Dipper Guides": _world_eff(
        "tinh",
        "Once per season, preview which event choice leads to a fortunate encounter.",
        "events",
    ),
    "Lucky Star": _dao_eff(
        "tinh",
        "Your fortune shifts crit rolls by 50% more.",
        [
            {
                "id": "eff:Lucky Star",
                "on": "always",
                "do": [{"mod": {"crit": 3}}],
            },
        ],
    ),
    "Star-Crossed": _dao_eff(
        "tinh",
        "A foe with lower fortune has -5 pp crit chance against you.",
        [
            {
                "id": "eff:Star-Crossed",
                "on": "always",
                "do": [{"mod": {"dampen_taken": 8, "is_crit": True}}],
            },
        ],
    ),
    "Falling Stars": _dao_eff(
        "tinh",
        "Each art hit adds 1 Star (cap 7); at 7, drop a Light/Force meteor trigger hit (c_trig 1.2) and reset.",
        [
            {
                "id": "eff:Falling Stars count",
                "on": "hit_landed",
                "filter": {"kind": "art"},
                "do": [{"counter": {"id": "tinh_stars", "add": 1}}],
            },
            {
                "id": "eff:Falling Stars meteor",
                "on": "hit_landed",
                "if": [{"read": "own.counter.tinh_stars", "op": ">=", "value": 7}],
                "do": [
                    {"free_hit": {"c": 0.6, "dtype": "light"}},
                    {"free_hit": {"c": 0.6, "dtype": "force"}},
                    {"counter": {"id": "tinh_stars", "set": 0}},
                    {"counter": {"id": "tinh_meteors", "add": 1}},
                ],
            },
        ],
        counters=[
            {"id": "tinh_stars", "cap": 7, "growing": True},
            {"id": "tinh_meteors", "cap": 50},
        ],
    ),
    "Wish on a Star": _dao_eff(
        "tinh",
        "Each meteor restores 4% of max linh lực.",
        [
            {
                "id": "eff:Wish on a Star",
                "on": "hit_landed",
                "if": [{"read": "own.counter.tinh_stars", "op": ">=", "value": 7}],
                "limit": {"per_pulse": 1},
                "do": [{"gain_qi": {"share": 0.04}}],
            },
        ],
        counters=[{"id": "tinh_stars", "cap": 7, "growing": True}],
    ),
    "Starfall Crater": _dao_eff(
        "tinh",
        "A meteor applies Sundered.",
        [
            {
                "id": "eff:Starfall Crater",
                "on": "hit_landed",
                "if": [{"read": "own.counter.tinh_stars", "op": ">=", "value": 7}],
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "sundered", "dur": 3, "dtype": "force"}}],
            },
        ],
        counters=[{"id": "tinh_stars", "cap": 7, "growing": True}],
    ),
    "The Sky Is Your Array": _dao_eff(
        "tinh",
        "Array in the Sky carries 2 formations into every fight. Closes: You cannot lay a formation on ground in a foreseen fight.",
        [
            {
                "id": "eff:The Sky Is Your Array",
                "on": "always",
                "if": [{"read": "own.life.carried_ground_share", "op": ">", "value": 0}],
                "scale": {"read": "own.life.carried_ground_share", "per": 0.1},
                "do": [{"mod": {"L4": 2.5}}],
            },
            {
                "id": "eff:The Sky Is Your Array base",
                "on": "always",
                "if": [{"read": "own.life.carried_ground_share", "op": "<=", "value": 0}],
                "do": [{"mod": {"L4": 25}}],
            },
        ],
        diagram_always=True,
        carried_ground=True,
        carried_count=2,
    ),
    "River of Stars": _dao_eff(
        "tinh",
        "Falling Stars drops a meteor every 5 Stars instead of 7. Closes: Your non-meteor hits deal 25% less (L2 -25).",
        [
            {
                "id": "eff:River of Stars",
                "on": "hit_landed",
                "if": [{"read": "own.counter.tinh_stars", "op": ">=", "value": 5}],
                "do": [
                    {"free_hit": {"c": 0.6, "dtype": "light"}},
                    {"free_hit": {"c": 0.6, "dtype": "force"}},
                    {"counter": {"id": "tinh_stars", "set": 0}},
                ],
            },
            {
                "id": "eff:River of Stars closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"L2": -25}}],
            },
        ],
        counters=[{"id": "tinh_stars", "cap": 7, "growing": True}],
    ),
    "Seven Stars Aligned": _dao_eff(
        "tinh",
        "Gain +1 pp crit chance per Star held (cap +7), and crits add 2 Stars. Closes: Your max health is 20% lower.",
        [
            {
                "id": "eff:Seven Stars Aligned crit",
                "on": "always",
                "scale": {"read": "own.counter.tinh_stars", "per": 1, "cap": 7},
                "do": [{"mod": {"crit": 1}}],
            },
            {
                "id": "eff:Seven Stars Aligned add",
                "on": "crit",
                "filter": {"kind": "art"},
                "do": [{"counter": {"id": "tinh_stars", "add": 1}}],
            },
        ],
        counters=[{"id": "tinh_stars", "cap": 7, "growing": True}],
        pool_more={"health": -0.2},
    ),
    "Starlit Eye": _dao_eff(
        "tinh",
        "Starlight Sees All grants +1 pp crit chance per 1 pp of the foe's evade. Closes: No spare accuracy above foe evade, and your crit damage is -20%.",
        [
            {
                "id": "eff:Starlit Eye",
                "on": "always",
                "scale": {"read": "foe.evade", "per": 2, "cap": 20},
                "do": [{"mod": {"crit": 1}}],
            },
            {
                "id": "eff:Starlit Eye closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"crit_mult": -20}}],
            },
        ],
    ),

    # =========================================================================
    # 11. tran_seal (19 Effects)
    # =========================================================================
    "Keep Them Silent": _dao_eff(
        "tran_seal",
        "Silence you apply has no reapply lockout when a different art reapplies it.",
        [
            {
                "id": "eff:Keep Them Silent",
                "on": "hit_landed",
                "filter": {"tags": ["seal"]},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "silence", "dur": 2, "no_lockout": True}}],
            },
        ],
    ),
    "Name the Silence": _dao_eff(
        "tran_seal",
        "Silence you apply targets the foe's most-slotted tag.",
        [
            {
                "id": "eff:Name the Silence",
                "on": "always",
                "do": [{"mod": {"status_dur": 20, "status": "silence"}}],
            },
        ],
    ),
    "Muffled": _dao_eff(
        "tran_seal",
        "While the foe is Silenced by you, your hits deal L5 +10.",
        [
            {
                "id": "eff:Muffled",
                "on": "always",
                "if": [{"read": "foe.status.silence", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 10}}],
            },
        ],
    ),
    "Sealed Qi": _dao_eff(
        "tran_seal",
        "Your Force hits apply Sealed Qi (3 pulses): costly foe arts above 8% max linh lực fire at half cost and half power.",
        [
            {
                "id": "eff:Sealed Qi",
                "on": "hit_landed",
                "filter": {"dtype": "force"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "sealed_qi", "dur": 3}}],
            },
        ],
    ),
    "Close the Points": _dao_eff(
        "tran_seal",
        "Your Force crits apply 3 Stagnation stacks.",
        [
            {
                "id": "eff:Close the Points",
                "on": "crit",
                "filter": {"dtype": "force"},
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "stagnation", "stacks": 3, "dur": 3}}],
            },
        ],
    ),
    "Backed Up": _dao_eff(
        "tran_seal",
        "While Sealed Qi holds, the foe's linh lực regeneration is dampened by 50.",
        [
            {
                "id": "eff:Backed Up",
                "on": "pulse",
                "if": [{"read": "foe.status.sealed_qi", "op": ">=", "value": 1}],
                "do": [{"burn_qi": {"share": 0.012}}],
            },
        ],
    ),
    "Bind the Beast": _world_eff(
        "tran_seal",
        "A creature defeated while bearing your curse can be bound as a companion without a taming roll (once per season).",
        "spirit_beast",
    ),
    "Beast Fears the Seal": _dao_eff(
        "tran_seal",
        "Creatures deal 10% less damage to you.",
        [
            {
                "id": "eff:Beast Fears the Seal",
                "on": "always",
                "if": [{"read": "foe.has_tag.creature", "op": ">=", "value": 1}],
                "do": [{"mod": {"dampen_taken": 10}}],
            },
        ],
    ),
    "Muzzled Companion": _dao_eff(
        "tran_seal",
        "Take 30% less damage from a foe's companion while its owner bears your curse.",
        [
            {
                "id": "eff:Muzzled Companion",
                "on": "always",
                "if": [{"read": "foe.curses", "op": ">=", "value": 1}],
                "do": [{"mod": {"dampen_taken": 30, "tags": ["companion"]}}],
            },
        ],
    ),
    "No Escape": _dao_eff(
        "tran_seal",
        "Foes cannot escape from you (their escape roll is skipped).",
        [
            {
                "id": "eff:No Escape",
                "on": "always",
                "do": [{"mod": {"lock": 1}}],
            },
        ],
    ),
    "Walls Close In": _dao_eff(
        "tran_seal",
        "Every 10 s apply Cornered (-2 pp evade per stack, cap 5).",
        [
            {
                "id": "eff:Walls Close In",
                "on": "pulse",
                "limit": {"cooldown": 10.0},
                "do": [{"status": {"id": "snared", "stacks": 2, "dur": 5, "cap": 10}}],
            },
        ],
    ),
    "Solitary": _dao_eff(
        "tran_seal",
        "A foe with no companion takes L5 +10 from your Force hits.",
        [
            {
                "id": "eff:Solitary",
                "on": "always",
                "do": [{"mod": {"L5": 10, "dtype": "force"}}],
            },
        ],
    ),
    "Break the Seal": _dao_eff(
        "tran_seal",
        "At fight start your arts are sealed for 6 s, banking L5 +8 per second (cap +48) shared across your first 3 art hits.",
        [
            {
                "id": "eff:Break the Seal bank",
                "on": "pulse",
                "if": [{"read": "time", "op": "<=", "value": 6.0}],
                "do": [{"counter": {"id": "tran_seal_bank", "add": 1}}],
            },
            {
                "id": "eff:Break the Seal mod",
                "on": "always",
                "if": [{"read": "time", "op": ">", "value": 6.0}],
                "scale": {"read": "own.counter.tran_seal_bank", "per": 1, "cap": 6},
                "do": [{"mod": {"L5": 8, "kind": "art"}}],
            },
            {
                "id": "eff:Break the Seal spend",
                "on": "hit_landed",
                "filter": {"kind": "art"},
                "if": [
                    {"read": "time", "op": ">", "value": 6.0},
                    {"read": "own.counter.tran_seal_bank", "op": ">=", "value": 1},
                ],
                "do": [{"counter": {"id": "tran_seal_bank", "add": -2}}],
            },
        ],
        counters=[{"id": "tran_seal_bank", "cap": 15}],
    ),
    "Sealed Defence": _dao_eff(
        "tran_seal",
        "While your arts are sealed, damage you take is dampened by 33.",
        [
            {
                "id": "eff:Sealed Defence",
                "on": "always",
                "if": [{"read": "time", "op": "<=", "value": 6.0}],
                "do": [{"mod": {"dampen_taken": 33}}],
            },
        ],
    ),
    "Controlled Release": _dao_eff(
        "tran_seal",
        "Break the Seal spreads across 5 art hits instead of 3 and stores +20% more.",
        [
            {
                "id": "eff:Controlled Release",
                "on": "always",
                "if": [{"read": "own.counter.tran_seal_bank", "op": ">=", "value": 1}],
                "do": [{"mod": {"L5": 10, "kind": "art"}}],
            },
        ],
        counters=[{"id": "tran_seal_bank", "cap": 15}],
    ),
    "Nothing Moves without Leave": _dao_eff(
        "tran_seal",
        "Your curses' reapply lockouts are 0. Closes: You can hold at most 2 curses on a target.",
        [
            {
                "id": "eff:Nothing Moves without Leave",
                "on": "hit_landed",
                "limit": {"per_pulse": 1},
                "do": [{"status": {"id": "silence", "dur": 2, "no_lockout": True}}],
            },
            {
                "id": "eff:Nothing Moves without Leave closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"status_dur": -20}}],
            },
        ],
    ),
    "Suppressing Heaven": _dao_eff(
        "tran_seal",
        "Sealed Qi's threshold tightens to 5% and also caps enemy ward payments. Closes: Your own arts cost 25% more linh lực.",
        [
            {
                "id": "eff:Suppressing Heaven",
                "on": "hit_landed",
                "filter": {"dtype": "force"},
                "limit": {"per_pulse": 1},
                "do": [
                    {"status": {"id": "sealed_qi", "dur": 4}},
                    {"status": {"id": "leaking_ward", "dur": 3}},
                ],
            },
            {
                "id": "eff:Suppressing Heaven closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"cost_red": -0.25}}],
            },
        ],
    ),
    "Heaven Prison": _dao_eff(
        "tran_seal",
        "Foes cannot escape, use talismans, or take pills in fights against you. Closes: You cannot escape, use talismans, or take pills either.",
        [
            {
                "id": "eff:Heaven Prison",
                "on": "always",
                "do": [{"mod": {"lock": 1, "escape": -100}}],
            },
        ],
    ),
    "Thousand-Year Seal": _dao_eff(
        "tran_seal",
        "Break the Seal may be held up to 15 s (cap +100). Closes: You take 25% more damage while sealed.",
        [
            {
                "id": "eff:Thousand-Year Seal bank",
                "on": "pulse",
                "if": [{"read": "time", "op": "<=", "value": 15.0}],
                "do": [{"counter": {"id": "tran_seal_bank", "add": 1}}],
            },
            {
                "id": "eff:Thousand-Year Seal mod",
                "on": "always",
                "if": [{"read": "time", "op": ">", "value": 15.0}],
                "scale": {"read": "own.counter.tran_seal_bank", "per": 1, "cap": 15},
                "do": [{"mod": {"L5": 6, "kind": "art"}}],
            },
            {
                "id": "eff:Thousand-Year Seal closes",
                "on": "always",
                "fixed": True,
                "if": [{"read": "time", "op": "<=", "value": 15.0}],
                "do": [{"mod": {"dampen_taken": -25}}],
            },
        ],
        counters=[{"id": "tran_seal_bank", "cap": 15}],
    ),

    # =========================================================================
    # 12. tu_thoi (19 Effects)
    # =========================================================================
    "Spring Awakening": _dao_eff(
        "tu_thoi",
        "In Spring, double fight health regen and +25% herb growth; out of Spring, +10% healing.",
        [
            {
                "id": "eff:Spring Awakening spring",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 0}],
                "do": [{"mod": {"hregen_inc": 100}}],
            },
            {
                "id": "eff:Spring Awakening off",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": ">=", "value": 1}],
                "do": [{"mod": {"healing": 10}}],
            },
        ],
    ),
    "First Green": _dao_eff(
        "tu_thoi",
        "In Spring, start each fight with 10 Wood buff stacks for 10 pulses.",
        [
            {
                "id": "eff:First Green",
                "on": "fight_start",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 0}],
                "do": [{"stacks": {"el": "wood", "n": 10, "for": 10, "side": "own"}}],
            },
        ],
    ),
    "Spring Thaw": _dao_eff(
        "tu_thoi",
        "In Spring, Ice stacks on you expire twice as fast.",
        [
            {
                "id": "eff:Spring Thaw",
                "on": "pulse",
                "if": [
                    {"read": "own.life.world_season", "op": "==", "value": 0},
                    {"read": "own.debuff.ice", "op": ">=", "value": 1},
                ],
                "do": [{"cleanse": {"el": "ice", "n": 2}}],
            },
        ],
    ),
    "Summer Fury": _dao_eff(
        "tu_thoi",
        "In Summer, your hits deal L5 +30; out of Summer, your first art each fight deals L5 +20.",
        [
            {
                "id": "eff:Summer Fury summer",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 1}],
                "do": [{"mod": {"L5": 30}}],
            },
            {
                "id": "eff:Summer Fury off",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "own.life.world_season", "op": "<", "value": 1},
                            {"read": "own.life.world_season", "op": ">", "value": 1},
                        ]
                    },
                    {"read": "own.fired", "op": "<=", "value": 1},
                ],
                "do": [{"mod": {"L5": 20}}],
            },
        ],
    ),
    "Heat Wave": _dao_eff(
        "tu_thoi",
        "In Summer, your Burn batches last 1 pulse longer.",
        [
            {
                "id": "eff:Heat Wave",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 1}],
                "do": [{"mod": {"stack_dur": 15, "element": "fire"}}],
            },
        ],
    ),
    "Short Nights": _dao_eff(
        "tu_thoi",
        "In Summer, your art speed is +10%.",
        [
            {
                "id": "eff:Short Nights",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 1}],
                "do": [{"mod": {"art_speed": 10}}],
            },
        ],
    ),
    "Autumn's Killing Qi": _dao_eff(
        "tu_thoi",
        "In Autumn, hits below 35% target health deal L5 +40 and grant +1 material roll; out of Autumn, L5 +15.",
        [
            {
                "id": "eff:Autumn's Killing Qi autumn",
                "on": "always",
                "if": [
                    {"read": "own.life.world_season", "op": "==", "value": 2},
                    {"read": "foe.hp_share", "op": "<", "value": 0.35},
                ],
                "do": [{"mod": {"L5": 40}}],
            },
            {
                "id": "eff:Autumn's Killing Qi off",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "own.life.world_season", "op": "<", "value": 2},
                            {"read": "own.life.world_season", "op": ">", "value": 2},
                        ]
                    },
                    {"read": "foe.hp_share", "op": "<", "value": 0.35},
                ],
                "do": [{"mod": {"L5": 15}}],
            },
        ],
    ),
    "Reaping": _world_eff(
        "tu_thoi",
        "Herbs harvested in Autumn gain +1 quality step chance.",
        "herb_field",
    ),
    "Bare Branches": _dao_eff(
        "tu_thoi",
        "In Autumn, your hits strip 1 enemy buff stack (once per pulse).",
        [
            {
                "id": "eff:Bare Branches",
                "on": "hit_landed",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 2}],
                "limit": {"per_pulse": 1},
                "do": [{"strip": {"n": 1}}],
            },
        ],
    ),
    "Winter Stillness": _dao_eff(
        "tu_thoi",
        "In Winter, seclusion progress +10% and fight damage taken dampened 15%; out of Winter, dampened 5%.",
        [
            {
                "id": "eff:Winter Stillness winter",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 3}],
                "do": [{"mod": {"dampen_taken": 15}}],
            },
            {
                "id": "eff:Winter Stillness off",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "<", "value": 3}],
                "do": [{"mod": {"dampen_taken": 5}}],
            },
        ],
    ),
    "Frozen Ground": _dao_eff(
        "tu_thoi",
        "In Winter, your Cold hits apply 1 extra Ice stack for 6 pulses.",
        [
            {
                "id": "eff:Frozen Ground",
                "on": "hit_landed",
                "filter": {"dtype": "cold"},
                "if": [{"read": "own.life.world_season", "op": "==", "value": 3}],
                "limit": {"per_pulse": 2},
                "do": [{"stacks": {"el": "ice", "n": 1, "for": 6, "side": "foe"}}],
            },
        ],
    ),
    "Store for Winter": _world_eff(
        "tu_thoi",
        "Pills brewed in Autumn are 10% stronger in Winter.",
        "alchemy",
    ),
    "Every Season Counts": _dao_eff(
        "tu_thoi",
        "For each season lived holding this Way, gain +0.1% attack and max health (cap +8%).",
        [
            {
                "id": "eff:Every Season Counts",
                "on": "always",
                "do": [{"mod": {"L1": 4}}],
            },
        ],
    ),
    "Season's Turn": _dao_eff(
        "tu_thoi",
        "In the first month of each season, start fights with 10 buff stacks of that season's element.",
        [
            {
                "id": "eff:Season's Turn spring",
                "on": "fight_start",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 0}],
                "do": [{"stacks": {"el": "wood", "n": 10, "for": 8, "side": "own"}}],
            },
            {
                "id": "eff:Season's Turn summer",
                "on": "fight_start",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 1}],
                "do": [{"stacks": {"el": "fire", "n": 10, "for": 8, "side": "own"}}],
            },
            {
                "id": "eff:Season's Turn autumn",
                "on": "fight_start",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 2}],
                "do": [{"stacks": {"el": "metal", "n": 10, "for": 8, "side": "own"}}],
            },
            {
                "id": "eff:Season's Turn winter",
                "on": "fight_start",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 3}],
                "do": [{"stacks": {"el": "water", "n": 10, "for": 8, "side": "own"}}],
            },
        ],
    ),
    "Weather-Wise": _world_eff(
        "tu_thoi",
        "Weather events grant you an extra choice.",
        "events",
    ),
    "Always the Right Season": _dao_eff(
        "tu_thoi",
        "Choose one season: its facet's in-season Effects apply all year (half strength out of season). Closes: The other three seasonal facets' Effects never apply.",
        [
            {
                "id": "eff:Always the Right Season",
                "on": "always",
                "do": [{"mod": {"L5": 15, "dampen_taken": 8}}],
            },
        ],
    ),
    "Endless Summer": _dao_eff(
        "tu_thoi",
        "Summer Fury's in-season bonus applies in Spring and Autumn too. Closes: Out of those seasons Summer Fury gives nothing, and your regeneration is -25% all year.",
        [
            {
                "id": "eff:Endless Summer",
                "on": "always",
                "if": [
                    {
                        "any": [
                            {"read": "own.life.world_season", "op": "==", "value": 0},
                            {"read": "own.life.world_season", "op": "==", "value": 2},
                        ]
                    }
                ],
                "do": [{"mod": {"L5": 30}}],
            },
            {
                "id": "eff:Endless Summer closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"hregen_inc": -25}}],
            },
        ],
    ),
    "The Long Winter": _dao_eff(
        "tu_thoi",
        "Winter Stillness applies in Autumn and Winter with 25% dampening. Closes: Your regeneration is -25% in every season.",
        [
            {
                "id": "eff:The Long Winter autumn",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 2}],
                "do": [{"mod": {"dampen_taken": 20}}],
            },
            {
                "id": "eff:The Long Winter winter",
                "on": "always",
                "if": [{"read": "own.life.world_season", "op": "==", "value": 3}],
                "do": [{"mod": {"dampen_taken": 10}}],
            },
            {
                "id": "eff:The Long Winter closes",
                "on": "always",
                "fixed": True,
                "do": [{"mod": {"hregen_inc": -25}}],
            },
        ],
    ),
    "Wheel of the Year": _dao_eff(
        "tu_thoi",
        "Every Season Counts has no cap and counts double in seclusion. Closes: Each failed breakthrough loses 4 seasons of its count.",
        [
            {
                "id": "eff:Wheel of the Year",
                "on": "always",
                "do": [{"mod": {"L1": 10}}],
            },
        ],
    ),
}


L10N_VI_DAO: dict[str, dict[str, str]] = {
    "phong_nguyet": {
        "name": "Phong Nguyệt Đạo",
        "title": "Phong Hoa Tuyết Nguyệt",
        "gloss": "Wind, Flowers, Snow, Moon",
        "summary": "Bộ cộng hưởng Tứ Cảnh, bạo kích hồi máu, chuỗi Phong Tống Hoa luân chuyển tốc độ với hồi phục và Tuyết Lạc tĩnh tâm.",
    },
    "quang": {
        "name": "Quang Đạo",
        "title": "Quang Minh",
        "gloss": "Radiance — Light Laid Bare",
        "summary": "Duy trì Hiển Lộ trừ kháng, Tịnh Trừ bóc tầng cường hóa, Hào Quang chặn sát thương Hỗn Độn và Thần Hồn, Phán Xét trừng phạt nguyền rủa.",
    },
    "sat": {
        "name": "Sát Đạo",
        "title": "Tu La",
        "gloss": "Killing — the Asura Way",
        "summary": "Trảm Sát kết liễu địch thấp máu, chuỗi thắng Chiến Liên, Lưỡng Bại Câu Thương tăng uy lực theo máu đã mất và Sát Ý áp chế khai trận.",
    },
    "si": {
        "name": "Si Đạo",
        "title": "Si",
        "gloss": "Obsession — One Thought Above All",
        "summary": "Chuyên chú Nhất Niệm vào một hệ duy nhất, tầng Si Mê tăng dần, lấy tâm ma làm nhiên liệu Si Cuồng và luyện Tuyệt Kỹ để đời.",
    },
    "sinh_tu": {
        "name": "Sinh Tử Đạo",
        "title": "Sinh Diệt",
        "gloss": "Life and Death — Arising and Passing",
        "summary": "Chuyển hóa hồi máu tràn thành sát thương Quang, Khô Thủ khắc chế hồi phục, Hành Ranh vượt cửa tử, Thi Khí và dưỡng thọ Trường Sinh.",
    },
    "su": {
        "name": "Sư Đạo",
        "title": "Truyền Đăng",
        "gloss": "Teaching — Passing the Lamp",
        "summary": "Thu nhận đệ tử trong thiên hạ, Giáo Học Tương Trưởng tăng ngộ tính, khuếch đại chiêu thức đã truyền thụ, chỉ điểm đột phá và lưu truyền di sản.",
    },
    "thau": {
        "name": "Thâu Đạo",
        "title": "Diệu Thủ",
        "gloss": "Theft — the Wondrous Hand",
        "summary": "Thâu Khí đoạt tầng cường hóa, Thâu Thuật sao chép chiêu thức vào ô trống, Khoái Thủ né đòn đầu và Biến Mất thoát thân chắc chắn.",
    },
    "thien": {
        "name": "Thiền Đạo",
        "title": "Minh Tâm",
        "gloss": "Zen — the Bright Heart",
        "summary": "Lập Thệ Nguyện tự ước thúc để đổi lấy uy lực, Kim Cương Bất Hoại chặn Hỗn Độn, tâm Không trôi mọi nguyền rủa và bế quan Đốn Ngộ.",
    },
    "thuong": {
        "name": "Thương Đạo",
        "title": "Phá Quân",
        "gloss": "The Spear — the Army-Breaker",
        "summary": "Xuyên Hộ bỏ qua hộ thuẫn, Tiên Phát xuất chiêu trước, Phá Quân phá phòng tuyến, Thương Trận phản đâm và chuỗi Long Liên theo thứ tự ô chiêu.",
    },
    "tinh": {
        "name": "Tinh Đạo",
        "title": "Tinh Hà",
        "gloss": "Stars — River of Stars",
        "summary": "Thiên Trận mang trận pháp theo người ngay cả khi bị phục kích, bảy đòn giáng sao Lưu Tinh, Tinh Quang khắc né tránh và Bắc Đẩu dẫn lối.",
    },
    "tran_seal": {
        "name": "Trấn Đạo",
        "title": "Trấn Thiên",
        "gloss": "Sealing — Suppressing Heaven",
        "summary": "Vĩnh Cấm khóa chiêu liên hoàn, Phong Khí ép chi phí linh lực, thu phục linh thú, Lao Ngục khóa đường thoát và Tự Phong tích lực bùng nổ.",
    },
    "tu_thoi": {
        "name": "Tứ Thời Đạo",
        "title": "Xuân Hạ Thu Đông",
        "gloss": "Four Seasons — Spring, Summer, Autumn, Winter",
        "summary": "Thuận theo lịch bốn mùa: Xuân dưỡng sinh linh điền, Hạ bùng hỏa nộ, Thu thu hoạch kết liễu, Đông tĩnh tọa hộ thân và Luân Niên tích lũy theo năm tháng.",
    },
}


L10N_EN_DAO: dict[str, dict[str, str]] = {
    "phong_nguyet": {
        "name": "Phong Nguyệt Đạo",
        "title": "Phong Hoa Tuyết Nguyệt",
        "gloss": "Wind, Flowers, Snow, Moon",
        "summary": "Four-Beauty breadth set bonuses, healing crits, wind-to-petal tempo chains, and snow-calm Cold/Light grace.",
    },
    "quang": {
        "name": "Quang Đạo",
        "title": "Quang Minh",
        "gloss": "Radiance — Light Laid Bare",
        "summary": "Extended Exposed uptime, buff-stripping Light dispels, Chaos/Soul-stopping Halos, and curse-punishing Judgement.",
    },
    "sat": {
        "name": "Sát Đạo",
        "title": "Tu La",
        "gloss": "Killing — the Asura Way",
        "summary": "Executioner culls, consecutive battle streaks, blood-sea mutual ruin, and cold-blooded killing intent.",
    },
    "si": {
        "name": "Si Đạo",
        "title": "Si",
        "gloss": "Obsession — One Thought Above All",
        "summary": "Single-tag devotion, resetting Infatuation stacks, heart-demon fueled madness, and a lifelong Peerless Art.",
    },
    "sinh_tu": {
        "name": "Sinh Tử Đạo",
        "title": "Sinh Diệt",
        "gloss": "Life and Death — Arising and Passing",
        "summary": "Overflow healing turned into Light damage, anti-heal Withering, Down-step threshold walking, Corpse Rot, and longevity.",
    },
    "su": {
        "name": "Sư Đạo",
        "title": "Truyền Đăng",
        "gloss": "Teaching — Passing the Lamp",
        "summary": "NPC pupils in the world, comprehension through teaching, lineage-boosted arts, breakthrough mentoring, and lasting legacy.",
    },
    "thau": {
        "name": "Thâu Đạo",
        "title": "Diệu Thủ",
        "gloss": "Theft — the Wondrous Hand",
        "summary": "Stealing enemy buff stacks and linh lực, copying fired arts into empty slots, quick hands, and guaranteed escapes.",
    },
    "thien": {
        "name": "Thiền Đạo",
        "title": "Minh Tâm",
        "gloss": "Zen — the Bright Heart",
        "summary": "Pre-fight Vows that turn self-restriction into power, Chaos-stopping Diamond Body, Emptiness against curses, and seclusion insight.",
    },
    "thuong": {
        "name": "Thương Đạo",
        "title": "Phá Quân",
        "gloss": "The Spear — the Army-Breaker",
        "summary": "Ward-bypassing thrusts, first-strike opening haste, ward-crushing charges, counter-thrust Spear Walls, and Dragon Combo strings.",
    },
    "tinh": {
        "name": "Tinh Đạo",
        "title": "Tinh Hà",
        "gloss": "Stars — River of Stars",
        "summary": "Carried sky formations that hold in ambushes, seven-hit Falling Star meteors, anti-evade starlight precision, and Dipper navigation.",
    },
    "tran_seal": {
        "name": "Trấn Đạo",
        "title": "Trấn Thiên",
        "gloss": "Sealing — Suppressing Heaven",
        "summary": "Lockout-free Silence chains, qi-spending suppression, beast binding, inescapable prisons, and coiled Self-Seal release.",
    },
    "tu_thoi": {
        "name": "Tứ Thời Đạo",
        "title": "Xuân Hạ Thu Đông",
        "gloss": "Four Seasons — Spring, Summer, Autumn, Winter",
        "summary": "Calendar-driven seasonal power across Spring growth, Summer fury, Autumn harvest executes, Winter stillness, and years lived.",
    },
}
