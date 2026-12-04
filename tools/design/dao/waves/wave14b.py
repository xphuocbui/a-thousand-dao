#!/usr/bin/env python3
"""Wave 14b modular Dao Way definitions (8 Open Ways: 8 Arms, Docs 215-222).

Ways:
  215. kich_halberd — Kích Đạo (Way of the Crescent Halberd) [arms]
  216. tieu_dart    — Tiêu Đạo (Way of Throwing Darts) [arms]
  217. chuong_bell  — Chung Đạo (Way of the Golden Bell) [arms]
  218. am_khi       — Ám Khí Đạo (Way of Hidden Mechanisms) [arms]
  219. song_kiem    — Song Nhận Đạo (Way of Twin Blades) [arms]
  220. truong_staff — Trượng Đạo (Way of the Zen Scepter) [arms]
  221. no_crossbow  — Nỏ Đạo (Way of the Repeating Arbalest) [arms]
  222. cuoc_kick    — Cước Đạo (Way of Shadowless Kick) [arms]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave14b import SILHOUETTES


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
    # 215. Kích Đạo — Way of the Crescent Halberd (arms)
    # ------------------------------------------------------------------
    {
        "id": "kich_halberd",
        "name": "Kích Đạo",
        "title": "Phương Thiên Hoành Kích",
        "gloss": "Way of the Crescent Halberd",
        "summary": "Sweep-and-lunge halberd alternation combining armor-hooking disarms with deep piercing thrusts.",
        "category": "arms",
        "accent": "#D8B46C",
        "req": {},
        "silhouette": "sil_kich_halberd",
        "road_name": "Nguyệt Nha Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Kích (First Glimpse of the Crescent Halberd)",
        "theme_stats": [
            "attack_pct", "pierce_pct", "resist_pen_pct", "accuracy_pct",
            "block_rating", "crit_damage_pct", "basic_speed_pct", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "nguyet_nha", "name": "Nguyệt Nha", "gloss": "Crescent Hook",
                "small_name": "Nguyệt Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Hoành Câu (Sideways Hook)", [("pierce_pct", [], 3.0)]),
                    ("Khóa Binh (Lock the Blade)", [("accuracy_pct", [], 3.0)]),
                    ("Bán Nguyệt (Half-Moon Edge)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nguyệt Nha Đoạt Giáp (Crescent Armor Hook)", "Crescent Armor Hook", "major",
                             "Every 2nd hit hooks the foe's armor, applying 1 Hooked stack and 1 Sundered stack for 4 s."),
                "minors": [
                    eff("Móc Cán Kích (Shaft Snag)", "Shaft Snag", "minor", "When your attack is blocked, apply 1 Off-Guard stack for 3 s (once per 1.5 s)."),
                    eff("Lưỡi Liềm Sắc (Crescent Bevel)", "Crescent Bevel", "minor", "+10% armor penetration."),
                ],
            },
            {
                "id": "truc_thu", "name": "Trực Thứ", "gloss": "Halberd Lunge",
                "small_name": "Thứ Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Phá Trận (Break the Line)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Tâm (Heart-Seeking Point)", [("pierce_pct", [], 2.5)]),
                    ("Trường Phong (Long-Reach Thrust)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Hoành Tảo Trực Thứ (Sweep-and-Lunge Cadence)", "Sweep-and-Lunge Cadence", "major",
                             "Odd hits sweep (+15% ward bypass); even hits lunge (+22% damage and +12% pierce for that hit)."),
                "minors": [
                    eff("Đâm Sâu (Deep Lunge)", "Deep Lunge", "minor", "+8% pierce."),
                    eff("Thế Trường Binh (Long-Pole Reach)", "Long-Pole Reach", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "pha_giap_kich", "name": "Phá Giáp", "gloss": "Plate Cleave",
                "small_name": "Phá Khí", "small": [("resist_pen_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Nứt Giáp (Split the Plate)", [("resist_pen_pct", [], 2.5)]),
                    ("Trọng Kích (Heavy Cleave)", [("crit_damage_pct", [], 3.0)]),
                    ("Tàn Khuyết (Shattered Seam)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Kích Phá Trọng Khải (Heavy-Plate Halberd Split)", "Heavy-Plate Halberd Split", "major",
                             "Against foes with Sundered, your hits deal +18% more damage and strip 1 buff stack (once per 2 s)."),
                "minors": [
                    eff("Đập Trúng Khe (Hook-Blade Rend)", "Hook-Blade Rend", "minor", "+12% critical damage."),
                    eff("Rèn Mũi Kích (Tempered Halberd Tip)", "Tempered Halberd Tip", "minor", "+8% attack."),
                ],
            },
            {
                "id": "ho_than_kich", "name": "Hộ Thân", "gloss": "Cross-Guard Parry",
                "small_name": "Thủ Khí", "small": [("block_rating", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Cán Sắt (Iron-Shod Haft)", [("block_rating", [], 3.0)]),
                    ("Vững Thế (Rooted Stance)", [("khi_huyet_pct", [], 3.0)]),
                    ("Đỡ Gạt (Cross-Blade Parry)", [("block_rating", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Hoành Kích Hộ Thân (Halberd Cross-Parry)", "Halberd Cross-Parry", "major",
                             "When you block an attack, immediately answer with a crescent counter-thrust (c_trig 0.45, once per 1.2 s)."),
                "minors": [
                    eff("Gạt Đao (Deflect the Edge)", "Deflect the Edge", "minor", "+10% block rating."),
                    eff("Đứng Vững (Anchored Heel)", "Anchored Heel", "minor", "+6% max health."),
                ],
            },
            {
                "id": "bat_bai_kich", "name": "Bất Bại", "gloss": "Vanguard Momentum",
                "small_name": "Chiến Khí", "small": [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tiến Kích (Advancing Halberd)", [("basic_speed_pct", [], 2.5)]),
                    ("Uy Thế (Vanguard Might)", [("attack_pct", [], 2.5)]),
                    ("Liên Kích (Unbroken Sweep)", [("basic_speed_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Phương Thiên Bá Kích (Overlord Halberd Momentum)", "Overlord Halberd Momentum", "major",
                             "Each hit against a Hooked or Sundered foe grants +5% attack for 5 s (stacks up to 4 times)."),
                "minors": [
                    eff("Xoay Cán Nhanh (Swift Haft Turn)", "Swift Haft Turn", "minor", "+8% basic speed."),
                    eff("Khí Thế Sa Trường (Battlefield Bearing)", "Battlefield Bearing", "minor", "Tactical missions yield +10% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("nguyet_nha", "Nhất Kích Đoạt Hồn (Soul-Hooking Crescent)", "Soul-Hooking Crescent", 'keystone',
                "Each time you apply Hooked, deal +30% damage on your next hit and apply Exposed for 3 s (once per 2 s).",
                "Cannot gain evade above 15%"),
            cap("truc_thu", "Phương Thiên Xuyên Giáp (Sky-Piercing Halberd)", "Sky-Piercing Halberd", 'keystone',
                "Even-numbered lunge hits ignore block and gain +30% armor penetration.",
                "Basic attack speed cannot exceed +40%"),
            cap("bat_bai_kich", "Thập Tự Hoành Thiên (Cross-Halberd Dominion)", "Cross-Halberd Dominion", 'keystone',
                "At 4 stacks of Overlord Halberd Momentum, your arts cost 20% less qi and deal +20% more damage.",
                "Your ward shields have 20% less capacity"),
        ],
    },

    # ------------------------------------------------------------------
    # 216. Tiêu Đạo — Way of Throwing Darts (arms)
    # ------------------------------------------------------------------
    {
        "id": "tieu_dart",
        "name": "Tiêu Đạo",
        "title": "Phi Tiêu Đoạt Mệnh",
        "gloss": "Way of Throwing Darts",
        "summary": "Ambush opening salvos, barbed bleed darts, and agile kiting evasion.",
        "category": "arms",
        "accent": "#7CD4A8",
        "req": {},
        "silhouette": "sil_tieu_dart",
        "road_name": "Linh Tiêu Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Tiêu (First Glimpse of Throwing Darts)",
        "theme_stats": [
            "basic_speed_pct", "evade_pct", "accuracy_pct", "crit_chance_pct",
            "pierce_pct", "status_duration_pct", "escape_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "tien_phat", "name": "Tiên Phát", "gloss": "Opening Salvo",
                "small_name": "Phát Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Xuất Thủ Nhanh (Quick Draw)", [("basic_speed_pct", [], 2.5)]),
                    ("Bách Bộ (Hundred-Pace Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Ám Tập (Ambush Volley)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Khai Cuộc Tam Tiêu (Opening Three-Dart Salvo)", "Opening Three-Dart Salvo", "major",
                             "At the start of combat, gain +35% opening haste for 4 s and loose an immediate free dart hit (c_trig 0.45)."),
                "minors": [
                    eff("Giấu Tiêu Trong Áo (Sleeve-Hidden Darts)", "Sleeve-Hidden Darts", "minor", "+10% basic speed."),
                    eff("Định Mục Tiêu (Locked Sight)", "Locked Sight", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "dao_ngan", "name": "Đảo Ngạnh", "gloss": "Barbed Bleed",
                "small_name": "Ngạnh Khí", "small": [("pierce_pct", [], 1.5), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Ngạnh Sắc (Jagged Barb)", [("pierce_pct", [], 2.5)]),
                    ("Rỉ Máu (Lingering Wound)", [("status_duration_pct", [], 2.5)]),
                    ("Xuyên Da (Flesh-Biting Tip)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Đảo Ngạnh Huyết Tiêu (Barbed Blood-Dart)", "Barbed Blood-Dart", "major",
                             "Your hits apply 1 Bleed stack for 5 s (once per 0.8 s); hitting a bleeding foe grants +12% pierce."),
                "minors": [
                    eff("Móc Ngược (Reverse Barb)", "Reverse Barb", "minor", "Your crits extend foe Bleed by 1 pulse (once per 1.5 s)."),
                    eff("Mài Đầu Ngạnh (Honed Barb)", "Honed Barb", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "du_kich", "name": "Du Kích", "gloss": "Kiting Stride",
                "small_name": "Du Khí", "small": [("evade_pct", [], 1.5), ("escape_pct", [], 1.0)],
                "notables": [
                    ("Thoái Bộ (Backstep Throw)", [("evade_pct", [], 2.5)]),
                    ("Thoát Thân (Slip Away)", [("escape_pct", [], 2.5)]),
                    ("Thân Pháp Nhẹ (Feather Step)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Thoái Bộ Hồi Tiêu (Kiting Backstep Dart)", "Kiting Backstep Dart", "major",
                             "Whenever you evade an attack, fire a free dart hit (c_trig 0.40, once per 1 s) and gain +8% evade for 3 s."),
                "minors": [
                    eff("Bước Lùi Nhanh (Swift Retreat)", "Swift Retreat", "minor", "+6% evade."),
                    eff("Đường Rừng Quen Thuộc (Forest Trailcraft)", "Forest Trailcraft", "minor", "+12% escape chance."),
                ],
            },
            {
                "id": "lien_tieu", "name": "Liên Tiêu", "gloss": "Chain Volley",
                "small_name": "Liên Khí", "small": [("crit_chance_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Song Tiêu (Twin Throw)", [("basic_speed_pct", [], 2.5)]),
                    ("Điểm Chí Mạng (Vital Mark)", [("crit_chance_pct", [], 2.0)]),
                    ("Liên Hoàn (Unbroken Volley)", [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Liên Châu Phi Tiêu (String-of-Pearls Dart Volley)", "String-of-Pearls Dart Volley", "major",
                             "Every 5 hits you land launch an extra free dart hit (c_trig 0.40) that is guaranteed to crit if the foe is bleeding."),
                "minors": [
                    eff("Cổ Tay Dẻo (Supple Wrist)", "Supple Wrist", "minor", "+6% critical chance."),
                    eff("Nhắm Khe Hở (Gap-Seeking Eye)", "Gap-Seeking Eye", "minor", "+8% attack."),
                ],
            },
            {
                "id": "doc_vu", "name": "Linh Vũ", "gloss": "Wind-Guided Flight",
                "small_name": "Vũ Khí", "small": [("accuracy_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Theo Gió (Ride the Gust)", [("evade_pct", [], 2.5)]),
                    ("Chuẩn Xác (Wind-True Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Lướt Bóng (Skimming Flight)", [("basic_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Ngự Phong Tán Tiêu (Wind-Borne Dart Scatter)", "Wind-Borne Dart Scatter", "major",
                             "Your hits gain +15% accuracy and apply 1 Snared stack for 3 s (once per 2 s)."),
                "minors": [
                    eff("Cân Bằng Tiêu (Balanced Fletching)", "Balanced Fletching", "minor", "+10% status duration."),
                    eff("Săn Thú Nhỏ (Small-Game Precision)", "Small-Game Precision", "minor", "+10% hunting yield during travels."),
                ],
            },
        ],
        "capstones": [
            cap("tien_phat", "Nhất Tiêu Định Cục (First Dart Decides the Duel)", "First Dart Decides the Duel", 'keystone',
                "During the first 5 s of combat, your hits deal +28% more damage and have +20% critical chance.",
                "After 12 s of combat, your basic speed is reduced by 10%"),
            cap("dao_ngan", "Bách Ngạnh Toản Tâm (Hundred-Barb Heart-Render)", "Hundred-Barb Heart-Render", 'keystone',
                "Against foes with 3 or more Bleed stacks, your hits ignore 25% of their ward and deal +22% more damage.",
                "Your max health is reduced by 12%"),
            cap("du_kich", "Ảnh Bộ Vô Tung (Shadow-Step Dart Ghost)", "Shadow-Step Dart Ghost", 'keystone',
                "Evading an attack restores 2% max qi and grants +15% critical chance on your next hit (once per 1 s).",
                "Cannot gain block rating above 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 217. Chung Đạo — Way of the Golden Bell (arms)
    # ------------------------------------------------------------------
    {
        "id": "chuong_bell",
        "name": "Chung Đạo",
        "title": "Kim Chung Chấn Nhạc",
        "gloss": "Way of the Golden Bell",
        "summary": "Resonant golden bell barriers that ring with concussion damage whenever struck.",
        "category": "arms",
        "accent": "#F0C85A",
        "req": {},
        "silhouette": "sil_chuong_bell",
        "road_name": "Kim Chung Lộ",
        "road_spec": [("ward_efficiency_pct", [], 2.0)],
        "start_name": "Ngộ Chung (First Glimpse of the Golden Bell)",
        "theme_stats": [
            "ward_efficiency_pct", "body_shield_pct", "defense_pct", "block_rating",
            "resist_pct", "khi_huyet_pct", "cast_ward_duration_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "kim_trao", "name": "Kim Tráo", "gloss": "Golden Canopy",
                "small_name": "Tráo Khí", "small": [("ward_efficiency_pct", [], 2.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Vỏ Chuông Dày (Thick Bronze Shell)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Đồng Tâm (Cast-Bronze Core)", [("defense_pct", [], 3.0)]),
                    ("Hộ Chuông (Bell-Ward Mantle)", [("ward_efficiency_pct", [], 2.0), ("body_shield_pct", [], 1.5)]),
                ],
                "major": eff("Kim Chung Hộ Thể (Golden Bell Barrier)", "Golden Bell Barrier", "major",
                             "At combat start, gain a ward shield equal to 18% max health; every 6 s, refresh 8% max health as ward."),
                "minors": [
                    eff("Đúc Chuông (Cast the Bell)", "Cast the Bell", "minor", "+10% ward efficiency."),
                    eff("Thành Đồng (Bronze Wall)", "Bronze Wall", "minor", "+8% defense."),
                ],
            },
            {
                "id": "chan_am", "name": "Chấn Âm", "gloss": "Concussion Ring",
                "small_name": "Âm Khí", "small": [("body_shield_pct", [], 4.0), ("attack_pct", [], 2.0)],
                "notables": [
                    ("Vang Vọng (Echoing Toll)", [("body_shield_pct", [], 4.0)]),
                    ("Kình Âm (Resonant Force)", [("attack_pct", [], 3.5)]),
                    ("Ngân Dài (Long Reverberation)", [("cast_ward_duration_pct", [], 3.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Ngộ Kích Hồi Âm (Struck-Bell Concussion)", "Struck-Bell Concussion", "major",
                             "Whenever you are hit while shielded by a ward or body shield, return 28% concussion damage and apply 1 Off-Guard stack (once per 1 s)."),
                "minors": [
                    eff("Dư Âm (After-Ring)", "After-Ring", "minor", "When your ward absorbs damage, gain 1.5% max qi (once per 1.5 s)."),
                    eff("Mặt Chuông Căng (Taut Bell Rim)", "Taut Bell Rim", "minor", "+8% body shield."),
                ],
            },
            {
                "id": "chuong_chuy", "name": "Chung Chùy", "gloss": "Bell-Strike Ram",
                "small_name": "Chùy Khí", "small": [("attack_pct", [], 2.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Gõ Chuông (Strike the Bell)", [("attack_pct", [], 3.0)]),
                    ("Chày Đồng (Bronze Striker)", [("block_rating", [], 3.0), ("defense_pct", [], 1.5)]),
                    ("Trọng Chùy (Heavy Toll)", [("attack_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hoành Chùy Chấn Nhạc (Mountain-Shaking Bell Ram)", "Mountain-Shaking Bell Ram", "major",
                             "Every 4th hit you land rings the bell: deal +24% damage and gain 6% max health as ward."),
                "minors": [
                    eff("Quán Tính Chày (Striker Momentum)", "Striker Momentum", "minor", "+8% attack."),
                    eff("Đỡ Bằng Thân Chuông (Bell-Body Block)", "Bell-Body Block", "minor", "+10% block rating."),
                ],
            },
            {
                "id": "tinh_tam_chung", "name": "Tĩnh Tâm", "gloss": "Still-Heart Resonance",
                "small_name": "Tĩnh Khí", "small": [("defense_pct", [], 2.5), ("khi_huyet_pct", [], 3.5)],
                "notables": [
                    ("Định Thần (Steadied Spirit)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Khí Huyết Đầy (Full Bronze Breath)", [("khi_huyet_pct", [], 3.5)]),
                    ("Bất Động Chuông (Unshaken Bell)", [("defense_pct", [], 2.5), ("resist_pct", [], 2.0)]),
                ],
                "major": eff("Vang Chuông Định Tâm (Resonant Heart-Steadying Toll)", "Resonant Heart-Steadying Toll", "major",
                             "When your shield breaks, cleanse 1 debuff and reduce incoming damage by 20% for 3 s (once per 6 s)."),
                "minors": [
                    eff("Kháng Tà Âm (Ward Off Discord)", "Ward Off Discord", "minor", "+10% resistance."),
                    eff("Chuông Sáng (Clear Chime)", "Clear Chime", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "van_chung", "name": "Vạn Chung", "gloss": "Thousand-Bell Echo",
                "small_name": "Vang Khí", "small": [("ward_efficiency_pct", [], 2.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Trùng Âm (Layered Chime)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Hồi Vọng (Returning Wave)", [("body_shield_pct", [], 2.5), ("defense_pct", [], 1.5)]),
                    ("Chung Cổ Tề Minh (Bell and Drum)", [("khi_huyet_pct", [], 2.0), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Tiêu Chung Hưởng (Nine-Heavens Bell Resonance)", "Nine-Heavens Bell Resonance", "major",
                             "Whenever you fire an art, emit a bell wave that grants +12% defense for 4 s and applies 1 Pressed stack to the foe."),
                "minors": [
                    eff("Mạch Đồng (Bronze Pulse)", "Bronze Pulse", "minor", "+6% max health."),
                    eff("Tiếng Chuông Thức Tỉnh (Morning Bell)", "Morning Bell", "minor", "During seclusion, gain +6% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("kim_trao", "Bất Phá Kim Chung (Unbreakable Golden Bell)", "Unbreakable Golden Bell", 'keystone',
                "Your ward shields take 18% less damage and deal 35% return damage whenever struck.",
                "Your evade is reduced by 20%"),
            cap("chan_am", "Sư Tử Hống Chung (Lion-Roar Bell Shock)", "Lion-Roar Bell Shock", 'keystone',
                "Every 3rd time you are hit, unleash a shockwave dealing 45% return damage and applying Silence for 1.5 s (once per 5 s).",
                "Your art speed is reduced by 12%"),
            cap("chuong_chuy", "Kim Chung Phá Trận (Bell-Ram Citadel Breaker)", "Bell-Ram Citadel Breaker", 'keystone',
                "While you hold a ward shield, your hits deal +25% more damage and gain +15% pierce.",
                "When unshielded, you take 12% more damage"),
        ],
    },

    # ------------------------------------------------------------------
    # 218. Ám Khí Đạo — Way of Hidden Mechanisms (arms)
    # ------------------------------------------------------------------
    {
        "id": "am_khi",
        "name": "Ám Khí Đạo",
        "title": "Cơ Quan Ẩn Sát",
        "gloss": "Way of Hidden Mechanisms",
        "summary": "Feinted strikes that slip concealed secondary mechanism hits beneath the foe's guard.",
        "category": "arms",
        "accent": "#9BA4B8",
        "req": {},
        "silhouette": "sil_am_khi",
        "road_name": "Cơ Quan Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Ám Khí (First Glimpse of Hidden Mechanisms)",
        "theme_stats": [
            "crit_chance_pct", "accuracy_pct", "pierce_pct", "evade_pct",
            "stealth", "basic_speed_pct", "art_speed_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "hu_chieu", "name": "Hư Chiêu", "gloss": "Feint Opening",
                "small_name": "Hư Khí", "small": [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Đánh Lạc Hướng (Misdirecting Strike)", [("accuracy_pct", [], 2.5)]),
                    ("Lộ Sơ Hở (Find the Opening)", [("crit_chance_pct", [], 2.0)]),
                    ("Giả Công (Feinted Thrust)", [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Hư Thực Tương Sinh (Feint-and-Concealed Strike)", "Feint-and-Concealed Strike", "major",
                             "When your attack is blocked or evaded, trigger a concealed spring-hit (c_trig 0.42, once per 1.2 s) that bypasses block."),
                "minors": [
                    eff("Che Tay Áo (Sleeve Cover)", "Sleeve Cover", "minor", "+10% stealth."),
                    eff("Nhìn Khe Giáp (Eye the Seam)", "Eye the Seam", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "co_quan_an", "name": "Cơ Quan", "gloss": "Spring Trigger",
                "small_name": "Cơ Khí", "small": [("basic_speed_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Lò Xo Ngầm (Hidden Spring)", [("basic_speed_pct", [], 2.5)]),
                    ("Mũi Tên Ngắn (Short Bolt)", [("pierce_pct", [], 2.5)]),
                    ("Bấm Nút (Hair-Trigger)", [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tụ Cơ Ám Tiễn (Cocked-Spring Hidden Bolt)", "Cocked-Spring Hidden Bolt", "major",
                             "Every 3rd hit you land releases a concealed bolt (c_trig 0.40) that applies 1 Exposed stack for 3 s."),
                "minors": [
                    eff("Chốt Nhạy (Sensitive Latch)", "Sensitive Latch", "minor", "+8% basic speed."),
                    eff("Mũi Ngầm Sắc (Concealed Edge)", "Concealed Edge", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "tu_tuyet", "name": "Tử Huyệt", "gloss": "Blind-Spot Crit",
                "small_name": "Ám Khí", "small": [("crit_chance_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Đâm Lén (Blind-Spot Strike)", [("crit_chance_pct", [], 2.0)]),
                    ("Xuyên Khe (Slip the Guard)", [("pierce_pct", [], 2.5)]),
                    ("Bất Ngờ (Sudden Snap)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Ẩn Nhận Xuyên Hộ (Guard-Slipping Concealed Blade)", "Guard-Slipping Concealed Blade", "major",
                             "Against foes with Exposed or Off-Guard, your hits gain +25% ward bypass and +15% critical chance."),
                "minors": [
                    eff("Đòn Bất Ngờ (Surprise Snap)", "Surprise Snap", "minor", "+6% critical chance."),
                    eff("Khe Ám Sát (Hidden Angle)", "Hidden Angle", "minor", "+10% armor penetration."),
                ],
            },
            {
                "id": "phan_hoan", "name": "Phản Hoàn", "gloss": "Trap Counter",
                "small_name": "Bẫy Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.0)],
                "notables": [
                    ("Lách Bóng (Shadow Slip)", [("evade_pct", [], 2.5)]),
                    ("Ẩn Khí (Veiled Aura)", [("stealth", [], 2.5)]),
                    ("Cạm Bẫy (Tripwire Snap)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Đạp Cơ Phản Kích (Trip-Mechanism Counter)", "Trip-Mechanism Counter", "major",
                             "When you evade an attack, apply 1 Off-Guard stack to the attacker and fire a concealed dart (c_trig 0.35, once per 1.2 s)."),
                "minors": [
                    eff("Thân Ảnh Mờ (Blurred Silhouette)", "Blurred Silhouette", "minor", "+6% evade."),
                    eff("Chế Tạo Tinh Xảo (Fine Mechanism)", "Fine Mechanism", "minor", "+8% refining success."),
                ],
            },
            {
                "id": "thien_co_van_bien", "name": "Thiên Cơ", "gloss": "Multi-Mechanism",
                "small_name": "Biến Khí", "small": [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Chuyển Khớp (Swift Switch)", [("art_speed_pct", [], 2.5)]),
                    ("Ngầm Độc Lực (Hidden Force)", [("attack_pct", [], 2.5)]),
                    ("Liên Khớp (Linked Gears)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Ám Khí (Chain-Trigger Concealed Volley)", "Chain-Trigger Concealed Volley", "major",
                             "When you fire an art, trigger 1 concealed mechanism hit (c_trig 0.38) and gain +10% critical chance for 3 s."),
                "minors": [
                    eff("Thay Đạn Nhanh (Quick Reload)", "Quick Reload", "minor", "+8% art speed."),
                    eff("Lực Lò Xo (Spring Tension)", "Spring Tension", "minor", "+8% attack."),
                ],
            },
        ],
        "capstones": [
            cap("hu_chieu", "Hư Chiêu Tàng Sát (Feint Concealing Death)", "Feint Concealing Death", 'keystone',
                "Every concealed free hit deals +30% more damage and applies 1 Sundered stack for 4 s.",
                "Your direct basic hit damage is reduced by 10%"),
            cap("tu_tuyet", "Vô Ảnh Đoạt Mệnh (Shadowless Mechanism Kill)", "Shadowless Mechanism Kill", 'keystone',
                "Your critical hits ignore block and bypass 30% of the foe's ward.",
                "Your max health is reduced by 12%"),
            cap("thien_co_van_bien", "Bách Bảo Hạp (Hundred-Mechanism Box)", "Hundred-Mechanism Box", 'keystone',
                "Every 4th hit triggers two sequential concealed micro-hits (c_trig 0.30 each, once per 2 s).",
                "Cannot gain defense above +15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 219. Song Nhận Đạo — Way of Twin Blades (arms)
    # ------------------------------------------------------------------
    {
        "id": "song_kiem",
        "name": "Song Nhận Đạo",
        "title": "Tả Hữu Song Nhận",
        "gloss": "Way of Twin Blades",
        "summary": "Odd/even strike polarity: left blade sunders armor, right blade delivers lethal crits.",
        "category": "arms",
        "accent": "#E67E66",
        "req": {},
        "silhouette": "sil_song_kiem",
        "road_name": "Song Nhận Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Song Nhận (First Glimpse of Twin Blades)",
        "theme_stats": [
            "basic_speed_pct", "crit_chance_pct", "crit_damage_pct", "pierce_pct",
            "attack_pct", "evade_pct", "accuracy_pct", "linh_luc_on_crit_pct",
        ],
        "facets": [
            {
                "id": "ta_nhan", "name": "Tả Nhận", "gloss": "Left Sunder Blade",
                "small_name": "Tả Khí", "small": [("pierce_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tả Phá (Left Cleave)", [("pierce_pct", [], 2.5)]),
                    ("Mở Thế (Open the Guard)", [("attack_pct", [], 2.5)]),
                    ("Chém Ngang (Cross Cut)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tả Nhận Phá Giáp (Left Blade Sundering)", "Left Blade Sundering", "major",
                             "Odd-numbered hits (Left Blade) apply 1 Sundered stack for 4 s and gain +15% armor penetration."),
                "minors": [
                    eff("Lưỡi Trái Nặng (Heavy Left Edge)", "Heavy Left Edge", "minor", "+8% pierce."),
                    eff("Đánh Vào Giáp (Armor-Seeking Cut)", "Armor-Seeking Cut", "minor", "+8% attack."),
                ],
            },
            {
                "id": "huu_nhan", "name": "Hữu Nhận", "gloss": "Right Crit Blade",
                "small_name": "Hữu Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Hữu Sát (Right Edge Kill)", [("crit_chance_pct", [], 2.0)]),
                    ("Đoạt Mệnh (Lethal Follow)", [("crit_damage_pct", [], 3.0)]),
                    ("Chém Chéo (Cross-Slash)", [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Hữu Nhận Tất Sát (Right Blade Lethal Crit)", "Right Blade Lethal Crit", "major",
                             "Even-numbered hits (Right Blade) gain +25% critical chance and +30% critical damage."),
                "minors": [
                    eff("Lưỡi Phải Bén (Keen Right Edge)", "Keen Right Edge", "minor", "+6% critical chance."),
                    eff("Nhân Đôi Vết Chém (Deepen the Cut)", "Deepen the Cut", "minor", "+12% critical damage."),
                ],
            },
            {
                "id": "song_luu", "name": "Song Lưu", "gloss": "Alternating Flow",
                "small_name": "Lưu Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Luân Phiên (Swift Alternation)", [("basic_speed_pct", [], 2.5)]),
                    ("Không Kẽ Hở (Seamless Tempo)", [("accuracy_pct", [], 2.5)]),
                    ("Song Ảnh (Twin Blur)", [("basic_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Âm Dương Song Chuyển (Twin-Blade Polarity Flow)", "Twin-Blade Polarity Flow", "major",
                             "Every time you alternate from Left to Right Blade, gain +6% basic speed for 4 s (stacks up to 4 times)."),
                "minors": [
                    eff("Đổi Tay Nhanh (Quick Hand-Swap)", "Quick Hand-Swap", "minor", "+8% basic speed."),
                    eff("Mắt Theo Song Đao (Twin-Edge Sight)", "Twin-Edge Sight", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "ho_than_song", "name": "Song Thủ", "gloss": "Cross-Parry",
                "small_name": "Thủ Khí", "small": [("evade_pct", [], 1.5), ("linh_luc_on_crit_pct", [], 1.0)],
                "notables": [
                    ("Gạt Đôi (Twin Deflect)", [("evade_pct", [], 2.5)]),
                    ("Hấp Khí (Blade Breath)", [("linh_luc_on_crit_pct", [], 2.5)]),
                    ("Lách Thân (Weaving Step)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Song Nhận Giao Phong (Crossed-Blade Riposte)", "Crossed-Blade Riposte", "major",
                             "When you evade an attack, strike back with a twin-blade riposte (c_trig 0.42, once per 1.2 s)."),
                "minors": [
                    eff("Bước Chéo (Cross-Step)", "Cross-Step", "minor", "+5% evade."),
                    eff("Tụ Linh Qua Lưỡi (Qi on the Edge)", "Qi on the Edge", "minor", "Your crits restore 1.5% max qi (once per 1 s)."),
                ],
            },
            {
                "id": "giao_nhan", "name": "Giao Nhận", "gloss": "Scissor Convergence",
                "small_name": "Giao Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Khép Kéo (Scissor Snap)", [("attack_pct", [], 2.5)]),
                    ("Đoạt Thế (Seize Tempo)", [("crit_chance_pct", [], 2.0)]),
                    ("Song Khí Hợp Nhất (Twin Qi Union)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Song Nhận Hợp Bích (Paired-Edge Convergence)", "Paired-Edge Convergence", "major",
                             "When you crit on an even Right Blade hit, trigger a bonus Left Blade cut (c_trig 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Song Đao Tề Tiến (Twin Advance)", "Twin Advance", "minor", "+8% attack."),
                    eff("Luyện Song Thủ (Ambidextrous Drill)", "Ambidextrous Drill", "minor", "Gain +8% technique mastery speed."),
                ],
            },
        ],
        "capstones": [
            cap("ta_nhan", "Tả Phá Hữu Sát (Left Sunders, Right Slays)", "Left Sunders, Right Slays", 'keystone',
                "Right Blade hits against Sundered foes deal +30% more damage and bypass 20% ward.",
                "You cannot equip or trigger ward shields above 10% max health"),
            cap("huu_nhan", "Song Nhận Loạn Vũ (Twin-Blade Tempest)", "Twin-Blade Tempest", 'keystone',
                "Every 6th hit fires an art-speed twin slash (c_trig 0.50) that applies Bleed for 4 s.",
                "Your defense is reduced by 15%"),
            cap("song_luu", "Tâm Ý Tương Thông (One Heart, Two Blades)", "One Heart, Two Blades", 'keystone',
                "At 4 stacks of Twin-Blade Polarity Flow, your basic hits gain +15% critical chance and ignore 25% of foe evade.",
                "Your art cost is increased by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 220. Trượng Đạo — Way of the Zen Scepter (arms)
    # ------------------------------------------------------------------
    {
        "id": "truong_staff",
        "name": "Trượng Đạo",
        "title": "Thiền Trượng Trấn Địa",
        "gloss": "Way of the Zen Scepter",
        "summary": "Earth-planting shock rings that pacify debuffs and anchor steady defense.",
        "category": "arms",
        "accent": "#C9B08A",
        "req": {},
        "silhouette": "sil_truong_staff",
        "road_name": "Thiền Trượng Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Trượng (First Glimpse of the Zen Scepter)",
        "theme_stats": [
            "defense_pct", "status_resist_pct", "block_rating", "khi_huyet_pct",
            "resist_pct", "attack_pct", "healing_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "cham_dia", "name": "Chạm Địa", "gloss": "Earth-Planting Ring",
                "small_name": "Địa Khí", "small": [("defense_pct", [], 2.5), ("khi_huyet_pct", [], 3.5)],
                "notables": [
                    ("Cắm Trượng (Plant the Scepter)", [("defense_pct", [], 3.0)]),
                    ("Rễ Đất (Earth-Bound Root)", [("khi_huyet_pct", [], 3.0)]),
                    ("Chấn Địa (Ground Shock)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tích Trượng Chấn Địa (Earth-Planting Shock Ring)", "Earth-Planting Shock Ring", "major",
                             "Every 4th hit plants the scepter into the earth, granting +12% defense for 4 s and applying 1 Pressed stack to the foe."),
                "minors": [
                    eff("Đầu Trượng Nặng (Weighted Ferrule)", "Weighted Ferrule", "minor", "+8% defense."),
                    eff("Thế Bàn Thạch (Bedrock Stance)", "Bedrock Stance", "minor", "+6% max health."),
                ],
            },
            {
                "id": "khuyen_hoa", "name": "Khuyến Hóa", "gloss": "Pacifying Ring",
                "small_name": "Hóa Khí", "small": [("defense_pct", [], 2.5), ("status_resist_pct", [], 5.0)],
                "notables": [
                    ("Vòng Thiền (Zen Ring)", [("status_resist_pct", [], 3.0), ("defense_pct", [], 1.5)]),
                    ("Tĩnh Khí (Still Breath)", [("defense_pct", [], 3.0)]),
                    ("An Định (Calm Center)", [("status_resist_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Kim Hoàn Tịnh Hóa (Purifying Scepter Ring)", "Purifying Scepter Ring", "major",
                             "Every 6 s, the scepter rings chime to cleanse 1 debuff from you and restore 4% max health."),
                "minors": [
                    eff("Tâm Bất Nhiễm (Untainted Mind)", "Untainted Mind", "minor", "+12% status resistance."),
                    eff("Đạo Tâm Vững (Steady Dao Heart)", "Steady Dao Heart", "minor", "+3 dao tam."),
                ],
            },
            {
                "id": "thien_tue", "name": "Thiền Thủ", "gloss": "Staff Barrier",
                "small_name": "Thủ Khí", "small": [("block_rating", [], 5.0), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Hoành Trượng (Cross-Staff Guard)", [("block_rating", [], 3.0)]),
                    ("Che Thân (Scepter Bulwark)", [("defense_pct", [], 3.0)]),
                    ("Vững Vàng (Unshaken Frame)", [("block_rating", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hoành Trượng Định Sơn (Mountain-Settling Staff Guard)", "Mountain-Settling Staff Guard", "major",
                             "When you block an attack, gain 5% max health as body shield and reduce incoming damage by 10% for 3 s (once per 2 s)."),
                "minors": [
                    eff("Cán Gỗ Thiết (Ironwood Shaft)", "Ironwood Shaft", "minor", "+10% block rating."),
                    eff("Hộ Mệnh (Steady Recovery)", "Steady Recovery", "minor", "+10% healing."),
                ],
            },
            {
                "id": "hang_ma", "name": "Hàng Ma", "gloss": "Subduing Strike",
                "small_name": "Hàng Khí", "small": [("attack_pct", [], 2.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Phá Tà (Dispel Illusions)", [("attack_pct", [], 3.0)]),
                    ("Chính Khí (Righteous Aura)", [("attack_pct", [], 2.5), ("resist_pct", [], 2.0)]),
                    ("Trượng Nặng (Subduing Blow)", [("attack_pct", [], 2.0), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Hàng Ma Tích Trượng (Demon-Subduing Scepter Blow)", "Demon-Subduing Scepter Blow", "major",
                             "Your hits against foes with buffs strip 1 buff stack and deal +18% damage (once per 3 s)."),
                "minors": [
                    eff("Trọng Lực Trượng (Heavy Scepter Sweep)", "Heavy Scepter Sweep", "minor", "+8% attack."),
                    eff("Kháng Tà (Staff-Ward Aegis)", "Staff-Ward Aegis", "minor", "+10% resistance."),
                ],
            },
            {
                "id": "van_hanh", "name": "Vân Du", "gloss": "Pilgrim Stride",
                "small_name": "Du Khí", "small": [("khi_huyet_pct", [], 3.5), ("status_resist_pct", [], 5.0)],
                "notables": [
                    ("Bước Thiền (Pilgrim Pace)", [("khi_huyet_pct", [], 3.5)]),
                    ("Thân Tĩnh (Composed Step)", [("status_resist_pct", [], 4.5)]),
                    ("Dưỡng Sinh (Vital Endurance)", [("healing_pct", [], 2.0), ("defense_pct", [], 1.0)]),
                ],
                "major": eff("Vạn Lý Thiền Hành (Ten-Thousand-Li Pilgrim Step)", "Ten-Thousand-Li Pilgrim Step", "major",
                             "Every pulse, if you have not been stunned or silenced, gain +2% attack and +2% defense (stacks up to 6 times)."),
                "minors": [
                    eff("Tịnh Tâm Dưỡng Khí (Quiet Breath)", "Quiet Breath", "minor", "+8% healing."),
                    eff("Hành Cước Tăng (Wandering Pilgrim)", "Wandering Pilgrim", "minor", "Gain +10% travel speed on the world map."),
                ],
            },
        ],
        "capstones": [
            cap("cham_dia", "Trượng Trấn Sơn Hà (Scepter Anchoring Mountains)", "Scepter Anchoring Mountains", 'keystone',
                "You become unmoved against knockback/displacement and take 16% less damage while above 50% health.",
                "Your evade is set to 0%"),
            cap("khuyen_hoa", "Tịnh Thế Kim Hoàn (World-Pacifying Golden Rings)", "World-Pacifying Golden Rings", 'keystone',
                "Whenever you cleanse a debuff, unleash a shock ring dealing 35% return damage and healing 5% max health (once per 2 s).",
                "Your critical damage is reduced by 25%"),
            cap("hang_ma", "Bất Động Minh Vương Trượng (Unshaken Subduing Scepter)", "Unshaken Subduing Scepter", 'keystone',
                "Every 5th hit triggers a heavy shockwave (c_trig 0.55) that strips 1 buff and applies Stagnation for 3 s.",
                "Your basic speed is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 221. Nỏ Đạo — Way of the Repeating Arbalest (arms)
    # ------------------------------------------------------------------
    {
        "id": "no_crossbow",
        "name": "Nỏ Đạo",
        "title": "Liên Nỏ Phá Giáp",
        "gloss": "Way of the Repeating Arbalest",
        "summary": "Loads a bolt magazine counter to unleash rapid armor-piercing salvo bursts.",
        "category": "arms",
        "accent": "#8AA8C7",
        "req": {},
        "silhouette": "sil_no_crossbow",
        "road_name": "Liên Nỏ Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Nỏ (First Glimpse of the Repeating Arbalest)",
        "theme_stats": [
            "pierce_pct", "accuracy_pct", "basic_speed_pct", "attack_pct",
            "crit_chance_pct", "resist_pen_pct", "art_speed_pct", "crit_damage_pct",
        ],
        "facets": [
            {
                "id": "nap_ten", "name": "Nạp Tiễn", "gloss": "Bolt Magazine",
                "small_name": "Nạp Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Hộp Tên (Bolt Box)", [("basic_speed_pct", [], 2.5)]),
                    ("Lên Dây (Cock the String)", [("accuracy_pct", [], 2.5)]),
                    ("Nạp Nhanh (Swift Reload)", [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Liên Nỏ Nạp Hộp (Repeating Bolt Magazine)", "Repeating Bolt Magazine", "major",
                             "Each hit loads 1 Bolt into your magazine (cap 5); at 5 Bolts, empty the magazine to fire a rapid 2-bolt salvo (c_trig 0.35 each) with +15% pierce."),
                "minors": [
                    eff("Dây Cung Căng (Taut Bowstring)", "Taut Bowstring", "minor", "+8% basic speed."),
                    eff("Đường Ngắm Thẳng (Straight Rail)", "Straight Rail", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "pha_giap_ten", "name": "Phá Giáp Tiễn", "gloss": "Bodkin Bolt",
                "small_name": "Tiễn Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Mũi Tên Thép (Steel Bodkin)", [("pierce_pct", [], 2.5)]),
                    ("Xuyên Khiên (Shield-Bore)", [("resist_pen_pct", [], 2.5)]),
                    ("Mũi Nặng (Heavy Quarrel)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Trọng Nỏ Xuyên Giáp (Heavy Bodkin Penetration)", "Heavy Bodkin Penetration", "major",
                             "Your hits gain +16% armor penetration and +14% ward bypass."),
                "minors": [
                    eff("Bắn Thủng (Bore Through)", "Bore Through", "minor", "+10% pierce."),
                    eff("Phá Lớp Chắn (Split the Buckler)", "Split the Buckler", "minor", "Your crits apply 1 Sundered stack for 3 s (once per 1.5 s)."),
                ],
            },
            {
                "id": "lien_xa", "name": "Liên Xạ", "gloss": "Rapid Trigger",
                "small_name": "Xạ Khí", "small": [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Cò Nhạy (Hair-Trigger Lever)", [("art_speed_pct", [], 2.5)]),
                    ("Bắn Chụm (Tight Grouping)", [("crit_chance_pct", [], 2.0)]),
                    ("Bắn Liên Thanh (Volley Cadence)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Liên Châu Xạ Kích (Rapid Lever Burst)", "Rapid Lever Burst", "major",
                             "When you fire an art, immediately load 2 Bolts into your magazine and gain +12% basic speed for 4 s."),
                "minors": [
                    eff("Bật Cò Nhanh (Quick Lever)", "Quick Lever", "minor", "+8% art speed."),
                    eff("Nhắm Điểm Yếu (Vital Sight)", "Vital Sight", "minor", "+6% critical chance."),
                ],
            },
            {
                "id": "vien_xa", "name": "Viễn Xạ", "gloss": "Long-Range Sight",
                "small_name": "Viễn Khí", "small": [("accuracy_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Ngắm Xa (Distant Mark)", [("accuracy_pct", [], 2.5)]),
                    ("Xuyên Gió (Wind-Cutting Bolt)", [("crit_damage_pct", [], 3.0)]),
                    ("Điểm Chuẩn (Zeroed Sight)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Bách Bộ Xuyên Dương (Hundred-Pace Precision Bolt)", "Hundred-Pace Precision Bolt", "major",
                             "Your hits ignore 30% of the foe's evade and deal +15% critical damage."),
                "minors": [
                    eff("Cánh Tên Thẳng (True Fletching)", "True Fletching", "minor", "+12% critical damage."),
                    eff("Chế Tạo Nỏ (Arbalest Craft)", "Arbalest Craft", "minor", "+8% refining success."),
                ],
            },
            {
                "id": "ap_che", "name": "Áp Chế", "gloss": "Suppressive Volley",
                "small_name": "Áp Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Mưa Tên (Bolt Hail)", [("attack_pct", [], 2.5)]),
                    ("Đè Thế (Pinning Fire)", [("pierce_pct", [], 2.5)]),
                    ("Không Cho Tiến (Wall of Bolts)", [("attack_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Mưa Tiễn Áp Chế (Suppressive Bolt Hail)", "Suppressive Bolt Hail", "major",
                             "Each salvo bolt from your magazine applies 1 Snared stack for 3 s and 1 Exposed stack for 3 s."),
                "minors": [
                    eff("Lực Dây Nỏ (Draw Weight)", "Draw Weight", "minor", "+8% attack."),
                    eff("Khóa Bước (Pin the Stride)", "Pin the Stride", "minor", "Hits against Snared foes deal +10% damage."),
                ],
            },
        ],
        "capstones": [
            cap("nap_ten", "Thập Liên Thần Nỏ (Ten-Bolt Repeating Arbalest)", "Ten-Bolt Repeating Arbalest", 'keystone',
                "Your Repeating Bolt Magazine fires 3 bolts on release instead of 2 and each bolt deals +18% more damage.",
                "Your evade is reduced by 15%"),
            cap("pha_giap_ten", "Phá Thành Trọng Tiễn (Siege-Breaker Quarrel)", "Siege-Breaker Quarrel", 'keystone',
                "Every 4th hit fires a heavy siege quarrel (c_trig 0.50) that ignores block and bypasses 35% of ward.",
                "Your basic speed is reduced by 10%"),
            cap("lien_xa", "Vô Tận Tiễn Hạp (Bottomless Bolt Case)", "Bottomless Bolt Case", 'keystone',
                "At combat start, begin with a full 5-Bolt magazine and gain +20% opening haste for 4 s.",
                "Your max health is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 222. Cước Đạo — Way of Shadowless Kick (arms)
    # ------------------------------------------------------------------
    {
        "id": "cuoc_kick",
        "name": "Cước Đạo",
        "title": "Vô Ảnh Liên Hoàn Cước",
        "gloss": "Way of Shadowless Kick",
        "summary": "Whirlwind chaining kick momentum that knocks foes off-guard.",
        "category": "arms",
        "accent": "#E091B8",
        "req": {},
        "silhouette": "sil_cuoc_kick",
        "road_name": "Vô Ảnh Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Cước (First Glimpse of Shadowless Kick)",
        "theme_stats": [
            "basic_speed_pct", "evade_pct", "crit_chance_pct", "attack_pct",
            "accuracy_pct", "pierce_pct", "crit_damage_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "lien_hoan_cuoc", "name": "Liên Hoàn", "gloss": "Chain Momentum",
                "small_name": "Liên Khí", "small": [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Đá Nối (Follow-Through Kick)", [("basic_speed_pct", [], 2.5)]),
                    ("Quấn Thế (Momentum Build)", [("attack_pct", [], 2.5)]),
                    ("Liên Cước (Unbroken Chain)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Cước Thế (Shadowless Chain Momentum)", "Shadowless Chain Momentum", "major",
                             "Each hit grants 1 Kick Momentum stack (cap 6, +4% basic speed and +4% attack per stack)."),
                "minors": [
                    eff("Xoay Hông Nhanh (Swift Hip Turn)", "Swift Hip Turn", "minor", "+8% basic speed."),
                    eff("Đà Cước (Kick Momentum)", "Kick Momentum", "minor", "+8% attack."),
                ],
            },
            {
                "id": "toan_phong", "name": "Toàn Phong", "gloss": "Whirlwind Sweep",
                "small_name": "Phong Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Quét Gió (Whirlwind Sweep)", [("evade_pct", [], 2.5)]),
                    ("Lốc Xoáy (Spinning Heel)", [("basic_speed_pct", [], 2.5)]),
                    ("Thân Nhẹ (Wind-Footed)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Toàn Phong Tảo Diệp (Whirlwind Leaf-Sweep)", "Whirlwind Leaf-Sweep", "major",
                             "Every 3rd hit knocks the foe Off-Guard for 3 s and grants +8% evade for 3 s."),
                "minors": [
                    eff("Né Bằng Bộ Pháp (Footwork Evade)", "Footwork Evade", "minor", "+6% evade."),
                    eff("Quét Ngã (Ankle Sweep)", "Ankle Sweep", "minor", "Your crits apply 1 Snared stack for 2.5 s (once per 1.5 s)."),
                ],
            },
            {
                "id": "vo_anh", "name": "Vô Ảnh", "gloss": "Shadowless Snap",
                "small_name": "Ảnh Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Đá Không Bóng (Shadowless Snap)", [("crit_chance_pct", [], 2.0)]),
                    ("Bắt Gót (Heel Catch)", [("accuracy_pct", [], 2.5)]),
                    ("Tật Cước (Flash Kick)", [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Vô Ảnh Tật Cước (Shadowless Flash Kick)", "Shadowless Flash Kick", "major",
                             "Against Off-Guard foes, your hits gain +20% critical chance and trigger a bonus follow-up kick (c_trig 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Mũi Chân Nhọn (Pointed Toe)", "Pointed Toe", "minor", "+8% pierce."),
                    eff("Bật Đá (Snap Strike)", "Snap Strike", "minor", "+6% critical chance."),
                ],
            },
            {
                "id": "thien_can", "name": "Thiên Cân", "gloss": "Falling Axe-Kick",
                "small_name": "Phách Khí", "small": [("pierce_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Bổ Gót (Heel Axe-Drop)", [("crit_damage_pct", [], 3.0)]),
                    ("Xuyên Đỡ (Kick Through Guard)", [("pierce_pct", [], 2.5)]),
                    ("Trọng Cước (Crushing Heel)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Cân Trụy Cước (Sky-Weight Axe Kick)", "Sky-Weight Axe Kick", "major",
                             "At 6 stacks of Kick Momentum, consume them on your next hit to deal +35% more damage and apply Sundered for 4 s."),
                "minors": [
                    eff("Gót Cứng (Iron Heel)", "Iron Heel", "minor", "+12% critical damage."),
                    eff("Đạp Vỡ Khiên (Guard-Breaking Kick)", "Guard-Breaking Kick", "minor", "+10% armor penetration."),
                ],
            },
            {
                "id": "khinh_than", "name": "Khinh Thân", "gloss": "Airborne Stride",
                "small_name": "Khinh Khí", "small": [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Đạp Không (Air-Step)", [("evade_pct", [], 2.5)]),
                    ("Chuyển Thế (Fluid Transition)", [("art_speed_pct", [], 2.5)]),
                    ("Phi Cước (Soaring Kick)", [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Đạp Không Liên Kích (Air-Step Chain Kick)", "Air-Step Chain Kick", "major",
                             "When you evade an attack, gain 2 Kick Momentum stacks and +12% art speed for 3 s (once per 1.2 s)."),
                "minors": [
                    eff("Nhịp Chuyển Nhanh (Quick Transition)", "Quick Transition", "minor", "+8% art speed."),
                    eff("Chạy Đường Dài (Swift Footwork)", "Swift Footwork", "minor", "+10% travel speed on the world map."),
                ],
            },
        ],
        "capstones": [
            cap("lien_hoan_cuoc", "Cửu Chuyển Vô Ảnh Cước (Nine-Turn Shadowless Kick)", "Nine-Turn Shadowless Kick", 'keystone',
                "Kick Momentum no longer resets on Sky-Weight Axe Kick; instead, every 4th hit at max stacks fires a free whirlwind kick (c_trig 0.45).",
                "Cannot gain block rating above 10%"),
            cap("toan_phong", "Cuồng Phong Cuốn Lá (Gale-Force Whirlwind)", "Gale-Force Whirlwind", 'keystone',
                "Against Off-Guard foes, your hits ignore 30% of their evade and deal +24% more damage.",
                "Your defense is reduced by 15%"),
            cap("vo_anh", "Nhất Cước Đoạt Thế (Single Kick Breaks Stance)", "Single Kick Breaks Stance", 'keystone',
                "Your critical hits apply Off-Guard for 3 s and strip 1 buff stack from the foe (once per 2 s).",
                "Your max health is reduced by 12%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("kich_halberd", "Sky-Piercing Halberd"), ("chuong_bell", "Unbreakable Golden Bell")),
    (("tieu_dart", "First Dart Decides the Duel"), ("truong_staff", "Scepter Anchoring Mountains")),
    (("am_khi", "Feint Concealing Death"), ("cuoc_kick", "Single Kick Breaks Stance")),
    (("song_kiem", "Left Sunders, Right Slays"), ("no_crossbow", "Ten-Bolt Repeating Arbalest")),
    (("chuong_bell", "Unbreakable Golden Bell"), ("song_kiem", "Left Sunders, Right Slays")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("chuong_bell", "Unbreakable Golden Bell"): (["ward"], []),
    ("song_kiem", "Left Sunders, Right Slays"): ([], ["ward"]),
    ("truong_staff", "Scepter Anchoring Mountains"): ([], ["evade"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 215. kich_halberd ===
    "Crescent Armor Hook": _dao_eff(
        "kich_halberd",
        "Every 2nd hit hooks the foe's armor, applying 1 Hooked stack and 1 Sundered stack for 4 s.",
        [
            {"id": "eff:Crescent Armor Hook cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "kich_halberd_hook_cnt", "add": 1}}]},
            {"id": "eff:Crescent Armor Hook proc", "on": "hit_landed",
             "if": [{"read": "own.counter.kich_halberd_hook_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "kich_halberd_hook_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "hooked", "stacks": 1, "dur": 4}},
                    {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "kich_halberd_hook_cnt", "cap": 2}],
    ),
    "Shaft Snag": _dao_eff(
        "kich_halberd",
        "When your attack is blocked, apply 1 Off-Guard stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Shaft Snag", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Crescent Bevel": _dao_eff(
        "kich_halberd",
        "+10% armor penetration.",
        [{"id": "eff:Crescent Bevel", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Sweep-and-Lunge Cadence": _dao_eff(
        "kich_halberd",
        "Odd hits sweep (+15% ward bypass); even hits lunge (+22% damage and +12% pierce for that hit).",
        [
            {"id": "eff:Sweep-and-Lunge odd", "on": "hit_landed",
             "if": [{"read": "own.counter.kich_halberd_lunge_flag", "op": "==", "value": 0}],
             "do": [{"counter": {"id": "kich_halberd_lunge_flag", "set": 1}},
                    {"mod": {"bypass": 15, "for": 1}}]},
            {"id": "eff:Sweep-and-Lunge even", "on": "hit_landed",
             "if": [{"read": "own.counter.kich_halberd_lunge_flag", "op": "==", "value": 1}],
             "do": [{"counter": {"id": "kich_halberd_lunge_flag", "set": 0}},
                    {"mod": {"dmg_more": 22, "pierce": 12, "for": 1}}]},
        ],
        counters=[{"id": "kich_halberd_lunge_flag", "cap": 1}],
    ),
    "Deep Lunge": _dao_eff(
        "kich_halberd",
        "+8% pierce.",
        [{"id": "eff:Deep Lunge", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Long-Pole Reach": _dao_eff(
        "kich_halberd",
        "+10% accuracy.",
        [{"id": "eff:Long-Pole Reach", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Heavy-Plate Halberd Split": _dao_eff(
        "kich_halberd",
        "Against foes with Sundered, your hits deal +18% more damage and strip 1 buff stack (once per 2 s).",
        [{"id": "eff:Heavy-Plate Halberd Split", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 18, "for": 1}},
                 {"strip": {"target": "foe", "count": 1}}]}],
    ),
    "Hook-Blade Rend": _dao_eff(
        "kich_halberd",
        "+12% critical damage.",
        [{"id": "eff:Hook-Blade Rend", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Tempered Halberd Tip": _dao_eff(
        "kich_halberd",
        "+8% attack.",
        [{"id": "eff:Tempered Halberd Tip", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Halberd Cross-Parry": _dao_eff(
        "kich_halberd",
        "When you block an attack, immediately answer with a crescent counter-thrust (c_trig 0.45, once per 1.2 s).",
        [{"id": "eff:Halberd Cross-Parry", "on": "blocked", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c_trig": 0.45}}]}],
    ),
    "Deflect the Edge": _dao_eff(
        "kich_halberd",
        "+10% block rating.",
        [{"id": "eff:Deflect the Edge", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Anchored Heel": _dao_eff(
        "kich_halberd",
        "+6% max health.",
        [{"id": "eff:Anchored Heel", "on": "always", "do": [{"mod": {"L4": 6}}]}],
    ),
    "Overlord Halberd Momentum": _dao_eff(
        "kich_halberd",
        "Each hit against a Hooked or Sundered foe grants +5% attack for 5 s (stacks up to 4 times).",
        [
            {"id": "eff:Overlord Halberd Momentum stack", "on": "hit_landed",
             "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "kich_halberd_mom", "add": 1}}]},
            {"id": "eff:Overlord Halberd Momentum mod", "on": "always",
             "scale": {"read": "own.counter.kich_halberd_mom", "per": 1, "cap": 4},
             "do": [{"mod": {"L1": 5}}]},
        ],
        counters=[{"id": "kich_halberd_mom", "cap": 4}],
    ),
    "Swift Haft Turn": _dao_eff(
        "kich_halberd",
        "+8% basic speed.",
        [{"id": "eff:Swift Haft Turn", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Battlefield Bearing": _world_eff(
        "kich_halberd",
        "Tactical missions yield +10% mission income.",
        "missions",
    ),
    "Soul-Hooking Crescent": _dao_eff(
        "kich_halberd",
        "Each time you apply Hooked, deal +30% damage on your next hit and apply Exposed for 3 s (once per 2 s).",
        [{"id": "eff:Soul-Hooking Crescent", "on": "status_applied", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.hooked", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 30, "for": 1}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
    ),
    "Sky-Piercing Halberd": _dao_eff(
        "kich_halberd",
        "Even-numbered lunge hits ignore block and gain +30% armor penetration.",
        [{"id": "eff:Sky-Piercing Halberd", "on": "hit_landed",
          "if": [{"read": "own.counter.kich_halberd_lunge_flag", "op": "==", "value": 1}],
          "do": [{"mod": {"ignore_block": 1, "pen": 30, "for": 1}}]}],
    ),
    "Cross-Halberd Dominion": _dao_eff(
        "kich_halberd",
        "At 4 stacks of Overlord Halberd Momentum, your arts cost 20% less qi and deal +20% more damage.",
        [{"id": "eff:Cross-Halberd Dominion", "on": "always",
          "if": [{"read": "own.counter.kich_halberd_mom", "op": ">=", "value": 4}],
          "do": [{"mod": {"cost_red": 0.20, "dmg_more": 20}}]}],
    ),

    # === 216. tieu_dart ===
    "Opening Three-Dart Salvo": _dao_eff(
        "tieu_dart",
        "At the start of combat, gain +35% opening haste for 4 s and loose an immediate free dart hit (c_trig 0.45).",
        [
            {"id": "eff:Opening Three-Dart Salvo mod", "on": "always",
             "do": [{"mod": {"opening_haste": 35}}]},
            {"id": "eff:Opening Three-Dart Salvo hit", "on": "fight_start",
             "do": [{"free_hit": {"c_trig": 0.45}}]},
        ],
    ),
    "Sleeve-Hidden Darts": _dao_eff(
        "tieu_dart",
        "+10% basic speed.",
        [{"id": "eff:Sleeve-Hidden Darts", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Locked Sight": _dao_eff(
        "tieu_dart",
        "+10% accuracy.",
        [{"id": "eff:Locked Sight", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Barbed Blood-Dart": _dao_eff(
        "tieu_dart",
        "Your hits apply 1 Bleed stack for 5 s (once per 0.8 s); hitting a bleeding foe grants +12% pierce.",
        [
            {"id": "eff:Barbed Blood-Dart bleed", "on": "hit_landed", "limit": {"cooldown": 0.8},
             "do": [{"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 5}}]},
            {"id": "eff:Barbed Blood-Dart pierce", "on": "hit_landed",
             "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
             "do": [{"mod": {"pierce": 12, "for": 1}}]},
        ],
    ),
    "Reverse Barb": _dao_eff(
        "tieu_dart",
        "Your crits extend foe Bleed by 1 pulse (once per 1.5 s).",
        [{"id": "eff:Reverse Barb", "on": "crit", "limit": {"cooldown": 1.5},
          "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
          "do": [{"refresh": {"target": "foe", "id": "bleed", "dur": 1}}]}],
    ),
    "Honed Barb": _dao_eff(
        "tieu_dart",
        "+8% pierce.",
        [{"id": "eff:Honed Barb", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Kiting Backstep Dart": _dao_eff(
        "tieu_dart",
        "Whenever you evade an attack, fire a free dart hit (c_trig 0.40, once per 1 s) and gain +8% evade for 3 s.",
        [
            {"id": "eff:Kiting Backstep Dart hit", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.40}},
                    {"mod": {"evade": 8, "for": 3}}]},
        ],
    ),
    "Swift Retreat": _dao_eff(
        "tieu_dart",
        "+6% evade.",
        [{"id": "eff:Swift Retreat", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Forest Trailcraft": _dao_eff(
        "tieu_dart",
        "+12% escape chance.",
        [{"id": "eff:Forest Trailcraft", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "String-of-Pearls Dart Volley": _dao_eff(
        "tieu_dart",
        "Every 5 hits you land launch an extra free dart hit (c_trig 0.40) that is guaranteed to crit if the foe is bleeding.",
        [
            {"id": "eff:String-of-Pearls cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tieu_dart_volley_cnt", "add": 1}}]},
            {"id": "eff:String-of-Pearls proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tieu_dart_volley_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tieu_dart_volley_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.40}}]},
            {"id": "eff:String-of-Pearls crit", "on": "hit_landed",
             "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
             "do": [{"mod": {"crit": 15, "for": 1}}]},
        ],
        counters=[{"id": "tieu_dart_volley_cnt", "cap": 5}],
    ),
    "Supple Wrist": _dao_eff(
        "tieu_dart",
        "+6% critical chance.",
        [{"id": "eff:Supple Wrist", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Gap-Seeking Eye": _dao_eff(
        "tieu_dart",
        "+8% attack.",
        [{"id": "eff:Gap-Seeking Eye", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Wind-Borne Dart Scatter": _dao_eff(
        "tieu_dart",
        "Your hits gain +15% accuracy and apply 1 Snared stack for 3 s (once per 2 s).",
        [
            {"id": "eff:Wind-Borne Dart Scatter acc", "on": "always", "do": [{"mod": {"acc": 15}}]},
            {"id": "eff:Wind-Borne Dart Scatter snare", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Balanced Fletching": _dao_eff(
        "tieu_dart",
        "+10% status duration.",
        [{"id": "eff:Balanced Fletching", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Small-Game Precision": _world_eff(
        "tieu_dart",
        "+10% hunting yield during travels.",
        "hunting",
    ),
    "First Dart Decides the Duel": _dao_eff(
        "tieu_dart",
        "During the first 5 s of combat, your hits deal +28% more damage and have +20% critical chance.",
        [
            {"id": "eff:First Dart Decides the Duel state", "on": "fight_start",
             "do": [{"mod": {"dmg_more": 28, "crit": 20, "for": 5}}]},
        ],
    ),
    "Hundred-Barb Heart-Render": _dao_eff(
        "tieu_dart",
        "Against foes with 3 or more Bleed stacks, your hits ignore 25% of their ward and deal +22% more damage.",
        [{"id": "eff:Hundred-Barb Heart-Render", "on": "hit_landed",
          "if": [{"read": "foe.status.bleed", "op": ">=", "value": 3}],
          "do": [{"mod": {"bypass": 25, "dmg_more": 22, "for": 1}}]}],
    ),
    "Shadow-Step Dart Ghost": _dao_eff(
        "tieu_dart",
        "Evading an attack restores 2% max qi and grants +15% critical chance on your next hit (once per 1 s).",
        [{"id": "eff:Shadow-Step Dart Ghost", "on": "evaded", "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"pct_max": 2}},
                 {"mod": {"crit": 15, "for": 1}}]}],
    ),

    # === 217. chuong_bell ===
    "Golden Bell Barrier": _dao_eff(
        "chuong_bell",
        "At combat start, gain a ward shield equal to 18% max health; every 6 s, refresh 8% max health as ward.",
        [
            {"id": "eff:Golden Bell Barrier start", "on": "fight_start",
             "do": [{"shield": {"pct_max": 18, "kind": "ward"}}]},
            {"id": "eff:Golden Bell Barrier pulse", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"pct_max": 8, "kind": "ward"}}]},
        ],
    ),
    "Cast the Bell": _dao_eff(
        "chuong_bell",
        "+10% ward efficiency.",
        [{"id": "eff:Cast the Bell", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Bronze Wall": _dao_eff(
        "chuong_bell",
        "+8% defense.",
        [{"id": "eff:Bronze Wall", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Struck-Bell Concussion": _dao_eff(
        "chuong_bell",
        "Whenever you are hit while shielded by a ward or body shield, return 28% concussion damage and apply 1 Off-Guard stack (once per 1 s).",
        [{"id": "eff:Struck-Bell Concussion", "on": "was_hit", "limit": {"cooldown": 1.0},
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"return_damage": {"pct": 28}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "After-Ring": _dao_eff(
        "chuong_bell",
        "When your ward absorbs damage, gain 1.5% max qi (once per 1.5 s).",
        [{"id": "eff:After-Ring", "on": "ward_absorbed", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"pct_max": 1.5}}]}],
    ),
    "Taut Bell Rim": _dao_eff(
        "chuong_bell",
        "+8% body shield.",
        [{"id": "eff:Taut Bell Rim", "on": "always", "do": [{"mod": {"shield_hold": 8}}]}],
    ),
    "Mountain-Shaking Bell Ram": _dao_eff(
        "chuong_bell",
        "Every 4th hit you land rings the bell: deal +24% damage and gain 6% max health as ward.",
        [
            {"id": "eff:Mountain-Shaking Bell Ram cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "chuong_bell_ram_cnt", "add": 1}}]},
            {"id": "eff:Mountain-Shaking Bell Ram proc", "on": "hit_landed",
             "if": [{"read": "own.counter.chuong_bell_ram_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "chuong_bell_ram_cnt", "set": 0}},
                    {"mod": {"dmg_more": 24, "for": 1}},
                    {"shield": {"pct_max": 6, "kind": "ward"}}]},
        ],
        counters=[{"id": "chuong_bell_ram_cnt", "cap": 4}],
    ),
    "Striker Momentum": _dao_eff(
        "chuong_bell",
        "+8% attack.",
        [{"id": "eff:Striker Momentum", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Bell-Body Block": _dao_eff(
        "chuong_bell",
        "+10% block rating.",
        [{"id": "eff:Bell-Body Block", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Resonant Heart-Steadying Toll": _dao_eff(
        "chuong_bell",
        "When your shield breaks, cleanse 1 debuff and reduce incoming damage by 20% for 3 s (once per 6 s).",
        [
            {"id": "eff:Resonant Heart-Steadying Toll proc", "on": "shield_broken", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"target": "self", "count": 1}},
                    {"mod": {"dampen_taken": 20, "for": 3}}]},
        ],
    ),
    "Ward Off Discord": _dao_eff(
        "chuong_bell",
        "+10% resistance.",
        [{"id": "eff:Ward Off Discord", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Clear Chime": _dao_eff(
        "chuong_bell",
        "+12% cast ward duration.",
        [{"id": "eff:Clear Chime", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Nine-Heavens Bell Resonance": _dao_eff(
        "chuong_bell",
        "Whenever you fire an art, emit a bell wave that grants +12% defense for 4 s and applies 1 Pressed stack to the foe.",
        [
            {"id": "eff:Nine-Heavens Bell Resonance proc", "on": "art_fired",
             "do": [{"mod": {"L2": 12, "for": 4}},
                    {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Bronze Pulse": _dao_eff(
        "chuong_bell",
        "+6% max health.",
        [{"id": "eff:Bronze Pulse", "on": "always", "do": [{"mod": {"L4": 6}}]}],
    ),
    "Morning Bell": _world_eff(
        "chuong_bell",
        "During seclusion, gain +6% cultivation speed.",
        "seclusion",
    ),
    "Unbreakable Golden Bell": _dao_eff(
        "chuong_bell",
        "Your ward shields take 18% less damage and deal 35% return damage whenever struck.",
        [
            {"id": "eff:Unbreakable Golden Bell dr", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"dampen_taken": 18}}]},
            {"id": "eff:Unbreakable Golden Bell ret", "on": "ward_absorbed", "limit": {"cooldown": 0.8},
             "do": [{"return_damage": {"pct": 35}}]},
        ],
    ),
    "Lion-Roar Bell Shock": _dao_eff(
        "chuong_bell",
        "Every 3rd time you are hit, unleash a shockwave dealing 45% return damage and applying Silence for 1.5 s (once per 5 s).",
        [
            {"id": "eff:Lion-Roar Bell Shock cnt", "on": "was_hit",
             "do": [{"counter": {"id": "chuong_bell_roar_cnt", "add": 1}}]},
            {"id": "eff:Lion-Roar Bell Shock proc", "on": "was_hit", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.counter.chuong_bell_roar_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "chuong_bell_roar_cnt", "set": 0}},
                    {"return_damage": {"pct": 45}},
                    {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}}]},
        ],
        counters=[{"id": "chuong_bell_roar_cnt", "cap": 3}],
    ),
    "Bell-Ram Citadel Breaker": _dao_eff(
        "chuong_bell",
        "While you hold a ward shield, your hits deal +25% more damage and gain +15% pierce.",
        [{"id": "eff:Bell-Ram Citadel Breaker", "on": "hit_landed",
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"mod": {"dmg_more": 25, "pierce": 15, "for": 1}}]}],
    ),

    # === 218. am_khi ===
    "Feint-and-Concealed Strike": _dao_eff(
        "am_khi",
        "When your attack is blocked or evaded, trigger a concealed spring-hit (c_trig 0.42, once per 1.2 s) that bypasses block.",
        [
            {"id": "eff:Feint-and-Concealed blk", "on": "blocked", "limit": {"cooldown": 1.2},
             "do": [{"mod": {"ignore_block": 1, "for": 1}},
                    {"free_hit": {"c_trig": 0.42}}]},
            {"id": "eff:Feint-and-Concealed ev", "on": "was_evaded", "limit": {"cooldown": 1.2},
             "do": [{"mod": {"ignore_block": 1, "for": 1}},
                    {"free_hit": {"c_trig": 0.42}}]},
        ],
    ),
    "Sleeve Cover": _dao_eff(
        "am_khi",
        "+10% stealth.",
        [{"id": "eff:Sleeve Cover", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Eye the Seam": _dao_eff(
        "am_khi",
        "+10% accuracy.",
        [{"id": "eff:Eye the Seam", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Cocked-Spring Hidden Bolt": _dao_eff(
        "am_khi",
        "Every 3rd hit you land releases a concealed bolt (c_trig 0.40) that applies 1 Exposed stack for 3 s.",
        [
            {"id": "eff:Cocked-Spring cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "am_khi_spring_cnt", "add": 1}}]},
            {"id": "eff:Cocked-Spring proc", "on": "hit_landed",
             "if": [{"read": "own.counter.am_khi_spring_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "am_khi_spring_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.40}},
                    {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "am_khi_spring_cnt", "cap": 3}],
    ),
    "Sensitive Latch": _dao_eff(
        "am_khi",
        "+8% basic speed.",
        [{"id": "eff:Sensitive Latch", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Concealed Edge": _dao_eff(
        "am_khi",
        "+8% pierce.",
        [{"id": "eff:Concealed Edge", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Guard-Slipping Concealed Blade": _dao_eff(
        "am_khi",
        "Against foes with Exposed or Off-Guard, your hits gain +25% ward bypass and +15% critical chance.",
        [{"id": "eff:Guard-Slipping Concealed Blade", "on": "hit_landed",
          "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
          "do": [{"mod": {"bypass": 25, "crit": 15, "for": 1}}]}],
    ),
    "Surprise Snap": _dao_eff(
        "am_khi",
        "+6% critical chance.",
        [{"id": "eff:Surprise Snap", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Hidden Angle": _dao_eff(
        "am_khi",
        "+10% armor penetration.",
        [{"id": "eff:Hidden Angle", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Trip-Mechanism Counter": _dao_eff(
        "am_khi",
        "When you evade an attack, apply 1 Off-Guard stack to the attacker and fire a concealed dart (c_trig 0.35, once per 1.2 s).",
        [{"id": "eff:Trip-Mechanism Counter", "on": "evaded", "limit": {"cooldown": 1.2},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                 {"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Blurred Silhouette": _dao_eff(
        "am_khi",
        "+6% evade.",
        [{"id": "eff:Blurred Silhouette", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Fine Mechanism": _world_eff(
        "am_khi",
        "+8% refining success.",
        "refining",
    ),
    "Chain-Trigger Concealed Volley": _dao_eff(
        "am_khi",
        "When you fire an art, trigger 1 concealed mechanism hit (c_trig 0.38) and gain +10% critical chance for 3 s.",
        [
            {"id": "eff:Chain-Trigger Concealed Volley proc", "on": "art_fired",
             "do": [{"free_hit": {"c_trig": 0.38}},
                    {"mod": {"crit": 10, "for": 3}}]},
        ],
    ),
    "Quick Reload": _dao_eff(
        "am_khi",
        "+8% art speed.",
        [{"id": "eff:Quick Reload", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Spring Tension": _dao_eff(
        "am_khi",
        "+8% attack.",
        [{"id": "eff:Spring Tension", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Feint Concealing Death": _dao_eff(
        "am_khi",
        "Every concealed free hit deals +30% more damage and applies 1 Sundered stack for 4 s.",
        [{"id": "eff:Feint Concealing Death", "on": "hit_landed",
          "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 30, "for": 1}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Shadowless Mechanism Kill": _dao_eff(
        "am_khi",
        "Your critical hits ignore block and bypass 30% of the foe's ward.",
        [{"id": "eff:Shadowless Mechanism Kill", "on": "crit",
          "do": [{"mod": {"ignore_block": 1, "bypass": 30, "for": 1}}]}],
    ),
    "Hundred-Mechanism Box": _dao_eff(
        "am_khi",
        "Every 4th hit triggers two sequential concealed micro-hits (c_trig 0.30 each, once per 2 s).",
        [
            {"id": "eff:Hundred-Mechanism Box cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "am_khi_box_cnt", "add": 1}}]},
            {"id": "eff:Hundred-Mechanism Box proc", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.am_khi_box_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "am_khi_box_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.30}},
                    {"free_hit": {"c_trig": 0.30}}]},
        ],
        counters=[{"id": "am_khi_box_cnt", "cap": 4}],
    ),

    # === 219. song_kiem ===
    "Left Blade Sundering": _dao_eff(
        "song_kiem",
        "Odd-numbered hits (Left Blade) apply 1 Sundered stack for 4 s and gain +15% armor penetration.",
        [{"id": "eff:Left Blade Sundering", "on": "hit_landed",
          "if": [{"read": "own.counter.song_kiem_polarity", "op": "==", "value": 0}],
          "do": [{"counter": {"id": "song_kiem_polarity", "set": 1}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                 {"mod": {"pen": 15, "for": 1}}]}],
        counters=[{"id": "song_kiem_polarity", "cap": 1}],
    ),
    "Heavy Left Edge": _dao_eff(
        "song_kiem",
        "+8% pierce.",
        [{"id": "eff:Heavy Left Edge", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Armor-Seeking Cut": _dao_eff(
        "song_kiem",
        "+8% attack.",
        [{"id": "eff:Armor-Seeking Cut", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Right Blade Lethal Crit": _dao_eff(
        "song_kiem",
        "Even-numbered hits (Right Blade) gain +25% critical chance and +30% critical damage.",
        [{"id": "eff:Right Blade Lethal Crit", "on": "hit_landed",
          "if": [{"read": "own.counter.song_kiem_polarity", "op": "==", "value": 1}],
          "do": [{"counter": {"id": "song_kiem_polarity", "set": 0}},
                 {"mod": {"crit": 25, "crit_mult": 30, "for": 1}}]}],
        counters=[{"id": "song_kiem_polarity", "cap": 1}],
    ),
    "Keen Right Edge": _dao_eff(
        "song_kiem",
        "+6% critical chance.",
        [{"id": "eff:Keen Right Edge", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Deepen the Cut": _dao_eff(
        "song_kiem",
        "+12% critical damage.",
        [{"id": "eff:Deepen the Cut", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Twin-Blade Polarity Flow": _dao_eff(
        "song_kiem",
        "Every time you alternate from Left to Right Blade, gain +6% basic speed for 4 s (stacks up to 4 times).",
        [
            {"id": "eff:Twin-Blade Polarity Flow add", "on": "hit_landed",
             "if": [{"read": "own.counter.song_kiem_polarity", "op": "==", "value": 1}],
             "do": [{"counter": {"id": "song_kiem_flow", "add": 1}}]},
            {"id": "eff:Twin-Blade Polarity Flow mod", "on": "always",
             "scale": {"read": "own.counter.song_kiem_flow", "per": 1, "cap": 4},
             "do": [{"mod": {"basic_speed": 6}}]},
        ],
        counters=[{"id": "song_kiem_flow", "cap": 4}],
    ),
    "Quick Hand-Swap": _dao_eff(
        "song_kiem",
        "+8% basic speed.",
        [{"id": "eff:Quick Hand-Swap", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Twin-Edge Sight": _dao_eff(
        "song_kiem",
        "+10% accuracy.",
        [{"id": "eff:Twin-Edge Sight", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Crossed-Blade Riposte": _dao_eff(
        "song_kiem",
        "When you evade an attack, strike back with a twin-blade riposte (c_trig 0.42, once per 1.2 s).",
        [{"id": "eff:Crossed-Blade Riposte", "on": "evaded", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c_trig": 0.42}}]}],
    ),
    "Cross-Step": _dao_eff(
        "song_kiem",
        "+5% evade.",
        [{"id": "eff:Cross-Step", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Qi on the Edge": _dao_eff(
        "song_kiem",
        "Your crits restore 1.5% max qi (once per 1 s).",
        [{"id": "eff:Qi on the Edge", "on": "crit", "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"pct_max": 1.5}}]}],
    ),
    "Paired-Edge Convergence": _dao_eff(
        "song_kiem",
        "When you crit on an even Right Blade hit, trigger a bonus Left Blade cut (c_trig 0.35, once per 1.5 s).",
        [{"id": "eff:Paired-Edge Convergence", "on": "crit", "limit": {"cooldown": 1.5},
          "if": [{"read": "own.counter.song_kiem_polarity", "op": "==", "value": 0}],
          "do": [{"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Twin Advance": _dao_eff(
        "song_kiem",
        "+8% attack.",
        [{"id": "eff:Twin Advance", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Ambidextrous Drill": _world_eff(
        "song_kiem",
        "Gain +8% technique mastery speed.",
        "technique_mastery",
    ),
    "Left Sunders, Right Slays": _dao_eff(
        "song_kiem",
        "Right Blade hits against Sundered foes deal +30% more damage and bypass 20% ward.",
        [{"id": "eff:Left Sunders, Right Slays", "on": "hit_landed",
          "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 30, "bypass": 20, "for": 1}}]}],
    ),
    "Twin-Blade Tempest": _dao_eff(
        "song_kiem",
        "Every 6th hit fires an art-speed twin slash (c_trig 0.50) that applies Bleed for 4 s.",
        [
            {"id": "eff:Twin-Blade Tempest cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "song_kiem_tempest_cnt", "add": 1}}]},
            {"id": "eff:Twin-Blade Tempest proc", "on": "hit_landed",
             "if": [{"read": "own.counter.song_kiem_tempest_cnt", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "song_kiem_tempest_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.50}},
                    {"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "song_kiem_tempest_cnt", "cap": 6}],
    ),
    "One Heart, Two Blades": _dao_eff(
        "song_kiem",
        "At 4 stacks of Twin-Blade Polarity Flow, your basic hits gain +15% critical chance and ignore 25% of foe evade.",
        [{"id": "eff:One Heart, Two Blades", "on": "always",
          "if": [{"read": "own.counter.song_kiem_flow", "op": ">=", "value": 4}],
          "do": [{"mod": {"crit": 15, "acc": 25}}]}],
    ),

    # === 220. truong_staff ===
    "Earth-Planting Shock Ring": _dao_eff(
        "truong_staff",
        "Every 4th hit plants the scepter into the earth, granting +12% defense for 4 s and applying 1 Pressed stack to the foe.",
        [
            {"id": "eff:Earth-Planting Shock Ring cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "truong_staff_ring_cnt", "add": 1}}]},
            {"id": "eff:Earth-Planting Shock Ring proc", "on": "hit_landed",
             "if": [{"read": "own.counter.truong_staff_ring_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "truong_staff_ring_cnt", "set": 0}},
                    {"mod": {"L2": 12, "for": 4}},
                    {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "truong_staff_ring_cnt", "cap": 4}],
    ),
    "Weighted Ferrule": _dao_eff(
        "truong_staff",
        "+8% defense.",
        [{"id": "eff:Weighted Ferrule", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Bedrock Stance": _dao_eff(
        "truong_staff",
        "+6% max health.",
        [{"id": "eff:Bedrock Stance", "on": "always", "do": [{"mod": {"L4": 6}}]}],
    ),
    "Purifying Scepter Ring": _dao_eff(
        "truong_staff",
        "Every 6 s, the scepter rings chime to cleanse 1 debuff from you and restore 4% max health.",
        [{"id": "eff:Purifying Scepter Ring", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"target": "self", "count": 1}},
                 {"heal": {"pct_max": 4}}]}],
    ),
    "Untainted Mind": _dao_eff(
        "truong_staff",
        "+12% status resistance.",
        [{"id": "eff:Untainted Mind", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Steady Dao Heart": _world_eff(
        "truong_staff",
        "+3 dao tam.",
        "character_sheet",
    ),
    "Mountain-Settling Staff Guard": _dao_eff(
        "truong_staff",
        "When you block an attack, gain 5% max health as body shield and reduce incoming damage by 10% for 3 s (once per 2 s).",
        [
            {"id": "eff:Mountain-Settling Staff Guard proc", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"pct_max": 5, "kind": "body"}},
                    {"mod": {"dampen_taken": 10, "for": 3}}]},
        ],
    ),
    "Ironwood Shaft": _dao_eff(
        "truong_staff",
        "+10% block rating.",
        [{"id": "eff:Ironwood Shaft", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Steady Recovery": _dao_eff(
        "truong_staff",
        "+10% healing.",
        [{"id": "eff:Steady Recovery", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Demon-Subduing Scepter Blow": _dao_eff(
        "truong_staff",
        "Your hits against foes with buffs strip 1 buff stack and deal +18% damage (once per 3 s).",
        [{"id": "eff:Demon-Subduing Scepter Blow", "on": "hit_landed", "limit": {"cooldown": 3.0},
          "do": [{"strip": {"target": "foe", "count": 1}},
                 {"mod": {"dmg_more": 18, "for": 1}}]}],
    ),
    "Heavy Scepter Sweep": _dao_eff(
        "truong_staff",
        "+8% attack.",
        [{"id": "eff:Heavy Scepter Sweep", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Staff-Ward Aegis": _dao_eff(
        "truong_staff",
        "+10% resistance.",
        [{"id": "eff:Staff-Ward Aegis", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Ten-Thousand-Li Pilgrim Step": _dao_eff(
        "truong_staff",
        "Every pulse, if you have not been stunned or silenced, gain +2% attack and +2% defense (stacks up to 6 times).",
        [
            {"id": "eff:Ten-Thousand-Li Pilgrim Step add", "on": "pulse",
             "if": [{"read": "own.status.silence", "op": "==", "value": 0}],
             "do": [{"counter": {"id": "truong_staff_pilgrim", "add": 1}}]},
            {"id": "eff:Ten-Thousand-Li Pilgrim Step mod", "on": "always",
             "scale": {"read": "own.counter.truong_staff_pilgrim", "per": 1, "cap": 6},
             "do": [{"mod": {"L1": 2, "L2": 2}}]},
        ],
        counters=[{"id": "truong_staff_pilgrim", "cap": 6}],
    ),
    "Quiet Breath": _dao_eff(
        "truong_staff",
        "+8% healing.",
        [{"id": "eff:Quiet Breath", "on": "always", "do": [{"mod": {"healing": 8}}]}],
    ),
    "Wandering Pilgrim": _world_eff(
        "truong_staff",
        "Gain +10% travel speed on the world map.",
        "travel",
    ),
    "Scepter Anchoring Mountains": _dao_eff(
        "truong_staff",
        "You become unmoved against knockback/displacement and take 16% less damage while above 50% health.",
        [
            {"id": "eff:Scepter Anchoring Mountains unmoved", "on": "always", "do": [{"mod": {"unmoved": 1}}]},
            {"id": "eff:Scepter Anchoring Mountains dr", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"dampen_taken": 16}}]},
        ],
    ),
    "World-Pacifying Golden Rings": _dao_eff(
        "truong_staff",
        "Whenever you cleanse a debuff, unleash a shock ring dealing 35% return damage and healing 5% max health (once per 2 s).",
        [{"id": "eff:World-Pacifying Golden Rings", "on": "cleansed", "limit": {"cooldown": 2.0},
          "do": [{"return_damage": {"pct": 35}},
                 {"heal": {"pct_max": 5}}]}],
    ),
    "Unshaken Subduing Scepter": _dao_eff(
        "truong_staff",
        "Every 5th hit triggers a heavy shockwave (c_trig 0.55) that strips 1 buff and applies Stagnation for 3 s.",
        [
            {"id": "eff:Unshaken Subduing Scepter cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "truong_staff_subdue_cnt", "add": 1}}]},
            {"id": "eff:Unshaken Subduing Scepter proc", "on": "hit_landed",
             "if": [{"read": "own.counter.truong_staff_subdue_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "truong_staff_subdue_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.55}},
                    {"strip": {"target": "foe", "count": 1}},
                    {"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "truong_staff_subdue_cnt", "cap": 5}],
    ),

    # === 221. no_crossbow ===
    "Repeating Bolt Magazine": _dao_eff(
        "no_crossbow",
        "Each hit loads 1 Bolt into your magazine (cap 5); at 5 Bolts, empty the magazine to fire a rapid 2-bolt salvo (c_trig 0.35 each) with +15% pierce.",
        [
            {"id": "eff:Repeating Bolt Magazine load", "on": "hit_landed",
             "do": [{"counter": {"id": "no_crossbow_bolts", "add": 1}}]},
            {"id": "eff:Repeating Bolt Magazine salvo", "on": "hit_landed",
             "if": [{"read": "own.counter.no_crossbow_bolts", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "no_crossbow_bolts", "set": 0}},
                    {"mod": {"pierce": 15, "for": 1}},
                    {"free_hit": {"c_trig": 0.35}},
                    {"free_hit": {"c_trig": 0.35}}]},
        ],
        counters=[{"id": "no_crossbow_bolts", "cap": 5}],
    ),
    "Taut Bowstring": _dao_eff(
        "no_crossbow",
        "+8% basic speed.",
        [{"id": "eff:Taut Bowstring", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Straight Rail": _dao_eff(
        "no_crossbow",
        "+10% accuracy.",
        [{"id": "eff:Straight Rail", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Heavy Bodkin Penetration": _dao_eff(
        "no_crossbow",
        "Your hits gain +16% armor penetration and +14% ward bypass.",
        [{"id": "eff:Heavy Bodkin Penetration", "on": "always",
          "do": [{"mod": {"pen": 16, "bypass": 14}}]}],
    ),
    "Bore Through": _dao_eff(
        "no_crossbow",
        "+10% pierce.",
        [{"id": "eff:Bore Through", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Split the Buckler": _dao_eff(
        "no_crossbow",
        "Your crits apply 1 Sundered stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Split the Buckler", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]}],
    ),
    "Rapid Lever Burst": _dao_eff(
        "no_crossbow",
        "When you fire an art, immediately load 2 Bolts into your magazine and gain +12% basic speed for 4 s.",
        [
            {"id": "eff:Rapid Lever Burst proc", "on": "art_fired",
             "do": [{"counter": {"id": "no_crossbow_bolts", "add": 2}},
                    {"mod": {"basic_speed": 12, "for": 4}}]},
        ],
        counters=[{"id": "no_crossbow_bolts", "cap": 5}],
    ),
    "Quick Lever": _dao_eff(
        "no_crossbow",
        "+8% art speed.",
        [{"id": "eff:Quick Lever", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Vital Sight": _dao_eff(
        "no_crossbow",
        "+6% critical chance.",
        [{"id": "eff:Vital Sight", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Hundred-Pace Precision Bolt": _dao_eff(
        "no_crossbow",
        "Your hits ignore 30% of the foe's evade and deal +15% critical damage.",
        [{"id": "eff:Hundred-Pace Precision Bolt", "on": "always",
          "do": [{"mod": {"acc": 30, "crit_mult": 15}}]}],
    ),
    "True Fletching": _dao_eff(
        "no_crossbow",
        "+12% critical damage.",
        [{"id": "eff:True Fletching", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Arbalest Craft": _world_eff(
        "no_crossbow",
        "+8% refining success.",
        "refining",
    ),
    "Suppressive Bolt Hail": _dao_eff(
        "no_crossbow",
        "Each salvo bolt from your magazine applies 1 Snared stack for 3 s and 1 Exposed stack for 3 s.",
        [{"id": "eff:Suppressive Bolt Hail", "on": "hit_landed",
          "if": [{"read": "own.counter.no_crossbow_bolts", "op": "==", "value": 0}],
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
    ),
    "Draw Weight": _dao_eff(
        "no_crossbow",
        "+8% attack.",
        [{"id": "eff:Draw Weight", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Pin the Stride": _dao_eff(
        "no_crossbow",
        "Hits against Snared foes deal +10% damage.",
        [{"id": "eff:Pin the Stride", "on": "hit_landed",
          "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 10, "for": 1}}]}],
    ),
    "Ten-Bolt Repeating Arbalest": _dao_eff(
        "no_crossbow",
        "Your Repeating Bolt Magazine fires 3 bolts on release instead of 2 and each bolt deals +18% more damage.",
        [{"id": "eff:Ten-Bolt Repeating Arbalest", "on": "hit_landed",
          "if": [{"read": "own.counter.no_crossbow_bolts", "op": ">=", "value": 5}],
          "do": [{"mod": {"dmg_more": 18, "for": 1}},
                 {"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Siege-Breaker Quarrel": _dao_eff(
        "no_crossbow",
        "Every 4th hit fires a heavy siege quarrel (c_trig 0.50) that ignores block and bypasses 35% of ward.",
        [
            {"id": "eff:Siege-Breaker Quarrel cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "no_crossbow_siege_cnt", "add": 1}}]},
            {"id": "eff:Siege-Breaker Quarrel proc", "on": "hit_landed",
             "if": [{"read": "own.counter.no_crossbow_siege_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "no_crossbow_siege_cnt", "set": 0}},
                    {"mod": {"ignore_block": 1, "bypass": 35, "for": 1}},
                    {"free_hit": {"c_trig": 0.50}}]},
        ],
        counters=[{"id": "no_crossbow_siege_cnt", "cap": 4}],
    ),
    "Bottomless Bolt Case": _dao_eff(
        "no_crossbow",
        "At combat start, begin with a full 5-Bolt magazine and gain +20% opening haste for 4 s.",
        [
            {"id": "eff:Bottomless Bolt Case start", "on": "fight_start",
             "do": [{"counter": {"id": "no_crossbow_bolts", "set": 5}}]},
            {"id": "eff:Bottomless Bolt Case mod", "on": "always",
             "do": [{"mod": {"opening_haste": 20}}]},
        ],
        counters=[{"id": "no_crossbow_bolts", "cap": 5}],
    ),

    # === 222. cuoc_kick ===
    "Shadowless Chain Momentum": _dao_eff(
        "cuoc_kick",
        "Each hit grants 1 Kick Momentum stack (cap 6, +4% basic speed and +4% attack per stack).",
        [
            {"id": "eff:Shadowless Chain Momentum add", "on": "hit_landed",
             "do": [{"counter": {"id": "cuoc_kick_mom", "add": 1}}]},
            {"id": "eff:Shadowless Chain Momentum mod", "on": "always",
             "scale": {"read": "own.counter.cuoc_kick_mom", "per": 1, "cap": 6},
             "do": [{"mod": {"basic_speed": 4, "L1": 4}}]},
        ],
        counters=[{"id": "cuoc_kick_mom", "cap": 6}],
    ),
    "Swift Hip Turn": _dao_eff(
        "cuoc_kick",
        "+8% basic speed.",
        [{"id": "eff:Swift Hip Turn", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Kick Momentum": _dao_eff(
        "cuoc_kick",
        "+8% attack.",
        [{"id": "eff:Kick Momentum", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Whirlwind Leaf-Sweep": _dao_eff(
        "cuoc_kick",
        "Every 3rd hit knocks the foe Off-Guard for 3 s and grants +8% evade for 3 s.",
        [
            {"id": "eff:Whirlwind Leaf-Sweep cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "cuoc_kick_sweep_cnt", "add": 1}}]},
            {"id": "eff:Whirlwind Leaf-Sweep proc", "on": "hit_landed",
             "if": [{"read": "own.counter.cuoc_kick_sweep_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "cuoc_kick_sweep_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                    {"mod": {"evade": 8, "for": 3}}]},
        ],
        counters=[{"id": "cuoc_kick_sweep_cnt", "cap": 3}],
    ),
    "Footwork Evade": _dao_eff(
        "cuoc_kick",
        "+6% evade.",
        [{"id": "eff:Footwork Evade", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Ankle Sweep": _dao_eff(
        "cuoc_kick",
        "Your crits apply 1 Snared stack for 2.5 s (once per 1.5 s).",
        [{"id": "eff:Ankle Sweep", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 2.5}}]}],
    ),
    "Shadowless Flash Kick": _dao_eff(
        "cuoc_kick",
        "Against Off-Guard foes, your hits gain +20% critical chance and trigger a bonus follow-up kick (c_trig 0.35, once per 1.5 s).",
        [{"id": "eff:Shadowless Flash Kick", "on": "hit_landed", "limit": {"cooldown": 1.5},
          "if": [{"read": "foe.status.off_guard", "op": ">=", "value": 1}],
          "do": [{"mod": {"crit": 20, "for": 1}},
                 {"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Pointed Toe": _dao_eff(
        "cuoc_kick",
        "+8% pierce.",
        [{"id": "eff:Pointed Toe", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Snap Strike": _dao_eff(
        "cuoc_kick",
        "+6% critical chance.",
        [{"id": "eff:Snap Strike", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Sky-Weight Axe Kick": _dao_eff(
        "cuoc_kick",
        "At 6 stacks of Kick Momentum, consume them on your next hit to deal +35% more damage and apply Sundered for 4 s.",
        [{"id": "eff:Sky-Weight Axe Kick", "on": "hit_landed",
          "if": [{"read": "own.counter.cuoc_kick_mom", "op": ">=", "value": 6}],
          "do": [{"counter": {"id": "cuoc_kick_mom", "set": 0}},
                 {"mod": {"dmg_more": 35, "for": 1}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
        counters=[{"id": "cuoc_kick_mom", "cap": 6}],
    ),
    "Iron Heel": _dao_eff(
        "cuoc_kick",
        "+12% critical damage.",
        [{"id": "eff:Iron Heel", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Guard-Breaking Kick": _dao_eff(
        "cuoc_kick",
        "+10% armor penetration.",
        [{"id": "eff:Guard-Breaking Kick", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Air-Step Chain Kick": _dao_eff(
        "cuoc_kick",
        "When you evade an attack, gain 2 Kick Momentum stacks and +12% art speed for 3 s (once per 1.2 s).",
        [
            {"id": "eff:Air-Step Chain Kick proc", "on": "evaded", "limit": {"cooldown": 1.2},
             "do": [{"counter": {"id": "cuoc_kick_mom", "add": 2}},
                    {"mod": {"art_speed": 12, "for": 3}}]},
        ],
        counters=[{"id": "cuoc_kick_mom", "cap": 6}],
    ),
    "Quick Transition": _dao_eff(
        "cuoc_kick",
        "+8% art speed.",
        [{"id": "eff:Quick Transition", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Swift Footwork": _world_eff(
        "cuoc_kick",
        "+10% travel speed on the world map.",
        "travel",
    ),
    "Nine-Turn Shadowless Kick": _dao_eff(
        "cuoc_kick",
        "Kick Momentum no longer resets on Sky-Weight Axe Kick; instead, every 4th hit at max stacks fires a free whirlwind kick (c_trig 0.45).",
        [
            {"id": "eff:Nine-Turn Shadowless Kick cnt", "on": "hit_landed",
             "if": [{"read": "own.counter.cuoc_kick_mom", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "cuoc_kick_nine_cnt", "add": 1}}]},
            {"id": "eff:Nine-Turn Shadowless Kick proc", "on": "hit_landed",
             "if": [{"read": "own.counter.cuoc_kick_nine_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "cuoc_kick_nine_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45}}]},
        ],
        counters=[{"id": "cuoc_kick_nine_cnt", "cap": 4}],
    ),
    "Gale-Force Whirlwind": _dao_eff(
        "cuoc_kick",
        "Against Off-Guard foes, your hits ignore 30% of their evade and deal +24% more damage.",
        [{"id": "eff:Gale-Force Whirlwind", "on": "hit_landed",
          "if": [{"read": "foe.status.off_guard", "op": ">=", "value": 1}],
          "do": [{"mod": {"acc": 30, "dmg_more": 24, "for": 1}}]}],
    ),
    "Single Kick Breaks Stance": _dao_eff(
        "cuoc_kick",
        "Your critical hits apply Off-Guard for 3 s and strip 1 buff stack from the foe (once per 2 s).",
        [{"id": "eff:Single Kick Breaks Stance", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                 {"strip": {"target": "foe", "count": 1}}]}],
    ),
}


# ----------------------------------------------------------------------
# L10N
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "kich_halberd": {
        "name": "Kích Đạo",
        "title": "Phương Thiên Hoành Kích",
        "gloss": "Đạo của Nguyệt Kích",
        "summary": "Luân phiên quét ngang và đâm thẳng, dùng lưỡi câu móc giáp tước thế kết hợp mũi kích xuyên sâu.",
    },
    "tieu_dart": {
        "name": "Tiêu Đạo",
        "title": "Phi Tiêu Đoạt Mệnh",
        "gloss": "Đạo của Phi Tiêu",
        "summary": "Tiên phát phủ đầu, phi tiêu ngạnh ngược gây xuất huyết và thân pháp du kích né tránh linh hoạt.",
    },
    "chuong_bell": {
        "name": "Chung Đạo",
        "title": "Kim Chung Chấn Nhạc",
        "gloss": "Đạo của Kim Chung",
        "summary": "Hộ tráo kim chung cộng hưởng, mỗi khi chịu đòn lại phát xung chấn phản thương dội ngược vào địch.",
    },
    "am_khi": {
        "name": "Ám Khí Đạo",
        "title": "Cơ Quan Ẩn Sát",
        "gloss": "Đạo của Ám Khí",
        "summary": "Dùng hư chiêu che mắt để luồn đòn cơ quan ẩn dưới lớp phòng thủ của đối phương.",
    },
    "song_kiem": {
        "name": "Song Nhận Đạo",
        "title": "Tả Hữu Song Nhận",
        "gloss": "Đạo của Song Nhận",
        "summary": "Âm dương song nhận luân phiên: lưỡi trái phá giáp, lưỡi phải đoạt mạng bạo kích.",
    },
    "truong_staff": {
        "name": "Trượng Đạo",
        "title": "Thiền Trượng Trấn Địa",
        "gloss": "Đạo của Thiền Trượng",
        "summary": "Cắm trượng chấn địa phát vòng âm thanh tẩy bất lợi và giữ vững thế thủ như bàn thạch.",
    },
    "no_crossbow": {
        "name": "Nỏ Đạo",
        "title": "Liên Nỏ Phá Giáp",
        "gloss": "Đạo của Liên Nỏ",
        "summary": "Nạp đạn vào hộp liên nỏ rồi xả loạt tiễn xuyên giáp dồn dập.",
    },
    "cuoc_kick": {
        "name": "Cước Đạo",
        "title": "Vô Ảnh Liên Hoàn Cước",
        "gloss": "Đạo của Vô Ảnh Cước",
        "summary": "Liên hoàn cước pháp tích tụ đà xoay như toàn phong, đá văng thế đứng khiến địch thất thế.",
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
    # kich_halberd
    "Crescent Armor Hook": {"name": "Nguyệt Nha Đoạt Giáp", "summary": "Mỗi đòn thứ 2 móc vào giáp địch, gây 1 tầng Móc Câu và 1 tầng Phá Giáp trong 4 giây."},
    "Shaft Snag": {"name": "Móc Cán Kích", "summary": "Khi đòn đánh bị đỡ, gây 1 tầng Thất Thế trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Crescent Bevel": {"name": "Lưỡi Liềm Sắc", "summary": "Tăng 10% xuyên giáp."},
    "Sweep-and-Lunge Cadence": {"name": "Hoành Tảo Trực Thứ", "summary": "Đòn lẻ quét ngang (+15% bỏ qua hộ tráo); đòn chẵn đâm thẳng (+22% sát thương và +12% xuyên thủng)."},
    "Deep Lunge": {"name": "Đâm Sâu", "summary": "Tăng 8% xuyên thủng."},
    "Long-Pole Reach": {"name": "Thế Trường Binh", "summary": "Tăng 10% độ chính xác."},
    "Heavy-Plate Halberd Split": {"name": "Kích Phá Trọng Khải", "summary": "Gặp địch đang Phá Giáp, đòn đánh gây thêm 18% sát thương và tước 1 tầng tăng cường (tối đa mỗi 2 giây)."},
    "Hook-Blade Rend": {"name": "Đập Trúng Khe", "summary": "Tăng 12% sát thương bạo kích."},
    "Tempered Halberd Tip": {"name": "Rèn Mũi Kích", "summary": "Tăng 8% công kích."},
    "Halberd Cross-Parry": {"name": "Hoành Kích Hộ Thân", "summary": "Khi đỡ đòn thành công, phản kích ngay một mũi kích (tối đa mỗi 1,2 giây)."},
    "Deflect the Edge": {"name": "Gạt Đao", "summary": "Tăng 10% tỷ lệ đỡ đòn."},
    "Anchored Heel": {"name": "Đứng Vững", "summary": "Tăng 6% khí huyết tối đa."},
    "Overlord Halberd Momentum": {"name": "Phương Thiên Bá Kích", "summary": "Mỗi đòn trúng địch bị Móc Câu hoặc Phá Giáp tăng 5% công kích trong 5 giây (tối đa 4 tầng)."},
    "Swift Haft Turn": {"name": "Xoay Cán Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Battlefield Bearing": {"name": "Khí Thế Sa Trường", "summary": "Nhiệm vụ chiến sự tăng 10% thu nhập."},
    "Soul-Hooking Crescent": {"name": "Nhất Kích Đoạt Hồn", "summary": "Mỗi khi gây Móc Câu, đòn kế tiếp gây thêm 30% sát thương và khiến địch Lộ Sơ Hở trong 3 giây (tối đa mỗi 2 giây)."},
    "Sky-Piercing Halberd": {"name": "Phương Thiên Xuyên Giáp", "summary": "Đòn đâm chẵn bỏ qua đỡ đòn và tăng 30% xuyên giáp."},
    "Cross-Halberd Dominion": {"name": "Thập Tự Hoành Thiên", "summary": "Khi đủ 4 tầng Phương Thiên Bá Kích, pháp quyết giảm 20% tiêu hao linh lực và gây thêm 20% sát thương."},

    # tieu_dart
    "Opening Three-Dart Salvo": {"name": "Khai Cuộc Tam Tiêu", "summary": "Đầu trận tăng 35% tốc độ khai cuộc trong 4 giây và phóng ngay một mũi phi tiêu."},
    "Sleeve-Hidden Darts": {"name": "Giấu Tiêu Trong Áo", "summary": "Tăng 10% tốc độ đánh thường."},
    "Locked Sight": {"name": "Định Mục Tiêu", "summary": "Tăng 10% độ chính xác."},
    "Barbed Blood-Dart": {"name": "Đảo Ngạnh Huyết Tiêu", "summary": "Đòn đánh gây 1 tầng Xuất Huyết trong 5 giây (tối đa mỗi 0,8 giây); đánh trúng địch đang xuất huyết tăng 12% xuyên thủng."},
    "Reverse Barb": {"name": "Móc Ngược", "summary": "Bạo kích kéo dài Xuất Huyết của địch thêm 1 nhịp (tối đa mỗi 1,5 giây)."},
    "Honed Barb": {"name": "Mài Đầu Ngạnh", "summary": "Tăng 8% xuyên thủng."},
    "Kiting Backstep Dart": {"name": "Thoái Bộ Hồi Tiêu", "summary": "Khi né tránh thành công, phóng một mũi phi tiêu phản kích (tối đa mỗi 1 giây) và tăng 8% né tránh trong 3 giây."},
    "Swift Retreat": {"name": "Bước Lùi Nhanh", "summary": "Tăng 6% né tránh."},
    "Forest Trailcraft": {"name": "Đường Rừng Quen Thuộc", "summary": "Tăng 12% khả năng thoát thân."},
    "String-of-Pearls Dart Volley": {"name": "Liên Châu Phi Tiêu", "summary": "Mỗi 5 đòn trúng phóng thêm một mũi phi tiêu phụ, dễ bạo kích hơn khi địch đang xuất huyết."},
    "Supple Wrist": {"name": "Cổ Tay Dẻo", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Gap-Seeking Eye": {"name": "Nhắm Khe Hở", "summary": "Tăng 8% công kích."},
    "Wind-Borne Dart Scatter": {"name": "Ngự Phong Tán Tiêu", "summary": "Tăng 15% độ chính xác và gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 2 giây)."},
    "Balanced Fletching": {"name": "Cân Bằng Tiêu", "summary": "Tăng 10% thời hạn bất lợi gây ra."},
    "Small-Game Precision": {"name": "Săn Thú Nhỏ", "summary": "Tăng 10% sản lượng săn bắt khi du hành."},
    "First Dart Decides the Duel": {"name": "Nhất Tiêu Định Cục", "summary": "Trong 5 giây đầu trận, đòn đánh gây thêm 28% sát thương và tăng 20% tỷ lệ bạo kích."},
    "Hundred-Barb Heart-Render": {"name": "Bách Ngạnh Toản Tâm", "summary": "Gặp địch có từ 3 tầng Xuất Huyết trở lên, bỏ qua 25% hộ tráo và gây thêm 22% sát thương."},
    "Shadow-Step Dart Ghost": {"name": "Ảnh Bộ Vô Tung", "summary": "Khi né tránh, hồi 2% linh lực tối đa và tăng 15% tỷ lệ bạo kích cho đòn kế tiếp (tối đa mỗi 1 giây)."},

    # chuong_bell
    "Golden Bell Barrier": {"name": "Kim Chung Hộ Thể", "summary": "Đầu trận nhận hộ tráo bằng 18% khí huyết tối đa; mỗi 6 giây bồi thêm hộ tráo bằng 8% khí huyết tối đa."},
    "Cast the Bell": {"name": "Đúc Chuông", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Bronze Wall": {"name": "Thành Đồng", "summary": "Tăng 8% phòng ngự."},
    "Struck-Bell Concussion": {"name": "Ngộ Kích Hồi Âm", "summary": "Khi chịu đòn lúc còn hộ tráo hoặc hộ thuẫn, phản lại 28% sát thương chấn động và gây 1 tầng Thất Thế (tối đa mỗi 1 giây)."},
    "After-Ring": {"name": "Dư Âm", "summary": "Khi hộ tráo hấp thụ sát thương, hồi 1,5% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Taut Bell Rim": {"name": "Mặt Chuông Căng", "summary": "Tăng 8% hộ thuẫn thân thể."},
    "Mountain-Shaking Bell Ram": {"name": "Hoành Chùy Chấn Nhạc", "summary": "Mỗi đòn thứ 4 gióng chuông gây thêm 24% sát thương và nhận hộ tráo bằng 6% khí huyết tối đa."},
    "Striker Momentum": {"name": "Quán Tính Chày", "summary": "Tăng 8% công kích."},
    "Bell-Body Block": {"name": "Đỡ Bằng Thân Chuông", "summary": "Tăng 10% tỷ lệ đỡ đòn."},
    "Resonant Heart-Steadying Toll": {"name": "Vang Chuông Định Tâm", "summary": "Khi hộ thuẫn vỡ, thanh tẩy 1 bất lợi và giảm 20% sát thương nhận vào trong 3 giây (tối đa mỗi 6 giây)."},
    "Ward Off Discord": {"name": "Kháng Tà Âm", "summary": "Tăng 10% kháng tính."},
    "Clear Chime": {"name": "Chuông Sáng", "summary": "Tăng 12% thời hạn hộ tráo thi triển."},
    "Nine-Heavens Bell Resonance": {"name": "Cửu Tiêu Chung Hưởng", "summary": "Khi thi triển pháp quyết, tăng 12% phòng ngự trong 4 giây và gây 1 tầng Áp Bức lên địch."},
    "Bronze Pulse": {"name": "Mạch Đồng", "summary": "Tăng 6% khí huyết tối đa."},
    "Morning Bell": {"name": "Tiếng Chuông Thức Tỉnh", "summary": "Khi bế quan, tăng 6% tốc độ tu luyện."},
    "Unbreakable Golden Bell": {"name": "Bất Phá Kim Chung", "summary": "Hộ tráo chịu ít hơn 18% sát thương và phản lại 35% sát thương mỗi khi bị đánh trúng."},
    "Lion-Roar Bell Shock": {"name": "Sư Tử Hống Chung", "summary": "Mỗi lần thứ 3 chịu đòn, phát sóng âm phản lại 45% sát thương và gây Trầm Mặc 1,5 giây (tối đa mỗi 5 giây)."},
    "Bell-Ram Citadel Breaker": {"name": "Kim Chung Phá Trận", "summary": "Khi đang có hộ tráo, đòn đánh gây thêm 25% sát thương và tăng 15% xuyên thủng."},

    # am_khi
    "Feint-and-Concealed Strike": {"name": "Hư Thực Tương Sinh", "summary": "Khi đòn đánh bị đỡ hoặc bị né, kích hoạt một đòn cơ quan ẩn bỏ qua đỡ đòn (tối đa mỗi 1,2 giây)."},
    "Sleeve Cover": {"name": "Che Tay Áo", "summary": "Tăng 10% ẩn nấp."},
    "Eye the Seam": {"name": "Nhìn Khe Giáp", "summary": "Tăng 10% độ chính xác."},
    "Cocked-Spring Hidden Bolt": {"name": "Tụ Cơ Ám Tiễn", "summary": "Mỗi đòn thứ 3 phóng một mũi tên ẩn gây 1 tầng Lộ Sơ Hở trong 3 giây."},
    "Sensitive Latch": {"name": "Chốt Nhạy", "summary": "Tăng 8% tốc độ đánh thường."},
    "Concealed Edge": {"name": "Mũi Ngầm Sắc", "summary": "Tăng 8% xuyên thủng."},
    "Guard-Slipping Concealed Blade": {"name": "Ẩn Nhận Xuyên Hộ", "summary": "Gặp địch đang Lộ Sơ Hở hoặc Thất Thế, bỏ qua 25% hộ tráo và tăng 15% tỷ lệ bạo kích."},
    "Surprise Snap": {"name": "Đòn Bất Ngờ", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Hidden Angle": {"name": "Khe Ám Sát", "summary": "Tăng 10% xuyên giáp."},
    "Trip-Mechanism Counter": {"name": "Đạp Cơ Phản Kích", "summary": "Khi né tránh thành công, khiến địch Thất Thế và bắn một mũi ám khí (tối đa mỗi 1,2 giây)."},
    "Blurred Silhouette": {"name": "Thân Ảnh Mờ", "summary": "Tăng 6% né tránh."},
    "Fine Mechanism": {"name": "Chế Tạo Tinh Xảo", "summary": "Tăng 8% tỷ lệ thành công luyện khí."},
    "Chain-Trigger Concealed Volley": {"name": "Liên Hoàn Ám Khí", "summary": "Khi thi triển pháp quyết, phóng thêm một đòn cơ quan ẩn và tăng 10% tỷ lệ bạo kích trong 3 giây."},
    "Quick Reload": {"name": "Thay Đạn Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Spring Tension": {"name": "Lực Lò Xo", "summary": "Tăng 8% công kích."},
    "Feint Concealing Death": {"name": "Hư Chiêu Tàng Sát", "summary": "Đòn đánh vào địch đang Lộ Sơ Hở gây thêm 30% sát thương và gây 1 tầng Phá Giáp trong 4 giây."},
    "Shadowless Mechanism Kill": {"name": "Vô Ảnh Đoạt Mệnh", "summary": "Đòn bạo kích bỏ qua đỡ đòn và xuyên 30% hộ tráo của địch."},
    "Hundred-Mechanism Box": {"name": "Bách Bảo Hạp", "summary": "Mỗi đòn thứ 4 kích hoạt liên tiếp hai mũi ám khí ẩn (tối đa mỗi 2 giây)."},

    # song_kiem
    "Left Blade Sundering": {"name": "Tả Nhận Phá Giáp", "summary": "Đòn lẻ (Tả Nhận) gây 1 tầng Phá Giáp trong 4 giây và tăng 15% xuyên giáp."},
    "Heavy Left Edge": {"name": "Lưỡi Trái Nặng", "summary": "Tăng 8% xuyên thủng."},
    "Armor-Seeking Cut": {"name": "Đánh Vào Giáp", "summary": "Tăng 8% công kích."},
    "Right Blade Lethal Crit": {"name": "Hữu Nhận Tất Sát", "summary": "Đòn chẵn (Hữu Nhận) tăng 25% tỷ lệ bạo kích và 30% sát thương bạo kích."},
    "Keen Right Edge": {"name": "Lưỡi Phải Bén", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Deepen the Cut": {"name": "Nhân Đôi Vết Chém", "summary": "Tăng 12% sát thương bạo kích."},
    "Twin-Blade Polarity Flow": {"name": "Âm Dương Song Chuyển", "summary": "Mỗi lần luân phiên sang Hữu Nhận tăng 6% tốc độ đánh thường (tối đa 4 tầng)."},
    "Quick Hand-Swap": {"name": "Đổi Tay Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Twin-Edge Sight": {"name": "Mắt Theo Song Đao", "summary": "Tăng 10% độ chính xác."},
    "Crossed-Blade Riposte": {"name": "Song Nhận Giao Phong", "summary": "Khi né tránh thành công, phản kích ngay bằng một nhát chém song nhận (tối đa mỗi 1,2 giây)."},
    "Cross-Step": {"name": "Bước Chéo", "summary": "Tăng 5% né tránh."},
    "Qi on the Edge": {"name": "Tụ Linh Qua Lưỡi", "summary": "Bạo kích hồi 1,5% linh lực tối đa (tối đa mỗi 1 giây)."},
    "Paired-Edge Convergence": {"name": "Song Nhận Hợp Bích", "summary": "Khi Hữu Nhận bạo kích, bồi thêm một nhát Tả Nhận (tối đa mỗi 1,5 giây)."},
    "Twin Advance": {"name": "Song Đao Tề Tiến", "summary": "Tăng 8% công kích."},
    "Ambidextrous Drill": {"name": "Luyện Song Thủ", "summary": "Tăng 8% tốc độ thông thạo công pháp."},
    "Left Sunders, Right Slays": {"name": "Tả Phá Hữu Sát", "summary": "Đòn đánh trúng địch đang Phá Giáp gây thêm 30% sát thương và bỏ qua 20% hộ tráo."},
    "Twin-Blade Tempest": {"name": "Song Nhận Loạn Vũ", "summary": "Mỗi đòn thứ 6 tung nhát chém song nhận uy lực lớn và gây Xuất Huyết trong 4 giây."},
    "One Heart, Two Blades": {"name": "Tâm Ý Tương Thông", "summary": "Khi đủ 4 tầng Âm Dương Song Chuyển, đòn đánh thường tăng 15% tỷ lệ bạo kích và 25% độ chính xác."},

    # truong_staff
    "Earth-Planting Shock Ring": {"name": "Tích Trượng Chấn Địa", "summary": "Mỗi đòn thứ 4 cắm trượng chấn địa, tăng 12% phòng ngự trong 4 giây và gây 1 tầng Áp Bức lên địch."},
    "Weighted Ferrule": {"name": "Đầu Trượng Nặng", "summary": "Tăng 8% phòng ngự."},
    "Bedrock Stance": {"name": "Thế Bàn Thạch", "summary": "Tăng 6% khí huyết tối đa."},
    "Purifying Scepter Ring": {"name": "Kim Hoàn Tịnh Hóa", "summary": "Mỗi 6 giây, vòng trượng ngân vang thanh tẩy 1 bất lợi và hồi 4% khí huyết tối đa."},
    "Untainted Mind": {"name": "Tâm Bất Nhiễm", "summary": "Tăng 12% kháng bất lợi."},
    "Steady Dao Heart": {"name": "Đạo Tâm Vững", "summary": "Tăng 3 đạo tâm."},
    "Mountain-Settling Staff Guard": {"name": "Hoành Trượng Định Sơn", "summary": "Khi đỡ đòn thành công, nhận hộ thuẫn bằng 5% khí huyết tối đa và giảm 10% sát thương nhận vào trong 3 giây (tối đa mỗi 2 giây)."},
    "Ironwood Shaft": {"name": "Cán Gỗ Thiết", "summary": "Tăng 10% tỷ lệ đỡ đòn."},
    "Steady Recovery": {"name": "Hộ Mệnh", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Demon-Subduing Scepter Blow": {"name": "Hàng Ma Tích Trượng", "summary": "Đòn đánh tước 1 tầng tăng cường của địch và gây thêm 18% sát thương (tối đa mỗi 3 giây)."},
    "Heavy Scepter Sweep": {"name": "Trọng Lực Trượng", "summary": "Tăng 8% công kích."},
    "Staff-Ward Aegis": {"name": "Kháng Tà", "summary": "Tăng 10% kháng tính."},
    "Ten-Thousand-Li Pilgrim Step": {"name": "Vạn Lý Thiền Hành", "summary": "Mỗi nhịp, nếu không bị trầm mặc, tăng 2% công kích và 2% phòng ngự (tối đa 6 tầng)."},
    "Quiet Breath": {"name": "Tịnh Tâm Dưỡng Khí", "summary": "Tăng 8% hiệu quả trị liệu."},
    "Wandering Pilgrim": {"name": "Hành Cước Tăng", "summary": "Tăng 10% tốc độ di chuyển trên bản đồ thế giới."},
    "Scepter Anchoring Mountains": {"name": "Trượng Trấn Sơn Hà", "summary": "Miễn nhiễm đẩy lùi và giảm 16% sát thương nhận vào khi khí huyết trên 50%."},
    "World-Pacifying Golden Rings": {"name": "Tịnh Thế Kim Hoàn", "summary": "Mỗi khi thanh tẩy bất lợi, phát sóng chấn phản lại 35% sát thương và hồi 5% khí huyết tối đa (tối đa mỗi 2 giây)."},
    "Unshaken Subduing Scepter": {"name": "Bất Động Minh Vương Trượng", "summary": "Mỗi đòn thứ 5 giáng sóng chấn nặng, tước 1 tầng tăng cường và gây Ngưng Trệ trong 3 giây."},

    # no_crossbow
    "Repeating Bolt Magazine": {"name": "Liên Nỏ Nạp Hộp", "summary": "Mỗi đòn trúng nạp 1 mũi tên (tối đa 5); đủ 5 mũi sẽ xả loạt 2 tiễn liên tiếp với +15% xuyên thủng."},
    "Taut Bowstring": {"name": "Dây Cung Căng", "summary": "Tăng 8% tốc độ đánh thường."},
    "Straight Rail": {"name": "Đường Ngắm Thẳng", "summary": "Tăng 10% độ chính xác."},
    "Heavy Bodkin Penetration": {"name": "Trọng Nỏ Xuyên Giáp", "summary": "Đòn đánh tăng 16% xuyên giáp và bỏ qua thêm 14% hộ tráo."},
    "Bore Through": {"name": "Bắn Thủng", "summary": "Tăng 10% xuyên thủng."},
    "Split the Buckler": {"name": "Phá Lớp Chắn", "summary": "Bạo kích gây 1 tầng Phá Giáp trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Rapid Lever Burst": {"name": "Liên Châu Xạ Kích", "summary": "Khi thi triển pháp quyết, nạp ngay 2 mũi tên vào hộp và tăng 12% tốc độ đánh thường trong 4 giây."},
    "Quick Lever": {"name": "Bật Cò Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Vital Sight": {"name": "Nhắm Điểm Yếu", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Hundred-Pace Precision Bolt": {"name": "Bách Bộ Xuyên Dương", "summary": "Tăng 30% độ chính xác và 15% sát thương bạo kích."},
    "True Fletching": {"name": "Cánh Tên Thẳng", "summary": "Tăng 12% sát thương bạo kích."},
    "Arbalest Craft": {"name": "Chế Tạo Nỏ", "summary": "Tăng 8% tỷ lệ thành công luyện khí."},
    "Suppressive Bolt Hail": {"name": "Mưa Tiễn Áp Chế", "summary": "Khi xả hộp tên, gây 1 tầng Trói Chân và 1 tầng Lộ Sơ Hở trong 3 giây."},
    "Draw Weight": {"name": "Lực Dây Nỏ", "summary": "Tăng 8% công kích."},
    "Pin the Stride": {"name": "Khóa Bước", "summary": "Đánh trúng địch đang bị Trói Chân gây thêm 10% sát thương."},
    "Ten-Bolt Repeating Arbalest": {"name": "Thập Liên Thần Nỏ", "summary": "Khi xả hộp liên nỏ, bắn thêm 1 mũi tiễn phụ và gây thêm 18% sát thương."},
    "Siege-Breaker Quarrel": {"name": "Phá Thành Trọng Tiễn", "summary": "Mỗi đòn thứ 4 bắn một mũi trọng tiễn bỏ qua đỡ đòn và xuyên 35% hộ tráo."},
    "Bottomless Bolt Case": {"name": "Vô Tận Tiễn Hạp", "summary": "Đầu trận có sẵn 5 mũi tên trong hộp và tăng 20% tốc độ khai cuộc trong 4 giây."},

    # cuoc_kick
    "Shadowless Chain Momentum": {"name": "Liên Hoàn Cước Thế", "summary": "Mỗi đòn trúng tích 1 tầng Đà Cước (tối đa 6, mỗi tầng tăng 4% tốc độ đánh thường và 4% công kích)."},
    "Swift Hip Turn": {"name": "Xoay Hông Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Kick Momentum": {"name": "Đà Cước", "summary": "Tăng 8% công kích."},
    "Whirlwind Leaf-Sweep": {"name": "Toàn Phong Tảo Diệp", "summary": "Mỗi đòn thứ 3 đá văng thế đứng khiến địch Thất Thế trong 3 giây và tăng 8% né tránh."},
    "Footwork Evade": {"name": "Né Bằng Bộ Pháp", "summary": "Tăng 6% né tránh."},
    "Ankle Sweep": {"name": "Quét Ngã", "summary": "Bạo kích gây 1 tầng Trói Chân trong 2,5 giây (tối đa mỗi 1,5 giây)."},
    "Shadowless Flash Kick": {"name": "Vô Ảnh Tật Cước", "summary": "Đánh địch đang Thất Thế tăng 20% tỷ lệ bạo kích và tung thêm một cú đá bồi (tối đa mỗi 1,5 giây)."},
    "Pointed Toe": {"name": "Mũi Chân Nhọn", "summary": "Tăng 8% xuyên thủng."},
    "Snap Strike": {"name": "Bật Đá", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Sky-Weight Axe Kick": {"name": "Thiên Cân Trụy Cước", "summary": "Khi đủ 6 tầng Đà Cước, đòn kế tiếp tiêu hao toàn bộ để gây thêm 35% sát thương và Phá Giáp 4 giây."},
    "Iron Heel": {"name": "Gót Cứng", "summary": "Tăng 12% sát thương bạo kích."},
    "Guard-Breaking Kick": {"name": "Đạp Vỡ Khiên", "summary": "Tăng 10% xuyên giáp."},
    "Air-Step Chain Kick": {"name": "Đạp Không Liên Kích", "summary": "Khi né tránh thành công, nhận 2 tầng Đà Cước và tăng 12% tốc độ thi triển trong 3 giây (tối đa mỗi 1,2 giây)."},
    "Quick Transition": {"name": "Nhịp Chuyển Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Swift Footwork": {"name": "Chạy Đường Dài", "summary": "Tăng 10% tốc độ di chuyển trên bản đồ thế giới."},
    "Nine-Turn Shadowless Kick": {"name": "Cửu Chuyển Vô Ảnh Cước", "summary": "Mỗi 4 đòn khi đang đủ 6 tầng Đà Cước sẽ tung thêm một cú đá toàn phong miễn phí."},
    "Gale-Force Whirlwind": {"name": "Cuồng Phong Cuốn Lá", "summary": "Đánh địch đang Thất Thế tăng 30% độ chính xác và gây thêm 24% sát thương."},
    "Single Kick Breaks Stance": {"name": "Nhất Cước Đoạt Thế", "summary": "Bạo kích khiến địch Thất Thế trong 3 giây và tước 1 tầng tăng cường (tối đa mỗi 2 giây)."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
