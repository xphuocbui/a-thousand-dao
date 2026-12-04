#!/usr/bin/env python3
"""Wave 11a modular Dao Way definitions (8 Open Life Ways, Docs 159-166).

Ways:
  159. an_dat    — Ẩn Dật Đạo (Way of Seclusion) [life]
  160. lu_khach  — Lữ Khách Đạo (Way of the Wandering Traveler) [life]
  161. kho_hanh  — Khổ Hạnh Đạo (Way of Ascetic Endurance) [life]
  162. tieu_ngao — Tiếu Ngạo Đạo (Way of Carefree Mirth) [life]
  163. ngao      — Ngạo Đạo (Way of Unbowed Pride) [life]
  164. khiem     — Khiêm Đạo (Way of Deep Humility) [life]
  165. an_tinh   — An Dật Đạo (Way of Peaceful Ease) [life]
  166. chap_niem — Chấp Niệm Đạo (Way of Relentless Obsession) [life]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave11a import SILHOUETTES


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
    # 159. Ẩn Dật Đạo — Way of Seclusion (life)
    # ------------------------------------------------------------------
    {
        "id": "an_dat",
        "name": "Ẩn Dật Đạo",
        "title": "Thâm Sơn Tĩnh Ngộ",
        "gloss": "Way of Seclusion",
        "summary": "Quiet hermitage cultivation, opening stealth and ambush haste, and serene mountain calm.",
        "category": "life",
        "accent": "#7DA88B",
        "req": {},
        "silhouette": "sil_an_dat",
        "road_name": "Ẩn Cư Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Ẩn (First Glimpse of Seclusion)",
        "theme_stats": [
            "evade_pct", "stealth", "tam_ma_resist_pct", "cultivation_speed_pct",
            "co_duyen_pct", "dao_tam", "ward_efficiency_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "tinh_cu", "name": "Tĩnh Cư", "gloss": "Quiet Hermitage",
                "small_name": "Tĩnh Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Đóng Cửa Tu Tâm (Closed-Door Calm)", [("cultivation_speed_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)]),
                    ("Lư Hương Tĩnh (Quiet Incense)", [("dao_tam", [], 2.5)]),
                    ("An Cư Hộ Tráo (Hermitage Ward)", [("ward_efficiency_pct", [], 2.0)]),
                ],
                "major": eff("Tĩnh Thất Dưỡng Chân (Hermitage Stillness)", "Hermitage Stillness", "major",
                             "At fight start, gain a shield equal to 8% max health for 6 s and +12% all resistances for 6 s."),
                "minors": [
                    eff("Đạm Bạc (Simple Living)", "Simple Living", "minor", "+8% seclusion cultivation speed."),
                    eff("Màn Sương Cư (Mist Veil)", "Mist Veil", "minor", "+8% ward efficiency."),
                ],
            },
            {
                "id": "an_tich", "name": "Ẩn Tích", "gloss": "Hidden Trace",
                "small_name": "Ẩn Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.5)],
                "notables": [
                    ("Thu Khí Tức (Concealed Breath)", [("stealth", [], 2.5)]),
                    ("Lánh Bụi Trần (Step From Dust)", [("evade_pct", [], 2.5)]),
                    ("Vô Tích (No Footprint)", [("evade_pct", [], 1.5), ("stealth", [], 1.5)]),
                ],
                "major": eff("Ẩn Thân Nhập Vụ (Vanish Into Mist)", "Vanish Into Mist", "major",
                             "At fight start, apply Veiled to yourself for 3 s; while Veiled, gain +20% evade."),
                "minors": [
                    eff("Ẩn Tung (Hidden Tracks)", "Hidden Tracks", "minor", "+6% evade."),
                    eff("Tắt Đèn (Dim the Lantern)", "Dim the Lantern", "minor", "+15% stealth in the wild."),
                ],
            },
            {
                "id": "phuc_kich", "name": "Phục Kích", "gloss": "Quiet Ambush",
                "small_name": "Phục Khí", "small": [("evade_pct", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Đợi Thời (Bide the Moment)", [("co_duyen_pct", [], 2.5)]),
                    ("Xuất Kỳ Bất Ý (Sudden Emergence)", [("evade_pct", [], 2.0), ("dao_tam", [], 1.0)]),
                    ("Tĩnh Động Tương Sinh (Stillness Into Motion)", [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tĩnh Cực Sinh Động (Stillness Unleashed)", "Stillness Unleashed", "major",
                             "Gain +25% opening haste for 5 s and your first art fired deals +20% more damage."),
                "minors": [
                    eff("Chờ Nhịp (Wait for the Beat)", "Wait for the Beat", "minor", "+12% opening haste for 4 s."),
                    eff("Mũi Tên Lặng (Silent Bolt)", "Silent Bolt", "minor", "Your first hit in a fight deals +15% damage."),
                ],
            },
            {
                "id": "thien_tinh", "name": "Thiên Tĩnh", "gloss": "Mountain Stillness",
                "small_name": "Sơn Khí", "small": [("resist_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Rừng Tùng Lặng (Silent Pine)", [("resist_pct", [], 2.5)]),
                    ("Tâm Không Động (Unmoved Mind)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Thạch Bích (Mossy Cliff)", [("ward_efficiency_pct", [], 2.0)]),
                ],
                "major": eff("Sơn Lâm Tịch Tĩnh (Deep Mountain Quiet)", "Deep Mountain Quiet", "major",
                             "Reduce incoming damage by 10%; when you evade an attack, restore 2% max health (once per 2 s)."),
                "minors": [
                    eff("Nghe Suối (Listen to the Brook)", "Listen to the Brook", "minor", "+8% all resistances."),
                    eff("Định Tâm (Mountain-Still Heart)", "Mountain-Still Heart", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "vong_tran", "name": "Vong Trần", "gloss": "Beyond the Dust",
                "small_name": "Vong Khí", "small": [("dao_tam", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Thoát Tục (Leave the World)", [("dao_tam", [], 2.5)]),
                    ("Gặp Duyên Lành (Serene Encounter)", [("co_duyen_pct", [], 2.5)]),
                    ("Thanh Tẩy Bụi (Wash the Dust)", [("tam_ma_resist_pct", [], 2.0), ("resist_pct", [], 1.0)]),
                ],
                "major": eff("Vong Trần Thanh Tâm (Dust-Free Clarity)", "Dust-Free Clarity", "major",
                             "Every 6 s, cleanse 1 debuff and gain +10% evade for 3 s."),
                "minors": [
                    eff("Nhẹ Lòng (Dust-Light Heart)", "Dust-Light Heart", "minor", "+10% status resistance."),
                    eff("Duyên Tĩnh (Quiet Fortune)", "Quiet Fortune", "minor", "+10% serendipity."),
                ],
            },
        ],
        "capstones": [
            cap("an_tich", "Thâm Sơn Bất Kiến (Unseen in Deep Mountains)", "Unseen in Deep Mountains", "keystone",
                "At fight start, gain Veiled for 4 s and +30% evade for 6 s; while Veiled, your hits cannot be evaded.",
                "Cannot gain opening damage buffs after 8 s"),
            cap("phuc_kich", "Nhất Kích Xuất Sơn (One Strike Out of Seclusion)", "One Strike Out of Seclusion", "keystone",
                "Gain +40% opening haste for 6 s; your first art fired is a guaranteed crit and deals +30% more damage.",
                "After 10 s, your basic speed is reduced by 10%"),
            cap("thien_tinh", "Tâm Tĩnh Tự Thủy (Heart Still as Mountain Water)", "Heart Still as Mountain Water", "keystone",
                "Every 4 s, restore 3.5% max health and cleanse 1 debuff.",
                "Your crit damage is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 160. Lữ Khách Đạo — Way of the Wandering Traveler (life)
    # ------------------------------------------------------------------
    {
        "id": "lu_khach",
        "name": "Lữ Khách Đạo",
        "title": "Vạn Lý Độc Hành",
        "gloss": "Way of the Wandering Traveler",
        "summary": "Brisk travel speed, unshakeable escape poise, and agile opening momentum on the open road.",
        "category": "life",
        "accent": "#E0B86C",
        "req": {},
        "silhouette": "sil_lu_khach",
        "road_name": "Vạn Lý Lộ",
        "road_spec": [("travel_speed_pct", [], 2.0)],
        "start_name": "Ngộ Lữ (First Glimpse of the Open Road)",
        "theme_stats": [
            "travel_speed_pct", "escape_pct", "evade_pct", "basic_speed_pct",
            "art_speed_pct", "status_resist_pct", "timer_resist_pct", "linh_luc_regen_pct",
        ],
        "facets": [
            {
                "id": "khinh_hanh", "name": "Khinh Hành", "gloss": "Brisk Stride",
                "small_name": "Hành Khí", "small": [("travel_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Bước Nhẹ (Light Step)", [("travel_speed_pct", [], 2.5)]),
                    ("Nhanh Chân (Fleet Foot)", [("basic_speed_pct", [], 2.5)]),
                    ("Gió Theo Gót (Wind at Heel)", [("travel_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Khinh Thân Hành Bộ (Light-Body Stride)", "Light-Body Stride", "major",
                             "Gain +12% basic speed and +8% evade during the first 10 s of battle."),
                "minors": [
                    eff("Đường Dài Không Mỏi (Tireless Stride)", "Tireless Stride", "minor", "+12% travel speed."),
                    eff("Bộ Pháp Linh Hoạt (Nimble Footwork)", "Nimble Footwork", "minor", "+6% evade."),
                ],
            },
            {
                "id": "thoat_than", "name": "Thoát Thân", "gloss": "Slipping Away",
                "small_name": "Thoát Khí", "small": [("escape_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Rút Lui Đúng Lúc (Timely Retreat)", [("escape_pct", [], 2.5)]),
                    ("Lách Mình (Slip the Grip)", [("evade_pct", [], 2.5)]),
                    ("Đổi Hướng (Sudden Pivot)", [("escape_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Kim Thiền Thoát Xác (Cicada Sheds Its Shell)", "Cicada Sheds Its Shell", "major",
                             "+25% escape chance; when you evade an attack, gain +12% evade for 3 s (once per 4 s)."),
                "minors": [
                    eff("Lối Tắt (Hidden Shortcut)", "Hidden Shortcut", "minor", "+12% escape chance."),
                    eff("Tránh Đòn Đầu (Dodge the First Blow)", "Dodge the First Blow", "minor", "+15% evade for the first 4 s of battle."),
                ],
            },
            {
                "id": "tien_phong", "name": "Tiên Phong", "gloss": "Trailblazer Momentum",
                "small_name": "Phong Khí", "small": [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Khởi Hành Sớm (Early Departure)", [("art_speed_pct", [], 2.5)]),
                    ("Đón Gió Mới (Meet the Wind)", [("basic_speed_pct", [], 2.0), ("art_speed_pct", [], 1.0)]),
                    ("Nhanh Một Nhịp (One Beat Ahead)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Thanh Đoạt Nhân (First Step Momentum)", "First Step Momentum", "major",
                             "At fight start, gain +20% opening haste for 5 s and +1 Wind buff stack."),
                "minors": [
                    eff("Gió Đầu Mùa (First Gust)", "First Gust", "minor", "+8% art speed."),
                    eff("Chớp Nhịp (Catch the Beat)", "Catch the Beat", "minor", "+10% basic speed for 5 s after fight start."),
                ],
            },
            {
                "id": "phong_tran", "name": "Phong Trần", "gloss": "Wind and Dust",
                "small_name": "Trần Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Quen Gió Sương (Weathered by Frost)", [("status_resist_pct", [], 2.5)]),
                    ("Không Ngại Đường Xa (Unbound by Distance)", [("timer_resist_pct", [], 2.5)]),
                    ("Áo Tơi Chắn Bụi (Traveler Cloak)", [("status_resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Phong Trần Bất Nhiễm (Unstained by the Road)", "Unstained by the Road", "major",
                             "+15% status resistance and +15% timer resistance."),
                "minors": [
                    eff("Dầm Sương (Dew-Toughened)", "Dew-Toughened", "minor", "+10% status resistance."),
                    eff("Cởi Trói (Shake the Dust)", "Shake the Dust", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "van_ly", "name": "Vạn Lý", "gloss": "Ten Thousand Miles",
                "small_name": "Lý Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("travel_speed_pct", [], 1.5)],
                "notables": [
                    ("Hơi Thở Đường Dài (Long-Road Breath)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Chân Trời Rộng (Wide Horizon)", [("travel_speed_pct", [], 2.0), ("escape_pct", [], 1.5)]),
                    ("Nhìn Xa (Far Sight)", [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Lý Trường Hành (Ten-Thousand-Mile Pace)", "Ten-Thousand-Mile Pace", "major",
                             "Every 4 s, restore 2.5% max linh lực and gain +6% art speed for 3 s."),
                "minors": [
                    eff("Giữ Sức (Pace the Breath)", "Pace the Breath", "minor", "+10% linh lực regeneration."),
                    eff("Quán Trọ Ven Đường (Wayside Rest)", "Wayside Rest", "minor", "+10% travel speed and +8% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("thoat_than", "Khinh Thân Vô Ảnh (Weightless Departure)", "Weightless Departure", "keystone",
                "Escape attempts succeed instantly and you gain +25% evade for the first 8 s of battle.",
                "Cannot gain block rating bonuses above +10"),
            cap("tien_phong", "Đạp Tuyết Vô Ngân (Treading Snow Without Trace)", "Treading Snow Without Trace", "keystone",
                "Gain +35% opening haste for 6 s; each time you evade, gain +10% art speed for 3 s (stacks up to 3 times).",
                "Your max health is reduced by 10%"),
            cap("phong_tran", "Phong Trần Bất Quyến (Unwearied by Wind and Dust)", "Unwearied by Wind and Dust", "keystone",
                "Gain +25% timer resistance, +20% status resistance, and +12% linh lực regeneration.",
                "Your damage dampening is reduced by 8%"),
        ],
    },

    # ------------------------------------------------------------------
    # 161. Khổ Hạnh Đạo — Way of Ascetic Endurance (life)
    # ------------------------------------------------------------------
    {
        "id": "kho_hanh",
        "name": "Khổ Hạnh Đạo",
        "title": "Thiên Chùy Bách Khổ",
        "gloss": "Way of Ascetic Endurance",
        "summary": "Thriving without pills, scarred fortitude, and converting endured blows into unyielding grit.",
        "category": "life",
        "accent": "#B87A56",
        "req": {},
        "silhouette": "sil_kho_hanh",
        "road_name": "Khổ Tu Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Khổ (First Glimpse of Ascetic Endurance)",
        "theme_stats": [
            "defense_pct", "khi_huyet_pct", "dan_doc_resist_pct", "health_regen_pct",
            "healing_taken_pct", "body_shield_pct", "dao_tam", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tuyet_dan", "name": "Tuyệt Đan", "gloss": "Abstaining from Pills",
                "small_name": "Tuyệt Khí", "small": [("dan_doc_resist_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Khước Đan (Refuse the Pill)", [("dan_doc_resist_pct", [], 2.5)]),
                    ("Tự Lực Sinh Huyết (Self-Forged Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Thuần Khí Thân (Pure Body Qi)", [("defense_pct", [], 2.0), ("dan_doc_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Đan Luyện Thể (Pill-Free Tempered Body)", "Pill-Free Tempered Body", "major",
                             "Gain +10% damage dampening and +15% status resistance."),
                "minors": [
                    eff("Không Mượn Ngoại Dược (No Borrowed Elixir)", "No Borrowed Elixir", "minor", "+15% pill toxicity resistance."),
                    eff("Khí Huyết Thuần (Pure Blood)", "Pure Blood", "minor", "+8% health."),
                ],
            },
            {
                "id": "thuong_tich", "name": "Thương Tích", "gloss": "Scarred Fortitude",
                "small_name": "Thương Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Vết Sẹo Cũ (Old Scar)", [("defense_pct", [], 2.5)]),
                    ("Da Sắt (Calloused Hide)", [("body_shield_pct", [], 2.5)]),
                    ("Càng Đánh Càng Bền (Harder Under Blows)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Sẹo Chồng Thành Giáp (Scars Layered as Armor)", "Scars Layered as Armor", "major",
                             "Each time you take a hit, gain 1 Ascetic Grit stack (max 8); each stack grants +1.5% damage dampening."),
                "minors": [
                    eff("Chịu Đòn Quen (Used to the Blow)", "Used to the Blow", "minor", "Reduce incoming damage by 6%."),
                    eff("Gân Cốt Chắc (Iron Sinew)", "Iron Sinew", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "nhan_nhuc", "name": "Nhẫn Nhục", "gloss": "Bearing the Blow",
                "small_name": "Nhẫn Khí", "small": [("defense_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Nén Đau (Swallow the Pain)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Giữ Thế (Hold the Ground)", [("defense_pct", [], 2.5)]),
                    ("Chờ Phản Kích (Bide the Counter)", [("khi_huyet_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Nhẫn Nhục Phụ Trọng (Endure and Strike Back)", "Endure and Strike Back", "major",
                             "When you take a hit, gain +3% damage for 5 s (stacks up to 5 times)."),
                "minors": [
                    eff("Cắn Răng (Grit Teeth)", "Grit Teeth", "minor", "When hit below 50% health, gain +8% all resistances for 3 s."),
                    eff("Tâm Không Sợ (Fearless Grit)", "Fearless Grit", "minor", "+10% heart demon resistance."),
                ],
            },
            {
                "id": "huyet_cot", "name": "Huyết Cốt", "gloss": "Iron Marrow",
                "small_name": "Cốt Khí", "small": [("health_regen_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Tủy Sắt (Iron Marrow)", [("health_regen_pct", [], 2.5)]),
                    ("Liền Da Nhanh (Quick Mending)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Khí Bền (Enduring Vitality)", [("health_regen_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Cốt Sinh Tái (Marrow Renewal)", "Marrow Renewal", "major",
                             "Every 4 s, restore 2.5% max health; below 50% health, restore 4% instead."),
                "minors": [
                    eff("Hồi Sinh Chậm Mà Chắc (Steady Mending)", "Steady Mending", "minor", "+12% health regeneration."),
                    eff("Hấp Thu Sinh Khí (Absorb Vitality)", "Absorb Vitality", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "kho_tu", "name": "Khổ Tu", "gloss": "Harsh Cultivation",
                "small_name": "Tu Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Đứng Dưới Thác (Stand Beneath the Falls)", [("dao_tam", [], 2.5)]),
                    ("Chịu Lạnh Chịu Nóng (Endure Frost and Flame)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Bền Chí (Iron Resolve)", [("dao_tam", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Khổ Tu Minh Tâm (Hardship Sharpens Will)", "Hardship Sharpens Will", "major",
                             "At 4+ Ascetic Grit stacks, gain +15% all resistances and +10% status resistance."),
                "minors": [
                    eff("Luyện Đêm (Night Vigil)", "Night Vigil", "minor", "+5% cultivation speed."),
                    eff("Ý Chí Vững (Unbent Will)", "Unbent Will", "minor", "+10% heart demon resistance."),
                ],
            },
        ],
        "capstones": [
            cap("tuyet_dan", "Bất Thực Đan Dược (Fasting Beyond Pills)", "Fasting Beyond Pills", "keystone",
                "Gain +18% damage dampening, +25% status resistance, and +15% healing power.",
                "Pill effectiveness is reduced by 50%"),
            cap("thuong_tich", "Bách Luyện Thành Cương (Tempered by a Hundred Blows)", "Tempered by a Hundred Blows", "keystone",
                "Each Ascetic Grit stack also grants +2.5% damage; maximum Ascetic Grit stacks increased to 10.",
                "Your evade is reduced by 10%"),
            cap("huyet_cot", "Cốt Nhục Bất Hoại (Unbroken Ascetic Frame)", "Unbroken Ascetic Frame", "keystone",
                "While below 45% health, restore 3.5% max health every 3 s and gain +18% all resistances.",
                "Your opening haste is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 162. Tiếu Ngạo Đạo — Way of Carefree Mirth (life)
    # ------------------------------------------------------------------
    {
        "id": "tieu_ngao",
        "name": "Tiếu Ngạo Đạo",
        "title": "Nhất Tiếu Phong Vân",
        "gloss": "Way of Carefree Mirth",
        "summary": "Laughing off heart demons and dread, audacious critical flair, and untethered swagger.",
        "category": "life",
        "accent": "#F29F67",
        "req": {},
        "silhouette": "sil_tieu_ngao",
        "road_name": "Tiếu Ngạo Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Tiếu (First Glimpse of Carefree Mirth)",
        "theme_stats": [
            "crit_chance_pct", "crit_damage_pct", "tam_ma_resist_pct", "soul_res_pct",
            "evade_pct", "linh_luc_on_crit_pct", "timer_resist_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "tieu_tan", "name": "Tiếu Tán", "gloss": "Laughing Off Malice",
                "small_name": "Tiếu Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Cười Tan U Ám (Laugh Away Gloom)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Hồn Không Sợ (Unfazed Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Khoát Đạt (Broad-Minded)", [("tam_ma_resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Tiếu Tán Ma (A Laugh Scatters Demons)", "A Laugh Scatters Demons", "major",
                             "Gain +15% soul resistance; when you land a crit, gain +15% status resistance for 4 s."),
                "minors": [
                    eff("Cười Nhẹ (Light Chuckle)", "Light Chuckle", "minor", "+15% heart demon resistance."),
                    eff("Tâm Khoáng (Open Heart)", "Open Heart", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "cuong_ngao", "name": "Cuồng Ngạo", "gloss": "Audacious Flair",
                "small_name": "Cuồng Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Ra Tay Phóng Khoáng (Bold Stroke)", [("crit_chance_pct", [], 2.5)]),
                    ("Đòn Đẹp Mắt (Dazzling Blow)", [("crit_damage_pct", [], 3.0)]),
                    ("Khí Phách (Swagger)", [("crit_chance_pct", [], 1.5), ("linh_luc_on_crit_pct", [], 1.5)]),
                ],
                "major": eff("Tiếu Ngạo Cuồng Ca (Audacious Refrain)", "Audacious Refrain", "major",
                             "Gain +8% crit chance and +20% crit damage."),
                "minors": [
                    eff("Mũi Kiếm Cười (Smiling Edge)", "Smiling Edge", "minor", "+5% crit chance."),
                    eff("Hồi Khí Theo Cười (Mirthful Breath)", "Mirthful Breath", "minor", "Crits restore 1.5% max linh lực (once per 1.5 s)."),
                ],
            },
            {
                "id": "tu_tai", "name": "Tự Tại", "gloss": "Untethered Swagger",
                "small_name": "Tự Khí", "small": [("evade_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Không Ai Trói Được (Unbound Step)", [("timer_resist_pct", [], 2.5)]),
                    ("Lách Nhẹ (Breezy Dodge)", [("evade_pct", [], 2.5)]),
                    ("Thong Dong (Unbothered)", [("evade_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tiêu Dao Tự Tại (Carefree Step)", "Carefree Step", "major",
                             "Gain +10% evade; when you evade an attack, gain +10% crit chance for 3 s."),
                "minors": [
                    eff("Nghiêng Vai Cười (Shrug It Off)", "Shrug It Off", "minor", "+6% evade."),
                    eff("Thoát Trói (Slip the Snare)", "Slip the Snare", "minor", "+12% timer resistance."),
                ],
            },
            {
                "id": "tuy_hung", "name": "Tùy Hứng", "gloss": "Whimsical Rhythm",
                "small_name": "Hứng Khí", "small": [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Thuận Tay (Off the Cuff)", [("art_speed_pct", [], 2.5)]),
                    ("Đổi Chiêu Vui (Playful Shift)", [("crit_chance_pct", [], 2.0)]),
                    ("Gió Nổi (Rising Gust)", [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tùy Hứng Xuất Chiêu (Whimsical Flourish)", "Whimsical Flourish", "major",
                             "Every time you land a crit, gain 1 Wind buff stack (once per 2 s) and +8% art speed for 3 s."),
                "minors": [
                    eff("Nhanh Nhẹn (Lively Cast)", "Lively Cast", "minor", "+8% art speed."),
                    eff("Cười Vang (Resonant Laugh)", "Resonant Laugh", "minor", "Heart demon gain after fights is reduced by 15%."),
                ],
            },
            {
                "id": "phong_luu", "name": "Phong Lưu", "gloss": "Carefree Poise",
                "small_name": "Lưu Khí", "small": [("linh_luc_on_crit_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Rượu Ngon Tự Rót (Self-Poured Wine)", [("linh_luc_on_crit_pct", [], 2.5)]),
                    ("Chẳng Màng Danh Lợi (Above Renown)", [("tam_ma_resist_pct", [], 2.0), ("soul_res_pct", [], 1.0)]),
                    ("Áo Phất Gió (Wind-Swept Sleeve)", [("crit_damage_pct", [], 2.5)]),
                ],
                "major": eff("Phong Lưu Bất Kỷ (Untamed Elegance)", "Untamed Elegance", "major",
                             "Your crits apply 1 Exposed stack to the foe for 4 s (once per 2 s)."),
                "minors": [
                    eff("Khéo Léo (Deft Flair)", "Deft Flair", "minor", "+15% crit damage."),
                    eff("Duyên Giang Hồ (Wandering Charm)", "Wandering Charm", "minor", "+10% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("tieu_tan", "Nhất Tiếu Mẫn Ân Cừu (One Laugh Dissolves All Dread)", "One Laugh Dissolves All Dread", "keystone",
                "Every time you land a crit, cleanse 1 debuff (once per 2 s) and gain +20% soul resistance for 4 s.",
                "Your body shield is reduced by 15%"),
            cap("cuong_ngao", "Tiếu Ngạo Giang Hồ (Carefree Swagger)", "Carefree Swagger", "keystone",
                "Your crits deal +35% crit damage and restore 3% max linh lực (once per 1.5 s).",
                "Your block rating is reduced by 10"),
            cap("tu_tai", "Vô Câu Vô Thúc (Unbound and Untethered)", "Unbound and Untethered", "keystone",
                "Gain +30% timer resistance and +15% evade; when you evade an attack, gain +15% crit chance for 3 s.",
                "Your damage dampening is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 163. Ngạo Đạo — Way of Unbowed Pride (life)
    # ------------------------------------------------------------------
    {
        "id": "ngao",
        "name": "Ngạo Đạo",
        "title": "Ninh Chiết Bất Khuất",
        "gloss": "Way of Unbowed Pride",
        "summary": "Defiant refusal to fall, surging power against higher-health or shielded foes, and unbowed spine.",
        "category": "life",
        "accent": "#E84A5F",
        "req": {},
        "silhouette": "sil_ngao",
        "road_name": "Ngạo Cốt Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Ngạo (First Glimpse of Unbowed Pride)",
        "theme_stats": [
            "attack_pct", "pierce_pct", "resist_pen_pct", "crit_damage_pct",
            "dao_tam", "defense_pct", "status_resist_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unbowed Spine",
                "small_name": "Khuất Khí", "small": [("dao_tam", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Xương Sắt (Iron Spine)", [("defense_pct", [], 2.5)]),
                    ("Không Cúi Đầu (Never Bow)", [("dao_tam", [], 2.5)]),
                    ("Đứng Vững (Stand Tall)", [("defense_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Ngạo Cốt Bất Khuất (Unbowed Pride)", "Unbowed Pride", "major",
                             "While below 50% health, gain +15% damage and +12% all resistances."),
                "minors": [
                    eff("Cứng Cỏi (Stiff-Necked)", "Stiff-Necked", "minor", "+10% status resistance."),
                    eff("Đạo Tâm Ngạo (Proud Dao Heart)", "Proud Dao Heart", "minor", "+2 dao tam."),
                ],
            },
            {
                "id": "khang_cuong", "name": "Kháng Cường", "gloss": "Challenging the Mighty",
                "small_name": "Kháng Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Dám Địch Kẻ Mạnh (Face the Giant)", [("attack_pct", [], 2.5)]),
                    ("Đòn Phản Ngạo (Defiant Blow)", [("crit_damage_pct", [], 3.0)]),
                    ("Thách Thức (Challenge)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Kháng Cường Bất Úy (Fearless Against the Strong)", "Fearless Against the Strong", "major",
                             "Deal +18% more damage against foes whose health share is higher than yours."),
                "minors": [
                    eff("Chẳng Ngán (Undaunted)", "Undaunted", "minor", "+8% attack."),
                    eff("Ánh Nhìn Sắc (Sharp Gaze)", "Sharp Gaze", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "pha_trao", "name": "Phá Tráo", "gloss": "Scorning the Shield",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Khinh Giáp (Scorn the Plate)", [("pierce_pct", [], 2.5)]),
                    ("Xé Tráo (Tear the Ward)", [("resist_pen_pct", [], 2.5)]),
                    ("Đâm Thẳng (Direct Thrust)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Ngạo Thế Phá Tráo (Ward-Scorning Strike)", "Ward-Scorning Strike", "major",
                             "Your hits gain +15% ward bypass and deal +15% more damage against shielded foes."),
                "minors": [
                    eff("Chọc Thủng (Pierce Through)", "Pierce Through", "minor", "+10% armor penetration."),
                    eff("Xuyên Thuẫn (Through the Shield)", "Through the Shield", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "ngao_the", "name": "Ngạo Thế", "gloss": "Sovereign Arrogance",
                "small_name": "Ngạo Khí", "small": [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Độc Bộ (Walk Alone)", [("attack_pct", [], 2.5)]),
                    ("Khí Thế Áp Người (Overbearing Aura)", [("resist_pen_pct", [], 2.5)]),
                    ("Tuyệt Đỉnh (At the Peak)", [("crit_damage_pct", [], 2.5)]),
                ],
                "major": eff("Ngạo Khí Lăng Vân (Sky-Piercing Arrogance)", "Sky-Piercing Arrogance", "major",
                             "Gain +10% damage; each time you land a hit, gain 1 Fire buff stack (once per 3 s)."),
                "minors": [
                    eff("Ngẩng Cao (Head Held High)", "Head Held High", "minor", "+8% attack."),
                    eff("Uy Nghi (Haughty Bearing)", "Haughty Bearing", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "doc_ton", "name": "Độc Tôn", "gloss": "Standing Alone",
                "small_name": "Độc Khí", "small": [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Không Khuất Phục (Unbroken Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Tự Lập (Self-Reliant)", [("status_resist_pct", [], 2.5)]),
                    ("Khí Phách Cô Độc (Solitary Valor)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Duy Ngã Độc Tôn (Stand Alone Unbroken)", "Stand Alone Unbroken", "major",
                             "When you take a hit, gain +12% damage for 4 s (once per 3 s)."),
                "minors": [
                    eff("Không Lùi (No Step Back)", "No Step Back", "minor", "Reduce incoming damage by 6%."),
                    eff("Ý Chí Độc Tôn (Unbending Pride)", "Unbending Pride", "minor", "+12% soul resistance."),
                ],
            },
        ],
        "capstones": [
            cap("bat_khuat", "Ninh Tử Bất Khuất (Rather Break Than Bow)", "Rather Break Than Bow", "keystone",
                "Once per fight, refuse going down, restore 20% max health, and gain +30% damage for 6 s.",
                "Your healing received is reduced by 15%"),
            cap("khang_cuong", "Dĩ Nhược Kháng Cường (Defying the Stronger Foe)", "Defying the Stronger Foe", "keystone",
                "Deal +28% more damage against foes whose health share is higher than yours.",
                "Deal 10% less damage to foes below 30% health"),
            cap("pha_trao", "Ngạo Khí Xuyên Vân (Pride Piercing Every Ward)", "Pride Piercing Every Ward", "keystone",
                "Your hits gain +25% ward bypass and deal +20% more damage against foes with an active shield.",
                "Your evade is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 164. Khiêm Đạo — Way of Deep Humility (life)
    # ------------------------------------------------------------------
    {
        "id": "khiem",
        "name": "Khiêm Đạo",
        "title": "Thượng Thiện Nhược Thủy",
        "gloss": "Way of Deep Humility",
        "summary": "Dampening incoming spikes, frugal low-cost steady arts, and measured counter-strikes against overextended foes.",
        "category": "life",
        "accent": "#8CA6B8",
        "req": {},
        "silhouette": "sil_khiem",
        "road_name": "Khiêm Hòa Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Ngộ Khiêm (First Glimpse of Deep Humility)",
        "theme_stats": [
            "block_rating", "defense_pct", "art_cost_pct", "linh_luc_regen_pct",
            "resist_pct", "status_resist_pct", "ngo_tinh", "dao_tam",
        ],
        "facets": [
            {
                "id": "nhu_hoa", "name": "Nhu Hòa", "gloss": "Soft Yielding",
                "small_name": "Nhu Khí", "small": [("defense_pct", [], 2.0), ("status_resist_pct", [], 3.0)],
                "notables": [
                    ("Lấy Nhu Thắng Cương (Soft Overcomes Hard)", [("defense_pct", [], 3.0)]),
                    ("Hòa Khí (Harmonious Breath)", [("status_resist_pct", [], 5.0)]),
                    ("Thuận Thế (Yield to Force)", [("defense_pct", [], 2.0), ("block_rating", [], 4.0)]),
                ],
                "major": eff("Nhu Hòa Hóa Kình (Softness Absorbs Force)", "Softness Absorbs Force", "major",
                             "Reduce incoming damage by 10% and cap single-hit damage at 28% of your max health."),
                "minors": [
                    eff("Dịu Nhịp (Gentle Pace)", "Gentle Pace", "minor", "Reduce incoming damage by 6%."),
                    eff("Giữ Hòa (Keep Harmony)", "Keep Harmony", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "tiet_kiem", "name": "Tiết Kiệm", "gloss": "Frugal Arts",
                "small_name": "Tiết Khí", "small": [("art_cost_pct", [], 2.0), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Ít Mà Tinh (Less Is Refined)", [("art_cost_pct", [], 2.5)]),
                    ("Dòng Chảy Nhỏ (Quiet Stream)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Không Phí Phạm (Waste Nothing)", [("art_cost_pct", [], 1.5), ("ngo_tinh", [], 1.5)]),
                ],
                "major": eff("Tế Lưu Bất Kiệt (Frugal Stream Never Runs Dry)", "Frugal Stream Never Runs Dry", "major",
                             "Reduce art linh lực costs by 14% and gain +12% linh lực regeneration."),
                "minors": [
                    eff("Tiết Khí (Conserve Qi)", "Conserve Qi", "minor", "Reduce art linh lực costs by 8%."),
                    eff("Nhỏ Giọt (Steady Trickle)", "Steady Trickle", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "hau_phat", "name": "Hậu Phát", "gloss": "Striking After",
                "small_name": "Hậu Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Nhường Ba Chiêu (Yield Three Moves)", [("block_rating", [], 2.5)]),
                    ("Đợi Địch Hở (Wait for the Opening)", [("block_rating", [], 1.5), ("resist_pct", [], 1.5)]),
                    ("Phản Thủ (Measured Riposte)", [("defense_pct", [], 2.0), ("dao_tam", [], 1.0)]),
                ],
                "major": eff("Hậu Phát Tiên Chí (Yield First, Arrive First)", "Yield First, Arrive First", "major",
                             "When you block an attack, unleash a measured counter-hit (c_trig 0.45, once per 1.5 s)."),
                "minors": [
                    eff("Đón Lực (Catch the Blow)", "Catch the Blow", "minor", "+8 block rating."),
                    eff("Nhìn Kẽ Hở (Spot the Flaw)", "Spot the Flaw", "minor", "After blocking, gain +12% accuracy for 3 s."),
                ],
            },
            {
                "id": "thien_ha", "name": "Thiện Hạ", "gloss": "Low Ground",
                "small_name": "Hạ Khí", "small": [("block_rating", [], 3.0), ("status_resist_pct", [], 3.0)],
                "notables": [
                    ("Chỗ Thấp Bình An (Safety in the Low Valley)", [("defense_pct", [], 2.5)]),
                    ("Không Tranh (Uncontending)", [("status_resist_pct", [], 5.0)]),
                    ("Nước Chảy Về Biển (Water Flows Low)", [("block_rating", [], 5.0)]),
                ],
                "major": eff("Xử Hạ Bất Tranh (Low Ground Uncontending)", "Low Ground Uncontending", "major",
                             "Gain +10 block rating and +12% status resistance; when hit, gain 1 Water buff stack (once per 3 s)."),
                "minors": [
                    eff("Hạ Mình (Bow Low)", "Bow Low", "minor", "+10% status resistance."),
                    eff("Bình Tĩnh (Even Temper)", "Even Temper", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "tinh_tu", "name": "Tĩnh Tu", "gloss": "Humble Steadiness",
                "small_name": "Tĩnh Khí", "small": [("ngo_tinh", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Học Hỏi Không Ngừng (Endless Learning)", [("ngo_tinh", [], 2.5)]),
                    ("Lòng Khiêm Tốn (Humble Heart)", [("dao_tam", [], 2.5)]),
                    ("Bền Bỉ Từng Bước (Step by Step)", [("ngo_tinh", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Khiêm Tốn Thụ Ích (Humility Receives Benefit)", "Humility Receives Benefit", "major",
                             "Gain +10% all resistances; every 5 s, restore 2% max linh lực."),
                "minors": [
                    eff("Nghe Lời Khuyên (Heed Counsel)", "Heed Counsel", "minor", "+4% breakthrough chance."),
                    eff("Chậm Mà Vững (Slow and Sure)", "Slow and Sure", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("nhu_hoa", "Đại Xảo Nhược Chuyết (Great Skill Appears Clumsy)", "Great Skill Appears Clumsy", "keystone",
                "Single hits cannot deal more than 22% of your max health and incoming damage is dampened by 12%.",
                "Your crit chance is reduced by 8%"),
            cap("tiet_kiem", "Tế Thủy Trường Lưu (A Thin Stream Flows Far)", "A Thin Stream Flows Far", "keystone",
                "Reduce art linh lực costs by 20% and gain +18% linh lực regeneration.",
                "Your opening haste is reduced by 12%"),
            cap("hau_phat", "Hậu Phát Chế Nhân (Yield First, Strike Last)", "Yield First, Strike Last", "keystone",
                "When you block or take a hit, unleash a counter-hit (c_trig 0.50, once per 1.5 s) and gain +10% art speed for 3 s.",
                "Your basic attack speed is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 165. An Dật Đạo — Way of Peaceful Ease (life)
    # ------------------------------------------------------------------
    {
        "id": "an_tinh",
        "name": "An Dật Đạo",
        "title": "Thanh Phong Nhàn Vân",
        "gloss": "Way of Peaceful Ease",
        "summary": "Effortless recovery between pulses, serene regeneration, and gentle protective ward calm.",
        "category": "life",
        "accent": "#A6D8D4",
        "req": {},
        "silhouette": "sil_an_tinh",
        "road_name": "An Dật Lộ",
        "road_spec": [("health_regen_pct", [], 2.0)],
        "start_name": "Ngộ An (First Glimpse of Peaceful Ease)",
        "theme_stats": [
            "health_regen_pct", "linh_luc_regen_pct", "ward_efficiency_pct", "cast_ward_duration_pct",
            "healing_pct", "healing_taken_pct", "resist_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "an_nhien", "name": "An Nhiên", "gloss": "Serene Rhythm",
                "small_name": "An Khí", "small": [("health_regen_pct", [], 1.5), ("healing_taken_pct", [], 3.0)],
                "notables": [
                    ("Thở Đều (Even Breath)", [("health_regen_pct", [], 2.5)]),
                    ("Dưỡng Sức (Gentle Rest)", [("healing_taken_pct", [], 4.0)]),
                    ("An Nhàn (Unrushed Ease)", [("health_regen_pct", [], 1.5), ("ward_efficiency_pct", [], 2.0)]),
                ],
                "major": eff("An Nhiên Tự Dưỡng (Serene Pulse Renewal)", "Serene Pulse Renewal", "major",
                             "Every 3 s, restore 2.5% max health."),
                "minors": [
                    eff("Nhịp Thở Êm (Soft Breath)", "Soft Breath", "minor", "+12% health regeneration."),
                    eff("Dễ Hồi Phục (Easy Recovery)", "Easy Recovery", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "thanh_tam", "name": "Thanh Tâm", "gloss": "Clear Heart",
                "small_name": "Thanh Khí", "small": [("linh_luc_regen_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Lòng Trong Sáng (Clear Mirror)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Khí Tụ Tự Nhiên (Natural Qi Flow)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Không Lo Nghĩ (Carefree Mind)", [("linh_luc_regen_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Tâm Tụ Linh (Clear Heart Qi Flow)", "Clear Heart Qi Flow", "major",
                             "Every 3 s, restore 2.5% max linh lực and gain +8% linh lực regeneration."),
                "minors": [
                    eff("Suối Nguồn Êm (Quiet Spring)", "Quiet Spring", "minor", "+12% linh lực regeneration."),
                    eff("Tâm Bất Nhiễm (Untroubled Mind)", "Untroubled Mind", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "hoa_trao", "name": "Hòa Tráo", "gloss": "Gentle Ward",
                "small_name": "Hòa Khí", "small": [("ward_efficiency_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)],
                "notables": [
                    ("Tráo Mỏng Mà Bền (Soft Lasting Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Giữ Tráo Lâu (Lingering Ward)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Gió Mát Bọc Thân (Cool Breeze Shroud)", [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Hòa Phong Hộ Tráo (Gentle Wind Ward)", "Gentle Wind Ward", "major",
                             "Gain +15% ward efficiency and +20% cast ward duration; at fight start, gain a shield equal to 6% max health for 6 s."),
                "minors": [
                    eff("Lụa Mềm (Soft Silk)", "Soft Silk", "minor", "+10% ward efficiency."),
                    eff("Hơi Gió Dịu (Mild Breeze)", "Mild Breeze", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "duong_than", "name": "Dưỡng Thần", "gloss": "Nourishing Spirit",
                "small_name": "Dưỡng Khí", "small": [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Uống Trà Thiền (Tea in Stillness)", [("healing_pct", [], 2.5)]),
                    ("Ngủ Yên (Peaceful Rest)", [("health_regen_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.0)]),
                    ("Dưỡng Sinh (Nourish Life)", [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Dưỡng Thần Trường Sinh (Nourishing Vitality)", "Nourishing Vitality", "major",
                             "Gain +15% healing power; when you have a shield, gain +20% health regeneration."),
                "minors": [
                    eff("An Dưỡng (Restful Care)", "Restful Care", "minor", "+10% healing power."),
                    eff("Thọ Nguyên Êm (Gentle Longevity)", "Gentle Longevity", "minor", "+8% lifespan."),
                ],
            },
            {
                "id": "tuy_van", "name": "Tùy Vân", "gloss": "Drifting with Clouds",
                "small_name": "Vân Khí", "small": [("ward_efficiency_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Mây Trôi Tự Tại (Drifting Cloud)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Gió Nhẹ Thổi Tan (Breeze Clears Mist)", [("tam_ma_resist_pct", [], 2.0)]),
                    ("Bình Thản (Calm Poise)", [("ward_efficiency_pct", [], 1.5), ("healing_taken_pct", [], 3.0)]),
                ],
                "major": eff("Vân Tán Thanh Tịnh (Clouds Scatter Trouble)", "Clouds Scatter Trouble", "major",
                             "Every 5 s, cleanse 1 debuff and gain +8% all resistances for 3 s."),
                "minors": [
                    eff("Lắng Lòng (Settle the Mind)", "Settle the Mind", "minor", "+8% all resistances."),
                    eff("Nhẹ Nhàng (Unburdened)", "Unburdened", "minor", "Reduce incoming tick damage by 12%."),
                ],
            },
        ],
        "capstones": [
            cap("an_nhien", "Nhàn Vân Dã Hạc (Idle Cloud, Wild Crane)", "Idle Cloud, Wild Crane", "keystone",
                "Every 3 s, restore 3% max health and 3% max linh lực.",
                "Your attack speed cannot exceed +15%"),
            cap("hoa_trao", "Thanh Phong Hộ Thể (Gentle Breeze Ward)", "Gentle Breeze Ward", "keystone",
                "Gain +25% ward efficiency; while you have a shield, gain +30% health and linh lực regeneration.",
                "Your crit chance is reduced by 8%"),
            cap("tuy_van", "Tâm An Vạn Pháp Bình (At Peace Within)", "At Peace Within", "keystone",
                "Every 4 s, cleanse 1 debuff and gain +15% all resistances for 3 s.",
                "Your direct damage is reduced by 8%"),
        ],
    },

    # ------------------------------------------------------------------
    # 166. Chấp Niệm Đạo — Way of Relentless Obsession (life)
    # ------------------------------------------------------------------
    {
        "id": "chap_niem",
        "name": "Chấp Niệm Đạo",
        "title": "Nhất Niệm Bất Hưu",
        "gloss": "Way of Relentless Obsession",
        "summary": "Single-minded focus ramping on repeated strikes and casts, refusing to yield until the target breaks.",
        "category": "life",
        "accent": "#9B5DE5",
        "req": {},
        "silhouette": "sil_chap_niem",
        "road_name": "Chấp Niệm Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Chấp (First Glimpse of Relentless Obsession)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "pierce_pct", "resist_pen_pct",
            "crit_chance_pct", "art_speed_pct", "status_duration_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "chuyen_chu", "name": "Chuyên Chú", "gloss": "Single-Minded Focus",
                "small_name": "Chú Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Mắt Không Rời (Unblinking Gaze)", [("accuracy_pct", [], 2.5)]),
                    ("Một Ý Niệm (One Single Thought)", [("attack_pct", [], 2.5)]),
                    ("Đánh Đúng Một Điểm (Strike the Same Spot)", [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Niệm Tích Thế (Single-Minded Ramp)", "Single-Minded Ramp", "major",
                             "Each hit you land grants 1 Obsession stack (max 10); each stack grants +2% damage."),
                "minors": [
                    eff("Nhắm Chặt (Locked Gaze)", "Locked Gaze", "minor", "+10% accuracy."),
                    eff("Không Phân Tâm (Undistracted)", "Undistracted", "minor", "+8% attack."),
                ],
            },
            {
                "id": "co_chap", "name": "Cố Chấp", "gloss": "Unyielding Cast",
                "small_name": "Cố Khí", "small": [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Lặp Lại Không Ngừng (Endless Repetition)", [("art_speed_pct", [], 2.5)]),
                    ("Không Chịu Thua (Refuse to Yield)", [("dao_tam", [], 2.5)]),
                    ("Bám Đuổi (Relentless Pursuit)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Cố Chấp Liên Quyết (Obsessive Recast)", "Obsessive Recast", "major",
                             "When you fire an art, gain 1 Obsession stack and +6% art speed for 4 s (stacks up to 3 times)."),
                "minors": [
                    eff("Thúc Giục (Relentless Cadence)", "Relentless Cadence", "minor", "+8% art speed."),
                    eff("Trượt Càng Đuổi (Missed Only Fuels It)", "Missed Only Fuels It", "minor", "When your attack is evaded, gain +15% accuracy for 4 s."),
                ],
            },
            {
                "id": "bat_xa", "name": "Bất Xả", "gloss": "Refusing to Let Go",
                "small_name": "Xả Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Không Buông Tha (Never Let Go)", [("pierce_pct", [], 2.5)]),
                    ("Khoan Sâu (Drill Deeper)", [("resist_pen_pct", [], 2.5)]),
                    ("Bám Chặt (Cling Tight)", [("pierce_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Bất Xả Bất Ly (Clinging Strike)", "Clinging Strike", "major",
                             "Your hits apply 1 Snared stack for 3 s (once per 2 s) and gain +12% armor penetration."),
                "minors": [
                    eff("Xuyên Sâu (Deep Bore)", "Deep Bore", "minor", "+10% armor penetration."),
                    eff("Kéo Dài Vết Thương (Prolong the Mark)", "Prolong the Mark", "minor", "+12% status duration."),
                ],
            },
            {
                "id": "cuong_niem", "name": "Cuồng Niệm", "gloss": "Burning Obsession",
                "small_name": "Niệm Khí", "small": [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Nung Nấu (Smoldering Focus)", [("crit_chance_pct", [], 2.5)]),
                    ("Bùng Cháy (Burning Will)", [("attack_pct", [], 2.5)]),
                    ("Khắc Cốt (Etched in Bone)", [("crit_chance_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Niệm Thành Hỏa (Obsession Ignites)", "Obsession Ignites", "major",
                             "At 6+ Obsession stacks, your hits apply 1 Fire debuff stack (once per 1.5 s) and gain +10% crit chance."),
                "minors": [
                    eff("Tập Trung Cao Độ (Pinpoint Focus)", "Pinpoint Focus", "minor", "+5% crit chance."),
                    eff("Đeo Bám (Dogged)", "Dogged", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "nhap_ma", "name": "Nhập Ma", "gloss": "Edge of Obsession",
                "small_name": "Ma Khí", "small": [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Bất Chấp Tổn Hao (Regardless of Cost)", [("attack_pct", [], 2.5)]),
                    ("Ý Niệm Sâu Thẳm (Abyssal Focus)", [("dao_tam", [], 2.5)]),
                    ("Liều Mình (All In)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nhập Niệm Vong Thân (Self-Forgetting Obsession)", "Self-Forgetting Obsession", "major",
                             "Deal +12% more damage, but your all resistances are reduced by 5%."),
                "minors": [
                    eff("Bỏ Qua Phòng Thủ (Forget Defense)", "Forget Defense", "minor", "+10% attack."),
                    eff("Chấp Niệm Sâu (Deep Fixation)", "Deep Fixation", "minor", "+6% cultivation speed during seclusion."),
                ],
            },
        ],
        "capstones": [
            cap("chuyen_chu", "Nhất Niệm Bất Diệt (One Unbroken Obsession)", "One Unbroken Obsession", "keystone",
                "Maximum Obsession stacks increased to 15; each stack also grants +1.5% accuracy and +2.5% damage.",
                "Your evade is reduced by 12%"),
            cap("co_chap", "Bất Đạt Bất Hưu (Never Rest Until It Lands)", "Never Rest Until It Lands", "keystone",
                "Gain +20% pierce and ignore 30% block; if an attack is evaded, immediately gain 2 Obsession stacks and +25% accuracy for 4 s.",
                "Your damage dampening is reduced by 10%"),
            cap("nhap_ma", "Chấp Niệm Thành Đạo (Obsession Forged Into Dao)", "Obsession Forged Into Dao", "keystone",
                "At 10+ Obsession stacks, gain +20% art speed, +15% crit chance, and +20% crit damage.",
                "Your healing received is reduced by 15%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rivalries & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("an_dat", "Unseen in Deep Mountains"), ("chap_niem", "Never Rest Until It Lands")),
    (("ngao", "Rather Break Than Bow"), ("khiem", "Great Skill Appears Clumsy")),
    (("tieu_ngao", "One Laugh Dissolves All Dread"), ("kho_hanh", "Fasting Beyond Pills")),
    (("lu_khach", "Weightless Departure"), ("an_tinh", "Idle Cloud, Wild Crane")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("lu_khach", "Treading Snow Without Trace"): (["evade"], []),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 159. an_dat ===
    "Hermitage Stillness": _dao_eff(
        "an_dat",
        "At fight start, gain a shield equal to 8% max health for 6 s and +12% all resistances for 6 s.",
        [{"id": "eff:Hermitage Stillness", "on": "fight_start",
          "do": [
              {"shield": {"target": "own", "share": 0.08, "for": 6}},
              {"mod": {"resist": 12, "for": 6}},
          ]}],
    ),
    "Simple Living": _world_eff(
        "an_dat",
        "+8% seclusion cultivation speed.",
        "seclusion",
    ),
    "Mist Veil": _dao_eff(
        "an_dat",
        "+8% ward efficiency.",
        [{"id": "eff:Mist Veil", "on": "always", "do": [{"mod": {"ward_pct": 8}}]}],
    ),
    "Vanish Into Mist": _dao_eff(
        "an_dat",
        "At fight start, apply Veiled to yourself for 3 s; while Veiled, gain +20% evade.",
        [
            {"id": "eff:Vanish Into Mist start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "for": 3}}]},
            {"id": "eff:Vanish Into Mist evd", "on": "always",
             "if": [{"read": "own.status.veiled", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 20}}]},
        ],
    ),
    "Hidden Tracks": _dao_eff(
        "an_dat",
        "+6% evade.",
        [{"id": "eff:Hidden Tracks", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Dim the Lantern": _world_eff(
        "an_dat",
        "+15% stealth in the wild.",
        "travel",
    ),
    "Stillness Unleashed": _dao_eff(
        "an_dat",
        "Gain +25% opening haste for 5 s and your first art fired deals +20% more damage.",
        [
            {"id": "eff:Stillness Unleashed haste", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 25, "for": 5}}]},
            {"id": "eff:Stillness Unleashed art", "on": "art_fired",
             "if": [{"read": "own.counter.an_dat_first_art", "op": "==", "value": 0}],
             "do": [
                 {"counter": {"id": "an_dat_first_art", "set": 1}},
                 {"mod": {"dmg_more": 20, "for": 2}},
             ]},
        ],
        counters=[{"id": "an_dat_first_art", "cap": 1}],
    ),
    "Wait for the Beat": _dao_eff(
        "an_dat",
        "+12% opening haste for 4 s.",
        [{"id": "eff:Wait for the Beat", "on": "fight_start",
          "do": [{"mod": {"opening_haste": 12, "for": 4}}]}],
    ),
    "Silent Bolt": _dao_eff(
        "an_dat",
        "Your first hit in a fight deals +15% damage.",
        [{"id": "eff:Silent Bolt", "on": "hit_landed",
          "if": [{"read": "own.counter.an_dat_first_hit", "op": "==", "value": 0}],
          "do": [
              {"counter": {"id": "an_dat_first_hit", "set": 1}},
              {"mod": {"dmg_more": 15, "for": 1}},
          ]}],
        counters=[{"id": "an_dat_first_hit", "cap": 1}],
    ),
    "Deep Mountain Quiet": _dao_eff(
        "an_dat",
        "Reduce incoming damage by 10%; when you evade an attack, restore 2% max health (once per 2 s).",
        [
            {"id": "eff:Deep Mountain Quiet dmp", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]},
            {"id": "eff:Deep Mountain Quiet evd", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"target": "own", "share": 0.02}}]},
        ],
    ),
    "Listen to the Brook": _dao_eff(
        "an_dat",
        "+8% all resistances.",
        [{"id": "eff:Listen to the Brook", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Mountain-Still Heart": _world_eff(
        "an_dat",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Dust-Free Clarity": _dao_eff(
        "an_dat",
        "Every 6 s, cleanse 1 debuff and gain +10% evade for 3 s.",
        [{"id": "eff:Dust-Free Clarity", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [
              {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
              {"mod": {"evade": 10, "for": 3}},
          ]}],
    ),
    "Dust-Light Heart": _dao_eff(
        "an_dat",
        "+10% status resistance.",
        [{"id": "eff:Dust-Light Heart", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Quiet Fortune": _world_eff(
        "an_dat",
        "+10% serendipity.",
        "events",
    ),
    "Unseen in Deep Mountains": _dao_eff(
        "an_dat",
        "At fight start, gain Veiled for 4 s and +30% evade for 6 s; while Veiled, your hits cannot be evaded.",
        [
            {"id": "eff:Unseen in Deep Mountains start", "on": "fight_start",
             "do": [
                 {"status": {"target": "own", "id": "veiled", "for": 4}},
                 {"mod": {"evade": 30, "for": 6}},
             ]},
            {"id": "eff:Unseen in Deep Mountains hit", "on": "always",
             "if": [{"read": "own.status.veiled", "op": ">", "value": 0}],
             "do": [{"mod": {"no_evade": 1}}]},
        ],
    ),
    "One Strike Out of Seclusion": _dao_eff(
        "an_dat",
        "Gain +40% opening haste for 6 s; your first art fired is a guaranteed crit and deals +30% more damage.",
        [
            {"id": "eff:One Strike Out of Seclusion haste", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 40, "for": 6}}]},
            {"id": "eff:One Strike Out of Seclusion art", "on": "art_fired",
             "if": [{"read": "own.counter.an_dat_cap_art", "op": "==", "value": 0}],
             "do": [
                 {"counter": {"id": "an_dat_cap_art", "set": 1}},
                 {"mod": {"sure_crit": 1, "dmg_more": 30, "for": 2}},
             ]},
        ],
        counters=[{"id": "an_dat_cap_art", "cap": 1}],
    ),
    "Heart Still as Mountain Water": _dao_eff(
        "an_dat",
        "Every 4 s, restore 3.5% max health and cleanse 1 debuff.",
        [{"id": "eff:Heart Still as Mountain Water", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [
              {"heal": {"target": "own", "share": 0.035}},
              {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
          ]}],
    ),

    # === 160. lu_khach ===
    "Light-Body Stride": _dao_eff(
        "lu_khach",
        "Gain +12% basic speed and +8% evade during the first 10 s of battle.",
        [{"id": "eff:Light-Body Stride", "on": "fight_start",
          "do": [{"mod": {"basic_speed": 12, "evade": 8, "for": 10}}]}],
    ),
    "Tireless Stride": _world_eff(
        "lu_khach",
        "+12% travel speed.",
        "travel",
    ),
    "Nimble Footwork": _dao_eff(
        "lu_khach",
        "+6% evade.",
        [{"id": "eff:Nimble Footwork", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Cicada Sheds Its Shell": _dao_eff(
        "lu_khach",
        "+25% escape chance; when you evade an attack, gain +12% evade for 3 s (once per 4 s).",
        [
            {"id": "eff:Cicada Sheds Its Shell esc", "on": "always", "do": [{"mod": {"escape": 25}}]},
            {"id": "eff:Cicada Sheds Its Shell evd", "on": "evaded", "limit": {"cooldown": 4.0},
             "do": [{"mod": {"evade": 12, "for": 3}}]},
        ],
    ),
    "Hidden Shortcut": _dao_eff(
        "lu_khach",
        "+12% escape chance.",
        [{"id": "eff:Hidden Shortcut", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Dodge the First Blow": _dao_eff(
        "lu_khach",
        "+15% evade for the first 4 s of battle.",
        [{"id": "eff:Dodge the First Blow", "on": "fight_start",
          "do": [{"mod": {"evade": 15, "for": 4}}]}],
    ),
    "First Step Momentum": _dao_eff(
        "lu_khach",
        "At fight start, gain +20% opening haste for 5 s and +1 Wind buff stack.",
        [{"id": "eff:First Step Momentum", "on": "fight_start",
          "do": [
              {"mod": {"opening_haste": 20, "for": 5}},
              {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}},
          ]}],
    ),
    "First Gust": _dao_eff(
        "lu_khach",
        "+8% art speed.",
        [{"id": "eff:First Gust", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Catch the Beat": _dao_eff(
        "lu_khach",
        "+10% basic speed for 5 s after fight start.",
        [{"id": "eff:Catch the Beat", "on": "fight_start",
          "do": [{"mod": {"basic_speed": 10, "for": 5}}]}],
    ),
    "Unstained by the Road": _dao_eff(
        "lu_khach",
        "+15% status resistance and +15% timer resistance.",
        [{"id": "eff:Unstained by the Road", "on": "always",
          "do": [{"mod": {"status_resist": 15, "timer_resist": 15}}]}],
    ),
    "Dew-Toughened": _dao_eff(
        "lu_khach",
        "+10% status resistance.",
        [{"id": "eff:Dew-Toughened", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Shake the Dust": _dao_eff(
        "lu_khach",
        "+10% timer resistance.",
        [{"id": "eff:Shake the Dust", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Ten-Thousand-Mile Pace": _dao_eff(
        "lu_khach",
        "Every 4 s, restore 2.5% max linh lực and gain +6% art speed for 3 s.",
        [{"id": "eff:Ten-Thousand-Mile Pace", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [
              {"gain_qi": {"target": "own", "share": 0.025}},
              {"mod": {"art_speed": 6, "for": 3}},
          ]}],
    ),
    "Pace the Breath": _dao_eff(
        "lu_khach",
        "+10% linh lực regeneration.",
        [{"id": "eff:Pace the Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Wayside Rest": _world_eff(
        "lu_khach",
        "+10% travel speed and +8% mission income.",
        "travel",
    ),
    "Weightless Departure": _dao_eff(
        "lu_khach",
        "Escape attempts succeed instantly and you gain +25% evade for the first 8 s of battle.",
        [
            {"id": "eff:Weightless Departure esc", "on": "always", "do": [{"mod": {"escape_instant": 1}}]},
            {"id": "eff:Weightless Departure evd", "on": "fight_start", "do": [{"mod": {"evade": 25, "for": 8}}]},
        ],
    ),
    "Treading Snow Without Trace": _dao_eff(
        "lu_khach",
        "Gain +35% opening haste for 6 s; each time you evade, gain +10% art speed for 3 s (stacks up to 3 times).",
        [
            {"id": "eff:Treading Snow Without Trace start", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 35, "for": 6}}]},
            {"id": "eff:Treading Snow Without Trace evd", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"mod": {"art_speed": 10, "for": 3}}]},
        ],
    ),
    "Unwearied by Wind and Dust": _dao_eff(
        "lu_khach",
        "Gain +25% timer resistance, +20% status resistance, and +12% linh lực regeneration.",
        [{"id": "eff:Unwearied by Wind and Dust", "on": "always",
          "do": [{"mod": {"timer_resist": 25, "status_resist": 20, "regen": 12}}]}],
    ),

    # === 161. kho_hanh ===
    "Pill-Free Tempered Body": _dao_eff(
        "kho_hanh",
        "Gain +10% damage dampening and +15% status resistance.",
        [{"id": "eff:Pill-Free Tempered Body", "on": "always",
          "do": [{"mod": {"dampen_taken": 10, "status_resist": 15}}]}],
    ),
    "No Borrowed Elixir": _world_eff(
        "kho_hanh",
        "+15% pill toxicity resistance.",
        "alchemy",
    ),
    "Pure Blood": _world_eff(
        "kho_hanh",
        "+8% health.",
        "character_sheet",
    ),
    "Scars Layered as Armor": _dao_eff(
        "kho_hanh",
        "Each time you take a hit, gain 1 Ascetic Grit stack (max 8); each stack grants +1.5% damage dampening.",
        [
            {"id": "eff:Scars Layered as Armor hit", "on": "hit_stopped", "limit": {"cooldown": 0.5},
             "do": [{"counter": {"id": "kho_hanh_grit", "add": 1}}]},
            {"id": "eff:Scars Layered as Armor mod", "on": "always",
             "scale": {"read": "own.counter.kho_hanh_grit", "per": 1, "cap": 8},
             "do": [{"mod": {"dampen_taken": 1.5}}]},
        ],
        counters=[{"id": "kho_hanh_grit", "cap": 10, "growing": True}],
    ),
    "Used to the Blow": _dao_eff(
        "kho_hanh",
        "Reduce incoming damage by 6%.",
        [{"id": "eff:Used to the Blow", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Iron Sinew": _world_eff(
        "kho_hanh",
        "+10% body shield.",
        "character_sheet",
    ),
    "Endure and Strike Back": _dao_eff(
        "kho_hanh",
        "When you take a hit, gain +3% damage for 5 s (stacks up to 5 times).",
        [{"id": "eff:Endure and Strike Back", "on": "hit_stopped", "limit": {"cooldown": 0.8},
          "do": [{"mod": {"dmg_more": 3, "for": 5}}]}],
    ),
    "Grit Teeth": _dao_eff(
        "kho_hanh",
        "When hit below 50% health, gain +8% all resistances for 3 s.",
        [{"id": "eff:Grit Teeth", "on": "hit_stopped", "limit": {"cooldown": 2.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"resist": 8, "for": 3}}]}],
    ),
    "Fearless Grit": _world_eff(
        "kho_hanh",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Marrow Renewal": _dao_eff(
        "kho_hanh",
        "Every 4 s, restore 2.5% max health; below 50% health, restore 4% instead.",
        [
            {"id": "eff:Marrow Renewal hi", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"heal": {"target": "own", "share": 0.025}}]},
            {"id": "eff:Marrow Renewal lo", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"heal": {"target": "own", "share": 0.04}}]},
        ],
    ),
    "Steady Mending": _dao_eff(
        "kho_hanh",
        "+12% health regeneration.",
        [{"id": "eff:Steady Mending", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Absorb Vitality": _dao_eff(
        "kho_hanh",
        "+10% healing received.",
        [{"id": "eff:Absorb Vitality", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Hardship Sharpens Will": _dao_eff(
        "kho_hanh",
        "At 4+ Ascetic Grit stacks, gain +15% all resistances and +10% status resistance.",
        [{"id": "eff:Hardship Sharpens Will", "on": "always",
          "if": [{"read": "own.counter.kho_hanh_grit", "op": ">=", "value": 4}],
          "do": [{"mod": {"resist": 15, "status_resist": 10}}]}],
        counters=[{"id": "kho_hanh_grit", "cap": 10, "growing": True}],
    ),
    "Night Vigil": _world_eff(
        "kho_hanh",
        "+5% cultivation speed.",
        "cultivation",
    ),
    "Unbent Will": _world_eff(
        "kho_hanh",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Fasting Beyond Pills": _dao_eff(
        "kho_hanh",
        "Gain +18% damage dampening, +25% status resistance, and +15% healing power.",
        [{"id": "eff:Fasting Beyond Pills", "on": "always",
          "do": [{"mod": {"dampen_taken": 18, "status_resist": 25, "healing": 15}}]}],
    ),
    "Tempered by a Hundred Blows": _dao_eff(
        "kho_hanh",
        "Each Ascetic Grit stack also grants +2.5% damage; maximum Ascetic Grit stacks increased to 10.",
        [
            {"id": "eff:Tempered by a Hundred Blows hit", "on": "hit_stopped", "limit": {"cooldown": 0.5},
             "do": [{"counter": {"id": "kho_hanh_grit", "add": 1}}]},
            {"id": "eff:Tempered by a Hundred Blows mod", "on": "always",
             "scale": {"read": "own.counter.kho_hanh_grit", "per": 1, "cap": 10},
             "do": [{"mod": {"dmg_more": 2.5}}]},
        ],
        counters=[{"id": "kho_hanh_grit", "cap": 10, "growing": True}],
    ),
    "Unbroken Ascetic Frame": _dao_eff(
        "kho_hanh",
        "While below 45% health, restore 3.5% max health every 3 s and gain +18% all resistances.",
        [
            {"id": "eff:Unbroken Ascetic Frame heal", "on": "pulse", "limit": {"cooldown": 3.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
             "do": [{"heal": {"target": "own", "share": 0.035}}]},
            {"id": "eff:Unbroken Ascetic Frame res", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
             "do": [{"mod": {"resist": 18}}]},
        ],
    ),

    # === 162. tieu_ngao ===
    "A Laugh Scatters Demons": _dao_eff(
        "tieu_ngao",
        "Gain +15% soul resistance; when you land a crit, gain +15% status resistance for 4 s.",
        [
            {"id": "eff:A Laugh Scatters Demons res", "on": "always", "do": [{"mod": {"soul_res": 15}}]},
            {"id": "eff:A Laugh Scatters Demons crit", "on": "crit",
             "do": [{"mod": {"status_resist": 15, "for": 4}}]},
        ],
    ),
    "Light Chuckle": _world_eff(
        "tieu_ngao",
        "+15% heart demon resistance.",
        "tam_ma",
    ),
    "Open Heart": _dao_eff(
        "tieu_ngao",
        "+10% soul resistance.",
        [{"id": "eff:Open Heart", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Audacious Refrain": _dao_eff(
        "tieu_ngao",
        "Gain +8% crit chance and +20% crit damage.",
        [{"id": "eff:Audacious Refrain", "on": "always",
          "do": [{"mod": {"crit": 8, "crit_mult": 20}}]}],
    ),
    "Smiling Edge": _dao_eff(
        "tieu_ngao",
        "+5% crit chance.",
        [{"id": "eff:Smiling Edge", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Mirthful Breath": _dao_eff(
        "tieu_ngao",
        "Crits restore 1.5% max linh lực (once per 1.5 s).",
        [{"id": "eff:Mirthful Breath", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"target": "own", "share": 0.015}}]}],
    ),
    "Carefree Step": _dao_eff(
        "tieu_ngao",
        "Gain +10% evade; when you evade an attack, gain +10% crit chance for 3 s.",
        [
            {"id": "eff:Carefree Step evd", "on": "always", "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Carefree Step crit", "on": "evaded",
             "do": [{"mod": {"crit": 10, "for": 3}}]},
        ],
    ),
    "Shrug It Off": _dao_eff(
        "tieu_ngao",
        "+6% evade.",
        [{"id": "eff:Shrug It Off", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Slip the Snare": _dao_eff(
        "tieu_ngao",
        "+12% timer resistance.",
        [{"id": "eff:Slip the Snare", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Whimsical Flourish": _dao_eff(
        "tieu_ngao",
        "Every time you land a crit, gain 1 Wind buff stack (once per 2 s) and +8% art speed for 3 s.",
        [{"id": "eff:Whimsical Flourish", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [
              {"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}},
              {"mod": {"art_speed": 8, "for": 3}},
          ]}],
    ),
    "Lively Cast": _dao_eff(
        "tieu_ngao",
        "+8% art speed.",
        [{"id": "eff:Lively Cast", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Resonant Laugh": _world_eff(
        "tieu_ngao",
        "Heart demon gain after fights is reduced by 15%.",
        "tam_ma",
    ),
    "Untamed Elegance": _dao_eff(
        "tieu_ngao",
        "Your crits apply 1 Exposed stack to the foe for 4 s (once per 2 s).",
        [{"id": "eff:Untamed Elegance", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "exposed", "n": 1, "for": 4}}]}],
    ),
    "Deft Flair": _dao_eff(
        "tieu_ngao",
        "+15% crit damage.",
        [{"id": "eff:Deft Flair", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Wandering Charm": _world_eff(
        "tieu_ngao",
        "+10% mission income.",
        "missions",
    ),
    "One Laugh Dissolves All Dread": _dao_eff(
        "tieu_ngao",
        "Every time you land a crit, cleanse 1 debuff (once per 2 s) and gain +20% soul resistance for 4 s.",
        [{"id": "eff:One Laugh Dissolves All Dread", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [
              {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
              {"mod": {"soul_res": 20, "for": 4}},
          ]}],
    ),
    "Carefree Swagger": _dao_eff(
        "tieu_ngao",
        "Your crits deal +35% crit damage and restore 3% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Carefree Swagger mult", "on": "always", "do": [{"mod": {"crit_mult": 35}}]},
            {"id": "eff:Carefree Swagger qi", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"target": "own", "share": 0.03}}]},
        ],
    ),
    "Unbound and Untethered": _dao_eff(
        "tieu_ngao",
        "Gain +30% timer resistance and +15% evade; when you evade an attack, gain +15% crit chance for 3 s.",
        [
            {"id": "eff:Unbound and Untethered mod", "on": "always",
             "do": [{"mod": {"timer_resist": 30, "evade": 15}}]},
            {"id": "eff:Unbound and Untethered evd", "on": "evaded",
             "do": [{"mod": {"crit": 15, "for": 3}}]},
        ],
    ),

    # === 163. ngao ===
    "Unbowed Pride": _dao_eff(
        "ngao",
        "While below 50% health, gain +15% damage and +12% all resistances.",
        [{"id": "eff:Unbowed Pride", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"dmg_more": 15, "resist": 12}}]}],
    ),
    "Stiff-Necked": _dao_eff(
        "ngao",
        "+10% status resistance.",
        [{"id": "eff:Stiff-Necked", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Proud Dao Heart": _world_eff(
        "ngao",
        "+2 dao tam.",
        "character_sheet",
    ),
    "Fearless Against the Strong": _dao_eff(
        "ngao",
        "Deal +18% more damage against foes whose health share is higher than yours.",
        [{"id": "eff:Fearless Against the Strong", "on": "always",
          "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.65}],
          "do": [{"mod": {"dmg_more": 18}}]}],
    ),
    "Undaunted": _dao_eff(
        "ngao",
        "+8% attack.",
        [{"id": "eff:Undaunted", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Sharp Gaze": _dao_eff(
        "ngao",
        "+12% crit damage.",
        [{"id": "eff:Sharp Gaze", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Ward-Scorning Strike": _dao_eff(
        "ngao",
        "Your hits gain +15% ward bypass and deal +15% more damage against shielded foes.",
        [
            {"id": "eff:Ward-Scorning Strike byp", "on": "always", "do": [{"mod": {"bypass": 15}}]},
            {"id": "eff:Ward-Scorning Strike shd", "on": "always",
             "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
    ),
    "Pierce Through": _dao_eff(
        "ngao",
        "+10% armor penetration.",
        [{"id": "eff:Pierce Through", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Through the Shield": _dao_eff(
        "ngao",
        "+8% pierce.",
        [{"id": "eff:Through the Shield", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Sky-Piercing Arrogance": _dao_eff(
        "ngao",
        "Gain +10% damage; each time you land a hit, gain 1 Fire buff stack (once per 3 s).",
        [
            {"id": "eff:Sky-Piercing Arrogance dmg", "on": "always", "do": [{"mod": {"dmg_more": 10}}]},
            {"id": "eff:Sky-Piercing Arrogance hit", "on": "hit_landed", "limit": {"cooldown": 3.0},
             "do": [{"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}]},
        ],
    ),
    "Head Held High": _dao_eff(
        "ngao",
        "+8% attack.",
        [{"id": "eff:Head Held High", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Haughty Bearing": _dao_eff(
        "ngao",
        "+10% soul resistance.",
        [{"id": "eff:Haughty Bearing", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Stand Alone Unbroken": _dao_eff(
        "ngao",
        "When you take a hit, gain +12% damage for 4 s (once per 3 s).",
        [{"id": "eff:Stand Alone Unbroken", "on": "hit_stopped", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"dmg_more": 12, "for": 4}}]}],
    ),
    "No Step Back": _dao_eff(
        "ngao",
        "Reduce incoming damage by 6%.",
        [{"id": "eff:No Step Back", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Unbending Pride": _dao_eff(
        "ngao",
        "+12% soul resistance.",
        [{"id": "eff:Unbending Pride", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Rather Break Than Bow": _dao_eff(
        "ngao",
        "Once per fight, refuse going down, restore 20% max health, and gain +30% damage for 6 s.",
        [{"id": "eff:Rather Break Than Bow", "on": "down", "limit": {"uses": 1},
          "do": [
              {"refuse_down": {"target": "own", "heal_share": 0.20}},
              {"mod": {"dmg_more": 30, "for": 6}},
          ]}],
    ),
    "Defying the Stronger Foe": _dao_eff(
        "ngao",
        "Deal +28% more damage against foes whose health share is higher than yours.",
        [{"id": "eff:Defying the Stronger Foe", "on": "always",
          "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.65}],
          "do": [{"mod": {"dmg_more": 28}}]}],
    ),
    "Pride Piercing Every Ward": _dao_eff(
        "ngao",
        "Your hits gain +25% ward bypass and deal +20% more damage against foes with an active shield.",
        [
            {"id": "eff:Pride Piercing Every Ward byp", "on": "always", "do": [{"mod": {"bypass": 25}}]},
            {"id": "eff:Pride Piercing Every Ward shd", "on": "always",
             "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"dmg_more": 20}}]},
        ],
    ),

    # === 164. khiem ===
    "Softness Absorbs Force": _dao_eff(
        "khiem",
        "Reduce incoming damage by 10% and cap single-hit damage at 28% of your max health.",
        [{"id": "eff:Softness Absorbs Force", "on": "always",
          "do": [{"mod": {"dampen_taken": 10, "max_hit_hp_share": 0.28}}]}],
    ),
    "Gentle Pace": _dao_eff(
        "khiem",
        "Reduce incoming damage by 6%.",
        [{"id": "eff:Gentle Pace", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Keep Harmony": _dao_eff(
        "khiem",
        "+8% all resistances.",
        [{"id": "eff:Keep Harmony", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Frugal Stream Never Runs Dry": _dao_eff(
        "khiem",
        "Reduce art linh lực costs by 14% and gain +12% linh lực regeneration.",
        [{"id": "eff:Frugal Stream Never Runs Dry", "on": "always",
          "do": [{"mod": {"cost_red": 0.14, "regen": 12}}]}],
    ),
    "Conserve Qi": _dao_eff(
        "khiem",
        "Reduce art linh lực costs by 8%.",
        [{"id": "eff:Conserve Qi", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Steady Trickle": _dao_eff(
        "khiem",
        "+10% linh lực regeneration.",
        [{"id": "eff:Steady Trickle", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Yield First, Arrive First": _dao_eff(
        "khiem",
        "When you block an attack, unleash a measured counter-hit (c_trig 0.45, once per 1.5 s).",
        [{"id": "eff:Yield First, Arrive First", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"free_hit": {"target": "foe", "c_trig": 0.45, "dtype": "phys"}}]}],
    ),
    "Catch the Blow": _dao_eff(
        "khiem",
        "+8 block rating.",
        [{"id": "eff:Catch the Blow", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Spot the Flaw": _dao_eff(
        "khiem",
        "After blocking, gain +12% accuracy for 3 s.",
        [{"id": "eff:Spot the Flaw", "on": "blocked",
          "do": [{"mod": {"acc": 12, "for": 3}}]}],
    ),
    "Low Ground Uncontending": _dao_eff(
        "khiem",
        "Gain +10 block rating and +12% status resistance; when hit, gain 1 Water buff stack (once per 3 s).",
        [
            {"id": "eff:Low Ground Uncontending mod", "on": "always",
             "do": [{"mod": {"block": 10, "status_resist": 12}}]},
            {"id": "eff:Low Ground Uncontending hit", "on": "hit_stopped", "limit": {"cooldown": 3.0},
             "do": [{"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
        ],
    ),
    "Bow Low": _dao_eff(
        "khiem",
        "+10% status resistance.",
        [{"id": "eff:Bow Low", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Even Temper": _dao_eff(
        "khiem",
        "+8% all resistances.",
        [{"id": "eff:Even Temper", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Humility Receives Benefit": _dao_eff(
        "khiem",
        "Gain +10% all resistances; every 5 s, restore 2% max linh lực.",
        [
            {"id": "eff:Humility Receives Benefit res", "on": "always", "do": [{"mod": {"resist": 10}}]},
            {"id": "eff:Humility Receives Benefit qi", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"gain_qi": {"target": "own", "share": 0.02}}]},
        ],
    ),
    "Heed Counsel": _world_eff(
        "khiem",
        "+4% breakthrough chance.",
        "breakthrough",
    ),
    "Slow and Sure": _world_eff(
        "khiem",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Great Skill Appears Clumsy": _dao_eff(
        "khiem",
        "Single hits cannot deal more than 22% of your max health and incoming damage is dampened by 12%.",
        [{"id": "eff:Great Skill Appears Clumsy", "on": "always",
          "do": [{"mod": {"max_hit_hp_share": 0.22, "dampen_taken": 12}}]}],
    ),
    "A Thin Stream Flows Far": _dao_eff(
        "khiem",
        "Reduce art linh lực costs by 20% and gain +18% linh lực regeneration.",
        [{"id": "eff:A Thin Stream Flows Far", "on": "always",
          "do": [{"mod": {"cost_red": 0.20, "regen": 18}}]}],
    ),
    "Yield First, Strike Last": _dao_eff(
        "khiem",
        "When you block or take a hit, unleash a counter-hit (c_trig 0.50, once per 1.5 s) and gain +10% art speed for 3 s.",
        [
            {"id": "eff:Yield First, Strike Last blk", "on": "blocked", "limit": {"cooldown": 1.5},
             "do": [
                 {"free_hit": {"target": "foe", "c_trig": 0.50, "dtype": "phys"}},
                 {"mod": {"art_speed": 10, "for": 3}},
             ]},
            {"id": "eff:Yield First, Strike Last hit", "on": "hit_stopped", "limit": {"cooldown": 1.5},
             "do": [
                 {"free_hit": {"target": "foe", "c_trig": 0.50, "dtype": "phys"}},
                 {"mod": {"art_speed": 10, "for": 3}},
             ]},
        ],
    ),

    # === 165. an_tinh ===
    "Serene Pulse Renewal": _dao_eff(
        "an_tinh",
        "Every 3 s, restore 2.5% max health.",
        [{"id": "eff:Serene Pulse Renewal", "on": "pulse", "limit": {"cooldown": 3.0},
          "do": [{"heal": {"target": "own", "share": 0.025}}]}],
    ),
    "Soft Breath": _dao_eff(
        "an_tinh",
        "+12% health regeneration.",
        [{"id": "eff:Soft Breath", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Easy Recovery": _dao_eff(
        "an_tinh",
        "+10% healing received.",
        [{"id": "eff:Easy Recovery", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Clear Heart Qi Flow": _dao_eff(
        "an_tinh",
        "Every 3 s, restore 2.5% max linh lực and gain +8% linh lực regeneration.",
        [
            {"id": "eff:Clear Heart Qi Flow reg", "on": "always", "do": [{"mod": {"regen": 8}}]},
            {"id": "eff:Clear Heart Qi Flow pls", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"gain_qi": {"target": "own", "share": 0.025}}]},
        ],
    ),
    "Quiet Spring": _dao_eff(
        "an_tinh",
        "+12% linh lực regeneration.",
        [{"id": "eff:Quiet Spring", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Untroubled Mind": _world_eff(
        "an_tinh",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Gentle Wind Ward": _dao_eff(
        "an_tinh",
        "Gain +15% ward efficiency and +20% cast ward duration; at fight start, gain a shield equal to 6% max health for 6 s.",
        [
            {"id": "eff:Gentle Wind Ward mod", "on": "always",
             "do": [{"mod": {"ward_pct": 15, "cast_ward_dur": 20}}]},
            {"id": "eff:Gentle Wind Ward shd", "on": "fight_start",
             "do": [{"shield": {"target": "own", "share": 0.06, "for": 6}}]},
        ],
    ),
    "Soft Silk": _dao_eff(
        "an_tinh",
        "+10% ward efficiency.",
        [{"id": "eff:Soft Silk", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Mild Breeze": _dao_eff(
        "an_tinh",
        "+12% cast ward duration.",
        [{"id": "eff:Mild Breeze", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Nourishing Vitality": _dao_eff(
        "an_tinh",
        "Gain +15% healing power; when you have a shield, gain +20% health regeneration.",
        [
            {"id": "eff:Nourishing Vitality heal", "on": "always", "do": [{"mod": {"healing": 15}}]},
            {"id": "eff:Nourishing Vitality shd", "on": "always",
             "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"hregen": 20}}]},
        ],
    ),
    "Restful Care": _dao_eff(
        "an_tinh",
        "+10% healing power.",
        [{"id": "eff:Restful Care", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Gentle Longevity": _world_eff(
        "an_tinh",
        "+8% lifespan.",
        "lifespan",
    ),
    "Clouds Scatter Trouble": _dao_eff(
        "an_tinh",
        "Every 5 s, cleanse 1 debuff and gain +8% all resistances for 3 s.",
        [{"id": "eff:Clouds Scatter Trouble", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [
              {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
              {"mod": {"resist": 8, "for": 3}},
          ]}],
    ),
    "Settle the Mind": _dao_eff(
        "an_tinh",
        "+8% all resistances.",
        [{"id": "eff:Settle the Mind", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unburdened": _dao_eff(
        "an_tinh",
        "Reduce incoming tick damage by 12%.",
        [{"id": "eff:Unburdened", "on": "always", "do": [{"mod": {"tick_block": 12}}]}],
    ),
    "Idle Cloud, Wild Crane": _dao_eff(
        "an_tinh",
        "Every 3 s, restore 3% max health and 3% max linh lực.",
        [{"id": "eff:Idle Cloud, Wild Crane", "on": "pulse", "limit": {"cooldown": 3.0},
          "do": [
              {"heal": {"target": "own", "share": 0.03}},
              {"gain_qi": {"target": "own", "share": 0.03}},
          ]}],
    ),
    "Gentle Breeze Ward": _dao_eff(
        "an_tinh",
        "Gain +25% ward efficiency; while you have a shield, gain +30% health and linh lực regeneration.",
        [
            {"id": "eff:Gentle Breeze Ward ward", "on": "always", "do": [{"mod": {"ward_pct": 25}}]},
            {"id": "eff:Gentle Breeze Ward reg", "on": "always",
             "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
             "do": [{"mod": {"hregen": 30, "regen": 30}}]},
        ],
    ),
    "At Peace Within": _dao_eff(
        "an_tinh",
        "Every 4 s, cleanse 1 debuff and gain +15% all resistances for 3 s.",
        [{"id": "eff:At Peace Within", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [
              {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
              {"mod": {"resist": 15, "for": 3}},
          ]}],
    ),

    # === 166. chap_niem ===
    "Single-Minded Ramp": _dao_eff(
        "chap_niem",
        "Each hit you land grants 1 Obsession stack (max 10); each stack grants +2% damage.",
        [
            {"id": "eff:Single-Minded Ramp hit", "on": "hit_landed",
             "do": [{"counter": {"id": "chap_niem_focus", "add": 1}}]},
            {"id": "eff:Single-Minded Ramp mod", "on": "always",
             "scale": {"read": "own.counter.chap_niem_focus", "per": 1, "cap": 10},
             "do": [{"mod": {"dmg_more": 2.0}}]},
        ],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
    "Locked Gaze": _dao_eff(
        "chap_niem",
        "+10% accuracy.",
        [{"id": "eff:Locked Gaze", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Undistracted": _dao_eff(
        "chap_niem",
        "+8% attack.",
        [{"id": "eff:Undistracted", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Obsessive Recast": _dao_eff(
        "chap_niem",
        "When you fire an art, gain 1 Obsession stack and +6% art speed for 4 s (stacks up to 3 times).",
        [{"id": "eff:Obsessive Recast", "on": "art_fired",
          "do": [
              {"counter": {"id": "chap_niem_focus", "add": 1}},
              {"mod": {"art_speed": 6, "for": 4}},
          ]}],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
    "Relentless Cadence": _dao_eff(
        "chap_niem",
        "+8% art speed.",
        [{"id": "eff:Relentless Cadence", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Missed Only Fuels It": _dao_eff(
        "chap_niem",
        "When your attack is evaded, gain +15% accuracy for 4 s.",
        [{"id": "eff:Missed Only Fuels It", "on": "evaded",
          "do": [{"mod": {"acc": 15, "for": 4}}]}],
    ),
    "Clinging Strike": _dao_eff(
        "chap_niem",
        "Your hits apply 1 Snared stack for 3 s (once per 2 s) and gain +12% armor penetration.",
        [
            {"id": "eff:Clinging Strike pen", "on": "always", "do": [{"mod": {"pen": 12}}]},
            {"id": "eff:Clinging Strike hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "weighed", "n": 1, "for": 3}}]},
        ],
    ),
    "Deep Bore": _dao_eff(
        "chap_niem",
        "+10% armor penetration.",
        [{"id": "eff:Deep Bore", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Prolong the Mark": _dao_eff(
        "chap_niem",
        "+12% status duration.",
        [{"id": "eff:Prolong the Mark", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Obsession Ignites": _dao_eff(
        "chap_niem",
        "At 6+ Obsession stacks, your hits apply 1 Fire debuff stack (once per 1.5 s) and gain +10% crit chance.",
        [
            {"id": "eff:Obsession Ignites crit", "on": "always",
             "if": [{"read": "own.counter.chap_niem_focus", "op": ">=", "value": 6}],
             "do": [{"mod": {"crit": 10}}]},
            {"id": "eff:Obsession Ignites hit", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.chap_niem_focus", "op": ">=", "value": 6}],
             "do": [{"stacks": {"side": "foe", "kind": "debuff", "el": "fire", "n": 1}}]},
        ],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
    "Pinpoint Focus": _dao_eff(
        "chap_niem",
        "+5% crit chance.",
        [{"id": "eff:Pinpoint Focus", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Dogged": _dao_eff(
        "chap_niem",
        "+8% pierce.",
        [{"id": "eff:Dogged", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Self-Forgetting Obsession": _dao_eff(
        "chap_niem",
        "Deal +12% more damage, but your all resistances are reduced by 5%.",
        [{"id": "eff:Self-Forgetting Obsession", "on": "always",
          "do": [{"mod": {"dmg_more": 12, "resist": -5}}]}],
    ),
    "Forget Defense": _dao_eff(
        "chap_niem",
        "+10% attack.",
        [{"id": "eff:Forget Defense", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Deep Fixation": _world_eff(
        "chap_niem",
        "+6% cultivation speed during seclusion.",
        "seclusion",
    ),
    "One Unbroken Obsession": _dao_eff(
        "chap_niem",
        "Maximum Obsession stacks increased to 15; each stack also grants +1.5% accuracy and +2.5% damage.",
        [
            {"id": "eff:One Unbroken Obsession hit", "on": "hit_landed",
             "do": [{"counter": {"id": "chap_niem_focus", "add": 1}}]},
            {"id": "eff:One Unbroken Obsession mod", "on": "always",
             "scale": {"read": "own.counter.chap_niem_focus", "per": 1, "cap": 15},
             "do": [{"mod": {"acc": 1.5, "dmg_more": 2.5}}]},
        ],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
    "Never Rest Until It Lands": _dao_eff(
        "chap_niem",
        "Gain +20% pierce and ignore 30% block; if an attack is evaded, immediately gain 2 Obsession stacks and +25% accuracy for 4 s.",
        [
            {"id": "eff:Never Rest Until It Lands mod", "on": "always",
             "do": [{"mod": {"pierce": 20, "ignore_block": 1}}]},
            {"id": "eff:Never Rest Until It Lands evd", "on": "evaded",
             "do": [
                 {"counter": {"id": "chap_niem_focus", "add": 2}},
                 {"mod": {"acc": 25, "for": 4}},
             ]},
        ],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
    "Obsession Forged Into Dao": _dao_eff(
        "chap_niem",
        "At 10+ Obsession stacks, gain +20% art speed, +15% crit chance, and +20% crit damage.",
        [{"id": "eff:Obsession Forged Into Dao", "on": "always",
          "if": [{"read": "own.counter.chap_niem_focus", "op": ">=", "value": 10}],
          "do": [{"mod": {"art_speed": 20, "crit": 15, "crit_mult": 20}}]}],
        counters=[{"id": "chap_niem_focus", "cap": 15, "growing": True}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "an_dat": {
        "name": "Ẩn Dật Đạo",
        "title": "Thâm Sơn Tĩnh Ngộ",
        "gloss": "Đạo của Ẩn Dật",
        "summary": "Ẩn cư tĩnh tu nơi núi sâu, mở đầu trận ẩn thân phục kích và tâm cảnh an tĩnh.",
    },
    "lu_khach": {
        "name": "Lữ Khách Đạo",
        "title": "Vạn Lý Độc Hành",
        "gloss": "Đạo của Lữ Khách",
        "summary": "Bộ pháp đường dài linh hoạt, thoát thân gọn gàng và tốc độ khai trận lanh lẹ.",
    },
    "kho_hanh": {
        "name": "Khổ Hạnh Đạo",
        "title": "Thiên Chùy Bách Khổ",
        "gloss": "Đạo của Khổ Hạnh",
        "summary": "Không nương nhờ đan dược, lấy vết sẹo làm giáp và chuyển hóa đòn chịu thành ý chí.",
    },
    "tieu_ngao": {
        "name": "Tiếu Ngạo Đạo",
        "title": "Nhất Tiếu Phong Vân",
        "gloss": "Đạo của Tiếu Ngạo",
        "summary": "Cười nhạo tâm ma và sợ hãi, phóng khoáng bạo kích và bước đi tự tại không ràng buộc.",
    },
    "ngao": {
        "name": "Ngạo Đạo",
        "title": "Ninh Chiết Bất Khuất",
        "gloss": "Đạo của Ngạo Cốt",
        "summary": "Thà gãy chứ không cúi, từ chối gục ngã và đánh mạnh hơn trước kẻ địch đầy máu hay có hộ thuẫn.",
    },
    "khiem": {
        "name": "Khiêm Đạo",
        "title": "Thượng Thiện Nhược Thủy",
        "gloss": "Đạo của Khiêm Hòa",
        "summary": "Hóa giải đòn nặng, tiết kiệm linh lực từng chiêu và hậu phát chế nhân trước kẻ ham công.",
    },
    "an_tinh": {
        "name": "An Dật Đạo",
        "title": "Thanh Phong Nhàn Vân",
        "gloss": "Đạo của An Dật",
        "summary": "Hồi phục nhẹ nhàng theo từng nhịp thở, dưỡng thần an ổn và hộ tráo thanh bình.",
    },
    "chap_niem": {
        "name": "Chấp Niệm Đạo",
        "title": "Nhất Niệm Bất Hưu",
        "gloss": "Đạo của Chấp Niệm",
        "summary": "Chuyên chú một niệm tích lũy qua từng đòn đánh và pháp quyết, không đạt mục đích quyết không ngừng.",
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
    # an_dat
    "Hermitage Stillness": {"name": "Tĩnh Thất Dưỡng Chân", "summary": "Đầu trận nhận hộ thuẫn bằng 8% sinh lực tối đa và tăng 12% mọi kháng tính trong 6 giây."},
    "Simple Living": {"name": "Đạm Bạc", "summary": "Tăng 8% tốc độ tu luyện khi bế quan."},
    "Mist Veil": {"name": "Màn Sương Cư", "summary": "Tăng 8% hiệu quả hộ tráo."},
    "Vanish Into Mist": {"name": "Ẩn Thân Nhập Vụ", "summary": "Đầu trận tự ẩn thân 3 giây; khi đang ẩn thân, tăng 20% né tránh."},
    "Hidden Tracks": {"name": "Ẩn Tung", "summary": "Tăng 6% né tránh."},
    "Dim the Lantern": {"name": "Tắt Đèn", "summary": "Tăng 15% khả năng ẩn hành ngoài hoang dã."},
    "Stillness Unleashed": {"name": "Tĩnh Cực Sinh Động", "summary": "Tăng 25% tốc độ khai trận trong 5 giây và pháp quyết đầu tiên gây thêm 20% sát thương."},
    "Wait for the Beat": {"name": "Chờ Nhịp", "summary": "Tăng 12% tốc độ khai trận trong 4 giây."},
    "Silent Bolt": {"name": "Mũi Tên Lặng", "summary": "Đòn đánh trúng đầu tiên trong trận gây thêm 15% sát thương."},
    "Deep Mountain Quiet": {"name": "Sơn Lâm Tịch Tĩnh", "summary": "Giảm 10% sát thương nhận vào; khi né tránh thành công, hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Listen to the Brook": {"name": "Nghe Suối", "summary": "Tăng 8% mọi kháng tính."},
    "Mountain-Still Heart": {"name": "Định Tâm", "summary": "Tăng 12% kháng tâm ma."},
    "Dust-Free Clarity": {"name": "Vong Trần Thanh Tâm", "summary": "Mỗi 6 giây thanh tẩy 1 trạng thái bất lợi và tăng 10% né tránh trong 3 giây."},
    "Dust-Light Heart": {"name": "Nhẹ Lòng", "summary": "Tăng 10% kháng trạng thái."},
    "Quiet Fortune": {"name": "Duyên Tĩnh", "summary": "Tăng 10% cơ duyên."},
    "Unseen in Deep Mountains": {"name": "Thâm Sơn Bất Kiến", "summary": "Đầu trận ẩn thân 4 giây và tăng 30% né tránh trong 6 giây; khi đang ẩn thân, đòn đánh không thể bị né tránh."},
    "One Strike Out of Seclusion": {"name": "Nhất Kích Xuất Sơn", "summary": "Tăng 40% tốc độ khai trận trong 6 giây; pháp quyết đầu tiên chắc chắn bạo kích và gây thêm 30% sát thương."},
    "Heart Still as Mountain Water": {"name": "Tâm Tĩnh Tự Thủy", "summary": "Mỗi 4 giây hồi 3,5% sinh lực tối đa và thanh tẩy 1 trạng thái bất lợi."},
    # lu_khach
    "Light-Body Stride": {"name": "Khinh Thân Hành Bộ", "summary": "Tăng 12% tốc độ đánh thường và 8% né tránh trong 10 giây đầu trận."},
    "Tireless Stride": {"name": "Đường Dài Không Mỏi", "summary": "Tăng 12% tốc độ di chuyển."},
    "Nimble Footwork": {"name": "Bộ Pháp Linh Hoạt", "summary": "Tăng 6% né tránh."},
    "Cicada Sheds Its Shell": {"name": "Kim Thiền Thoát Xác", "summary": "Tăng 25% tỷ lệ thoát thân; khi né tránh thành công, tăng 12% né tránh trong 3 giây."},
    "Hidden Shortcut": {"name": "Lối Tắt", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Dodge the First Blow": {"name": "Tránh Đòn Đầu", "summary": "Tăng 15% né tránh trong 4 giây đầu trận."},
    "First Step Momentum": {"name": "Tiên Thanh Đoạt Nhân", "summary": "Đầu trận tăng 20% tốc độ khai trận trong 5 giây và nhận 1 tầng Phong."},
    "First Gust": {"name": "Gió Đầu Mùa", "summary": "Tăng 8% tốc độ thi triển."},
    "Catch the Beat": {"name": "Chớp Nhịp", "summary": "Tăng 10% tốc độ đánh thường trong 5 giây đầu trận."},
    "Unstained by the Road": {"name": "Phong Trần Bất Nhiễm", "summary": "Tăng 15% kháng trạng thái và 15% kháng khống chế thời gian."},
    "Dew-Toughened": {"name": "Dầm Sương", "summary": "Tăng 10% kháng trạng thái."},
    "Shake the Dust": {"name": "Cởi Trói", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Ten-Thousand-Mile Pace": {"name": "Vạn Lý Trường Hành", "summary": "Mỗi 4 giây hồi 2,5% linh lực tối đa và tăng 6% tốc độ thi triển trong 3 giây."},
    "Pace the Breath": {"name": "Giữ Sức", "summary": "Tăng 10% hồi phục linh lực."},
    "Wayside Rest": {"name": "Quán Trọ Ven Đường", "summary": "Tăng 10% tốc độ di chuyển và 8% thu nhập nhiệm vụ."},
    "Weightless Departure": {"name": "Khinh Thân Vô Ảnh", "summary": "Thoát thân thành công tức thì và tăng 25% né tránh trong 8 giây đầu trận."},
    "Treading Snow Without Trace": {"name": "Đạp Tuyết Vô Ngân", "summary": "Tăng 35% tốc độ khai trận trong 6 giây; mỗi lần né tránh tăng 10% tốc độ thi triển trong 3 giây."},
    "Unwearied by Wind and Dust": {"name": "Phong Trần Bất Quyến", "summary": "Tăng 25% kháng khống chế thời gian, 20% kháng trạng thái và 12% hồi phục linh lực."},
    # kho_hanh
    "Pill-Free Tempered Body": {"name": "Tuyệt Đan Luyện Thể", "summary": "Giảm 10% sát thương nhận vào và tăng 15% kháng trạng thái."},
    "No Borrowed Elixir": {"name": "Không Mượn Ngoại Dược", "summary": "Tăng 15% kháng đan độc."},
    "Pure Blood": {"name": "Khí Huyết Thuần", "summary": "Tăng 8% sinh lực tối đa."},
    "Scars Layered as Armor": {"name": "Sẹo Chồng Thành Giáp", "summary": "Mỗi lần chịu đòn tích 1 tầng Nhẫn Khổ (tối đa 8), mỗi tầng giảm thêm 1,5% sát thương nhận vào."},
    "Used to the Blow": {"name": "Chịu Đòn Quen", "summary": "Giảm 6% sát thương nhận vào."},
    "Iron Sinew": {"name": "Gân Cốt Chắc", "summary": "Tăng 10% hộ thể."},
    "Endure and Strike Back": {"name": "Nhẫn Nhục Phụ Trọng", "summary": "Khi chịu đòn, tăng 3% sát thương trong 5 giây (cộng dồn nhiều lần)."},
    "Grit Teeth": {"name": "Cắn Răng", "summary": "Khi chịu đòn dưới 50% sinh lực, tăng 8% mọi kháng tính trong 3 giây."},
    "Fearless Grit": {"name": "Tâm Không Sợ", "summary": "Tăng 10% kháng tâm ma."},
    "Marrow Renewal": {"name": "Huyết Cốt Sinh Tái", "summary": "Mỗi 4 giây hồi 2,5% sinh lực tối đa; dưới 50% sinh lực hồi 4%."},
    "Steady Mending": {"name": "Hồi Sinh Chậm Mà Chắc", "summary": "Tăng 12% hồi phục sinh lực."},
    "Absorb Vitality": {"name": "Hấp Thu Sinh Khí", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Hardship Sharpens Will": {"name": "Khổ Tu Minh Tâm", "summary": "Khi có từ 4 tầng Nhẫn Khổ trở lên, tăng 15% mọi kháng tính và 10% kháng trạng thái."},
    "Night Vigil": {"name": "Luyện Đêm", "summary": "Tăng 5% tốc độ tu luyện."},
    "Unbent Will": {"name": "Ý Chí Vững", "summary": "Tăng 10% kháng tâm ma."},
    "Fasting Beyond Pills": {"name": "Bất Thực Đan Dược", "summary": "Giảm 18% sát thương nhận vào, tăng 25% kháng trạng thái và 15% hiệu quả hồi phục."},
    "Tempered by a Hundred Blows": {"name": "Bách Luyện Thành Cương", "summary": "Mỗi tầng Nhẫn Khổ tăng thêm 2,5% sát thương; giới hạn tầng Nhẫn Khổ tăng lên 10."},
    "Unbroken Ascetic Frame": {"name": "Cốt Nhục Bất Hoại", "summary": "Khi dưới 45% sinh lực, hồi 3,5% sinh lực tối đa mỗi 3 giây và tăng 18% mọi kháng tính."},
    # tieu_ngao
    "A Laugh Scatters Demons": {"name": "Nhất Tiếu Tán Ma", "summary": "Tăng 15% kháng thần hồn; khi bạo kích, tăng 15% kháng trạng thái trong 4 giây."},
    "Light Chuckle": {"name": "Cười Nhẹ", "summary": "Tăng 15% kháng tâm ma."},
    "Open Heart": {"name": "Tâm Khoáng", "summary": "Tăng 10% kháng thần hồn."},
    "Audacious Refrain": {"name": "Tiếu Ngạo Cuồng Ca", "summary": "Tăng 8% tỷ lệ bạo kích và 20% sát thương bạo kích."},
    "Smiling Edge": {"name": "Mũi Kiếm Cười", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Mirthful Breath": {"name": "Hồi Khí Theo Cười", "summary": "Bạo kích hồi phục 1,5% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Carefree Step": {"name": "Tiêu Dao Tự Tại", "summary": "Tăng 10% né tránh; khi né tránh thành công, tăng 10% tỷ lệ bạo kích trong 3 giây."},
    "Shrug It Off": {"name": "Nghiêng Vai Cười", "summary": "Tăng 6% né tránh."},
    "Slip the Snare": {"name": "Thoát Trói", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Whimsical Flourish": {"name": "Tùy Hứng Xuất Chiêu", "summary": "Mỗi khi bạo kích nhận 1 tầng Phong và tăng 8% tốc độ thi triển trong 3 giây."},
    "Lively Cast": {"name": "Nhanh Nhẹn", "summary": "Tăng 8% tốc độ thi triển."},
    "Resonant Laugh": {"name": "Cười Vang", "summary": "Giảm 15% tâm ma tích tụ sau chiến đấu."},
    "Untamed Elegance": {"name": "Phong Lưu Bất Kỷ", "summary": "Bạo kích gây 1 tầng Sơ Hở lên mục tiêu trong 4 giây (tối đa mỗi 2 giây)."},
    "Deft Flair": {"name": "Khéo Léo", "summary": "Tăng 15% sát thương bạo kích."},
    "Wandering Charm": {"name": "Duyên Giang Hồ", "summary": "Tăng 10% thu nhập nhiệm vụ."},
    "One Laugh Dissolves All Dread": {"name": "Nhất Tiếu Mẫn Ân Cừu", "summary": "Mỗi khi bạo kích, thanh tẩy 1 trạng thái bất lợi và tăng 20% kháng thần hồn trong 4 giây."},
    "Carefree Swagger": {"name": "Tiếu Ngạo Giang Hồ", "summary": "Tăng 35% sát thương bạo kích và bạo kích hồi 3% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Unbound and Untethered": {"name": "Vô Câu Vô Thúc", "summary": "Tăng 30% kháng khống chế thời gian và 15% né tránh; khi né tránh tăng 15% tỷ lệ bạo kích trong 3 giây."},
    # ngao
    "Unbowed Pride": {"name": "Ngạo Cốt Bất Khuất", "summary": "Khi dưới 50% sinh lực, tăng 15% sát thương và 12% mọi kháng tính."},
    "Stiff-Necked": {"name": "Cứng Cỏi", "summary": "Tăng 10% kháng trạng thái."},
    "Proud Dao Heart": {"name": "Đạo Tâm Ngạo", "summary": "Tăng 2 điểm đạo tâm."},
    "Fearless Against the Strong": {"name": "Kháng Cường Bất Úy", "summary": "Gây thêm 18% sát thương lên mục tiêu có tỷ lệ sinh lực cao hơn bản thân."},
    "Undaunted": {"name": "Chẳng Ngán", "summary": "Tăng 8% công kích."},
    "Sharp Gaze": {"name": "Ánh Nhìn Sắc", "summary": "Tăng 12% sát thương bạo kích."},
    "Ward-Scorning Strike": {"name": "Ngạo Thế Phá Tráo", "summary": "Đòn đánh bỏ qua thêm 15% hộ thuẫn và gây thêm 15% sát thương lên mục tiêu đang có hộ thuẫn."},
    "Pierce Through": {"name": "Chọc Thủng", "summary": "Tăng 10% xuyên giáp."},
    "Through the Shield": {"name": "Xuyên Thuẫn", "summary": "Tăng 8% xuyên thủng."},
    "Sky-Piercing Arrogance": {"name": "Ngạo Khí Lăng Vân", "summary": "Tăng 10% sát thương; mỗi đòn trúng ban cho 1 tầng Hỏa (tối đa mỗi 3 giây)."},
    "Head Held High": {"name": "Ngẩng Cao", "summary": "Tăng 8% công kích."},
    "Haughty Bearing": {"name": "Uy Nghi", "summary": "Tăng 10% kháng thần hồn."},
    "Stand Alone Unbroken": {"name": "Duy Ngã Độc Tôn", "summary": "Khi chịu đòn, tăng 12% sát thương trong 4 giây (tối đa mỗi 3 giây)."},
    "No Step Back": {"name": "Không Lùi", "summary": "Giảm 6% sát thương nhận vào."},
    "Unbending Pride": {"name": "Ý Chí Độc Tôn", "summary": "Tăng 12% kháng thần hồn."},
    "Rather Break Than Bow": {"name": "Ninh Tử Bất Khuất", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 20% sinh lực tối đa và tăng 30% sát thương trong 6 giây."},
    "Defying the Stronger Foe": {"name": "Dĩ Nhược Kháng Cường", "summary": "Gây thêm 28% sát thương lên mục tiêu có tỷ lệ sinh lực cao hơn bản thân."},
    "Pride Piercing Every Ward": {"name": "Ngạo Khí Xuyên Vân", "summary": "Đòn đánh bỏ qua thêm 25% hộ thuẫn và gây thêm 20% sát thương lên mục tiêu đang có hộ thuẫn."},
    # khiem
    "Softness Absorbs Force": {"name": "Nhu Hòa Hóa Kình", "summary": "Giảm 10% sát thương nhận vào và mỗi đòn đánh không thể gây quá 28% sinh lực tối đa."},
    "Gentle Pace": {"name": "Dịu Nhịp", "summary": "Giảm 6% sát thương nhận vào."},
    "Keep Harmony": {"name": "Giữ Hòa", "summary": "Tăng 8% mọi kháng tính."},
    "Frugal Stream Never Runs Dry": {"name": "Tế Lưu Bất Kiệt", "summary": "Giảm 14% tiêu hao linh lực pháp quyết và tăng 12% hồi phục linh lực."},
    "Conserve Qi": {"name": "Tiết Khí", "summary": "Giảm 8% tiêu hao linh lực pháp quyết."},
    "Steady Trickle": {"name": "Nhỏ Giọt", "summary": "Tăng 10% hồi phục linh lực."},
    "Yield First, Arrive First": {"name": "Hậu Phát Tiên Chí", "summary": "Khi đỡ gạt thành công, tung đòn phản kích chừng mực (tối đa mỗi 1,5 giây)."},
    "Catch the Blow": {"name": "Đón Lực", "summary": "Tăng 8 điểm đỡ gạt."},
    "Spot the Flaw": {"name": "Nhìn Kẽ Hở", "summary": "Sau khi đỡ gạt, tăng 12% độ chính xác trong 3 giây."},
    "Low Ground Uncontending": {"name": "Xử Hạ Bất Tranh", "summary": "Tăng 10 điểm đỡ gạt và 12% kháng trạng thái; khi chịu đòn nhận 1 tầng Thủy (tối đa mỗi 3 giây)."},
    "Bow Low": {"name": "Hạ Mình", "summary": "Tăng 10% kháng trạng thái."},
    "Even Temper": {"name": "Bình Tĩnh", "summary": "Tăng 8% mọi kháng tính."},
    "Humility Receives Benefit": {"name": "Khiêm Tốn Thụ Ích", "summary": "Tăng 10% mọi kháng tính; mỗi 5 giây hồi 2% linh lực tối đa."},
    "Heed Counsel": {"name": "Nghe Lời Khuyên", "summary": "Tăng 4% tỷ lệ đột phá."},
    "Slow and Sure": {"name": "Chậm Mà Vững", "summary": "Tăng 4% tốc độ tu luyện."},
    "Great Skill Appears Clumsy": {"name": "Đại Xảo Nhược Chuyết", "summary": "Một đòn đánh không thể gây quá 22% sinh lực tối đa và giảm 12% sát thương nhận vào."},
    "A Thin Stream Flows Far": {"name": "Tế Thủy Trường Lưu", "summary": "Giảm 20% tiêu hao linh lực pháp quyết và tăng 18% hồi phục linh lực."},
    "Yield First, Strike Last": {"name": "Hậu Phát Chế Nhân", "summary": "Khi đỡ gạt hoặc chịu đòn, tung đòn phản kích (tối đa mỗi 1,5 giây) và tăng 10% tốc độ thi triển trong 3 giây."},
    # an_tinh
    "Serene Pulse Renewal": {"name": "An Nhiên Tự Dưỡng", "summary": "Mỗi 3 giây hồi 2,5% sinh lực tối đa."},
    "Soft Breath": {"name": "Nhịp Thở Êm", "summary": "Tăng 12% hồi phục sinh lực."},
    "Easy Recovery": {"name": "Dễ Hồi Phục", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Clear Heart Qi Flow": {"name": "Thanh Tâm Tụ Linh", "summary": "Mỗi 3 giây hồi 2,5% linh lực tối đa và tăng 8% hồi phục linh lực."},
    "Quiet Spring": {"name": "Suối Nguồn Êm", "summary": "Tăng 12% hồi phục linh lực."},
    "Untroubled Mind": {"name": "Tâm Bất Nhiễm", "summary": "Tăng 12% kháng tâm ma."},
    "Gentle Wind Ward": {"name": "Hòa Phong Hộ Tráo", "summary": "Tăng 15% hiệu quả hộ tráo và 20% thời gian hộ tráo; đầu trận nhận hộ thuẫn 6% sinh lực tối đa trong 6 giây."},
    "Soft Silk": {"name": "Lụa Mềm", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Mild Breeze": {"name": "Hơi Gió Dịu", "summary": "Tăng 12% thời gian duy trì hộ tráo."},
    "Nourishing Vitality": {"name": "Dưỡng Thần Trường Sinh", "summary": "Tăng 15% hiệu quả hồi phục; khi có hộ thuẫn, tăng 20% hồi phục sinh lực."},
    "Restful Care": {"name": "An Dưỡng", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Gentle Longevity": {"name": "Thọ Nguyên Êm", "summary": "Tăng 8% thọ nguyên."},
    "Clouds Scatter Trouble": {"name": "Vân Tán Thanh Tịnh", "summary": "Mỗi 5 giây thanh tẩy 1 trạng thái bất lợi và tăng 8% mọi kháng tính trong 3 giây."},
    "Settle the Mind": {"name": "Lắng Lòng", "summary": "Tăng 8% mọi kháng tính."},
    "Unburdened": {"name": "Nhẹ Nhàng", "summary": "Chặn 12% sát thương theo nhịp nhận vào."},
    "Idle Cloud, Wild Crane": {"name": "Nhàn Vân Dã Hạc", "summary": "Mỗi 3 giây hồi 3% sinh lực tối đa và 3% linh lực tối đa."},
    "Gentle Breeze Ward": {"name": "Thanh Phong Hộ Thể", "summary": "Tăng 25% hiệu quả hộ tráo; khi có hộ thuẫn, tăng 30% hồi phục sinh lực và linh lực."},
    "At Peace Within": {"name": "Tâm An Vạn Pháp Bình", "summary": "Mỗi 4 giây thanh tẩy 1 trạng thái bất lợi và tăng 15% mọi kháng tính trong 3 giây."},
    # chap_niem
    "Single-Minded Ramp": {"name": "Nhất Niệm Tích Thế", "summary": "Mỗi đòn trúng tích 1 tầng Chấp Niệm (tối đa 10), mỗi tầng tăng 2% sát thương."},
    "Locked Gaze": {"name": "Nhắm Chặt", "summary": "Tăng 10% độ chính xác."},
    "Undistracted": {"name": "Không Phân Tâm", "summary": "Tăng 8% công kích."},
    "Obsessive Recast": {"name": "Cố Chấp Liên Quyết", "summary": "Khi thi triển pháp quyết, tích 1 tầng Chấp Niệm và tăng 6% tốc độ thi triển trong 4 giây."},
    "Relentless Cadence": {"name": "Thúc Giục", "summary": "Tăng 8% tốc độ thi triển."},
    "Missed Only Fuels It": {"name": "Trượt Càng Đuổi", "summary": "Khi bị né tránh, tăng 15% độ chính xác trong 4 giây."},
    "Clinging Strike": {"name": "Bất Xả Bất Ly", "summary": "Đòn đánh gây 1 tầng Trì Trệ trong 3 giây (tối đa mỗi 2 giây) và tăng 12% xuyên giáp."},
    "Deep Bore": {"name": "Xuyên Sâu", "summary": "Tăng 10% xuyên giáp."},
    "Prolong the Mark": {"name": "Kéo Dài Vết Thương", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Obsession Ignites": {"name": "Cuồng Niệm Thành Hỏa", "summary": "Từ 6 tầng Chấp Niệm trở lên, đòn đánh gây 1 tầng suy yếu Hỏa và tăng 10% tỷ lệ bạo kích."},
    "Pinpoint Focus": {"name": "Tập Trung Cao Độ", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Dogged": {"name": "Đeo Bám", "summary": "Tăng 8% xuyên thủng."},
    "Self-Forgetting Obsession": {"name": "Nhập Niệm Vong Thân", "summary": "Gây thêm 12% sát thương nhưng giảm 5% mọi kháng tính."},
    "Forget Defense": {"name": "Bỏ Qua Phòng Thủ", "summary": "Tăng 10% công kích."},
    "Deep Fixation": {"name": "Chấp Niệm Sâu", "summary": "Tăng 6% tốc độ tu luyện khi bế quan."},
    "One Unbroken Obsession": {"name": "Nhất Niệm Bất Diệt", "summary": "Giới hạn tầng Chấp Niệm tăng lên 15; mỗi tầng tăng 1,5% độ chính xác và 2,5% sát thương."},
    "Never Rest Until It Lands": {"name": "Bất Đạt Bất Hưu", "summary": "Tăng 20% xuyên thủng và bỏ qua đỡ gạt; khi bị né tránh, nhận ngay 2 tầng Chấp Niệm và tăng 25% độ chính xác trong 4 giây."},
    "Obsession Forged Into Dao": {"name": "Chấp Niệm Thành Đạo", "summary": "Từ 10 tầng Chấp Niệm trở lên, tăng 20% tốc độ thi triển, 15% tỷ lệ bạo kích và 20% sát thương bạo kích."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
