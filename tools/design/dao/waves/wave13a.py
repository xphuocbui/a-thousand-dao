#!/usr/bin/env python3
"""Wave 13a modular Dao Way definitions (8 Mixed Open Ways, Docs 191-198).

Ways:
  191. can_bang     — Cân Bằng Đạo (Way of Dynamic Equilibrium) [rules]
  192. nguyen_vong  — Nguyện Vọng Đạo (Way of Vows & Prayers) [soul]
  193. cuong_vong   — Cuồng Vọng Đạo (Way of Sacred Madness) [soul]
  194. tang_an      — Tàng Ẩn Đạo (Way of Deep Concealment) [defense]
  195. bien_huyen   — Biến Huyễn Đạo (Way of Profound Mystery) [heaven]
  196. hoan_chuyen  — Hoán Chuyển Đạo (Way of Nine Revolutions) [life]
  197. phan_xa      — Phản Xạ Đạo (Way of the True Mirror) [defense]
  198. ap_che       — Áp Chế Đạo (Way of Sovereign Suppression) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave13a import SILHOUETTES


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
    # 191. Cân Bằng Đạo — Way of Dynamic Equilibrium (rules)
    # ------------------------------------------------------------------
    {
        "id": "can_bang",
        "name": "Cân Bằng Đạo",
        "title": "Thiên Bình Quân Hành",
        "gloss": "Way of Dynamic Equilibrium",
        "summary": "Equalizing health and qi gaps, curbing runaway leads, and turning balance into unyielding law.",
        "category": "rules",
        "accent": "#D6C38E",
        "req": {},
        "silhouette": "sil_can_bang",
        "road_name": "Thiên Bình Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Ngộ Cân Bằng (First Glimpse of Dynamic Equilibrium)",
        "theme_stats": [
            "dao_tam", "resist_pct", "defense_pct", "attack_pct",
            "healing_pct", "linh_luc_pct", "khi_huyet_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "thien_binh", "name": "Thiên Bình", "gloss": "Heavenly Scales",
                "small_name": "Bình Khí", "small": [("dao_tam", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Định Cân (Set the Beam)", [("dao_tam", [], 2.5)]),
                    ("Quân Thế (Even Stance)", [("resist_pct", [], 2.5)]),
                    ("Bình Hành (Steady Poise)", [("defense_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Bình Tương Chiếu (Scales of Mutual Measure)", "Scales of Mutual Measure", "major",
                             "When your health share is lower than the foe's, gain +15% damage dealt and +12% healing."),
                "minors": [
                    eff("Độ Lượng Quân Bình (Measured Poise)", "Measured Poise", "minor", "+8% defense and +8% resistance."),
                    eff("Tâm Bình Khí Hòa (Balanced Meridian)", "Balanced Meridian", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "quan_phan", "name": "Quân Phân", "gloss": "Even Measure",
                "small_name": "Quân Khí", "small": [("attack_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Phân Lượng (Weigh the Blow)", [("attack_pct", [], 2.5)]),
                    ("Thu Khí (Draw the Breath)", [("linh_luc_pct", [], 2.5)]),
                    ("Quân Lực (Balanced Force)", [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Quân Khí Hồi Lưu (Balanced Qi Return)", "Balanced Qi Return", "major",
                             "When you fire an art while below 50% linh lực, restore 6% max linh lực (once per 3 s)."),
                "minors": [
                    eff("Ngưỡng Cân (Threshold Weight)", "Threshold Weight", "minor", "+10% attack while above 50% health."),
                    eff("Điều Tức (Regulated Breath)", "Regulated Breath", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "bu_thieu", "name": "Bù Thiếu", "gloss": "Mending the Deficit",
                "small_name": "Bù Khí", "small": [("healing_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Bổ Hư (Fill the Hollow)", [("healing_pct", [], 2.5)]),
                    ("Dưỡng Mạch (Mend the Pulse)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tế Khuy (Aid the Deficit)", [("healing_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tổn Cao Bổ Hạ (Fill the Low Valley)", "Fill the Low Valley", "major",
                             "When you are hit below 45% health, heal 6% max health and gain a 6% max health ward (once per 5 s)."),
                "minors": [
                    eff("Hồi Nguyên Chậm (Gentle Recovery)", "Gentle Recovery", "minor", "+12% healing power."),
                    eff("Dưỡng Thần Tĩnh Khí (Balanced Cultivation)", "Balanced Cultivation", "minor", "During seclusion, steady qi circulation grants +12% cultivation speed."),
                ],
            },
            {
                "id": "uc_du", "name": "Ức Dư", "gloss": "Curbing Excess",
                "small_name": "Ức Khí", "small": [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Triết Dư (Trim the Excess)", [("resist_pct", [], 2.5)]),
                    ("Án Cường (Check the Strong)", [("status_resist_pct", [], 2.5)]),
                    ("Hành Luật (Enforce Measure)", [("dao_tam", [], 2.0), ("defense_pct", [], 1.0)]),
                ],
                "major": eff("Ức Cường Phù Nhược (Curb the Runaway)", "Curb the Runaway", "major",
                             "Hits against foes above 70% health deal +14% damage and apply 1 Weighed stack for 4 s (once per 2 s)."),
                "minors": [
                    eff("Hạn Thế (Curb Momentum)", "Curb Momentum", "minor", "When hit by a crit, reduce incoming crit damage by 18%."),
                    eff("Định Tĩnh (Anchor the Mind)", "Anchor the Mind", "minor", "+8% ward efficiency."),
                ],
            },
            {
                "id": "tuan_do", "name": "Tuân Độ", "gloss": "Law of Proportion",
                "small_name": "Độ Khí", "small": [("linh_luc_pct", [], 1.5), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Chuẩn Mực (True Standard)", [("dao_tam", [], 2.5)]),
                    ("Thủ Trung (Hold the Center)", [("defense_pct", [], 2.5)]),
                    ("Khế Hợp (Harmonized Measure)", [("linh_luc_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thủ Trung Bất Dịch (Hold the Center)", "Hold the Center", "major",
                             "Every 4 pulses, gain 1 Balance stack (cap 5); each stack grants +3% damage reduction and +3% damage dealt."),
                "minors": [
                    eff("Trung Dung (Golden Mean)", "Golden Mean", "minor", "+6% max health and +6% max linh lực."),
                    eff("Thẩm Định (Even Appraisal)", "Even Appraisal", "minor", "In market trades and negotiations, gain +10% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("thien_binh", "Tuyệt Đối Thiên Bình (Absolute Scales)", "Absolute Scales", "keystone",
                "When you take a hit exceeding 18% of your max health, dampen the excess by 40% and restore 4% max health (once per 4 s).",
                "Your own crits deal 20% less bonus crit damage."),
            cap("bu_thieu", "Tổn Hữu Dư Bổ Bất Túc (Borrow Peak to Fill Valley)", "Borrow Peak to Fill Valley", "keystone",
                "When your health is below 50%, siphon 4% of the foe's current linh lực and heal 5% max health every 3 pulses (once per 3 s).",
                "Your healing is reduced by 20% while above 75% health."),
            cap("uc_du", "Tương Chế Chi Pháp (Law of Mutual Restraint)", "Law of Mutual Restraint", "keystone",
                "When a foe gains a buff, strip 1 buff stack and grant yourself +10% resistance for 4 s (once per 4 s).",
                "You cannot gain haste above +25% basic speed."),
        ],
    },
    # ------------------------------------------------------------------
    # 192. Nguyện Vọng Đạo — Way of Vows & Prayers (soul)
    # ------------------------------------------------------------------
    {
        "id": "nguyen_vong",
        "name": "Nguyện Vọng Đạo",
        "title": "Đại Nguyện Thành Chân",
        "gloss": "Way of Vows & Prayers",
        "summary": "Stacking quiet devotion charges through endurance toward a transcendent late-fight miracle.",
        "category": "soul",
        "accent": "#F5E2A8",
        "req": {},
        "silhouette": "sil_nguyen_vong",
        "road_name": "Tâm Nguyện Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ Nguyện Vọng (First Glimpse of Vows & Prayers)",
        "theme_stats": [
            "x_soul", "soul_res_pct", "healing_pct", "ward_efficiency_pct",
            "dao_tam", "status_resist_pct", "linh_luc_regen_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "lap_nguyen", "name": "Lập Nguyện", "gloss": "Taking the Vow",
                "small_name": "Nguyện Khí", "small": [("x_soul", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Khởi Tâm (First Vow)", [("x_soul", [], 2.5)]),
                    ("Chí Thành (Sincere Heart)", [("dao_tam", [], 3.0)]),
                    ("Thệ Ước (Sacred Pledge)", [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Khởi Nguyện Tích Thành (Devout Vow Stack)", "Devout Vow Stack", "major",
                             "Every 3 pulses, gain 1 Vow stack (cap 9); each stack grants +2% soul resistance and +2% healing."),
                "minors": [
                    eff("Tâm Hương (Incense of Mind)", "Incense of Mind", "minor", "+10% soul resistance."),
                    eff("Chân Tâm (True Sincerity)", "True Sincerity", "minor", "+12% heart-demon resistance."),
                ],
            },
            {
                "id": "tinh_cau", "name": "Tĩnh Cầu", "gloss": "Quiet Prayer",
                "small_name": "Cầu Khí", "small": [("healing_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Tụng Niệm (Silent Chant)", [("healing_pct", [], 2.5)]),
                    ("Cam Lộ (Sweet Dew)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("An Hồn (Soothe the Soul)", [("healing_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tĩnh Cầu Cam Lộ (Prayer of Sweet Dew)", "Prayer of Sweet Dew", "major",
                             "When you fire an art, heal 4% max health and cleanse 1 debuff stack (once per 3 s)."),
                "minors": [
                    eff("Dưỡng Nguyện (Nurtured Prayer)", "Nurtured Prayer", "minor", "+12% healing power."),
                    eff("Tĩnh Hồn (Quiet Spirit)", "Quiet Spirit", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "kien_tri", "name": "Kiên Trì", "gloss": "Steadfast Devotion",
                "small_name": "Trì Khí", "small": [("ward_efficiency_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Bất Động Tâm (Unmoved Heart)", [("status_resist_pct", [], 3.0)]),
                    ("Hộ Nguyện (Vow Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Trường Tồn (Long Endurance)", [("soul_res_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Kiên Trì Bất Thoái (Unwavering Devotion)", "Unwavering Devotion", "major",
                             "While you hold a ward shield, gain +15% status resistance and +10% damage reduction."),
                "minors": [
                    eff("Giữ Giới (Keep the Precept)", "Keep the Precept", "minor", "+10% ward efficiency."),
                    eff("Khẩn Cầu Nơi Miếu (Shrine Devotion)", "Shrine Devotion", "minor", "At world shrines, prayers grant +12% fortuitous encounter chance."),
                ],
            },
            {
                "id": "ung_nghiem", "name": "Ứng Nghiệm", "gloss": "Answered Prayer",
                "small_name": "Ứng Khí", "small": [("x_soul", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Cảm Ứng (Resonant Answer)", [("x_soul", [], 2.5)]),
                    ("Thần Tích (Quiet Miracle)", [("healing_pct", [], 2.5)]),
                    ("Linh Ứng (Sacred Response)", [("x_soul", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Cảm Ứng Giáng Lâm (Answered Prayer)", "Answered Prayer", "major",
                             "On reaching 6 Vow stacks, immediately gain a 15% max health ward and +18% art speed for 6 s (once per 12 s)."),
                "minors": [
                    eff("Tín Ngưỡng (Faithful Spark)", "Faithful Spark", "minor", "+8% soul damage."),
                    eff("Đợi Thời (Patient Vigil)", "Patient Vigil", "minor", "After 15 s of combat, gain +10% defense."),
                ],
            },
            {
                "id": "vien_man", "name": "Viên Mãn", "gloss": "Fulfilled Vow",
                "small_name": "Mãn Khí", "small": [("soul_res_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Công Đức (Accumulated Grace)", [("dao_tam", [], 2.5)]),
                    ("Trọn Vẹn (Complete Circle)", [("soul_res_pct", [], 2.5)]),
                    ("Quang Minh (Serene Radiance)", [("x_soul", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Viên Mãn Tịnh Quang (Serene Fulfillment)", "Serene Fulfillment", "major",
                             "Every 10 s in combat, restore 10% max linh lực and heal 8% max health."),
                "minors": [
                    eff("Tâm An (Peaceful Mind)", "Peaceful Mind", "minor", "+8% resistance."),
                    eff("Nhẫn Nhục (Patient Grace)", "Patient Grace", "minor", "During breakthroughs, calm vows reduce heart-demon risk (+10% breakthrough stability)."),
                ],
            },
        ],
        "capstones": [
            cap("lap_nguyen", "Đại Nguyện Bất Hồi (Unbroken Great Vow)", "Unbroken Great Vow", "keystone",
                "Once per fight, when you would fall below 1 HP, refuse down, heal 25% max health, and gain a 20% max health ward.",
                "During the first 8 s of combat, you deal 18% less damage."),
            cap("ung_nghiem", "Cửu Tức Ứng Nghiệm (Miracle at the Ninth Breath)", "Miracle at the Ninth Breath", "keystone",
                "At 9 Vow stacks, consume all Vow stacks to unleash a massive soul surge dealing +45% damage on your next art and restoring 15% max health.",
                "Max Vow stacks cannot exceed 9 and reset on activation."),
            cap("vien_man", "Vạn Nguyện Tâm Đăng (Lamp of Ten Thousand Prayers)", "Lamp of Ten Thousand Prayers", "keystone",
                "Every pulse after 12 s of combat grants +2% soul damage and +2% ward efficiency (up to 10 stacks).",
                "You cannot flee from battle once the lamp is lit."),
        ],
    },
    # ------------------------------------------------------------------
    # 193. Cuồng Vọng Đạo — Way of Sacred Madness (soul)
    # ------------------------------------------------------------------
    {
        "id": "cuong_vong",
        "name": "Cuồng Vọng Đạo",
        "title": "Điên Cuồng Nhập Thần",
        "gloss": "Way of Sacred Madness",
        "summary": "Berserk delirium trading defense and safety for terrifying unstable crits, speed, and soul frenzy.",
        "category": "soul",
        "accent": "#E84A5F",
        "req": {},
        "silhouette": "sil_cuong_vong",
        "road_name": "Cuồng Ý Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Cuồng Vọng (First Glimpse of Sacred Madness)",
        "theme_stats": [
            "crit_chance_pct", "crit_damage_pct", "basic_speed_pct", "art_speed_pct",
            "attack_pct", "x_soul", "pierce_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "me_cuong", "name": "Mê Cuồng", "gloss": "Sacred Delirium",
                "small_name": "Cuồng Khí", "small": [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Phát Cuồng (Spark of Frenzy)", [("crit_chance_pct", [], 2.0)]),
                    ("Vọng Niệm (Wild Obsession)", [("crit_damage_pct", [], 2.5)]),
                    ("Liệt Ý (Fierce Delirium)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Ý Bộc Phát (Delirious Surge)", "Delirious Surge", "major",
                             "Each crit grants 1 Frenzy stack (cap 6); each stack gives +4% crit damage and +3% basic speed."),
                "minors": [
                    eff("Điên Tiếu (Mad Laugh)", "Mad Laugh", "minor", "+6% crit chance."),
                    eff("Cuồng Hồn (Frenzied Soul)", "Frenzied Soul", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "bo_thu", "name": "Bỏ Thủ", "gloss": "Forsaken Guard",
                "small_name": "Xả Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Phá Thuẫn (Drop the Shield)", [("pierce_pct", [], 2.5)]),
                    ("Bất Cố (Reckless Rush)", [("attack_pct", [], 2.5)]),
                    ("Sát Ý (Raw Kill-Intent)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Xả Thân Đoạt Mệnh (Forsake Guard for Might)", "Forsake Guard for Might", "major",
                             "Gain +22% attack and +14% pierce, but your block rating is reduced by 20%."),
                "minors": [
                    eff("Vô Úy (Fearless Abandon)", "Fearless Abandon", "minor", "+10% attack while below 65% health."),
                    eff("Xé Giáp (Rip the Seam)", "Rip the Seam", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "liet_hon", "name": "Liệt Hồn", "gloss": "Shattered-Soul Frenzy",
                "small_name": "Liệt Khí", "small": [("x_soul", [], 1.5), ("crit_damage_pct", [], 1.0)],
                "notables": [
                    ("Hồn Lửa (Soul Ablaze)", [("x_soul", [], 2.5)]),
                    ("Bùng Cháy (Ecstatic Flare)", [("crit_damage_pct", [], 2.5)]),
                    ("Vỡ Mộng (Shattered Restraint)", [("x_soul", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Liệt Hồn Cuồng Hỏa (Soul-Scorching Frenzy)", "Soul-Scorching Frenzy", "major",
                             "Your crits apply 1 Ghost Fire stack to the foe for 4 s (once per 1.5 s) and restore 2% max linh lực."),
                "minors": [
                    eff("Nhiên Hồn (Kindled Soul)", "Kindled Soul", "minor", "+10% soul damage."),
                    eff("Ngự Ma (Ride the Demon)", "Ride the Demon", "minor", "During heart-demon trials, embrace frenzy to gain +10% heart-demon resistance."),
                ],
            },
            {
                "id": "cuong_toc", "name": "Cuồng Tốc", "gloss": "Manic Tempo",
                "small_name": "Tốc Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Loạn Vũ (Wild Dance)", [("basic_speed_pct", [], 2.5)]),
                    ("Liên Kích (Unstopped Tempo)", [("art_speed_pct", [], 2.5)]),
                    ("Cuồng Phong (Gale of Madness)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Tốc Loạn Vũ (Manic Tempo Flurry)", "Manic Tempo Flurry", "major",
                             "While below 55% health, gain +20% basic speed and +15% art speed."),
                "minors": [
                    eff("Nhanh Tay (Frantic Hands)", "Frantic Hands", "minor", "+8% basic speed."),
                    eff("Thúc Giục (Relentless Pulse)", "Relentless Pulse", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "vong_nga", "name": "Vong Ngã", "gloss": "Ecstatic Self-Loss",
                "small_name": "Vong Khí", "small": [("crit_chance_pct", [], 1.5), ("x_soul", [], 1.0)],
                "notables": [
                    ("Quên Mình (Forget the Self)", [("crit_chance_pct", [], 2.0)]),
                    ("Hóa Cuồng (Become the Storm)", [("attack_pct", [], 2.5)]),
                    ("Phá Giới (Shatter Limit)", [("crit_damage_pct", [], 2.0), ("pierce_pct", [], 1.0)]),
                ],
                "major": eff("Vong Ngã Cuồng Kích (Ecstatic Self-Loss)", "Ecstatic Self-Loss", "major",
                             "Every 5th hit is a guaranteed crit dealing +20% bonus damage, but costs 2% current health."),
                "minors": [
                    eff("Máu Sôi (Fevered Lifeblood)", "Fevered Lifeblood", "minor", "Your crits heal 1.5% max health (once per 1.5 s)."),
                    eff("Chấp Niệm Điên (Obsessive Drive)", "Obsessive Drive", "minor", "In hunting and bounty hunts, fierce frenzy grants +10% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("me_cuong", "Cuồng Vọng Chi Miện (Crown of Sacred Madness)", "Crown of Sacred Madness", "keystone",
                "Gain +15% crit chance and +35% crit damage; every crit grants +5% art speed for 3 s (cap 3 stacks).",
                "Your evasion and block rating are reduced by 20%."),
            cap("liet_hon", "Thiêu Hồn Cuồng Hỉ (Soul-Burning Ecstasy)", "Soul-Burning Ecstasy", "keystone",
                "Your arts cost 25% less linh lực and deal +25% soul damage, burning 3% current health on cast.",
                "Your healing received from pills and arts is reduced by 25%."),
            cap("vong_nga", "Vô Kỵ Cuồng Phong (Edge of Unchecked Ruin)", "Edge of Unchecked Ruin", "keystone",
                "Below 40% health, gain +35% damage dealt and +25% basic speed.",
                "You lose all ward shields when dropping below 40% health."),
        ],
    },
    # ------------------------------------------------------------------
    # 194. Tàng Ẩn Đạo — Way of Deep Concealment (defense)
    # ------------------------------------------------------------------
    {
        "id": "tang_an",
        "name": "Tàng Ẩn Đạo",
        "title": "Ẩn Ảnh Vô Tung",
        "gloss": "Way of Deep Concealment",
        "summary": "Veiled openings, stealth evade recovery, and lethal ambushes loosed from unbroken shadow.",
        "category": "defense",
        "accent": "#4E5D78",
        "req": {},
        "silhouette": "sil_tang_an",
        "road_name": "Ẩn Ảnh Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Tàng Ẩn (First Glimpse of Deep Concealment)",
        "theme_stats": [
            "evade_pct", "stealth", "crit_chance_pct", "escape_pct",
            "basic_speed_pct", "accuracy_pct", "resist_pct", "pierce_pct",
        ],
        "facets": [
            {
                "id": "an_tich", "name": "Ẩn Tích", "gloss": "Concealing the Trace",
                "small_name": "Ẩn Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.0)],
                "notables": [
                    ("Thu Khí (Hide the Breath)", [("stealth", [], 2.5)]),
                    ("Lẩn Bóng (Slip the Gaze)", [("evade_pct", [], 2.5)]),
                    ("Tàng Hình (Veiled Stance)", [("evade_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Khởi Màn Ẩn Tích (Veiled Opening)", "Veiled Opening", "major",
                             "At fight start, gain Veiled for 4 s and +18% evade for the first 6 s."),
                "minors": [
                    eff("Che Dấu (Masked Presence)", "Masked Presence", "minor", "+6% evade."),
                    eff("Bước Nhẹ (Silent Step)", "Silent Step", "minor", "+10% stealth."),
                ],
            },
            {
                "id": "minh_vu", "name": "Minh Vụ", "gloss": "Veiled Mist",
                "small_name": "Vụ Khí", "small": [("evade_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Sương Che (Mist Curtain)", [("evade_pct", [], 2.5)]),
                    ("Ẩn Thân (Shroud of Dusk)", [("resist_pct", [], 2.5)]),
                    ("Mờ Ảnh (Blurred Outline)", [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Mê Vụ Tàng Thân (Dusk-Mist Concealment)", "Dusk-Mist Concealment", "major",
                             "When you evade an attack, apply 1 Fogged stack to the foe for 3 s and restore 2% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Lách Đòn (Slip Aside)", "Slip Aside", "minor", "+8% evade while above 50% health."),
                    eff("Đêm Sâu (Deep Dusk)", "Deep Dusk", "minor", "While traveling, concealment lowers encounter danger (+10% escape chance)."),
                ],
            },
            {
                "id": "thoat_anh", "name": "Thoát Ảnh", "gloss": "Slipping the Shadow",
                "small_name": "Thoát Khí", "small": [("escape_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Kim Thiền (Cicada Shedding)", [("escape_pct", [], 2.5)]),
                    ("Thoát Thân (Shadow Slip)", [("evade_pct", [], 2.5)]),
                    ("Tật Thoát (Swift Retreat)", [("basic_speed_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Kim Thiền Thoát Xác (Cicada Shadow Slip)", "Cicada Shadow Slip", "major",
                             "When struck below 50% health, gain Veiled for 3 s and cleanse 1 Snared or Bound stack (once per 8 s)."),
                "minors": [
                    eff("Vanishing Step (Biến Mất)", "Vanishing Step", "minor", "+12% escape chance."),
                    eff("Hồi Hơi Trong Bóng (Shadow Recovery)", "Shadow Recovery", "minor", "While Veiled, heal 2% max health per second."),
                ],
            },
            {
                "id": "am_kich", "name": "Ám Kích", "gloss": "Shadow Ambush",
                "small_name": "Ám Khí", "small": [("crit_chance_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Đánh Lén (Ambush Strike)", [("crit_chance_pct", [], 2.0)]),
                    ("Xuyên Ảnh (Shadow Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Chuẩn Xác (Keen Sight)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tàng Phong Ám Kích (Shadow-Veil Ambush)", "Shadow-Veil Ambush", "major",
                             "Hits landed while Veiled gain +25% crit chance and apply 1 Off Guard stack for 3 s."),
                "minors": [
                    eff("Mũi Nhọn Kín (Hidden Edge)", "Hidden Edge", "minor", "+8% pierce."),
                    eff("Nhắm Yếu (Aim at the Seam)", "Aim at the Seam", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "vo_hinh", "name": "Vô Hình", "gloss": "Formless Concealment",
                "small_name": "Vô Khí", "small": [("stealth", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Không Dấu (Traceless)", [("stealth", [], 2.5)]),
                    ("Vô Ảnh (No Shadow)", [("evade_pct", [], 2.5)]),
                    ("Tĩnh Mịch (Still Night)", [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Vô Hình Chi Cảnh (Formless Stillness)", "Formless Stillness", "major",
                             "Every 3 evaded attacks grant 1 Shadow stack (cap 4); each stack gives +5% crit damage and +3% evade."),
                "minors": [
                    eff("Hòa Vào Đêm (Merge with Night)", "Merge with Night", "minor", "+6% basic speed."),
                    eff("Thu Liễm Khí Tức (Hidden Aura)", "Hidden Aura", "minor", "In Secret Domains, concealed steps help you slip past traps (+10% stealth)."),
                ],
            },
        ],
        "capstones": [
            cap("an_tich", "Vô Tinh Dạ Mạc (Cloak of Starless Night)", "Cloak of Starless Night", "keystone",
                "Every 6 s, automatically gain Veiled for 2.5 s; while Veiled, gain +20% evade and +15% resistance.",
                "Your block rating is reduced by 25%."),
            cap("am_kich", "Ẩn Ảnh Nhất Kích (First Strike from the Void)", "First Strike from the Void", "keystone",
                "Your first hit out of Veiled is a guaranteed crit dealing +40% damage and +20% pierce.",
                "Landing a crit immediately ends Veiled."),
            cap("vo_hinh", "Tức Ảnh Vô Tung (Vanishing Breath)", "Vanishing Breath", "keystone",
                "Evading an attack triggers a free ambush hit (c_trig 0.35, once per 1.5 s) and restores 3% max health.",
                "Your max health is reduced by 10%."),
        ],
    },
    # ------------------------------------------------------------------
    # 195. Biến Huyễn Đạo — Way of Profound Mystery (heaven)
    # ------------------------------------------------------------------
    {
        "id": "bien_huyen",
        "name": "Biến Huyễn Đạo",
        "title": "Huyền Vụ Biến Hóa",
        "gloss": "Way of Profound Mystery",
        "summary": "Shifting resistances, mist and glint unpredictability, and ever-changing elemental shrouds.",
        "category": "heaven",
        "accent": "#8C7AE6",
        "req": {},
        "silhouette": "sil_bien_huyen",
        "road_name": "Huyền Biến Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Biến Huyễn (First Glimpse of Profound Mystery)",
        "theme_stats": [
            "element_affinity_pct", "resist_pct", "evade_pct", "accuracy_pct",
            "art_speed_pct", "ward_efficiency_pct", "status_resist_pct", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "huyen_ao", "name": "Huyền Ảo", "gloss": "Profound Illusion",
                "small_name": "Ảo Khí", "small": [("element_affinity_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Mê Ảnh (Phantom Glint)", [("evade_pct", [], 2.5)]),
                    ("Huyền Quang (Mystic Sheen)", [("element_affinity_pct", [], 2.5)]),
                    ("Hư Thực (False and True)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Ảo Mê Tung (Phantasmal Haze)", "Phantasmal Haze", "major",
                             "When you fire an art, apply 1 Fogged stack to the foe for 3 s (once per 2 s) and gain +8% evade for 3 s."),
                "minors": [
                    eff("Ánh Loáng (Fleeting Glint)", "Fleeting Glint", "minor", "+8% elemental affinity."),
                    eff("Ảnh Hư (Mirage Step)", "Mirage Step", "minor", "+6% evade."),
                ],
            },
            {
                "id": "bien_hoa", "name": "Biến Hóa", "gloss": "Shifting Form",
                "small_name": "Biến Khí", "small": [("resist_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Đổi Sắc (Shifting Hue)", [("resist_pct", [], 2.5)]),
                    ("Chuyển Nhịp (Changing Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Vô Thường (Mutable Essence)", [("element_affinity_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Sắc Biến Chuyển (Shifting Aegis)", "Shifting Aegis", "major",
                             "Every 4 s, cycle a mystic ward granting 5% max health ward and +10% resistance for 4 s."),
                "minors": [
                    eff("Lưu Chuyển (Fluid Cast)", "Fluid Cast", "minor", "+8% art speed."),
                    eff("Kháng Biến (Adaptive Guard)", "Adaptive Guard", "minor", "+8% resistance."),
                ],
            },
            {
                "id": "suong_quang", "name": "Sương Quang", "gloss": "Mist and Glint",
                "small_name": "Sương Khí", "small": [("accuracy_pct", [], 1.5), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Tia Sương (Mist Ray)", [("accuracy_pct", [], 2.5)]),
                    ("Màn Sáng (Glinting Veil)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Chiếu Mờ (Dazzling Haze)", [("accuracy_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Sương Quang Đoạt Mục (Dazzling Mist)", "Dazzling Mist", "major",
                             "Your crits apply 1 Blinded stack to the foe for 2.5 s (once per 2.5 s)."),
                "minors": [
                    eff("Soi Mù (See Through Mist)", "See Through Mist", "minor", "+10% accuracy."),
                    eff("Tụ Vụ (Gather Mist)", "Gather Mist", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "luong_nghi", "name": "Lưỡng Nghi", "gloss": "Dual Aspect",
                "small_name": "Nghi Khí", "small": [("status_resist_pct", [], 1.5), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Huyễn Ý (Mystic Insight)", [("ngo_tinh", [], 2.5)]),
                    ("Phá Ảo (See Through Illusion)", [("status_resist_pct", [], 2.5)]),
                    ("Song Biến (Twin Shift)", [("element_affinity_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Lưỡng Nghi Đảo Ảnh (Twin-Aspect Shift)", "Twin-Aspect Shift", "major",
                             "Hits against Fogged or Blinded foes deal +15% damage and restore 1.5% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Tâm Huyền (Mysterious Mind)", "Mysterious Mind", "minor", "+10% status resistance."),
                    eff("Đoán Huyền Cơ (Read the Omen)", "Read the Omen", "minor", "When learning complex arts, shifting insight grants +10% technique mastery gain."),
                ],
            },
            {
                "id": "vo_dinh", "name": "Vô Định", "gloss": "Unfixed Nature",
                "small_name": "Định Khí", "small": [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Khó Đoán (Unpredictable)", [("evade_pct", [], 2.5)]),
                    ("Biến Ảnh (Shifting Silhouette)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Linh Động (Elusive Flow)", [("art_speed_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Vô Định Lưu Ảnh (Elusive Afterimage)", "Elusive Afterimage", "major",
                             "When you are hit by an art, gain +15% evade for 3 s and leave a decoy (once per 8 s)."),
                "minors": [
                    eff("Thân Khinh (Light Frame)", "Light Frame", "minor", "+6% evade."),
                    eff("Quan Tượng (Read the Mist)", "Read the Mist", "minor", "During travel through misty wilds, gain +10% travel speed."),
                ],
            },
        ],
        "capstones": [
            cap("huyen_ao", "Cửu Vụ Huyễn Cảnh (Kaleidoscope of Nine Mists)", "Kaleidoscope of Nine Mists", "keystone",
                "Foes afflicted with Fogged or Blinded deal 18% less damage to you and take +18% elemental damage from your arts.",
                "Your physical basic attacks deal 15% less damage."),
            cap("bien_hoa", "Vô Thường Huyền Tráo (Ever-Shifting Ward)", "Ever-Shifting Ward", "keystone",
                "Every 5 s, refresh a 10% max health ward and cleanse 1 random debuff stack.",
                "Your armor and block rating are reduced by 20%."),
            cap("vo_dinh", "Ẩn Tinh Huyễn Ảnh (Mirage of the Unseen Star)", "Mirage of the Unseen Star", "keystone",
                "Each time you evade, gain 1 Mirage stack (cap 5); at 5 stacks, your next art deals +35% damage and applies Blinded for 3 s.",
                "Mirage stacks reset to 0 if you are hit by a crit."),
        ],
    },
    # ------------------------------------------------------------------
    # 196. Hoán Chuyển Đạo — Way of Nine Revolutions (life)
    # ------------------------------------------------------------------
    {
        "id": "hoan_chuyen",
        "name": "Hoán Chuyển Đạo",
        "title": "Cửu Chuyển Sinh Tức",
        "gloss": "Way of Nine Revolutions",
        "summary": "Nine-step cyclical tempering that restores health and elevates vitality with each completed turn.",
        "category": "life",
        "accent": "#52B788",
        "req": {},
        "silhouette": "sil_hoan_chuyen",
        "road_name": "Cửu Chuyển Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Ngộ Hoán Chuyển (First Glimpse of Nine Revolutions)",
        "theme_stats": [
            "khi_huyet_pct", "healing_pct", "healing_taken_pct", "health_regen_pct",
            "linh_luc_regen_pct", "lifespan_pct", "defense_pct", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "nhat_chuyen", "name": "Nhất Chuyển", "gloss": "First Turn",
                "small_name": "Sơ Khí", "small": [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Khởi Chuyển (Begin the Turn)", [("khi_huyet_pct", [], 2.5)]),
                    ("Sinh Huyết (Kindle Blood)", [("health_regen_pct", [], 2.5)]),
                    ("Cố Bản (Anchor Vitality)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Khởi Chuyển Sinh Cơ (First-Turn Vitality)", "First-Turn Vitality", "major",
                             "Every 2 pulses, gain 1 Revolution stack (cap 9); each stack grants +2% healing and +2% defense."),
                "minors": [
                    eff("Huyết Thịnh (Surging Lifeblood)", "Surging Lifeblood", "minor", "+8% max health."),
                    eff("Mạch Ấm (Circulating Warmth)", "Circulating Warmth", "minor", "+12% health regeneration."),
                ],
            },
            {
                "id": "tuan_hoan", "name": "Tuần Hoàn", "gloss": "Great Cycle",
                "small_name": "Hoàn Khí", "small": [("healing_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Chuyển Khí (Circulate Qi)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hồi Sinh (Gentle Renewal)", [("healing_pct", [], 2.5)]),
                    ("Vòng Tròn (Unbroken Ring)", [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tuần Hoàn Hồi Nguyên (Cyclical Restoration)", "Cyclical Restoration", "major",
                             "When you reach 9 Revolution stacks, consume them to heal 14% max health and restore 12% max linh lực."),
                "minors": [
                    eff("Tiếp Tức (Sustained Breath)", "Sustained Breath", "minor", "+10% linh lực regeneration."),
                    eff("Thụ Dưỡng (Nourished Frame)", "Nourished Frame", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "thoat_thai", "name": "Thoát Thai", "gloss": "Shedding the Husk",
                "small_name": "Thai Khí", "small": [("healing_taken_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Lột Xác (Shed the Old)", [("healing_taken_pct", [], 2.5)]),
                    ("Thanh Trọc (Purge Impurity)", [("defense_pct", [], 2.5)]),
                    ("Tân Sinh (Fresh Marrow)", [("khi_huyet_pct", [], 1.5), ("lifespan_pct", [], 1.5)]),
                ],
                "major": eff("Thoát Thai Hoán Cốt (Shedding the Husk)", "Shedding the Husk", "major",
                             "When you complete a 9-Revolution cycle, cleanse 2 debuff stacks and gain +12% attack for 6 s."),
                "minors": [
                    eff("Dưỡng Thọ (Preserve Years)", "Preserve Years", "minor", "+8% lifespan."),
                    eff("Luyện Thân (Cycle Tempering)", "Cycle Tempering", "minor", "During seclusion, cyclical breathing grants +8% cultivation speed."),
                ],
            },
            {
                "id": "hoan_cot", "name": "Hoán Cốt", "gloss": "Reforging the Marrow",
                "small_name": "Cốt Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Cốt Ngọc (Jade Marrow)", [("defense_pct", [], 2.5)]),
                    ("Kiên Cốt (Tempered Bone)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tái Tạo (Reforged Frame)", [("healing_taken_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Hoán Cốt Phục Sinh (Marrow-Reforging Pulse)", "Marrow-Reforging Pulse", "major",
                             "When you are hit below 50% health, immediately gain 2 Revolution stacks and heal 4% max health (once per 4 s)."),
                "minors": [
                    eff("Thân Bền (Enduring Body)", "Enduring Body", "minor", "+8% defense."),
                    eff("Hấp Thu Linh Dược (Absorb Elixir)", "Absorb Elixir", "minor", "+10% pill effectiveness."),
                ],
            },
            {
                "id": "cuu_chuyen", "name": "Cửu Chuyển", "gloss": "Ninth Revolution",
                "small_name": "Cửu Khí", "small": [("healing_pct", [], 1.5), ("lifespan_pct", [], 1.0)],
                "notables": [
                    ("Cửu Biến (Ninefold Turn)", [("healing_pct", [], 2.5)]),
                    ("Trường Sinh (Long Vitality)", [("lifespan_pct", [], 2.5)]),
                    ("Bất Tức (Ceaseless Cycle)", [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Chuyển Thăng Hoa (Ninth-Revolution Ascent)", "Ninth-Revolution Ascent", "major",
                             "Each completed 9-Revolution cycle grants 1 Ascent stack (cap 3); each stack gives +6% max health and +6% damage dealt."),
                "minors": [
                    eff("Hồi Lưu (Returning Tide)", "Returning Tide", "minor", "+10% healing power."),
                    eff("Dưỡng Dược (Nurture Herbs)", "Nurture Herbs", "minor", "In herb fields, vital cycles nourish roots (+10% herb growth)."),
                ],
            },
        ],
        "capstones": [
            cap("tuan_hoan", "Cửu Chuyển Hoàn Nguyên (Nine-Turn Immortal Cycle)", "Nine-Turn Immortal Cycle", "keystone",
                "Revolution cycles complete at 6 stacks instead of 9, and each cycle restores 12% max health and grants a 10% max health ward.",
                "Your burst damage on single hits is reduced by 12%."),
            cap("hoan_cot", "Hoán Cốt Triều Sinh (Marrow-Reforging Tide)", "Marrow-Reforging Tide", "keystone",
                "Whenever you heal, 35% of overhealing converts into a ward shield (up to 25% max health).",
                "Your evasion is reduced by 15%."),
            cap("cuu_chuyen", "Sinh Tức Bất Tuyệt (Unbroken Wheel of Renewal)", "Unbroken Wheel of Renewal", "keystone",
                "Once per fight, if you would be downed after completing at least 1 cycle, revive with 30% max health and 20% max linh lực.",
                "Your opening art speed during the first 6 s is reduced by 15%."),
        ],
    },
    # ------------------------------------------------------------------
    # 197. Phản Xạ Đạo — Way of the True Mirror (defense)
    # ------------------------------------------------------------------
    {
        "id": "phan_xa",
        "name": "Phản Xạ Đạo",
        "title": "Minh Kính Phản Chiếu",
        "gloss": "Way of the True Mirror",
        "summary": "A spotless mirror guard that rebounds incoming strikes, blocked force, and curses back at attackers.",
        "category": "defense",
        "accent": "#A8DADC",
        "req": {},
        "silhouette": "sil_phan_xa",
        "road_name": "Minh Kính Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Ngộ Phản Xạ (First Glimpse of the True Mirror)",
        "theme_stats": [
            "block_rating", "defense_pct", "resist_pct", "soul_res_pct",
            "status_resist_pct", "body_shield_pct", "ward_efficiency_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "minh_kinh", "name": "Minh Kính", "gloss": "Clear Mirror",
                "small_name": "Kính Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Lau Kính (Polish the Glass)", [("block_rating", [], 2.5)]),
                    ("Gương Sáng (Bright Surface)", [("defense_pct", [], 2.5)]),
                    ("Tĩnh Chiếu (Still Reflection)", [("resist_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Minh Kính Hộ Thân (Spotless Mirror Guard)", "Spotless Mirror Guard", "major",
                             "Gain +12% block rating; blocking a hit restores 2% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Mặt Gương Phẳng (Flat Mirror)", "Flat Mirror", "minor", "+8% block rating."),
                    eff("Kháng Phản (Mirror Steadiness)", "Mirror Steadiness", "minor", "+8% defense."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Reflected Strike",
                "small_name": "Phản Khí", "small": [("body_shield_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Dội Lại (Rebound Force)", [("body_shield_pct", [], 2.5)]),
                    ("Kính Cứng (Tempered Glass)", [("block_rating", [], 2.5)]),
                    ("Trả Đòn (Return the Blow)", [("defense_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Phản Chiếu Hồi Kích (Mirror Rebound)", "Mirror Rebound", "major",
                             "When you block an attack, return 25% of the blocked damage to the attacker and grant +8% defense for 3 s."),
                "minors": [
                    eff("Đánh Bật (Deflect)", "Deflect", "minor", "+10% body shield."),
                    eff("Ánh Kính (Mirror Glare)", "Mirror Glare", "minor", "+8% accuracy."),
                ],
            },
            {
                "id": "hoan_chu", "name": "Hoàn Chú", "gloss": "Returning the Curse",
                "small_name": "Chú Khí", "small": [("status_resist_pct", [], 1.5), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Đẩy Chú (Turn the Hex)", [("status_resist_pct", [], 2.5)]),
                    ("Gương Hồn (Soul Mirror)", [("soul_res_pct", [], 2.5)]),
                    ("Sạch Bụi (Dustless Glass)", [("status_resist_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Minh Kính Hoàn Chú (Curse Reflection)", "Curse Reflection", "major",
                             "Gain +20% curse reflection and +15% soul damage reflection."),
                "minors": [
                    eff("Phản Tà (Ward Off Hex)", "Ward Off Hex", "minor", "+10% status resistance."),
                    eff("Giữ Tâm Sáng (Clear Heart)", "Clear Heart", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "khuong_phan", "name": "Khuông Phản", "gloss": "Guarded Rebound",
                "small_name": "Khuông Khí", "small": [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Viền Kính (Mirror Rim)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Tán Lực (Scatter Force)", [("resist_pct", [], 2.5)]),
                    ("Khung Bền (Firm Frame)", [("body_shield_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Khuông Kính Phản Chấn (Ward Rebound)", "Ward Rebound", "major",
                             "When your ward absorbs damage, return 18% of the absorbed damage to the attacker (once per 1 s)."),
                "minors": [
                    eff("Bọc Kính (Gilded Frame)", "Gilded Frame", "minor", "+10% ward efficiency."),
                    eff("Soi Bùa (Mirror Talisman)", "Mirror Talisman", "minor", "When crafting talismans, clear reflection improves line work (+10% talisman power)."),
                ],
            },
            {
                "id": "van_anh", "name": "Vạn Ảnh", "gloss": "Ten-Thousand Reflections",
                "small_name": "Ảnh Khí", "small": [("defense_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Đa Diện (Faceted Glass)", [("defense_pct", [], 2.5)]),
                    ("Soi Rõ (True Sight)", [("accuracy_pct", [], 2.5)]),
                    ("Vạn Chiếu (Myriad Glints)", [("block_rating", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Ảnh Phân Thân (Myriad Mirror Flash)", "Myriad Mirror Flash", "major",
                             "When you are hit by a crit, reflect 20% of the damage back and apply 1 Blinded stack for 2 s (once per 3 s)."),
                "minors": [
                    eff("Gương Nhỏ (Pocket Mirror)", "Pocket Mirror", "minor", "+8% resistance."),
                    eff("Nhận Chân Giả (Discern Illusion)", "Discern Illusion", "minor", "During exploration, mirror clarity reveals hidden flaws (+10% artifact defense)."),
                ],
            },
        ],
        "capstones": [
            cap("phan_chieu", "Nghiệp Kính Phản Chiếu (True Mirror of Karma)", "True Mirror of Karma", "keystone",
                "You return 35% of all damage you block back to the attacker and gain +15% double block chance.",
                "Your own attack speed (basic speed) is reduced by 12%."),
            cap("hoan_chu", "Hoàn Chú Minh Kính (Curse-Returning Glass)", "Curse-Returning Glass", "keystone",
                "Gain +40% curse reflection and +30% soul reflection; whenever you cleanse a debuff, deal 4% max health mirror damage to the foe.",
                "Your direct art damage is reduced by 12%."),
            cap("van_anh", "Sơ Chiếu Phản Thuẫn (Aegis of the First Reflection)", "Aegis of the First Reflection", "keystone",
                "Reflect the first hit of every 8 s back at 100% power and gain an 8% max health ward.",
                "Your evasion is reduced by 15%."),
        ],
    },
    # ------------------------------------------------------------------
    # 198. Áp Chế Đạo — Way of Sovereign Suppression (rules)
    # ------------------------------------------------------------------
    {
        "id": "ap_che",
        "name": "Áp Chế Đạo",
        "title": "Thiên Uy Trấn Áp",
        "gloss": "Way of Sovereign Suppression",
        "summary": "Heavy Dao-heart aura that taxes enemy arts, dampens foe accuracy and speed, and enforces sovereign law.",
        "category": "rules",
        "accent": "#5B3A70",
        "req": {},
        "silhouette": "sil_ap_che",
        "road_name": "Uy Áp Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Ngộ Áp Chế (First Glimpse of Sovereign Suppression)",
        "theme_stats": [
            "dao_tam", "resist_pct", "defense_pct", "status_resist_pct",
            "timer_resist_pct", "ward_efficiency_pct", "pierce_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "uy_ap", "name": "Uy Áp", "gloss": "Sovereign Pressure",
                "small_name": "Uy Khí", "small": [("dao_tam", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Trọng Uy (Heavy Presence)", [("dao_tam", [], 2.5)]),
                    ("Bất Động Uy (Unshaken Aura)", [("resist_pct", [], 2.5)]),
                    ("Áp Đảo (Overbearing Law)", [("dao_tam", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Uy Áp Đỉnh (Crushing Presence)", "Crushing Presence", "major",
                             "At fight start and every 6 s, apply 1 Weighed stack to the foe for 4 s."),
                "minors": [
                    eff("Trọng Khí (Heavy Aura)", "Heavy Aura", "minor", "+8% defense."),
                    eff("Định Uy (Firm Authority)", "Firm Authority", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "cam_tinh", "name": "Cấm Tĩnh", "gloss": "Silencing Decree",
                "small_name": "Cấm Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.0)],
                "notables": [
                    ("Cấm Ngôn (Forbid the Chant)", [("timer_resist_pct", [], 2.5)]),
                    ("Tĩnh Pháp (Still the Art)", [("status_resist_pct", [], 2.5)]),
                    ("Đoạn Quyết (Sever Command)", [("dao_tam", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Cấm Pháp Ngưng Hô (Decree of Silence)", "Decree of Silence", "major",
                             "When the foe fires an art, apply 1 Pressed stack for 3 s (once per 4 s)."),
                "minors": [
                    eff("Kháng Thời (Resist Delay)", "Resist Delay", "minor", "+12% timer resistance."),
                    eff("Án Mạch (Suppress Pulse)", "Suppress Pulse", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "hao_phi", "name": "Hao Phí", "gloss": "Taxing the Foe",
                "small_name": "Thuế Khí", "small": [("ward_efficiency_pct", [], 1.5), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Tăng Phí (Raise the Toll)", [("dao_tam", [], 2.5)]),
                    ("Thuế Pháp (Tax the Art)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Kiệt Khí (Drain Reserve)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Đạo Thuế Trừng Phạt (Sovereign Ward Toll)", "Sovereign Ward Toll", "major",
                             "Raise the foe's art linh lực cost by 15% and gain 2% max linh lực whenever the foe pays extra cost (once per 2 s)."),
                "minors": [
                    eff("Phạt Chi (Cost Penalty)", "Cost Penalty", "minor", "+10% ward efficiency."),
                    eff("Áp Giá (Heavy Tariff)", "Heavy Tariff", "minor", "In sect missions and diplomacy, sovereign authority grants +10% mission income."),
                ],
            },
            {
                "id": "tran_ap", "name": "Trấn Áp", "gloss": "Heavy Suppression",
                "small_name": "Trấn Khí", "small": [("defense_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Trấn Sơn (Anchor the Peak)", [("defense_pct", [], 2.5)]),
                    ("Phạt Nghịch (Strike the Defiant)", [("attack_pct", [], 2.5)]),
                    ("Uy Nghiêm (Stern Majesty)", [("resist_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Trấn Áp Quần Hùng (Suppress the Defiant)", "Suppress the Defiant", "major",
                             "Your hits against Weighed or Pressed foes deal +14% damage and apply 1 Exposed stack for 3 s (once per 2.5 s)."),
                "minors": [
                    eff("Uy Lực (Commanding Blow)", "Commanding Blow", "minor", "+8% attack."),
                    eff("Kiên Trấn (Steady Bastion)", "Steady Bastion", "minor", "+8% resistance."),
                ],
            },
            {
                "id": "thien_uy", "name": "Thiên Uy", "gloss": "Mandate of Heaven",
                "small_name": "Thiên Khí", "small": [("pierce_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Sắc Lệnh (Imperial Edict)", [("pierce_pct", [], 2.5)]),
                    ("Bất Khuất (Unbowed)", [("resist_pct", [], 2.5)]),
                    ("Thiên Pháp (Heavenly Law)", [("dao_tam", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Uy Vô Khuyết (Unquestioned Mandate)", "Unquestioned Mandate", "major",
                             "While above 60% health, gain +12% damage reduction and +12% pierce."),
                "minors": [
                    eff("Chế Ngự (Subdue)", "Subdue", "minor", "Hits have a 20% chance to apply 1 Slowed Time stack for 2 s (once per 3 s)."),
                    eff("Thẩm Trấn (Sovereign Bearing)", "Sovereign Bearing", "minor", "When taming spirit beasts, sovereign pressure aids submission (+10% taming chance)."),
                ],
            },
        ],
        "capstones": [
            cap("uy_ap", "Thiên Uy Cấm Ngôn (Imperial Mandate of Silence)", "Imperial Mandate of Silence", "keystone",
                "Every 8 s, apply Silence to the foe for 1.5 s and 2 Weighed stacks for 4 s.",
                "Your own art speed is reduced by 12%."),
            cap("hao_phi", "Đạo Pháp Trọng Thuế (Heavy Tribute of the Dao)", "Heavy Tribute of the Dao", "keystone",
                "Foe arts cost +25% more linh lực; whenever the foe casts an art, drain 4% of their current linh lực and gain a 6% max health ward (once per 3 s).",
                "Your basic attack speed is reduced by 12%."),
            cap("thien_uy", "Bất Khuất Uy Nghi (Unbowed Sovereign Aura)", "Unbowed Sovereign Aura", "keystone",
                "You are immune to Weighed, Pressed, and Silence, and gain +20% damage dealt against debuffed foes.",
                "Your evasion is reduced by 15%."),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("can_bang", "Absolute Scales"), ("cuong_vong", "Crown of Sacred Madness")),
    (("nguyen_vong", "Unbroken Great Vow"), ("ap_che", "Imperial Mandate of Silence")),
    (("tang_an", "First Strike from the Void"), ("phan_xa", "True Mirror of Karma")),
    (("bien_huyen", "Kaleidoscope of Nine Mists"), ("hoan_chuyen", "Nine-Turn Immortal Cycle")),
    (("cuong_vong", "Crown of Sacred Madness"), ("phan_xa", "True Mirror of Karma")),
    (("cuong_vong", "Crown of Sacred Madness"), ("tang_an", "First Strike from the Void")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("tang_an", "First Strike from the Void"): (["stealth"], []),
}

EFFECTS: dict[str, dict[str, Any]] = {
    # ==================================================================
    # 191. can_bang
    # ==================================================================
    "Scales of Mutual Measure": _dao_eff(
        "can_bang",
        "When your health share is lower than the foe's, gain +15% damage dealt and +12% healing.",
        [
            {"id": "eff:Scales of Mutual Measure dmg", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value_ref": "foe.hp_share"}], "do": [{"mod": {"dmg_more": 15, "healing": 12}}]},
        ],
    ),
    "Measured Poise": _dao_eff(
        "can_bang", "+8% defense and +8% resistance.",
        [{"id": "eff:Measured Poise", "on": "always", "do": [{"mod": {"L2": 8, "resist": 8}}]}],
    ),
    "Balanced Meridian": _dao_eff(
        "can_bang", "+10% status resistance.",
        [{"id": "eff:Balanced Meridian", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Balanced Qi Return": _dao_eff(
        "can_bang",
        "When you fire an art while below 50% linh lực, restore 6% max linh lực (once per 3 s).",
        [
            {"id": "eff:Balanced Qi Return", "on": "art_fired", "if": [{"read": "own.qi_share", "op": "<", "value": 0.5}], "limit": {"cooldown": 3.0}, "do": [{"gain_qi": {"pct_max": 6}}]},
        ],
    ),
    "Threshold Weight": _dao_eff(
        "can_bang", "+10% attack while above 50% health.",
        [{"id": "eff:Threshold Weight", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"L1": 10}}]}],
    ),
    "Regulated Breath": _dao_eff(
        "can_bang", "+10% linh lực regeneration.",
        [{"id": "eff:Regulated Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Fill the Low Valley": _dao_eff(
        "can_bang",
        "When you are hit below 45% health, heal 6% max health and gain a 6% max health ward (once per 5 s).",
        [
            {"id": "eff:Fill the Low Valley", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}], "limit": {"cooldown": 5.0}, "do": [{"heal": {"pct_max": 6}}, {"shield": {"pct_max": 6, "dur": 5}}]},
        ],
    ),
    "Gentle Recovery": _dao_eff(
        "can_bang", "+12% healing power.",
        [{"id": "eff:Gentle Recovery", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Balanced Cultivation": _world_eff(
        "can_bang", "During seclusion, steady qi circulation grants +12% cultivation speed.", "seclusion",
    ),
    "Curb the Runaway": _dao_eff(
        "can_bang",
        "Hits against foes above 70% health deal +14% damage and apply 1 Weighed stack for 4 s (once per 2 s).",
        [
            {"id": "eff:Curb the Runaway", "on": "hit_landed", "if": [{"read": "foe.hp_share", "op": ">", "value": 0.7}], "limit": {"cooldown": 2.0}, "do": [{"mod": {"dmg_more": 14, "for": 1}}, {"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Curb Momentum": _dao_eff(
        "can_bang", "When hit by a crit, reduce incoming crit damage by 18%.",
        [{"id": "eff:Curb Momentum", "on": "was_hit", "filter": {"is_crit": True}, "do": [{"mod": {"dampen_taken": 18, "for": 1}}]}],
    ),
    "Anchor the Mind": _dao_eff(
        "can_bang", "+8% ward efficiency.",
        [{"id": "eff:Anchor the Mind", "on": "always", "do": [{"mod": {"ward_pct": 8}}]}],
    ),
    "Hold the Center": _dao_eff(
        "can_bang",
        "Every 4 pulses, gain 1 Balance stack (cap 5); each stack grants +3% damage reduction and +3% damage dealt.",
        [
            {"id": "eff:Hold the Center tick", "on": "pulse", "do": [{"counter": {"id": "can_bang_pulse", "add": 1}}]},
            {"id": "eff:Hold the Center stack", "on": "pulse", "if": [{"read": "own.counter.can_bang_pulse", "op": ">=", "value": 4}], "do": [{"counter": {"id": "can_bang_pulse", "set": 0}}, {"counter": {"id": "can_bang_bal", "add": 1}}]},
            {"id": "eff:Hold the Center mod", "on": "always", "scale": {"read": "own.counter.can_bang_bal", "per": 1, "cap": 5}, "do": [{"mod": {"dampen_taken": 3, "dmg_more": 3}}]},
        ],
        counters=[{"id": "can_bang_pulse", "cap": 4}, {"id": "can_bang_bal", "cap": 5}],
    ),
    "Golden Mean": _dao_eff(
        "can_bang", "+6% max health and +6% max linh lực.",
        [{"id": "eff:Golden Mean", "on": "always", "do": [{"mod": {"L3": 6, "L4": 6}}]}],
    ),
    "Even Appraisal": _world_eff(
        "can_bang", "In market trades and negotiations, gain +10% mission income.", "missions",
    ),
    "Absolute Scales": _dao_eff(
        "can_bang",
        "When you take a hit exceeding 18% of your max health, dampen the excess by 40% and restore 4% max health (once per 4 s). Closes: Your own crits deal 20% less bonus crit damage.",
        [
            {"id": "eff:Absolute Scales hit", "on": "was_hit", "if": [{"read": "event.share", "op": ">=", "value": 0.18}], "limit": {"cooldown": 4.0}, "do": [{"mod": {"dampen_taken": 40, "for": 1}}, {"heal": {"pct_max": 4}}]},
            {"id": "eff:Absolute Scales close", "on": "always", "do": [{"mod": {"crit_mult": -20}}]},
        ],
    ),
    "Borrow Peak to Fill Valley": _dao_eff(
        "can_bang",
        "When your health is below 50%, siphon 4% of the foe's current linh lực and heal 5% max health every 3 pulses (once per 3 s). Closes: Your healing is reduced by 20% while above 75% health.",
        [
            {"id": "eff:Borrow Peak pulse", "on": "pulse", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}], "limit": {"cooldown": 3.0}, "do": [{"burn_qi": {"target": "foe", "pct_cur": 4}}, {"gain_qi": {"pct_max": 4}}, {"heal": {"pct_max": 5}}]},
            {"id": "eff:Borrow Peak close", "on": "always", "if": [{"read": "own.hp_share", "op": ">", "value": 0.75}], "do": [{"mod": {"healing": -20}}]},
        ],
    ),
    "Law of Mutual Restraint": _dao_eff(
        "can_bang",
        "When a foe gains a buff, strip 1 buff stack and grant yourself +10% resistance for 4 s (once per 4 s). Closes: You cannot gain haste above +25% basic speed.",
        [
            {"id": "eff:Law of Mutual Restraint strip", "on": "foe_art_fired", "limit": {"cooldown": 4.0}, "do": [{"strip": {"target": "foe", "count": 1}}, {"counter": {"id": "can_bang_restraint", "set": 1}}]},
            {"id": "eff:Law of Mutual Restraint mod", "on": "always", "if": [{"read": "own.counter.can_bang_restraint", "op": ">=", "value": 1}], "do": [{"mod": {"resist": 10}}]},
            {"id": "eff:Law of Mutual Restraint close", "on": "always", "do": [{"mod": {"speed_locked": 1}}]},
        ],
        counters=[{"id": "can_bang_restraint", "cap": 1, "dur": 4.0}],
    ),

    # ==================================================================
    # 192. nguyen_vong
    # ==================================================================
    "Devout Vow Stack": _dao_eff(
        "nguyen_vong",
        "Every 3 pulses, gain 1 Vow stack (cap 9); each stack grants +2% soul resistance and +2% healing.",
        [
            {"id": "eff:Devout Vow pulse", "on": "pulse", "do": [{"counter": {"id": "nguyen_vong_tick", "add": 1}}]},
            {"id": "eff:Devout Vow add", "on": "pulse", "if": [{"read": "own.counter.nguyen_vong_tick", "op": ">=", "value": 3}], "do": [{"counter": {"id": "nguyen_vong_tick", "set": 0}}, {"counter": {"id": "nguyen_vong_vow", "add": 1}}]},
            {"id": "eff:Devout Vow mod", "on": "always", "scale": {"read": "own.counter.nguyen_vong_vow", "per": 1, "cap": 9}, "do": [{"mod": {"soul_res": 2, "healing": 2}}]},
        ],
        counters=[{"id": "nguyen_vong_tick", "cap": 3}, {"id": "nguyen_vong_vow", "cap": 9}],
    ),
    "Incense of Mind": _dao_eff(
        "nguyen_vong", "+10% soul resistance.",
        [{"id": "eff:Incense of Mind", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "True Sincerity": _world_eff(
        "nguyen_vong", "+12% heart-demon resistance.", "tam_ma",
    ),
    "Prayer of Sweet Dew": _dao_eff(
        "nguyen_vong",
        "When you fire an art, heal 4% max health and cleanse 1 debuff stack (once per 3 s).",
        [
            {"id": "eff:Prayer of Sweet Dew", "on": "art_fired", "limit": {"cooldown": 3.0}, "do": [{"heal": {"pct_max": 4}}, {"cleanse": {"count": 1}}]},
        ],
    ),
    "Nurtured Prayer": _dao_eff(
        "nguyen_vong", "+12% healing power.",
        [{"id": "eff:Nurtured Prayer", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Quiet Spirit": _dao_eff(
        "nguyen_vong", "+10% linh lực regeneration.",
        [{"id": "eff:Quiet Spirit", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Unwavering Devotion": _dao_eff(
        "nguyen_vong",
        "While you hold a ward shield, gain +15% status resistance and +10% damage reduction.",
        [
            {"id": "eff:Unwavering Devotion", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}], "do": [{"mod": {"status_resist": 15, "dampen_taken": 10}}]},
        ],
    ),
    "Keep the Precept": _dao_eff(
        "nguyen_vong", "+10% ward efficiency.",
        [{"id": "eff:Keep the Precept", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Shrine Devotion": _world_eff(
        "nguyen_vong", "At world shrines, prayers grant +12% fortuitous encounter chance.", "world_shrine",
    ),
    "Answered Prayer": _dao_eff(
        "nguyen_vong",
        "On reaching 6 Vow stacks, immediately gain a 15% max health ward and +18% art speed for 6 s (once per 12 s).",
        [
            {"id": "eff:Answered Prayer proc", "on": "pulse", "if": [{"read": "own.counter.nguyen_vong_vow", "op": ">=", "value": 6}], "limit": {"cooldown": 12.0}, "do": [{"shield": {"pct_max": 15, "dur": 6}}, {"counter": {"id": "nguyen_vong_ans", "set": 1}}]},
            {"id": "eff:Answered Prayer mod", "on": "always", "if": [{"read": "own.counter.nguyen_vong_ans", "op": ">=", "value": 1}], "do": [{"mod": {"art_speed": 18}}]},
        ],
        counters=[{"id": "nguyen_vong_ans", "cap": 1, "dur": 6.0}],
    ),
    "Faithful Spark": _dao_eff(
        "nguyen_vong", "+8% soul damage.",
        [{"id": "eff:Faithful Spark", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Patient Vigil": _dao_eff(
        "nguyen_vong", "After 15 s of combat, gain +10% defense.",
        [{"id": "eff:Patient Vigil", "on": "always", "if": [{"read": "time", "op": ">=", "value": 15}], "do": [{"mod": {"L2": 10}}]}],
    ),
    "Serene Fulfillment": _dao_eff(
        "nguyen_vong",
        "Every 10 s in combat, restore 10% max linh lực and heal 8% max health.",
        [
            {"id": "eff:Serene Fulfillment", "on": "pulse", "limit": {"cooldown": 10.0}, "do": [{"gain_qi": {"pct_max": 10}}, {"heal": {"pct_max": 8}}]},
        ],
    ),
    "Peaceful Mind": _dao_eff(
        "nguyen_vong", "+8% resistance.",
        [{"id": "eff:Peaceful Mind", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Patient Grace": _world_eff(
        "nguyen_vong", "During breakthroughs, calm vows reduce heart-demon risk (+10% breakthrough stability).", "breakthrough",
    ),
    "Unbroken Great Vow": _dao_eff(
        "nguyen_vong",
        "Once per fight, when you would fall below 1 HP, refuse down, heal 25% max health, and gain a 20% max health ward. Closes: During the first 8 s of combat, you deal 18% less damage.",
        [
            {"id": "eff:Unbroken Great Vow save", "on": "down", "limit": {"per_fight": 1}, "do": [{"refuse_down": {"hp_pct": 25}}, {"shield": {"pct_max": 20, "dur": 8}}]},
            {"id": "eff:Unbroken Great Vow close", "on": "always", "if": [{"read": "time", "op": "<", "value": 8}], "do": [{"mod": {"dmg_more": -18}}]},
        ],
    ),
    "Miracle at the Ninth Breath": _dao_eff(
        "nguyen_vong",
        "At 9 Vow stacks, consume all Vow stacks to unleash a massive soul surge dealing +45% damage on your next art and restoring 15% max health. Closes: Max Vow stacks cannot exceed 9 and reset on activation.",
        [
            {"id": "eff:Miracle at the Ninth Breath proc", "on": "art_fired", "if": [{"read": "own.counter.nguyen_vong_vow", "op": ">=", "value": 9}], "do": [{"counter": {"id": "nguyen_vong_vow", "set": 0}}, {"mod": {"dmg_more": 45, "for": 1}}, {"heal": {"pct_max": 15}}]},
        ],
        counters=[{"id": "nguyen_vong_vow", "cap": 9}],
    ),
    "Lamp of Ten Thousand Prayers": _dao_eff(
        "nguyen_vong",
        "Every pulse after 12 s of combat grants +2% soul damage and +2% ward efficiency (up to 10 stacks). Closes: You cannot flee from battle once the lamp is lit.",
        [
            {"id": "eff:Lamp stack", "on": "pulse", "if": [{"read": "time", "op": ">=", "value": 12}], "do": [{"counter": {"id": "nguyen_vong_lamp", "add": 1}}]},
            {"id": "eff:Lamp mod", "on": "always", "scale": {"read": "own.counter.nguyen_vong_lamp", "per": 1, "cap": 10}, "do": [{"mod": {"x_soul": 2, "ward_pct": 2}}]},
            {"id": "eff:Lamp close", "on": "always", "if": [{"read": "time", "op": ">=", "value": 12}], "do": [{"mod": {"escape": -100}}]},
        ],
        counters=[{"id": "nguyen_vong_lamp", "cap": 10}],
    ),

    # ==================================================================
    # 193. cuong_vong
    # ==================================================================
    "Delirious Surge": _dao_eff(
        "cuong_vong",
        "Each crit grants 1 Frenzy stack (cap 6); each stack gives +4% crit damage and +3% basic speed.",
        [
            {"id": "eff:Delirious Surge crit", "on": "crit", "do": [{"counter": {"id": "cuong_vong_frenzy", "add": 1}}]},
            {"id": "eff:Delirious Surge mod", "on": "always", "scale": {"read": "own.counter.cuong_vong_frenzy", "per": 1, "cap": 6}, "do": [{"mod": {"crit_mult": 4, "basic_speed": 3}}]},
        ],
        counters=[{"id": "cuong_vong_frenzy", "cap": 6}],
    ),
    "Mad Laugh": _dao_eff(
        "cuong_vong", "+6% crit chance.",
        [{"id": "eff:Mad Laugh", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Frenzied Soul": _dao_eff(
        "cuong_vong", "+12% crit damage.",
        [{"id": "eff:Frenzied Soul", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Forsake Guard for Might": _dao_eff(
        "cuong_vong",
        "Gain +22% attack and +14% pierce, but your block rating is reduced by 20%.",
        [
            {"id": "eff:Forsake Guard for Might", "on": "always", "do": [{"mod": {"L1": 22, "pierce": 14, "block": -20}}]},
        ],
    ),
    "Fearless Abandon": _dao_eff(
        "cuong_vong", "+10% attack while below 65% health.",
        [{"id": "eff:Fearless Abandon", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.65}], "do": [{"mod": {"L1": 10}}]}],
    ),
    "Rip the Seam": _dao_eff(
        "cuong_vong", "+8% pierce.",
        [{"id": "eff:Rip the Seam", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Soul-Scorching Frenzy": _dao_eff(
        "cuong_vong",
        "Your crits apply 1 Ghost Fire stack to the foe for 4 s (once per 1.5 s) and restore 2% max linh lực.",
        [
            {"id": "eff:Soul-Scorching Frenzy", "on": "crit", "limit": {"cooldown": 1.5}, "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 4}}, {"gain_qi": {"pct_max": 2}}]},
        ],
    ),
    "Kindled Soul": _dao_eff(
        "cuong_vong", "+10% soul damage.",
        [{"id": "eff:Kindled Soul", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Ride the Demon": _world_eff(
        "cuong_vong", "During heart-demon trials, embrace frenzy to gain +10% heart-demon resistance.", "tam_ma",
    ),
    "Manic Tempo Flurry": _dao_eff(
        "cuong_vong",
        "While below 55% health, gain +20% basic speed and +15% art speed.",
        [
            {"id": "eff:Manic Tempo Flurry", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.55}], "do": [{"mod": {"basic_speed": 20, "art_speed": 15}}]},
        ],
    ),
    "Frantic Hands": _dao_eff(
        "cuong_vong", "+8% basic speed.",
        [{"id": "eff:Frantic Hands", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Relentless Pulse": _dao_eff(
        "cuong_vong", "+8% art speed.",
        [{"id": "eff:Relentless Pulse", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Ecstatic Self-Loss": _dao_eff(
        "cuong_vong",
        "Every 5th hit is a guaranteed crit dealing +20% bonus damage, but costs 2% current health.",
        [
            {"id": "eff:Ecstatic Self-Loss cnt", "on": "hit_landed", "do": [{"counter": {"id": "cuong_vong_fifth", "add": 1}}]},
            {"id": "eff:Ecstatic Self-Loss proc", "on": "hit_landed", "if": [{"read": "own.counter.cuong_vong_fifth", "op": ">=", "value": 5}], "do": [{"counter": {"id": "cuong_vong_fifth", "set": 0}}, {"mod": {"sure_crit": 1, "dmg_more": 20, "for": 1}}, {"burn_life": {"pct_cur": 2}}]},
        ],
        counters=[{"id": "cuong_vong_fifth", "cap": 5}],
    ),
    "Fevered Lifeblood": _dao_eff(
        "cuong_vong",
        "Your crits heal 1.5% max health (once per 1.5 s).",
        [{"id": "eff:Fevered Lifeblood", "on": "crit", "limit": {"cooldown": 1.5}, "do": [{"heal": {"pct_max": 1.5}}]}],
    ),
    "Obsessive Drive": _world_eff(
        "cuong_vong", "In hunting and bounty hunts, fierce frenzy grants +10% mission income.", "hunting",
    ),
    "Crown of Sacred Madness": _dao_eff(
        "cuong_vong",
        "Gain +15% crit chance and +35% crit damage; every crit grants +5% art speed for 3 s (cap 3 stacks). Closes: Your evasion and block rating are reduced by 20%.",
        [
            {"id": "eff:Crown of Sacred Madness base", "on": "always", "do": [{"mod": {"crit": 15, "crit_mult": 35, "evade": -20, "block": -20}}]},
            {"id": "eff:Crown of Sacred Madness crit", "on": "crit", "do": [{"counter": {"id": "cuong_vong_crown", "add": 1}}]},
            {"id": "eff:Crown of Sacred Madness spd", "on": "always", "scale": {"read": "own.counter.cuong_vong_crown", "per": 1, "cap": 3}, "do": [{"mod": {"art_speed": 5}}]},
        ],
        counters=[{"id": "cuong_vong_crown", "cap": 3, "dur": 3.0}],
    ),
    "Soul-Burning Ecstasy": _dao_eff(
        "cuong_vong",
        "Your arts cost 25% less linh lực and deal +25% soul damage, burning 3% current health on cast. Closes: Your healing received from pills and arts is reduced by 25%.",
        [
            {"id": "eff:Soul-Burning Ecstasy base", "on": "always", "do": [{"mod": {"cost_red": 0.25, "x_soul": 25, "heal_taken": -25}}]},
            {"id": "eff:Soul-Burning Ecstasy cast", "on": "art_fired", "do": [{"burn_life": {"pct_cur": 3}}]},
        ],
    ),
    "Edge of Unchecked Ruin": _dao_eff(
        "cuong_vong",
        "Below 40% health, gain +35% damage dealt and +25% basic speed. Closes: You lose all ward shields when dropping below 40% health.",
        [
            {"id": "eff:Edge of Unchecked Ruin", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}], "do": [{"mod": {"dmg_more": 35, "basic_speed": 25}}]},
            {"id": "eff:Edge of Unchecked Ruin close", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}], "do": [{"strip": {"target": "own", "kind": "ward", "count": 99}}]},
        ],
    ),

    # ==================================================================
    # 194. tang_an
    # ==================================================================
    "Veiled Opening": _dao_eff(
        "tang_an",
        "At fight start, gain Veiled for 4 s and +18% evade for the first 6 s.",
        [
            {"id": "eff:Veiled Opening start", "on": "fight_start", "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Veiled Opening mod", "on": "always", "if": [{"read": "time", "op": "<", "value": 6}], "do": [{"mod": {"evade": 18}}]},
        ],
    ),
    "Masked Presence": _dao_eff(
        "tang_an", "+6% evade.",
        [{"id": "eff:Masked Presence", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Silent Step": _world_eff(
        "tang_an", "+10% stealth.", "travel",
    ),
    "Dusk-Mist Concealment": _dao_eff(
        "tang_an",
        "When you evade an attack, apply 1 Fogged stack to the foe for 3 s and restore 2% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Dusk-Mist Concealment", "on": "evaded", "limit": {"cooldown": 1.5}, "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}, {"gain_qi": {"pct_max": 2}}]},
        ],
    ),
    "Slip Aside": _dao_eff(
        "tang_an", "+8% evade while above 50% health.",
        [{"id": "eff:Slip Aside", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"evade": 8}}]}],
    ),
    "Deep Dusk": _world_eff(
        "tang_an", "While traveling, concealment lowers encounter danger (+10% escape chance).", "travel",
    ),
    "Cicada Shadow Slip": _dao_eff(
        "tang_an",
        "When struck below 50% health, gain Veiled for 3 s and cleanse 1 Snared or Bound stack (once per 8 s).",
        [
            {"id": "eff:Cicada Shadow Slip", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}], "limit": {"cooldown": 8.0}, "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}, {"cleanse": {"count": 1}}]},
        ],
    ),
    "Vanishing Step": _dao_eff(
        "tang_an", "+12% escape chance.",
        [{"id": "eff:Vanishing Step", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Shadow Recovery": _dao_eff(
        "tang_an",
        "While Veiled, heal 2% max health per second.",
        [{"id": "eff:Shadow Recovery", "on": "pulse", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "limit": {"cooldown": 1.0}, "do": [{"heal": {"pct_max": 2}}]}],
    ),
    "Shadow-Veil Ambush": _dao_eff(
        "tang_an",
        "Hits landed while Veiled gain +25% crit chance and apply 1 Off Guard stack for 3 s.",
        [
            {"id": "eff:Shadow-Veil Ambush mod", "on": "always", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"crit": 25}}]},
            {"id": "eff:Shadow-Veil Ambush hit", "on": "hit_landed", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Hidden Edge": _dao_eff(
        "tang_an", "+8% pierce.",
        [{"id": "eff:Hidden Edge", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Aim at the Seam": _dao_eff(
        "tang_an", "+10% accuracy.",
        [{"id": "eff:Aim at the Seam", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Formless Stillness": _dao_eff(
        "tang_an",
        "Every 3 evaded attacks grant 1 Shadow stack (cap 4); each stack gives +5% crit damage and +3% evade.",
        [
            {"id": "eff:Formless Stillness ev", "on": "evaded", "do": [{"counter": {"id": "tang_an_ev_cnt", "add": 1}}]},
            {"id": "eff:Formless Stillness add", "on": "evaded", "if": [{"read": "own.counter.tang_an_ev_cnt", "op": ">=", "value": 3}], "do": [{"counter": {"id": "tang_an_ev_cnt", "set": 0}}, {"counter": {"id": "tang_an_shd", "add": 1}}]},
            {"id": "eff:Formless Stillness mod", "on": "always", "scale": {"read": "own.counter.tang_an_shd", "per": 1, "cap": 4}, "do": [{"mod": {"crit_mult": 5, "evade": 3}}]},
        ],
        counters=[{"id": "tang_an_ev_cnt", "cap": 3}, {"id": "tang_an_shd", "cap": 4}],
    ),
    "Merge with Night": _dao_eff(
        "tang_an", "+6% basic speed.",
        [{"id": "eff:Merge with Night", "on": "always", "do": [{"mod": {"basic_speed": 6}}]}],
    ),
    "Hidden Aura": _world_eff(
        "tang_an", "In Secret Domains, concealed steps help you slip past traps (+10% stealth).", "events",
    ),
    "Cloak of Starless Night": _dao_eff(
        "tang_an",
        "Every 6 s, automatically gain Veiled for 2.5 s; while Veiled, gain +20% evade and +15% resistance. Closes: Your block rating is reduced by 25%.",
        [
            {"id": "eff:Cloak of Starless Night veil", "on": "pulse", "limit": {"cooldown": 6.0}, "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2.5}}]},
            {"id": "eff:Cloak of Starless Night mod", "on": "always", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"evade": 20, "resist": 15}}]},
            {"id": "eff:Cloak of Starless Night close", "on": "always", "do": [{"mod": {"block": -25}}]},
        ],
    ),
    "First Strike from the Void": _dao_eff(
        "tang_an",
        "Your first hit out of Veiled is a guaranteed crit dealing +40% damage and +20% pierce. Closes: Landing a crit immediately ends Veiled.",
        [
            {"id": "eff:First Strike mod", "on": "hit_landed", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"sure_crit": 1, "dmg_more": 40, "pierce": 20, "for": 1}}]},
            {"id": "eff:First Strike close", "on": "crit", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"strip": {"target": "own", "status": "veiled", "count": 99}}]},
        ],
    ),
    "Vanishing Breath": _dao_eff(
        "tang_an",
        "Evading an attack triggers a free ambush hit (c_trig 0.35, once per 1.5 s) and restores 3% max health. Closes: Your max health is reduced by 10%.",
        [
            {"id": "eff:Vanishing Breath ev", "on": "evaded", "limit": {"cooldown": 1.5}, "do": [{"free_hit": {"c_trig": 0.35}}, {"heal": {"pct_max": 3}}]},
            {"id": "eff:Vanishing Breath close", "on": "always", "do": [{"mod": {"L3": -10}}]},
        ],
    ),

    # ==================================================================
    # 195. bien_huyen
    # ==================================================================
    "Phantasmal Haze": _dao_eff(
        "bien_huyen",
        "When you fire an art, apply 1 Fogged stack to the foe for 3 s (once per 2 s) and gain +8% evade for 3 s.",
        [
            {"id": "eff:Phantasmal Haze art", "on": "art_fired", "limit": {"cooldown": 2.0}, "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}, {"counter": {"id": "bien_huyen_haze", "set": 1}}]},
            {"id": "eff:Phantasmal Haze mod", "on": "always", "if": [{"read": "own.counter.bien_huyen_haze", "op": ">=", "value": 1}], "do": [{"mod": {"evade": 8}}]},
        ],
        counters=[{"id": "bien_huyen_haze", "cap": 1, "dur": 3.0}],
    ),
    "Fleeting Glint": _dao_eff(
        "bien_huyen", "+8% elemental affinity.",
        [{"id": "eff:Fleeting Glint", "on": "always", "do": [{"mod": {"L5": 8}}]}],
    ),
    "Mirage Step": _dao_eff(
        "bien_huyen", "+6% evade.",
        [{"id": "eff:Mirage Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Shifting Aegis": _dao_eff(
        "bien_huyen",
        "Every 4 s, cycle a mystic ward granting 5% max health ward and +10% resistance for 4 s.",
        [
            {"id": "eff:Shifting Aegis ward", "on": "pulse", "limit": {"cooldown": 4.0}, "do": [{"shield": {"pct_max": 5, "dur": 4}}, {"counter": {"id": "bien_huyen_aegis", "set": 1}}]},
            {"id": "eff:Shifting Aegis mod", "on": "always", "if": [{"read": "own.counter.bien_huyen_aegis", "op": ">=", "value": 1}], "do": [{"mod": {"resist": 10}}]},
        ],
        counters=[{"id": "bien_huyen_aegis", "cap": 1, "dur": 4.0}],
    ),
    "Fluid Cast": _dao_eff(
        "bien_huyen", "+8% art speed.",
        [{"id": "eff:Fluid Cast", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Adaptive Guard": _dao_eff(
        "bien_huyen", "+8% resistance.",
        [{"id": "eff:Adaptive Guard", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Dazzling Mist": _dao_eff(
        "bien_huyen",
        "Your crits apply 1 Blinded stack to the foe for 2.5 s (once per 2.5 s).",
        [
            {"id": "eff:Dazzling Mist", "on": "crit", "limit": {"cooldown": 2.5}, "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2.5}}]},
        ],
    ),
    "See Through Mist": _dao_eff(
        "bien_huyen", "+10% accuracy.",
        [{"id": "eff:See Through Mist", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Gather Mist": _dao_eff(
        "bien_huyen", "+10% ward efficiency.",
        [{"id": "eff:Gather Mist", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Twin-Aspect Shift": _dao_eff(
        "bien_huyen",
        "Hits against Fogged or Blinded foes deal +15% damage and restore 1.5% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Twin-Aspect Shift", "on": "hit_landed", "if": [{"any": [{"read": "foe.status.fogged", "op": ">=", "value": 1}, {"read": "foe.status.blinded", "op": ">=", "value": 1}]}], "limit": {"cooldown": 1.5}, "do": [{"mod": {"dmg_more": 15, "for": 1}}, {"gain_qi": {"pct_max": 1.5}}]},
        ],
    ),
    "Mysterious Mind": _dao_eff(
        "bien_huyen", "+10% status resistance.",
        [{"id": "eff:Mysterious Mind", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Read the Omen": _world_eff(
        "bien_huyen", "When learning complex arts, shifting insight grants +10% technique mastery gain.", "technique_mastery",
    ),
    "Elusive Afterimage": _dao_eff(
        "bien_huyen",
        "When you are hit by an art, gain +15% evade for 3 s and leave a decoy (once per 8 s).",
        [
            {"id": "eff:Elusive Afterimage hit", "on": "was_hit", "filter": {"kind": "art"}, "limit": {"cooldown": 8.0}, "do": [{"decoy": {"hp_pct": 10, "dur": 3}}, {"counter": {"id": "bien_huyen_after", "set": 1}}]},
            {"id": "eff:Elusive Afterimage mod", "on": "always", "if": [{"read": "own.counter.bien_huyen_after", "op": ">=", "value": 1}], "do": [{"mod": {"evade": 15}}]},
        ],
        counters=[{"id": "bien_huyen_after", "cap": 1, "dur": 3.0}],
    ),
    "Light Frame": _dao_eff(
        "bien_huyen", "+6% evade.",
        [{"id": "eff:Light Frame", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Read the Mist": _world_eff(
        "bien_huyen", "During travel through misty wilds, gain +10% travel speed.", "travel",
    ),
    "Kaleidoscope of Nine Mists": _dao_eff(
        "bien_huyen",
        "Foes afflicted with Fogged or Blinded deal 18% less damage to you and take +18% elemental damage from your arts. Closes: Your physical basic attacks deal 15% less damage.",
        [
            {"id": "eff:Kaleidoscope dmg", "on": "always", "if": [{"any": [{"read": "foe.status.fogged", "op": ">=", "value": 1}, {"read": "foe.status.blinded", "op": ">=", "value": 1}]}], "do": [{"mod": {"dampen_taken": 18, "L5": 18}}]},
            {"id": "eff:Kaleidoscope close", "on": "always", "do": [{"mod": {"basic_coef": -15}}]},
        ],
    ),
    "Ever-Shifting Ward": _dao_eff(
        "bien_huyen",
        "Every 5 s, refresh a 10% max health ward and cleanse 1 random debuff stack. Closes: Your armor and block rating are reduced by 20%.",
        [
            {"id": "eff:Ever-Shifting Ward pulse", "on": "pulse", "limit": {"cooldown": 5.0}, "do": [{"shield": {"pct_max": 10, "dur": 5}}, {"cleanse": {"count": 1}}]},
            {"id": "eff:Ever-Shifting Ward close", "on": "always", "do": [{"mod": {"L2": -20, "block": -20}}]},
        ],
    ),
    "Mirage of the Unseen Star": _dao_eff(
        "bien_huyen",
        "Each time you evade, gain 1 Mirage stack (cap 5); at 5 stacks, your next art deals +35% damage and applies Blinded for 3 s. Closes: Mirage stacks reset to 0 if you are hit by a crit.",
        [
            {"id": "eff:Mirage ev", "on": "evaded", "do": [{"counter": {"id": "bien_huyen_mirage", "add": 1}}]},
            {"id": "eff:Mirage burst", "on": "art_fired", "if": [{"read": "own.counter.bien_huyen_mirage", "op": ">=", "value": 5}], "do": [{"counter": {"id": "bien_huyen_mirage", "set": 0}}, {"mod": {"dmg_more": 35, "for": 1}}, {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Mirage close", "on": "was_hit", "filter": {"is_crit": True}, "do": [{"counter": {"id": "bien_huyen_mirage", "set": 0}}]},
        ],
        counters=[{"id": "bien_huyen_mirage", "cap": 5}],
    ),

    # ==================================================================
    # 196. hoan_chuyen
    # ==================================================================
    "First-Turn Vitality": _dao_eff(
        "hoan_chuyen",
        "Every 2 pulses, gain 1 Revolution stack (cap 9); each stack grants +2% healing and +2% defense.",
        [
            {"id": "eff:First-Turn tick", "on": "pulse", "do": [{"counter": {"id": "hoan_chuyen_tick", "add": 1}}]},
            {"id": "eff:First-Turn add", "on": "pulse", "if": [{"read": "own.counter.hoan_chuyen_tick", "op": ">=", "value": 2}], "do": [{"counter": {"id": "hoan_chuyen_tick", "set": 0}}, {"counter": {"id": "hoan_chuyen_rev", "add": 1}}]},
            {"id": "eff:First-Turn mod", "on": "always", "scale": {"read": "own.counter.hoan_chuyen_rev", "per": 1, "cap": 9}, "do": [{"mod": {"healing": 2, "L2": 2}}]},
        ],
        counters=[{"id": "hoan_chuyen_tick", "cap": 2}, {"id": "hoan_chuyen_rev", "cap": 9}],
    ),
    "Surging Lifeblood": _dao_eff(
        "hoan_chuyen", "+8% max health.",
        [{"id": "eff:Surging Lifeblood", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Circulating Warmth": _dao_eff(
        "hoan_chuyen", "+12% health regeneration.",
        [{"id": "eff:Circulating Warmth", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Cyclical Restoration": _dao_eff(
        "hoan_chuyen",
        "When you reach 9 Revolution stacks, consume them to heal 14% max health and restore 12% max linh lực.",
        [
            {"id": "eff:Cyclical Restoration", "on": "pulse", "if": [{"read": "own.counter.hoan_chuyen_rev", "op": ">=", "value": 9}], "do": [{"counter": {"id": "hoan_chuyen_rev", "set": 0}}, {"heal": {"pct_max": 14}}, {"gain_qi": {"pct_max": 12}}]},
        ],
        counters=[{"id": "hoan_chuyen_rev", "cap": 9}],
    ),
    "Sustained Breath": _dao_eff(
        "hoan_chuyen", "+10% linh lực regeneration.",
        [{"id": "eff:Sustained Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Nourished Frame": _dao_eff(
        "hoan_chuyen", "+10% healing received.",
        [{"id": "eff:Nourished Frame", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Shedding the Husk": _dao_eff(
        "hoan_chuyen",
        "When you complete a 9-Revolution cycle, cleanse 2 debuff stacks and gain +12% attack for 6 s.",
        [
            {"id": "eff:Shedding the Husk proc", "on": "pulse", "if": [{"read": "own.counter.hoan_chuyen_rev", "op": ">=", "value": 9}], "do": [{"cleanse": {"count": 2}}, {"counter": {"id": "hoan_chuyen_husk", "set": 1}}]},
            {"id": "eff:Shedding the Husk mod", "on": "always", "if": [{"read": "own.counter.hoan_chuyen_husk", "op": ">=", "value": 1}], "do": [{"mod": {"L1": 12}}]},
        ],
        counters=[{"id": "hoan_chuyen_husk", "cap": 1, "dur": 6.0}],
    ),
    "Preserve Years": _world_eff(
        "hoan_chuyen", "+8% lifespan.", "lifespan",
    ),
    "Cycle Tempering": _world_eff(
        "hoan_chuyen", "During seclusion, cyclical breathing grants +8% cultivation speed.", "seclusion",
    ),
    "Marrow-Reforging Pulse": _dao_eff(
        "hoan_chuyen",
        "When you are hit below 50% health, immediately gain 2 Revolution stacks and heal 4% max health (once per 4 s).",
        [
            {"id": "eff:Marrow-Reforging Pulse", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}], "limit": {"cooldown": 4.0}, "do": [{"counter": {"id": "hoan_chuyen_rev", "add": 2}}, {"heal": {"pct_max": 4}}]},
        ],
        counters=[{"id": "hoan_chuyen_rev", "cap": 9}],
    ),
    "Enduring Body": _dao_eff(
        "hoan_chuyen", "+8% defense.",
        [{"id": "eff:Enduring Body", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Absorb Elixir": _world_eff(
        "hoan_chuyen", "+10% pill effectiveness.", "preparation",
    ),
    "Ninth-Revolution Ascent": _dao_eff(
        "hoan_chuyen",
        "Each completed 9-Revolution cycle grants 1 Ascent stack (cap 3); each stack gives +6% max health and +6% damage dealt.",
        [
            {"id": "eff:Ninth-Revolution Ascent add", "on": "pulse", "if": [{"read": "own.counter.hoan_chuyen_rev", "op": ">=", "value": 9}], "do": [{"counter": {"id": "hoan_chuyen_ascent", "add": 1}}]},
            {"id": "eff:Ninth-Revolution Ascent mod", "on": "always", "scale": {"read": "own.counter.hoan_chuyen_ascent", "per": 1, "cap": 3}, "do": [{"mod": {"L3": 6, "dmg_more": 6}}]},
        ],
        counters=[{"id": "hoan_chuyen_ascent", "cap": 3}],
    ),
    "Returning Tide": _dao_eff(
        "hoan_chuyen", "+10% healing power.",
        [{"id": "eff:Returning Tide", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Nurture Herbs": _world_eff(
        "hoan_chuyen", "In herb fields, vital cycles nourish roots (+10% herb growth).", "herb_field",
    ),
    "Nine-Turn Immortal Cycle": _dao_eff(
        "hoan_chuyen",
        "Revolution cycles complete at 6 stacks instead of 9, and each cycle restores 12% max health and grants a 10% max health ward. Closes: Your burst damage on single hits is reduced by 12%.",
        [
            {"id": "eff:Nine-Turn Cycle proc", "on": "pulse", "if": [{"read": "own.counter.hoan_chuyen_rev", "op": ">=", "value": 6}], "do": [{"counter": {"id": "hoan_chuyen_rev", "set": 0}}, {"heal": {"pct_max": 12}}, {"shield": {"pct_max": 10, "dur": 6}}]},
            {"id": "eff:Nine-Turn Cycle close", "on": "always", "do": [{"mod": {"dmg_more": -12}}]},
        ],
        counters=[{"id": "hoan_chuyen_rev", "cap": 9}],
    ),
    "Marrow-Reforging Tide": _dao_eff(
        "hoan_chuyen",
        "Whenever you heal, 35% of overhealing converts into a ward shield (up to 25% max health). Closes: Your evasion is reduced by 15%.",
        [
            {"id": "eff:Marrow-Reforging Tide overheal", "on": "heal_overflow", "do": [{"shield": {"pct_max": 5, "dur": 5}}]},
            {"id": "eff:Marrow-Reforging Tide close", "on": "always", "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Unbroken Wheel of Renewal": _dao_eff(
        "hoan_chuyen",
        "Once per fight, if you would be downed after completing at least 1 cycle, revive with 30% max health and 20% max linh lực. Closes: Your opening art speed during the first 6 s is reduced by 15%.",
        [
            {"id": "eff:Unbroken Wheel save", "on": "down", "if": [{"read": "own.counter.hoan_chuyen_ascent", "op": ">=", "value": 1}], "limit": {"per_fight": 1}, "do": [{"refuse_down": {"hp_pct": 30}}, {"gain_qi": {"pct_max": 20}}]},
            {"id": "eff:Unbroken Wheel close", "on": "always", "if": [{"read": "time", "op": "<", "value": 6}], "do": [{"mod": {"art_speed": -15}}]},
        ],
    ),

    # ==================================================================
    # 197. phan_xa
    # ==================================================================
    "Spotless Mirror Guard": _dao_eff(
        "phan_xa",
        "Gain +12% block rating; blocking a hit restores 2% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Spotless Mirror Guard mod", "on": "always", "do": [{"mod": {"block": 12}}]},
            {"id": "eff:Spotless Mirror Guard blk", "on": "blocked", "limit": {"cooldown": 1.5}, "do": [{"gain_qi": {"pct_max": 2}}]},
        ],
    ),
    "Flat Mirror": _dao_eff(
        "phan_xa", "+8% block rating.",
        [{"id": "eff:Flat Mirror", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Mirror Steadiness": _dao_eff(
        "phan_xa", "+8% defense.",
        [{"id": "eff:Mirror Steadiness", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Mirror Rebound": _dao_eff(
        "phan_xa",
        "When you block an attack, return 25% of the blocked damage to the attacker and grant +8% defense for 3 s.",
        [
            {"id": "eff:Mirror Rebound blk", "on": "blocked", "do": [{"return_damage": {"pct_blocked": 25}}, {"counter": {"id": "phan_xa_reb", "set": 1}}]},
            {"id": "eff:Mirror Rebound mod", "on": "always", "if": [{"read": "own.counter.phan_xa_reb", "op": ">=", "value": 1}], "do": [{"mod": {"L2": 8}}]},
        ],
        counters=[{"id": "phan_xa_reb", "cap": 1, "dur": 3.0}],
    ),
    "Deflect": _dao_eff(
        "phan_xa", "+10% body shield.",
        [{"id": "eff:Deflect", "on": "always", "do": [{"mod": {"body_stops_chaos": 10}}]}],
    ),
    "Mirror Glare": _dao_eff(
        "phan_xa", "+8% accuracy.",
        [{"id": "eff:Mirror Glare", "on": "always", "do": [{"mod": {"acc": 8}}]}],
    ),
    "Curse Reflection": _dao_eff(
        "phan_xa",
        "Gain +20% curse reflection and +15% soul damage reflection.",
        [
            {"id": "eff:Curse Reflection", "on": "always", "do": [{"mod": {"curse_reflect": 20, "soul_reflect": 15}}]},
        ],
    ),
    "Ward Off Hex": _dao_eff(
        "phan_xa", "+10% status resistance.",
        [{"id": "eff:Ward Off Hex", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Clear Heart": _dao_eff(
        "phan_xa", "+10% soul resistance.",
        [{"id": "eff:Clear Heart", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Ward Rebound": _dao_eff(
        "phan_xa",
        "When your ward absorbs damage, return 18% of the absorbed damage to the attacker (once per 1 s).",
        [
            {"id": "eff:Ward Rebound", "on": "ward_absorbed", "limit": {"cooldown": 1.0}, "do": [{"return_damage": {"pct_absorbed": 18}}]},
        ],
    ),
    "Gilded Frame": _dao_eff(
        "phan_xa", "+10% ward efficiency.",
        [{"id": "eff:Gilded Frame", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Mirror Talisman": _world_eff(
        "phan_xa", "When crafting talismans, clear reflection improves line work (+10% talisman power).", "talisman_craft",
    ),
    "Myriad Mirror Flash": _dao_eff(
        "phan_xa",
        "When you are hit by a crit, reflect 20% of the damage back and apply 1 Blinded stack for 2 s (once per 3 s).",
        [
            {"id": "eff:Myriad Mirror Flash", "on": "was_hit", "filter": {"is_crit": True}, "limit": {"cooldown": 3.0}, "do": [{"return_damage": {"pct_taken": 20}}, {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}}]},
        ],
    ),
    "Pocket Mirror": _dao_eff(
        "phan_xa", "+8% resistance.",
        [{"id": "eff:Pocket Mirror", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Discern Illusion": _world_eff(
        "phan_xa", "During exploration, mirror clarity reveals hidden flaws (+10% artifact defense).", "equip",
    ),
    "True Mirror of Karma": _dao_eff(
        "phan_xa",
        "You return 35% of all damage you block back to the attacker and gain +15% double block chance. Closes: Your own attack speed (basic speed) is reduced by 12%.",
        [
            {"id": "eff:True Mirror of Karma mod", "on": "always", "do": [{"mod": {"double_block": 15, "basic_speed": -12}}]},
            {"id": "eff:True Mirror of Karma blk", "on": "blocked", "do": [{"return_damage": {"pct_blocked": 35}}]},
        ],
    ),
    "Curse-Returning Glass": _dao_eff(
        "phan_xa",
        "Gain +40% curse reflection and +30% soul reflection; whenever you cleanse a debuff, deal 4% max health mirror damage to the foe. Closes: Your direct art damage is reduced by 12%.",
        [
            {"id": "eff:Curse-Returning Glass mod", "on": "always", "do": [{"mod": {"curse_reflect": 40, "soul_reflect": 30, "dmg_more": -12}}]},
            {"id": "eff:Curse-Returning Glass cln", "on": "cleansed", "do": [{"return_damage": {"pct_max": 4}}]},
        ],
    ),
    "Aegis of the First Reflection": _dao_eff(
        "phan_xa",
        "Reflect the first hit of every 8 s back at 100% power and gain an 8% max health ward. Closes: Your evasion is reduced by 15%.",
        [
            {"id": "eff:Aegis Reflection mod", "on": "always", "do": [{"mod": {"reflect_first": 1, "evade": -15}}]},
            {"id": "eff:Aegis Reflection ward", "on": "pulse", "limit": {"cooldown": 8.0}, "do": [{"shield": {"pct_max": 8, "dur": 6}}]},
        ],
    ),

    # ==================================================================
    # 198. ap_che
    # ==================================================================
    "Crushing Presence": _dao_eff(
        "ap_che",
        "At fight start and every 6 s, apply 1 Weighed stack to the foe for 4 s.",
        [
            {"id": "eff:Crushing Presence start", "on": "fight_start", "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Crushing Presence pulse", "on": "pulse", "limit": {"cooldown": 6.0}, "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Heavy Aura": _dao_eff(
        "ap_che", "+8% defense.",
        [{"id": "eff:Heavy Aura", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Firm Authority": _dao_eff(
        "ap_che", "+10% status resistance.",
        [{"id": "eff:Firm Authority", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Decree of Silence": _dao_eff(
        "ap_che",
        "When the foe fires an art, apply 1 Pressed stack for 3 s (once per 4 s).",
        [
            {"id": "eff:Decree of Silence", "on": "foe_art_fired", "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Resist Delay": _dao_eff(
        "ap_che", "+12% timer resistance.",
        [{"id": "eff:Resist Delay", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Suppress Pulse": _dao_eff(
        "ap_che", "+8% pierce.",
        [{"id": "eff:Suppress Pulse", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Sovereign Ward Toll": _dao_eff(
        "ap_che",
        "Raise the foe's art linh lực cost by 15% and gain 2% max linh lực whenever the foe pays extra cost (once per 2 s).",
        [
            {"id": "eff:Sovereign Ward Toll mod", "on": "always", "do": [{"mod": {"ward_bill": 15}}]},
            {"id": "eff:Sovereign Ward Toll gain", "on": "foe_cost_extra", "limit": {"cooldown": 2.0}, "do": [{"gain_qi": {"pct_max": 2}}]},
        ],
    ),
    "Cost Penalty": _dao_eff(
        "ap_che", "+10% ward efficiency.",
        [{"id": "eff:Cost Penalty", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Heavy Tariff": _world_eff(
        "ap_che", "In sect missions and diplomacy, sovereign authority grants +10% mission income.", "missions",
    ),
    "Suppress the Defiant": _dao_eff(
        "ap_che",
        "Your hits against Weighed or Pressed foes deal +14% damage and apply 1 Exposed stack for 3 s (once per 2.5 s).",
        [
            {"id": "eff:Suppress the Defiant", "on": "hit_landed", "if": [{"any": [{"read": "foe.status.weighed", "op": ">=", "value": 1}, {"read": "foe.status.pressed", "op": ">=", "value": 1}]}], "limit": {"cooldown": 2.5}, "do": [{"mod": {"dmg_more": 14, "for": 1}}, {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Commanding Blow": _dao_eff(
        "ap_che", "+8% attack.",
        [{"id": "eff:Commanding Blow", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Steady Bastion": _dao_eff(
        "ap_che", "+8% resistance.",
        [{"id": "eff:Steady Bastion", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unquestioned Mandate": _dao_eff(
        "ap_che",
        "While above 60% health, gain +12% damage reduction and +12% pierce.",
        [
            {"id": "eff:Unquestioned Mandate", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}], "do": [{"mod": {"dampen_taken": 12, "pierce": 12}}]},
        ],
    ),
    "Subdue": _dao_eff(
        "ap_che",
        "Hits have a 20% chance to apply 1 Slowed Time stack for 2 s (once per 3 s).",
        [
            {"id": "eff:Subdue", "on": "hit_landed", "chance": 0.2, "limit": {"cooldown": 3.0}, "do": [{"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 2}}]},
        ],
    ),
    "Sovereign Bearing": _world_eff(
        "ap_che", "When taming spirit beasts, sovereign pressure aids submission (+10% taming chance).", "spirit_beast",
    ),
    "Imperial Mandate of Silence": _dao_eff(
        "ap_che",
        "Every 8 s, apply Silence to the foe for 1.5 s and 2 Weighed stacks for 4 s. Closes: Your own art speed is reduced by 12%.",
        [
            {"id": "eff:Imperial Mandate pulse", "on": "pulse", "limit": {"cooldown": 8.0}, "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}}, {"status": {"target": "foe", "id": "weighed", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Imperial Mandate close", "on": "always", "do": [{"mod": {"art_speed": -12}}]},
        ],
    ),
    "Heavy Tribute of the Dao": _dao_eff(
        "ap_che",
        "Foe arts cost +25% more linh lực; whenever the foe casts an art, drain 4% of their current linh lực and gain a 6% max health ward (once per 3 s). Closes: Your basic attack speed is reduced by 12%.",
        [
            {"id": "eff:Heavy Tribute mod", "on": "always", "do": [{"mod": {"ward_bill": 25, "basic_speed": -12}}]},
            {"id": "eff:Heavy Tribute cast", "on": "foe_art_fired", "limit": {"cooldown": 3.0}, "do": [{"burn_qi": {"target": "foe", "pct_cur": 4}}, {"shield": {"pct_max": 6, "dur": 4}}]},
        ],
    ),
    "Unbowed Sovereign Aura": _dao_eff(
        "ap_che",
        "You are immune to Weighed, Pressed, and Silence, and gain +20% damage dealt against debuffed foes. Closes: Your evasion is reduced by 15%.",
        [
            {"id": "eff:Unbowed Sovereign mod", "on": "always", "do": [{"mod": {"status_immune": 1, "evade": -15}}]},
            {"id": "eff:Unbowed Sovereign dmg", "on": "hit_landed", "if": [{"read": "foe.distinct_statuses", "op": ">=", "value": 1}], "do": [{"mod": {"dmg_more": 20, "for": 1}}]},
        ],
    ),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "can_bang": {
        "name": "Cân Bằng Đạo",
        "title": "Thiên Bình Quân Hành",
        "gloss": "Đạo của Cân Bằng Động",
        "summary": "San bằng chênh lệch khí huyết và linh lực, kiềm chế kẻ dẫn trước và biến sự quân bình thành pháp tắc bất di.",
    },
    "nguyen_vong": {
        "name": "Nguyện Vọng Đạo",
        "title": "Đại Nguyện Thành Chân",
        "gloss": "Đạo của Lời Nguyện và Khấn Cầu",
        "summary": "Tích tụ tầng nguyện lực qua sự bền bỉ lặng thầm để bùng nở kỳ tích vào cuối trận.",
    },
    "cuong_vong": {
        "name": "Cuồng Vọng Đạo",
        "title": "Điên Cuồng Nhập Thần",
        "gloss": "Đạo của Cuồng Ý Thiêng Liêng",
        "summary": "Đánh đổi phòng thủ và an toàn lấy những đòn bạo kích điên cuồng, tốc độ chóng mặt và ngọn lửa thiêu hồn.",
    },
    "tang_an": {
        "name": "Tàng Ẩn Đạo",
        "title": "Ẩn Ảnh Vô Tung",
        "gloss": "Đạo của Ẩn Tích Sâu Kín",
        "summary": "Khai trận ẩn mình trong bóng tối, né tránh để hồi phục và tung đòn ám kích chí mạng từ hư vô.",
    },
    "bien_huyen": {
        "name": "Biến Huyễn Đạo",
        "title": "Huyền Vụ Biến Hóa",
        "gloss": "Đạo của Biến Hóa Huyền Ảo",
        "summary": "Xoay chuyển kháng tính linh hoạt, phủ sương mù và ánh loáng khó lường khiến địch thủ mất phương hướng.",
    },
    "hoan_chuyen": {
        "name": "Hoán Chuyển Đạo",
        "title": "Cửu Chuyển Sinh Tức",
        "gloss": "Đạo của Cửu Chuyển Tuần Hoàn",
        "summary": "Chu kỳ tôi luyện chín bước giúp hồi phục sinh cơ và nâng tầm thể chất sau mỗi vòng tuần hoàn trọn vẹn.",
    },
    "phan_xa": {
        "name": "Phản Xạ Đạo",
        "title": "Minh Kính Phản Chiếu",
        "gloss": "Đạo của Minh Kính Chân Thực",
        "summary": "Tấm gương sáng trong phản hồi đòn đánh, sát thương đỡ được và cả nguyền chú trở lại chính kẻ tấn công.",
    },
    "ap_che": {
        "name": "Áp Chế Đạo",
        "title": "Thiên Uy Trấn Áp",
        "gloss": "Đạo của Uy Áp Tối Thượng",
        "summary": "Uy áp đạo tâm nặng nề làm tăng tiêu hao của địch, kìm hãm độ chuẩn xác và tốc độ đối phương.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "can_bang": {
        "name": "Cân Bằng Đạo",
        "title": "Thiên Bình Quân Hành",
        "gloss": "Way of Dynamic Equilibrium",
        "summary": "Equalizing health and qi gaps, curbing runaway leads, and turning balance into unyielding law.",
    },
    "nguyen_vong": {
        "name": "Nguyện Vọng Đạo",
        "title": "Đại Nguyện Thành Chân",
        "gloss": "Way of Vows & Prayers",
        "summary": "Stacking quiet devotion charges through endurance toward a transcendent late-fight miracle.",
    },
    "cuong_vong": {
        "name": "Cuồng Vọng Đạo",
        "title": "Điên Cuồng Nhập Thần",
        "gloss": "Way of Sacred Madness",
        "summary": "Berserk delirium trading defense and safety for terrifying unstable crits, speed, and soul frenzy.",
    },
    "tang_an": {
        "name": "Tàng Ẩn Đạo",
        "title": "Ẩn Ảnh Vô Tung",
        "gloss": "Way of Deep Concealment",
        "summary": "Veiled openings, stealth evade recovery, and lethal ambushes loosed from unbroken shadow.",
    },
    "bien_huyen": {
        "name": "Biến Huyễn Đạo",
        "title": "Huyền Vụ Biến Hóa",
        "gloss": "Way of Profound Mystery",
        "summary": "Shifting resistances, mist and glint unpredictability, and ever-changing elemental shrouds.",
    },
    "hoan_chuyen": {
        "name": "Hoán Chuyển Đạo",
        "title": "Cửu Chuyển Sinh Tức",
        "gloss": "Way of Nine Revolutions",
        "summary": "Nine-step cyclical tempering that restores health and elevates vitality with each completed turn.",
    },
    "phan_xa": {
        "name": "Phản Xạ Đạo",
        "title": "Minh Kính Phản Chiếu",
        "gloss": "Way of the True Mirror",
        "summary": "A spotless mirror guard that rebounds incoming strikes, blocked force, and curses back at attackers.",
    },
    "ap_che": {
        "name": "Áp Chế Đạo",
        "title": "Thiên Uy Trấn Áp",
        "gloss": "Way of Sovereign Suppression",
        "summary": "Heavy Dao-heart aura that taxes enemy arts, dampens foe accuracy and speed, and enforces sovereign law.",
    },
}

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # 191. can_bang
    "Scales of Mutual Measure": {"name": "Thiên Bình Tương Chiếu", "summary": "Khi tỷ lệ khí huyết của bạn thấp hơn đối thủ, tăng 15% sát thương gây ra và 12% hồi phục."},
    "Measured Poise": {"name": "Độ Lượng Quân Bình", "summary": "Tăng 8% phòng thủ và 8% kháng tính."},
    "Balanced Meridian": {"name": "Tâm Bình Khí Hòa", "summary": "Tăng 10% kháng trạng thái."},
    "Balanced Qi Return": {"name": "Quân Khí Hồi Lưu", "summary": "Khi thi triển công pháp lúc dưới 50% linh lực, hồi phục 6% linh lực tối đa (mỗi 3 giây một lần)."},
    "Threshold Weight": {"name": "Ngưỡng Cân", "summary": "Tăng 10% tấn công khi trên 50% khí huyết."},
    "Regulated Breath": {"name": "Điều Tức", "summary": "Tăng 10% tốc độ hồi linh lực."},
    "Fill the Low Valley": {"name": "Tổn Cao Bổ Hạ", "summary": "Khi bị đánh lúc dưới 45% khí huyết, hồi 6% khí huyết tối đa và nhận hộ tráo 6% khí huyết tối đa (mỗi 5 giây một lần)."},
    "Gentle Recovery": {"name": "Hồi Nguyên Chậm", "summary": "Tăng 12% hiệu quả trị liệu."},
    "Balanced Cultivation": {"name": "Dưỡng Thần Tĩnh Khí", "summary": "Khi bế quan, vận khí điều hòa giúp tăng 12% tốc độ tu luyện."},
    "Curb the Runaway": {"name": "Ức Cường Phù Nhược", "summary": "Đòn đánh lên đối thủ trên 70% khí huyết gây thêm 14% sát thương và gắn 1 tầng Trọng Áp trong 4 giây (mỗi 2 giây một lần)."},
    "Curb Momentum": {"name": "Hạn Thế", "summary": "Khi chịu đòn bạo kích, giảm 18% sát thương bạo kích nhận vào."},
    "Anchor the Mind": {"name": "Định Tĩnh", "summary": "Tăng 8% hiệu quả hộ tráo."},
    "Hold the Center": {"name": "Thủ Trung Bất Dịch", "summary": "Mỗi 4 nhịp, nhận 1 tầng Quân Bình (tối đa 5); mỗi tầng tăng 3% giảm sát thương và 3% sát thương gây ra."},
    "Golden Mean": {"name": "Trung Dung", "summary": "Tăng 6% khí huyết tối đa và 6% linh lực tối đa."},
    "Even Appraisal": {"name": "Thẩm Định", "summary": "Khi giao thương và làm nhiệm vụ, tăng 10% thu nhập nhiệm vụ."},
    "Absolute Scales": {"name": "Tuyệt Đối Thiên Bình", "summary": "Khi chịu một đòn vượt quá 18% khí huyết tối đa, giảm 40% lượng vượt ngưỡng và hồi 4% khí huyết tối đa (mỗi 4 giây một lần). Đóng: Sát thương cộng thêm từ bạo kích của bạn giảm 20%."},
    "Borrow Peak to Fill Valley": {"name": "Tổn Hữu Dư Bổ Bất Túc", "summary": "Khi khí huyết dưới 50%, hút 4% linh lực hiện tại của địch và hồi 5% khí huyết tối đa mỗi 3 nhịp (mỗi 3 giây một lần). Đóng: Trị liệu của bạn giảm 20% khi trên 75% khí huyết."},
    "Law of Mutual Restraint": {"name": "Tương Chế Chi Pháp", "summary": "Khi địch nhận hiệu ứng tăng ích, tước 1 tầng và tăng cho bạn 10% kháng tính trong 4 giây (mỗi 4 giây một lần). Đóng: Không thể tăng tốc độ đánh thường vượt quá +25%."},

    # 192. nguyen_vong
    "Devout Vow Stack": {"name": "Khởi Nguyện Tích Thành", "summary": "Mỗi 3 nhịp, nhận 1 tầng Nguyện Lực (tối đa 9); mỗi tầng tăng 2% kháng hồn và 2% trị liệu."},
    "Incense of Mind": {"name": "Tâm Hương", "summary": "Tăng 10% kháng hồn."},
    "True Sincerity": {"name": "Chân Tâm", "summary": "Tăng 12% kháng tâm ma."},
    "Prayer of Sweet Dew": {"name": "Tĩnh Cầu Cam Lộ", "summary": "Khi thi triển công pháp, hồi 4% khí huyết tối đa và giải 1 tầng trạng thái bất lợi (mỗi 3 giây một lần)."},
    "Nurtured Prayer": {"name": "Dưỡng Nguyện", "summary": "Tăng 12% hiệu quả trị liệu."},
    "Quiet Spirit": {"name": "Tĩnh Hồn", "summary": "Tăng 10% tốc độ hồi linh lực."},
    "Unwavering Devotion": {"name": "Kiên Trì Bất Thoái", "summary": "Khi đang có hộ tráo, tăng 15% kháng trạng thái và 10% giảm sát thương."},
    "Keep the Precept": {"name": "Giữ Giới", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Shrine Devotion": {"name": "Khẩn Cầu Nơi Miếu", "summary": "Tại miếu cổ thế gian, lòng thành giúp tăng 12% cơ duyên."},
    "Answered Prayer": {"name": "Cảm Ứng Giáng Lâm", "summary": "Khi đạt 6 tầng Nguyện Lực, lập tức nhận hộ tráo 15% khí huyết tối đa và tăng 18% tốc độ công pháp trong 6 giây (mỗi 12 giây một lần)."},
    "Faithful Spark": {"name": "Tín Ngưỡng", "summary": "Tăng 8% sát thương hồn lực."},
    "Patient Vigil": {"name": "Đợi Thời", "summary": "Sau 15 giây giao chiến, tăng 10% phòng thủ."},
    "Serene Fulfillment": {"name": "Viên Mãn Tịnh Quang", "summary": "Mỗi 10 giây trong trận, hồi 10% linh lực tối đa và 8% khí huyết tối đa."},
    "Peaceful Mind": {"name": "Tâm An", "summary": "Tăng 8% kháng tính."},
    "Patient Grace": {"name": "Nhẫn Nhục", "summary": "Khi đột phá, lời nguyện tĩnh lặng giúp giảm nguy cơ tâm ma (+10% ổn định đột phá)."},
    "Unbroken Great Vow": {"name": "Đại Nguyện Bất Hồi", "summary": "Mỗi trận một lần, khi sắp gục dưới 1 khí huyết, giữ lại mạng sống, hồi 25% khí huyết tối đa và nhận hộ tráo 20% khí huyết tối đa. Đóng: Trong 8 giây đầu trận, sát thương gây ra giảm 18%."},
    "Miracle at the Ninth Breath": {"name": "Cửu Tức Ứng Nghiệm", "summary": "Tại 9 tầng Nguyện Lực, tiêu hao toàn bộ để bùng nổ hồn lực tăng 45% sát thương cho công pháp kế tiếp và hồi 15% khí huyết tối đa. Đóng: Nguyện Lực tối đa 9 tầng và đặt lại sau khi kích hoạt."},
    "Lamp of Ten Thousand Prayers": {"name": "Vạn Nguyện Tâm Đăng", "summary": "Mỗi nhịp sau 12 giây giao chiến tăng 2% sát thương hồn lực và 2% hiệu quả hộ tráo (tối đa 10 tầng). Đóng: Không thể đào tẩu khi ngọn đèn đã thắp."},

    # 193. cuong_vong
    "Delirious Surge": {"name": "Cuồng Ý Bộc Phát", "summary": "Mỗi đòn bạo kích tích 1 tầng Cuồng Loạn (tối đa 6); mỗi tầng tăng 4% sát thương bạo kích và 3% tốc độ đánh thường."},
    "Mad Laugh": {"name": "Điên Tiếu", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Frenzied Soul": {"name": "Cuồng Hồn", "summary": "Tăng 12% sát thương bạo kích."},
    "Forsake Guard for Might": {"name": "Xả Thân Đoạt Mệnh", "summary": "Tăng 22% tấn công và 14% xuyên giáp, nhưng tỷ lệ đỡ đòn giảm 20%."},
    "Fearless Abandon": {"name": "Vô Úy", "summary": "Tăng 10% tấn công khi dưới 65% khí huyết."},
    "Rip the Seam": {"name": "Xé Giáp", "summary": "Tăng 8% xuyên giáp."},
    "Soul-Scorching Frenzy": {"name": "Liệt Hồn Cuồng Hỏa", "summary": "Đòn bạo kích gắn 1 tầng Quỷ Hỏa lên địch trong 4 giây (mỗi 1.5 giây một lần) và hồi 2% linh lực tối đa."},
    "Kindled Soul": {"name": "Nhiên Hồn", "summary": "Tăng 10% sát thương hồn lực."},
    "Ride the Demon": {"name": "Ngự Ma", "summary": "Trong thử thách tâm ma, nương theo cuồng ý giúp tăng 10% kháng tâm ma."},
    "Manic Tempo Flurry": {"name": "Cuồng Tốc Loạn Vũ", "summary": "Khi dưới 55% khí huyết, tăng 20% tốc độ đánh thường và 15% tốc độ công pháp."},
    "Frantic Hands": {"name": "Nhanh Tay", "summary": "Tăng 8% tốc độ đánh thường."},
    "Relentless Pulse": {"name": "Thúc Giục", "summary": "Tăng 8% tốc độ công pháp."},
    "Ecstatic Self-Loss": {"name": "Vong Ngã Cuồng Kích", "summary": "Mỗi đòn thứ 5 chắc chắn bạo kích và gây thêm 20% sát thương, nhưng tự đốt 2% khí huyết hiện tại."},
    "Fevered Lifeblood": {"name": "Máu Sôi", "summary": "Đòn bạo kích hồi 1.5% khí huyết tối đa (mỗi 1.5 giây một lần)."},
    "Obsessive Drive": {"name": "Chấp Niệm Điên", "summary": "Trong săn bắt và truy thưởng, cuồng ý mãnh liệt tăng 10% thu nhập nhiệm vụ."},
    "Crown of Sacred Madness": {"name": "Cuồng Vọng Chi Miện", "summary": "Tăng 15% tỷ lệ bạo kích và 35% sát thương bạo kích; mỗi đòn bạo kích tăng 5% tốc độ công pháp trong 3 giây (tối đa 3 tầng). Đóng: Né tránh và đỡ đòn giảm 20%."},
    "Soul-Burning Ecstasy": {"name": "Thiêu Hồn Cuồng Hỉ", "summary": "Công pháp tốn ít hơn 25% linh lực và gây thêm 25% sát thương hồn lực, tự đốt 3% khí huyết hiện tại khi thi triển. Đóng: Trị liệu nhận vào giảm 25%."},
    "Edge of Unchecked Ruin": {"name": "Vô Kỵ Cuồng Phong", "summary": "Dưới 40% khí huyết, tăng 35% sát thương gây ra và 25% tốc độ đánh thường. Đóng: Mất toàn bộ hộ tráo khi tụt xuống dưới 40% khí huyết."},

    # 194. tang_an
    "Veiled Opening": {"name": "Khởi Màn Ẩn Tích", "summary": "Khi vào trận, nhận Ẩn Thân trong 4 giây và tăng 18% né tránh trong 6 giây đầu."},
    "Masked Presence": {"name": "Che Dấu", "summary": "Tăng 6% né tránh."},
    "Silent Step": {"name": "Bước Nhẹ", "summary": "Tăng 10% ẩn thân."},
    "Dusk-Mist Concealment": {"name": "Mê Vụ Tàng Thân", "summary": "Khi né tránh đòn đánh, gắn 1 tầng Sương Mù lên địch trong 3 giây và hồi 2% linh lực tối đa (mỗi 1.5 giây một lần)."},
    "Slip Aside": {"name": "Lách Đòn", "summary": "Tăng 8% né tránh khi trên 50% khí huyết."},
    "Deep Dusk": {"name": "Đêm Sâu", "summary": "Khi du hành, khả năng ẩn mình giúp tăng 10% tỷ lệ thoát thân."},
    "Cicada Shadow Slip": {"name": "Kim Thiền Thoát Xác", "summary": "Khi trúng đòn lúc dưới 50% khí huyết, nhận Ẩn Thân trong 3 giây và giải 1 tầng trói buộc (mỗi 8 giây một lần)."},
    "Vanishing Step": {"name": "Biến Mất", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Shadow Recovery": {"name": "Hồi Hơi Trong Bóng", "summary": "Khi đang Ẩn Thân, hồi 2% khí huyết tối đa mỗi giây."},
    "Shadow-Veil Ambush": {"name": "Tàng Phong Ám Kích", "summary": "Đòn đánh khi đang Ẩn Thân tăng 25% tỷ lệ bạo kích và gắn 1 tầng Sơ Hở trong 3 giây."},
    "Hidden Edge": {"name": "Mũi Nhọn Kín", "summary": "Tăng 8% xuyên giáp."},
    "Aim at the Seam": {"name": "Nhắm Yếu", "summary": "Tăng 10% độ chuẩn xác."},
    "Formless Stillness": {"name": "Vô Hình Chi Cảnh", "summary": "Mỗi 3 lần né tránh nhận 1 tầng Ảnh Tích (tối đa 4); mỗi tầng tăng 5% sát thương bạo kích và 3% né tránh."},
    "Merge with Night": {"name": "Hòa Vào Đêm", "summary": "Tăng 6% tốc độ đánh thường."},
    "Hidden Aura": {"name": "Thu Liễm Khí Tức", "summary": "Trong bí cảnh, bước chân ẩn tích giúp tránh bẫy dễ dàng (+10% ẩn thân)."},
    "Cloak of Starless Night": {"name": "Vô Tinh Dạ Mạc", "summary": "Mỗi 6 giây, tự động nhận Ẩn Thân trong 2.5 giây; khi Ẩn Thân, tăng 20% né tránh và 15% kháng tính. Đóng: Tỷ lệ đỡ đòn giảm 25%."},
    "First Strike from the Void": {"name": "Ẩn Ảnh Nhất Kích", "summary": "Đòn đầu tiên tung ra từ trạng thái Ẩn Thân chắc chắn bạo kích, gây thêm 40% sát thương và +20% xuyên giáp. Đóng: Gây bạo kích lập tức kết thúc Ẩn Thân."},
    "Vanishing Breath": {"name": "Tức Ảnh Vô Tung", "summary": "Né tránh đòn đánh kích hoạt một đòn ám kích miễn phí (hệ số 0.35, mỗi 1.5 giây một lần) và hồi 3% khí huyết tối đa. Đóng: Khí huyết tối đa giảm 10%."},

    # 195. bien_huyen
    "Phantasmal Haze": {"name": "Huyền Ảo Mê Tung", "summary": "Khi thi triển công pháp, gắn 1 tầng Sương Mù lên địch trong 3 giây (mỗi 2 giây một lần) và tăng 8% né tránh trong 3 giây."},
    "Fleeting Glint": {"name": "Ánh Loáng", "summary": "Tăng 8% thân hòa ngũ hành."},
    "Mirage Step": {"name": "Ảnh Hư", "summary": "Tăng 6% né tránh."},
    "Shifting Aegis": {"name": "Ngũ Sắc Biến Chuyển", "summary": "Mỗi 4 giây, xoay chuyển hộ tráo ban 5% khí huyết tối đa hộ tráo và tăng 10% kháng tính trong 4 giây."},
    "Fluid Cast": {"name": "Lưu Chuyển", "summary": "Tăng 8% tốc độ công pháp."},
    "Adaptive Guard": {"name": "Kháng Biến", "summary": "Tăng 8% kháng tính."},
    "Dazzling Mist": {"name": "Sương Quang Đoạt Mục", "summary": "Đòn bạo kích gắn 1 tầng Mù Lòa lên địch trong 2.5 giây (mỗi 2.5 giây một lần)."},
    "See Through Mist": {"name": "Soi Mù", "summary": "Tăng 10% độ chuẩn xác."},
    "Gather Mist": {"name": "Tụ Vụ", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Twin-Aspect Shift": {"name": "Lưỡng Nghi Đảo Ảnh", "summary": "Đòn đánh lên địch đang dính Sương Mù hoặc Mù Lòa gây thêm 15% sát thương và hồi 1.5% linh lực tối đa (mỗi 1.5 giây một lần)."},
    "Mysterious Mind": {"name": "Tâm Huyền", "summary": "Tăng 10% kháng trạng thái."},
    "Read the Omen": {"name": "Đoán Huyền Cơ", "summary": "Khi lĩnh ngộ công pháp phức tạp, trực giác biến hóa giúp tăng 10% độ thuần thục."},
    "Elusive Afterimage": {"name": "Vô Định Lưu Ảnh", "summary": "Khi trúng công pháp của địch, tăng 15% né tránh trong 3 giây và để lại phân ảnh (mỗi 8 giây một lần)."},
    "Light Frame": {"name": "Thân Khinh", "summary": "Tăng 6% né tránh."},
    "Read the Mist": {"name": "Quan Tượng", "summary": "Khi du hành qua vùng sương mù hoang dã, tăng 10% tốc độ di chuyển."},
    "Kaleidoscope of Nine Mists": {"name": "Cửu Vụ Huyễn Cảnh", "summary": "Địch đang dính Sương Mù hoặc Mù Lòa gây ít hơn 18% sát thương lên bạn và chịu thêm 18% sát thương ngũ hành từ công pháp của bạn. Đóng: Đòn đánh thường vật lý giảm 15% sát thương."},
    "Ever-Shifting Ward": {"name": "Vô Thường Huyền Tráo", "summary": "Mỗi 5 giây, làm mới hộ tráo 10% khí huyết tối đa và giải 1 tầng trạng thái bất lợi. Đóng: Phòng thủ và đỡ đòn giảm 20%."},
    "Mirage of the Unseen Star": {"name": "Ẩn Tinh Huyễn Ảnh", "summary": "Mỗi lần né tránh nhận 1 tầng Ảo Ảnh (tối đa 5); tại 5 tầng, công pháp kế tiếp gây thêm 35% sát thương và gắn Mù Lòa 3 giây. Đóng: Ảo Ảnh về 0 nếu bạn trúng đòn bạo kích."},

    # 196. hoan_chuyen
    "First-Turn Vitality": {"name": "Khởi Chuyển Sinh Cơ", "summary": "Mỗi 2 nhịp, nhận 1 tầng Luân Chuyển (tối đa 9); mỗi tầng tăng 2% trị liệu và 2% phòng thủ."},
    "Surging Lifeblood": {"name": "Huyết Thịnh", "summary": "Tăng 8% khí huyết tối đa."},
    "Circulating Warmth": {"name": "Mạch Ấm", "summary": "Tăng 12% hồi phục khí huyết."},
    "Cyclical Restoration": {"name": "Tuần Hoàn Hồi Nguyên", "summary": "Khi đạt 9 tầng Luân Chuyển, tiêu hao để hồi 14% khí huyết tối đa và 12% linh lực tối đa."},
    "Sustained Breath": {"name": "Tiếp Tức", "summary": "Tăng 10% tốc độ hồi linh lực."},
    "Nourished Frame": {"name": "Thụ Dưỡng", "summary": "Tăng 10% trị liệu nhận vào."},
    "Shedding the Husk": {"name": "Thoát Thai Hoán Cốt", "summary": "Khi hoàn thành một vòng Cửu Chuyển, giải 2 tầng trạng thái bất lợi và tăng 12% tấn công trong 6 giây."},
    "Preserve Years": {"name": "Dưỡng Thọ", "summary": "Tăng 8% tuổi thọ."},
    "Cycle Tempering": {"name": "Luyện Thân", "summary": "Khi bế quan, hô hấp tuần hoàn giúp tăng 8% tốc độ tu luyện."},
    "Marrow-Reforging Pulse": {"name": "Hoán Cốt Phục Sinh", "summary": "Khi bị đánh lúc dưới 50% khí huyết, lập tức nhận 2 tầng Luân Chuyển và hồi 4% khí huyết tối đa (mỗi 4 giây một lần)."},
    "Enduring Body": {"name": "Thân Bền", "summary": "Tăng 8% phòng thủ."},
    "Absorb Elixir": {"name": "Hấp Thu Linh Dược", "summary": "Tăng 10% dược hiệu đan dược."},
    "Ninth-Revolution Ascent": {"name": "Cửu Chuyển Thăng Hoa", "summary": "Mỗi vòng Cửu Chuyển hoàn tất ban 1 tầng Thăng Hoa (tối đa 3); mỗi tầng tăng 6% khí huyết tối đa và 6% sát thương gây ra."},
    "Returning Tide": {"name": "Hồi Lưu", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Nurture Herbs": {"name": "Dưỡng Dược", "summary": "Tại vườn linh thảo, sinh cơ tuần hoàn giúp linh thảo lớn nhanh (+10% tốc độ sinh trưởng)."},
    "Nine-Turn Immortal Cycle": {"name": "Cửu Chuyển Hoàn Nguyên", "summary": "Chu kỳ hoàn tất ở 6 tầng thay vì 9, mỗi vòng hồi 12% khí huyết tối đa và ban hộ tráo 10% khí huyết tối đa. Đóng: Sát thương bùng nổ đơn phát giảm 12%."},
    "Marrow-Reforging Tide": {"name": "Hoán Cốt Triều Sinh", "summary": "Mỗi khi hồi máu vượt ngưỡng, 35% lượng dư chuyển thành hộ tráo (tối đa 25% khí huyết tối đa). Đóng: Né tránh giảm 15%."},
    "Unbroken Wheel of Renewal": {"name": "Sinh Tức Bất Tuyệt", "summary": "Mỗi trận một lần, nếu gục ngã sau khi hoàn tất ít nhất 1 vòng chuyển, hồi sinh với 30% khí huyết tối đa và 20% linh lực tối đa. Đóng: Tốc độ công pháp trong 6 giây đầu giảm 15%."},

    # 197. phan_xa
    "Spotless Mirror Guard": {"name": "Minh Kính Hộ Thân", "summary": "Tăng 12% tỷ lệ đỡ đòn; đỡ đòn thành công hồi 2% linh lực tối đa (mỗi 1.5 giây một lần)."},
    "Flat Mirror": {"name": "Mặt Gương Phẳng", "summary": "Tăng 8% tỷ lệ đỡ đòn."},
    "Mirror Steadiness": {"name": "Kháng Phản", "summary": "Tăng 8% phòng thủ."},
    "Mirror Rebound": {"name": "Phản Chiếu Hồi Kích", "summary": "Khi đỡ đòn thành công, phản lại 25% sát thương đã đỡ và tăng 8% phòng thủ trong 3 giây."},
    "Deflect": {"name": "Đánh Bật", "summary": "Tăng 10% hộ thể."},
    "Mirror Glare": {"name": "Ánh Kính", "summary": "Tăng 8% độ chuẩn xác."},
    "Curse Reflection": {"name": "Minh Kính Hoàn Chú", "summary": "Tăng 20% phản chú và 15% phản sát thương hồn lực."},
    "Ward Off Hex": {"name": "Phản Tà", "summary": "Tăng 10% kháng trạng thái."},
    "Clear Heart": {"name": "Giữ Tâm Sáng", "summary": "Tăng 10% kháng hồn."},
    "Ward Rebound": {"name": "Khuông Kính Phản Chấn", "summary": "Khi hộ tráo hấp thụ sát thương, phản lại 18% lượng sát thương đã hấp thụ (mỗi 1 giây một lần)."},
    "Gilded Frame": {"name": "Bọc Kính", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Mirror Talisman": {"name": "Soi Bùa", "summary": "Khi vẽ phù lục, tâm kính sáng suốt giúp tăng 10% uy lực phù."},
    "Myriad Mirror Flash": {"name": "Vạn Ảnh Phân Thân", "summary": "Khi chịu đòn bạo kích, phản lại 20% sát thương và gắn 1 tầng Mù Lòa trong 2 giây (mỗi 3 giây một lần)."},
    "Pocket Mirror": {"name": "Gương Nhỏ", "summary": "Tăng 8% kháng tính."},
    "Discern Illusion": {"name": "Nhận Chân Giả", "summary": "Khi thám hiểm, ánh kính soi rõ kẽ hở giúp tăng 10% phòng thủ pháp bảo."},
    "True Mirror of Karma": {"name": "Nghiệp Kính Phản Chiếu", "summary": "Phản lại 35% sát thương đỡ được và tăng 15% tỷ lệ song đỡ. Đóng: Tốc độ đánh thường giảm 12%."},
    "Curse-Returning Glass": {"name": "Hoàn Chú Minh Kính", "summary": "Tăng 40% phản chú và 30% phản hồn; mỗi khi giải trừ bất lợi, gây 4% khí huyết tối đa sát thương phản chiếu lên địch. Đóng: Sát thương công pháp trực tiếp giảm 12%."},
    "Aegis of the First Reflection": {"name": "Sơ Chiếu Phản Thuẫn", "summary": "Phản lại đòn đầu tiên mỗi 8 giây với 100% uy lực và nhận hộ tráo 8% khí huyết tối đa. Đóng: Né tránh giảm 15%."},

    # 198. ap_che
    "Crushing Presence": {"name": "Thiên Uy Áp Đỉnh", "summary": "Khi vào trận và mỗi 6 giây, gắn 1 tầng Trọng Áp lên địch trong 4 giây."},
    "Heavy Aura": {"name": "Trọng Khí", "summary": "Tăng 8% phòng thủ."},
    "Firm Authority": {"name": "Định Uy", "summary": "Tăng 10% kháng trạng thái."},
    "Decree of Silence": {"name": "Cấm Pháp Ngưng Hô", "summary": "Khi địch thi triển công pháp, gắn 1 tầng Trấn Áp trong 3 giây (mỗi 4 giây một lần)."},
    "Resist Delay": {"name": "Kháng Thời", "summary": "Tăng 12% kháng trì hoãn."},
    "Suppress Pulse": {"name": "Án Mạch", "summary": "Tăng 8% xuyên giáp."},
    "Sovereign Ward Toll": {"name": "Đạo Thuế Trừng Phạt", "summary": "Tăng 15% tiêu hao linh lực công pháp của địch và hồi 2% linh lực tối đa mỗi khi địch trả phí phụ trội (mỗi 2 giây một lần)."},
    "Cost Penalty": {"name": "Phạt Chi", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Heavy Tariff": {"name": "Áp Giá", "summary": "Trong nhiệm vụ tông môn và ngoại giao, uy thế tăng 10% thu nhập nhiệm vụ."},
    "Suppress the Defiant": {"name": "Trấn Áp Quần Hùng", "summary": "Đòn đánh lên địch đang dính Trọng Áp hoặc Trấn Áp gây thêm 14% sát thương và gắn 1 tầng Sơ Hở trong 3 giây (mỗi 2.5 giây một lần)."},
    "Commanding Blow": {"name": "Uy Lực", "summary": "Tăng 8% tấn công."},
    "Steady Bastion": {"name": "Kiên Trấn", "summary": "Tăng 8% kháng tính."},
    "Unquestioned Mandate": {"name": "Thiên Uy Vô Khuyết", "summary": "Khi trên 60% khí huyết, tăng 12% giảm sát thương và 12% xuyên giáp."},
    "Subdue": {"name": "Chế Ngự", "summary": "Đòn đánh có 20% xác suất gắn 1 tầng Trì Hoãn Thời Gian trong 2 giây (mỗi 3 giây một lần)."},
    "Sovereign Bearing": {"name": "Thẩm Trấn", "summary": "Khi thuần hóa linh thú, uy áp đạo tâm tăng 10% tỷ lệ thuần phục."},
    "Imperial Mandate of Silence": {"name": "Thiên Uy Cấm Ngôn", "summary": "Mỗi 8 giây, gắn Cấm Ngôn lên địch trong 1.5 giây và 2 tầng Trọng Áp trong 4 giây. Đóng: Tốc độ công pháp của bạn giảm 12%."},
    "Heavy Tribute of the Dao": {"name": "Đạo Pháp Trọng Thuế", "summary": "Công pháp của địch tốn thêm 25% linh lực; mỗi khi địch thi triển công pháp, rút 4% linh lực hiện tại của địch và nhận hộ tráo 6% khí huyết tối đa (mỗi 3 giây một lần). Đóng: Tốc độ đánh thường giảm 12%."},
    "Unbowed Sovereign Aura": {"name": "Bất Khuất Uy Nghi", "summary": "Miễn nhiễm Trọng Áp, Trấn Áp và Cấm Ngôn, đồng thời gây thêm 20% sát thương lên địch đang mang trạng thái bất lợi. Đóng: Né tránh giảm 15%."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {
        "name": k,
        "summary": v["rule"],
    }
    for k, v in EFFECTS.items()
}
