#!/usr/bin/env python3
"""Wave 15b modular Dao Way definitions (4 Companion + 4 Arts Daos, Docs 231-238).

Ways:
  231. giao_long — Giao Đạo (Way of the Flood Dragon) [companion]
  232. linh_vuu  — Linh Viên Đạo (Way of the Cloud Ape) [companion]
  233. kim_o     — Kim Ô Đạo (Way of the Three-Legged Crow) [companion]
  234. ngoc_tho  — Ngọc Thố Đạo (Way of the Moon Hare) [companion]
  235. van_chu   — Văn Đạo (Way of Living Literature) [arts]
  236. lu_ban    — Cơ Quan Đạo (Way of Celestial Clockwork) [arts]
  237. phung_hoa — Pháo Hỏa Đạo (Way of Starfire Pyrotechnics) [arts]
  238. duong_cam — Cổ Sắt Đạo (Way of the Twenty-Five-String Se) [arts]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave15b import SILHOUETTES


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
    # 231. Giao Đạo — Way of the Flood Dragon (companion)
    # ------------------------------------------------------------------
    {
        "id": "giao_long",
        "name": "Giao Đạo",
        "title": "Thủy Giao Nghịch Lân",
        "gloss": "Way of the Flood Dragon",
        "summary": "Water-scaled companion coils that surge in ferocity and drowned pressure as health drops.",
        "category": "companion",
        "accent": "#2E86DE",
        "req": {},
        "silhouette": "sil_giao_long",
        "road_name": "Giao Long Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Ngộ Giao (First Glimpse of the Flood Dragon)",
        "theme_stats": [
            "companion_power_pct", "companion_speed_pct", "companion_health_pct", "element_affinity_pct",
            "khi_huyet_pct", "attack_pct", "resist_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "thuy_lan", "name": "Thủy Lân", "gloss": "Flood Scales",
                "small_name": "Lân Khí", "small": [("companion_health_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Thủy Giáp (River Scale)", [("companion_health_pct", [], 2.5)]),
                    ("Hàn Lân (Deep-Current Hide)", [("resist_pct", [], 2.5)]),
                    ("Giao Bì (Dragon-Hide)", [("companion_health_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Lân Hộ Thân (Abyssal Scale Surge)", "Abyssal Scale Surge", "major",
                             "While below 60% health, gain +22% companion power and +15% all resistances."),
                "minors": [
                    eff("Giáp Sông Sâu (River Hide)", "River Hide", "minor", "+10% companion health."),
                    eff("Vảy Lạnh (Deep-Current Shell)", "Deep-Current Shell", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "long_cuon", "name": "Long Cuộn", "gloss": "Coiling Surge",
                "small_name": "Cuộn Khí", "small": [("companion_power_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Triều Cuộn (Tidal Coil)", [("companion_power_pct", [], 2.5)]),
                    ("Ngầm Kích (Undertow Strike)", [("companion_speed_pct", [], 2.5)]),
                    ("Giao Vĩ (Dragon Tail)", [("companion_power_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Giao Long Triều Cuộn (Tidal Coil)", "Tidal Coil", "major",
                             "Every 3rd hit you land applies 1 Drowned stack for 4 s (once per 1.5 s) and grants +10% companion speed for 4 s."),
                "minors": [
                    eff("Nanh Ngầm (Undertow Fang)", "Undertow Fang", "minor", "+10% companion power."),
                    eff("Rình Đáy Sông (Riverbed Stalk)", "Riverbed Stalk", "minor", "+8% companion speed."),
                ],
            },
            {
                "id": "nghich_lan", "name": "Nghịch Lân", "gloss": "Reverse Scale",
                "small_name": "Nghịch Khí", "small": [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Nộ Huyết (Boiling Blood)", [("attack_pct", [], 2.5)]),
                    ("Huyết Mạch (Dragon Vein)", [("khi_huyet_pct", [], 2.5)]),
                    ("Cuồng Giao (Raging Flood)", [("companion_power_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Nghịch Lân Bạo Nộ (Wrath of the Reverse Scale)", "Wrath of the Reverse Scale", "major",
                             "When you take a hit while below 50% health, gain +18% damage and +18% companion power for 5 s (once per 4 s)."),
                "minors": [
                    eff("Huyết Kích (Bloodied Surge)", "Bloodied Surge", "minor", "+12% damage while below 50% health."),
                    eff("Mạch Nóng (Scalding Vein)", "Scalding Vein", "minor", "+10% attack."),
                ],
            },
            {
                "id": "ho_trieu", "name": "Hô Triều", "gloss": "Tide-Calling",
                "small_name": "Triều Khí", "small": [("element_affinity_pct", [], 1.5), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Thủy Nguyên (Water Source)", [("element_affinity_pct", [], 2.5)]),
                    ("Trùng Triều (Layered Tide)", [("stack_effect_pct", [], 2.5)]),
                    ("Bão Vũ (Monsoon Gust)", [("element_affinity_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Hô Triều Phá Đê (Floodgate Roar)", "Floodgate Roar", "major",
                             "When you fire an art, apply 1 Water debuff stack to the foe and gain 1 Water buff stack (once per 2.5 s)."),
                "minors": [
                    eff("Vảy Đẫm Nước (Drenched Scales)", "Drenched Scales", "minor", "+12% stack effect."),
                    eff("Hơi Mưa Bão (Monsoon Breath)", "Monsoon Breath", "minor", "+10% element affinity."),
                ],
            },
            {
                "id": "hoa_giao", "name": "Hóa Giao", "gloss": "Dragon Ascension",
                "small_name": "Hóa Khí", "small": [("companion_power_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Long Uy (Dragon Authority)", [("companion_power_pct", [], 2.5)]),
                    ("Hồng Thủy (Deluge Heart)", [("khi_huyet_pct", [], 2.0), ("resist_pct", [], 1.0)]),
                    ("Giao Đàm (Abyssal Pool)", [("companion_health_pct", [], 1.5), ("stack_effect_pct", [], 1.5)]),
                ],
                "major": eff("Hà Bá Giao Minh (River Sovereign's Pact)", "River Sovereign's Pact", "major",
                             "At fight start, gain a 12% max health shield and +15% companion power for 8 s."),
                "minors": [
                    eff("Linh Thú Giao Cảm (Beast Kinship)", "Beast Kinship", "minor", "+15% taming chance for spirit beasts."),
                    eff("Bão Tâm (Storm-Swollen Heart)", "Storm-Swollen Heart", "minor", "+8% max health."),
                ],
            },
        ],
        "capstones": [
            cap("long_cuon", "Giao Long Phá Đê (Flood Dragon Breaks the Dam)", "Flood Dragon Breaks the Dam", "keystone",
                "While below 45% health, gain +40% companion power and +25% companion speed.",
                "Healing received is reduced by 20%."),
            cap("nghich_lan", "Xích Huyết Nghịch Lân (Crimson Reverse Scale)", "Crimson Reverse Scale", "keystone",
                "Whenever you are wounded, loose a free counter hit (c_trig 0.55, once per 1.2 s) and apply 1 Drowned stack.",
                "All resistances are reduced by 12%."),
            cap("hoa_giao", "Cổ Hà Hóa Long (Ancestral River Transformation)", "Ancestral River Transformation", "keystone",
                "Each Water buff stack grants +6% companion power (up to 6 stacks); your attacks gain +15% resistance penetration.",
                "Escape chance is reduced by 25%."),
        ],
    },

    # 232. Linh Viên Đạo — Way of the Cloud Ape (companion)
    {
        "id": "linh_vuu",
        "name": "Linh Viên Đạo",
        "title": "Vân Viên Tiếp Kích",
        "gloss": "Way of the Cloud Ape",
        "summary": "Agile cloud-ape companion echoing basic strikes with heavy, stone-splitting follow-ups.",
        "category": "companion",
        "accent": "#A3CB38",
        "req": {},
        "silhouette": "sil_linh_vuu",
        "road_name": "Viên Hầu Lộ",
        "road_spec": [("companion_speed_pct", [], 2.0)],
        "start_name": "Ngộ Viên (First Glimpse of the Cloud Ape)",
        "theme_stats": [
            "companion_power_pct", "companion_speed_pct", "basic_speed_pct", "evade_pct",
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "taming_chance",
        ],
        "facets": [
            {
                "id": "van_duoc", "name": "Vân Dược", "gloss": "Cloud Leap",
                "small_name": "Dược Khí", "small": [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Đạp Vân (Step on Clouds)", [("evade_pct", [], 2.5)]),
                    ("Phi Chi (Branch Vault)", [("companion_speed_pct", [], 2.5)]),
                    ("Khinh Viên (Light Ape)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vân Chi Phi Dược (Mist-Branch Vault)", "Mist-Branch Vault", "major",
                             "When you evade an attack, your companion gains +25% speed for 4 s and you gain +10% crit chance for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Đuôi Linh Hoạt (Agile Tail)", "Agile Tail", "minor", "+6% evade."),
                    eff("Bước Cành Gió (Wind-Bough Pace)", "Wind-Bough Pace", "minor", "+10% companion speed."),
                ],
            },
            {
                "id": "tiep_chinh", "name": "Tiếp Chính", "gloss": "Echoing Strike",
                "small_name": "Tiếp Khí", "small": [("basic_speed_pct", [], 1.5), ("companion_power_pct", [], 1.5)],
                "notables": [
                    ("Liên Quyền (Linked Blows)", [("basic_speed_pct", [], 2.5)]),
                    ("Ảnh Hầu (Shadow Ape)", [("companion_power_pct", [], 2.5)]),
                    ("Song Ứng (Twin Response)", [("basic_speed_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vân Viên Hồi Âm (Cloud-Ape Echo)", "Cloud-Ape Echo", "major",
                             "Every 3 hits you land trigger a heavy companion follow-up strike (c_trig 0.50, once per 1.5 s)."),
                "minors": [
                    eff("Trảo Nhanh (Quick Paw)", "Quick Paw", "minor", "+8% basic speed."),
                    eff("Song Ảnh Kích (Twin Shadow Blow)", "Twin Shadow Blow", "minor", "+10% companion power."),
                ],
            },
            {
                "id": "toai_thach", "name": "Toái Thạch", "gloss": "Crushing Palm",
                "small_name": "Toái Khí", "small": [("crit_damage_pct", [], 2.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Phá Nham (Split Rock)", [("crit_damage_pct", [], 3.0)]),
                    ("Thiết Tí (Iron Arm)", [("attack_pct", [], 2.5)]),
                    ("Trọng Chưởng (Heavy Palm)", [("companion_power_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Toái Thạch Linh Quyền (Stone-Splitting Fist)", "Stone-Splitting Fist", "major",
                             "Your critical hits apply 1 Sundered stack for 4 s (once per 1.5 s) and grant +15% companion power for 4 s."),
                "minors": [
                    eff("Khớp Sắt (Iron Knuckle)", "Iron Knuckle", "minor", "+15% crit damage."),
                    eff("Tay Đá Hoa (Granite Grip)", "Granite Grip", "minor", "+10% attack."),
                ],
            },
            {
                "id": "khieu_linh", "name": "Khiếu Linh", "gloss": "Mountain Howl",
                "small_name": "Khiếu Khí", "small": [("crit_chance_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Sơn Khiếu (Peak Cry)", [("crit_chance_pct", [], 2.0)]),
                    ("Linh Cảm (Sharp Sense)", [("companion_power_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Cao Sơn (Highland Stride)", [("companion_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Đỉnh Vân Trường Khiếu (Apex Canopy Cry)", "Apex Canopy Cry", "major",
                             "At fight start and every 6 pulses, gain +12% basic speed and +12% companion power for 4 s."),
                "minors": [
                    eff("Bản Năng Sắc (Sharp Instinct)", "Sharp Instinct", "minor", "+6% crit chance."),
                    eff("Duyên Sơn Viên (Highland Bond)", "Highland Bond", "minor", "+15% taming chance for spirit beasts."),
                ],
            },
            {
                "id": "bat_ky", "name": "Bất Kỳ", "gloss": "Unpredictable Feint",
                "small_name": "Kỳ Khí", "small": [("evade_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Ảo Bộ (Feint Step)", [("evade_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Lách Khe (Slip the Guard)", [("attack_pct", [], 2.0), ("basic_speed_pct", [], 1.0)]),
                    ("Viên Hý (Playful Leap)", [("companion_speed_pct", [], 2.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff("Hý Vân Nhử Địch (Playful Feint)", "Playful Feint", "major",
                             "When your hit is evaded or blocked, gain +15% accuracy and +12% companion speed for 4 s."),
                "minors": [
                    eff("Lông Mượt Né Đòn (Slippery Fur)", "Slippery Fur", "minor", "+8% evade."),
                    eff("Giáng Đòn Nặng (Heavy Landing)", "Heavy Landing", "minor", "+10% pierce."),
                ],
            },
        ],
        "capstones": [
            cap("tiep_chinh", "Thiên Phong Hồi Chưởng (Thousand-Peak Echoing Palm)", "Thousand-Peak Echoing Palm", "keystone",
                "Every 2nd hit you land triggers a crushing follow-up (c_trig 0.65, once per 1.0 s) and deals +15% damage.",
                "Art speed is reduced by 15%."),
            cap("toai_thach", "Toái Nhai Tiếp Kích (Shattered Crag Follow-Up)", "Shattered Crag Follow-Up", "keystone",
                "+30% companion power and +30% crit damage; your critical hits apply 1 Pressed stack (once per 2 s).",
                "Defense is reduced by 15%."),
            cap("van_duoc", "Cửu Vân Linh Viên (Nine-Cloud Spirit Ape)", "Nine-Cloud Spirit Ape", "keystone",
                "+18% evade and +20% companion speed; evading an attack restores 2% max health (once per 1.5 s).",
                "Max health is reduced by 12%."),
        ],
    },

    # 233. Kim Ô Đạo — Way of the Three-Legged Crow (companion, requires hoa: 30)
    {
        "id": "kim_o",
        "name": "Kim Ô Đạo",
        "title": "Tam Túc Nhật Luân",
        "gloss": "Way of the Three-Legged Crow",
        "summary": "Solar companion scorching enemies with stacked fire while melting away dark and cold ailments.",
        "category": "companion",
        "accent": "#FF9F1A",
        "req": {"elements": {"hoa": 30}},
        "silhouette": "sil_kim_o",
        "road_name": "Kim Ô Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Ngộ Kim Ô (First Glimpse of the Three-Legged Crow)",
        "theme_stats": [
            "companion_power_pct", "companion_speed_pct", "element_affinity_pct", "attack_pct",
            "status_resist_pct", "resist_pen_pct", "crit_chance_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "duong_quang", "name": "Dương Quang", "gloss": "Solar Radiance",
                "small_name": "Dương Khí", "small": [("companion_power_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Nhật Huy (Sunbeam)", [("companion_power_pct", [], 2.5)]),
                    ("Hỏa Duyên (Solar Affinity)", [("element_affinity_pct", [], 2.5)]),
                    ("Kim Vũ (Golden Plume)", [("companion_power_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tam Túc Nhật Quang (Three-Legged Sunbeam)", "Three-Legged Sunbeam", "major",
                             "Every 3 hits you land apply 1 Fire debuff stack to the foe and grant 1 Fire buff stack to yourself (once per 1.5 s)."),
                "minors": [
                    eff("Lông Mặt Trời (Solar Plume)", "Solar Plume", "minor", "+12% companion power."),
                    eff("Vũ Hỏa (Ember Feather)", "Ember Feather", "minor", "+10% element affinity."),
                ],
            },
            {
                "id": "tieu_am", "name": "Tiêu Âm", "gloss": "Melting Dark & Cold",
                "small_name": "Tiêu Khí", "small": [("status_resist_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Chính Ngọ (Noon Sun)", [("status_resist_pct", [], 2.5)]),
                    ("Tan Băng (Thaw Frost)", [("status_resist_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                    ("Quang Minh (Clear Dawn)", [("element_affinity_pct", [], 1.5), ("crit_chance_pct", [], 1.0)]),
                ],
                "major": eff("Ngọ Nhật Dung Âm (Noon-Sun Melt)", "Noon-Sun Melt", "major",
                             "Every 4 pulses, cleanse 1 debuff from yourself and gain +10% status resistance for 4 s."),
                "minors": [
                    eff("Tia Tan Băng (Thawing Ray)", "Thawing Ray", "minor", "+12% status resistance."),
                    eff("Hộ Tráo Bình Minh (Dawn Ward)", "Dawn Ward", "minor", "+10% all resistances."),
                ],
            },
            {
                "id": "liet_hoa", "name": "Liệt Hỏa", "gloss": "Scorching Blaze",
                "small_name": "Liệt Khí", "small": [("resist_pen_pct", [], 1.5), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Xuyên Kháng (Pierce Ward)", [("resist_pen_pct", [], 2.5)]),
                    ("Cháy Sâu (Deep Scorch)", [("stack_effect_pct", [], 2.5)]),
                    ("Dương Viêm (Solar Flame)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Kim Ô Phần Thiên (Golden Crow Scorch)", "Golden Crow Scorch", "major",
                             "Your attacks gain +15% resistance penetration and deal +15% more damage against foes bearing Fire debuffs."),
                "minors": [
                    eff("Cánh Lò Lửa (Furnace Wing)", "Furnace Wing", "minor", "+12% stack effect."),
                    eff("Mũi Nắng Chói (Sun-Flare Tip)", "Sun-Flare Tip", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "tam_tuc", "name": "Tam Túc", "gloss": "Three-Legged Stride",
                "small_name": "Túc Khí", "small": [("companion_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Nhật Tốc (Solar Pace)", [("companion_speed_pct", [], 2.5)]),
                    ("Kim Trảo (Golden Talon)", [("crit_chance_pct", [], 2.0)]),
                    ("Phi Luân (Wheeling Flight)", [("companion_speed_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                ],
                "major": eff("Tam Dương Luân Chuyển (Tri-Solar Orbit)", "Tri-Solar Orbit", "major",
                             "When you land a critical strike, your companion gains +22% speed and +15% power for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nhật Quán (Swift Corona)", "Swift Corona", "minor", "+10% companion speed."),
                    eff("Trảo Sáng (Bright Talon)", "Bright Talon", "minor", "+6% crit chance."),
                ],
            },
            {
                "id": "nhat_luan", "name": "Nhật Luân", "gloss": "Sun-Wheel Covenant",
                "small_name": "Luân Khí", "small": [("attack_pct", [], 1.5), ("companion_power_pct", [], 1.5)],
                "notables": [
                    ("Xuất Nhật (Sunrise)", [("attack_pct", [], 2.5)]),
                    ("Hỏa Luyện (Solar Temper)", [("stack_effect_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                    ("Thái Dương (High Sun)", [("companion_power_pct", [], 2.0), ("resist_pen_pct", [], 1.0)]),
                ],
                "major": eff("Thăng Nhật Chi Minh (Rising Sun Covenant)", "Rising Sun Covenant", "major",
                             "At fight start, gain 2 Fire buff stacks and +18% companion power for 6 s."),
                "minors": [
                    eff("Kinh Mạch Nắng (Sunlit Meridian)", "Sunlit Meridian", "minor", "+10% attack."),
                    eff("Thái Dương Luyện Khí (Solar Tempering)", "Solar Tempering", "minor", "+10% refining success."),
                ],
            },
        ],
        "capstones": [
            cap("duong_quang", "Thập Nhật Phần Không (Ten Suns Scorch the Sky)", "Ten Suns Scorch the Sky", "keystone",
                "Each Fire buff stack grants +7% companion power (up to 6 stacks); every art you fire applies 2 Fire debuff stacks.",
                "Evade is reduced by 15%."),
            cap("tieu_am", "Ngọ Dương Tịnh Hỏa (Purifying Noon-Sun Flame)", "Purifying Noon-Sun Flame", "keystone",
                "Cleanse 2 debuffs at fight start and 1 debuff on critical hit (once per 2 s); gain +25% status resistance.",
                "Max linh lực is reduced by 12%."),
            cap("liet_hoa", "Kim Ô Dư Tẫn (Ashes of the Golden Crow)", "Ashes of the Golden Crow", "keystone",
                "+25% resistance penetration and +25% companion power; hits against foes with 3 or more Fire debuffs deal +20% damage.",
                "Defense is reduced by 15%."),
        ],
    },

    # 234. Ngọc Thố Đạo — Way of the Moon Hare (companion)
    {
        "id": "ngoc_tho",
        "name": "Ngọc Thố Đạo",
        "title": "Quảng Hàn Đảo Dược",
        "gloss": "Way of the Moon Hare",
        "summary": "Elusive medicinal companion brewing periodic heals, linh lực drops, and moonlight decoys.",
        "category": "companion",
        "accent": "#E0E7FF",
        "req": {},
        "silhouette": "sil_ngoc_tho",
        "road_name": "Ngọc Thố Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Ngộ Ngọc Thố (First Glimpse of the Moon Hare)",
        "theme_stats": [
            "companion_health_pct", "companion_speed_pct", "evade_pct", "healing_pct",
            "health_regen_pct", "linh_luc_regen_pct", "alchemy_success", "herb_growth_pct",
        ],
        "facets": [
            {
                "id": "nguyet_chuy", "name": "Nguyệt Chùy", "gloss": "Moon Pestle",
                "small_name": "Chùy Khí", "small": [("healing_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Đảo Dược (Pestle Rhythm)", [("healing_pct", [], 2.5)]),
                    ("Ngọc Lộ (Jade Dew)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Nguyệt Tức (Lunar Pulse)", [("companion_speed_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Ngọc Cối Chưng Lộ (Jade Mortar Brew)", "Jade Mortar Brew", "major",
                             "Every 4 pulses, restore 4% max health and 4% max linh lực."),
                "minors": [
                    eff("Nhấp Sương Mai (Dewdrop Sip)", "Dewdrop Sip", "minor", "+12% healing."),
                    eff("Nhịp Chùy Trăng (Moon-Pestle Rhythm)", "Moon-Pestle Rhythm", "minor", "+10% companion speed."),
                ],
            },
            {
                "id": "tieu_dao", "name": "Tiêu Dao", "gloss": "Elusive Hare",
                "small_name": "Tiêu Khí", "small": [("evade_pct", [], 1.5), ("companion_health_pct", [], 1.5)],
                "notables": [
                    ("Nguyệt Ảnh (Moon Shadow)", [("evade_pct", [], 2.5)]),
                    ("Thố Cốt (Agile Frame)", [("companion_health_pct", [], 2.5)]),
                    ("Linh Bộ (Light Hop)", [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nguyệt Ảnh Tàng Tung (Moon-Shadow Burrow)", "Moon-Shadow Burrow", "major",
                             "When you evade an attack, restore 3% max health and gain +10% evade for 3 s (once per 2 s)."),
                "minors": [
                    eff("Ria Bạc (Silver Whisker)", "Silver Whisker", "minor", "+7% evade."),
                    eff("Lông Mềm (Soft Coat)", "Soft Coat", "minor", "+12% companion health."),
                ],
            },
            {
                "id": "duoc_linh", "name": "Dược Linh", "gloss": "Medicinal Spirit",
                "small_name": "Dược Khí", "small": [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Sinh Tức (Living Breath)", [("health_regen_pct", [], 2.5)]),
                    ("Linh Tuyền (Spirit Spring)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Dược Hương (Herb Scent)", [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Đan Khí Ngưng Lộ (Elixir Vapor)", "Elixir Vapor", "major",
                             "At fight start, gain +25% health regeneration and +25% linh lực regeneration for 10 s."),
                "minors": [
                    eff("Cối Thơm (Fragrant Mortar)", "Fragrant Mortar", "minor", "+12% alchemy success."),
                    eff("Sương Linh Thảo (Spirit Dew)", "Spirit Dew", "minor", "+12% herb growth."),
                ],
            },
            {
                "id": "quang_han", "name": "Quảng Hàn", "gloss": "Cold-Palace Calm",
                "small_name": "Hàn Khí", "small": [("healing_pct", [], 1.5), ("companion_health_pct", [], 1.5)],
                "notables": [
                    ("Tịnh Lộ (Pure Dew)", [("healing_pct", [], 2.5)]),
                    ("Ngọc Tâm (Jade Calm)", [("companion_health_pct", [], 2.0), ("evade_pct", [], 1.0)]),
                    ("Hàn Tuyền (Cool Spring)", [("health_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Quảng Hàn Tịnh Lộ (Lunar Dew Cleanse)", "Lunar Dew Cleanse", "major",
                             "Every 5 pulses, cleanse 1 debuff and gain an 8% max health shield for 4 s."),
                "minors": [
                    eff("Tâm Tĩnh Mát (Cool Calm)", "Cool Calm", "minor", "+10% healing taken."),
                    eff("Lông Ngọc Sương (Frost-Jade Fur)", "Frost-Jade Fur", "minor", "+8% status resistance."),
                ],
            },
            {
                "id": "tho_anh", "name": "Thố Ảnh", "gloss": "Hare's Decoy",
                "small_name": "Ảnh Khí", "small": [("evade_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Phân Thân (Moon Decoy)", [("evade_pct", [], 2.0), ("companion_speed_pct", [], 1.0)]),
                    ("Hồi Khí (Quiet Recovery)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Dưỡng Mạch (Gentle Pulse)", [("health_regen_pct", [], 2.0), ("companion_health_pct", [], 1.0)]),
                ],
                "major": eff("Nguyệt Thố Huyễn Ảnh (Moonlight Decoy)", "Moonlight Decoy", "major",
                             "When you drop below 50% health, spawn a decoy absorbing 1 hit and restore 10% max linh lực (once per 12 s)."),
                "minors": [
                    eff("Nhảy Êm (Quiet Hop)", "Quiet Hop", "minor", "+10% linh lực regeneration."),
                    eff("Mạch Nhẹ (Gentle Pulse)", "Gentle Pulse", "minor", "+10% health regeneration."),
                ],
            },
        ],
        "capstones": [
            cap("nguyet_chuy", "Ngọc Thố Trường Sinh Đan (Immortal Elixir of the Moon Hare)", "Immortal Elixir of the Moon Hare", "keystone",
                "Every 3 pulses, restore 5% max health and 5% max linh lực; +20% healing power.",
                "Attack is reduced by 15%."),
            cap("tieu_dao", "Vô Tung Nguyệt Dược (Untraceable Lunar Leap)", "Untraceable Lunar Leap", "keystone",
                "+20% evade and +20% companion speed; evading an attack restores 6% max linh lực (once per 1.5 s).",
                "Defense is reduced by 15%."),
            cap("quang_han", "Vô Tận Ngọc Cối (Endless Jade Mortar)", "Endless Jade Mortar", "keystone",
                "Whenever you heal, gain a 6% max health shield (once per 2 s); +25% status resistance.",
                "Crit chance is reduced by 15%."),
        ],
    },

    # 235. Văn Đạo — Way of Living Literature (arts)
    {
        "id": "van_chu",
        "name": "Văn Đạo",
        "title": "Hạo Nhiên Văn Khí",
        "gloss": "Way of Living Literature",
        "summary": "Luminous scholar prose that purges tâm ma, strips false buffs, and silences deceitful foes.",
        "category": "arts",
        "accent": "#F8EFBA",
        "req": {},
        "silhouette": "sil_van_chu",
        "road_name": "Văn Chương Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Văn (First Glimpse of Living Literature)",
        "theme_stats": [
            "art_speed_pct", "art_cost_pct", "ngo_tinh", "tam_ma_resist_pct",
            "dao_tam", "than_thuc_pct", "resist_pen_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "chinh_khi", "name": "Chính Khí", "gloss": "Righteous Prose",
                "small_name": "Chính Khí", "small": [("status_resist_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Hạo Nhiên (Vast Righteousness)", [("status_resist_pct", [], 2.5)]),
                    ("Tĩnh Tâm (Unclouded Heart)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Đạo Tâm (Scholar Resolve)", [("dao_tam", [], 2.0), ("status_resist_pct", [], 1.0)]),
                ],
                "major": eff("Hạo Nhiên Chính Văn (Luminous Essay)", "Luminous Essay", "major",
                             "At fight start, cleanse 2 debuffs and gain +18% status resistance for 8 s."),
                "minors": [
                    eff("Minh Tâm Tĩnh Ý (Clear Mind)", "Clear Mind", "minor", "+15% tâm ma resistance."),
                    eff("Phong Thái Nho Sinh (Scholar's Poise)", "Scholar's Poise", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "but_kiem", "name": "Bút Kiếm", "gloss": "Brush-Stroke Arts",
                "small_name": "Bút Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Tật Bút (Swift Stroke)", [("art_speed_pct", [], 2.5)]),
                    ("Phá Ngụy (Pierce Falsehood)", [("resist_pen_pct", [], 2.5)]),
                    ("Mặc Kiếm (Ink Blade)", [("art_speed_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Bút Quang Bác Ngụy (Ink-Light Refutation)", "Ink-Light Refutation", "major",
                             "When you fire an art, strip 1 buff from the foe and apply 1 Exposed stack for 4 s (once per 2.5 s)."),
                "minors": [
                    eff("Bút Nhanh (Swift Brush)", "Swift Brush", "minor", "+10% art speed."),
                    eff("Chú Giải Sắc (Keen Gloss)", "Keen Gloss", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "minh_bien", "name": "Minh Biện", "gloss": "Lucid Debate",
                "small_name": "Biện Khí", "small": [("art_cost_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Tiết Mặc (Measured Ink)", [("art_cost_pct", [], 2.5)]),
                    ("Minh Thần (Lucid Spirit)", [("than_thuc_pct", [], 2.5)]),
                    ("Chính Ngôn (Rectified Word)", [("art_speed_pct", [], 1.5), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Chính Danh Định Ngôn (Word of Rectification)", "Word of Rectification", "major",
                             "When the foe fires an art, apply 1 Qi Disruption stack for 4 s (once per 3 s)."),
                "minors": [
                    eff("Thi Tứ Điều Độ (Measured Verse)", "Measured Verse", "minor", "-10% art cost."),
                    eff("Lề Sách Sáng (Lucid Margin)", "Lucid Margin", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "tu_thien", "name": "Tu Thiện", "gloss": "Cultivated Letters",
                "small_name": "Tu Khí", "small": [("art_speed_pct", [], 1.5), ("ngo_tinh", [], 1.0)],
                "notables": [
                    ("Bác Học (Wide Learning)", [("ngo_tinh", [], 2.0)]),
                    ("Văn Mạch (Living Pulse)", [("art_speed_pct", [], 2.5)]),
                    ("Tĩnh Tự (Calm Script)", [("art_cost_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Hoạt Văn Chương (Living Chapter)", "Living Chapter", "major",
                             "Every 4 pulses, gain +12% art speed and +10% damage for 4 s."),
                "minors": [
                    eff("Đọc Rộng Hiểu Sâu (Wide Reading)", "Wide Reading", "minor", "+6% cultivation speed."),
                    eff("Tịnh Bút (Calm Calligraphy)", "Calm Calligraphy", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "thien_van", "name": "Thiên Văn", "gloss": "Celestial Script",
                "small_name": "Thiên Khí", "small": [("than_thuc_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Thiên Thư (Heavenly Script)", [("than_thuc_pct", [], 2.5)]),
                    ("Ngộ Đạo (Bright Insight)", [("ngo_tinh", [], 1.5), ("dao_tam", [], 1.5)]),
                    ("Văn Quang (Script Radiance)", [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Văn Chiếu Diệu (Radiant Canon)", "Radiant Canon", "major",
                             "Every 2 arts you fire, gain +18% soul resistance and +15% damage for 5 s."),
                "minors": [
                    eff("Mực Tịnh (Pure Ink)", "Pure Ink", "minor", "+10% soul resistance."),
                    eff("Đèn Sáng (Bright Lamp)", "Bright Lamp", "minor", "+10% thần thức."),
                ],
            },
        ],
        "capstones": [
            cap("chinh_khi", "Hạo Nhiên Chính Khí Ca (Ode of Unstained Righteousness)", "Ode of Unstained Righteousness", "keystone",
                "Cleanse 1 debuff every 3 pulses; +35% status resistance and +20% damage against debuffed foes.",
                "Evade is reduced by 15%."),
            cap("but_kiem", "Nhất Tự Phá Vọng (One Word Shatters Falsehood)", "One Word Shatters Falsehood", "keystone",
                "When you fire an art, strip 2 buffs from the foe and apply 1 Silence stack for 2 s (once per 4 s).",
                "Basic speed is reduced by 12%."),
            cap("minh_bien", "Vạn Quyển Chiếu Minh (Ten-Thousand-Scroll Illumination)", "Ten-Thousand-Scroll Illumination", "keystone",
                "+25% art speed and -15% art cost; every art you fire restores 4% max linh lực.",
                "Max health is reduced by 15%."),
        ],
    },

    # 236. Cơ Quan Đạo — Way of Celestial Clockwork (arts)
    {
        "id": "lu_ban",
        "name": "Cơ Quan Đạo",
        "title": "Thiên Cơ Xuân Tỏa",
        "gloss": "Way of Celestial Clockwork",
        "summary": "Precision spring-traps and interlocking gears snapping back whenever foes fire arts or overspend linh lực.",
        "category": "arts",
        "accent": "#D4A373",
        "req": {},
        "silhouette": "sil_lu_ban",
        "road_name": "Cơ Quan Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Cơ Quan (First Glimpse of Celestial Clockwork)",
        "theme_stats": [
            "art_speed_pct", "defense_pct", "block_rating", "pierce_pct",
            "refining_success", "formation_power_pct", "crit_damage_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "xuan_co", "name": "Xuân Cơ", "gloss": "Spring-Trigger",
                "small_name": "Xuân Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Lò Xo Căng (Taut Spring)", [("attack_pct", [], 2.5)]),
                    ("Chốt Đồng (Brass Pin)", [("pierce_pct", [], 2.5)]),
                    ("Phản Kích Cơ (Snap Trigger)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Xuân Cơ Phản Tỏa (Clockwork Snare)", "Clockwork Snare", "major",
                             "Whenever a foe fires an art, snap back with a counter hit (c_trig 0.45) and apply 1 Snared stack for 3 s (once per 2.5 s)."),
                "minors": [
                    eff("Lò Xo Cuộn (Coiled Spring)", "Coiled Spring", "minor", "+10% attack."),
                    eff("Chốt Nhọn (Brass Pin Tip)", "Brass Pin Tip", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "banh_rang", "name": "Bánh Răng", "gloss": "Gearwork Rhythm",
                "small_name": "Răng Khí", "small": [("art_speed_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Khớp Nhịp (Gear Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Răng Thép (Steel Tooth)", [("crit_damage_pct", [], 3.0)]),
                    ("Chuyển Trục (Axle Turn)", [("art_speed_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Cơ Luân Vận Chuyển (Escapement Gear)", "Escapement Gear", "major",
                             "Every 3 pulses, gain 1 Metal buff stack and +12% art speed for 4 s."),
                "minors": [
                    eff("Bánh Răng Trơn (Oiled Cog)", "Oiled Cog", "minor", "+10% art speed."),
                    eff("Móc Răng Cưa (Ratchet Tooth)", "Ratchet Tooth", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "bay_ngam", "name": "Bẫy Ngầm", "gloss": "Hidden Trap",
                "small_name": "Bẫy Khí", "small": [("defense_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Vỏ Sắt (Iron Casing)", [("defense_pct", [], 2.5)]),
                    ("Dây Căng (Tripwire)", [("pierce_pct", [], 2.5)]),
                    ("Khóa Ngầm (Hidden Latch)", [("block_rating", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Cơ Quan Phản Phệ (Overwind Backlash)", "Overwind Backlash", "major",
                             "Whenever a foe pays extra cost or fires an art, burn 5% of their current linh lực and deal counter damage (once per 3 s)."),
                "minors": [
                    eff("Dây Căng Ngầm (Tension Wire)", "Tension Wire", "minor", "+12% defense."),
                    eff("Cò Nhạy (Hair-Trigger)", "Hair-Trigger", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "thien_cong", "name": "Thiên Công", "gloss": "Celestial Craft",
                "small_name": "Công Khí", "small": [("defense_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Thiết Giáp (Automaton Plate)", [("defense_pct", [], 2.5)]),
                    ("Thuẫn Cơ (Clockwork Buckler)", [("block_rating", [], 2.5)]),
                    ("Kỹ Nghệ (Fine Joinery)", [("art_speed_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Khôi Lỗi Hộ Thành (Automaton Bulwark)", "Automaton Bulwark", "major",
                             "At fight start, gain a 14% max health shield and +15% block rating for 8 s."),
                "minors": [
                    eff("Khớp Mộng Tinh Xảo (Master Joinery)", "Master Joinery", "minor", "+12% refining success."),
                    eff("Đồ Bản Chuẩn Xác (Blueprint Precision)", "Blueprint Precision", "minor", "+12% formation power."),
                ],
            },
            {
                "id": "lien_hoan", "name": "Liên Hoàn", "gloss": "Repeating Mechanism",
                "small_name": "Liên Khí", "small": [("block_rating", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Trục Cân (Balanced Axle)", [("block_rating", [], 2.5)]),
                    ("Nỏ Liên Châu (Repeating Bolt)", [("art_speed_pct", [], 2.0), ("attack_pct", [], 1.0)]),
                    ("Khoá Thép (Steel Ratchet)", [("defense_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Nỏ Giá (Repeating Crossbow Rack)", "Repeating Crossbow Rack", "major",
                             "Every 2 arts you fire, loose a free mechanical bolt (c_trig 0.40, once per 2 s)."),
                "minors": [
                    eff("Trục Cân Bằng (Balanced Axle)", "Balanced Axle", "minor", "+10% block rating."),
                    eff("Khấc Thép (Steel Ratchet)", "Steel Ratchet", "minor", "+10% all resistances."),
                ],
            },
        ],
        "capstones": [
            cap("xuan_co", "Thiên Địa Xuân Cơ Tỏa (Heaven-Earth Spring-Trap)", "Heaven-Earth Spring-Trap", "keystone",
                "Whenever a foe fires an art, fire a heavy counter (c_trig 0.65) and apply 1 Paralytic stack for 2 s (once per 2 s).",
                "Evade is reduced by 15%."),
            cap("bay_ngam", "Khí Tỏa Phản Bạo (Qi-Overspend Detonator)", "Qi-Overspend Detonator", "keystone",
                "Whenever a foe fires an art, apply 1 Leaking Ward stack and 1 Qi Disruption stack (once per 2.5 s); +20% pierce.",
                "Healing received is reduced by 12%."),
            cap("lien_hoan", "Vĩnh Động Thiên Cơ (Perpetual Celestial Automaton)", "Perpetual Celestial Automaton", "keystone",
                "+20% art speed and +25% defense; every 4 pulses trigger a free mechanical bolt (c_trig 0.35).",
                "Basic speed is reduced by 15%."),
        ],
    },

    # 237. Pháo Hỏa Đạo — Way of Starfire Pyrotechnics (arts)
    {
        "id": "phung_hoa",
        "name": "Pháo Hỏa Đạo",
        "title": "Tinh Hỏa Loạn Tráo",
        "gloss": "Way of Starfire Pyrotechnics",
        "summary": "Blinding festival sparks and timed fuse shells that detonate into dazzling critical bursts.",
        "category": "arts",
        "accent": "#FF4D6D",
        "req": {},
        "silhouette": "sil_phung_hoa",
        "road_name": "Pháo Hỏa Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Pháo Hỏa (First Glimpse of Starfire Pyrotechnics)",
        "theme_stats": [
            "art_speed_pct", "crit_chance_pct", "crit_damage_pct", "element_affinity_pct",
            "attack_pct", "accuracy_pct", "resist_pen_pct", "stack_effect_pct",
        ],
        "facets": [
            {
                "id": "hoa_tinh", "name": "Hỏa Tinh", "gloss": "Festival Sparks",
                "small_name": "Tinh Khí", "small": [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Tia Lửa (Spark Flash)", [("crit_chance_pct", [], 2.0)]),
                    ("Ngòi Sáng (Bright Fuse)", [("art_speed_pct", [], 2.5)]),
                    ("Hoa Đăng (Lantern Spark)", [("crit_chance_pct", [], 1.0), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Hoa Tinh Đoạt Nhãn (Dazzling Spark)", "Dazzling Spark", "major",
                             "Every 2 arts you fire, apply 1 Blinded stack to the foe for 3 s and gain +12% crit chance for 4 s (once per 2 s)."),
                "minors": [
                    eff("Hạt Thuốc Súng (Powder Grain)", "Powder Grain", "minor", "+6% crit chance."),
                    eff("Ngòi Cháy Nhanh (Bright Fuse)", "Bright Fuse", "minor", "+10% art speed."),
                ],
            },
            {
                "id": "no_phat", "name": "Nổ Phát", "gloss": "Flash Detonation",
                "small_name": "Phát Khí", "small": [("crit_damage_pct", [], 2.0), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Chớp Nổ (Flash Burst)", [("crit_damage_pct", [], 3.0)]),
                    ("Tàn Hồng (Crimson Ash)", [("stack_effect_pct", [], 2.5)]),
                    ("Hỏa Lôi (Firecracker Core)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Đăng Bạo Phát (Sky-Lantern Burst)", "Sky-Lantern Burst", "major",
                             "When you land a critical strike, deal +20% damage and apply 1 Fire debuff stack to the foe (once per 1.5 s)."),
                "minors": [
                    eff("Nhân Bạo Quang (Flashbang Core)", "Flashbang Core", "minor", "+15% crit damage."),
                    eff("Than Nổ Lách Tách (Crackling Ember)", "Crackling Ember", "minor", "+12% stack effect."),
                ],
            },
            {
                "id": "dan_ngoi", "name": "Dẫn Ngòi", "gloss": "Fuse Timing",
                "small_name": "Ngòi Khí", "small": [("element_affinity_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Ngòi Nhanh (Quick Fuse)", [("element_affinity_pct", [], 2.5)]),
                    ("Xuyên Màn (Pierce Screen)", [("resist_pen_pct", [], 2.5)]),
                    ("Hỏa Dẫn (Flame Lead)", [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Hoãn Ngòi Tinh Pháo (Delayed Star-Shell)", "Delayed Star-Shell", "major",
                             "When you fire an art, plant a 2 s fuse timer that detonates for a free flash hit (c_trig 0.45, once per 3 s)."),
                "minors": [
                    eff("Dẫn Ngòi Nhạy (Quick Fuse)", "Quick Fuse", "minor", "+10% element affinity."),
                    eff("Vệt Khói Cháy (Scorched Trail)", "Scorched Trail", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "quang_man", "name": "Quang Màn", "gloss": "Blinding Curtain",
                "small_name": "Quang Khí", "small": [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Chuẩn Xác (Keen Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Màn Sáng (Glare Veil)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                    ("Khói Hội (Festival Haze)", [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Khói Hoa Loạn Nhãn (Festival Smoke Screen)", "Festival Smoke Screen", "major",
                             "At fight start, apply 1 Blinded stack to the foe and gain +15% evade for 6 s."),
                "minors": [
                    eff("Màn Chói Mắt (Glare Veil)", "Glare Veil", "minor", "+6% evade."),
                    eff("Mắt Tinh (Sharp Sight)", "Sharp Sight", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "tinh_hoa", "name": "Tinh Hỏa", "gloss": "Starfire Crown",
                "small_name": "Hoa Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Hồng Pháo (Crimson Shell)", [("attack_pct", [], 2.5)]),
                    ("Liên Châu (Salvo)", [("crit_damage_pct", [], 2.5), ("crit_chance_pct", [], 1.0)]),
                    ("Tinh Quang (Starlight)", [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Tinh Loạn Vũ (Thousand-Spark Salvo)", "Thousand-Spark Salvo", "major",
                             "Every 4 hits you land grant +15% attack and +15% crit damage for 4 s."),
                "minors": [
                    eff("Thuốc Pháo Đỏ (Crimson Powder)", "Crimson Powder", "minor", "+10% attack."),
                    eff("Nghệ Pháo Lễ Hội (Festive Craft)", "Festive Craft", "minor", "+10% talisman power."),
                ],
            },
        ],
        "capstones": [
            cap("hoa_tinh", "Vạn Đăng Đoạt Quang (Ten-Thousand-Lantern Flash)", "Ten-Thousand-Lantern Flash", "keystone",
                "Deal +25% damage to Blinded foes; your critical hits apply 1 Blinded stack (once per 2 s).",
                "Defense is reduced by 15%."),
            cap("no_phat", "Xích Tinh Siêu Bạo (Crimson Starfire Supernova)", "Crimson Starfire Supernova", "keystone",
                "+25% crit chance and +35% crit damage.",
                "Art linh lực cost is increased by 15%."),
            cap("dan_ngoi", "Liên Ngòi Phá Thiên (Chain-Fuse Sky Barrage)", "Chain-Fuse Sky Barrage", "keystone",
                "Every art triggers a 1.5 s fuse detonation (c_trig 0.55, once per 2 s) and applies 1 Fire debuff stack.",
                "Max health is reduced by 12%."),
        ],
    },

    # 238. Cổ Sắt Đạo — Way of the Twenty-Five-String Se (arts)
    {
        "id": "duong_cam",
        "name": "Cổ Sắt Đạo",
        "title": "Nhị Thập Ngũ Huyền",
        "gloss": "Way of the Twenty-Five-String Se",
        "summary": "Resonant twenty-five-string chords tuning combat tempo while cleansing discordant curses and soul strain.",
        "category": "arts",
        "accent": "#9B5DE5",
        "req": {},
        "silhouette": "sil_duong_cam",
        "road_name": "Cổ Sắt Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Cổ Sắt (First Glimpse of the Twenty-Five-String Se)",
        "theme_stats": [
            "art_speed_pct", "basic_speed_pct", "status_resist_pct", "timer_resist_pct",
            "dao_tam", "healing_pct", "linh_luc_regen_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "ngoc_am", "name": "Ngọc Âm", "gloss": "Jade Chord",
                "small_name": "Âm Khí", "small": [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Điều Huyền (Tune Strings)", [("art_speed_pct", [], 2.5)]),
                    ("Khoái Nhịp (Brisk Tempo)", [("basic_speed_pct", [], 2.5)]),
                    ("Ngọc Chấn (Jade Pluck)", [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Điều Nhị Thập Ngũ Huyền (Tuning the Twenty-Five Strings)", "Tuning the Twenty-Five Strings", "major",
                             "Every 4 pulses, gain +14% art speed and +10% basic speed for 4 s."),
                "minors": [
                    eff("Âm Gảy Trong (Clear Plucked Note)", "Clear Plucked Note", "minor", "+10% art speed."),
                    eff("Nhịp Đều Đặn (Steady Tempo)", "Steady Tempo", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "tinh_khuc", "name": "Tịnh Khúc", "gloss": "Cleansing Melody",
                "small_name": "Khúc Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Thanh Âm (Pure Tone)", [("status_resist_pct", [], 2.5)]),
                    ("Định Thời (Steady Beat)", [("timer_resist_pct", [], 2.5)]),
                    ("Giải Tạp (Clear Discord)", [("status_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tẩy Tạp Thanh Khúc (Discord-Purging Aria)", "Discord-Purging Aria", "major",
                             "When you fire an art, cleanse 1 debuff from yourself and gain +10% status resistance for 4 s (once per 2.5 s)."),
                "minors": [
                    eff("Cộng Hưởng Thuần Khiết (Pure Resonance)", "Pure Resonance", "minor", "+12% status resistance."),
                    eff("Dây Đàn Tĩnh Lặng (Calm String)", "Calm String", "minor", "+12% timer resistance."),
                ],
            },
            {
                "id": "tran_hon", "name": "Trấn Hồn", "gloss": "Soul-Steadying Bass",
                "small_name": "Trấn Khí", "small": [("soul_res_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Trầm Âm (Deep Bass)", [("soul_res_pct", [], 2.5)]),
                    ("Tĩnh Hồn (Steadied Spirit)", [("dao_tam", [], 2.0), ("soul_res_pct", [], 1.0)]),
                    ("Hộ Thần (Guard the Mind)", [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Trầm Huyền Trấn Hồn (Deep-String Resonance)", "Deep-String Resonance", "major",
                             "+20% soul resistance; when you take a soul hit, restore 4% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Ngựa Đàn Sắt (Iron Bridge)", "Iron Bridge", "minor", "+12% soul resistance."),
                    eff("Cầm Tâm Bất Loạn (Zither-Calm Mind)", "Zither-Calm Mind", "minor", "+12% tâm ma resistance."),
                ],
            },
            {
                "id": "luu_thuy", "name": "Lưu Thủy", "gloss": "Flowing Water Rhythm",
                "small_name": "Lưu Khí", "small": [("healing_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Suối Chảy (Mountain Stream)", [("healing_pct", [], 2.5)]),
                    ("Dư Âm (Lingering Note)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Ôn Nhu (Gentle Cadence)", [("healing_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Cao Sơn Lưu Thủy (Mountain-Stream Cadence)", "Mountain-Stream Cadence", "major",
                             "Every 5 pulses, restore 4% max health and 5% max linh lực."),
                "minors": [
                    eff("Dư Âm Dịu Êm (Soothing Echo)", "Soothing Echo", "minor", "+12% healing."),
                    eff("Hòa Âm Bền Bỉ (Sustained Harmonics)", "Sustained Harmonics", "minor", "+12% linh lực regeneration."),
                ],
            },
            {
                "id": "hop_tau", "name": "Hợp Tấu", "gloss": "Grand Ensemble",
                "small_name": "Hợp Khí", "small": [("art_speed_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Ngũ Âm (Five Tones)", [("art_speed_pct", [], 2.5)]),
                    ("Định Nhịp (Time Anchor)", [("timer_resist_pct", [], 2.5)]),
                    ("Hòa Khí (Harmonic Flow)", [("linh_luc_regen_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Âm Hợp Tấu (Harmonic Convergence)", "Harmonic Convergence", "major",
                             "Every 2 arts you fire, apply 1 Slowed Time stack to the foe for 3 s and gain +12% damage for 4 s (once per 3 s)."),
                "minors": [
                    eff("Gỗ Đàn Cộng Hưởng (Resonant Wood)", "Resonant Wood", "minor", "+10% defense."),
                    eff("Ngón Đàn Vững Vàng (Poised Fingers)", "Poised Fingers", "minor", "+10% max linh lực."),
                ],
            },
        ],
        "capstones": [
            cap("ngoc_am", "Ngũ Âm Đại Tấu (Five-Tone Grand Symphony)", "Five-Tone Grand Symphony", "keystone",
                "+25% art speed and +18% basic speed; every 3rd art fires an echo note (c_trig 0.45).",
                "Pierce is reduced by 15%."),
            cap("tinh_khuc", "Thiên Địa Thanh Sắt (Untainted Heaven-Earth Zither)", "Untainted Heaven-Earth Zither", "keystone",
                "Cleanse 1 debuff every 3 pulses; +30% status resistance and +30% timer resistance.",
                "Attack is reduced by 15%."),
            cap("hop_tau", "Nhị Thập Ngũ Huyền Đoạn Tạp (Twenty-Five Strings Sever Discord)", "Twenty-Five Strings Sever Discord", "keystone",
                "When you fire an art, strip 1 buff from the foe and apply 1 Slowed Time stack (once per 3 s); +20% soul resistance.",
                "Max health is reduced by 12%."),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("giao_long", "Flood Dragon Breaks the Dam"), ("ngoc_tho", "Immortal Elixir of the Moon Hare")),
    (("kim_o", "Purifying Noon-Sun Flame"), ("duong_cam", "Untainted Heaven-Earth Zither")),
    (("van_chu", "One Word Shatters Falsehood"), ("lu_ban", "Qi-Overspend Detonator")),
    (("linh_vuu", "Thousand-Peak Echoing Palm"), ("phung_hoa", "Ten-Thousand-Lantern Flash")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("linh_vuu", "Nine-Cloud Spirit Ape"): (["evade"], []),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 231. giao_long ===
    "Abyssal Scale Surge": _dao_eff(
        "giao_long",
        "While below 60% health, gain +22% companion power and +15% all resistances.",
        [{"id": "eff:Abyssal Scale Surge", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
          "do": [{"mod": {"companion_power": 22, "resist": 15}}]}],
    ),
    "River Hide": _dao_eff(
        "giao_long",
        "+10% companion health.",
        [{"id": "eff:River Hide", "on": "always", "do": [{"mod": {"companion_sink": 10}}]}],
    ),
    "Deep-Current Shell": _dao_eff(
        "giao_long",
        "+8% all resistances.",
        [{"id": "eff:Deep-Current Shell", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Tidal Coil": _dao_eff(
        "giao_long",
        "Every 3rd hit you land applies 1 Drowned stack for 4 s (once per 1.5 s) and grants +10% companion speed for 4 s.",
        [
            {"id": "eff:Tidal Coil cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "giao_long_coil_cnt", "add": 1}}]},
            {"id": "eff:Tidal Coil proc", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.giao_long_coil_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "giao_long_coil_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 4}},
                    {"mod": {"companion_speed": 10, "for": 4}}]},
        ],
        counters=[{"id": "giao_long_coil_cnt", "cap": 3}],
    ),
    "Undertow Fang": _dao_eff(
        "giao_long",
        "+10% companion power.",
        [{"id": "eff:Undertow Fang", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Riverbed Stalk": _dao_eff(
        "giao_long",
        "+8% companion speed.",
        [{"id": "eff:Riverbed Stalk", "on": "always", "do": [{"mod": {"companion_speed": 8}}]}],
    ),
    "Wrath of the Reverse Scale": _dao_eff(
        "giao_long",
        "When you take a hit while below 50% health, gain +18% damage and +18% companion power for 5 s (once per 4 s).",
        [{"id": "eff:Wrath of the Reverse Scale", "on": "was_hit", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
          "do": [{"mod": {"dmg_more": 18, "companion_power": 18, "for": 5}}]}],
    ),
    "Bloodied Surge": _dao_eff(
        "giao_long",
        "+12% damage while below 50% health.",
        [{"id": "eff:Bloodied Surge", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
          "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Scalding Vein": _dao_eff(
        "giao_long",
        "+10% attack.",
        [{"id": "eff:Scalding Vein", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Floodgate Roar": _dao_eff(
        "giao_long",
        "When you fire an art, apply 1 Water debuff stack to the foe and gain 1 Water buff stack (once per 2.5 s).",
        [{"id": "eff:Floodgate Roar", "on": "art_fired", "limit": {"cooldown": 2.5},
          "do": [{"stacks": {"side": "foe", "kind": "debuff", "el": "water", "n": 1}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]}],
    ),
    "Drenched Scales": _dao_eff(
        "giao_long",
        "+12% stack effect.",
        [{"id": "eff:Drenched Scales", "on": "always", "do": [{"mod": {"stack_more": 12}}]}],
    ),
    "Monsoon Breath": _dao_eff(
        "giao_long",
        "+10% stack duration.",
        [{"id": "eff:Monsoon Breath", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "River Sovereign's Pact": _dao_eff(
        "giao_long",
        "At fight start, gain a 12% max health shield and +15% companion power for 8 s.",
        [{"id": "eff:River Sovereign's Pact", "on": "fight_start",
          "do": [{"shield": {"target": "own", "pct_max_hp": 0.12}},
                 {"mod": {"companion_power": 15, "for": 8}}]}],
    ),
    "Beast Kinship": _world_eff(
        "giao_long",
        "+15% taming chance for spirit beasts.",
        "spirit_beast",
    ),
    "Storm-Swollen Heart": _dao_eff(
        "giao_long",
        "+8% max health.",
        [{"id": "eff:Storm-Swollen Heart", "on": "always", "do": [{"mod": {"L4": 8}}]}],
    ),
    "Flood Dragon Breaks the Dam": _dao_eff(
        "giao_long",
        "While below 45% health, gain +40% companion power and +25% companion speed; healing received is reduced by 20%.",
        [
            {"id": "eff:Flood Dragon Breaks the Dam surge", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
             "do": [{"mod": {"companion_power": 40, "companion_speed": 25}}]},
            {"id": "eff:Flood Dragon Breaks the Dam close", "on": "always",
             "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),
    "Crimson Reverse Scale": _dao_eff(
        "giao_long",
        "Whenever you are wounded, loose a free counter hit (c_trig 0.55, once per 1.2 s) and apply 1 Drowned stack; all resistances are reduced by 12%.",
        [
            {"id": "eff:Crimson Reverse Scale hit", "on": "wounded", "limit": {"cooldown": 1.2},
             "do": [{"free_hit": {"c_trig": 0.55}},
                    {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Crimson Reverse Scale close", "on": "always",
             "do": [{"mod": {"resist": -12}}]},
        ],
    ),
    "Ancestral River Transformation": _dao_eff(
        "giao_long",
        "Each Water buff stack grants +6% companion power (up to 6 stacks); +15% resistance penetration; escape chance is reduced by 25%.",
        [
            {"id": "eff:Ancestral River Transformation scale", "on": "always",
             "scale": {"read": "own.buff.water", "per": 1, "cap": 6},
             "do": [{"mod": {"companion_power": 6}}]},
            {"id": "eff:Ancestral River Transformation mod", "on": "always",
             "do": [{"mod": {"pen": 15, "escape": -25}}]},
        ],
    ),

    # === 232. linh_vuu ===
    "Mist-Branch Vault": _dao_eff(
        "linh_vuu",
        "When you evade an attack, your companion gains +25% speed for 4 s and you gain +10% crit chance for 3 s (once per 1.5 s).",
        [{"id": "eff:Mist-Branch Vault", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"mod": {"companion_speed": 25, "for": 4}},
                 {"mod": {"crit": 10, "for": 3}}]}],
    ),
    "Agile Tail": _dao_eff(
        "linh_vuu",
        "+6% evade.",
        [{"id": "eff:Agile Tail", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Wind-Bough Pace": _dao_eff(
        "linh_vuu",
        "+10% companion speed.",
        [{"id": "eff:Wind-Bough Pace", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Cloud-Ape Echo": _dao_eff(
        "linh_vuu",
        "Every 3 hits you land trigger a heavy companion follow-up strike (c_trig 0.50, once per 1.5 s).",
        [
            {"id": "eff:Cloud-Ape Echo cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "linh_vuu_echo_cnt", "add": 1}}]},
            {"id": "eff:Cloud-Ape Echo proc", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.linh_vuu_echo_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "linh_vuu_echo_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.50}}]},
        ],
        counters=[{"id": "linh_vuu_echo_cnt", "cap": 3}],
    ),
    "Quick Paw": _dao_eff(
        "linh_vuu",
        "+8% basic speed.",
        [{"id": "eff:Quick Paw", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Twin Shadow Blow": _dao_eff(
        "linh_vuu",
        "+10% companion power.",
        [{"id": "eff:Twin Shadow Blow", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Stone-Splitting Fist": _dao_eff(
        "linh_vuu",
        "Your critical hits apply 1 Sundered stack for 4 s (once per 1.5 s) and grant +15% companion power for 4 s.",
        [{"id": "eff:Stone-Splitting Fist", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                 {"mod": {"companion_power": 15, "for": 4}}]}],
    ),
    "Iron Knuckle": _dao_eff(
        "linh_vuu",
        "+15% crit damage.",
        [{"id": "eff:Iron Knuckle", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Granite Grip": _dao_eff(
        "linh_vuu",
        "+10% attack.",
        [{"id": "linh_vuu_granite_grip", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Apex Canopy Cry": _dao_eff(
        "linh_vuu",
        "At fight start and every 6 pulses, gain +12% basic speed and +12% companion power for 4 s.",
        [
            {"id": "eff:Apex Canopy Cry start", "on": "fight_start",
             "do": [{"mod": {"basic_speed": 12, "companion_power": 12, "for": 4}}]},
            {"id": "eff:Apex Canopy Cry pulse", "on": "pulse", "limit": {"every_n_pulses": 6},
             "do": [{"mod": {"basic_speed": 12, "companion_power": 12, "for": 4}}]},
        ],
    ),
    "Sharp Instinct": _dao_eff(
        "linh_vuu",
        "+6% crit chance.",
        [{"id": "eff:Sharp Instinct", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Highland Bond": _world_eff(
        "linh_vuu",
        "+15% taming chance for spirit beasts.",
        "spirit_beast",
    ),
    "Playful Feint": _dao_eff(
        "linh_vuu",
        "When your hit is evaded or blocked, gain +15% accuracy and +12% companion speed for 4 s.",
        [
            {"id": "eff:Playful Feint evaded", "on": "was_evaded",
             "do": [{"mod": {"acc": 15, "companion_speed": 12, "for": 4}}]},
            {"id": "eff:Playful Feint blocked", "on": "blocked",
             "do": [{"mod": {"acc": 15, "companion_speed": 12, "for": 4}}]},
        ],
    ),
    "Slippery Fur": _dao_eff(
        "linh_vuu",
        "+8% evade.",
        [{"id": "eff:Slippery Fur", "on": "always", "do": [{"mod": {"evade": 8}}]}],
    ),
    "Heavy Landing": _dao_eff(
        "linh_vuu",
        "+10% pierce.",
        [{"id": "eff:Heavy Landing", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Thousand-Peak Echoing Palm": _dao_eff(
        "linh_vuu",
        "Every 2nd hit you land triggers a crushing follow-up (c_trig 0.65, once per 1.0 s) and deals +15% damage; art speed is reduced by 15%.",
        [
            {"id": "eff:Thousand-Peak Echoing Palm cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "linh_vuu_palm_cnt", "add": 1}}]},
            {"id": "eff:Thousand-Peak Echoing Palm proc", "on": "hit_landed", "limit": {"cooldown": 1.0},
             "if": [{"read": "own.counter.linh_vuu_palm_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "linh_vuu_palm_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.65}}]},
            {"id": "eff:Thousand-Peak Echoing Palm mod", "on": "always",
             "do": [{"mod": {"dmg_more": 15, "art_speed": -15}}]},
        ],
        counters=[{"id": "linh_vuu_palm_cnt", "cap": 2}],
    ),
    "Shattered Crag Follow-Up": _dao_eff(
        "linh_vuu",
        "+30% companion power and +30% crit damage; your critical hits apply 1 Pressed stack (once per 2 s); defense is reduced by 15%.",
        [
            {"id": "eff:Shattered Crag Follow-Up mod", "on": "always",
             "do": [{"mod": {"companion_power": 30, "crit_mult": 30, "L2": -15}}]},
            {"id": "eff:Shattered Crag Follow-Up crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Nine-Cloud Spirit Ape": _dao_eff(
        "linh_vuu",
        "+18% evade and +20% companion speed; evading an attack restores 2% max health (once per 1.5 s); max health is reduced by 12%.",
        [
            {"id": "eff:Nine-Cloud Spirit Ape mod", "on": "always",
             "do": [{"mod": {"evade": 18, "companion_speed": 20, "L4": -12}}]},
            {"id": "eff:Nine-Cloud Spirit Ape evade", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"heal": {"target": "own", "pct_max_hp": 0.02}}]},
        ],
    ),

    # === 233. kim_o ===
    "Three-Legged Sunbeam": _dao_eff(
        "kim_o",
        "Every 3 hits you land apply 1 Fire debuff stack to the foe and grant 1 Fire buff stack to yourself (once per 1.5 s).",
        [
            {"id": "eff:Three-Legged Sunbeam cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "kim_o_beam_cnt", "add": 1}}]},
            {"id": "eff:Three-Legged Sunbeam proc", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.kim_o_beam_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "kim_o_beam_cnt", "set": 0}},
                    {"stacks": {"side": "foe", "kind": "debuff", "el": "fire", "n": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}]},
        ],
        counters=[{"id": "kim_o_beam_cnt", "cap": 3}],
    ),
    "Solar Plume": _dao_eff(
        "kim_o",
        "+12% companion power.",
        [{"id": "eff:Solar Plume", "on": "always", "do": [{"mod": {"companion_power": 12}}]}],
    ),
    "Ember Feather": _dao_eff(
        "kim_o",
        "+10% stack effect.",
        [{"id": "eff:Ember Feather", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Noon-Sun Melt": _dao_eff(
        "kim_o",
        "Every 4 pulses, cleanse 1 debuff from yourself and gain +10% status resistance for 4 s.",
        [{"id": "eff:Noon-Sun Melt", "on": "pulse", "limit": {"every_n_pulses": 4},
          "do": [{"cleanse": {"count": 1}},
                 {"mod": {"status_resist": 10, "for": 4}}]}],
    ),
    "Thawing Ray": _dao_eff(
        "kim_o",
        "+12% status resistance.",
        [{"id": "eff:Thawing Ray", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Dawn Ward": _dao_eff(
        "kim_o",
        "+10% all resistances.",
        [{"id": "eff:Dawn Ward", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Golden Crow Scorch": _dao_eff(
        "kim_o",
        "Your attacks gain +15% resistance penetration and deal +15% more damage against foes bearing Fire debuffs.",
        [
            {"id": "eff:Golden Crow Scorch pen", "on": "always", "do": [{"mod": {"pen": 15}}]},
            {"id": "eff:Golden Crow Scorch dmg", "on": "always",
             "if": [{"read": "foe.debuff.fire", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
    ),
    "Furnace Wing": _dao_eff(
        "kim_o",
        "+12% stack effect.",
        [{"id": "eff:Furnace Wing", "on": "always", "do": [{"mod": {"stack_more": 12}}]}],
    ),
    "Sun-Flare Tip": _dao_eff(
        "kim_o",
        "+10% resistance penetration.",
        [{"id": "eff:Sun-Flare Tip", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Tri-Solar Orbit": _dao_eff(
        "kim_o",
        "When you land a critical strike, your companion gains +22% speed and +15% power for 4 s (once per 2 s).",
        [{"id": "eff:Tri-Solar Orbit", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"companion_speed": 22, "companion_power": 15, "for": 4}}]}],
    ),
    "Swift Corona": _dao_eff(
        "kim_o",
        "+10% companion speed.",
        [{"id": "eff:Swift Corona", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Bright Talon": _dao_eff(
        "kim_o",
        "+6% crit chance.",
        [{"id": "eff:Bright Talon", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Rising Sun Covenant": _dao_eff(
        "kim_o",
        "At fight start, gain 2 Fire buff stacks and +18% companion power for 6 s.",
        [{"id": "eff:Rising Sun Covenant", "on": "fight_start",
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 2}},
                 {"mod": {"companion_power": 18, "for": 6}}]}],
    ),
    "Sunlit Meridian": _dao_eff(
        "kim_o",
        "+10% attack.",
        [{"id": "eff:Sunlit Meridian", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Solar Tempering": _world_eff(
        "kim_o",
        "+10% refining success.",
        "refining",
    ),
    "Ten Suns Scorch the Sky": _dao_eff(
        "kim_o",
        "Each Fire buff stack grants +7% companion power (up to 6 stacks); every art you fire applies 2 Fire debuff stacks; evade is reduced by 15%.",
        [
            {"id": "eff:Ten Suns Scorch the Sky scale", "on": "always",
             "scale": {"read": "own.buff.fire", "per": 1, "cap": 6},
             "do": [{"mod": {"companion_power": 7}}]},
            {"id": "eff:Ten Suns Scorch the Sky art", "on": "art_fired",
             "do": [{"stacks": {"side": "foe", "kind": "debuff", "el": "fire", "n": 2}}]},
            {"id": "eff:Ten Suns Scorch the Sky close", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Purifying Noon-Sun Flame": _dao_eff(
        "kim_o",
        "Cleanse 2 debuffs at fight start and 1 debuff on critical hit (once per 2 s); gain +25% status resistance; max linh lực is reduced by 12%.",
        [
            {"id": "eff:Purifying Noon-Sun Flame start", "on": "fight_start",
             "do": [{"cleanse": {"count": 2}}]},
            {"id": "eff:Purifying Noon-Sun Flame crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"cleanse": {"count": 1}}]},
            {"id": "eff:Purifying Noon-Sun Flame mod", "on": "always",
             "do": [{"mod": {"status_resist": 25, "L5": -12}}]},
        ],
    ),
    "Ashes of the Golden Crow": _dao_eff(
        "kim_o",
        "+25% resistance penetration and +25% companion power; hits against foes with 3 or more Fire debuffs deal +20% damage; defense is reduced by 15%.",
        [
            {"id": "eff:Ashes of the Golden Crow mod", "on": "always",
             "do": [{"mod": {"pen": 25, "companion_power": 25, "L2": -15}}]},
            {"id": "eff:Ashes of the Golden Crow fire", "on": "always",
             "if": [{"read": "foe.debuff.fire", "op": ">=", "value": 3}],
             "do": [{"mod": {"dmg_more": 20}}]},
        ],
    ),

    # === 234. ngoc_tho ===
    "Jade Mortar Brew": _dao_eff(
        "ngoc_tho",
        "Every 4 pulses, restore 4% max health and 4% max linh lực.",
        [{"id": "eff:Jade Mortar Brew", "on": "pulse", "limit": {"every_n_pulses": 4},
          "do": [{"heal": {"target": "own", "pct_max_hp": 0.04}},
                 {"gain_qi": {"pct_max_qi": 0.04}}]}],
    ),
    "Dewdrop Sip": _dao_eff(
        "ngoc_tho",
        "+12% healing.",
        [{"id": "eff:Dewdrop Sip", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Moon-Pestle Rhythm": _dao_eff(
        "ngoc_tho",
        "+10% companion speed.",
        [{"id": "eff:Moon-Pestle Rhythm", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Moon-Shadow Burrow": _dao_eff(
        "ngoc_tho",
        "When you evade an attack, restore 3% max health and gain +10% evade for 3 s (once per 2 s).",
        [{"id": "eff:Moon-Shadow Burrow", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"heal": {"target": "own", "pct_max_hp": 0.03}},
                 {"mod": {"evade": 10, "for": 3}}]}],
    ),
    "Silver Whisker": _dao_eff(
        "ngoc_tho",
        "+7% evade.",
        [{"id": "eff:Silver Whisker", "on": "always", "do": [{"mod": {"evade": 7}}]}],
    ),
    "Soft Coat": _dao_eff(
        "ngoc_tho",
        "+12% companion health.",
        [{"id": "eff:Soft Coat", "on": "always", "do": [{"mod": {"companion_sink": 12}}]}],
    ),
    "Elixir Vapor": _dao_eff(
        "ngoc_tho",
        "At fight start, gain +25% health regeneration and +25% linh lực regeneration for 10 s.",
        [{"id": "eff:Elixir Vapor", "on": "fight_start",
          "do": [{"mod": {"hregen": 25, "regen": 25, "for": 10}}]}],
    ),
    "Fragrant Mortar": _world_eff(
        "ngoc_tho",
        "+12% alchemy success.",
        "alchemy",
    ),
    "Spirit Dew": _world_eff(
        "ngoc_tho",
        "+12% herb growth.",
        "herb_field",
    ),
    "Lunar Dew Cleanse": _dao_eff(
        "ngoc_tho",
        "Every 5 pulses, cleanse 1 debuff and gain an 8% max health shield for 4 s.",
        [{"id": "eff:Lunar Dew Cleanse", "on": "pulse", "limit": {"every_n_pulses": 5},
          "do": [{"cleanse": {"count": 1}},
                 {"shield": {"target": "own", "pct_max_hp": 0.08}}]}],
    ),
    "Cool Calm": _dao_eff(
        "ngoc_tho",
        "+10% healing taken.",
        [{"id": "eff:Cool Calm", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Frost-Jade Fur": _dao_eff(
        "ngoc_tho",
        "+8% status resistance.",
        [{"id": "eff:Frost-Jade Fur", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Moonlight Decoy": _dao_eff(
        "ngoc_tho",
        "When you drop below 50% health, spawn a decoy absorbing 1 hit and restore 10% max linh lực (once per 12 s).",
        [{"id": "eff:Moonlight Decoy", "on": "wounded", "limit": {"cooldown": 12.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
          "do": [{"decoy": {"hits": 1}},
                 {"gain_qi": {"pct_max_qi": 0.10}}]}],
    ),
    "Quiet Hop": _dao_eff(
        "ngoc_tho",
        "+10% linh lực regeneration.",
        [{"id": "eff:Quiet Hop", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Gentle Pulse": _dao_eff(
        "ngoc_tho",
        "+10% health regeneration.",
        [{"id": "eff:Gentle Pulse", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Immortal Elixir of the Moon Hare": _dao_eff(
        "ngoc_tho",
        "Every 3 pulses, restore 5% max health and 5% max linh lực; +20% healing power; attack is reduced by 15%.",
        [
            {"id": "eff:Immortal Elixir of the Moon Hare pulse", "on": "pulse", "limit": {"every_n_pulses": 3},
             "do": [{"heal": {"target": "own", "pct_max_hp": 0.05}},
                    {"gain_qi": {"pct_max_qi": 0.05}}]},
            {"id": "eff:Immortal Elixir of the Moon Hare mod", "on": "always",
             "do": [{"mod": {"healing": 20, "L1": -15}}]},
        ],
    ),
    "Untraceable Lunar Leap": _dao_eff(
        "ngoc_tho",
        "+20% evade and +20% companion speed; evading an attack restores 6% max linh lực (once per 1.5 s); defense is reduced by 15%.",
        [
            {"id": "eff:Untraceable Lunar Leap mod", "on": "always",
             "do": [{"mod": {"evade": 20, "companion_speed": 20, "L2": -15}}]},
            {"id": "eff:Untraceable Lunar Leap evade", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"pct_max_qi": 0.06}}]},
        ],
    ),
    "Endless Jade Mortar": _dao_eff(
        "ngoc_tho",
        "Whenever you heal, gain a 6% max health shield (once per 2 s); +25% status resistance; crit chance is reduced by 15%.",
        [
            {"id": "eff:Endless Jade Mortar heal", "on": "heal_restored", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"target": "own", "pct_max_hp": 0.06}}]},
            {"id": "eff:Endless Jade Mortar mod", "on": "always",
             "do": [{"mod": {"status_resist": 25, "crit": -15}}]},
        ],
    ),

    # === 235. van_chu ===
    "Luminous Essay": _dao_eff(
        "van_chu",
        "At fight start, cleanse 2 debuffs and gain +18% status resistance for 8 s.",
        [{"id": "eff:Luminous Essay", "on": "fight_start",
          "do": [{"cleanse": {"count": 2}},
                 {"mod": {"status_resist": 18, "for": 8}}]}],
    ),
    "Clear Mind": _world_eff(
        "van_chu",
        "+15% tâm ma resistance.",
        "tam_ma",
    ),
    "Scholar's Poise": _dao_eff(
        "van_chu",
        "+10% status resistance.",
        [{"id": "eff:Scholar's Poise", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Ink-Light Refutation": _dao_eff(
        "van_chu",
        "When you fire an art, strip 1 buff from the foe and apply 1 Exposed stack for 4 s (once per 2.5 s).",
        [{"id": "eff:Ink-Light Refutation", "on": "art_fired", "limit": {"cooldown": 2.5},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 4}}]}],
    ),
    "Swift Brush": _dao_eff(
        "van_chu",
        "+10% art speed.",
        [{"id": "eff:Swift Brush", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Keen Gloss": _dao_eff(
        "van_chu",
        "+10% resistance penetration.",
        [{"id": "eff:Keen Gloss", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Word of Rectification": _dao_eff(
        "van_chu",
        "When the foe fires an art, apply 1 Qi Disruption stack for 4 s (once per 3 s).",
        [{"id": "eff:Word of Rectification", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "qi_disruption", "stacks": 1, "dur": 4}}]}],
    ),
    "Measured Verse": _dao_eff(
        "van_chu",
        "-10% art cost.",
        [{"id": "eff:Measured Verse", "on": "always", "do": [{"mod": {"cost_red": 0.10}}]}],
    ),
    "Lucid Margin": _dao_eff(
        "van_chu",
        "+10% accuracy.",
        [{"id": "eff:Lucid Margin", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Living Chapter": _dao_eff(
        "van_chu",
        "Every 4 pulses, gain +12% art speed and +10% damage for 4 s.",
        [{"id": "eff:Living Chapter", "on": "pulse", "limit": {"every_n_pulses": 4},
          "do": [{"mod": {"art_speed": 12, "dmg_more": 10, "for": 4}}]}],
    ),
    "Wide Reading": _world_eff(
        "van_chu",
        "+6% cultivation speed.",
        "cultivation",
    ),
    "Calm Calligraphy": _dao_eff(
        "van_chu",
        "+10% max linh lực.",
        [{"id": "eff:Calm Calligraphy", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Radiant Canon": _dao_eff(
        "van_chu",
        "Every 2 arts you fire, gain +18% soul resistance and +15% damage for 5 s.",
        [
            {"id": "eff:Radiant Canon cnt", "on": "art_fired",
             "do": [{"counter": {"id": "van_chu_canon_cnt", "add": 1}}]},
            {"id": "eff:Radiant Canon proc", "on": "art_fired",
             "if": [{"read": "own.counter.van_chu_canon_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "van_chu_canon_cnt", "set": 0}},
                    {"mod": {"soul_res": 18, "dmg_more": 15, "for": 5}}]},
        ],
        counters=[{"id": "van_chu_canon_cnt", "cap": 2}],
    ),
    "Pure Ink": _dao_eff(
        "van_chu",
        "+10% soul resistance.",
        [{"id": "eff:Pure Ink", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Bright Lamp": _dao_eff(
        "van_chu",
        "+10% thần thức.",
        [{"id": "eff:Bright Lamp", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Ode of Unstained Righteousness": _dao_eff(
        "van_chu",
        "Cleanse 1 debuff every 3 pulses; +35% status resistance and +20% damage against debuffed foes; evade is reduced by 15%.",
        [
            {"id": "eff:Ode of Unstained Righteousness cleanse", "on": "pulse", "limit": {"every_n_pulses": 3},
             "do": [{"cleanse": {"count": 1}}]},
            {"id": "eff:Ode of Unstained Righteousness mod", "on": "always",
             "do": [{"mod": {"status_resist": 35, "evade": -15}}]},
            {"id": "eff:Ode of Unstained Righteousness debuffed", "on": "always",
             "if": [{"read": "foe.distinct_statuses", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 20}}]},
        ],
    ),
    "One Word Shatters Falsehood": _dao_eff(
        "van_chu",
        "When you fire an art, strip 2 buffs from the foe and apply 1 Silence stack for 2 s (once per 4 s); basic speed is reduced by 12%.",
        [
            {"id": "eff:One Word Shatters Falsehood art", "on": "art_fired", "limit": {"cooldown": 4.0},
             "do": [{"strip": {"target": "foe", "kind": "buff", "n": 2}},
                    {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}]},
            {"id": "eff:One Word Shatters Falsehood close", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),
    "Ten-Thousand-Scroll Illumination": _dao_eff(
        "van_chu",
        "+25% art speed and -15% art cost; every art you fire restores 4% max linh lực; max health is reduced by 15%.",
        [
            {"id": "eff:Ten-Thousand-Scroll Illumination mod", "on": "always",
             "do": [{"mod": {"art_speed": 25, "cost_red": 0.15, "L4": -15}}]},
            {"id": "eff:Ten-Thousand-Scroll Illumination art", "on": "art_fired",
             "do": [{"gain_qi": {"pct_max_qi": 0.04}}]},
        ],
    ),

    # === 236. lu_ban ===
    "Clockwork Snare": _dao_eff(
        "lu_ban",
        "Whenever a foe fires an art, snap back with a counter hit (c_trig 0.45) and apply 1 Snared stack for 3 s (once per 2.5 s).",
        [{"id": "eff:Clockwork Snare", "on": "foe_art_fired", "limit": {"cooldown": 2.5},
          "do": [{"free_hit": {"c_trig": 0.45}},
                 {"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]}],
    ),
    "Coiled Spring": _dao_eff(
        "lu_ban",
        "+10% attack.",
        [{"id": "eff:Coiled Spring", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Brass Pin Tip": _dao_eff(
        "lu_ban",
        "+10% pierce.",
        [{"id": "eff:Brass Pin Tip", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Escapement Gear": _dao_eff(
        "lu_ban",
        "Every 3 pulses, gain 1 Metal buff stack and +12% art speed for 4 s.",
        [{"id": "eff:Escapement Gear", "on": "pulse", "limit": {"every_n_pulses": 3},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "metal", "n": 1}},
                 {"mod": {"art_speed": 12, "for": 4}}]}],
    ),
    "Oiled Cog": _dao_eff(
        "lu_ban",
        "+10% art speed.",
        [{"id": "eff:Oiled Cog", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Ratchet Tooth": _dao_eff(
        "lu_ban",
        "+12% crit damage.",
        [{"id": "eff:Ratchet Tooth", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Overwind Backlash": _dao_eff(
        "lu_ban",
        "Whenever a foe pays extra cost or fires an art, burn 5% of their current linh lực and deal counter damage (once per 3 s).",
        [
            {"id": "eff:Overwind Backlash cost", "on": "foe_cost_extra", "limit": {"cooldown": 3.0},
             "do": [{"burn_qi": {"pct_cur_qi": 0.05}},
                    {"free_hit": {"c_trig": 0.35}}]},
            {"id": "eff:Overwind Backlash art", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
             "do": [{"burn_qi": {"pct_cur_qi": 0.05}},
                    {"free_hit": {"c_trig": 0.35}}]},
        ],
    ),
    "Tension Wire": _dao_eff(
        "lu_ban",
        "+12% defense.",
        [{"id": "eff:Tension Wire", "on": "always", "do": [{"mod": {"L2": 12}}]}],
    ),
    "Hair-Trigger": _dao_eff(
        "lu_ban",
        "+10% accuracy.",
        [{"id": "eff:Hair-Trigger", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Automaton Bulwark": _dao_eff(
        "lu_ban",
        "At fight start, gain a 14% max health shield and +15% block rating for 8 s.",
        [{"id": "eff:Automaton Bulwark", "on": "fight_start",
          "do": [{"shield": {"target": "own", "pct_max_hp": 0.14}},
                 {"mod": {"block": 15, "for": 8}}]}],
    ),
    "Master Joinery": _world_eff(
        "lu_ban",
        "+12% refining success.",
        "refining",
    ),
    "Blueprint Precision": _world_eff(
        "lu_ban",
        "+12% formation power.",
        "formation_prep",
    ),
    "Repeating Crossbow Rack": _dao_eff(
        "lu_ban",
        "Every 2 arts you fire, loose a free mechanical bolt (c_trig 0.40, once per 2 s).",
        [
            {"id": "eff:Repeating Crossbow Rack cnt", "on": "art_fired",
             "do": [{"counter": {"id": "lu_ban_rack_cnt", "add": 1}}]},
            {"id": "eff:Repeating Crossbow Rack proc", "on": "art_fired", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.lu_ban_rack_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "lu_ban_rack_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.40}}]},
        ],
        counters=[{"id": "lu_ban_rack_cnt", "cap": 2}],
    ),
    "Balanced Axle": _dao_eff(
        "lu_ban",
        "+10% block rating.",
        [{"id": "eff:Balanced Axle", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Steel Ratchet": _dao_eff(
        "lu_ban",
        "+10% all resistances.",
        [{"id": "eff:Steel Ratchet", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Heaven-Earth Spring-Trap": _dao_eff(
        "lu_ban",
        "Whenever a foe fires an art, fire a heavy counter (c_trig 0.65) and apply 1 Paralytic stack for 2 s (once per 2 s); evade is reduced by 15%.",
        [
            {"id": "eff:Heaven-Earth Spring-Trap art", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.65}},
                    {"status": {"target": "foe", "id": "paralytic", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Heaven-Earth Spring-Trap close", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Qi-Overspend Detonator": _dao_eff(
        "lu_ban",
        "Whenever a foe fires an art, apply 1 Leaking Ward stack and 1 Qi Disruption stack (once per 2.5 s); +20% pierce; healing received is reduced by 12%.",
        [
            {"id": "eff:Qi-Overspend Detonator art", "on": "foe_art_fired", "limit": {"cooldown": 2.5},
             "do": [{"status": {"target": "foe", "id": "leaking_ward", "stacks": 1, "dur": 4}},
                    {"status": {"target": "foe", "id": "qi_disruption", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Qi-Overspend Detonator mod", "on": "always",
             "do": [{"mod": {"pierce": 20, "heal_taken": -12}}]},
        ],
    ),
    "Perpetual Celestial Automaton": _dao_eff(
        "lu_ban",
        "+20% art speed and +25% defense; every 4 pulses trigger a free mechanical bolt (c_trig 0.35); basic speed is reduced by 15%.",
        [
            {"id": "eff:Perpetual Celestial Automaton mod", "on": "always",
             "do": [{"mod": {"art_speed": 20, "L2": 25, "basic_speed": -15}}]},
            {"id": "eff:Perpetual Celestial Automaton pulse", "on": "pulse", "limit": {"every_n_pulses": 4},
             "do": [{"free_hit": {"c_trig": 0.35}}]},
        ],
    ),

    # === 237. phung_hoa ===
    "Dazzling Spark": _dao_eff(
        "phung_hoa",
        "Every 2 arts you fire, apply 1 Blinded stack to the foe for 3 s and gain +12% crit chance for 4 s (once per 2 s).",
        [
            {"id": "eff:Dazzling Spark cnt", "on": "art_fired",
             "do": [{"counter": {"id": "phung_hoa_spark_cnt", "add": 1}}]},
            {"id": "eff:Dazzling Spark proc", "on": "art_fired", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.phung_hoa_spark_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "phung_hoa_spark_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}},
                    {"mod": {"crit": 12, "for": 4}}]},
        ],
        counters=[{"id": "phung_hoa_spark_cnt", "cap": 2}],
    ),
    "Powder Grain": _dao_eff(
        "phung_hoa",
        "+6% crit chance.",
        [{"id": "eff:Powder Grain", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Bright Fuse": _dao_eff(
        "phung_hoa",
        "+10% art speed.",
        [{"id": "eff:Bright Fuse", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Sky-Lantern Burst": _dao_eff(
        "phung_hoa",
        "When you land a critical strike, deal +20% damage and apply 1 Fire debuff stack to the foe (once per 1.5 s).",
        [{"id": "eff:Sky-Lantern Burst", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"mod": {"dmg_more": 20, "for": 2}},
                 {"stacks": {"side": "foe", "kind": "debuff", "el": "fire", "n": 1}}]}],
    ),
    "Flashbang Core": _dao_eff(
        "phung_hoa",
        "+15% crit damage.",
        [{"id": "eff:Flashbang Core", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Crackling Ember": _dao_eff(
        "phung_hoa",
        "+12% stack effect.",
        [{"id": "eff:Crackling Ember", "on": "always", "do": [{"mod": {"stack_more": 12}}]}],
    ),
    "Delayed Star-Shell": _dao_eff(
        "phung_hoa",
        "When you fire an art, plant a 2 s fuse timer that detonates for a free flash hit (c_trig 0.45, once per 3 s).",
        [{"id": "eff:Delayed Star-Shell", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"timer": {"id": "phung_hoa_fuse", "dur": 2.0,
                            "then": [{"free_hit": {"c_trig": 0.45}}]}}]}],
    ),
    "Quick Fuse": _dao_eff(
        "phung_hoa",
        "+10% stack duration.",
        [{"id": "eff:Quick Fuse", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Scorched Trail": _dao_eff(
        "phung_hoa",
        "+10% resistance penetration.",
        [{"id": "eff:Scorched Trail", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Festival Smoke Screen": _dao_eff(
        "phung_hoa",
        "At fight start, apply 1 Blinded stack to the foe and gain +15% evade for 6 s.",
        [{"id": "eff:Festival Smoke Screen", "on": "fight_start",
          "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 4}},
                 {"mod": {"evade": 15, "for": 6}}]}],
    ),
    "Glare Veil": _dao_eff(
        "phung_hoa",
        "+6% evade.",
        [{"id": "eff:Glare Veil", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Sharp Sight": _dao_eff(
        "phung_hoa",
        "+10% accuracy.",
        [{"id": "eff:Sharp Sight", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Thousand-Spark Salvo": _dao_eff(
        "phung_hoa",
        "Every 4 hits you land grant +15% attack and +15% crit damage for 4 s.",
        [
            {"id": "eff:Thousand-Spark Salvo cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "phung_hoa_salvo_cnt", "add": 1}}]},
            {"id": "eff:Thousand-Spark Salvo proc", "on": "hit_landed",
             "if": [{"read": "own.counter.phung_hoa_salvo_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "phung_hoa_salvo_cnt", "set": 0}},
                    {"mod": {"L1": 15, "crit_mult": 15, "for": 4}}]},
        ],
        counters=[{"id": "phung_hoa_salvo_cnt", "cap": 4}],
    ),
    "Crimson Powder": _dao_eff(
        "phung_hoa",
        "+10% attack.",
        [{"id": "eff:Crimson Powder", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Festive Craft": _world_eff(
        "phung_hoa",
        "+10% talisman power.",
        "talisman_craft",
    ),
    "Ten-Thousand-Lantern Flash": _dao_eff(
        "phung_hoa",
        "Deal +25% damage to Blinded foes; your critical hits apply 1 Blinded stack (once per 2 s); defense is reduced by 15%.",
        [
            {"id": "eff:Ten-Thousand-Lantern Flash blind", "on": "always",
             "if": [{"read": "foe.status.blinded", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 25}}]},
            {"id": "eff:Ten-Thousand-Lantern Flash crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Ten-Thousand-Lantern Flash close", "on": "always",
             "do": [{"mod": {"L2": -15}}]},
        ],
    ),
    "Crimson Starfire Supernova": _dao_eff(
        "phung_hoa",
        "+25% crit chance and +35% crit damage; art linh lực cost is increased by 15%.",
        [{"id": "eff:Crimson Starfire Supernova", "on": "always",
          "do": [{"mod": {"crit": 25, "crit_mult": 35, "cost_red": -0.15}}]}],
    ),
    "Chain-Fuse Sky Barrage": _dao_eff(
        "phung_hoa",
        "Every art triggers a 1.5 s fuse detonation (c_trig 0.55, once per 2 s) and applies 1 Fire debuff stack; max health is reduced by 12%.",
        [
            {"id": "eff:Chain-Fuse Sky Barrage art", "on": "art_fired", "limit": {"cooldown": 2.0},
             "do": [{"timer": {"id": "phung_hoa_chain_fuse", "dur": 1.5,
                               "then": [{"free_hit": {"c_trig": 0.55}},
                                        {"stacks": {"side": "foe", "kind": "debuff", "el": "fire", "n": 1}}]}}]},
            {"id": "eff:Chain-Fuse Sky Barrage close", "on": "always",
             "do": [{"mod": {"L4": -12}}]},
        ],
    ),

    # === 238. duong_cam ===
    "Tuning the Twenty-Five Strings": _dao_eff(
        "duong_cam",
        "Every 4 pulses, gain +14% art speed and +10% basic speed for 4 s.",
        [{"id": "eff:Tuning the Twenty-Five Strings", "on": "pulse", "limit": {"every_n_pulses": 4},
          "do": [{"mod": {"art_speed": 14, "basic_speed": 10, "for": 4}}]}],
    ),
    "Clear Plucked Note": _dao_eff(
        "duong_cam",
        "+10% art speed.",
        [{"id": "eff:Clear Plucked Note", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Steady Tempo": _dao_eff(
        "duong_cam",
        "+8% basic speed.",
        [{"id": "eff:Steady Tempo", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Discord-Purging Aria": _dao_eff(
        "duong_cam",
        "When you fire an art, cleanse 1 debuff from yourself and gain +10% status resistance for 4 s (once per 2.5 s).",
        [{"id": "eff:Discord-Purging Aria", "on": "art_fired", "limit": {"cooldown": 2.5},
          "do": [{"cleanse": {"count": 1}},
                 {"mod": {"status_resist": 10, "for": 4}}]}],
    ),
    "Pure Resonance": _dao_eff(
        "duong_cam",
        "+12% status resistance.",
        [{"id": "eff:Pure Resonance", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Calm String": _dao_eff(
        "duong_cam",
        "+12% timer resistance.",
        [{"id": "eff:Calm String", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Deep-String Resonance": _dao_eff(
        "duong_cam",
        "+20% soul resistance; when you take a soul hit, restore 4% max linh lực (once per 2 s).",
        [
            {"id": "eff:Deep-String Resonance mod", "on": "always",
             "do": [{"mod": {"soul_res": 20}}]},
            {"id": "eff:Deep-String Resonance hit", "on": "soul_taken", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"pct_max_qi": 0.04}}]},
        ],
    ),
    "Iron Bridge": _dao_eff(
        "duong_cam",
        "+12% soul resistance.",
        [{"id": "eff:Iron Bridge", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Zither-Calm Mind": _world_eff(
        "duong_cam",
        "+12% tâm ma resistance.",
        "tam_ma",
    ),
    "Mountain-Stream Cadence": _dao_eff(
        "duong_cam",
        "Every 5 pulses, restore 4% max health and 5% max linh lực.",
        [{"id": "eff:Mountain-Stream Cadence", "on": "pulse", "limit": {"every_n_pulses": 5},
          "do": [{"heal": {"target": "own", "pct_max_hp": 0.04}},
                 {"gain_qi": {"pct_max_qi": 0.05}}]}],
    ),
    "Soothing Echo": _dao_eff(
        "duong_cam",
        "+12% healing.",
        [{"id": "eff:Soothing Echo", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Sustained Harmonics": _dao_eff(
        "duong_cam",
        "+12% linh lực regeneration.",
        [{"id": "eff:Sustained Harmonics", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Harmonic Convergence": _dao_eff(
        "duong_cam",
        "Every 2 arts you fire, apply 1 Slowed Time stack to the foe for 3 s and gain +12% damage for 4 s (once per 3 s).",
        [
            {"id": "eff:Harmonic Convergence cnt", "on": "art_fired",
             "do": [{"counter": {"id": "duong_cam_harm_cnt", "add": 1}}]},
            {"id": "eff:Harmonic Convergence proc", "on": "art_fired", "limit": {"cooldown": 3.0},
             "if": [{"read": "own.counter.duong_cam_harm_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "duong_cam_harm_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}},
                    {"mod": {"dmg_more": 12, "for": 4}}]},
        ],
        counters=[{"id": "duong_cam_harm_cnt", "cap": 2}],
    ),
    "Resonant Wood": _dao_eff(
        "duong_cam",
        "+10% defense.",
        [{"id": "eff:Resonant Wood", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Poised Fingers": _dao_eff(
        "duong_cam",
        "+10% max linh lực.",
        [{"id": "eff:Poised Fingers", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Five-Tone Grand Symphony": _dao_eff(
        "duong_cam",
        "+25% art speed and +18% basic speed; every 3rd art fires an echo note (c_trig 0.45); pierce is reduced by 15%.",
        [
            {"id": "eff:Five-Tone Grand Symphony mod", "on": "always",
             "do": [{"mod": {"art_speed": 25, "basic_speed": 18, "pierce": -15}}]},
            {"id": "eff:Five-Tone Grand Symphony cnt", "on": "art_fired",
             "do": [{"counter": {"id": "duong_cam_symph_cnt", "add": 1}}]},
            {"id": "eff:Five-Tone Grand Symphony proc", "on": "art_fired",
             "if": [{"read": "own.counter.duong_cam_symph_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "duong_cam_symph_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45}}]},
        ],
        counters=[{"id": "duong_cam_symph_cnt", "cap": 3}],
    ),
    "Untainted Heaven-Earth Zither": _dao_eff(
        "duong_cam",
        "Cleanse 1 debuff every 3 pulses; +30% status resistance and +30% timer resistance; attack is reduced by 15%.",
        [
            {"id": "eff:Untainted Heaven-Earth Zither cleanse", "on": "pulse", "limit": {"every_n_pulses": 3},
             "do": [{"cleanse": {"count": 1}}]},
            {"id": "eff:Untainted Heaven-Earth Zither mod", "on": "always",
             "do": [{"mod": {"status_resist": 30, "timer_resist": 30, "L1": -15}}]},
        ],
    ),
    "Twenty-Five Strings Sever Discord": _dao_eff(
        "duong_cam",
        "When you fire an art, strip 1 buff from the foe and apply 1 Slowed Time stack (once per 3 s); +20% soul resistance; max health is reduced by 12%.",
        [
            {"id": "eff:Twenty-Five Strings Sever Discord art", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Twenty-Five Strings Sever Discord mod", "on": "always",
             "do": [{"mod": {"soul_res": 20, "L4": -12}}]},
        ],
    ),
}


# ------------------------------------------------------------------
# L10n Tables (VI & EN)
# ------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "giao_long": {
        "name": "Giao Đạo",
        "title": "Thủy Giao Nghịch Lân",
        "gloss": "Đạo của Thủy Giao",
        "summary": "Linh thú thủy giao vảy nước cuộn trào, càng thương tổn càng hung mãnh và dồn ép chìm đắm.",
    },
    "linh_vuu": {
        "name": "Linh Viên Đạo",
        "title": "Vân Viên Tiếp Kích",
        "gloss": "Đạo của Linh Viên",
        "summary": "Linh viên khéo léo tựa mây, né tránh lanh lẹ rồi tung liên hoàn tiếp kích nặng tựa đá vỡ.",
    },
    "kim_o": {
        "name": "Kim Ô Đạo",
        "title": "Tam Túc Nhật Luân",
        "gloss": "Đạo của Kim Ô",
        "summary": "Thần điểu ba chân rực cháy dương quang, thiêu đốt tầng hỏa và làm tan chảy âm hàn bất lợi.",
    },
    "ngoc_tho": {
        "name": "Ngọc Thố Đạo",
        "title": "Quảng Hàn Đảo Dược",
        "gloss": "Đạo của Ngọc Thố",
        "summary": "Thỏ ngọc giã thuốc dưới trăng, thoắt ẩn thoắt hiện, liên tục nhỏ giọt hồi sinh và dưỡng linh lực.",
    },
    "van_chu": {
        "name": "Văn Đạo",
        "title": "Hạo Nhiên Văn Khí",
        "gloss": "Đạo của Văn Chương",
        "summary": "Văn khí chính trực sáng tỏ, xua tan tâm ma, lột bỏ ngụy trang và làm nghẽn mạch kẻ gian trá.",
    },
    "lu_ban": {
        "name": "Cơ Quan Đạo",
        "title": "Thiên Cơ Xuân Tỏa",
        "gloss": "Đạo của Cơ Quan",
        "summary": "Bánh răng và lẫy lò xo tinh xảo bật ngược phản đòn mỗi khi địch thi triển pháp quyết hay hao phí linh lực.",
    },
    "phung_hoa": {
        "name": "Pháo Hỏa Đạo",
        "title": "Tinh Hỏa Loạn Tráo",
        "gloss": "Đạo của Pháo Hỏa",
        "summary": "Tia lửa lễ hội chói lòa và ngòi nổ hẹn giờ bùng phát thành những đợt bạo kích rực sáng.",
    },
    "duong_cam": {
        "name": "Cổ Sắt Đạo",
        "title": "Nhị Thập Ngũ Huyền",
        "gloss": "Đạo của Đàn Cổ Sắt",
        "summary": "Hai mươi lăm dây đàn cộng hưởng điều chỉnh nhịp độ chiến đấu, thanh tẩy tạp âm và ổn định thần hồn.",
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
    # giao_long
    "Abyssal Scale Surge": {"name": "Thủy Lân Hộ Thân", "summary": "Khi khí huyết dưới 60%, tăng 22% sức mạnh linh thú và 15% toàn bộ kháng tính."},
    "River Hide": {"name": "Giáp Sông Sâu", "summary": "Tăng 10% khí huyết linh thú."},
    "Deep-Current Shell": {"name": "Vảy Lạnh", "summary": "Tăng 8% toàn bộ kháng tính."},
    "Tidal Coil": {"name": "Giao Long Triều Cuộn", "summary": "Mỗi đòn đánh thứ 3 gây 1 tầng Ngạt Nước trong 4 giây (tối đa mỗi 1,5 giây) và tăng 10% tốc độ linh thú trong 4 giây."},
    "Undertow Fang": {"name": "Nanh Ngầm", "summary": "Tăng 10% sức mạnh linh thú."},
    "Riverbed Stalk": {"name": "Rình Đáy Sông", "summary": "Tăng 8% tốc độ linh thú."},
    "Wrath of the Reverse Scale": {"name": "Nghịch Lân Bạo Nộ", "summary": "Khi chịu đòn lúc khí huyết dưới 50%, tăng 18% sát thương và 18% sức mạnh linh thú trong 5 giây (tối đa mỗi 4 giây)."},
    "Bloodied Surge": {"name": "Huyết Kích", "summary": "Tăng 12% sát thương khi khí huyết dưới 50%."},
    "Scalding Vein": {"name": "Mạch Nóng", "summary": "Tăng 10% công kích."},
    "Floodgate Roar": {"name": "Hô Triều Phá Đê", "summary": "Khi thi triển pháp quyết, gây 1 tầng bất lợi Thủy lên địch và nhận 1 tầng tăng cường Thủy (tối đa mỗi 2,5 giây)."},
    "Drenched Scales": {"name": "Vảy Đẫm Nước", "summary": "Tăng 12% hiệu lực tầng."},
    "Monsoon Breath": {"name": "Hơi Mưa Bão", "summary": "Tăng 10% thời gian duy trì tầng."},
    "River Sovereign's Pact": {"name": "Hà Bá Giao Minh", "summary": "Khi khai chiến, nhận hộ thuẫn bằng 12% khí huyết tối đa và tăng 15% sức mạnh linh thú trong 8 giây."},
    "Beast Kinship": {"name": "Linh Thú Giao Cảm", "summary": "Tăng 15% tỷ lệ thuần hóa linh thú."},
    "Storm-Swollen Heart": {"name": "Bão Tâm", "summary": "Tăng 8% khí huyết tối đa."},
    "Flood Dragon Breaks the Dam": {"name": "Giao Long Phá Đê", "summary": "Khi khí huyết dưới 45%, tăng 40% sức mạnh linh thú và 25% tốc độ linh thú; giảm 20% hồi phục nhận vào."},
    "Crimson Reverse Scale": {"name": "Xích Huyết Nghịch Lân", "summary": "Mỗi khi bị trọng thương, tung 1 đòn phản kích miễn phí và gây 1 tầng Ngạt Nước (tối đa mỗi 1,2 giây); giảm 12% toàn bộ kháng tính."},
    "Ancestral River Transformation": {"name": "Cổ Hà Hóa Long", "summary": "Mỗi tầng tăng cường Thủy tăng 6% sức mạnh linh thú (tối đa 6 tầng) và tăng 15% xuyên kháng; giảm 25% tỷ lệ thoát thân."},

    # linh_vuu
    "Mist-Branch Vault": {"name": "Vân Chi Phi Dược", "summary": "Khi né tránh thành công, linh thú tăng 25% tốc độ trong 4 giây và bản thân tăng 10% tỷ lệ bạo kích trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Agile Tail": {"name": "Đuôi Linh Hoạt", "summary": "Tăng 6% né tránh."},
    "Wind-Bough Pace": {"name": "Bước Cành Gió", "summary": "Tăng 10% tốc độ linh thú."},
    "Cloud-Ape Echo": {"name": "Vân Viên Hồi Âm", "summary": "Mỗi 3 đòn đánh trúng kích hoạt 1 đòn tiếp kích nặng từ linh thú (tối đa mỗi 1,5 giây)."},
    "Quick Paw": {"name": "Trảo Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Twin Shadow Blow": {"name": "Song Ảnh Kích", "summary": "Tăng 10% sức mạnh linh thú."},
    "Stone-Splitting Fist": {"name": "Toái Thạch Linh Quyền", "summary": "Đòn bạo kích gây 1 tầng Phá Giáp trong 4 giây (tối đa mỗi 1,5 giây) và tăng 15% sức mạnh linh thú trong 4 giây."},
    "Iron Knuckle": {"name": "Khớp Sắt", "summary": "Tăng 15% sát thương bạo kích."},
    "Granite Grip": {"name": "Tay Đá Hoa", "summary": "Tăng 10% công kích."},
    "Apex Canopy Cry": {"name": "Đỉnh Vân Trường Khiếu", "summary": "Khi khai chiến và mỗi 6 nhịp, tăng 12% tốc độ đánh thường và 12% sức mạnh linh thú trong 4 giây."},
    "Sharp Instinct": {"name": "Bản Năng Sắc", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Highland Bond": {"name": "Duyên Sơn Viên", "summary": "Tăng 15% tỷ lệ thuần hóa linh thú."},
    "Playful Feint": {"name": "Hý Vân Nhử Địch", "summary": "Khi đòn đánh bị né hoặc bị đỡ, tăng 15% độ chính xác và 12% tốc độ linh thú trong 4 giây."},
    "Slippery Fur": {"name": "Lông Mượt Né Đòn", "summary": "Tăng 8% né tránh."},
    "Heavy Landing": {"name": "Giáng Đòn Nặng", "summary": "Tăng 10% xuyên thủng."},
    "Thousand-Peak Echoing Palm": {"name": "Thiên Phong Hồi Chưởng", "summary": "Mỗi 2 đòn trúng kích hoạt 1 đòn tiếp kích mạnh (tối đa mỗi 1 giây) và tăng 15% sát thương; giảm 15% tốc độ thi triển."},
    "Shattered Crag Follow-Up": {"name": "Toái Nhai Tiếp Kích", "summary": "Tăng 30% sức mạnh linh thú và 30% sát thương bạo kích; đòn bạo kích gây 1 tầng Đè Nén (tối đa mỗi 2 giây); giảm 15% phòng ngự."},
    "Nine-Cloud Spirit Ape": {"name": "Cửu Vân Linh Viên", "summary": "Tăng 18% né tránh và 20% tốc độ linh thú; né tránh hồi 2% khí huyết tối đa (tối đa mỗi 1,5 giây); giảm 12% khí huyết tối đa."},

    # kim_o
    "Three-Legged Sunbeam": {"name": "Tam Túc Nhật Quang", "summary": "Mỗi 3 đòn trúng gây 1 tầng bất lợi Hỏa lên địch và nhận 1 tầng tăng cường Hỏa (tối đa mỗi 1,5 giây)."},
    "Solar Plume": {"name": "Lông Mặt Trời", "summary": "Tăng 12% sức mạnh linh thú."},
    "Ember Feather": {"name": "Vũ Hỏa", "summary": "Tăng 10% hiệu lực tầng."},
    "Noon-Sun Melt": {"name": "Ngọ Nhật Dung Âm", "summary": "Mỗi 4 nhịp, thanh tẩy 1 bất lợi và tăng 10% kháng trạng thái trong 4 giây."},
    "Thawing Ray": {"name": "Tia Tan Băng", "summary": "Tăng 12% kháng trạng thái."},
    "Dawn Ward": {"name": "Hộ Tráo Bình Minh", "summary": "Tăng 10% toàn bộ kháng tính."},
    "Golden Crow Scorch": {"name": "Kim Ô Phần Thiên", "summary": "Đòn đánh tăng 15% xuyên kháng và gây thêm 15% sát thương lên mục tiêu có bất lợi Hỏa."},
    "Furnace Wing": {"name": "Cánh Lò Lửa", "summary": "Tăng 12% hiệu lực tầng."},
    "Sun-Flare Tip": {"name": "Mũi Nắng Chói", "summary": "Tăng 10% xuyên kháng."},
    "Tri-Solar Orbit": {"name": "Tam Dương Luân Chuyển", "summary": "Khi bạo kích, linh thú tăng 22% tốc độ và 15% sức mạnh trong 4 giây (tối đa mỗi 2 giây)."},
    "Swift Corona": {"name": "Nhật Quán", "summary": "Tăng 10% tốc độ linh thú."},
    "Bright Talon": {"name": "Trảo Sáng", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Rising Sun Covenant": {"name": "Thăng Nhật Chi Minh", "summary": "Khi khai chiến, nhận 2 tầng tăng cường Hỏa và tăng 18% sức mạnh linh thú trong 6 giây."},
    "Sunlit Meridian": {"name": "Kinh Mạch Nắng", "summary": "Tăng 10% công kích."},
    "Solar Tempering": {"name": "Thái Dương Luyện Khí", "summary": "Tăng 10% tỷ lệ luyện khí thành công."},
    "Ten Suns Scorch the Sky": {"name": "Thập Nhật Phần Không", "summary": "Mỗi tầng tăng cường Hỏa tăng 7% sức mạnh linh thú (tối đa 6 tầng); mỗi pháp quyết gây 2 tầng bất lợi Hỏa; giảm 15% né tránh."},
    "Purifying Noon-Sun Flame": {"name": "Ngọ Dương Tịnh Hỏa", "summary": "Thanh tẩy 2 bất lợi khi khai chiến và 1 bất lợi khi bạo kích (tối đa mỗi 2 giây); tăng 25% kháng trạng thái; giảm 12% linh lực tối đa."},
    "Ashes of the Golden Crow": {"name": "Kim Ô Dư Tẫn", "summary": "Tăng 25% xuyên kháng và 25% sức mạnh linh thú; đánh mục tiêu có từ 3 tầng bất lợi Hỏa trở lên gây thêm 20% sát thương; giảm 15% phòng ngự."},

    # ngoc_tho
    "Jade Mortar Brew": {"name": "Ngọc Cối Chưng Lộ", "summary": "Mỗi 4 nhịp hồi phục 4% khí huyết tối đa và 4% linh lực tối đa."},
    "Dewdrop Sip": {"name": "Nhấp Sương Mai", "summary": "Tăng 12% hiệu quả trị liệu."},
    "Moon-Pestle Rhythm": {"name": "Nhịp Chùy Trăng", "summary": "Tăng 10% tốc độ linh thú."},
    "Moon-Shadow Burrow": {"name": "Nguyệt Ảnh Tàng Tung", "summary": "Khi né tránh thành công, hồi 3% khí huyết tối đa và tăng 10% né tránh trong 3 giây (tối đa mỗi 2 giây)."},
    "Silver Whisker": {"name": "Ria Bạc", "summary": "Tăng 7% né tránh."},
    "Soft Coat": {"name": "Lông Mềm", "summary": "Tăng 12% khí huyết linh thú."},
    "Elixir Vapor": {"name": "Đan Khí Ngưng Lộ", "summary": "Khi khai chiến, tăng 25% hồi phục khí huyết và 25% hồi phục linh lực trong 10 giây."},
    "Fragrant Mortar": {"name": "Cối Thơm", "summary": "Tăng 12% tỷ lệ luyện đan thành công."},
    "Spirit Dew": {"name": "Sương Linh Thảo", "summary": "Tăng 12% tốc độ sinh trưởng linh thảo."},
    "Lunar Dew Cleanse": {"name": "Quảng Hàn Tịnh Lộ", "summary": "Mỗi 5 nhịp thanh tẩy 1 bất lợi và nhận hộ thuẫn bằng 8% khí huyết tối đa trong 4 giây."},
    "Cool Calm": {"name": "Tâm Tĩnh Mát", "summary": "Tăng 10% trị liệu nhận vào."},
    "Frost-Jade Fur": {"name": "Lông Ngọc Sương", "summary": "Tăng 8% kháng trạng thái."},
    "Moonlight Decoy": {"name": "Nguyệt Thố Huyễn Ảnh", "summary": "Khi khí huyết dưới 50%, tạo phân thân đỡ 1 đòn và hồi 10% linh lực tối đa (tối đa mỗi 12 giây)."},
    "Quiet Hop": {"name": "Nhảy Êm", "summary": "Tăng 10% hồi phục linh lực."},
    "Gentle Pulse": {"name": "Mạch Nhẹ", "summary": "Tăng 10% hồi phục khí huyết."},
    "Immortal Elixir of the Moon Hare": {"name": "Ngọc Thố Trường Sinh Đan", "summary": "Mỗi 3 nhịp hồi 5% khí huyết tối đa và 5% linh lực tối đa; tăng 20% hiệu quả trị liệu; giảm 15% công kích."},
    "Untraceable Lunar Leap": {"name": "Vô Tung Nguyệt Dược", "summary": "Tăng 20% né tránh và 20% tốc độ linh thú; né tránh hồi 6% linh lực tối đa (tối đa mỗi 1,5 giây); giảm 15% phòng ngự."},
    "Endless Jade Mortar": {"name": "Vô Tận Ngọc Cối", "summary": "Mỗi khi hồi phục khí huyết, nhận hộ thuẫn bằng 6% khí huyết tối đa (tối đa mỗi 2 giây); tăng 25% kháng trạng thái; giảm 15% tỷ lệ bạo kích."},

    # van_chu
    "Luminous Essay": {"name": "Hạo Nhiên Chính Văn", "summary": "Khi khai chiến, thanh tẩy 2 bất lợi và tăng 18% kháng trạng thái trong 8 giây."},
    "Clear Mind": {"name": "Minh Tâm Tĩnh Ý", "summary": "Tăng 15% kháng tâm ma."},
    "Scholar's Poise": {"name": "Phong Thái Nho Sinh", "summary": "Tăng 10% kháng trạng thái."},
    "Ink-Light Refutation": {"name": "Bút Quang Bác Ngụy", "summary": "Khi thi triển pháp quyết, tước 1 tầng tăng cường của địch và gây 1 tầng Phơi Bày trong 4 giây (tối đa mỗi 2,5 giây)."},
    "Swift Brush": {"name": "Bút Nhanh", "summary": "Tăng 10% tốc độ thi triển."},
    "Keen Gloss": {"name": "Chú Giải Sắc", "summary": "Tăng 10% xuyên kháng."},
    "Word of Rectification": {"name": "Chính Danh Định Ngôn", "summary": "Khi địch thi triển pháp quyết, gây 1 tầng Nhiễu Loạn Linh Lực trong 4 giây (tối đa mỗi 3 giây)."},
    "Measured Verse": {"name": "Thi Tứ Điều Độ", "summary": "Giảm 10% tiêu hao pháp quyết."},
    "Lucid Margin": {"name": "Lề Sách Sáng", "summary": "Tăng 10% độ chính xác."},
    "Living Chapter": {"name": "Hoạt Văn Chương", "summary": "Mỗi 4 nhịp tăng 12% tốc độ thi triển và 10% sát thương trong 4 giây."},
    "Wide Reading": {"name": "Đọc Rộng Hiểu Sâu", "summary": "Tăng 6% tốc độ tu luyện."},
    "Calm Calligraphy": {"name": "Tịnh Bút", "summary": "Tăng 10% linh lực tối đa."},
    "Radiant Canon": {"name": "Thiên Văn Chiếu Diệu", "summary": "Mỗi 2 pháp quyết thi triển, tăng 18% kháng thần hồn và 15% sát thương trong 5 giây."},
    "Pure Ink": {"name": "Mực Tịnh", "summary": "Tăng 10% kháng thần hồn."},
    "Bright Lamp": {"name": "Đèn Sáng", "summary": "Tăng 10% thần thức."},
    "Ode of Unstained Righteousness": {"name": "Hạo Nhiên Chính Khí Ca", "summary": "Mỗi 3 nhịp thanh tẩy 1 bất lợi; tăng 35% kháng trạng thái và 20% sát thương lên mục tiêu đang chịu bất lợi; giảm 15% né tránh."},
    "One Word Shatters Falsehood": {"name": "Nhất Tự Phá Vọng", "summary": "Khi thi triển pháp quyết, tước 2 tầng tăng cường của địch và gây 1 tầng Cấm Ngôn trong 2 giây (tối đa mỗi 4 giây); giảm 12% tốc độ đánh thường."},
    "Ten-Thousand-Scroll Illumination": {"name": "Vạn Quyển Chiếu Minh", "summary": "Tăng 25% tốc độ thi triển và giảm 15% tiêu hao pháp quyết; mỗi pháp quyết hồi 4% linh lực tối đa; giảm 15% khí huyết tối đa."},

    # lu_ban
    "Clockwork Snare": {"name": "Xuân Cơ Phản Tỏa", "summary": "Mỗi khi địch thi triển pháp quyết, bật đòn phản kích và gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 2,5 giây)."},
    "Coiled Spring": {"name": "Lò Xo Cuộn", "summary": "Tăng 10% công kích."},
    "Brass Pin Tip": {"name": "Chốt Nhọn", "summary": "Tăng 10% xuyên thủng."},
    "Escapement Gear": {"name": "Cơ Luân Vận Chuyển", "summary": "Mỗi 3 nhịp nhận 1 tầng tăng cường Kim và tăng 12% tốc độ thi triển trong 4 giây."},
    "Oiled Cog": {"name": "Bánh Răng Trơn", "summary": "Tăng 10% tốc độ thi triển."},
    "Ratchet Tooth": {"name": "Móc Răng Cưa", "summary": "Tăng 12% sát thương bạo kích."},
    "Overwind Backlash": {"name": "Cơ Quan Phản Phệ", "summary": "Khi địch hao phí thêm linh lực hoặc thi triển pháp quyết, thiêu đốt 5% linh lực hiện tại của chúng và phản kích (tối đa mỗi 3 giây)."},
    "Tension Wire": {"name": "Dây Căng Ngầm", "summary": "Tăng 12% phòng ngự."},
    "Hair-Trigger": {"name": "Cò Nhạy", "summary": "Tăng 10% độ chính xác."},
    "Automaton Bulwark": {"name": "Khôi Lỗi Hộ Thành", "summary": "Khi khai chiến, nhận hộ thuẫn bằng 14% khí huyết tối đa và tăng 15% khả năng đỡ đòn trong 8 giây."},
    "Master Joinery": {"name": "Khớp Mộng Tinh Xảo", "summary": "Tăng 12% tỷ lệ luyện khí thành công."},
    "Blueprint Precision": {"name": "Đồ Bản Chuẩn Xác", "summary": "Tăng 12% uy lực trận pháp."},
    "Repeating Crossbow Rack": {"name": "Liên Hoàn Nỏ Giá", "summary": "Mỗi 2 pháp quyết thi triển, bắn thêm 1 tiễn cơ quan miễn phí (tối đa mỗi 2 giây)."},
    "Balanced Axle": {"name": "Trục Cân Bằng", "summary": "Tăng 10% khả năng đỡ đòn."},
    "Steel Ratchet": {"name": "Khấc Thép", "summary": "Tăng 10% toàn bộ kháng tính."},
    "Heaven-Earth Spring-Trap": {"name": "Thiên Địa Xuân Cơ Tỏa", "summary": "Mỗi khi địch thi triển pháp quyết, tung đòn phản kích mạnh và gây 1 tầng Tê Liệt trong 2 giây (tối đa mỗi 2 giây); giảm 15% né tránh."},
    "Qi-Overspend Detonator": {"name": "Khí Tỏa Phản Bạo", "summary": "Mỗi khi địch thi triển pháp quyết, gây 1 tầng Rò Hộ Tráo và 1 tầng Nhiễu Loạn Linh Lực (tối đa mỗi 2,5 giây); tăng 20% xuyên thủng; giảm 12% trị liệu nhận vào."},
    "Perpetual Celestial Automaton": {"name": "Vĩnh Động Thiên Cơ", "summary": "Tăng 20% tốc độ thi triển và 25% phòng ngự; mỗi 4 nhịp bắn 1 tiễn cơ quan miễn phí; giảm 15% tốc độ đánh thường."},

    # phung_hoa
    "Dazzling Spark": {"name": "Hoa Tinh Đoạt Nhãn", "summary": "Mỗi 2 pháp quyết thi triển, gây 1 tầng Mù Lòa trong 3 giây và tăng 12% tỷ lệ bạo kích trong 4 giây (tối đa mỗi 2 giây)."},
    "Powder Grain": {"name": "Hạt Thuốc Súng", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Bright Fuse": {"name": "Ngòi Cháy Nhanh", "summary": "Tăng 10% tốc độ thi triển."},
    "Sky-Lantern Burst": {"name": "Thiên Đăng Bạo Phát", "summary": "Khi bạo kích, gây thêm 20% sát thương và gây 1 tầng bất lợi Hỏa lên địch (tối đa mỗi 1,5 giây)."},
    "Flashbang Core": {"name": "Nhân Bạo Quang", "summary": "Tăng 15% sát thương bạo kích."},
    "Crackling Ember": {"name": "Than Nổ Lách Tách", "summary": "Tăng 12% hiệu lực tầng."},
    "Delayed Star-Shell": {"name": "Hoãn Ngòi Tinh Pháo", "summary": "Khi thi triển pháp quyết, châm ngòi hẹn giờ 2 giây phát nổ gây một đòn chớp sáng miễn phí (tối đa mỗi 3 giây)."},
    "Quick Fuse": {"name": "Dẫn Ngòi Nhạy", "summary": "Tăng 10% thời gian duy trì tầng."},
    "Scorched Trail": {"name": "Vệt Khói Cháy", "summary": "Tăng 10% xuyên kháng."},
    "Festival Smoke Screen": {"name": "Khói Hoa Loạn Nhãn", "summary": "Khi khai chiến, gây 1 tầng Mù Lòa lên địch và tăng 15% né tránh trong 6 giây."},
    "Glare Veil": {"name": "Màn Chói Mắt", "summary": "Tăng 6% né tránh."},
    "Sharp Sight": {"name": "Mắt Tinh", "summary": "Tăng 10% độ chính xác."},
    "Thousand-Spark Salvo": {"name": "Thiên Tinh Loạn Vũ", "summary": "Mỗi 4 đòn trúng tăng 15% công kích và 15% sát thương bạo kích trong 4 giây."},
    "Crimson Powder": {"name": "Thuốc Pháo Đỏ", "summary": "Tăng 10% công kích."},
    "Festive Craft": {"name": "Nghệ Pháo Lễ Hội", "summary": "Tăng 10% uy lực phù lục."},
    "Ten-Thousand-Lantern Flash": {"name": "Vạn Đăng Đoạt Quang", "summary": "Gây thêm 25% sát thương lên mục tiêu bị Mù Lòa; đòn bạo kích gây 1 tầng Mù Lòa (tối đa mỗi 2 giây); giảm 15% phòng ngự."},
    "Crimson Starfire Supernova": {"name": "Xích Tinh Siêu Bạo", "summary": "Tăng 25% tỷ lệ bạo kích và 35% sát thương bạo kích; tăng 15% tiêu hao linh lực pháp quyết."},
    "Chain-Fuse Sky Barrage": {"name": "Liên Ngòi Phá Thiên", "summary": "Mỗi pháp quyết kích hoạt ngòi nổ 1,5 giây gây đòn chớp sáng miễn phí và 1 tầng bất lợi Hỏa (tối đa mỗi 2 giây); giảm 12% khí huyết tối đa."},

    # duong_cam
    "Tuning the Twenty-Five Strings": {"name": "Điều Nhị Thập Ngũ Huyền", "summary": "Mỗi 4 nhịp tăng 14% tốc độ thi triển và 10% tốc độ đánh thường trong 4 giây."},
    "Clear Plucked Note": {"name": "Âm Gảy Trong", "summary": "Tăng 10% tốc độ thi triển."},
    "Steady Tempo": {"name": "Nhịp Đều Đặn", "summary": "Tăng 8% tốc độ đánh thường."},
    "Discord-Purging Aria": {"name": "Tẩy Tạp Thanh Khúc", "summary": "Khi thi triển pháp quyết, thanh tẩy 1 bất lợi và tăng 10% kháng trạng thái trong 4 giây (tối đa mỗi 2,5 giây)."},
    "Pure Resonance": {"name": "Cộng Hưởng Thuần Khiết", "summary": "Tăng 12% kháng trạng thái."},
    "Calm String": {"name": "Dây Đàn Tĩnh Lặng", "summary": "Tăng 12% kháng hẹn giờ."},
    "Deep-String Resonance": {"name": "Trầm Huyền Trấn Hồn", "summary": "Tăng 20% kháng thần hồn; khi chịu sát thương thần hồn, hồi 4% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Iron Bridge": {"name": "Ngựa Đàn Sắt", "summary": "Tăng 12% kháng thần hồn."},
    "Zither-Calm Mind": {"name": "Cầm Tâm Bất Loạn", "summary": "Tăng 12% kháng tâm ma."},
    "Mountain-Stream Cadence": {"name": "Cao Sơn Lưu Thủy", "summary": "Mỗi 5 nhịp hồi 4% khí huyết tối đa và 5% linh lực tối đa."},
    "Soothing Echo": {"name": "Dư Âm Dịu Êm", "summary": "Tăng 12% hiệu quả trị liệu."},
    "Sustained Harmonics": {"name": "Hòa Âm Bền Bỉ", "summary": "Tăng 12% hồi phục linh lực."},
    "Harmonic Convergence": {"name": "Ngũ Âm Hợp Tấu", "summary": "Mỗi 2 pháp quyết thi triển, gây 1 tầng Trì Hoãn lên địch trong 3 giây và tăng 12% sát thương trong 4 giây (tối đa mỗi 3 giây)."},
    "Resonant Wood": {"name": "Gỗ Đàn Cộng Hưởng", "summary": "Tăng 10% phòng ngự."},
    "Poised Fingers": {"name": "Ngón Đàn Vững Vàng", "summary": "Tăng 10% linh lực tối đa."},
    "Five-Tone Grand Symphony": {"name": "Ngũ Âm Đại Tấu", "summary": "Tăng 25% tốc độ thi triển và 18% tốc độ đánh thường; mỗi pháp quyết thứ 3 đánh ra 1 âm vang miễn phí; giảm 15% xuyên thủng."},
    "Untainted Heaven-Earth Zither": {"name": "Thiên Địa Thanh Sắt", "summary": "Mỗi 3 nhịp thanh tẩy 1 bất lợi; tăng 30% kháng trạng thái và 30% kháng hẹn giờ; giảm 15% công kích."},
    "Twenty-Five Strings Sever Discord": {"name": "Nhị Thập Ngũ Huyền Đoạn Tạp", "summary": "Khi thi triển pháp quyết, tước 1 tầng tăng cường của địch và gây 1 tầng Trì Hoãn (tối đa mỗi 3 giây); tăng 20% kháng thần hồn; giảm 12% khí huyết tối đa."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
