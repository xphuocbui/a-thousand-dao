#!/usr/bin/env python3
"""Wave 19b modular Dao Way definitions (8 Crowning Synthesis Ways, Docs 295-302).

Ways:
  295. khai_thien  — Khai Thiên Đạo (Way of World-Cleaving) [arms]
  296. hoan_vu     — Hoàn Vũ Đạo (Way of the All-Encompassing Firmament) [heaven]
  297. tuong_niem  — Tưởng Niệm Đạo (Way of Ancestral Remembrance) [soul]
  298. thien_chuc  — Thiên Chức Đạo (Way of Celestial Weaving) [arts]
  299. bat_dinh    — Bất Định Đạo (Way of Infinite Uncertainty) [rules]
  300. nhat_khi    — Nhất Khí Đạo (Way of the One Primordial Breath) [soul]
  301. van_co      — Vạn Cổ Đạo (Way of Ten Thousand Ages) [life]
  302. thai_nhat   — Thái Nhất Đạo (Way of the Supreme One) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave19b import SILHOUETTES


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
    # 295. Khai Thiên Đạo — Way of World-Cleaving (arms)
    # ------------------------------------------------------------------
    {
        "id": "khai_thien",
        "name": "Khai Thiên Đạo",
        "title": "Nhất Phủ Khai Hồng Mông",
        "gloss": "Way of World-Cleaving",
        "summary": "Monumental slow-charging cleave that winds power across pulses to ignore block and evade once fully wound.",
        "category": "arms",
        "accent": "#F5B041",
        "req": {},
        "silhouette": "sil_khai_thien",
        "road_name": "Khai Thiên Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Khai Thiên (First Glimpse of World-Cleaving)",
        "theme_stats": [
            "attack_pct", "pierce_pct", "resist_pen_pct", "crit_damage_pct",
            "accuracy_pct", "defense_pct", "khi_huyet_pct", "crit_chance_pct",
        ],
        "facets": [
            {
                "id": "hong_mong_phu", "name": "Hồng Mông Phủ", "gloss": "Primordial Axe",
                "small_name": "Phủ Khí", "small": [("attack_pct", [], 2.0), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Khai Sơn Lực (Mountain-Splitting Heft)", [("attack_pct", [], 3.0)]),
                    ("Phá Mông Lung (Part the Chaos)", [("pierce_pct", [], 2.5)]),
                    ("Trọng Phủ (Heavy Blade)", [("attack_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Tích Thế Khai Thiên (World-Cleaving Windup)", "World-Cleaving Windup", "major",
                             "Every 2 s gain 1 Cleave Charge (cap 5); at 5 charges your next hit consumes them to deal +40% damage and ignore block."),
                "minors": [
                    eff("Trọng Nhẫn (Heavy Edge)", "Heavy Edge", "minor", "+12% attack."),
                    eff("Phá Chướng (Break the Haze)", "Break the Haze", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "phat_thien_luc", "name": "Phạt Thiên Lực", "gloss": "Heaven-Sunder Force",
                "small_name": "Phạt Khí", "small": [("resist_pen_pct", [], 2.0), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Chẻ Trời (Cleave the Sky)", [("resist_pen_pct", [], 3.0)]),
                    ("Liệt Không (Rift Impact)", [("crit_damage_pct", [], 2.5)]),
                    ("Cương Mãnh (Fierce Cleave)", [("attack_pct", [], 2.0), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Phá Thanh Trọc (Parting Clear and Turbid)", "Parting Clear and Turbid", "major",
                             "Your hits gain +20% armor penetration and +18% bypass against ward shields."),
                "minors": [
                    eff("Khe Nứt Trời (Sky Seam)", "Sky Seam", "minor", "+12% armor penetration."),
                    eff("Chém Dư Chấn (Cleaving Shockwave)", "Cleaving Shockwave", "minor", "+18% crit damage."),
                ],
            },
            {
                "id": "tram_kiet", "name": "Trảm Kiệt", "gloss": "Unstoppable Stroke",
                "small_name": "Trảm Khí", "small": [("accuracy_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Không Lệch (Unerring Arc)", [("accuracy_pct", [], 2.5)]),
                    ("Án Điểm (True Cut)", [("crit_chance_pct", [], 2.0)]),
                    ("Định Thế (Locked Swing)", [("accuracy_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Kích Bất Hồi (Stroke of No Return)", "Stroke of No Return", "major",
                             "When you are evaded or blocked, gain 2 Cleave Charges and +12% accuracy for 4 s (once per 2 s)."),
                "minors": [
                    eff("Mắt Phủ (Axe Eye)", "Axe Eye", "minor", "+12% accuracy."),
                    eff("Chém Chắc (Sure Edge)", "Sure Edge", "minor", "+5% crit chance."),
                ],
            },
            {
                "id": "thanh_troc_phan", "name": "Thanh Trọc Phân", "gloss": "Dividing Heaven and Earth",
                "small_name": "Phân Khí", "small": [("defense_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Chân Đứng Vững (Steady Stance)", [("defense_pct", [], 2.5)]),
                    ("Huyết Khí Trầm (Deep Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Trụ Trời (Sky Pillar)", [("defense_pct", [], 2.0), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Đỉnh Thiên Lập Địa (Pillar Between Worlds)", "Pillar Between Worlds", "major",
                             "Cannot be displaced; while holding 3 or more Cleave Charges, take 14% less damage."),
                "minors": [
                    eff("Thế Đứng Sâu (Deep Footing)", "Deep Footing", "minor", "+10% defense."),
                    eff("Luyện Thân Khai Sơn (Mountain-Splitting Drill)", "Mountain-Splitting Drill", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "khai_tich_du", "name": "Khai Tịch Dư", "gloss": "Aftermath of Creation",
                "small_name": "Tịch Khí", "small": [("crit_damage_pct", [], 2.0), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Dư Ba (Creation Echo)", [("crit_damage_pct", [], 2.5)]),
                    ("Khí Tượng Mới (Fresh Horizon)", [("attack_pct", [], 2.5)]),
                    ("Phá Lệ (Break the Mold)", [("pierce_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Hồng Mông Dư Chấn (Primordial Aftershock)", "Primordial Aftershock", "major",
                             "Your critical hits inflict 1 Sundered stack for 4 s and trigger a shockwave micro-hit (c_trig 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Dư Kình (Lingering Heft)", "Lingering Heft", "minor", "+10% crit damage."),
                    eff("Khai Hoang (Break New Ground)", "Break New Ground", "minor", "+10% refining success."),
                ],
            },
        ],
        "capstones": [
            cap("hong_mong_phu", "Khai Thiên Tịch Địa Phủ (Heaven-and-Earth Cleaving Axe)", "Heaven-and-Earth Cleaving Axe", "keystone",
                "At 5 Cleave Charges, your next hit cannot be evaded, ignores block, and is a guaranteed crit.",
                "Your basic attack speed is reduced by 20%"),
            cap("phat_thien_luc", "Vạn Pháp Giai Phá Nhất Trảm (One Cleave Breaks All Laws)", "One Cleave Breaks All Laws", "keystone",
                "Your hits ignore block and deal +25% more damage against shielded foes.",
                "You cannot gain evade above 10%"),
            cap("khai_tich_du", "Hồng Mông Sơ Phán (First Dawn of Chaos)", "First Dawn of Chaos", "keystone",
                "Start every fight with 5 Cleave Charges and gain +25% damage for the first 6 s.",
                "Your art cooldowns cannot be hasted above +10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 296. Hoàn Vũ Đạo — Way of the All-Encompassing Firmament (heaven)
    # ------------------------------------------------------------------
    {
        "id": "hoan_vu",
        "name": "Hoàn Vũ Đạo",
        "title": "Thương Khung Bất Lậu",
        "gloss": "Way of the All-Encompassing Firmament",
        "summary": "Vast cosmic dome combining durable multi-layered wards with slow, inescapable firmament pressure.",
        "category": "heaven",
        "accent": "#7FB3D5",
        "req": {},
        "silhouette": "sil_hoan_vu",
        "road_name": "Hoàn Vũ Lộ",
        "road_spec": [("ward_efficiency_pct", [], 2.0)],
        "start_name": "Ngộ Hoàn Vũ (First Glimpse of the Firmament)",
        "theme_stats": [
            "ward_efficiency_pct", "defense_pct", "resist_pct", "body_shield_pct",
            "cast_ward_duration_pct", "soul_res_pct", "status_resist_pct", "linh_luc_pct",
        ],
        "facets": [
            {
                "id": "thien_khung", "name": "Thiên Khung", "gloss": "Sky Vault",
                "small_name": "Khung Khí", "small": [("ward_efficiency_pct", [], 2.0), ("cast_ward_duration_pct", [], 1.5)],
                "notables": [
                    ("Mái Vòm Cao (High Vault)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Bầu Trời Dài (Long Firmament)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Tráo Trời (Sky Canopy)", [("ward_efficiency_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hoàn Vũ Thiên Tráo (All-Encompassing Sky Ward)", "All-Encompassing Sky Ward", "major",
                             "At fight start and every 10 s, gain a 7% max-health shield for 6 s and +12% ward efficiency."),
                "minors": [
                    eff("Vòm Xanh (Azure Dome)", "Azure Dome", "minor", "+12% ward efficiency."),
                    eff("Giữ Khung (Hold the Vault)", "Hold the Vault", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "bat_lau", "name": "Bất Lậu", "gloss": "Seamless Canopy",
                "small_name": "Lậu Khí", "small": [("defense_pct", [], 2.0), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Không Kẽ Hở (No Seam)", [("defense_pct", [], 2.5)]),
                    ("Hộ Thể Dày (Thick Shell)", [("body_shield_pct", [], 2.5)]),
                    ("Kín Bưng (Sealed Sky)", [("defense_pct", [], 2.0), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thương Khung Bất Lậu (Seamless Firmament)", "Seamless Firmament", "major",
                             "While shielded, take 14% less damage and reduce incoming tick damage by 20%."),
                "minors": [
                    eff("Bức Màn Dày (Dense Veil)", "Dense Veil", "minor", "+10% defense."),
                    eff("Thân Bọc Khí (Qi-Clad Frame)", "Qi-Clad Frame", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "tinh_ap", "name": "Tinh Áp", "gloss": "Cosmic Pressure",
                "small_name": "Áp Khí", "small": [("resist_pct", [], 2.0), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Sức Nặng Bầu Trời (Weight of Heaven)", [("resist_pct", [], 2.5)]),
                    ("Khí Biển Sâu (Deep Firmament Qi)", [("linh_luc_pct", [], 2.5)]),
                    ("Nén Khí (Sky Compression)", [("resist_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Hoàn Vũ Trọng Áp (Firmament Gravity)", "Firmament Gravity", "major",
                             "Every 4 s while shielded, inflict 1 Weighed stack and 1 Slowed Time stack on the foe for 3 s."),
                "minors": [
                    eff("Đè Thế (Heavy Sky)", "Heavy Sky", "minor", "When your ward absorbs damage, inflict 1 Snared stack for 3 s (once per 2 s)."),
                    eff("Khung Cứng (Firm Vault)", "Firm Vault", "minor", "+10% all resistances."),
                ],
            },
            {
                "id": "tu_phuong", "name": "Tứ Phương", "gloss": "Four Horizons",
                "small_name": "Phương Khí", "small": [("soul_res_pct", [], 2.0), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Bốn Cõi Yên (Calm Horizons)", [("soul_res_pct", [], 2.5)]),
                    ("Không Lay Chuyển (Unshaken Sky)", [("status_resist_pct", [], 2.5)]),
                    ("Hộ Tứ Cực (Guard the Poles)", [("soul_res_pct", [], 2.0), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tứ Cực Quy Nhất (Four Poles Converge)", "Four Poles Converge", "major",
                             "When your ward absorbs damage, gain +3% all resistances for 5 s (stacks up to 5 times, once per 1.5 s)."),
                "minors": [
                    eff("Tâm Bầu Trời (Sky Heart)", "Sky Heart", "minor", "+10% soul resistance."),
                    eff("Quan Thiên Tượng (Read the Firmament)", "Read the Firmament", "minor", "+10% travel speed."),
                ],
            },
            {
                "id": "van_tuong_bao", "name": "Vạn Tượng Bao", "gloss": "All-Phenomena Embrace",
                "small_name": "Bao Khí", "small": [("ward_efficiency_pct", [], 1.5), ("linh_luc_pct", [], 2.0)],
                "notables": [
                    ("Dung Nạp Vạn Tượng (Hold All Things)", [("linh_luc_pct", [], 2.5)]),
                    ("Ánh Sao Hộ (Starlight Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Thiên Địa Đồng Thủ (Heaven-Earth Guard)", [("status_resist_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Bao La Vạn Tượng (Embrace of Ten Thousand Phenomena)", "Embrace of Ten Thousand Phenomena", "major",
                             "Every 5 s, cleanse 1 debuff and restore 2% max linh lực while shielded."),
                "minors": [
                    eff("Tinh Không Tĩnh (Still Starfield)", "Still Starfield", "minor", "+10% status resistance."),
                    eff("Dưỡng Khí Tịch Mịch (Quiet Firmament Cultivation)", "Quiet Firmament Cultivation", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("thien_khung", "Hoàn Vũ Bất Diệt Khung (Indestructible Firmament Dome)", "Indestructible Firmament Dome", "keystone",
                "Your shields never decay over time and gain a minimum floor equal to 5% of your max health.",
                "Your attack is reduced by 12%"),
            cap("tinh_ap", "Thiên Khung Áp Đỉnh (Firmament Crushing Weight)", "Firmament Crushing Weight", "keystone",
                "While you hold a shield, foes deal 15% less damage and suffer +15% slower art cooldowns.",
                "Your basic attack speed is reduced by 12%"),
            cap("van_tuong_bao", "Vạn Tượng Quy Hoàn Vũ (All Phenomena Return to the Vault)", "All Phenomena Return to the Vault", "keystone",
                "When your shield breaks, immediately restore 6% max health and 6% max linh lực and inflict Exposed for 3 s (once per 12 s).",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 297. Tưởng Niệm Đạo — Way of Ancestral Remembrance (soul)
    # ------------------------------------------------------------------
    {
        "id": "tuong_niem",
        "name": "Tưởng Niệm Đạo",
        "title": "Cố Nhân Dư Ý",
        "gloss": "Way of Ancestral Remembrance",
        "summary": "Echoing memories convert past blows and fallen instants into radiant late-fight soul strikes.",
        "category": "soul",
        "accent": "#D7BDE2",
        "req": {},
        "silhouette": "sil_tuong_niem",
        "road_name": "Tưởng Niệm Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ Tưởng Niệm (First Glimpse of Remembrance)",
        "theme_stats": [
            "x_soul", "than_thuc_pct", "soul_res_pct", "crit_chance_pct",
            "crit_damage_pct", "linh_luc_pct", "tam_ma_resist_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "ky_uc_anh", "name": "Ký Ức Ảnh", "gloss": "Echoes of Memory",
                "small_name": "Ức Khí", "small": [("x_soul", [], 2.0), ("than_thuc_pct", [], 2.0)],
                "notables": [
                    ("Dư Ảnh Cổ (Ancient Echo)", [("x_soul", [], 3.5)]),
                    ("Thần Thức Sâu (Deep Recall)", [("than_thuc_pct", [], 3.5)]),
                    ("Niệm Không Phai (Unfading Trace)", [("x_soul", [], 2.5), ("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Tích Niệm Thành Quang (Memories Gather into Light)", "Memories Gather into Light", "major",
                             "Every time you are hit or fire an art, gain 1 Memory stack (cap 12, once per 1 s); each stack grants +2.5% soul damage."),
                "minors": [
                    eff("Dấu Xưa (Old Trace)", "Old Trace", "minor", "+10% soul damage."),
                    eff("Nhớ Rõ (Clear Recall)", "Clear Recall", "minor", "+10% thần thức."),
                ],
            },
            {
                "id": "tien_hien_y", "name": "Tiên Hiền Ý", "gloss": "Ancestral Intent",
                "small_name": "Hiền Khí", "small": [("crit_chance_pct", [], 2.0), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Ý Xưa Sáng Rõ (Radiant Legacy)", [("crit_chance_pct", [], 2.5)]),
                    ("Kiếm Ý Cổ Nhân (Forebear Edge)", [("crit_damage_pct", [], 2.5)]),
                    ("Hào Quang Nhớ Lại (Recalled Glory)", [("x_soul", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Hiền Giáng Ảnh (Ancestral Radiance)", "Ancestral Radiance", "major",
                             "At 8 or more Memory stacks, your soul hits gain +20% crit damage and trigger a radiant soul echo (c_trig 0.3, once per 2 s)."),
                "minors": [
                    eff("Tia Sáng Cũ (Old Spark)", "Old Spark", "minor", "+5% crit chance."),
                    eff("Ánh Ký Ức (Memory Gleam)", "Memory Gleam", "minor", "+14% crit damage."),
                ],
            },
            {
                "id": "hoai_niem_khac", "name": "Hoài Niệm Khắc", "gloss": "Etched Reminiscence",
                "small_name": "Khắc Khí", "small": [("art_speed_pct", [], 2.0), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Nhịp Xưa (Old Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Nguồn Cũ (Ancient Well)", [("linh_luc_pct", [], 2.5)]),
                    ("Thuận Nhịp Niệm (Flowing Memory)", [("art_speed_pct", [], 2.0), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Khắc Cốt Minh Tâm (Etched in Heart and Bone)", "Etched in Heart and Bone", "major",
                             "Your crits inflict 1 Slackened Soul stack for 3 s (once per 1.5 s) and restore 1.5% max linh lực."),
                "minors": [
                    eff("Nhắc Nhớ (Gentle Reminder)", "Gentle Reminder", "minor", "+8% art speed."),
                    eff("Đọc Bia Cổ (Read Ancient Steles)", "Read Ancient Steles", "minor", "+10% cơ duyên."),
                ],
            },
            {
                "id": "tinh_tam_du", "name": "Tĩnh Tâm Dư", "gloss": "Serene Vigil",
                "small_name": "Tĩnh Khí", "small": [("soul_res_pct", [], 2.0), ("tam_ma_resist_pct", [], 2.0)],
                "notables": [
                    ("Giữ Hồn Xưa (Keep the Old Soul)", [("soul_res_pct", [], 3.0)]),
                    ("Không Loạn Tâm (Unclouded Mind)", [("tam_ma_resist_pct", [], 3.5)]),
                    ("Lắng Lòng (Quiet Vigil)", [("soul_res_pct", [], 2.0), ("x_soul", [], 2.0)]),
                ],
                "major": eff("Thủ Hồn Bất Vong (Unforgotten Soul Guard)", "Unforgotten Soul Guard", "major",
                             "Every 5 s, gain +4% soul resistance per 4 Memory stacks held and cleanse 1 debuff."),
                "minors": [
                    eff("Hồn Định (Memory-Anchored Soul)", "Memory-Anchored Soul", "minor", "+10% soul resistance."),
                    eff("Thanh Niệm (Pure Remembrance)", "Pure Remembrance", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "vinh_hang_chung", "name": "Vĩnh Hằng Chứng", "gloss": "Eternal Witness",
                "small_name": "Chứng Khí", "small": [("x_soul", [], 2.0), ("than_thuc_pct", [], 2.0)],
                "notables": [
                    ("Chứng Kiến Muôn Đời (Witness of Ages)", [("x_soul", [], 3.0)]),
                    ("Tâm Ấn Sâu (Deep Soul Seal)", [("than_thuc_pct", [], 3.0)]),
                    ("Sáng Mãi Không Tắt (Undying Lantern)", [("crit_damage_pct", [], 2.0), ("soul_res_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Cổ Minh Chứng (Eternal Witness)", "Eternal Witness", "major",
                             "After 12 s in combat, gain +20% soul damage and +12% art speed for the rest of the fight."),
                "minors": [
                    eff("Lưu Niệm (Keep the Memory)", "Keep the Memory", "minor", "+8% thần thức."),
                    eff("Tưởng Niệm Tiên Sư (Honor the Forebears)", "Honor the Forebears", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("ky_uc_anh", "Cố Nhân Hiện Ảnh (Radiant Return of the Forebears)", "Radiant Return of the Forebears", "keystone",
                "At 12 Memory stacks, consume all stacks on your next art to unleash a massive soul echo (c_trig 0.85) that ignores 30% soul resistance.",
                "You deal 15% less physical damage"),
            cap("tien_hien_y", "Bất Diệt Niệm Quang (Undying Memory Radiance)", "Undying Memory Radiance", "keystone",
                "Each Memory stack also grants +1.5% crit chance and +2% crit damage.",
                "Your max health is reduced by 12%"),
            cap("tinh_tam_du", "Tâm Hồn Bất Vong (Soul That Cannot Fade)", "Soul That Cannot Fade", "keystone",
                "Once per fight, refuse defeat, heal 20% max health, and gain 12 Memory stacks immediately.",
                "Your healing taken from pills and external sources is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 298. Thiên Chức Đạo — Way of Celestial Weaving (arts)
    # ------------------------------------------------------------------
    {
        "id": "thien_chuc",
        "name": "Thiên Chức Đạo",
        "title": "Kinh Vĩ Chức Thiên",
        "gloss": "Way of Celestial Weaving",
        "summary": "Seamless formation and talisman thread stacks that tighten and empower every subsequent cast.",
        "category": "arts",
        "accent": "#82E0AA",
        "req": {},
        "silhouette": "sil_thien_chuc",
        "road_name": "Thiên Chức Lộ",
        "road_spec": [("formation_power_pct", [], 2.0)],
        "start_name": "Ngộ Thiên Chức (First Glimpse of Celestial Weaving)",
        "theme_stats": [
            "formation_power_pct", "talisman_power_pct", "art_speed_pct", "art_cost_pct",
            "talisman_ink_pct", "formation_upkeep_pct", "ward_efficiency_pct", "linh_luc_pct",
            "talisman_success",
        ],
        "facets": [
            {
                "id": "kinh_vi_tuyen", "name": "Kinh Vĩ Tuyến", "gloss": "Warp and Weft",
                "small_name": "Tuyến Khí", "small": [("art_speed_pct", [], 2.0), ("formation_power_pct", [], 1.5)],
                "notables": [
                    ("Sợi Kinh (Warp Thread)", [("formation_power_pct", [], 2.5)]),
                    ("Sợi Vĩ (Weft Thread)", [("art_speed_pct", [], 2.5)]),
                    ("Dệt Khít (Tight Weave)", [("art_speed_pct", [], 1.5), ("talisman_power_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Cơ Dệt Lưới (Weaving the Celestial Loom)", "Weaving the Celestial Loom", "major",
                             "Each art fired grants 1 Loom Thread stack (cap 8); each stack grants +3% art speed and +3% damage."),
                "minors": [
                    eff("Đưa Thoi (Throw the Shuttle)", "Throw the Shuttle", "minor", "+8% art speed."),
                    eff("Nối Chỉ Trận (Thread the Array)", "Thread the Array", "minor", "+10% formation power."),
                ],
            },
            {
                "id": "phu_tran_hop", "name": "Phù Trận Hợp", "gloss": "Talisman-Array Fusion",
                "small_name": "Hợp Khí", "small": [("talisman_power_pct", [], 2.0), ("formation_power_pct", [], 1.5)],
                "notables": [
                    ("Phù Dẫn Trận (Talisman Leads Array)", [("talisman_power_pct", [], 2.5)]),
                    ("Trận Hộ Phù (Array Guards Talisman)", [("formation_power_pct", [], 2.5)]),
                    ("Song Dệt (Twin Weave)", [("talisman_power_pct", [], 2.0), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Phù Trận Tương Sinh (Talisman and Array Entwined)", "Talisman and Array Entwined", "major",
                             "Every 3rd art fired triggers a woven talisman bolt (c_trig 0.4) and reduces the next art's cost by 20%."),
                "minors": [
                    eff("Mực Bền (Steady Ink)", "Steady Ink", "minor", "+10% talisman power."),
                    eff("Tiết Kiệm Phù Mặc (Conserve Talisman Ink)", "Conserve Talisman Ink", "minor", "+12% talisman ink."),
                ],
            },
            {
                "id": "tiet_tuyen", "name": "Tiết Tuyến", "gloss": "Seamless Tension",
                "small_name": "Tiết Khí", "small": [("art_cost_pct", [], 2.0), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Ít Hao Sợi (Lean Thread)", [("art_cost_pct", [], 2.5)]),
                    ("Cuộn Tơ Đầy (Full Spool)", [("linh_luc_pct", [], 2.5)]),
                    ("Trận Bền (Low Array Drain)", [("formation_upkeep_pct", [], 2.0), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Thu Tơ Hồi Khí (Reeling the Thread)", "Reeling the Thread", "major",
                             "When you fire an art at 4 or more Loom Thread stacks, restore 3% max linh lực (once per 2.5 s)."),
                "minors": [
                    eff("Giảm Hao Tổn (Reduced Cost)", "Reduced Cost", "minor", "+10% art cost reduction."),
                    eff("Vận Trận Nhẹ (Light Array Upkeep)", "Light Array Upkeep", "minor", "+12% formation upkeep reduction."),
                ],
            },
            {
                "id": "thien_y_bao", "name": "Thiên Y Bảo", "gloss": "Celestial Mantle",
                "small_name": "Y Khí", "small": [("ward_efficiency_pct", [], 2.0), ("talisman_power_pct", [], 1.5)],
                "notables": [
                    ("Áo Dệt Mây (Cloud-Woven Robe)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Lưới Hộ Thân (Woven Ward)", [("ward_efficiency_pct", [], 2.0), ("linh_luc_pct", [], 1.5)]),
                    ("Vẽ Phù Nhanh (Swift Brush)", [("talisman_success", [], 2.5)]),
                ],
                "major": eff("Thiên Y Vô Phùng (Seamless Celestial Robe)", "Seamless Celestial Robe", "major",
                             "Every 2nd art fired grants a 4% max-health shield for 4 s and 1 Wood buff stack."),
                "minors": [
                    eff("Lụa Linh (Spirit Silk)", "Spirit Silk", "minor", "+10% ward efficiency."),
                    eff("Khéo Tay Dệt Phù (Skilled Talisman Craft)", "Skilled Talisman Craft", "minor", "+10% talisman success."),
                ],
            },
            {
                "id": "luoi_troi", "name": "Lưới Trời", "gloss": "Sky Net",
                "small_name": "Lưới Khí", "small": [("art_speed_pct", [], 1.5), ("formation_power_pct", [], 2.0)],
                "notables": [
                    ("Thắt Nút (Tight Knot)", [("formation_power_pct", [], 2.5)]),
                    ("Vây Khốn (Closing Mesh)", [("art_speed_pct", [], 2.5)]),
                    ("Mắt Lưới Dày (Fine Mesh)", [("art_cost_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Thiên La Khít Khao (Tightening Sky Net)", "Tightening Sky Net", "major",
                             "Your arts inflict 1 Snared stack for 3 s (once per 1.5 s); foes with 4 or more Snared stacks take +12% damage."),
                "minors": [
                    eff("Giữ Chỉ (Hold the Line)", "Hold the Line", "minor", "+10% talisman keep chance."),
                    eff("Dệt Đạo Trong Tĩnh (Weave in Stillness)", "Weave in Stillness", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("kinh_vi_tuyen", "Cửu Thiên Thần Chức (Nine-Heaven Celestial Loom)", "Nine-Heaven Celestial Loom", "keystone",
                "Loom Thread cap increases to 12; at 12 stacks, every art fired also triggers a free woven hit (c_trig 0.45, once per 1.5 s).",
                "Your basic attack damage is reduced by 20%"),
            cap("phu_tran_hop", "Vạn Phù Quy Nhất Trận (Ten Thousand Talismans in One Array)", "Ten Thousand Talismans in One Array", "keystone",
                "Talismans fire 30% faster and cost 25% less linh lực.",
                "Your physical armor penetration is reduced by 20%"),
            cap("luoi_troi", "Thiên La Địa Võng (Heaven-and-Earth Snaring Web)", "Heaven-and-Earth Snaring Web", "keystone",
                "At 8 or more Loom Thread stacks, your arts cannot be evaded and strip 1 enemy buff stack on hit (once per 2 s).",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 299. Bất Định Đạo — Way of Infinite Uncertainty (rules)
    # ------------------------------------------------------------------
    {
        "id": "bat_dinh",
        "name": "Bất Định Đạo",
        "title": "Vô Thường Biến Ảo",
        "gloss": "Way of Infinite Uncertainty",
        "summary": "Cyclic pulse unpredictability swinging crit, evade, and haste while throwing rigid foes off balance.",
        "category": "rules",
        "accent": "#F7DC6F",
        "req": {},
        "silhouette": "sil_bat_dinh",
        "road_name": "Bất Định Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Bất Định (First Glimpse of Infinite Uncertainty)",
        "theme_stats": [
            "crit_chance_pct", "evade_pct", "basic_speed_pct", "art_speed_pct",
            "crit_damage_pct", "co_duyen_pct", "escape_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "bien_nhuan", "name": "Biến Nhuận", "gloss": "Shifting Pulse",
                "small_name": "Biến Khí", "small": [("evade_pct", [], 2.0), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Bước Vô Định (Erratic Step)", [("evade_pct", [], 2.5)]),
                    ("Nhịp Nhảy Cói (Skipping Pulse)", [("basic_speed_pct", [], 2.5)]),
                    ("Khó Đoán (Unpredictable)", [("evade_pct", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Xúc Xắc Vô Thường (Dice of Impermanence)", "Dice of Impermanence", "major",
                             "Every 3 s, cycle your Uncertainty phase (cap 3): gain +8% evade and +10% basic speed, shifting rhythm each pulse."),
                "minors": [
                    eff("Chuyển Thân (Erratic Slip)", "Erratic Slip", "minor", "+6% evade."),
                    eff("Đổi Nhịp (Shift Cadence)", "Shift Cadence", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "ngau_nhien_kich", "name": "Ngẫu Nhiên Kích", "gloss": "Capricious Strike",
                "small_name": "Ngẫu Khí", "small": [("crit_chance_pct", [], 2.0), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Đòn Bất Ngờ (Sudden Flash)", [("crit_chance_pct", [], 2.5)]),
                    ("Nổ Bất Định (Wild Burst)", [("crit_damage_pct", [], 2.5)]),
                    ("Chớp Thời Cơ (Seize the Flicker)", [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 2.0)]),
                ],
                "major": eff("Bất Định Bạo Phát (Uncertain Flash)", "Uncertain Flash", "major",
                             "Your hits have a 25% chance to deal +30% crit damage and grant +6% crit chance for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Mũi Lạ (Odd Angle)", "Odd Angle", "minor", "+6% crit chance."),
                    eff("Sắc Bất Ngờ (Sudden Bite)", "Sudden Bite", "minor", "+15% crit damage."),
                ],
            },
            {
                "id": "loan_the_dich", "name": "Loạn Thế Địch", "gloss": "Disrupting Order",
                "small_name": "Loạn Khí", "small": [("accuracy_pct", [], 2.0), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Phá Nhịp Địch (Break Foe Rhythm)", [("accuracy_pct", [], 2.5)]),
                    ("Lệch Thế (Off-Balance)", [("art_speed_pct", [], 2.5)]),
                    ("Ảo Ảnh Chiêu (Feint Cast)", [("evade_pct", [], 1.5), ("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Làm Lệch Quỹ Đạo (Derail the Orbit)", "Derail the Orbit", "major",
                             "When you evade or crit, inflict Off Guard on the foe for 1 s and Blinded for 2 s (once per 2 s)."),
                "minors": [
                    eff("Nhiễu Tầm Nhìn (Blur the Eye)", "Blur the Eye", "minor", "Your hits inflict 1 Fogged stack for 3 s (once per 1.5 s)."),
                    eff("Bắt Sơ Hở (Catch the Slip)", "Catch the Slip", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "phong_hoa_vo_dinh", "name": "Phong Hóa Vô Định", "gloss": "Wind of Chance",
                "small_name": "Phong Khí", "small": [("co_duyen_pct", [], 2.0), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Gặp Duyên Lạ (Strange Fortune)", [("co_duyen_pct", [], 2.5)]),
                    ("Thoát Thân Nhanh (Slip the Net)", [("escape_pct", [], 2.5)]),
                    ("Gió Đổi Chiều (Turning Wind)", [("evade_pct", [], 2.0), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Gió Đổi Chiều (Turning Wind)", "Turning Wind", "major",
                             "When you evade an attack, gain +12% art speed and +12% basic speed for 3 s (once per 2 s)."),
                "minors": [
                    eff("Duyên Bất Ngờ (Unexpected Boon)", "Unexpected Boon", "minor", "+12% cơ duyên."),
                    eff("Thoát Trong Chớp Mắt (Vanish in a Blink)", "Vanish in a Blink", "minor", "+12% escape."),
                ],
            },
            {
                "id": "vo_tuong_hoan", "name": "Vô Tướng Hoàn", "gloss": "Formless Cycle",
                "small_name": "Hoàn Khí", "small": [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 2.0)],
                "notables": [
                    ("Không Định Hình (No Fixed Form)", [("evade_pct", [], 2.5)]),
                    ("Xoay Vần Nhanh (Swift Turn)", [("art_speed_pct", [], 2.5)]),
                    ("Biến Khôn Lường (Fathomless Shift)", [("crit_damage_pct", [], 2.0), ("co_duyen_pct", [], 1.5)]),
                ],
                "major": eff("Vô Tướng Biến Ảo (Formless Shifting)", "Formless Shifting", "major",
                             "Every 4th hit or art grants 1 Wind buff stack and a 25% chance to trigger a free flicker hit (c_trig 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Nhịp Lạ (Unfixed Tempo)", "Unfixed Tempo", "minor", "+8% art speed."),
                    eff("Ngộ Đạo Trong Biến Động (Glimpse in Flux)", "Glimpse in Flux", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("bien_nhuan", "Vạn Biến Vô Định Thân (Ten-Thousand-Shift Body)", "Ten-Thousand-Shift Body", "keystone",
                "Your evade rolls are checked twice and every evade restores 2% max linh lực (once per 1.5 s).",
                "Your block rating is set to 0"),
            cap("ngau_nhien_kich", "Bất Định Thần Kích (Uncertain God-Strike)", "Uncertain God-Strike", "keystone",
                "Your crits have a 35% chance to trigger an extra flash hit (c_trig 0.45, once per 1 s) and inflict Off Guard.",
                "Your defense is reduced by 15%"),
            cap("loan_the_dich", "Phá Quy Tắc Vô Thường (Shatter Rigid Law)", "Shatter Rigid Law", "keystone",
                "Hits against Off Guard or Blinded foes ignore block and deal +25% damage.",
                "Your ward shields have 20% less maximum capacity"),
        ],
    },

    # ------------------------------------------------------------------
    # 300. Nhất Khí Đạo — Way of the One Primordial Breath (soul)
    # ------------------------------------------------------------------
    {
        "id": "nhat_khi",
        "name": "Nhất Khí Đạo",
        "title": "Nhất Khí Hóa Tam Thanh",
        "gloss": "Way of the One Primordial Breath",
        "summary": "Splitting one primordial core qi into cascading triple micro-echoes and protective qi decoys.",
        "category": "soul",
        "accent": "#A9CCE3",
        "req": {},
        "silhouette": "sil_nhat_khi",
        "road_name": "Nhất Khí Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Ngộ Nhất Khí (First Glimpse of the One Breath)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_regen_inc_pct", "x_soul", "art_speed_pct",
            "evade_pct", "basic_speed_pct", "than_thuc_pct", "crit_chance_pct",
        ],
        "facets": [
            {
                "id": "nguyen_khi_nhat", "name": "Nguyên Khí Nhất", "gloss": "One Core Breath",
                "small_name": "Nguyên Khí", "small": [("linh_luc_pct", [], 2.0), ("linh_luc_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Khí Hải Sâu (Deep Qi Sea)", [("linh_luc_pct", [], 3.0)]),
                    ("Hơi Thở Dài (Long Breath)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Tụ Nguyên (Gather the Origin)", [("linh_luc_pct", [], 2.0), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Khí Quy Nguyên (One Breath Returns to Origin)", "One Breath Returns to Origin", "major",
                             "Every 4 s, restore 3% max linh lực and gain +10% art speed for 3 s while above 50% linh lực."),
                "minors": [
                    eff("Đầy Khí Hải (Full Qi Sea)", "Full Qi Sea", "minor", "+12% max linh lực."),
                    eff("Tức Khí Nhanh (Swift Breath)", "Swift Breath", "minor", "+12% linh lực regeneration."),
                ],
            },
            {
                "id": "hoa_tam_thanh", "name": "Hóa Tam Thanh", "gloss": "Triple Manifestation",
                "small_name": "Tam Khí", "small": [("x_soul", [], 2.0), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Phân Ba Luồng (Split in Three)", [("x_soul", [], 3.0)]),
                    ("Nhịp Ba Liên Hoàn (Triple Cadence)", [("basic_speed_pct", [], 3.0)]),
                    ("Tam Khí Đồng Chấn (Threefold Resonance)", [("x_soul", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Khí Hóa Tam Ảnh (One Breath Splits into Three Echoes)", "One Breath Splits into Three Echoes", "major",
                             "Every 3rd art fired unleashes 3 cascading micro-echoes (c_trig 0.22 each, once per 2 s)."),
                "minors": [
                    eff("Dư Âm Khí (Breath Echo)", "Breath Echo", "minor", "+10% soul damage."),
                    eff("Nhịp Nhanh (One-Qi Cadence)", "One-Qi Cadence", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "phan_than_anh", "name": "Phân Thân Ảnh", "gloss": "Qi Decoy",
                "small_name": "Ảnh Khí", "small": [("evade_pct", [], 2.0), ("than_thuc_pct", [], 2.0)],
                "notables": [
                    ("Bóng Khí (Qi Phantom)", [("evade_pct", [], 3.0)]),
                    ("Thần Thức Phân Thân (Mind Split)", [("than_thuc_pct", [], 3.0)]),
                    ("Ảo Thân Nhẹ (Light Phantom)", [("evade_pct", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Khí Ảnh Thế Thân (Primordial Qi Decoy)", "Primordial Qi Decoy", "major",
                             "At fight start and every 12 s, summon 1 qi decoy that absorbs a hit; when a decoy is struck, restore 2.5% max linh lực."),
                "minors": [
                    eff("Bóng Mờ (Faint Silhouette)", "Faint Silhouette", "minor", "+6% evade."),
                    eff("Ý Thức Rộng (Broad Spirit)", "Broad Spirit", "minor", "+10% thần thức."),
                ],
            },
            {
                "id": "hoi_luyen_khi", "name": "Hồi Luyện Khí", "gloss": "Cycling Breath",
                "small_name": "Luyện Khí", "small": [("art_speed_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Vòng Khí Tròn (Complete Breath Cycle)", [("art_speed_pct", [], 2.5)]),
                    ("Tia Khí Sắc (Sharp Qi Spark)", [("crit_chance_pct", [], 2.0)]),
                    ("Lưu Chuyển Không Ngừng (Ceaseless Flow)", [("linh_luc_regen_inc_pct", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tam Khí Tuần Hoàn (Three-Breath Circulation)", "Three-Breath Circulation", "major",
                             "Whenever your decoy is struck or you crit, gain +12% art speed for 3 s (once per 2 s)."),
                "minors": [
                    eff("Thở Đều (Measured Primordial Breath)", "Measured Primordial Breath", "minor", "+8% art speed."),
                    eff("Tập Khí Tĩnh (Quiet Breath Practice)", "Quiet Breath Practice", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "hop_nhat_lai", "name": "Hợp Nhất Lại", "gloss": "Reconvergence",
                "small_name": "Hợp Khí", "small": [("x_soul", [], 1.5), ("linh_luc_pct", [], 2.0)],
                "notables": [
                    ("Thu Tam Về Nhất (Three Return to One)", [("x_soul", [], 2.5)]),
                    ("Khí Tụ Đan Điền (Dantian Convergence)", [("linh_luc_pct", [], 2.5)]),
                    ("Sáng Suốt (Lucid Core)", [("crit_chance_pct", [], 2.0), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Ảnh Quy Nhất Khí (All Echoes Return to One)", "All Echoes Return to One", "major",
                             "Every 6 hits landed, unleash a convergent soul pulse (c_trig 0.4) and gain 1 Wind buff stack."),
                "minors": [
                    eff("Mũi Khí Bén (Keen Breath)", "Keen Breath", "minor", "+5% crit chance."),
                    eff("Dẫn Khí Tuần Thú (Spirit-Beast Breath)", "Spirit-Beast Breath", "minor", "+10% taming chance."),
                ],
            },
        ],
        "capstones": [
            cap("hoa_tam_thanh", "Nhất Khí Tam Thanh Chân Quyết (True Art of the Triple Breath)", "True Art of the Triple Breath", "keystone",
                "Your free micro-echoes gain +35% damage and every crit also fires 1 soul micro-echo (c_trig 0.25, once per 1.2 s).",
                "Your single-hit burst damage above 25% of foe max health is reduced by 15%"),
            cap("phan_than_anh", "Tam Thân Bất Diệt Ảnh (Threefold Undying Phantoms)", "Threefold Undying Phantoms", "keystone",
                "Qi Decoy triggers every 8 s instead of 12 s and each decoy struck deals 25% return soul damage.",
                "Your defense is reduced by 15%"),
            cap("nguyen_khi_nhat", "Hỗn Nguyên Nhất Khí Hải (Primordial One-Breath Sea)", "Primordial One-Breath Sea", "keystone",
                "While above 60% linh lực, your arts deal +22% more damage and cost 15% less linh lực.",
                "Your max health is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 301. Vạn Cổ Đạo — Way of Ten Thousand Ages (life)
    # ------------------------------------------------------------------
    {
        "id": "van_co",
        "name": "Vạn Cổ Đạo",
        "title": "Trường Thanh Bất Lão",
        "gloss": "Way of Ten Thousand Ages",
        "summary": "Evergreen vitality that out-heals attrition and steadily multiplies combat stamina across long fights.",
        "category": "life",
        "accent": "#58D68D",
        "req": {},
        "silhouette": "sil_van_co",
        "road_name": "Vạn Cổ Lộ",
        "road_spec": [("health_regen_inc_pct", [], 2.0)],
        "start_name": "Ngộ Vạn Cổ (First Glimpse of Ten Thousand Ages)",
        "theme_stats": [
            "health_regen_inc_pct", "healing_pct", "healing_taken_pct", "khi_huyet_pct",
            "lifespan_pct", "defense_pct", "status_resist_pct", "resist_pct",
            "herb_growth_pct",
        ],
        "facets": [
            {
                "id": "truong_thanh_moc", "name": "Trường Thanh Mộc", "gloss": "Evergreen Root",
                "small_name": "Thanh Khí", "small": [("health_regen_inc_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Rễ Sâu Ngàn Năm (Millennium Root)", [("khi_huyet_pct", [], 3.0)]),
                    ("Nhựa Sống Dồi Dào (Abundant Sap)", [("health_regen_inc_pct", [], 3.0)]),
                    ("Cây Già Xanh Tốt (Evergreen Crown)", [("health_regen_inc_pct", [], 2.0), ("defense_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Cổ Trường Thanh (Evergreen Vitality)", "Evergreen Vitality", "major",
                             "Every 4 s, heal 2.5% max health and gain 1 Age stack (cap 8); each stack grants +4% health regeneration."),
                "minors": [
                    eff("Mầm Xanh (Fresh Sprout)", "Fresh Sprout", "minor", "+12% health regeneration."),
                    eff("Gốc Vững (Deep Trunk)", "Deep Trunk", "minor", "+10% max health."),
                ],
            },
            {
                "id": "sinh_tuc_lien", "name": "Sinh Tức Liên", "gloss": "Unbroken Renewal",
                "small_name": "Sinh Khí", "small": [("healing_pct", [], 2.0), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Sinh Khí Tuần Hoàn (Circling Life)", [("healing_pct", [], 2.5)]),
                    ("Thụ Dưỡng Sâu (Deep Nourish)", [("healing_taken_pct", [], 2.5)]),
                    ("Mạch Sống Mạnh (Strong Pulse)", [("healing_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Sinh Bất Tức (Ever-Ancient Renewal)", "Ever-Ancient Renewal", "major",
                             "Whenever you are healed, gain a 2.5% max-health shield for 4 s (once per 3 s)."),
                "minors": [
                    eff("Dưỡng Mạch (Mend Meridian)", "Mend Meridian", "minor", "+10% healing."),
                    eff("Hấp Thu Sinh Khí (Ageless Vitality Draw)", "Ageless Vitality Draw", "minor", "+10% healing taken."),
                ],
            },
            {
                "id": "bat_lao_the", "name": "Bất Lão Thể", "gloss": "Ageless Frame",
                "small_name": "Lão Khí", "small": [("lifespan_pct", [], 2.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Thọ Nguyên Dài (Long Span)", [("lifespan_pct", [], 3.5)]),
                    ("Không Hủ Mục (Incorruptible)", [("status_resist_pct", [], 2.5)]),
                    ("Cốt Tủy Bền (Ageless Marrow)", [("lifespan_pct", [], 2.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Cổ Bất Hủ (Incorruptible Across Ages)", "Incorruptible Across Ages", "major",
                             "Every 6 s, cleanse 1 debuff and reduce incoming tick damage by 20%."),
                "minors": [
                    eff("Thọ Khí Trường Tồn (Enduring Lifespan)", "Enduring Lifespan", "minor", "+12% lifespan."),
                    eff("Kháng Suy Tàn (Resist Decay)", "Resist Decay", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "tich_niem_nien", "name": "Tích Niên Luân", "gloss": "Growth Rings",
                "small_name": "Luân Khí", "small": [("defense_pct", [], 2.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Vòng Gỗ Cứng (Hard Growth Ring)", [("defense_pct", [], 3.0)]),
                    ("Vỏ Dày Chống Bão (Storm-Proof Bark)", [("resist_pct", [], 2.5)]),
                    ("Chịu Đựng Thời Gian (Weather the Ages)", [("defense_pct", [], 2.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Niên Luân Bất Động (Rings of Endurance)", "Rings of Endurance", "major",
                             "Each Age stack also grants +2% all resistances and +2% damage dampening."),
                "minors": [
                    eff("Vỏ Cổ Thụ (Ancient Bark)", "Ancient Bark", "minor", "+10% defense."),
                    eff("Kháng Bão Tố (Weather the Storm)", "Weather the Storm", "minor", "+10% all resistances."),
                ],
            },
            {
                "id": "hoi_xuan_co", "name": "Hồi Xuân Cổ", "gloss": "Ancient Spring",
                "small_name": "Xuân Khí", "small": [("health_regen_inc_pct", [], 1.5), ("healing_pct", [], 2.0)],
                "notables": [
                    ("Mùa Xuân Trở Lại (Returning Spring)", [("healing_pct", [], 2.5)]),
                    ("Lộc Non Nảy Mầm (New Buds)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Vườn Thảo Dược (Ancient Herb Grove)", [("herb_growth_pct", [], 3.0)]),
                ],
                "major": eff("Khô Mộc Phùng Xuân (Ancient Bough Reblooms)", "Ancient Bough Reblooms", "major",
                             "When you drop below 40% health, heal 12% max health and gain 2 Wood buff stacks (once per 16 s)."),
                "minors": [
                    eff("Chăm Vườn Cổ (Tend the Grove)", "Tend the Grove", "minor", "+12% herb growth."),
                    eff("Dưỡng Thọ Tu Hành (Longevity Cultivation)", "Longevity Cultivation", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("truong_thanh_moc", "Vạn Cổ Bất Tử Thân (Immortal Evergreen Body)", "Immortal Evergreen Body", "keystone",
                "Once per fight, refuse defeat, heal 28% max health, and gain 8 Age stacks immediately.",
                "Your crit damage is reduced by 20%"),
            cap("sinh_tuc_lien", "Sinh Mệnh Hải Vô Tận (Boundless Ocean of Vitality)", "Boundless Ocean of Vitality", "keystone",
                "Excess healing over max health converts into a shield (up to 15% max health) and grants +15% healing.",
                "Your attack is reduced by 12%"),
            cap("tich_niem_nien", "Thiên Niên Niên Luân (Thousand-Year Growth Rings)", "Thousand-Year Growth Rings", "keystone",
                "Age stack cap increases to 14; at 10 or more stacks, you are immune to Withering and Stagnation.",
                "Your basic attack speed is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 302. Thái Nhất Đạo — Way of the Supreme One (rules)
    # ------------------------------------------------------------------
    {
        "id": "thai_nhat",
        "name": "Thái Nhất Đạo",
        "title": "Thái Nhất Hợp Đạo",
        "gloss": "Way of the Supreme One",
        "summary": "Grand harmonizing synthesis rewarding broad mastery across distinct facets with balanced offence, defence, and sustain.",
        "category": "rules",
        "accent": "#FAD7A0",
        "req": {},
        "silhouette": "sil_thai_nhat",
        "road_name": "Thái Nhất Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Ngộ Thái Nhất (First Glimpse of the Supreme One)",
        "theme_stats": [
            "dao_tam", "attack_pct", "defense_pct", "resist_pct",
            "art_speed_pct", "crit_chance_pct", "ward_efficiency_pct", "linh_luc_pct",
            "ngo_tinh",
        ],
        "facets": [
            {
                "id": "nhat_the_hoa", "name": "Nhất Thể Hòa", "gloss": "Unified Harmony",
                "small_name": "Hòa Khí", "small": [("attack_pct", [], 1.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Công Thủ Song Toàn (Offence and Defence as One)", [("attack_pct", [], 2.0), ("defense_pct", [], 2.0)]),
                    ("Đạo Tâm Vững (Steady Dao Heart)", [("dao_tam", [], 2.5)]),
                    ("Hài Hòa Khí Tượng (Balanced Aura)", [("resist_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Thái Nhất Quy Tông (All Paths Return to the One)", "All Paths Return to the One", "major",
                             "Every 3 s, gain 1 Harmony stack (cap 6); each stack grants +2.5% attack, +2.5% defense, and +2% all resistances."),
                "minors": [
                    eff("Tâm Chính (Centered Heart)", "Centered Heart", "minor", "+8% attack and +8% defense."),
                    eff("Đạo Tâm Tròn Đầy (Whole Dao Heart)", "Whole Dao Heart", "minor", "+10 dao tâm."),
                ],
            },
            {
                "id": "ngu_hanh_tuan", "name": "Ngũ Hành Tuần", "gloss": "Five-Phase Cycle",
                "small_name": "Tuần Khí", "small": [("resist_pct", [], 2.0), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Khí Tương Sinh (Mutual Generation)", [("linh_luc_pct", [], 2.5)]),
                    ("Ngũ Khí Hộ Thân (Five-Phase Guard)", [("resist_pct", [], 2.5)]),
                    ("Thuận Vận (Smooth Cycle)", [("art_speed_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Khí Triều Nguyên (Five Phases Salute the Origin)", "Five Phases Salute the Origin", "major",
                             "When you fire an art, gain 1 Fire or Water buff stack (alternating via pulse, once per 3 s) and restore 2% max linh lực."),
                "minors": [
                    eff("Khí Hải Hài Hòa (Balanced Qi Sea)", "Balanced Qi Sea", "minor", "+10% max linh lực."),
                    eff("Ngũ Hành Đều Đặn (Even Five Phases)", "Even Five Phases", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "van_phap_thong", "name": "Vạn Pháp Thông", "gloss": "Universal Fluency",
                "small_name": "Thông Khí", "small": [("art_speed_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Thông Suốt Pháp Môn (Fluent in All Arts)", [("art_speed_pct", [], 2.5)]),
                    ("Đánh Đúng Điểm (True Strike)", [("crit_chance_pct", [], 2.0)]),
                    ("Hợp Nhịp Công Kích (Unified Tempo)", [("attack_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Pháp Thông Dung (All Laws Harmonized)", "All Laws Harmonized", "major",
                             "At 4 or more Harmony stacks, your hits and arts gain +12% armor penetration and +10% art speed."),
                "minors": [
                    eff("Mạch Thông (Clear Channels)", "Clear Channels", "minor", "+8% art speed."),
                    eff("Ánh Nhìn Sáng (Primal-One Gaze)", "Primal-One Gaze", "minor", "+5% crit chance."),
                ],
            },
            {
                "id": "thai_nhat_bao", "name": "Thái Nhất Bảo", "gloss": "Supreme Safeguard",
                "small_name": "Bảo Khí", "small": [("ward_efficiency_pct", [], 2.0), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Tráo Thái Nhất (Supreme Canopy)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Giữ Thế Cân Bằng (Hold the Balance)", [("defense_pct", [], 2.5)]),
                    ("Không Thiên Lệch (Impartial Guard)", [("resist_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Thái Nhất Hộ Chân (Supreme One True Guard)", "Supreme One True Guard", "major",
                             "Every 6 s, gain a 4% max-health shield for 4 s and cleanse 1 debuff if you hold 3 or more Harmony stacks."),
                "minors": [
                    eff("Hộ Tráo Tròn (Round Ward)", "Round Ward", "minor", "+10% ward efficiency."),
                    eff("Tâm Không Động (Unmoved Center)", "Unmoved Center", "minor", "+8% defense."),
                ],
            },
            {
                "id": "dai_dao_chi_gian", "name": "Đại Đạo Chí Giản", "gloss": "Simplicity of the Great Dao",
                "small_name": "Giản Khí", "small": [("dao_tam", [], 2.0), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Ít Mà Tinh (Less Yet Pure)", [("dao_tam", [], 2.5)]),
                    ("Một Đường Thẳng (Straight Path)", [("attack_pct", [], 2.5)]),
                    ("Ngộ Đạo Tự Nhiên (Effortless Insight)", [("ngo_tinh", [], 2.5)]),
                ],
                "major": eff("Đại Đạo Quy Giản (Great Dao Returns to Simplicity)", "Great Dao Returns to Simplicity", "major",
                             "Start every fight with 3 Harmony stacks; at 6 stacks, deal +15% more damage and heal 1.5% max health every 4 s."),
                "minors": [
                    eff("Chí Giản (Pure Simplicity)", "Pure Simplicity", "minor", "+10% attack."),
                    eff("Tĩnh Ngộ Thái Nhất (Quiet Supreme Insight)", "Quiet Supreme Insight", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("nhat_the_hoa", "Thái Nhất Hỗn Thành (Supreme One Complete Synthesis)", "Supreme One Complete Synthesis", "keystone",
                "Harmony stack cap increases to 10; at 10 stacks, gain +15% crit chance, +15% ward efficiency, and +15% soul resistance.",
                "You cannot stack any single stat modifier from this Way past 10 Harmony stacks"),
            cap("van_phap_thong", "Nhất Lý Thông Vạn Pháp (One Principle Pierces Ten Thousand Laws)", "One Principle Pierces Ten Thousand Laws", "keystone",
                "Every 4th hit or art triggers a balanced Dao pulse (c_trig 0.4, once per 1.5 s) that ignores 25% of foe resistances.",
                "Your max health is reduced by 10%"),
            cap("dai_dao_chi_gian", "Thái Nhất Vô Ngại (Unobstructed Supreme One)", "Unobstructed Supreme One", "keystone",
                "At 6 or more Harmony stacks, you are immune to Sealed Meridian and Silence and gain +10% damage dampening.",
                "Your healing taken is reduced by 15%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("khai_thien", "One Cleave Breaks All Laws"), ("hoan_vu", "Indestructible Firmament Dome")),
    (("tuong_niem", "Radiant Return of the Forebears"), ("van_co", "Immortal Evergreen Body")),
    (("bat_dinh", "Ten-Thousand-Shift Body"), ("thien_chuc", "Nine-Heaven Celestial Loom")),
    (("bat_dinh", "Ten-Thousand-Shift Body"), ("khai_thien", "Heaven-and-Earth Cleaving Axe")),
    (("nhat_khi", "True Art of the Triple Breath"), ("thai_nhat", "Supreme One Complete Synthesis")),
    # Cross-Way hard contradictions: stealth vs broad-daylight, dual-strike vs zero-strike/no-crit
    (("chinh", "Broad-Daylight Judgment"), ("tang_an", "First Strike from the Void")),
    (("song_kiem", "Left Sunders, Right Slays"), ("luu_chuyen", "Ward-to-Spirit Turbine")),
    (("song_kiem", "Left Sunders, Right Slays"), ("xa_renounce", "Great Renunciation Burst")),
    # Cross-Way hard contradictions: 7 no-evade bans vs 9 evade triggers (62 new; ngoc_ty<->phuong_vi is in wave19a.py)
    (("khe_pact", "Immutable Dual Covenant"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("khe_pact", "Immutable Dual Covenant"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("khe_pact", "Immutable Dual Covenant"), ("lu_khach", "Treading Snow Without Trace")),
    (("khe_pact", "Immutable Dual Covenant"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("khe_pact", "Immutable Dual Covenant"), ("phuong_vi", "Void-Bearing Blink")),
    (("khe_pact", "Immutable Dual Covenant"), ("thai_hu", "True Vacuum Body")),
    (("khe_pact", "Immutable Dual Covenant"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("khe_pact", "Immutable Dual Covenant"), ("tu_do", "No Chain Can Hold the Wind")),
    (("khe_pact", "Immutable Dual Covenant"), ("vo_nga", "Body Becomes Emptiness")),
    (("ky_luat", "Iron-Locked Poise"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("ky_luat", "Iron-Locked Poise"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("ky_luat", "Iron-Locked Poise"), ("lu_khach", "Treading Snow Without Trace")),
    (("ky_luat", "Iron-Locked Poise"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("ky_luat", "Iron-Locked Poise"), ("phuong_vi", "Void-Bearing Blink")),
    (("ky_luat", "Iron-Locked Poise"), ("thai_hu", "True Vacuum Body")),
    (("ky_luat", "Iron-Locked Poise"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("ky_luat", "Iron-Locked Poise"), ("tu_do", "No Chain Can Hold the Wind")),
    (("ky_luat", "Iron-Locked Poise"), ("vo_nga", "Body Becomes Emptiness")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("lu_khach", "Treading Snow Without Trace")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("thai_hu", "True Vacuum Body")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("tu_do", "No Chain Can Hold the Wind")),
    (("ngoc_ty", "Eternal Earth-Anchor Seal"), ("vo_nga", "Body Becomes Emptiness")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("lu_khach", "Treading Snow Without Trace")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("phuong_vi", "Void-Bearing Blink")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("thai_hu", "True Vacuum Body")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("tu_do", "No Chain Can Hold the Wind")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("vo_nga", "Body Becomes Emptiness")),
    (("suong", "Eternal Rime Bastion"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("suong", "Eternal Rime Bastion"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("suong", "Eternal Rime Bastion"), ("lu_khach", "Treading Snow Without Trace")),
    (("suong", "Eternal Rime Bastion"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("suong", "Eternal Rime Bastion"), ("phuong_vi", "Void-Bearing Blink")),
    (("suong", "Eternal Rime Bastion"), ("thai_hu", "True Vacuum Body")),
    (("suong", "Eternal Rime Bastion"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("suong", "Eternal Rime Bastion"), ("tu_do", "No Chain Can Hold the Wind")),
    (("suong", "Eternal Rime Bastion"), ("vo_nga", "Body Becomes Emptiness")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("lu_khach", "Treading Snow Without Trace")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("phuong_vi", "Void-Bearing Blink")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("thai_hu", "True Vacuum Body")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("tu_do", "No Chain Can Hold the Wind")),
    (("tan_parasol", "Unbroken Spirit Parasol"), ("vo_nga", "Body Becomes Emptiness")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("bat_dinh", "Ten-Thousand-Shift Body")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("linh_vuu", "Nine-Cloud Spirit Ape")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("lu_khach", "Treading Snow Without Trace")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("phien_thuyen", "Gale-Winged Spirit Sail")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("phuong_vi", "Void-Bearing Blink")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("thai_hu", "True Vacuum Body")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("thoat_tuc", "Tread the Void, Ride the Wind")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("tu_do", "No Chain Can Hold the Wind")),
    (("truong_staff", "Scepter Anchoring Mountains"), ("vo_nga", "Body Becomes Emptiness")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("bat_dinh", "Ten-Thousand-Shift Body"): (["evade"], ["block"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 295. khai_thien ===
    "World-Cleaving Windup": _dao_eff(
        "khai_thien",
        "Every 2 s gain 1 Cleave Charge (cap 5); at 5 charges your next hit consumes them to deal +40% damage and ignore block.",
        [
            {"id": "eff:World-Cleaving Windup tick", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "khai_thien_charge", "add": 1}}]},
            {"id": "eff:World-Cleaving Windup burst", "on": "hit_landed",
             "if": [{"read": "own.counter.khai_thien_charge", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "khai_thien_charge", "set": 0}},
                    {"mod": {"dmg_more": 40, "ignore_block": True, "for": 1}}]},
        ],
        counters=[{"id": "khai_thien_charge", "cap": 5, "growing": True}],
    ),
    "Heavy Edge": _dao_eff(
        "khai_thien",
        "+12% attack.",
        [{"id": "eff:Heavy Edge", "on": "always", "do": [{"mod": {"L3": 12}}]}],
    ),
    "Break the Haze": _dao_eff(
        "khai_thien",
        "+10% pierce.",
        [{"id": "eff:Break the Haze", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Parting Clear and Turbid": _dao_eff(
        "khai_thien",
        "Your hits gain +20% armor penetration and +18% bypass against ward shields.",
        [{"id": "eff:Parting Clear and Turbid", "on": "always",
          "do": [{"mod": {"pen": 20, "bypass": 18}}]}],
    ),
    "Sky Seam": _dao_eff(
        "khai_thien",
        "+12% armor penetration.",
        [{"id": "eff:Sky Seam", "on": "always", "do": [{"mod": {"pen": 12}}]}],
    ),
    "Cleaving Shockwave": _dao_eff(
        "khai_thien",
        "+18% crit damage.",
        [{"id": "eff:Cleaving Shockwave", "on": "always", "do": [{"mod": {"crit_mult": 18}}]}],
    ),
    "Stroke of No Return": _dao_eff(
        "khai_thien",
        "When you are evaded or blocked, gain 2 Cleave Charges and +12% accuracy for 4 s (once per 2 s).",
        [
            {"id": "eff:Stroke of No Return ev", "on": "was_evaded", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "khai_thien_charge", "add": 2}},
                    {"mod": {"acc": 12, "for": 4}}]},
            {"id": "eff:Stroke of No Return blk", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "khai_thien_charge", "add": 2}},
                    {"mod": {"acc": 12, "for": 4}}]},
        ],
        counters=[{"id": "khai_thien_charge", "cap": 5, "growing": True}],
    ),
    "Axe Eye": _dao_eff(
        "khai_thien",
        "+12% accuracy.",
        [{"id": "eff:Axe Eye", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Sure Edge": _dao_eff(
        "khai_thien",
        "+5% crit chance.",
        [{"id": "eff:Sure Edge", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Pillar Between Worlds": _dao_eff(
        "khai_thien",
        "Cannot be displaced; while holding 3 or more Cleave Charges, take 14% less damage.",
        [
            {"id": "eff:Pillar Between Worlds unmoved", "on": "always", "do": [{"mod": {"unmoved": True}}]},
            {"id": "eff:Pillar Between Worlds damp", "on": "always",
             "if": [{"read": "own.counter.khai_thien_charge", "op": ">=", "value": 3}],
             "do": [{"mod": {"dampen_taken": 14}}]},
        ],
        counters=[{"id": "khai_thien_charge", "cap": 5, "growing": True}],
    ),
    "Deep Footing": _dao_eff(
        "khai_thien",
        "+10% defense.",
        [{"id": "eff:Deep Footing", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Mountain-Splitting Drill": _world_eff(
        "khai_thien",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Primordial Aftershock": _dao_eff(
        "khai_thien",
        "Your critical hits inflict 1 Sundered stack for 4 s and trigger a shockwave micro-hit (c_trig 0.35, once per 1.5 s).",
        [{"id": "eff:Primordial Aftershock", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                 {"free_hit": {"c_trig": 0.35, "tags": ["arms"]}}]}],
    ),
    "Lingering Heft": _dao_eff(
        "khai_thien",
        "+10% crit damage.",
        [{"id": "eff:Lingering Heft", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Break New Ground": _world_eff(
        "khai_thien",
        "+10% refining success.",
        "refining",
    ),
    "Heaven-and-Earth Cleaving Axe": _dao_eff(
        "khai_thien",
        "At 5 Cleave Charges, your next hit cannot be evaded, ignores block, and is a guaranteed crit.",
        [{"id": "eff:Heaven-and-Earth Cleaving Axe", "on": "always",
          "if": [{"read": "own.counter.khai_thien_charge", "op": ">=", "value": 5}],
          "do": [{"mod": {"ignore_block": True, "sure_crit": True, "acc": 100}}]}],
        counters=[{"id": "khai_thien_charge", "cap": 5, "growing": True}],
    ),
    "One Cleave Breaks All Laws": _dao_eff(
        "khai_thien",
        "Your hits ignore block and deal +25% more damage against shielded foes.",
        [
            {"id": "eff:One Cleave Breaks All Laws blk", "on": "always",
             "do": [{"mod": {"ignore_block": True}}]},
            {"id": "eff:One Cleave Breaks All Laws shd", "on": "always",
             "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"dmg_more": 25}}]},
        ],
    ),
    "First Dawn of Chaos": _dao_eff(
        "khai_thien",
        "Start every fight with 5 Cleave Charges and gain +25% damage for the first 6 s.",
        [{"id": "eff:First Dawn of Chaos", "on": "fight_start",
          "do": [{"counter": {"id": "khai_thien_charge", "set": 5}},
                 {"mod": {"dmg_more": 25, "for": 6}}]}],
        counters=[{"id": "khai_thien_charge", "cap": 5, "growing": True}],
    ),

    # === 296. hoan_vu ===
    "All-Encompassing Sky Ward": _dao_eff(
        "hoan_vu",
        "At fight start and every 10 s, gain a 7% max-health shield for 6 s and +12% ward efficiency.",
        [
            {"id": "eff:All-Encompassing Sky Ward start", "on": "fight_start",
             "do": [{"shield": {"share": 0.07, "for": 6}}]},
            {"id": "eff:All-Encompassing Sky Ward pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"shield": {"share": 0.07, "for": 6}}]},
            {"id": "eff:All-Encompassing Sky Ward mod", "on": "always",
             "do": [{"mod": {"ward_pct": 12}}]},
        ],
    ),
    "Azure Dome": _dao_eff(
        "hoan_vu",
        "+12% ward efficiency.",
        [{"id": "eff:Azure Dome", "on": "always", "do": [{"mod": {"ward_pct": 12}}]}],
    ),
    "Hold the Vault": _dao_eff(
        "hoan_vu",
        "+12% cast ward duration.",
        [{"id": "eff:Hold the Vault", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Seamless Firmament": _dao_eff(
        "hoan_vu",
        "While shielded, take 14% less damage and reduce incoming tick damage by 20%.",
        [{"id": "eff:Seamless Firmament", "on": "always",
          "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
          "do": [{"mod": {"dampen_taken": 14, "tick_block": 20}}]}],
    ),
    "Dense Veil": _dao_eff(
        "hoan_vu",
        "+10% defense.",
        [{"id": "eff:Dense Veil", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Qi-Clad Frame": _dao_eff(
        "hoan_vu",
        "+10% body shield.",
        [{"id": "eff:Qi-Clad Frame", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Firmament Gravity": _dao_eff(
        "hoan_vu",
        "Every 4 s while shielded, inflict 1 Weighed stack and 1 Slowed Time stack on the foe for 3 s.",
        [{"id": "eff:Firmament Gravity", "on": "pulse",
          "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
          "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]}],
    ),
    "Heavy Sky": _dao_eff(
        "hoan_vu",
        "When your ward absorbs damage, inflict 1 Snared stack for 3 s (once per 2 s).",
        [{"id": "eff:Heavy Sky", "on": "ward_absorbed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]}],
    ),
    "Firm Vault": _dao_eff(
        "hoan_vu",
        "+10% all resistances.",
        [{"id": "eff:Firm Vault", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Four Poles Converge": _dao_eff(
        "hoan_vu",
        "When your ward absorbs damage, gain +3% all resistances for 5 s (stacks up to 5 times, once per 1.5 s).",
        [
            {"id": "eff:Four Poles Converge add", "on": "ward_absorbed", "limit": {"cooldown": 1.5},
             "do": [{"counter": {"id": "hoan_vu_poles", "add": 1}}]},
            {"id": "eff:Four Poles Converge mod", "on": "always",
             "scale": {"read": "own.counter.hoan_vu_poles", "per": 1, "cap": 5},
             "do": [{"mod": {"resist": 3}}]},
        ],
        counters=[{"id": "hoan_vu_poles", "cap": 5, "growing": True}],
    ),
    "Sky Heart": _dao_eff(
        "hoan_vu",
        "+10% soul resistance.",
        [{"id": "eff:Sky Heart", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Read the Firmament": _world_eff(
        "hoan_vu",
        "+10% travel speed.",
        "travel",
    ),
    "Embrace of Ten Thousand Phenomena": _dao_eff(
        "hoan_vu",
        "Every 5 s, cleanse 1 debuff and restore 2% max linh lực while shielded.",
        [{"id": "eff:Embrace of Ten Thousand Phenomena", "on": "pulse",
          "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
          "limit": {"cooldown": 5.0},
          "do": [{"cleanse": {"n": 1}},
                 {"gain_qi": {"share": 0.02}}]}],
    ),
    "Still Starfield": _dao_eff(
        "hoan_vu",
        "+10% status resistance.",
        [{"id": "eff:Still Starfield", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Quiet Firmament Cultivation": _world_eff(
        "hoan_vu",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Indestructible Firmament Dome": _dao_eff(
        "hoan_vu",
        "Your shields never decay over time and gain a minimum floor equal to 5% of your max health.",
        [{"id": "eff:Indestructible Firmament Dome", "on": "always",
          "do": [{"mod": {"shield_no_wear": True, "shield_floor": 0.05}}]}],
    ),
    "Firmament Crushing Weight": _dao_eff(
        "hoan_vu",
        "While you hold a shield, foes deal 15% less damage and suffer +15% slower art cooldowns.",
        [{"id": "eff:Firmament Crushing Weight", "on": "pulse",
          "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
          "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 3}}]}],
    ),
    "All Phenomena Return to the Vault": _dao_eff(
        "hoan_vu",
        "When your shield breaks, immediately restore 6% max health and 6% max linh lực and inflict Exposed for 3 s (once per 12 s).",
        [{"id": "eff:All Phenomena Return to the Vault", "on": "shield_broken", "limit": {"cooldown": 12.0},
          "do": [{"heal": {"share": 0.06}},
                 {"gain_qi": {"share": 0.06}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
    ),

    # === 297. tuong_niem ===
    "Memories Gather into Light": _dao_eff(
        "tuong_niem",
        "Every time you are hit or fire an art, gain 1 Memory stack (cap 12, once per 1 s); each stack grants +2.5% soul damage.",
        [
            {"id": "eff:Memories Gather into Light hit", "on": "was_hit", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "tuong_niem_mem", "add": 1}}]},
            {"id": "eff:Memories Gather into Light art", "on": "art_fired", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "tuong_niem_mem", "add": 1}}]},
            {"id": "eff:Memories Gather into Light mod", "on": "always",
             "scale": {"read": "own.counter.tuong_niem_mem", "per": 1, "cap": 12},
             "do": [{"mod": {"x_soul": 2.5}}]},
        ],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),
    "Old Trace": _dao_eff(
        "tuong_niem",
        "+10% soul damage.",
        [{"id": "eff:Old Trace", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Clear Recall": _dao_eff(
        "tuong_niem",
        "+10% thần thức.",
        [{"id": "eff:Clear Recall", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Ancestral Radiance": _dao_eff(
        "tuong_niem",
        "At 8 or more Memory stacks, your soul hits gain +20% crit damage and trigger a radiant soul echo (c_trig 0.3, once per 2 s).",
        [
            {"id": "eff:Ancestral Radiance mod", "on": "always",
             "if": [{"read": "own.counter.tuong_niem_mem", "op": ">=", "value": 8}],
             "do": [{"mod": {"crit_mult": 20}}]},
            {"id": "eff:Ancestral Radiance echo", "on": "soul_hit",
             "if": [{"read": "own.counter.tuong_niem_mem", "op": ">=", "value": 8}],
             "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.3, "dtype": "soul", "tags": ["soul"]}}]},
        ],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),
    "Old Spark": _dao_eff(
        "tuong_niem",
        "+5% crit chance.",
        [{"id": "eff:Old Spark", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Memory Gleam": _dao_eff(
        "tuong_niem",
        "+14% crit damage.",
        [{"id": "eff:Memory Gleam", "on": "always", "do": [{"mod": {"crit_mult": 14}}]}],
    ),
    "Etched in Heart and Bone": _dao_eff(
        "tuong_niem",
        "Your crits inflict 1 Slackened Soul stack for 3 s (once per 1.5 s) and restore 1.5% max linh lực.",
        [{"id": "eff:Etched in Heart and Bone", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "slackened_soul", "stacks": 1, "dur": 3}},
                 {"gain_qi": {"share": 0.015}}]}],
    ),
    "Gentle Reminder": _dao_eff(
        "tuong_niem",
        "+8% art speed.",
        [{"id": "eff:Gentle Reminder", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Read Ancient Steles": _world_eff(
        "tuong_niem",
        "+10% cơ duyên.",
        "events",
    ),
    "Unforgotten Soul Guard": _dao_eff(
        "tuong_niem",
        "Every 5 s, gain +4% soul resistance per 4 Memory stacks held and cleanse 1 debuff.",
        [
            {"id": "eff:Unforgotten Soul Guard res", "on": "always",
             "scale": {"read": "own.counter.tuong_niem_mem", "per": 4, "cap": 3},
             "do": [{"mod": {"soul_res": 4}}]},
            {"id": "eff:Unforgotten Soul Guard cln", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"n": 1}}]},
        ],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),
    "Memory-Anchored Soul": _dao_eff(
        "tuong_niem",
        "+10% soul resistance.",
        [{"id": "eff:Memory-Anchored Soul", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Pure Remembrance": _dao_eff(
        "tuong_niem",
        "+12% heart demon resistance.",
        [{"id": "eff:Pure Remembrance", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Eternal Witness": _dao_eff(
        "tuong_niem",
        "After 12 s in combat, gain +20% soul damage and +12% art speed for the rest of the fight.",
        [
            {"id": "eff:Eternal Witness tick", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "tuong_niem_vigil", "add": 1}}]},
            {"id": "eff:Eternal Witness mod", "on": "always",
             "if": [{"read": "own.counter.tuong_niem_vigil", "op": ">=", "value": 4}],
             "do": [{"mod": {"x_soul": 20, "art_speed": 12}}]},
        ],
        counters=[{"id": "tuong_niem_vigil", "cap": 4, "growing": True}],
    ),
    "Keep the Memory": _dao_eff(
        "tuong_niem",
        "+8% thần thức.",
        [{"id": "eff:Keep the Memory", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Honor the Forebears": _world_eff(
        "tuong_niem",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Radiant Return of the Forebears": _dao_eff(
        "tuong_niem",
        "At 12 Memory stacks, consume all stacks on your next art to unleash a massive soul echo (c_trig 0.85) that ignores 30% soul resistance.",
        [{"id": "eff:Radiant Return of the Forebears", "on": "art_fired",
          "if": [{"read": "own.counter.tuong_niem_mem", "op": ">=", "value": 12}],
          "do": [{"counter": {"id": "tuong_niem_mem", "set": 0}},
                 {"free_hit": {"c_trig": 0.85, "dtype": "soul", "tags": ["soul"]}},
                 {"mod": {"pen": 30, "for": 1}}]}],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),
    "Undying Memory Radiance": _dao_eff(
        "tuong_niem",
        "Each Memory stack also grants +1.5% crit chance and +2% crit damage.",
        [{"id": "eff:Undying Memory Radiance", "on": "always",
          "scale": {"read": "own.counter.tuong_niem_mem", "per": 1, "cap": 12},
          "do": [{"mod": {"crit": 1.5, "crit_mult": 2}}]}],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),
    "Soul That Cannot Fade": _dao_eff(
        "tuong_niem",
        "Once per fight, refuse defeat, heal 20% max health, and gain 12 Memory stacks immediately.",
        [{"id": "eff:Soul That Cannot Fade", "on": "down", "limit": {"uses": 1},
          "do": [{"refuse_down": True},
                 {"heal": {"share": 0.20}},
                 {"counter": {"id": "tuong_niem_mem", "set": 12}}]}],
        counters=[{"id": "tuong_niem_mem", "cap": 12, "growing": True}],
    ),

    # === 298. thien_chuc ===
    "Weaving the Celestial Loom": _dao_eff(
        "thien_chuc",
        "Each art fired grants 1 Loom Thread stack (cap 8); each stack grants +3% art speed and +3% damage.",
        [
            {"id": "eff:Weaving the Celestial Loom add", "on": "art_fired", "limit": {"cooldown": 0.5},
             "do": [{"counter": {"id": "thien_chuc_thread", "add": 1}}]},
            {"id": "eff:Weaving the Celestial Loom mod", "on": "always",
             "scale": {"read": "own.counter.thien_chuc_thread", "per": 1, "cap": 8},
             "do": [{"mod": {"art_speed": 3, "dmg_more": 3}}]},
        ],
        counters=[{"id": "thien_chuc_thread", "cap": 8, "growing": True}],
    ),
    "Throw the Shuttle": _dao_eff(
        "thien_chuc",
        "+8% art speed.",
        [{"id": "eff:Throw the Shuttle", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Thread the Array": _world_eff(
        "thien_chuc",
        "+10% formation power.",
        "formation_craft",
    ),
    "Talisman and Array Entwined": _dao_eff(
        "thien_chuc",
        "Every 3rd art fired triggers a woven talisman bolt (c_trig 0.4) and reduces the next art's cost by 20%.",
        [
            {"id": "eff:Talisman and Array Entwined cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thien_chuc_art3", "add": 1}}]},
            {"id": "eff:Talisman and Array Entwined fire", "on": "art_fired",
             "if": [{"read": "own.counter.thien_chuc_art3", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "thien_chuc_art3", "set": 0}},
                    {"free_hit": {"c_trig": 0.4, "tags": ["talisman"]}},
                    {"mod": {"next_art_cost": -20}}]},
        ],
        counters=[{"id": "thien_chuc_art3", "cap": 3}],
    ),
    "Steady Ink": _world_eff(
        "thien_chuc",
        "+10% talisman power.",
        "talisman_craft",
    ),
    "Conserve Talisman Ink": _world_eff(
        "thien_chuc",
        "+12% talisman ink.",
        "talisman_craft",
    ),
    "Reeling the Thread": _dao_eff(
        "thien_chuc",
        "When you fire an art at 4 or more Loom Thread stacks, restore 3% max linh lực (once per 2.5 s).",
        [{"id": "eff:Reeling the Thread", "on": "art_fired",
          "if": [{"read": "own.counter.thien_chuc_thread", "op": ">=", "value": 4}],
          "limit": {"cooldown": 2.5},
          "do": [{"gain_qi": {"share": 0.03}}]}],
        counters=[{"id": "thien_chuc_thread", "cap": 8, "growing": True}],
    ),
    "Reduced Cost": _dao_eff(
        "thien_chuc",
        "+10% art cost reduction.",
        [{"id": "eff:Reduced Cost", "on": "always", "do": [{"mod": {"cost_red": 0.10}}]}],
    ),
    "Light Array Upkeep": _world_eff(
        "thien_chuc",
        "+12% formation upkeep reduction.",
        "formation_upkeep",
    ),
    "Seamless Celestial Robe": _dao_eff(
        "thien_chuc",
        "Every 2nd art fired grants a 4% max-health shield for 4 s and 1 Wood buff stack.",
        [
            {"id": "eff:Seamless Celestial Robe cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thien_chuc_art2", "add": 1}}]},
            {"id": "eff:Seamless Celestial Robe proc", "on": "art_fired",
             "if": [{"read": "own.counter.thien_chuc_art2", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "thien_chuc_art2", "set": 0}},
                    {"shield": {"share": 0.04, "for": 4}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]},
        ],
        counters=[{"id": "thien_chuc_art2", "cap": 2}],
    ),
    "Spirit Silk": _dao_eff(
        "thien_chuc",
        "+10% ward efficiency.",
        [{"id": "eff:Spirit Silk", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Skilled Talisman Craft": _world_eff(
        "thien_chuc",
        "+10% talisman success.",
        "talisman_craft",
    ),
    "Tightening Sky Net": _dao_eff(
        "thien_chuc",
        "Your arts inflict 1 Snared stack for 3 s (once per 1.5 s); foes with 4 or more Snared stacks take +12% damage.",
        [
            {"id": "eff:Tightening Sky Net app", "on": "art_fired", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Tightening Sky Net dmg", "on": "always",
             "if": [{"read": "foe.status.snared", "op": ">=", "value": 4}],
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
    ),
    "Hold the Line": _world_eff(
        "thien_chuc",
        "+10% talisman keep chance.",
        "talisman_craft",
    ),
    "Weave in Stillness": _world_eff(
        "thien_chuc",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Nine-Heaven Celestial Loom": _dao_eff(
        "thien_chuc",
        "Loom Thread cap increases to 12; at 12 stacks, every art fired also triggers a free woven hit (c_trig 0.45, once per 1.5 s).",
        [{"id": "eff:Nine-Heaven Celestial Loom", "on": "art_fired",
          "if": [{"read": "own.counter.thien_chuc_thread", "op": ">=", "value": 8}],
          "limit": {"cooldown": 1.5},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["talisman"]}}]}],
        counters=[{"id": "thien_chuc_thread", "cap": 12, "growing": True}],
    ),
    "Ten Thousand Talismans in One Array": _dao_eff(
        "thien_chuc",
        "Talismans fire 30% faster and cost 25% less linh lực.",
        [{"id": "eff:Ten Thousand Talismans in One Array", "on": "always",
          "do": [{"mod": {"talisman_fast": 30, "cost_red": 0.25}}]}],
    ),
    "Heaven-and-Earth Snaring Web": _dao_eff(
        "thien_chuc",
        "At 8 or more Loom Thread stacks, your arts cannot be evaded and strip 1 enemy buff stack on hit (once per 2 s).",
        [
            {"id": "eff:Heaven-and-Earth Snaring Web acc", "on": "always",
             "if": [{"read": "own.counter.thien_chuc_thread", "op": ">=", "value": 8}],
             "do": [{"mod": {"acc": 100}}]},
            {"id": "eff:Heaven-and-Earth Snaring Web strip", "on": "art_fired",
             "if": [{"read": "own.counter.thien_chuc_thread", "op": ">=", "value": 8}],
             "limit": {"cooldown": 2.0},
             "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}}]},
        ],
        counters=[{"id": "thien_chuc_thread", "cap": 8, "growing": True}],
    ),

    # === 299. bat_dinh ===
    "Dice of Impermanence": _dao_eff(
        "bat_dinh",
        "Every 3 s, cycle your Uncertainty phase (cap 3): gain +8% evade and +10% basic speed, shifting rhythm each pulse.",
        [
            {"id": "eff:Dice of Impermanence tick", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "bat_dinh_phase", "add": 1}}]},
            {"id": "eff:Dice of Impermanence wrap", "on": "pulse",
             "if": [{"read": "own.counter.bat_dinh_phase", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "bat_dinh_phase", "set": 1}}]},
            {"id": "eff:Dice of Impermanence mod", "on": "always",
             "if": [{"read": "own.counter.bat_dinh_phase", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 8, "basic_speed": 10}}]},
        ],
        counters=[{"id": "bat_dinh_phase", "cap": 4}],
    ),
    "Erratic Slip": _dao_eff(
        "bat_dinh",
        "+6% evade.",
        [{"id": "eff:Erratic Slip", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Shift Cadence": _dao_eff(
        "bat_dinh",
        "+8% basic speed.",
        [{"id": "eff:Shift Cadence", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Uncertain Flash": _dao_eff(
        "bat_dinh",
        "Your hits have a 25% chance to deal +30% crit damage and grant +6% crit chance for 3 s (once per 1.5 s).",
        [{"id": "eff:Uncertain Flash", "on": "hit_landed", "chance": 0.25, "limit": {"cooldown": 1.5},
          "do": [{"mod": {"crit_mult": 30, "crit": 6, "for": 3}}]}],
    ),
    "Odd Angle": _dao_eff(
        "bat_dinh",
        "+6% crit chance.",
        [{"id": "eff:Odd Angle", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Sudden Bite": _dao_eff(
        "bat_dinh",
        "+15% crit damage.",
        [{"id": "eff:Sudden Bite", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Derail the Orbit": _dao_eff(
        "bat_dinh",
        "When you evade or crit, inflict Off Guard on the foe for 1 s and Blinded for 2 s (once per 2 s).",
        [
            {"id": "eff:Derail the Orbit ev", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 1}},
                    {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Derail the Orbit cr", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 1}},
                    {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}}]},
        ],
    ),
    "Blur the Eye": _dao_eff(
        "bat_dinh",
        "Your hits inflict 1 Fogged stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Blur the Eye", "on": "hit_landed", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]}],
    ),
    "Catch the Slip": _dao_eff(
        "bat_dinh",
        "+10% accuracy.",
        [{"id": "eff:Catch the Slip", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Turning Wind": _dao_eff(
        "bat_dinh",
        "When you evade an attack, gain +12% art speed and +12% basic speed for 3 s (once per 2 s).",
        [{"id": "eff:Turning Wind", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"art_speed": 12, "basic_speed": 12, "for": 3}}]}],
    ),
    "Unexpected Boon": _world_eff(
        "bat_dinh",
        "+12% cơ duyên.",
        "events",
    ),
    "Vanish in a Blink": _dao_eff(
        "bat_dinh",
        "+12% escape.",
        [{"id": "eff:Vanish in a Blink", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Formless Shifting": _dao_eff(
        "bat_dinh",
        "Every 4th hit or art grants 1 Wind buff stack and a 25% chance to trigger a free flicker hit (c_trig 0.35, once per 1.5 s).",
        [
            {"id": "eff:Formless Shifting cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "bat_dinh_cnt4", "add": 1}}]},
            {"id": "eff:Formless Shifting proc", "on": "hit_landed",
             "if": [{"read": "own.counter.bat_dinh_cnt4", "op": ">=", "value": 4}],
             "limit": {"cooldown": 1.5},
             "do": [{"counter": {"id": "bat_dinh_cnt4", "set": 0}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]},
            {"id": "eff:Formless Shifting free", "on": "hit_landed", "chance": 0.25, "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c_trig": 0.35, "tags": ["arms"]}}]},
        ],
        counters=[{"id": "bat_dinh_cnt4", "cap": 4}],
    ),
    "Unfixed Tempo": _dao_eff(
        "bat_dinh",
        "+8% art speed.",
        [{"id": "eff:Unfixed Tempo", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Glimpse in Flux": _world_eff(
        "bat_dinh",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Ten-Thousand-Shift Body": _dao_eff(
        "bat_dinh",
        "Your evade rolls are checked twice and every evade restores 2% max linh lực (once per 1.5 s).",
        [{"id": "eff:Ten-Thousand-Shift Body", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Uncertain God-Strike": _dao_eff(
        "bat_dinh",
        "Your crits have a 35% chance to trigger an extra flash hit (c_trig 0.45, once per 1 s) and inflict Off Guard.",
        [{"id": "eff:Uncertain God-Strike", "on": "crit", "chance": 0.35, "limit": {"cooldown": 1.0},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["arms"]}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 1}}]}],
    ),
    "Shatter Rigid Law": _dao_eff(
        "bat_dinh",
        "Hits against Off Guard or Blinded foes ignore block and deal +25% damage.",
        [{"id": "eff:Shatter Rigid Law", "on": "always",
          "if": [{"read": "foe.status.blinded", "op": ">=", "value": 1}],
          "do": [{"mod": {"ignore_block": True, "dmg_more": 25}}]}],
    ),

    # === 300. nhat_khi ===
    "One Breath Returns to Origin": _dao_eff(
        "nhat_khi",
        "Every 4 s, restore 3% max linh lực and gain +10% art speed for 3 s while above 50% linh lực.",
        [
            {"id": "eff:One Breath Returns to Origin qi", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"gain_qi": {"share": 0.03}}]},
            {"id": "eff:One Breath Returns to Origin spd", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"art_speed": 10}}]},
        ],
    ),
    "Full Qi Sea": _dao_eff(
        "nhat_khi",
        "+12% max linh lực.",
        [{"id": "eff:Full Qi Sea", "on": "always", "do": [{"mod": {"L1": 12}}]}],
    ),
    "Swift Breath": _dao_eff(
        "nhat_khi",
        "+12% linh lực regeneration.",
        [{"id": "eff:Swift Breath", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "One Breath Splits into Three Echoes": _dao_eff(
        "nhat_khi",
        "Every 3rd art fired unleashes 3 cascading micro-echoes (c_trig 0.22 each, once per 2 s).",
        [
            {"id": "eff:One Breath Splits into Three Echoes cnt", "on": "art_fired",
             "do": [{"counter": {"id": "nhat_khi_art3", "add": 1}}]},
            {"id": "eff:One Breath Splits into Three Echoes fire", "on": "art_fired",
             "if": [{"read": "own.counter.nhat_khi_art3", "op": ">=", "value": 3}],
             "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "nhat_khi_art3", "set": 0}},
                    {"free_hit": {"c_trig": 0.22, "dtype": "soul", "tags": ["soul"]}},
                    {"free_hit": {"c_trig": 0.22, "dtype": "soul", "tags": ["soul"]}},
                    {"free_hit": {"c_trig": 0.22, "dtype": "soul", "tags": ["soul"]}}]},
        ],
        counters=[{"id": "nhat_khi_art3", "cap": 3}],
    ),
    "Breath Echo": _dao_eff(
        "nhat_khi",
        "+10% soul damage.",
        [{"id": "eff:Breath Echo", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "One-Qi Cadence": _dao_eff(
        "nhat_khi",
        "+8% basic speed.",
        [{"id": "eff:One-Qi Cadence", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Primordial Qi Decoy": _dao_eff(
        "nhat_khi",
        "At fight start and every 12 s, summon 1 qi decoy that absorbs a hit; when a decoy is struck, restore 2.5% max linh lực.",
        [
            {"id": "eff:Primordial Qi Decoy start", "on": "fight_start",
             "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:Primordial Qi Decoy pulse", "on": "pulse", "limit": {"cooldown": 12.0},
             "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:Primordial Qi Decoy struck", "on": "decoy_struck",
             "do": [{"gain_qi": {"share": 0.025}}]},
        ],
    ),
    "Faint Silhouette": _dao_eff(
        "nhat_khi",
        "+6% evade.",
        [{"id": "eff:Faint Silhouette", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Broad Spirit": _dao_eff(
        "nhat_khi",
        "+10% thần thức.",
        [{"id": "eff:Broad Spirit", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Three-Breath Circulation": _dao_eff(
        "nhat_khi",
        "Whenever your decoy is struck or you crit, gain +12% art speed for 3 s (once per 2 s).",
        [
            {"id": "eff:Three-Breath Circulation dec", "on": "decoy_struck", "limit": {"cooldown": 2.0},
             "do": [{"mod": {"art_speed": 12, "for": 3}}]},
            {"id": "eff:Three-Breath Circulation cr", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"mod": {"art_speed": 12, "for": 3}}]},
        ],
    ),
    "Measured Primordial Breath": _dao_eff(
        "nhat_khi",
        "+8% art speed.",
        [{"id": "eff:Measured Primordial Breath", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Quiet Breath Practice": _world_eff(
        "nhat_khi",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "All Echoes Return to One": _dao_eff(
        "nhat_khi",
        "Every 6 hits landed, unleash a convergent soul pulse (c_trig 0.4) and gain 1 Wind buff stack.",
        [
            {"id": "eff:All Echoes Return to One cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "nhat_khi_hit6", "add": 1}}]},
            {"id": "eff:All Echoes Return to One proc", "on": "hit_landed",
             "if": [{"read": "own.counter.nhat_khi_hit6", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "nhat_khi_hit6", "set": 0}},
                    {"free_hit": {"c_trig": 0.4, "dtype": "soul", "tags": ["soul"]}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]},
        ],
        counters=[{"id": "nhat_khi_hit6", "cap": 6}],
    ),
    "Keen Breath": _dao_eff(
        "nhat_khi",
        "+5% crit chance.",
        [{"id": "eff:Keen Breath", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Spirit-Beast Breath": _world_eff(
        "nhat_khi",
        "+10% taming chance.",
        "spirit_beast",
    ),
    "True Art of the Triple Breath": _dao_eff(
        "nhat_khi",
        "Your free micro-echoes gain +35% damage and every crit also fires 1 soul micro-echo (c_trig 0.25, once per 1.2 s).",
        [{"id": "eff:True Art of the Triple Breath", "on": "crit", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c_trig": 0.25, "dtype": "soul", "tags": ["soul"]}}]}],
    ),
    "Threefold Undying Phantoms": _dao_eff(
        "nhat_khi",
        "Qi Decoy triggers every 8 s instead of 12 s and each decoy struck deals 25% return soul damage.",
        [
            {"id": "eff:Threefold Undying Phantoms dec", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:Threefold Undying Phantoms ret", "on": "decoy_struck",
             "do": [{"return_damage": {"share": 0.25}}]},
        ],
    ),
    "Primordial One-Breath Sea": _dao_eff(
        "nhat_khi",
        "While above 60% linh lực, your arts deal +22% more damage and cost 15% less linh lực.",
        [{"id": "eff:Primordial One-Breath Sea", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}],
          "do": [{"mod": {"dmg_more": 22, "cost_red": 0.15}}]}],
    ),

    # === 301. van_co ===
    "Evergreen Vitality": _dao_eff(
        "van_co",
        "Every 4 s, heal 2.5% max health and gain 1 Age stack (cap 8); each stack grants +4% health regeneration.",
        [
            {"id": "eff:Evergreen Vitality tick", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"heal": {"share": 0.025}},
                    {"counter": {"id": "van_co_age", "add": 1}}]},
            {"id": "eff:Evergreen Vitality mod", "on": "always",
             "scale": {"read": "own.counter.van_co_age", "per": 1, "cap": 8},
             "do": [{"mod": {"hregen_inc": 4}}]},
        ],
        counters=[{"id": "van_co_age", "cap": 8, "growing": True}],
    ),
    "Fresh Sprout": _dao_eff(
        "van_co",
        "+12% health regeneration.",
        [{"id": "eff:Fresh Sprout", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Deep Trunk": _dao_eff(
        "van_co",
        "+10% max health.",
        [{"id": "eff:Deep Trunk", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Ever-Ancient Renewal": _dao_eff(
        "van_co",
        "Whenever you are healed, gain a 2.5% max-health shield for 4 s (once per 3 s).",
        [{"id": "eff:Ever-Ancient Renewal", "on": "heal_restored", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share": 0.025, "for": 4}}]}],
    ),
    "Mend Meridian": _dao_eff(
        "van_co",
        "+10% healing.",
        [{"id": "eff:Mend Meridian", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Ageless Vitality Draw": _dao_eff(
        "van_co",
        "+10% healing taken.",
        [{"id": "eff:Ageless Vitality Draw", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Incorruptible Across Ages": _dao_eff(
        "van_co",
        "Every 6 s, cleanse 1 debuff and reduce incoming tick damage by 20%.",
        [
            {"id": "eff:Incorruptible Across Ages cln", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"n": 1}}]},
            {"id": "eff:Incorruptible Across Ages mod", "on": "always",
             "do": [{"mod": {"tick_block": 20}}]},
        ],
    ),
    "Enduring Lifespan": _world_eff(
        "van_co",
        "+12% lifespan.",
        "lifespan",
    ),
    "Resist Decay": _dao_eff(
        "van_co",
        "+10% status resistance.",
        [{"id": "eff:Resist Decay", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Rings of Endurance": _dao_eff(
        "van_co",
        "Each Age stack also grants +2% all resistances and +2% damage dampening.",
        [{"id": "eff:Rings of Endurance", "on": "always",
          "scale": {"read": "own.counter.van_co_age", "per": 1, "cap": 8},
          "do": [{"mod": {"resist": 2, "dampen_taken": 2}}]}],
        counters=[{"id": "van_co_age", "cap": 8, "growing": True}],
    ),
    "Ancient Bark": _dao_eff(
        "van_co",
        "+10% defense.",
        [{"id": "eff:Ancient Bark", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Weather the Storm": _dao_eff(
        "van_co",
        "+10% all resistances.",
        [{"id": "eff:Weather the Storm", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Ancient Bough Reblooms": _dao_eff(
        "van_co",
        "When you drop below 40% health, heal 12% max health and gain 2 Wood buff stacks (once per 16 s).",
        [{"id": "eff:Ancient Bough Reblooms", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.40}],
          "limit": {"cooldown": 16.0},
          "do": [{"heal": {"share": 0.12}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 2}}]}],
    ),
    "Tend the Grove": _world_eff(
        "van_co",
        "+12% herb growth.",
        "herb_field",
    ),
    "Longevity Cultivation": _world_eff(
        "van_co",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Immortal Evergreen Body": _dao_eff(
        "van_co",
        "Once per fight, refuse defeat, heal 28% max health, and gain 8 Age stacks immediately.",
        [{"id": "eff:Immortal Evergreen Body", "on": "down", "limit": {"uses": 1},
          "do": [{"refuse_down": True},
                 {"heal": {"share": 0.28}},
                 {"counter": {"id": "van_co_age", "set": 8}}]}],
        counters=[{"id": "van_co_age", "cap": 8, "growing": True}],
    ),
    "Boundless Ocean of Vitality": _dao_eff(
        "van_co",
        "Excess healing over max health converts into a shield (up to 15% max health) and grants +15% healing.",
        [
            {"id": "eff:Boundless Ocean of Vitality ovf", "on": "heal_overflow",
             "do": [{"shield": {"share": 0.04, "for": 5}}]},
            {"id": "eff:Boundless Ocean of Vitality mod", "on": "always",
             "do": [{"mod": {"healing": 15}}]},
        ],
    ),
    "Thousand-Year Growth Rings": _dao_eff(
        "van_co",
        "Age stack cap increases to 14; at 10 or more stacks, you are immune to Withering and Stagnation.",
        [{"id": "eff:Thousand-Year Growth Rings", "on": "always",
          "if": [{"read": "own.counter.van_co_age", "op": ">=", "value": 10}],
          "do": [{"mod": {"status_immune": True}}]}],
        counters=[{"id": "van_co_age", "cap": 14, "growing": True}],
    ),

    # === 302. thai_nhat ===
    "All Paths Return to the One": _dao_eff(
        "thai_nhat",
        "Every 3 s, gain 1 Harmony stack (cap 6); each stack grants +2.5% attack, +2.5% defense, and +2% all resistances.",
        [
            {"id": "eff:All Paths Return to the One tick", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "thai_nhat_harmony", "add": 1}}]},
            {"id": "eff:All Paths Return to the One mod", "on": "always",
             "scale": {"read": "own.counter.thai_nhat_harmony", "per": 1, "cap": 6},
             "do": [{"mod": {"L3": 2.5, "L4": 2.5, "resist": 2}}]},
        ],
        counters=[{"id": "thai_nhat_harmony", "cap": 6, "growing": True}],
    ),
    "Centered Heart": _dao_eff(
        "thai_nhat",
        "+8% attack and +8% defense.",
        [{"id": "eff:Centered Heart", "on": "always", "do": [{"mod": {"L3": 8, "L4": 8}}]}],
    ),
    "Whole Dao Heart": _world_eff(
        "thai_nhat",
        "+10 dao tâm.",
        "dao_sheet",
    ),
    "Five Phases Salute the Origin": _dao_eff(
        "thai_nhat",
        "When you fire an art, gain 1 Fire or Water buff stack (alternating via pulse, once per 3 s) and restore 2% max linh lực.",
        [{"id": "eff:Five Phases Salute the Origin", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}},
                 {"gain_qi": {"share": 0.02}}]}],
    ),
    "Balanced Qi Sea": _dao_eff(
        "thai_nhat",
        "+10% max linh lực.",
        [{"id": "eff:Balanced Qi Sea", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Even Five Phases": _dao_eff(
        "thai_nhat",
        "+8% all resistances.",
        [{"id": "eff:Even Five Phases", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "All Laws Harmonized": _dao_eff(
        "thai_nhat",
        "At 4 or more Harmony stacks, your hits and arts gain +12% armor penetration and +10% art speed.",
        [{"id": "eff:All Laws Harmonized", "on": "always",
          "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 4}],
          "do": [{"mod": {"pen": 12, "art_speed": 10}}]}],
        counters=[{"id": "thai_nhat_harmony", "cap": 6, "growing": True}],
    ),
    "Clear Channels": _dao_eff(
        "thai_nhat",
        "+8% art speed.",
        [{"id": "eff:Clear Channels", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Primal-One Gaze": _dao_eff(
        "thai_nhat",
        "+5% crit chance.",
        [{"id": "eff:Primal-One Gaze", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Supreme One True Guard": _dao_eff(
        "thai_nhat",
        "Every 6 s, gain a 4% max-health shield for 4 s and cleanse 1 debuff if you hold 3 or more Harmony stacks.",
        [{"id": "eff:Supreme One True Guard", "on": "pulse",
          "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 3}],
          "limit": {"cooldown": 6.0},
          "do": [{"shield": {"share": 0.04, "for": 4}},
                 {"cleanse": {"n": 1}}]}],
        counters=[{"id": "thai_nhat_harmony", "cap": 6, "growing": True}],
    ),
    "Round Ward": _dao_eff(
        "thai_nhat",
        "+10% ward efficiency.",
        [{"id": "eff:Round Ward", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Unmoved Center": _dao_eff(
        "thai_nhat",
        "+8% defense.",
        [{"id": "eff:Unmoved Center", "on": "always", "do": [{"mod": {"L4": 8}}]}],
    ),
    "Great Dao Returns to Simplicity": _dao_eff(
        "thai_nhat",
        "Start every fight with 3 Harmony stacks; at 6 stacks, deal +15% more damage and heal 1.5% max health every 4 s.",
        [
            {"id": "eff:Great Dao Returns to Simplicity start", "on": "fight_start",
             "do": [{"counter": {"id": "thai_nhat_harmony", "set": 3}}]},
            {"id": "eff:Great Dao Returns to Simplicity dmg", "on": "always",
             "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 6}],
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Great Dao Returns to Simplicity heal", "on": "pulse",
             "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 6}],
             "limit": {"cooldown": 4.0},
             "do": [{"heal": {"share": 0.015}}]},
        ],
        counters=[{"id": "thai_nhat_harmony", "cap": 6, "growing": True}],
    ),
    "Pure Simplicity": _dao_eff(
        "thai_nhat",
        "+10% attack.",
        [{"id": "eff:Pure Simplicity", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Quiet Supreme Insight": _world_eff(
        "thai_nhat",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Supreme One Complete Synthesis": _dao_eff(
        "thai_nhat",
        "Harmony stack cap increases to 10; at 10 stacks, gain +15% crit chance, +15% ward efficiency, and +15% soul resistance.",
        [{"id": "eff:Supreme One Complete Synthesis", "on": "always",
          "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 10}],
          "do": [{"mod": {"crit": 15, "ward_pct": 15, "soul_res": 15}}]}],
        counters=[{"id": "thai_nhat_harmony", "cap": 10, "growing": True}],
    ),
    "One Principle Pierces Ten Thousand Laws": _dao_eff(
        "thai_nhat",
        "Every 4th hit or art triggers a balanced Dao pulse (c_trig 0.4, once per 1.5 s) that ignores 25% of foe resistances.",
        [
            {"id": "eff:One Principle Pierces Ten Thousand Laws cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "thai_nhat_hit4", "add": 1}}]},
            {"id": "eff:One Principle Pierces Ten Thousand Laws fire", "on": "hit_landed",
             "if": [{"read": "own.counter.thai_nhat_hit4", "op": ">=", "value": 4}],
             "limit": {"cooldown": 1.5},
             "do": [{"counter": {"id": "thai_nhat_hit4", "set": 0}},
                    {"free_hit": {"c_trig": 0.4, "tags": ["dao"]}},
                    {"mod": {"pen": 25, "for": 1}}]},
        ],
        counters=[{"id": "thai_nhat_hit4", "cap": 4}],
    ),
    "Unobstructed Supreme One": _dao_eff(
        "thai_nhat",
        "At 6 or more Harmony stacks, you are immune to Sealed Meridian and Silence and gain +10% damage dampening.",
        [{"id": "eff:Unobstructed Supreme One", "on": "always",
          "if": [{"read": "own.counter.thai_nhat_harmony", "op": ">=", "value": 6}],
          "do": [{"mod": {"status_immune": True, "dampen_taken": 10}}]}],
        counters=[{"id": "thai_nhat_harmony", "cap": 6, "growing": True}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "khai_thien": {
        "name": "Khai Thiên Đạo",
        "title": "Nhất Phủ Khai Hồng Mông",
        "gloss": "Đạo của Khai Thiên",
        "summary": "Tích tụ thế chém nặng nề qua từng nhịp để tung nhát bổ khai thiên bỏ qua đỡ gạt và né tránh.",
    },
    "hoan_vu": {
        "name": "Hoàn Vũ Đạo",
        "title": "Thương Khung Bất Lậu",
        "gloss": "Đạo của Hoàn Vũ",
        "summary": "Vòm trời bao la kết hợp nhiều tầng hộ tráo bền bỉ với sức nặng áp chế dần dần lên kẻ địch.",
    },
    "tuong_niem": {
        "name": "Tưởng Niệm Đạo",
        "title": "Cố Nhân Dư Ý",
        "gloss": "Đạo của Tưởng Niệm",
        "summary": "Hồi ức ngân vang chuyển hóa từng đòn đã chịu và chiêu đã tung thành ánh sáng thần hồn rực rỡ cuối trận.",
    },
    "thien_chuc": {
        "name": "Thiên Chức Đạo",
        "title": "Kinh Vĩ Chức Thiên",
        "gloss": "Đạo của Thiên Chức",
        "summary": "Dệt liền mạch sợi trận pháp và phù chú, mỗi lần thi triển lại siết chặt khung cửi và tăng uy lực.",
    },
    "bat_dinh": {
        "name": "Bất Định Đạo",
        "title": "Vô Thường Biến Ảo",
        "gloss": "Đạo của Bất Định",
        "summary": "Nhịp biến ảo vô thường xoay chuyển bạo kích, né tránh và tốc độ khiến kẻ địch cứng nhắc mất thăng bằng.",
    },
    "nhat_khi": {
        "name": "Nhất Khí Đạo",
        "title": "Nhất Khí Hóa Tam Thanh",
        "gloss": "Đạo của Nhất Khí",
        "summary": "Tách một luồng nguyên khí thuần nhất thành ba dư ảnh liên hoàn và phân thân hộ chủ.",
    },
    "van_co": {
        "name": "Vạn Cổ Đạo",
        "title": "Trường Thanh Bất Lão",
        "gloss": "Đạo của Vạn Cổ",
        "summary": "Sinh khí trường thanh vượt qua mọi hao mòn, hồi phục bền bỉ và nhân dần sức bền theo thời gian giao đấu.",
    },
    "thai_nhat": {
        "name": "Thái Nhất Đạo",
        "title": "Thái Nhất Hợp Đạo",
        "gloss": "Đạo của Thái Nhất",
        "summary": "Đại đạo dung hợp toàn diện, thưởng cho sự tu tập cân bằng giữa công, thủ, hộ tráo và dưỡng khí.",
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
    # khai_thien
    "World-Cleaving Windup": {"name": "Tích Thế Khai Thiên", "summary": "Mỗi 2 giây nhận 1 tầng Tích Thế (tối đa 5); đủ 5 tầng sẽ tiêu hao để đòn kế gây thêm 40% sát thương và bỏ qua đỡ gạt."},
    "Heavy Edge": {"name": "Trọng Nhẫn", "summary": "Tăng 12% công kích."},
    "Break the Haze": {"name": "Phá Chướng", "summary": "Tăng 10% xuyên thủng."},
    "Parting Clear and Turbid": {"name": "Phá Thanh Trọc", "summary": "Đòn đánh tăng 20% xuyên giáp và bỏ qua thêm 18% hộ thuẫn."},
    "Sky Seam": {"name": "Khe Nứt Trời", "summary": "Tăng 12% xuyên giáp."},
    "Cleaving Shockwave": {"name": "Chém Dư Chấn", "summary": "Tăng 18% sát thương bạo kích."},
    "Stroke of No Return": {"name": "Nhất Kích Bất Hồi", "summary": "Khi bị né tránh hoặc đỡ gạt, nhận 2 tầng Tích Thế và tăng 12% độ chính xác trong 4 giây (tối đa mỗi 2 giây)."},
    "Axe Eye": {"name": "Mắt Phủ", "summary": "Tăng 12% độ chính xác."},
    "Sure Edge": {"name": "Chém Chắc", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Pillar Between Worlds": {"name": "Đỉnh Thiên Lập Địa", "summary": "Không thể bị đẩy lùi; khi có từ 3 tầng Tích Thế trở lên, giảm 14% sát thương nhận vào."},
    "Deep Footing": {"name": "Thế Đứng Sâu", "summary": "Tăng 10% phòng ngự."},
    "Mountain-Splitting Drill": {"name": "Luyện Thân Khai Sơn", "summary": "Tăng 4% tốc độ tu luyện."},
    "Primordial Aftershock": {"name": "Hồng Mông Dư Chấn", "summary": "Bạo kích gây 1 tầng Phá Giáp trong 4 giây và kích hoạt một đòn chấn kình phụ (tối đa mỗi 1,5 giây)."},
    "Lingering Heft": {"name": "Dư Kình", "summary": "Tăng 10% sát thương bạo kích."},
    "Break New Ground": {"name": "Khai Hoang", "summary": "Tăng 10% tỷ lệ thành công luyện khí."},
    "Heaven-and-Earth Cleaving Axe": {"name": "Khai Thiên Tịch Địa Phủ", "summary": "Khi đủ 5 tầng Tích Thế, đòn đánh kế tiếp không thể bị né tránh, bỏ qua đỡ gạt và chắc chắn bạo kích."},
    "One Cleave Breaks All Laws": {"name": "Vạn Pháp Giai Phá Nhất Trảm", "summary": "Đòn đánh bỏ qua đỡ gạt và gây thêm 25% sát thương lên mục tiêu đang có hộ thuẫn."},
    "First Dawn of Chaos": {"name": "Hồng Mông Sơ Phán", "summary": "Khởi đầu trận với 5 tầng Tích Thế và tăng 25% sát thương trong 6 giây đầu."},

    # hoan_vu
    "All-Encompassing Sky Ward": {"name": "Hoàn Vũ Thiên Tráo", "summary": "Đầu trận và mỗi 10 giây, nhận hộ thuẫn bằng 7% sinh lực tối đa trong 6 giây và tăng 12% hiệu quả hộ tráo."},
    "Azure Dome": {"name": "Vòm Xanh", "summary": "Tăng 12% hiệu quả hộ tráo."},
    "Hold the Vault": {"name": "Giữ Khung", "summary": "Tăng 12% thời gian duy trì hộ tráo thi triển."},
    "Seamless Firmament": {"name": "Thương Khung Bất Lậu", "summary": "Khi đang có hộ thuẫn, giảm 14% sát thương nhận vào và chặn 20% sát thương theo nhịp."},
    "Dense Veil": {"name": "Bức Màn Dày", "summary": "Tăng 10% phòng ngự."},
    "Qi-Clad Frame": {"name": "Thân Bọc Khí", "summary": "Tăng 10% hộ thể."},
    "Firmament Gravity": {"name": "Hoàn Vũ Trọng Áp", "summary": "Mỗi 4 giây khi đang có hộ thuẫn, gây 1 tầng Trọng Áp và 1 tầng Trì Hoãn Thời Gian lên địch trong 3 giây."},
    "Heavy Sky": {"name": "Đè Thế", "summary": "Khi hộ tráo hấp thụ sát thương, gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 2 giây)."},
    "Firm Vault": {"name": "Khung Cứng", "summary": "Tăng 10% mọi kháng tính."},
    "Four Poles Converge": {"name": "Tứ Cực Quy Nhất", "summary": "Khi hộ tráo hấp thụ sát thương, tăng 3% mọi kháng tính (tối đa 5 tầng, mỗi 1,5 giây)."},
    "Sky Heart": {"name": "Tâm Bầu Trời", "summary": "Tăng 10% kháng thần hồn."},
    "Read the Firmament": {"name": "Quan Thiên Tượng", "summary": "Tăng 10% tốc độ di chuyển."},
    "Embrace of Ten Thousand Phenomena": {"name": "Bao La Vạn Tượng", "summary": "Mỗi 5 giây khi có hộ thuẫn, thanh tẩy 1 trạng thái bất lợi và hồi 2% linh lực tối đa."},
    "Still Starfield": {"name": "Tinh Không Tĩnh", "summary": "Tăng 10% kháng trạng thái."},
    "Quiet Firmament Cultivation": {"name": "Dưỡng Khí Tịch Mịch", "summary": "Tăng 4% tốc độ tu luyện."},
    "Indestructible Firmament Dome": {"name": "Hoàn Vũ Bất Diệt Khung", "summary": "Hộ thuẫn không tự suy giảm theo thời gian và giữ mức sàn tối thiểu 5% sinh lực tối đa."},
    "Firmament Crushing Weight": {"name": "Thiên Khung Áp Đỉnh", "summary": "Khi đang có hộ thuẫn, định kỳ gây Trọng Áp làm chậm tốc độ thi triển của địch."},
    "All Phenomena Return to the Vault": {"name": "Vạn Tượng Quy Hoàn Vũ", "summary": "Khi hộ thuẫn vỡ, hồi ngay 6% sinh lực và 6% linh lực tối đa, đồng thời gây Sơ Hở trong 3 giây (tối đa mỗi 12 giây)."},

    # tuong_niem
    "Memories Gather into Light": {"name": "Tích Niệm Thành Quang", "summary": "Mỗi khi chịu đòn hoặc thi triển pháp quyết, nhận 1 tầng Ký Ức (tối đa 12); mỗi tầng tăng 2,5% sát thương thần hồn."},
    "Old Trace": {"name": "Dấu Xưa", "summary": "Tăng 10% sát thương thần hồn."},
    "Clear Recall": {"name": "Nhớ Rõ", "summary": "Tăng 10% thần thức."},
    "Ancestral Radiance": {"name": "Tiên Hiền Giáng Ảnh", "summary": "Khi có từ 8 tầng Ký Ức trở lên, đòn thần hồn tăng 20% sát thương bạo kích và phóng thêm dư ảnh thần hồn (tối đa mỗi 2 giây)."},
    "Old Spark": {"name": "Tia Sáng Cũ", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Memory Gleam": {"name": "Ánh Ký Ức", "summary": "Tăng 14% sát thương bạo kích."},
    "Etched in Heart and Bone": {"name": "Khắc Cốt Minh Tâm", "summary": "Bạo kích gây 1 tầng Hồn Tán trong 3 giây và hồi 1,5% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Gentle Reminder": {"name": "Nhắc Nhớ", "summary": "Tăng 8% tốc độ thi triển."},
    "Read Ancient Steles": {"name": "Đọc Bia Cổ", "summary": "Tăng 10% cơ duyên."},
    "Unforgotten Soul Guard": {"name": "Thủ Hồn Bất Vong", "summary": "Mỗi 4 tầng Ký Ức tăng 4% kháng thần hồn; mỗi 5 giây thanh tẩy 1 trạng thái bất lợi."},
    "Memory-Anchored Soul": {"name": "Hồn Định", "summary": "Tăng 10% kháng thần hồn."},
    "Pure Remembrance": {"name": "Thanh Niệm", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Eternal Witness": {"name": "Vạn Cổ Minh Chứng", "summary": "Sau 12 giây giao đấu, tăng 20% sát thương thần hồn và 12% tốc độ thi triển đến hết trận."},
    "Keep the Memory": {"name": "Lưu Niệm", "summary": "Tăng 8% thần thức."},
    "Honor the Forebears": {"name": "Tưởng Niệm Tiên Sư", "summary": "Tăng 4% tốc độ tu luyện."},
    "Radiant Return of the Forebears": {"name": "Cố Nhân Hiện Ảnh", "summary": "Khi đạt 12 tầng Ký Ức, pháp quyết kế tiếp tiêu hao toàn bộ tầng để phóng dư ảnh thần hồn cực mạnh bỏ qua 30% kháng thần hồn."},
    "Undying Memory Radiance": {"name": "Bất Diệt Niệm Quang", "summary": "Mỗi tầng Ký Ức tăng thêm 1,5% tỷ lệ bạo kích và 2% sát thương bạo kích."},
    "Soul That Cannot Fade": {"name": "Tâm Hồn Bất Vong", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 20% sinh lực tối đa và nhận ngay 12 tầng Ký Ức."},

    # thien_chuc
    "Weaving the Celestial Loom": {"name": "Thiên Cơ Dệt Lưới", "summary": "Mỗi pháp quyết thi triển ban cho 1 tầng Chỉ Dệt (tối đa 8); mỗi tầng tăng 3% tốc độ thi triển và 3% sát thương."},
    "Throw the Shuttle": {"name": "Đưa Thoi", "summary": "Tăng 8% tốc độ thi triển."},
    "Thread the Array": {"name": "Nối Chỉ Trận", "summary": "Tăng 10% uy lực trận pháp."},
    "Talisman and Array Entwined": {"name": "Phù Trận Tương Sinh", "summary": "Mỗi pháp quyết thứ 3 phóng ra một tia phù văn phụ và giảm 20% tiêu hao của pháp quyết kế tiếp."},
    "Steady Ink": {"name": "Mực Bền", "summary": "Tăng 10% uy lực phù chú."},
    "Conserve Talisman Ink": {"name": "Tiết Kiệm Phù Mặc", "summary": "Tiết kiệm 12% linh mực chế phù."},
    "Reeling the Thread": {"name": "Thu Tơ Hồi Khí", "summary": "Khi thi triển pháp quyết lúc có từ 4 tầng Chỉ Dệt trở lên, hồi 3% linh lực tối đa (tối đa mỗi 2,5 giây)."},
    "Reduced Cost": {"name": "Giảm Hao Tổn", "summary": "Giảm 10% tiêu hao linh lực pháp quyết."},
    "Light Array Upkeep": {"name": "Vận Trận Nhẹ", "summary": "Giảm 12% hao tổn duy trì trận pháp."},
    "Seamless Celestial Robe": {"name": "Thiên Y Vô Phùng", "summary": "Mỗi pháp quyết thứ 2 ban cho hộ thuẫn bằng 4% sinh lực tối đa trong 4 giây và 1 tầng Mộc."},
    "Spirit Silk": {"name": "Lụa Linh", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Skilled Talisman Craft": {"name": "Khéo Tay Dệt Phù", "summary": "Tăng 10% tỷ lệ thành công vẽ phù."},
    "Tightening Sky Net": {"name": "Thiên La Khít Khao", "summary": "Pháp quyết gây 1 tầng Trói Chân trong 3 giây; mục tiêu có từ 4 tầng Trói Chân trở lên chịu thêm 12% sát thương."},
    "Hold the Line": {"name": "Giữ Chỉ", "summary": "Tăng 10% tỷ lệ giữ lại phù chú."},
    "Weave in Stillness": {"name": "Dệt Đạo Trong Tĩnh", "summary": "Tăng 4% tốc độ tu luyện."},
    "Nine-Heaven Celestial Loom": {"name": "Cửu Thiên Thần Chức", "summary": "Giới hạn Chỉ Dệt tăng lên 12; khi đủ tầng, mỗi pháp quyết phóng thêm một tia phù văn phụ (tối đa mỗi 1,5 giây)."},
    "Ten Thousand Talismans in One Array": {"name": "Vạn Phù Quy Nhất Trận", "summary": "Phù chú thi triển nhanh hơn 30% và giảm 25% tiêu hao linh lực."},
    "Heaven-and-Earth Snaring Web": {"name": "Thiên La Địa Võng", "summary": "Khi có từ 8 tầng Chỉ Dệt trở lên, pháp quyết không thể bị né tránh và tước 1 tầng tăng cường của địch (tối đa mỗi 2 giây)."},

    # bat_dinh
    "Dice of Impermanence": {"name": "Xúc Xắc Vô Thường", "summary": "Mỗi 3 giây luân chuyển nhịp Bất Định, tăng 8% né tránh và 10% tốc độ đánh thường."},
    "Erratic Slip": {"name": "Chuyển Thân", "summary": "Tăng 6% né tránh."},
    "Shift Cadence": {"name": "Đổi Nhịp", "summary": "Tăng 8% tốc độ đánh thường."},
    "Uncertain Flash": {"name": "Bất Định Bạo Phát", "summary": "Đòn đánh có 25% xác suất tăng 30% sát thương bạo kích và 6% tỷ lệ bạo kích trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Odd Angle": {"name": "Mũi Lạ", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Sudden Bite": {"name": "Sắc Bất Ngờ", "summary": "Tăng 15% sát thương bạo kích."},
    "Derail the Orbit": {"name": "Làm Lệch Quỹ Đạo", "summary": "Khi né tránh hoặc bạo kích, gây trạng thái Lộ Sơ Hở trong 1 giây và Mù Lòa trong 2 giây lên địch (tối đa mỗi 2 giây)."},
    "Blur the Eye": {"name": "Nhiễu Tầm Nhìn", "summary": "Đòn đánh gây 1 tầng Mờ Mịt trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Catch the Slip": {"name": "Bắt Sơ Hở", "summary": "Tăng 10% độ chính xác."},
    "Turning Wind": {"name": "Gió Đổi Chiều", "summary": "Khi né tránh thành công, tăng 12% tốc độ thi triển và 12% tốc độ đánh thường trong 3 giây (tối đa mỗi 2 giây)."},
    "Unexpected Boon": {"name": "Duyên Bất Ngờ", "summary": "Tăng 12% cơ duyên."},
    "Vanish in a Blink": {"name": "Thoát Trong Chớp Mắt", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Formless Shifting": {"name": "Vô Tướng Biến Ảo", "summary": "Mỗi đòn trúng thứ 4 ban cho 1 tầng Phong và có 25% xác suất tung thêm một đòn phụ (tối đa mỗi 1,5 giây)."},
    "Unfixed Tempo": {"name": "Nhịp Lạ", "summary": "Tăng 8% tốc độ thi triển."},
    "Glimpse in Flux": {"name": "Ngộ Đạo Trong Biến Động", "summary": "Tăng 4% tốc độ tu luyện."},
    "Ten-Thousand-Shift Body": {"name": "Vạn Biến Vô Định Thân", "summary": "Mỗi lần né tránh thành công hồi phục 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Uncertain God-Strike": {"name": "Bất Định Thần Kích", "summary": "Bạo kích có 35% xác suất tung thêm một đòn chớp phụ và gây Lộ Sơ Hở (tối đa mỗi 1 giây)."},
    "Shatter Rigid Law": {"name": "Phá Quy Tắc Vô Thường", "summary": "Đánh mục tiêu đang bị Mù Lòa bỏ qua đỡ gạt và gây thêm 25% sát thương."},

    # nhat_khi
    "One Breath Returns to Origin": {"name": "Nhất Khí Quy Nguyên", "summary": "Mỗi 4 giây hồi 3% linh lực tối đa; khi linh lực trên 50%, tăng 10% tốc độ thi triển."},
    "Full Qi Sea": {"name": "Đầy Khí Hải", "summary": "Tăng 12% linh lực tối đa."},
    "Swift Breath": {"name": "Tức Khí Nhanh", "summary": "Tăng 12% hồi phục linh lực."},
    "One Breath Splits into Three Echoes": {"name": "Nhất Khí Hóa Tam Ảnh", "summary": "Mỗi pháp quyết thứ 3 tung ra 3 dư ảnh thần hồn liên hoàn (tối đa mỗi 2 giây)."},
    "Breath Echo": {"name": "Dư Âm Khí", "summary": "Tăng 10% sát thương thần hồn."},
    "One-Qi Cadence": {"name": "Nhịp Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Primordial Qi Decoy": {"name": "Khí Ảnh Thế Thân", "summary": "Đầu trận và mỗi 12 giây tạo 1 phân thân khí đỡ đòn; khi phân thân chịu đòn, hồi 2,5% linh lực tối đa."},
    "Faint Silhouette": {"name": "Bóng Mờ", "summary": "Tăng 6% né tránh."},
    "Broad Spirit": {"name": "Ý Thức Rộng", "summary": "Tăng 10% thần thức."},
    "Three-Breath Circulation": {"name": "Tam Khí Tuần Hoàn", "summary": "Khi phân thân chịu đòn hoặc khi bạo kích, tăng 12% tốc độ thi triển trong 3 giây (tối đa mỗi 2 giây)."},
    "Measured Primordial Breath": {"name": "Thở Đều", "summary": "Tăng 8% tốc độ thi triển."},
    "Quiet Breath Practice": {"name": "Tập Khí Tĩnh", "summary": "Tăng 4% tốc độ tu luyện."},
    "All Echoes Return to One": {"name": "Vạn Ảnh Quy Nhất Khí", "summary": "Mỗi 6 đòn trúng tung ra một xung thần hồn hội tụ và nhận 1 tầng Phong."},
    "Keen Breath": {"name": "Mũi Khí Bén", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Spirit-Beast Breath": {"name": "Dẫn Khí Tuần Thú", "summary": "Tăng 10% tỷ lệ thu phục linh thú."},
    "True Art of the Triple Breath": {"name": "Nhất Khí Tam Thanh Chân Quyết", "summary": "Mỗi đòn bạo kích tung thêm 1 dư ảnh thần hồn phụ (tối đa mỗi 1,2 giây)."},
    "Threefold Undying Phantoms": {"name": "Tam Thân Bất Diệt Ảnh", "summary": "Tạo phân thân khí mỗi 8 giây và mỗi khi phân thân chịu đòn sẽ phản lại 25% sát thương."},
    "Primordial One-Breath Sea": {"name": "Hỗn Nguyên Nhất Khí Hải", "summary": "Khi linh lực trên 60%, pháp quyết gây thêm 22% sát thương và giảm 15% tiêu hao linh lực."},

    # van_co
    "Evergreen Vitality": {"name": "Vạn Cổ Trường Thanh", "summary": "Mỗi 4 giây hồi 2,5% sinh lực tối đa và nhận 1 tầng Niên Tuế (tối đa 8); mỗi tầng tăng 4% hồi phục sinh lực."},
    "Fresh Sprout": {"name": "Mầm Xanh", "summary": "Tăng 12% hồi phục sinh lực."},
    "Deep Trunk": {"name": "Gốc Vững", "summary": "Tăng 10% sinh lực tối đa."},
    "Ever-Ancient Renewal": {"name": "Sinh Sinh Bất Tức", "summary": "Mỗi khi được hồi phục sinh lực, nhận hộ thuẫn bằng 2,5% sinh lực tối đa trong 4 giây (tối đa mỗi 3 giây)."},
    "Mend Meridian": {"name": "Dưỡng Mạch", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Ageless Vitality Draw": {"name": "Hấp Thu Sinh Khí", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Incorruptible Across Ages": {"name": "Vạn Cổ Bất Hủ", "summary": "Mỗi 6 giây thanh tẩy 1 trạng thái bất lợi và giảm 20% sát thương theo nhịp nhận vào."},
    "Enduring Lifespan": {"name": "Thọ Khí Trường Tồn", "summary": "Tăng 12% thọ nguyên."},
    "Resist Decay": {"name": "Kháng Suy Tàn", "summary": "Tăng 10% kháng trạng thái."},
    "Rings of Endurance": {"name": "Niên Luân Bất Động", "summary": "Mỗi tầng Niên Tuế tăng thêm 2% mọi kháng tính và giảm 2% sát thương nhận vào."},
    "Ancient Bark": {"name": "Vỏ Cổ Thụ", "summary": "Tăng 10% phòng ngự."},
    "Weather the Storm": {"name": "Kháng Bão Tố", "summary": "Tăng 10% mọi kháng tính."},
    "Ancient Bough Reblooms": {"name": "Khô Mộc Phùng Xuân", "summary": "Khi sinh lực xuống dưới 40%, hồi 12% sinh lực tối đa và nhận 2 tầng Mộc (tối đa mỗi 16 giây)."},
    "Tend the Grove": {"name": "Chăm Vườn Cổ", "summary": "Tăng 12% tốc độ sinh trưởng linh thảo."},
    "Longevity Cultivation": {"name": "Dưỡng Thọ Tu Hành", "summary": "Tăng 4% tốc độ tu luyện."},
    "Immortal Evergreen Body": {"name": "Vạn Cổ Bất Tử Thân", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 28% sinh lực tối đa và nhận ngay 8 tầng Niên Tuế."},
    "Boundless Ocean of Vitality": {"name": "Sinh Mệnh Hải Vô Tận", "summary": "Lượng hồi phục vượt quá sinh lực tối đa chuyển hóa thành hộ thuẫn và tăng 15% hiệu quả hồi phục."},
    "Thousand-Year Growth Rings": {"name": "Thiên Niên Niên Luân", "summary": "Giới hạn Niên Tuế tăng lên 14; khi có từ 10 tầng trở lên, miễn nhiễm với các trạng thái bất lợi mới."},

    # thai_nhat
    "All Paths Return to the One": {"name": "Thái Nhất Quy Tông", "summary": "Mỗi 3 giây nhận 1 tầng Hòa Hợp (tối đa 6); mỗi tầng tăng 2,5% công kích, 2,5% phòng ngự và 2% mọi kháng tính."},
    "Centered Heart": {"name": "Tâm Chính", "summary": "Tăng 8% công kích và 8% phòng ngự."},
    "Whole Dao Heart": {"name": "Đạo Tâm Tròn Đầy", "summary": "Tăng 10 điểm đạo tâm."},
    "Five Phases Salute the Origin": {"name": "Ngũ Khí Triều Nguyên", "summary": "Khi thi triển pháp quyết, nhận 1 tầng Thủy và hồi 2% linh lực tối đa (tối đa mỗi 3 giây)."},
    "Balanced Qi Sea": {"name": "Khí Hải Hài Hòa", "summary": "Tăng 10% linh lực tối đa."},
    "Even Five Phases": {"name": "Ngũ Hành Đều Đặn", "summary": "Tăng 8% mọi kháng tính."},
    "All Laws Harmonized": {"name": "Vạn Pháp Thông Dung", "summary": "Khi có từ 4 tầng Hòa Hợp trở lên, tăng 12% xuyên giáp và 10% tốc độ thi triển."},
    "Clear Channels": {"name": "Mạch Thông", "summary": "Tăng 8% tốc độ thi triển."},
    "Primal-One Gaze": {"name": "Ánh Nhìn Sáng", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Supreme One True Guard": {"name": "Thái Nhất Hộ Chân", "summary": "Mỗi 6 giây khi có từ 3 tầng Hòa Hợp trở lên, nhận hộ thuẫn 4% sinh lực tối đa và thanh tẩy 1 trạng thái bất lợi."},
    "Round Ward": {"name": "Hộ Tráo Tròn", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Unmoved Center": {"name": "Tâm Không Động", "summary": "Tăng 8% phòng ngự."},
    "Great Dao Returns to Simplicity": {"name": "Đại Đạo Quy Giản", "summary": "Khởi đầu trận với 3 tầng Hòa Hợp; khi đủ 6 tầng, gây thêm 15% sát thương và hồi 1,5% sinh lực tối đa mỗi 4 giây."},
    "Pure Simplicity": {"name": "Chí Giản", "summary": "Tăng 10% công kích."},
    "Quiet Supreme Insight": {"name": "Tĩnh Ngộ Thái Nhất", "summary": "Tăng 4% tốc độ tu luyện."},
    "Supreme One Complete Synthesis": {"name": "Thái Nhất Hỗn Thành", "summary": "Giới hạn Hòa Hợp tăng lên 10; khi đủ 10 tầng, tăng 15% tỷ lệ bạo kích, 15% hiệu quả hộ tráo và 15% kháng thần hồn."},
    "One Principle Pierces Ten Thousand Laws": {"name": "Nhất Lý Thông Vạn Pháp", "summary": "Mỗi đòn trúng thứ 4 kích hoạt một xung Đạo phụ bỏ qua 25% kháng tính địch (tối đa mỗi 1,5 giây)."},
    "Unobstructed Supreme One": {"name": "Thái Nhất Vô Ngại", "summary": "Khi có từ 6 tầng Hòa Hợp trở lên, miễn nhiễm trạng thái bất lợi và giảm 10% sát thương nhận vào."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
