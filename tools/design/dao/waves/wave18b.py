#!/usr/bin/env python3
"""Wave 18b modular Dao Way definitions (8 Rules Ways, Docs 279-286).

Ways:
  279. tuong_khac  — Tương Khắc Đạo (Way of Mutual Restraint) [rules]
  280. tuong_sinh  — Tương Sinh Đạo (Way of Mutual Generation) [rules]
  281. luan_ly     — Luân Lý Đạo (Way of Order & Measure) [rules]
  282. luu_chuyen  — Lưu Chuyển Đạo (Way of Eternal Flux) [rules]
  283. hoa_giai    — Hóa Giải Đạo (Way of Dissolution) [rules]
  284. ky_luat     — Kỷ Luật Đạo (Way of Iron Discipline) [rules]
  285. hu_vo       — Hư Vô Đạo (Way of Void & Annihilation) [rules]
  286. khoi_nguyen — Bản Nguyên Đạo (Way of Genesis Root) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave18b import SILHOUETTES  # noqa: F401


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
    # 279. Tương Khắc Đạo — Way of Mutual Restraint (rules)
    # ------------------------------------------------------------------
    {
        "id": "tuong_khac",
        "name": "Tương Khắc Đạo",
        "title": "Ngũ Hành Tương Khắc",
        "gloss": "Way of Mutual Restraint",
        "summary": "Exploit elemental weaknesses and resist penetration to shatter opposing buffs.",
        "category": "rules",
        "accent": "#E88B5A",
        "req": {},
        "silhouette": "sil_tuong_khac",
        "road_name": "Khắc Tinh Lộ",
        "road_spec": [("resist_pen_pct", [], 2.0)],
        "start_name": "Ngộ Khắc (First Glimpse of Mutual Restraint)",
        "theme_stats": [
            "resist_pen_pct", "pierce_pct", "element_affinity_pct", "accuracy_pct",
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "ngu_khac", "name": "Ngũ Khắc", "gloss": "Fivefold Overcoming",
                "small_name": "Khắc Khí", "small": [("resist_pen_pct", [], 1.5), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Kim Phạt Mộc (Metal Fells Wood)", [("resist_pen_pct", [], 2.5)]),
                    ("Thủy Diệt Hỏa (Water Quenches Fire)", [("element_affinity_pct", [], 2.5)]),
                    ("Thổ Yểm Thủy (Earth Dams Water)", [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Khắc Chế Tương Phản (Opposing Phase Strike)", "Opposing Phase Strike", "major",
                             "Gain +14% resist penetration and +10% elemental damage against buffed foes."),
                "minors": [
                    eff("Mũi Nhọn Khắc Tinh (Bane Edge)", "Bane Edge", "minor", "+10% resist penetration."),
                    eff("Đoán Mệnh Ngũ Hành (Five-Phase Reading)", "Five-Phase Reading", "minor", "+8% accuracy."),
                ],
            },
            {
                "id": "pha_tuong", "name": "Phá Tướng", "gloss": "Aspect Breaker",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Đập Tan Hộ Pháp (Shatter the Aspect)", [("pierce_pct", [], 2.5)]),
                    ("Soi Khe Hở (Spot the Flaw)", [("crit_chance_pct", [], 2.0)]),
                    ("Chém Đứt Mạch (Cut the Vein)", [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Phá Tướng Đoạt Thế (Aspect-Shattering Blow)", "Aspect-Shattering Blow", "major",
                             "Your critical hits strip 1 buff from the foe (once per 3 s)."),
                "minors": [
                    eff("Rạn Nứt Linh Giáp (Cracked Spirit Plate)", "Cracked Spirit Plate", "minor",
                        "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s)."),
                    eff("Đâm Thẳng Tâm (Counter-Core Thrust)", "Counter-Core Thrust", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "thau_huyet", "name": "Thấu Huyệt", "gloss": "Seam Penetration",
                "small_name": "Thấu Khí", "small": [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Xuyên Kháng (Pierce Resistance)", [("resist_pen_pct", [], 2.5)]),
                    ("Định Chuẩn Khắc (Aim at the Weak)", [("accuracy_pct", [], 2.5)]),
                    ("Bén Nhọn Tột Cùng (Honed Bane)", [("crit_damage_pct", [], 2.0), ("pierce_pct", [], 1.0)]),
                ],
                "major": eff("Thấu Cốt Phá Kháng (Bone-Deep Penetration)", "Bone-Deep Penetration", "major",
                             "Every 3rd hit you land ignores 25% of foe resistance and grants +10% crit damage for 4 s."),
                "minors": [
                    eff("Khắc Ấn Sâu (Deep Restraint Mark)", "Deep Restraint Mark", "minor", "+12% status duration."),
                    eff("Đánh Vào Khe (Strike the Seam)", "Restraint Keen Edge", "minor", "+10% crit damage."),
                ],
            },
            {
                "id": "khac_che", "name": "Khắc Chế", "gloss": "Mutual Suppression",
                "small_name": "Chế Khí", "small": [("attack_pct", [], 1.5), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Áp Đảo Thế (Overwhelming Counter)", [("attack_pct", [], 2.5)]),
                    ("Giữ Thế Khắc (Hold the Restraint)", [("status_duration_pct", [], 2.5)]),
                    ("Đánh Vào Chỗ Yếu (Strike the Gap)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Áp Chế Tương Khắc (Suppressing Counter)", "Suppressing Counter", "major",
                             "When you strip or pierce a foe, gain +12% damage for 4 s (once per 2 s)."),
                "minors": [
                    eff("Khóa Mạch Khắc (Lock the Counter)", "Lock the Counter", "minor",
                        "Your arts apply 1 Exposed stack for 4 s (once per 2 s)."),
                    eff("Luận Ngũ Hành (Five-Phase Lore)", "Five-Phase Lore", "minor",
                        "Gain +10% success when refining elemental materials."),
                ],
            },
            {
                "id": "tuan_hinh", "name": "Tuần Hình", "gloss": "Restraint Cycle",
                "small_name": "Hình Khí", "small": [("crit_damage_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Vòng Khắc Chuyển (Turning Bane)", [("element_affinity_pct", [], 2.5)]),
                    ("Trọng Kích Khắc (Heavy Restraint)", [("crit_damage_pct", [], 2.5)]),
                    ("Chính Xác Tuyệt Đối (Exact Restraint)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tuần Hoàn Khắc Luật (Law of Returning Bane)", "Law of Returning Bane", "major",
                             "Landing an art grants +8% resist penetration for 5 s (stacks up to 3 times)."),
                "minors": [
                    eff("Cạnh Sắc Khắc (Restraint Edge)", "Restraint Edge", "minor", "+6% crit chance."),
                    eff("Linh Khắc (Spirit Bane)", "Spirit Bane", "minor", "+8% attack."),
                ],
            },
        ],
        "capstones": [
            cap("ngu_khac", "Ngũ Hành Tương Khắc (Fivefold Cycle Breaker)", "Fivefold Cycle Breaker", "keystone",
                "Gain +25% resist penetration and +15% damage on arts.", "Your resistance is reduced by 15%."),
            cap("pha_tuong", "Đoạn Tướng Phá Mệnh (Sever the Aspect)", "Sever the Aspect", "keystone",
                "Critical hits strip 1 buff from the foe and grant +18% damage for 3 s (once per 2 s).", "Your healing is reduced by 20%."),
            cap("khac_che", "Khắc Tinh Tuyệt Luật (Iron Law of Restraint)", "Iron Law of Restraint", "keystone",
                "Gain +20% resist penetration and +15% pierce; your crits apply 2 Sundered stacks.", "Your evade is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 280. Tương Sinh Đạo — Way of Mutual Generation (rules)
    # ------------------------------------------------------------------
    {
        "id": "tuong_sinh",
        "name": "Tương Sinh Đạo",
        "title": "Ngũ Hành Tương Sinh",
        "gloss": "Way of Mutual Generation",
        "summary": "Chain elemental arts in living succession so each strike feeds the next element.",
        "category": "rules",
        "accent": "#6AD49B",
        "req": {},
        "silhouette": "sil_tuong_sinh",
        "road_name": "Sinh Sinh Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Sinh (First Glimpse of Mutual Generation)",
        "theme_stats": [
            "element_affinity_pct", "art_speed_pct", "linh_luc_regen_pct", "stack_effect_pct",
            "linh_luc_pct", "healing_pct", "attack_pct", "basic_speed_pct",
        ],
        "facets": [
            {
                "id": "moc_sinh_hoa", "name": "Mộc Sinh Hỏa", "gloss": "Wood Feeds Fire",
                "small_name": "Mộc Hỏa", "small": [("element_affinity_pct", [], 2.0), ("attack_pct", [], 2.0)],
                "notables": [
                    ("Củi Khô Đón Lửa (Kindle the Flame)", [("element_affinity_pct", [], 3.0)]),
                    ("Lửa Bén Rừng Xanh (Blazing Grove)", [("attack_pct", [], 3.0)]),
                    ("Sinh Hỏa (Birthing Fire)", [("element_affinity_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Mộc Dẫn Hỏa Thế (Wood Kindles Flame)", "Wood Kindles Flame", "major",
                             "Each art you fire builds 1 Generation stack (cap 5); at 5 stacks, your next art deals +22% damage."),
                "minors": [
                    eff("Tia Lửa Đầu (First Spark)", "First Spark", "minor", "+8% elemental affinity."),
                    eff("Nhịp Cháy (Burning Cadence)", "Burning Cadence", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "hoa_sinh_tho", "name": "Hỏa Sinh Thổ", "gloss": "Fire Bears Earth",
                "small_name": "Hỏa Thổ", "small": [("stack_effect_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Tro Tàn Bồi Đất (Ash Enriches Soil)", [("stack_effect_pct", [], 2.5)]),
                    ("Đất Dày Nuôi Mầm (Deep Loam)", [("linh_luc_pct", [], 2.5)]),
                    ("Hòa Tro (Tempered Ash)", [("stack_effect_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Hỏa Luyện Thành Thổ (Ash Forges Earth)", "Ash Forges Earth", "major",
                             "When you fire an art, gain a 5% max HP shield (once per 3 s)."),
                "minors": [
                    eff("Tầng Dày (Thickened Layers)", "Thickened Layers", "minor", "+10% stack effect."),
                    eff("Bền Vững (Enduring Ground)", "Enduring Ground", "minor", "+10% stack duration."),
                ],
            },
            {
                "id": "tho_sinh_kim", "name": "Thổ Sinh Kim", "gloss": "Earth Forges Metal",
                "small_name": "Thổ Kim", "small": [("art_speed_pct", [], 2.0), ("basic_speed_pct", [], 2.0)],
                "notables": [
                    ("Quặng Đúc Thành Kim (Ore to Blade)", [("art_speed_pct", [], 2.5)]),
                    ("Sắc Bén Từ Đất (Earth-Born Edge)", [("basic_speed_pct", [], 2.5)]),
                    ("Kim Thổ Tương Thông (Metal-Earth Accord)", [("art_speed_pct", [], 1.5), ("stack_effect_pct", [], 1.5)]),
                ],
                "major": eff("Thổ Uẩn Kim Hoa (Ore Yields Bright Metal)", "Ore Yields Bright Metal", "major",
                             "Firing an art grants +6% art speed for 5 s (stacks up to 4 times)."),
                "minors": [
                    eff("Rèn Nhanh (Swift Forging)", "Swift Forging", "minor", "+8% basic speed."),
                    eff("Tinh Luyện Ngũ Hành (Five-Phase Refining)", "Five-Phase Refining", "minor",
                        "Gain +10% alchemy success when brewing elemental pills."),
                ],
            },
            {
                "id": "kim_sinh_thuy", "name": "Kim Sinh Thủy", "gloss": "Metal Gathers Water",
                "small_name": "Kim Thủy", "small": [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Sương Đọng Mũi Kiếm (Dew on the Blade)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Suối Nguồn Bất Tận (Unfailing Spring)", [("element_affinity_pct", [], 2.5)]),
                    ("Thủy Khí Tương Liên (Flowing Qi)", [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Kim Ngưng Bạch Lộ (Metal Condenses Dew)", "Metal Condenses Dew", "major",
                             "Every 2 arts you fire restore 5% max linh lực."),
                "minors": [
                    eff("Dòng Mát (Cool Stream)", "Cool Stream", "minor", "+10% linh lực regen."),
                    eff("Thuần Khiết (Pure Flow)", "Pure Flow", "minor", "+8% healing."),
                ],
            },
            {
                "id": "thuy_sinh_moc", "name": "Thủy Sinh Mộc", "gloss": "Water Nourishes Wood",
                "small_name": "Thủy Mộc", "small": [("healing_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Mưa Nhuần Cỏ Non (Rain on Young Shoots)", [("healing_pct", [], 2.5)]),
                    ("Rễ Sâu Hút Nước (Deep Roots Drink)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Sinh Cơ Tràn Đầy (Brimming Vitality)", [("healing_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Nhuần Vạn Mộc (Water Feeds the Grove)", "Water Feeds the Grove", "major",
                             "Every 3rd art you fire heals 5% max HP."),
                "minors": [
                    eff("Mầm Xanh (Green Sprout)", "Green Sprout", "minor", "+10% healing."),
                    eff("Nảy Nở (Fresh Bloom)", "Fresh Bloom", "minor", "+8% attack."),
                ],
            },
        ],
        "capstones": [
            cap("moc_sinh_hoa", "Ngũ Hành Tương Sinh (Endless Generation Wheel)", "Endless Generation Wheel", "keystone",
                "At 5 Generation stacks, consume them to deal +25% damage on your next art and restore 12% max linh lực.",
                "Your crit chance is reduced by 15%."),
            cap("tho_sinh_kim", "Ngũ Mẫu Luyện Kim (Forge of Five Mothers)", "Forge of Five Mothers", "keystone",
                "Each art fired grants +6% art speed and +5% stack power for 6 s (up to 4 stacks).",
                "Your evade is reduced by 15%."),
            cap("thuy_sinh_moc", "Sinh Sinh Bất Tức (Wellspring of Mutual Birth)", "Wellspring of Mutual Birth", "keystone",
                "Every 3rd art fired heals 5% max HP and restores 6% max linh lực.",
                "Your pierce is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 281. Luân Lý Đạo — Way of Order & Measure (rules)
    # ------------------------------------------------------------------
    {
        "id": "luan_ly",
        "name": "Luân Lý Đạo",
        "title": "Quy Củ Phương Viên",
        "gloss": "Way of Order & Measure",
        "summary": "Reward strict basic-art-basic cadence with rising precision and punish chaotic bursts.",
        "category": "rules",
        "accent": "#D4B878",
        "req": {},
        "silhouette": "sil_luan_ly",
        "road_name": "Quy Củ Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Luật (First Glimpse of Order & Measure)",
        "theme_stats": [
            "basic_speed_pct", "art_speed_pct", "accuracy_pct", "defense_pct",
            "dao_tam", "block_rating", "linh_luc_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "tiet_do", "name": "Tiết Độ", "gloss": "Measured Cadence",
                "small_name": "Tiết Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Nhịp Chuẩn (True Tempo)", [("basic_speed_pct", [], 2.5)]),
                    ("Đo Lường (Measured Eye)", [("accuracy_pct", [], 2.5)]),
                    ("Điều Độ (Tempered Pace)", [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nhịp Điệu Chuẩn Mực (Measured Cadence)", "Measured Cadence", "major",
                             "Each basic hit primes your next art for +14% damage (lasts 5 s)."),
                "minors": [
                    eff("Đúng Nhịp (Cadence Beat)", "Cadence Beat", "minor", "+8% basic speed."),
                    eff("Không Sai Sót (No Misstep)", "No Misstep", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "thu_tu", "name": "Thứ Tự", "gloss": "Strict Sequence",
                "small_name": "Tự Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Trước Sau Rõ Ràng (Clear Order)", [("art_speed_pct", [], 2.5)]),
                    ("Trình Tự Nghiêm Minh (Strict Sequence)", [("linh_luc_pct", [], 2.5)]),
                    ("Tuần Tự Tiến Bước (Step by Step)", [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Cơ Hậu Thuật (Basic Before Art)", "Basic Before Art", "major",
                             "Firing an art empowers your next basic hit with +20% damage and +12% accuracy."),
                "minors": [
                    eff("Tiết Kiệm Linh Lực (Measured Cost)", "Measured Cost", "minor", "+8% max linh lực."),
                    eff("Chỉnh Tề (Ordered Form)", "Ordered Form", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "quan_binh", "name": "Quân Bình", "gloss": "Balanced Scale",
                "small_name": "Bình Khí", "small": [("defense_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Thăng Bằng (Even Scale)", [("defense_pct", [], 2.5)]),
                    ("Đứng Vững (Steady Footing)", [("block_rating", [], 2.5)]),
                    ("Trung Dung (Golden Mean)", [("defense_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Bình Định Thế (Balanced Scale)", "Balanced Scale", "major",
                             "While you hold both a basic cadence stack and high linh lực, gain +14% block."),
                "minors": [
                    eff("Vững Chãi (Poised Stance)", "Poised Stance", "minor", "+10% defense."),
                    eff("Đỡ Đúng Lúc (Timely Parry)", "Timely Parry", "minor", "+10% block rating."),
                ],
            },
            {
                "id": "pham_quy", "name": "Phạm Quy", "gloss": "Sanction of Excess",
                "small_name": "Phạt Khí", "small": [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Trừng Trị Hỗn Loạn (Punish Chaos)", [("attack_pct", [], 2.5)]),
                    ("Đạo Tâm Vững Vàng (Ordered Heart)", [("dao_tam", [], 2.5)]),
                    ("Nghiêm Phạt (Stern Sanction)", [("attack_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Trừng Phạt Loạn Thế (Sanction of Excess)", "Sanction of Excess", "major",
                             "When the foe fires an art, gain +12% block for 4 s and advance your next timer by 0.4 s (once per 3 s)."),
                "minors": [
                    eff("Kỷ Cương (Strict Rule)", "Strict Rule", "minor", "+8% attack."),
                    eff("Đọc Sách Giữ Lễ (Study of Measure)", "Study of Measure", "minor",
                        "Gain +10% mission income from sect duties."),
                ],
            },
            {
                "id": "chinh_dao", "name": "Chính Đạo", "gloss": "Upright Doctrine",
                "small_name": "Chính Khí", "small": [("accuracy_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Chính Tâm (Upright Heart)", [("dao_tam", [], 2.5)]),
                    ("Quang Minh Chính Đại (Open & Upright)", [("accuracy_pct", [], 2.5)]),
                    ("Kiên Định Quy Tắc (Hold the Rule)", [("defense_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Chính Đạo Tuần Hoàn (Upright Cycle)", "Upright Cycle", "major",
                             "Every 4 alternating actions (basic/art) restore 6% max linh lực."),
                "minors": [
                    eff("Tâm Tĩnh (Calm Measure)", "Calm Measure", "minor", "+10% dao tâm."),
                    eff("Chính Xác (Exact Strike)", "Exact Strike", "minor", "+8% accuracy."),
                ],
            },
        ],
        "capstones": [
            cap("tiet_do", "Tiết Tấu Bất Loạn (Unbroken Cadence)", "Unbroken Cadence", "keystone",
                "Alternating basic hits and arts builds Cadence (cap 6), each granting +5% damage and +4% accuracy.",
                "Your crit damage is reduced by 20%."),
            cap("thu_tu", "Nhất Khởi Nhất Thuật (One Basic, One Art)", "One Basic, One Art", "keystone",
                "After a basic hit, your next art costs 25% less linh lực and deals +22% damage.",
                "Your basic speed is reduced by 15%."),
            cap("pham_quy", "Truất Loạn Quy Củ (Censure of Chaos)", "Censure of Chaos", "keystone",
                "When the foe fires an art, gain +15% block for 4 s and advance your next timer by 0.6 s (once per 2 s).",
                "Your evade is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 282. Lưu Chuyển Đạo — Way of Eternal Flux (rules)
    # ------------------------------------------------------------------
    {
        "id": "luu_chuyen",
        "name": "Lưu Chuyển Đạo",
        "title": "Chu Lưu Bất Tức",
        "gloss": "Way of Eternal Flux",
        "summary": "Cycle absorbed ward energy directly into linh lực recovery and surging art speed.",
        "category": "rules",
        "accent": "#5AC8E8",
        "req": {},
        "silhouette": "sil_luu_chuyen",
        "road_name": "Chu Lưu Lộ",
        "road_spec": [("ward_efficiency_pct", [], 2.0)],
        "start_name": "Ngộ Lưu (First Glimpse of Eternal Flux)",
        "theme_stats": [
            "ward_efficiency_pct", "cast_ward_duration_pct", "linh_luc_regen_pct", "art_speed_pct",
            "linh_luc_pct", "body_shield_pct", "resist_pct", "evade_pct",
        ],
        "facets": [
            {
                "id": "hoan_luu", "name": "Hoàn Lưu", "gloss": "Returning Current",
                "small_name": "Lưu Khí", "small": [("ward_efficiency_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Tráo Hút Linh (Ward Draws Spirit)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Dòng Chảy Ngược (Return Flow)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Vòng Xoáy Hộ Tráo (Ward Eddy)", [("ward_efficiency_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Hộ Tráo Hoàn Linh (Ward Returns Spirit)", "Ward Returns Spirit", "major",
                             "When your ward absorbs damage, restore 2.5% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Tráo Bền (Resilient Ward)", "Resilient Ward", "minor", "+10% ward efficiency."),
                    eff("Dòng Nhẹ (Light Current)", "Light Current", "minor", "+8% linh lực regen."),
                ],
            },
            {
                "id": "chuyen_hoa", "name": "Chuyển Hóa", "gloss": "Ward Transmutation",
                "small_name": "Hóa Khí", "small": [("cast_ward_duration_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Kéo Dài Hộ Tráo (Extended Ward)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Chuyển Lực Thành Tốc (Force to Speed)", [("art_speed_pct", [], 2.5)]),
                    ("Tráo Khí Giao Thoa (Ward-Qi Merge)", [("cast_ward_duration_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Chuyển Tráo Thành Tốc (Ward Into Haste)", "Ward Into Haste", "major",
                             "When your ward absorbs damage, gain +10% art speed for 4 s (stacks up to 3 times)."),
                "minors": [
                    eff("Hộ Tráo Dài Lâu (Lasting Ward)", "Lasting Ward", "minor", "+12% cast ward duration."),
                    eff("Vận Chuyển Nhanh (Swift Conduit)", "Swift Conduit", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "thuan_dong", "name": "Thuận Động", "gloss": "Unceasing Flow",
                "small_name": "Thuận Khí", "small": [("linh_luc_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Khí Hải Mênh Mông (Deep Spirit Sea)", [("linh_luc_pct", [], 2.5)]),
                    ("Lách Mình Theo Sóng (Ride the Current)", [("evade_pct", [], 2.5)]),
                    ("Thuận Thế Lưu Chuyển (With the Current)", [("linh_luc_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Thuận Thủy Thôi Chu (Current Speeds the Boat)", "Current Speeds the Boat", "major",
                             "While you have an active shield, gain +14% art speed and +10% linh lực regen."),
                "minors": [
                    eff("Biển Linh Lực (Spirit Reservoir)", "Spirit Reservoir", "minor", "+10% max linh lực."),
                    eff("Nước Chảy Không Dừng (Unbroken Stream)", "Unbroken Stream", "minor", "+6% evade."),
                ],
            },
            {
                "id": "tuan_hoan", "name": "Tuần Hoàn", "gloss": "Great Circulation",
                "small_name": "Hoàn Khí", "small": [("body_shield_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Hộ Thể Bền Bỉ (Steady Body Shield)", [("body_shield_pct", [], 2.5)]),
                    ("Kháng Lực Lưu Thông (Flowing Resistance)", [("resist_pct", [], 2.5)]),
                    ("Vòng Tròn Sinh Khí (Vital Circuit)", [("body_shield_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Tuần Hoàn Hộ Thân (Circulating Bastion)", "Circulating Bastion", "major",
                             "Every 3 arts you fire grant a 6% max HP shield."),
                "minors": [
                    eff("Giáp Khí (Spirit Armor)", "Spirit Armor", "minor", "+10% body shield."),
                    eff("Dẫn Khí Tu Luyện (Circulating Meditation)", "Circulating Meditation", "minor",
                        "+4% cultivation speed."),
                ],
            },
            {
                "id": "ung_bien", "name": "Ứng Biến", "gloss": "Fluid Adaptation",
                "small_name": "Biến Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Ứng Thời Mà Động (Move With Time)", [("art_speed_pct", [], 2.5)]),
                    ("Hóa Giải Áp Lực (Absorb Pressure)", [("resist_pct", [], 2.5)]),
                    ("Linh Hoạt Vô Ngại (Unhindered Flow)", [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Phản Tráo Xung Kích (Ward Overflow Surge)", "Ward Overflow Surge", "major",
                             "When your shield breaks, advance your next art timer by 0.8 s and restore 8% max linh lực."),
                "minors": [
                    eff("Đỡ Nhẹ (Soft Deflection)", "Soft Deflection", "minor", "+8% resist."),
                    eff("Dư Âm Hộ Tráo (Ward Echo)", "Ward Echo", "minor", "+8% cast ward duration."),
                ],
            },
        ],
        "capstones": [
            cap("hoan_luu", "Tráo Khí Hoàn Nguyên (Ward-to-Spirit Turbine)", "Ward-to-Spirit Turbine", "keystone",
                "When your ward absorbs damage, restore 3% max linh lực and gain +8% art speed for 4 s (up to 4 stacks).",
                "Your block rating is reduced by 15%."),
            cap("chuyen_hoa", "Lưu Chuyển Vô Ngại (Endless Conduit)", "Endless Conduit", "keystone",
                "Gain +25% ward efficiency and +20% cast ward duration; when your shield breaks, restore 15% max linh lực.",
                "Your damage is reduced by 12%."),
            cap("tuan_hoan", "Đạo Triều Tuần Hoàn (Tide of the Dao)", "Tide of the Dao", "keystone",
                "Every pulse, gain +12% art speed while shielded, or convert 4% max linh lực into a 6% max HP shield when unshielded.",
                "Your healing is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 283. Hóa Giải Đạo — Way of Dissolution (rules)
    # ------------------------------------------------------------------
    {
        "id": "hoa_giai",
        "name": "Hóa Giải Đạo",
        "title": "Hòa Khí Tiêu Dung",
        "gloss": "Way of Dissolution",
        "summary": "Peacefully cleanse enemy countdown timers and erode hostile debuff stacks to stillness.",
        "category": "rules",
        "accent": "#9ED9C0",
        "req": {},
        "silhouette": "sil_hoa_giai",
        "road_name": "Hóa Giải Lộ",
        "road_spec": [("timer_resist_pct", [], 2.0)],
        "start_name": "Ngộ Giải (First Glimpse of Dissolution)",
        "theme_stats": [
            "timer_resist_pct", "status_resist_pct", "healing_pct", "resist_pct",
            "evade_pct", "dao_tam", "tam_ma_resist_pct", "linh_luc_regen_pct",
        ],
        "facets": [
            {
                "id": "tieu_tan", "name": "Tiêu Tán", "gloss": "Gentle Dispersal",
                "small_name": "Tán Khí", "small": [("timer_resist_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Xua Tan Độc Khí (Dispel Miasma)", [("status_resist_pct", [], 2.5)]),
                    ("Trì Hoãn Hung Thế (Slow the Timer)", [("timer_resist_pct", [], 2.5)]),
                    ("Thanh Tẩy Nhẹ Nhàng (Soft Cleanse)", [("timer_resist_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Phong Tán Ách (Breeze Disperses Calamity)", "Breeze Disperses Calamity", "major",
                             "Every 4 pulses, cleanse 1 debuff from yourself and delay the foe's next timer by 0.5 s."),
                "minors": [
                    eff("Kháng Thời Hạn (Timer Ward)", "Timer Ward", "minor", "+12% timer resistance."),
                    eff("Kháng Trạng Thái (Status Calm)", "Status Calm", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "giai_ket", "name": "Giải Kết", "gloss": "Untying the Knot",
                "small_name": "Giải Khí", "small": [("status_resist_pct", [], 1.5), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Cởi Trói Kinh Mạch (Loosen the Bind)", [("status_resist_pct", [], 2.5)]),
                    ("Hồi Sinh Khí Mạch (Mend the Pulse)", [("healing_pct", [], 2.5)]),
                    ("Không Vướng Bận (Unbound)", [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Giải Kết Sinh Xuân (Untie and Renew)", "Untie and Renew", "major",
                             "Whenever you cleanse a debuff, heal 3.5% max HP (once per 2 s)."),
                "minors": [
                    eff("Tháo Gỡ (Gentle Unravel)", "Gentle Unravel", "minor", "+10% healing."),
                    eff("Thoát Thân (Slip Free)", "Slip Free", "minor", "+6% evade."),
                ],
            },
            {
                "id": "binh_hoa", "name": "Bình Hòa", "gloss": "Serene Equilibrium",
                "small_name": "Hòa Khí", "small": [("resist_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Hòa Dịu Sát Khí (Soften Hostility)", [("resist_pct", [], 2.5)]),
                    ("Nhẹ Tựa Lông Hồng (Feather Drift)", [("evade_pct", [], 2.5)]),
                    ("Bình Tâm Tĩnh Khí (Even Breath)", [("resist_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Bình Hòa Hóa Lực (Serenity Softens Force)", "Serenity Softens Force", "major",
                             "When you are hit by an art, gain +12% damage dampening for 3 s (once per 3 s)."),
                "minors": [
                    eff("Giảm Xung Kích (Cushion Impact)", "Cushion Impact", "minor", "+8% resist."),
                    eff("Lắng Dịu (Settle the Storm)", "Settle the Storm", "minor", "+8% linh lực regen."),
                ],
            },
            {
                "id": "tinh_tam", "name": "Tĩnh Tâm", "gloss": "Stillness of Mind",
                "small_name": "Tĩnh Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.0)],
                "notables": [
                    ("Đạo Tâm Bất Nhiễm (Unstained Heart)", [("dao_tam", [], 2.0)]),
                    ("Hóa Giải Tâm Ma (Dissolve Heart Demon)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Tâm An Vạn Sự An (Peaceful Mind)", [("dao_tam", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Tĩnh Ma Tiêu (Stillness Dissolves Demons)", "Stillness Dissolves Demons", "major",
                             "Gain +25% timer resistance and +20% status resistance while above 50% HP."),
                "minors": [
                    eff("Trừ Tà Niệm (Clear Stray Thought)", "Clear Stray Thought", "minor", "+12% tâm ma resist."),
                    eff("Tịnh Tâm Dưỡng Tính (Peaceful Seclusion)", "Peaceful Seclusion", "minor",
                        "Gain +10% seclusion recovery efficiency."),
                ],
            },
            {
                "id": "quy_chan", "name": "Quy Chân", "gloss": "Return to Simplicity",
                "small_name": "Chân Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("timer_resist_pct", [], 1.0)],
                "notables": [
                    ("Phản Phác (Return to Simple)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Đạm Nhiên (Serene Detachment)", [("timer_resist_pct", [], 2.5)]),
                    ("Thong Dong (Unhurried)", [("evade_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Quy Chân Tẩy Trần (Return and Wash Dust)", "Return and Wash Dust", "major",
                             "When you evade an attack, cleanse 1 debuff (once per 2 s)."),
                "minors": [
                    eff("Nhẹ Nhàng (Weightless)", "Weightless", "minor", "+8% evade."),
                    eff("Dòng Thanh Tịnh (Pure Current)", "Pure Current", "minor", "+10% linh lực regen."),
                ],
            },
        ],
        "capstones": [
            cap("tieu_tan", "Hòa Khí Tiêu Tai (Peaceful Dissolution)", "Peaceful Dissolution", "keystone",
                "Every 3 pulses, cleanse 2 debuffs from yourself and delay the foe's next timer by 0.8 s.",
                "Your crit chance is reduced by 15%."),
            cap("giai_ket", "Giải Kết Vạn Nan (Untie All Knots)", "Untie All Knots", "keystone",
                "Gain +35% timer resistance and +25% status resistance; each cleanse heals 4% max HP.",
                "Your pierce is reduced by 15%."),
            cap("binh_hoa", "Tĩnh Thủy Hóa Viêm (Still Water Dissolves Fire)", "Still Water Dissolves Fire", "keystone",
                "When hit by an art, cleanse 1 debuff and reduce incoming damage by 10% for 3 s.",
                "Your crit damage is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 284. Kỷ Luật Đạo — Way of Iron Discipline (rules)
    # ------------------------------------------------------------------
    {
        "id": "ky_luat",
        "name": "Kỷ Luật Đạo",
        "title": "Thiết Luật Bất Di",
        "gloss": "Way of Iron Discipline",
        "summary": "Lock your tempo in rigid iron poise to build compounding accuracy and unwavering block.",
        "category": "rules",
        "accent": "#9AA8B8",
        "req": {},
        "silhouette": "sil_ky_luat",
        "road_name": "Thiết Luật Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Ngộ Kỷ (First Glimpse of Iron Discipline)",
        "theme_stats": [
            "block_rating", "accuracy_pct", "defense_pct", "timer_resist_pct",
            "resist_pct", "khi_huyet_pct", "status_resist_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "bat_dong", "name": "Bất Động", "gloss": "Unshaken Stance",
                "small_name": "Định Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Như Sơn Nhạc (Like a Mountain)", [("block_rating", [], 2.5)]),
                    ("Thiết Bích (Iron Wall)", [("defense_pct", [], 2.5)]),
                    ("Thế Đứng Vững (Locked Stance)", [("block_rating", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiết Thân Bất Động (Iron-Poised Body)", "Iron-Poised Body", "major",
                             "Gain +15% block rating and immunity to Slowed Time."),
                "minors": [
                    eff("Cứng Cỏi (Steadfast)", "Steadfast", "minor", "+10% block rating."),
                    eff("Giáp Sắt (Iron Plate)", "Iron Plate", "minor", "+10% defense."),
                ],
            },
            {
                "id": "kiem_thuc", "name": "Kiểm Thúc", "gloss": "Self-Restraint",
                "small_name": "Kiểm Khí", "small": [("accuracy_pct", [], 1.5), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Ánh Nhìn Bén (Focused Gaze)", [("accuracy_pct", [], 2.5)]),
                    ("Tâm Bất Loạn (Disciplined Mind)", [("dao_tam", [], 2.0)]),
                    ("Chuẩn Xác Tuyệt Đối (Unerring Aim)", [("accuracy_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Kiểm Thúc Thành Chuẩn (Restraint Sharpens Aim)", "Restraint Sharpens Aim", "major",
                             "Each blocked attack grants +6% accuracy for 6 s (stacks up to 5 times)."),
                "minors": [
                    eff("Mắt Không Chớp (Unwavering Sightline)", "Unwavering Sightline", "minor", "+12% accuracy."),
                    eff("Vững Ý (Firm Resolve)", "Firm Resolve", "minor", "+10% dao tâm."),
                ],
            },
            {
                "id": "chan_chinh", "name": "Chấn Chỉnh", "gloss": "Iron Formation",
                "small_name": "Trận Khí", "small": [("timer_resist_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Không Rối Loạn (No Disorder)", [("timer_resist_pct", [], 2.5)]),
                    ("Chống Nhiễu Loạn (Resist Disruption)", [("status_resist_pct", [], 2.5)]),
                    ("Chỉnh Tề Hàng Ngũ (Closed Ranks)", [("defense_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Nghiêm Chỉnh Bất Xâm (Unbreached Discipline)", "Unbreached Discipline", "major",
                             "Gain +20% timer resistance and +18% status resistance."),
                "minors": [
                    eff("Kháng Thời (Hold the Clock)", "Hold the Clock", "minor", "+12% timer resistance."),
                    eff("Kháng Loạn (Steady Nerves)", "Steady Nerves", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "thu_tiet", "name": "Thủ Tiết", "gloss": "Steadfast Vigil",
                "small_name": "Thủ Khí", "small": [("khi_huyet_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Thân Khí Tráng Kiện (Stalwart Frame)", [("khi_huyet_pct", [], 2.5)]),
                    ("Chịu Đựng Bền Bỉ (Iron Endurance)", [("resist_pct", [], 2.5)]),
                    ("Thủ Thành Bất Bại (Hold the Post)", [("khi_huyet_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Thủ Tiết Phản Kích (Vigilant Counter)", "Vigilant Counter", "major",
                             "When you block an attack, deal a free counter hit (once per 2 s)."),
                "minors": [
                    eff("Khí Huyết Dày (Thick Vitality)", "Thick Vitality", "minor", "+8% max HP."),
                    eff("Luyện Quân Kỷ (Drill Discipline)", "Drill Discipline", "minor",
                        "Gain +10% formation upkeep efficiency."),
                ],
            },
            {
                "id": "tiet_che", "name": "Tiết Chế", "gloss": "Measured Force",
                "small_name": "Chế Khí", "small": [("accuracy_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Ra Đòn Có Chừng (Measured Strike)", [("accuracy_pct", [], 2.5)]),
                    ("Kìm Nén Sức Mạnh (Tempered Might)", [("resist_pct", [], 2.5)]),
                    ("Ổn Định Tuyệt Đối (Iron Balance)", [("block_rating", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Tích Thế Đợi Thời (Poised Readiness)", "Poised Readiness", "major",
                             "When you block an attack, gain +8% damage on your next hit (stacks up to 3 times)."),
                "minors": [
                    eff("Kháng Bền (Hardened Guard)", "Hardened Guard", "minor", "+8% resist."),
                    eff("Đỡ Chắc (Solid Guard)", "Solid Guard", "minor", "+8% block rating."),
                ],
            },
        ],
        "capstones": [
            cap("bat_dong", "Thiết Luật Bất Động (Iron-Locked Poise)", "Iron-Locked Poise", "keystone",
                "Your speed is locked and immune to delays; gain +30% block rating and +25% accuracy.",
                "You cannot evade attacks."),
            cap("kiem_thuc", "Nghiêm Minh Nhãn Giới (Compounding Sight)", "Compounding Sight", "keystone",
                "Each blocked attack grants +6% accuracy and +5% damage for 6 s (up to 5 stacks).",
                "Your basic speed is reduced by 15%."),
            cap("thu_tiet", "Thủ Vững Quân Kỷ (Unbroken Vigil)", "Unbroken Vigil", "keystone",
                "Gain +20% block rating and +20% timer resistance; blocking an attack restores 2% max linh lực.",
                "Your evade is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 285. Hư Vô Đạo — Way of Void & Annihilation (rules)
    # ------------------------------------------------------------------
    {
        "id": "hu_vo",
        "name": "Hư Vô Đạo",
        "title": "Vạn Pháp Quy Không",
        "gloss": "Way of Void & Annihilation",
        "summary": "Quench enemy on-hit momentum and drain combat intensity toward absolute zero.",
        "category": "rules",
        "accent": "#7A749E",
        "req": {},
        "silhouette": "sil_hu_vo",
        "road_name": "Quy Không Lộ",
        "road_spec": [("resist_pen_pct", [], 2.0)],
        "start_name": "Ngộ Hư (First Glimpse of Void & Annihilation)",
        "theme_stats": [
            "resist_pen_pct", "soul_res_pct", "stealth", "evade_pct",
            "linh_luc_pct", "status_resist_pct", "x_soul", "dao_tam",
        ],
        "facets": [
            {
                "id": "tinh_tich", "name": "Tịch Diệt", "gloss": "Silent Extinction",
                "small_name": "Diệt Khí", "small": [("resist_pen_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Dập Tắt Ngọn Lửa (Quench the Flame)", [("resist_pen_pct", [], 2.5)]),
                    ("Lẩn Vào Hư Vô (Fade to Nothing)", [("evade_pct", [], 2.5)]),
                    ("Tịch Lặng Tuyệt Đối (Dead Stillness)", [("resist_pen_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tịch Diệt Phong Mang (Quench Momentum)", "Quench Momentum", "major",
                             "When the foe gains a buff, delay their next timer by 0.4 s (once per 3 s)."),
                "minors": [
                    eff("Xuyên Hư (Void Pierce)", "Void Pierce", "minor", "+10% resist penetration."),
                    eff("Tránh Hư (Void Drift)", "Void Drift", "minor", "+6% evade."),
                ],
            },
            {
                "id": "thoat_tuc", "name": "Thoát Tục", "gloss": "Severing Intensity",
                "small_name": "Thoát Khí", "small": [("stealth", [], 1.5), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Ẩn Tung Hư Không (Step Into Void)", [("stealth", [], 2.0)]),
                    ("Hồn Bất Động (Hollow Soul)", [("soul_res_pct", [], 2.5)]),
                    ("Thoát Ly Chiến Cuộc (Detached Form)", [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thoát Tục Tiêu Thanh (Sever the Clamor)", "Sever the Clamor", "major",
                             "Gain +14% soul resistance and +10% damage dampening against foe arts."),
                "minors": [
                    eff("Vô Ảnh (Shadowless)", "Shadowless", "minor", "+8% stealth."),
                    eff("Tĩnh Hồn (Hollow Guard)", "Hollow Guard", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "kho_kiet", "name": "Khô Kiệt", "gloss": "Void Exhaustion",
                "small_name": "Kiệt Khí", "small": [("linh_luc_pct", [], 1.5), ("x_soul", [], 1.0)],
                "notables": [
                    ("Hố Đen Hút Khí (Void Sink)", [("linh_luc_pct", [], 2.5)]),
                    ("Thấu Hồn Hư Vô (Soul Annihilation)", [("x_soul", [], 2.0)]),
                    ("Cạn Kiệt Linh Mạch (Dry the Vein)", [("linh_luc_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Hư Vô Hút Linh (Void Drains Spirit)", "Void Drains Spirit", "major",
                             "Your hits burn 2.5% of the foe's linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Áp Chế Thần Hồn (Void Soul Pressure)", "Void Soul Pressure", "minor", "+8% soul damage."),
                    eff("Khoảng Không Sâu (Deep Hollow)", "Deep Hollow", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "vo_hinh", "name": "Vô Hình", "gloss": "Formless Void",
                "small_name": "Vô Khí", "small": [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Không Tướng (No Form)", [("evade_pct", [], 2.5)]),
                    ("Không Vết (No Trace)", [("status_resist_pct", [], 2.5)]),
                    ("Hư Tâm (Empty Mind)", [("dao_tam", [], 1.5), ("stealth", [], 1.5)]),
                ],
                "major": eff("Vô Hình Vô Tướng (Formless and Untouched)", "Formless and Untouched", "major",
                             "Every 4 pulses, gain +15% evade for 3 s."),
                "minors": [
                    eff("Không Dính Trần (Void Untouched)", "Void Untouched", "minor", "+10% status resistance."),
                    eff("Ẩn Mình Giữa Hư Không (Void Seclusion)", "Void Seclusion", "minor",
                        "Gain +10% stealth during travel and escape."),
                ],
            },
            {
                "id": "quy_khong", "name": "Quy Không", "gloss": "Return to Zero",
                "small_name": "Không Khí", "small": [("dao_tam", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Tâm Quy Hư Vô (Mind of Zero)", [("dao_tam", [], 2.0)]),
                    ("Xóa Bỏ Pháp Tắc (Erase the Law)", [("resist_pen_pct", [], 2.5)]),
                    ("Vạn Pháp Thành Không (All Laws Null)", [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Pháp Quy Không (All Laws Return to Zero)", "All Laws Return to Zero", "major",
                             "Your arts apply 1 Stagnation stack for 4 s (once per 2 s)."),
                "minors": [
                    eff("Tịch Tâm (Zero Heart)", "Zero Heart", "minor", "+10% dao tâm."),
                    eff("Hư Không Chấn (Void Pulse)", "Void Pulse", "minor", "+8% soul resistance."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_tich", "Diệt Hỏa Quy Hư (Void-Quench Extinguish)", "Void-Quench Extinguish", "keystone",
                "Your hits prevent foe on-hit gains (`immune_foe_on_hit`) and strip 1 buff on crit (once per 3 s).",
                "You also cannot trigger on-hit gains."),
            cap("kho_kiet", "Hút Cạn Linh Triều (Drain to Zero)", "Drain to Zero", "keystone",
                "Your hits burn 3% of the foe's linh lực and apply 1 Stagnation stack (once per 1.5 s).",
                "Your healing is reduced by 15%."),
            cap("quy_khong", "Quy Không Vô Tướng (Zero-Point Stillness)", "Zero-Point Stillness", "keystone",
                "When the foe fires an art, strip 1 buff from them (once per 3 s) and reduce incoming damage by 12%.",
                "Your crit chance is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 286. Bản Nguyên Đạo — Way of Genesis Root (rules)
    # ------------------------------------------------------------------
    {
        "id": "khoi_nguyen",
        "name": "Bản Nguyên Đạo",
        "title": "Thái Sơ Bản Nguyên",
        "gloss": "Way of Genesis Root",
        "summary": "Amplify opening-cycle speed and sharpen foundational basic and art clarity.",
        "category": "rules",
        "accent": "#F2D272",
        "req": {},
        "silhouette": "sil_khoi_nguyen",
        "road_name": "Thái Sơ Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Nguyên (First Glimpse of Genesis Root)",
        "theme_stats": [
            "basic_speed_pct", "art_speed_pct", "attack_pct", "khi_huyet_pct",
            "linh_luc_pct", "accuracy_pct", "ngo_tinh", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "so_khai", "name": "Sơ Khai", "gloss": "Primordial Dawn",
                "small_name": "Sơ Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Ánh Bình Minh Đầu (First Dawn)", [("basic_speed_pct", [], 2.5)]),
                    ("Khởi Thủ Thần Tốc (Opening Surge)", [("art_speed_pct", [], 2.5)]),
                    ("Tiên Phát Chế Nhân (Strike First)", [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thái Sơ Tiên Phát (First-Breath Surge)", "First-Breath Surge", "major",
                             "At fight start, gain +25% opening haste."),
                "minors": [
                    eff("Nhanh Tay (Genesis Quick Start)", "Genesis Quick Start", "minor", "+8% basic speed."),
                    eff("Khởi Thuật (First Cast)", "First Cast", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "can_ban", "name": "Căn Bản", "gloss": "Uncarved Root",
                "small_name": "Căn Khí", "small": [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Gốc Rễ Vững Chắc (Deep Root)", [("attack_pct", [], 2.5)]),
                    ("Đường Quyền Thuần Nhất (Pure Strike)", [("accuracy_pct", [], 2.5)]),
                    ("Công Phu Căn Cơ (Solid Grounding)", [("attack_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Căn Cơ Thuần Hậu (Pure Foundation)", "Pure Foundation", "major",
                             "Your basic hits deal +14% base coefficient damage and +8% accuracy."),
                "minors": [
                    eff("Chiêu Cơ Bản (Root Form)", "Root Form", "minor", "+8% attack."),
                    eff("Đánh Trúng Đích (Clear Target)", "Clear Target", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "thanh_truc", "name": "Thanh Trực", "gloss": "Pure Clarity",
                "small_name": "Thanh Khí", "small": [("ngo_tinh", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Sáng Suốt Ban Đầu (First Clarity)", [("ngo_tinh", [], 2.5)]),
                    ("Tu Hành Thuận Đạo (Natural Growth)", [("cultivation_speed_pct", [], 2.5)]),
                    ("Thông Suốt Căn Nguyên (Root Insight)", [("ngo_tinh", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Minh Triết Bản Nguyên (Genesis Clarity)", "Genesis Clarity", "major",
                             "At fight start, gain +12% damage and +12% accuracy for your opening cycle."),
                "minors": [
                    eff("Tư Chất Sáng (Bright Aptitude)", "Bright Aptitude", "minor", "+8% ngộ tính."),
                    eff("Tĩnh Tâm Ngộ Đạo (Root Meditation)", "Root Meditation", "minor",
                        "+3% cultivation speed."),
                ],
            },
            {
                "id": "nguyen_khi", "name": "Nguyên Khí", "gloss": "Genesis Breath",
                "small_name": "Nguyên Khí", "small": [("khi_huyet_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Khí Huyết Nguyên Sơ (Primal Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Linh Khí Sung Mãn (Full Spirit)", [("linh_luc_pct", [], 2.5)]),
                    ("Sinh Lực Ban Sơ (First Vitality)", [("khi_huyet_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Nguyên Khí Hộ Thân (Genesis Shield)", "Genesis Shield", "major",
                             "At fight start, gain a 10% max HP shield."),
                "minors": [
                    eff("Thân Khỏe (Hale Body)", "Hale Body", "minor", "+8% max HP."),
                    eff("Đạo Nguyên Sung Mãn (Full Dantian)", "Full Dantian", "minor", "+8% max linh lực."),
                ],
            },
            {
                "id": "van_khoi", "name": "Vạn Khởi", "gloss": "Fountainhead",
                "small_name": "Khởi Khí", "small": [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Muôn Nẻo Khởi Đầu (Thousand Starts)", [("art_speed_pct", [], 2.5)]),
                    ("Khí Thế Ban Đầu (Opening Might)", [("attack_pct", [], 2.5)]),
                    ("Đầu Xuôi Đuôi Lọt (Clean Opening)", [("basic_speed_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Pháp Chi Nguyên (Fountainhead of Arts)", "Fountainhead of Arts", "major",
                             "At fight start, restore 10% max linh lực and gain +10% art speed for 5 s."),
                "minors": [
                    eff("Khởi Pháp Nhanh (Swift Opening)", "Swift Opening", "minor", "+8% art speed."),
                    eff("Truyền Thừa Căn Bản (Root Study)", "Root Study", "minor",
                        "+2% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("so_khai", "Thái Sơ Khai Nguyên (Dawn of the First Breath)", "Dawn of the First Breath", "keystone",
                "At fight start, gain +40% opening haste; your first 3 arts deal +25% damage.",
                "Your status resistance is reduced by 15%."),
            cap("can_ban", "Phản Phác Quy Chân (Uncarved Foundation)", "Uncarved Foundation", "keystone",
                "Gain +18% basic hit coefficient, +15% accuracy, and +12% basic hit damage.",
                "Your art speed is reduced by 12%."),
            cap("nguyen_khi", "Nguyên Khí Tràn Đầy (Genesis Reservoir)", "Genesis Reservoir", "keystone",
                "At fight start, gain a 14% max HP shield and +20% opening haste.",
                "Your crit damage is reduced by 15%."),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("tuong_khac", "Fivefold Cycle Breaker"), ("tuong_sinh", "Endless Generation Wheel")),
    (("ky_luat", "Iron-Locked Poise"), ("luu_chuyen", "Ward-to-Spirit Turbine")),
    (("hu_vo", "Void-Quench Extinguish"), ("khoi_nguyen", "Dawn of the First Breath")),
    (("luan_ly", "Unbroken Cadence"), ("hoa_giai", "Peaceful Dissolution")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("luu_chuyen", "Ward-to-Spirit Turbine"): (["ward"], []),
    ("ky_luat", "Iron-Locked Poise"): ([], ["evade"]),
}

EFFECTS: dict[str, dict[str, Any]] = {
    # ------------------------------------------------------------------
    # 279. tuong_khac
    # ------------------------------------------------------------------
    "Opposing Phase Strike": _dao_eff(
        "tuong_khac",
        "Gain +14% resist penetration and +10% elemental damage against buffed foes.",
        [
            {"id": "eff:Opposing Phase Strike pen", "on": "always", "do": [{"mod": {"pen": 14}}]},
            {"id": "eff:Opposing Phase Strike dmg", "on": "always", "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}], "do": [{"mod": {"dmg_more": 10}}]},
        ],
    ),
    "Bane Edge": _dao_eff("tuong_khac", "+10% resist penetration.", [{"id": "eff:Bane Edge", "on": "always", "do": [{"mod": {"pen": 10}}]}]),
    "Five-Phase Reading": _dao_eff("tuong_khac", "+8% accuracy.", [{"id": "eff:Five-Phase Reading", "on": "always", "do": [{"mod": {"acc": 8}}]}]),
    "Aspect-Shattering Blow": _dao_eff(
        "tuong_khac",
        "Your critical hits strip 1 buff from the foe (once per 3 s).",
        [{"id": "eff:Aspect-Shattering Blow", "on": "crit", "limit": {"cooldown": 3.0}, "do": [{"strip": {"n": 1}}]}],
    ),
    "Cracked Spirit Plate": _dao_eff(
        "tuong_khac",
        "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s).",
        [{"id": "eff:Cracked Spirit Plate", "on": "crit", "limit": {"cooldown": 1.5}, "do": [{"status": {"id": "sundered", "stacks": 1, "dur": 4.0}}]}],
    ),
    "Counter-Core Thrust": _dao_eff("tuong_khac", "+8% pierce.", [{"id": "eff:Counter-Core Thrust", "on": "always", "do": [{"mod": {"pierce": 8}}]}]),
    "Bone-Deep Penetration": _dao_eff(
        "tuong_khac",
        "Every 3rd hit you land ignores 25% of foe resistance and grants +10% crit damage for 4 s.",
        [
            {"id": "eff:Bone-Deep Penetration count", "on": "hit_landed", "do": [{"counter": {"id": "tuong_khac_bone_cnt", "add": 1}}]},
            {"id": "eff:Bone-Deep Penetration proc", "on": "hit_landed", "if": [{"read": "own.counter.tuong_khac_bone_cnt", "op": ">=", "value": 3}], "do": [{"counter": {"id": "tuong_khac_bone_cnt", "set": 0}}, {"mod": {"pen": 25}}, {"mod": {"crit_mult": 10, "for": 4.0}}]},
        ],
        counters=[{"id": "tuong_khac_bone_cnt", "cap": 3}],
    ),
    "Deep Restraint Mark": _dao_eff("tuong_khac", "+12% status duration.", [{"id": "eff:Deep Restraint Mark", "on": "always", "do": [{"mod": {"status_dur": 12}}]}]),
    "Restraint Keen Edge": _dao_eff("tuong_khac", "+10% crit damage.", [{"id": "eff:Restraint Keen Edge", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}]),
    "Suppressing Counter": _dao_eff(
        "tuong_khac",
        "When you strip a foe or land a crit, gain +12% damage for 4 s (once per 2 s).",
        [{"id": "eff:Suppressing Counter", "on": "crit", "limit": {"cooldown": 2.0}, "do": [{"mod": {"dmg_more": 12, "for": 4.0}}]}],
    ),
    "Lock the Counter": _dao_eff(
        "tuong_khac",
        "Your arts apply 1 Exposed stack for 4 s (once per 2 s).",
        [{"id": "eff:Lock the Counter", "on": "art_fired", "limit": {"cooldown": 2.0}, "do": [{"status": {"id": "exposed", "stacks": 1, "dur": 4.0}}]}],
    ),
    "Five-Phase Lore": _world_eff("tuong_khac", "Gain +10% success when refining elemental materials.", "refining"),
    "Law of Returning Bane": _dao_eff(
        "tuong_khac",
        "Landing an art grants +8% resist penetration for 5 s (stacks up to 3 times).",
        [{"id": "eff:Law of Returning Bane", "on": "art_fired", "do": [{"mod": {"pen": 8, "for": 5.0}}]}],
    ),
    "Restraint Edge": _dao_eff("tuong_khac", "+6% crit chance.", [{"id": "eff:Restraint Edge", "on": "always", "do": [{"mod": {"crit": 6}}]}]),
    "Spirit Bane": _dao_eff("tuong_khac", "+8% damage.", [{"id": "eff:Spirit Bane", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}]),
    "Fivefold Cycle Breaker": _dao_eff(
        "tuong_khac",
        "Gain +25% resist penetration and +15% damage on arts.",
        [
            {"id": "eff:Fivefold Cycle Breaker", "on": "always", "do": [{"mod": {"pen": 25}}, {"mod": {"dmg_more": 15}}]},
            {"id": "eff:Fivefold Cycle Breaker closes", "on": "always", "do": [{"mod": {"resist": -15}}], "fixed": True},
        ],
    ),
    "Sever the Aspect": _dao_eff(
        "tuong_khac",
        "Critical hits strip 1 buff from the foe and grant +18% damage for 3 s (once per 2 s).",
        [
            {"id": "eff:Sever the Aspect", "on": "crit", "limit": {"cooldown": 2.0}, "do": [{"strip": {"n": 1}}, {"mod": {"dmg_more": 18, "for": 3.0}}]},
            {"id": "eff:Sever the Aspect closes", "on": "always", "do": [{"mod": {"healing": -20}}], "fixed": True},
        ],
    ),
    "Iron Law of Restraint": _dao_eff(
        "tuong_khac",
        "Gain +20% resist penetration and +15% pierce; your crits apply 2 Sundered stacks.",
        [
            {"id": "eff:Iron Law of Restraint mods", "on": "always", "do": [{"mod": {"pen": 20, "pierce": 15}}]},
            {"id": "eff:Iron Law of Restraint sunder", "on": "crit", "limit": {"cooldown": 1.0}, "do": [{"status": {"id": "sundered", "stacks": 2, "dur": 4.0}}]},
            {"id": "eff:Iron Law of Restraint closes", "on": "always", "do": [{"mod": {"evade": -12}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 280. tuong_sinh
    # ------------------------------------------------------------------
    "Wood Kindles Flame": _dao_eff(
        "tuong_sinh",
        "Each art you fire builds 1 Generation stack (cap 5); at 5 stacks, your next art deals +22% damage.",
        [
            {"id": "eff:Wood Kindles Flame stack", "on": "art_fired", "do": [{"counter": {"id": "tuong_sinh_gen", "add": 1, "cap": 5}}]},
            {"id": "eff:Wood Kindles Flame burst", "on": "art_fired", "if": [{"read": "own.counter.tuong_sinh_gen", "op": ">=", "value": 5}], "do": [{"counter": {"id": "tuong_sinh_gen", "set": 0}}, {"mod": {"dmg_more": 22, "for": 4.0}}]},
        ],
        counters=[{"id": "tuong_sinh_gen", "cap": 5}],
    ),
    "First Spark": _dao_eff("tuong_sinh", "+8% elemental damage.", [{"id": "eff:First Spark", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}]),
    "Burning Cadence": _dao_eff("tuong_sinh", "+8% art speed.", [{"id": "eff:Burning Cadence", "on": "always", "do": [{"mod": {"art_speed": 8}}]}]),
    "Ash Forges Earth": _dao_eff(
        "tuong_sinh",
        "When you fire an art, gain a 5% max HP shield (once per 3 s).",
        [{"id": "eff:Ash Forges Earth", "on": "art_fired", "limit": {"cooldown": 3.0}, "do": [{"shield": {"share": 0.05}}]}],
    ),
    "Thickened Layers": _dao_eff("tuong_sinh", "+10% stack power.", [{"id": "eff:Thickened Layers", "on": "always", "do": [{"mod": {"stack_more": 10}}]}]),
    "Enduring Ground": _dao_eff("tuong_sinh", "+10% stack duration.", [{"id": "eff:Enduring Ground", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}]),
    "Ore Yields Bright Metal": _dao_eff(
        "tuong_sinh",
        "Firing an art grants +6% art speed for 5 s (stacks up to 4 times).",
        [{"id": "eff:Ore Yields Bright Metal", "on": "art_fired", "do": [{"mod": {"art_speed": 6, "for": 5.0}}]}],
    ),
    "Swift Forging": _dao_eff("tuong_sinh", "+8% basic speed.", [{"id": "eff:Swift Forging", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}]),
    "Five-Phase Refining": _world_eff("tuong_sinh", "Gain +10% alchemy success when brewing elemental pills.", "alchemy"),
    "Metal Condenses Dew": _dao_eff(
        "tuong_sinh",
        "Every 2 arts you fire restore 5% max linh lực.",
        [
            {"id": "eff:Metal Condenses Dew count", "on": "art_fired", "do": [{"counter": {"id": "tuong_sinh_dew", "add": 1}}]},
            {"id": "eff:Metal Condenses Dew proc", "on": "art_fired", "if": [{"read": "own.counter.tuong_sinh_dew", "op": ">=", "value": 2}], "do": [{"counter": {"id": "tuong_sinh_dew", "set": 0}}, {"gain_qi": {"share": 0.05}}]},
        ],
        counters=[{"id": "tuong_sinh_dew", "cap": 2}],
    ),
    "Cool Stream": _dao_eff("tuong_sinh", "+10% linh lực regen.", [{"id": "eff:Cool Stream", "on": "always", "do": [{"mod": {"regen": 10}}]}]),
    "Pure Flow": _dao_eff("tuong_sinh", "+8% healing.", [{"id": "eff:Pure Flow", "on": "always", "do": [{"mod": {"healing": 8}}]}]),
    "Water Feeds the Grove": _dao_eff(
        "tuong_sinh",
        "Every 3rd art you fire heals 5% max HP.",
        [
            {"id": "eff:Water Feeds the Grove count", "on": "art_fired", "do": [{"counter": {"id": "tuong_sinh_grove", "add": 1}}]},
            {"id": "eff:Water Feeds the Grove proc", "on": "art_fired", "if": [{"read": "own.counter.tuong_sinh_grove", "op": ">=", "value": 3}], "do": [{"counter": {"id": "tuong_sinh_grove", "set": 0}}, {"heal": {"share": 0.05}}]},
        ],
        counters=[{"id": "tuong_sinh_grove", "cap": 3}],
    ),
    "Green Sprout": _dao_eff("tuong_sinh", "+10% healing.", [{"id": "eff:Green Sprout", "on": "always", "do": [{"mod": {"healing": 10}}]}]),
    "Fresh Bloom": _dao_eff("tuong_sinh", "+8% damage.", [{"id": "eff:Fresh Bloom", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}]),
    "Endless Generation Wheel": _dao_eff(
        "tuong_sinh",
        "At 5 Generation stacks, consume them to deal +25% damage on your next art and restore 12% max linh lực.",
        [
            {"id": "eff:Endless Generation Wheel stack", "on": "art_fired", "do": [{"counter": {"id": "tuong_sinh_wheel", "add": 1, "cap": 5}}]},
            {"id": "eff:Endless Generation Wheel proc", "on": "art_fired", "if": [{"read": "own.counter.tuong_sinh_wheel", "op": ">=", "value": 5}], "do": [{"counter": {"id": "tuong_sinh_wheel", "set": 0}}, {"gain_qi": {"share": 0.12}}, {"mod": {"dmg_more": 25, "for": 4.0}}]},
            {"id": "eff:Endless Generation Wheel closes", "on": "always", "do": [{"mod": {"crit": -15}}], "fixed": True},
        ],
        counters=[{"id": "tuong_sinh_wheel", "cap": 5}],
    ),
    "Forge of Five Mothers": _dao_eff(
        "tuong_sinh",
        "Each art fired grants +6% art speed and +5% stack power for 6 s (up to 4 stacks).",
        [
            {"id": "eff:Forge of Five Mothers", "on": "art_fired", "do": [{"mod": {"art_speed": 6, "stack_more": 5, "for": 6.0}}]},
            {"id": "eff:Forge of Five Mothers closes", "on": "always", "do": [{"mod": {"evade": -15}}], "fixed": True},
        ],
    ),
    "Wellspring of Mutual Birth": _dao_eff(
        "tuong_sinh",
        "Every 3rd art fired heals 5% max HP and restores 6% max linh lực.",
        [
            {"id": "eff:Wellspring of Mutual Birth cnt", "on": "art_fired", "do": [{"counter": {"id": "tuong_sinh_well", "add": 1}}]},
            {"id": "eff:Wellspring of Mutual Birth proc", "on": "art_fired", "if": [{"read": "own.counter.tuong_sinh_well", "op": ">=", "value": 3}], "do": [{"counter": {"id": "tuong_sinh_well", "set": 0}}, {"heal": {"share": 0.05}}, {"gain_qi": {"share": 0.06}}]},
            {"id": "eff:Wellspring of Mutual Birth closes", "on": "always", "do": [{"mod": {"pierce": -15}}], "fixed": True},
        ],
        counters=[{"id": "tuong_sinh_well", "cap": 3}],
    ),

    # ------------------------------------------------------------------
    # 281. luan_ly
    # ------------------------------------------------------------------
    "Measured Cadence": _dao_eff(
        "luan_ly",
        "Each basic hit primes your next art for +14% damage (lasts 5 s).",
        [{"id": "eff:Measured Cadence", "on": "hit_landed", "filter": {"kind": "basic"}, "do": [{"mod": {"dmg_more": 14, "for": 5.0}}]}],
    ),
    "Cadence Beat": _dao_eff("luan_ly", "+8% basic speed.", [{"id": "eff:Cadence Beat", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}]),
    "No Misstep": _dao_eff("luan_ly", "+10% accuracy.", [{"id": "eff:No Misstep", "on": "always", "do": [{"mod": {"acc": 10}}]}]),
    "Basic Before Art": _dao_eff(
        "luan_ly",
        "Firing an art empowers your next basic hit with +20% damage and +12% accuracy.",
        [{"id": "eff:Basic Before Art", "on": "art_fired", "do": [{"mod": {"dmg_more": 20, "acc": 12, "for": 4.0}}]}],
    ),
    "Measured Cost": _dao_eff("luan_ly", "+8% cost reduction.", [{"id": "eff:Measured Cost", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}]),
    "Ordered Form": _dao_eff("luan_ly", "+8% art speed.", [{"id": "eff:Ordered Form", "on": "always", "do": [{"mod": {"art_speed": 8}}]}]),
    "Balanced Scale": _dao_eff(
        "luan_ly",
        "While above 50% linh lực, gain +14% block rating.",
        [{"id": "eff:Balanced Scale", "on": "always", "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"block": 14}}]}],
    ),
    "Poised Stance": _dao_eff("luan_ly", "+10% resist.", [{"id": "eff:Poised Stance", "on": "always", "do": [{"mod": {"resist": 10}}]}]),
    "Timely Parry": _dao_eff("luan_ly", "+10% block rating.", [{"id": "eff:Timely Parry", "on": "always", "do": [{"mod": {"block": 10}}]}]),
    "Sanction of Excess": _dao_eff(
        "luan_ly",
        "When the foe fires an art, gain +12% block for 4 s and advance your next timer by 0.4 s (once per 3 s).",
        [{"id": "eff:Sanction of Excess", "on": "foe_art_fired", "limit": {"cooldown": 3.0}, "do": [{"mod": {"block": 12, "for": 4.0}}, {"timer": {"side": "own", "which": "next", "by": -0.4}}]}],
    ),
    "Strict Rule": _dao_eff("luan_ly", "+8% damage.", [{"id": "eff:Strict Rule", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}]),
    "Study of Measure": _world_eff("luan_ly", "Gain +10% mission income from sect duties.", "missions"),
    "Upright Cycle": _dao_eff(
        "luan_ly",
        "Every 4 alternating actions (basic/art) restore 6% max linh lực.",
        [
            {"id": "eff:Upright Cycle basic", "on": "hit_landed", "filter": {"kind": "basic"}, "do": [{"counter": {"id": "luan_ly_cyc", "add": 1}}]},
            {"id": "eff:Upright Cycle art", "on": "art_fired", "do": [{"counter": {"id": "luan_ly_cyc", "add": 1}}]},
            {"id": "eff:Upright Cycle proc", "on": "pulse", "if": [{"read": "own.counter.luan_ly_cyc", "op": ">=", "value": 4}], "do": [{"counter": {"id": "luan_ly_cyc", "set": 0}}, {"gain_qi": {"share": 0.06}}]},
        ],
        counters=[{"id": "luan_ly_cyc", "cap": 4}],
    ),
    "Calm Measure": _dao_eff("luan_ly", "+10% timer resistance.", [{"id": "eff:Calm Measure", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}]),
    "Exact Strike": _dao_eff("luan_ly", "+8% accuracy.", [{"id": "eff:Exact Strike", "on": "always", "do": [{"mod": {"acc": 8}}]}]),
    "Unbroken Cadence": _dao_eff(
        "luan_ly",
        "Alternating basic hits and arts builds Cadence (cap 6), each granting +5% damage and +4% accuracy.",
        [
            {"id": "eff:Unbroken Cadence basic", "on": "hit_landed", "filter": {"kind": "basic"}, "do": [{"mod": {"dmg_more": 5, "acc": 4, "for": 6.0}}]},
            {"id": "eff:Unbroken Cadence art", "on": "art_fired", "do": [{"mod": {"dmg_more": 5, "acc": 4, "for": 6.0}}]},
            {"id": "eff:Unbroken Cadence closes", "on": "always", "do": [{"mod": {"crit_mult": -20}}], "fixed": True},
        ],
    ),
    "One Basic, One Art": _dao_eff(
        "luan_ly",
        "After a basic hit, your next art costs 25% less linh lực and deals +22% damage.",
        [
            {"id": "eff:One Basic, One Art", "on": "hit_landed", "filter": {"kind": "basic"}, "do": [{"mod": {"cost_red": 0.25, "dmg_more": 22, "for": 5.0}}]},
            {"id": "eff:One Basic, One Art closes", "on": "always", "do": [{"mod": {"basic_speed": -15}}], "fixed": True},
        ],
    ),
    "Censure of Chaos": _dao_eff(
        "luan_ly",
        "When the foe fires an art, gain +15% block for 4 s and advance your next timer by 0.6 s (once per 2 s).",
        [
            {"id": "eff:Censure of Chaos", "on": "foe_art_fired", "limit": {"cooldown": 2.0}, "do": [{"mod": {"block": 15, "for": 4.0}}, {"timer": {"side": "own", "which": "next", "by": -0.6}}]},
            {"id": "eff:Censure of Chaos closes", "on": "always", "do": [{"mod": {"evade": -12}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 282. luu_chuyen
    # ------------------------------------------------------------------
    "Ward Returns Spirit": _dao_eff(
        "luu_chuyen",
        "When your ward absorbs damage, restore 2.5% max linh lực (once per 1.5 s).",
        [{"id": "eff:Ward Returns Spirit", "on": "ward_absorbed", "limit": {"cooldown": 1.5}, "do": [{"gain_qi": {"share": 0.025}}]}],
    ),
    "Resilient Ward": _dao_eff("luu_chuyen", "+10% ward efficiency.", [{"id": "eff:Resilient Ward", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}]),
    "Light Current": _dao_eff("luu_chuyen", "+8% linh lực regen.", [{"id": "eff:Light Current", "on": "always", "do": [{"mod": {"regen": 8}}]}]),
    "Ward Into Haste": _dao_eff(
        "luu_chuyen",
        "When your ward absorbs damage, gain +10% art speed for 4 s (stacks up to 3 times).",
        [{"id": "eff:Ward Into Haste", "on": "ward_absorbed", "do": [{"mod": {"art_speed": 10, "for": 4.0}}]}],
    ),
    "Lasting Ward": _dao_eff("luu_chuyen", "+12% cast ward duration.", [{"id": "eff:Lasting Ward", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}]),
    "Swift Conduit": _dao_eff("luu_chuyen", "+8% art speed.", [{"id": "eff:Swift Conduit", "on": "always", "do": [{"mod": {"art_speed": 8}}]}]),
    "Current Speeds the Boat": _dao_eff(
        "luu_chuyen",
        "While you have an active shield, gain +14% art speed and +10% linh lực regen.",
        [{"id": "eff:Current Speeds the Boat", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}], "do": [{"mod": {"art_speed": 14, "regen": 10}}]}],
    ),
    "Spirit Reservoir": _dao_eff("luu_chuyen", "+10% linh lực regen.", [{"id": "eff:Spirit Reservoir", "on": "always", "do": [{"mod": {"regen": 10}}]}]),
    "Unbroken Stream": _dao_eff("luu_chuyen", "+6% evade.", [{"id": "eff:Unbroken Stream", "on": "always", "do": [{"mod": {"evade": 6}}]}]),
    "Circulating Bastion": _dao_eff(
        "luu_chuyen",
        "Every 3 arts you fire grant a 6% max HP shield.",
        [
            {"id": "eff:Circulating Bastion cnt", "on": "art_fired", "do": [{"counter": {"id": "luu_chuyen_bastion", "add": 1}}]},
            {"id": "eff:Circulating Bastion proc", "on": "art_fired", "if": [{"read": "own.counter.luu_chuyen_bastion", "op": ">=", "value": 3}], "do": [{"counter": {"id": "luu_chuyen_bastion", "set": 0}}, {"shield": {"share": 0.06}}]},
        ],
        counters=[{"id": "luu_chuyen_bastion", "cap": 3}],
    ),
    "Spirit Armor": _dao_eff("luu_chuyen", "+10% ward efficiency.", [{"id": "eff:Spirit Armor", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}]),
    "Circulating Meditation": _world_eff("luu_chuyen", "+4% cultivation speed.", "cultivation"),
    "Ward Overflow Surge": _dao_eff(
        "luu_chuyen",
        "When your shield breaks, advance your next art timer by 0.8 s and restore 8% max linh lực.",
        [{"id": "eff:Ward Overflow Surge", "on": "shield_broken", "do": [{"timer": {"side": "own", "which": "next", "by": -0.8}}, {"gain_qi": {"share": 0.08}}]}],
    ),
    "Soft Deflection": _dao_eff("luu_chuyen", "+8% resist.", [{"id": "eff:Soft Deflection", "on": "always", "do": [{"mod": {"resist": 8}}]}]),
    "Ward Echo": _dao_eff("luu_chuyen", "+8% cast ward duration.", [{"id": "eff:Ward Echo", "on": "always", "do": [{"mod": {"cast_ward_dur": 8}}]}]),
    "Ward-to-Spirit Turbine": _dao_eff(
        "luu_chuyen",
        "When your ward absorbs damage, restore 3% max linh lực and gain +8% art speed for 4 s (up to 4 stacks).",
        [
            {"id": "eff:Ward-to-Spirit Turbine", "on": "ward_absorbed", "limit": {"cooldown": 1.0}, "do": [{"gain_qi": {"share": 0.03}}, {"mod": {"art_speed": 8, "for": 4.0}}]},
            {"id": "eff:Ward-to-Spirit Turbine closes", "on": "always", "do": [{"mod": {"block": -15}}], "fixed": True},
        ],
    ),
    "Endless Conduit": _dao_eff(
        "luu_chuyen",
        "Gain +25% ward efficiency and +20% cast ward duration; when your shield breaks, restore 15% max linh lực.",
        [
            {"id": "eff:Endless Conduit mods", "on": "always", "do": [{"mod": {"ward_pct": 25, "cast_ward_dur": 20}}]},
            {"id": "eff:Endless Conduit break", "on": "shield_broken", "do": [{"gain_qi": {"share": 0.15}}]},
            {"id": "eff:Endless Conduit closes", "on": "always", "do": [{"mod": {"dmg_more": -12}}], "fixed": True},
        ],
    ),
    "Tide of the Dao": _dao_eff(
        "luu_chuyen",
        "Every pulse, gain +12% art speed while shielded, or convert 4% max linh lực into a 6% max HP shield when unshielded.",
        [
            {"id": "eff:Tide of the Dao haste", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}], "do": [{"mod": {"art_speed": 12}}]},
            {"id": "eff:Tide of the Dao shield", "on": "pulse", "limit": {"cooldown": 4.0}, "if": [{"read": "own.ward_share", "op": "<=", "value": 0}], "do": [{"burn_qi": {"side": "self", "share": 0.04}}, {"shield": {"share": 0.06}}]},
            {"id": "eff:Tide of the Dao closes", "on": "always", "do": [{"mod": {"healing": -15}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 283. hoa_giai
    # ------------------------------------------------------------------
    "Breeze Disperses Calamity": _dao_eff(
        "hoa_giai",
        "Every 4 pulses, cleanse 1 debuff from yourself and delay the foe's next timer by 0.5 s.",
        [{"id": "eff:Breeze Disperses Calamity", "on": "pulse", "limit": {"cooldown": 4.0}, "do": [{"cleanse": {"n": 1}}, {"timer": {"side": "foe", "which": "next", "by": 0.5}}]}],
    ),
    "Timer Ward": _dao_eff("hoa_giai", "+12% timer resistance.", [{"id": "eff:Timer Ward", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}]),
    "Status Calm": _dao_eff("hoa_giai", "+10% status resistance.", [{"id": "eff:Status Calm", "on": "always", "do": [{"mod": {"status_resist": 10}}]}]),
    "Untie and Renew": _dao_eff(
        "hoa_giai",
        "Whenever you cleanse a debuff, heal 3.5% max HP (once per 2 s).",
        [{"id": "eff:Untie and Renew", "on": "cleansed", "limit": {"cooldown": 2.0}, "do": [{"heal": {"share": 0.035}}]}],
    ),
    "Gentle Unravel": _dao_eff("hoa_giai", "+10% healing.", [{"id": "eff:Gentle Unravel", "on": "always", "do": [{"mod": {"healing": 10}}]}]),
    "Slip Free": _dao_eff("hoa_giai", "+6% evade.", [{"id": "eff:Slip Free", "on": "always", "do": [{"mod": {"evade": 6}}]}]),
    "Serenity Softens Force": _dao_eff(
        "hoa_giai",
        "When you are hit by an art, gain +12% damage dampening for 3 s (once per 3 s).",
        [{"id": "eff:Serenity Softens Force", "on": "was_hit", "filter": {"kind": "art"}, "limit": {"cooldown": 3.0}, "do": [{"mod": {"dampen_taken": 12, "for": 3.0}}]}],
    ),
    "Cushion Impact": _dao_eff("hoa_giai", "+8% resist.", [{"id": "eff:Cushion Impact", "on": "always", "do": [{"mod": {"resist": 8}}]}]),
    "Settle the Storm": _dao_eff("hoa_giai", "+8% linh lực regen.", [{"id": "eff:Settle the Storm", "on": "always", "do": [{"mod": {"regen": 8}}]}]),
    "Stillness Dissolves Demons": _dao_eff(
        "hoa_giai",
        "Gain +25% timer resistance and +20% status resistance while above 50% HP.",
        [{"id": "eff:Stillness Dissolves Demons", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"timer_resist": 25, "status_resist": 20}}]}],
    ),
    "Clear Stray Thought": _dao_eff("hoa_giai", "+12% status resistance.", [{"id": "eff:Clear Stray Thought", "on": "always", "do": [{"mod": {"status_resist": 12}}]}]),
    "Peaceful Seclusion": _world_eff("hoa_giai", "Gain +10% seclusion recovery efficiency.", "seclusion"),
    "Return and Wash Dust": _dao_eff(
        "hoa_giai",
        "When you evade an attack, cleanse 1 debuff (once per 2 s).",
        [{"id": "eff:Return and Wash Dust", "on": "evaded", "limit": {"cooldown": 2.0}, "do": [{"cleanse": {"n": 1}}]}],
    ),
    "Weightless": _dao_eff("hoa_giai", "+8% evade.", [{"id": "eff:Weightless", "on": "always", "do": [{"mod": {"evade": 8}}]}]),
    "Pure Current": _dao_eff("hoa_giai", "+10% linh lực regen.", [{"id": "eff:Pure Current", "on": "always", "do": [{"mod": {"regen": 10}}]}]),
    "Peaceful Dissolution": _dao_eff(
        "hoa_giai",
        "Every 3 pulses, cleanse 2 debuffs from yourself and delay the foe's next timer by 0.8 s.",
        [
            {"id": "eff:Peaceful Dissolution", "on": "pulse", "limit": {"cooldown": 3.0}, "do": [{"cleanse": {"n": 2}}, {"timer": {"side": "foe", "which": "next", "by": 0.8}}]},
            {"id": "eff:Peaceful Dissolution closes", "on": "always", "do": [{"mod": {"crit": -15}}], "fixed": True},
        ],
    ),
    "Untie All Knots": _dao_eff(
        "hoa_giai",
        "Gain +35% timer resistance and +25% status resistance; each cleanse heals 4% max HP.",
        [
            {"id": "eff:Untie All Knots mods", "on": "always", "do": [{"mod": {"timer_resist": 35, "status_resist": 25}}]},
            {"id": "eff:Untie All Knots heal", "on": "cleansed", "limit": {"cooldown": 1.5}, "do": [{"heal": {"share": 0.04}}]},
            {"id": "eff:Untie All Knots closes", "on": "always", "do": [{"mod": {"pierce": -15}}], "fixed": True},
        ],
    ),
    "Still Water Dissolves Fire": _dao_eff(
        "hoa_giai",
        "When hit by an art, cleanse 1 debuff and reduce incoming damage by 10% for 3 s.",
        [
            {"id": "eff:Still Water Dissolves Fire", "on": "was_hit", "filter": {"kind": "art"}, "limit": {"cooldown": 2.0}, "do": [{"cleanse": {"n": 1}}, {"mod": {"dampen_taken": 10, "for": 3.0}}]},
            {"id": "eff:Still Water Dissolves Fire closes", "on": "always", "do": [{"mod": {"crit_mult": -15}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 284. ky_luat
    # ------------------------------------------------------------------
    "Iron-Poised Body": _dao_eff(
        "ky_luat",
        "Gain +15% block rating and immunity to Slowed Time.",
        [{"id": "eff:Iron-Poised Body", "on": "always", "do": [{"mod": {"block": 15}}, {"mod": {"status_immune": 1, "status": "slowed_time"}}]}],
    ),
    "Steadfast": _dao_eff("ky_luat", "+10% block rating.", [{"id": "eff:Steadfast", "on": "always", "do": [{"mod": {"block": 10}}]}]),
    "Iron Plate": _dao_eff("ky_luat", "+10% resist.", [{"id": "eff:Iron Plate", "on": "always", "do": [{"mod": {"resist": 10}}]}]),
    "Restraint Sharpens Aim": _dao_eff(
        "ky_luat",
        "Each blocked attack grants +6% accuracy for 6 s (stacks up to 5 times).",
        [{"id": "eff:Restraint Sharpens Aim", "on": "blocked", "do": [{"mod": {"acc": 6, "for": 6.0}}]}],
    ),
    "Unwavering Sightline": _dao_eff("ky_luat", "+12% accuracy.", [{"id": "eff:Unwavering Sightline", "on": "always", "do": [{"mod": {"acc": 12}}]}]),
    "Firm Resolve": _dao_eff("ky_luat", "+10% timer resistance.", [{"id": "eff:Firm Resolve", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}]),
    "Unbreached Discipline": _dao_eff(
        "ky_luat",
        "Gain +20% timer resistance and +18% status resistance.",
        [{"id": "eff:Unbreached Discipline", "on": "always", "do": [{"mod": {"timer_resist": 20, "status_resist": 18}}]}],
    ),
    "Hold the Clock": _dao_eff("ky_luat", "+12% timer resistance.", [{"id": "eff:Hold the Clock", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}]),
    "Steady Nerves": _dao_eff("ky_luat", "+10% status resistance.", [{"id": "eff:Steady Nerves", "on": "always", "do": [{"mod": {"status_resist": 10}}]}]),
    "Vigilant Counter": _dao_eff(
        "ky_luat",
        "When you block an attack, deal a free counter hit (once per 2 s).",
        [{"id": "eff:Vigilant Counter", "on": "blocked", "limit": {"cooldown": 2.0}, "do": [{"free_hit": {"c_trig": 0.45}}]}],
    ),
    "Thick Vitality": _dao_eff("ky_luat", "+8% heal taken.", [{"id": "eff:Thick Vitality", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}]),
    "Drill Discipline": _world_eff("ky_luat", "Gain +10% formation upkeep efficiency.", "formation_upkeep"),
    "Poised Readiness": _dao_eff(
        "ky_luat",
        "When you block an attack, gain +8% damage on your next hit (stacks up to 3 times).",
        [{"id": "eff:Poised Readiness", "on": "blocked", "do": [{"mod": {"dmg_more": 8, "for": 5.0}}]}],
    ),
    "Hardened Guard": _dao_eff("ky_luat", "+8% resist.", [{"id": "eff:Hardened Guard", "on": "always", "do": [{"mod": {"resist": 8}}]}]),
    "Solid Guard": _dao_eff("ky_luat", "+8% block rating.", [{"id": "eff:Solid Guard", "on": "always", "do": [{"mod": {"block": 8}}]}]),
    "Iron-Locked Poise": _dao_eff(
        "ky_luat",
        "Your speed is locked and immune to delays; gain +30% block rating and +25% accuracy.",
        [
            {"id": "eff:Iron-Locked Poise", "on": "always", "do": [{"mod": {"speed_locked": 1, "delay_immune": 1, "block": 30, "acc": 25}}]},
            {"id": "eff:Iron-Locked Poise closes", "on": "always", "do": [{"mod": {"no_evade": 1}}], "fixed": True},
        ],
    ),
    "Compounding Sight": _dao_eff(
        "ky_luat",
        "Each blocked attack grants +6% accuracy and +5% damage for 6 s (up to 5 stacks).",
        [
            {"id": "eff:Compounding Sight", "on": "blocked", "do": [{"mod": {"acc": 6, "dmg_more": 5, "for": 6.0}}]},
            {"id": "eff:Compounding Sight closes", "on": "always", "do": [{"mod": {"basic_speed": -15}}], "fixed": True},
        ],
    ),
    "Unbroken Vigil": _dao_eff(
        "ky_luat",
        "Gain +20% block rating and +20% timer resistance; blocking an attack restores 2% max linh lực.",
        [
            {"id": "eff:Unbroken Vigil mods", "on": "always", "do": [{"mod": {"block": 20, "timer_resist": 20}}]},
            {"id": "eff:Unbroken Vigil qi", "on": "blocked", "limit": {"cooldown": 1.0}, "do": [{"gain_qi": {"share": 0.02}}]},
            {"id": "eff:Unbroken Vigil closes", "on": "always", "do": [{"mod": {"evade": -15}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 285. hu_vo
    # ------------------------------------------------------------------
    "Quench Momentum": _dao_eff(
        "hu_vo",
        "When you land a critical hit, delay the foe's next timer by 0.5 s (once per 2.5 s).",
        [{"id": "eff:Quench Momentum", "on": "crit", "limit": {"cooldown": 2.5}, "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}}]}],
    ),
    "Void Pierce": _dao_eff("hu_vo", "+10% resist penetration.", [{"id": "eff:Void Pierce", "on": "always", "do": [{"mod": {"pen": 10}}]}]),
    "Void Drift": _dao_eff("hu_vo", "+6% evade.", [{"id": "eff:Void Drift", "on": "always", "do": [{"mod": {"evade": 6}}]}]),
    "Sever the Clamor": _dao_eff(
        "hu_vo",
        "Gain +14% soul resistance and +10% damage dampening against foe arts.",
        [{"id": "eff:Sever the Clamor", "on": "always", "do": [{"mod": {"soul_res": 14, "dampen_taken": 10}}]}],
    ),
    "Shadowless": _dao_eff("hu_vo", "+6% evade.", [{"id": "eff:Shadowless", "on": "always", "do": [{"mod": {"evade": 6}}]}]),
    "Hollow Guard": _dao_eff("hu_vo", "+10% soul resistance.", [{"id": "eff:Hollow Guard", "on": "always", "do": [{"mod": {"soul_res": 10}}]}]),
    "Void Drains Spirit": _dao_eff(
        "hu_vo",
        "Your hits burn 2.5% of the foe's linh lực (once per 1.5 s).",
        [{"id": "eff:Void Drains Spirit", "on": "hit_landed", "limit": {"cooldown": 1.5}, "do": [{"burn_qi": {"side": "foe", "share": 0.025}}]}],
    ),
    "Void Soul Pressure": _dao_eff("hu_vo", "+8% extra soul damage.", [{"id": "eff:Void Soul Pressure", "on": "always", "do": [{"mod": {"x_soul": 8}}]}]),
    "Deep Hollow": _dao_eff("hu_vo", "+10% resist penetration.", [{"id": "eff:Deep Hollow", "on": "always", "do": [{"mod": {"pen": 10}}]}]),
    "Formless and Untouched": _dao_eff(
        "hu_vo",
        "Every 4 pulses, gain +15% evade for 3 s.",
        [{"id": "eff:Formless and Untouched", "on": "pulse", "limit": {"cooldown": 4.0}, "do": [{"mod": {"evade": 15, "for": 3.0}}]}],
    ),
    "Void Untouched": _dao_eff("hu_vo", "+10% status resistance.", [{"id": "eff:Void Untouched", "on": "always", "do": [{"mod": {"status_resist": 10}}]}]),
    "Void Seclusion": _world_eff("hu_vo", "Gain +10% stealth during travel and escape.", "travel"),
    "All Laws Return to Zero": _dao_eff(
        "hu_vo",
        "Your arts apply 1 Stagnation stack for 4 s (once per 2 s).",
        [{"id": "eff:All Laws Return to Zero", "on": "art_fired", "limit": {"cooldown": 2.0}, "do": [{"status": {"id": "stagnation", "stacks": 1, "dur": 4.0}}]}],
    ),
    "Zero Heart": _dao_eff("hu_vo", "+10% timer resistance.", [{"id": "eff:Zero Heart", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}]),
    "Void Pulse": _dao_eff("hu_vo", "+8% soul resistance.", [{"id": "eff:Void Pulse", "on": "always", "do": [{"mod": {"soul_res": 8}}]}]),
    "Void-Quench Extinguish": _dao_eff(
        "hu_vo",
        "Your hits prevent foe on-hit gains and strip 1 buff on crit (once per 3 s).",
        [
            {"id": "eff:Void-Quench Extinguish immune", "on": "always", "do": [{"mod": {"immune_foe_on_hit": 1}}]},
            {"id": "eff:Void-Quench Extinguish strip", "on": "crit", "limit": {"cooldown": 3.0}, "do": [{"strip": {"n": 1}}]},
            {"id": "eff:Void-Quench Extinguish closes", "on": "always", "do": [{"mod": {"no_gain_on_hit": 1}}], "fixed": True},
        ],
    ),
    "Drain to Zero": _dao_eff(
        "hu_vo",
        "Your hits burn 3% of the foe's linh lực and apply 1 Stagnation stack (once per 1.5 s).",
        [
            {"id": "eff:Drain to Zero", "on": "hit_landed", "limit": {"cooldown": 1.5}, "do": [{"burn_qi": {"side": "foe", "share": 0.03}}, {"status": {"id": "stagnation", "stacks": 1, "dur": 4.0}}]},
            {"id": "eff:Drain to Zero closes", "on": "always", "do": [{"mod": {"healing": -15}}], "fixed": True},
        ],
    ),
    "Zero-Point Stillness": _dao_eff(
        "hu_vo",
        "When the foe fires an art, strip 1 buff from them (once per 3 s) and reduce incoming damage by 12%.",
        [
            {"id": "eff:Zero-Point Stillness damp", "on": "always", "do": [{"mod": {"dampen_taken": 12}}]},
            {"id": "eff:Zero-Point Stillness strip", "on": "foe_art_fired", "limit": {"cooldown": 3.0}, "do": [{"strip": {"n": 1}}]},
            {"id": "eff:Zero-Point Stillness closes", "on": "always", "do": [{"mod": {"crit": -15}}], "fixed": True},
        ],
    ),

    # ------------------------------------------------------------------
    # 286. khoi_nguyen
    # ------------------------------------------------------------------
    "First-Breath Surge": _dao_eff(
        "khoi_nguyen",
        "At fight start, gain +25% opening haste.",
        [{"id": "eff:First-Breath Surge", "on": "fight_start", "do": [{"mod": {"opening_haste": 25}}]}],
    ),
    "Genesis Quick Start": _dao_eff("khoi_nguyen", "+8% basic speed.", [{"id": "eff:Genesis Quick Start", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}]),
    "First Cast": _dao_eff("khoi_nguyen", "+8% art speed.", [{"id": "eff:First Cast", "on": "always", "do": [{"mod": {"art_speed": 8}}]}]),
    "Pure Foundation": _dao_eff(
        "khoi_nguyen",
        "Your basic hits deal +14% base coefficient damage and +8% accuracy.",
        [{"id": "eff:Pure Foundation", "on": "always", "do": [{"mod": {"basic_coef": 14, "acc": 8}}]}],
    ),
    "Root Form": _dao_eff("khoi_nguyen", "+8% damage.", [{"id": "eff:Root Form", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}]),
    "Clear Target": _dao_eff("khoi_nguyen", "+10% accuracy.", [{"id": "eff:Clear Target", "on": "always", "do": [{"mod": {"acc": 10}}]}]),
    "Genesis Clarity": _dao_eff(
        "khoi_nguyen",
        "At fight start, gain +12% damage and +12% accuracy for 8 s.",
        [{"id": "eff:Genesis Clarity", "on": "fight_start", "do": [{"mod": {"dmg_more": 12, "acc": 12, "for": 8.0}}]}],
    ),
    "Bright Aptitude": _dao_eff("khoi_nguyen", "+10% accuracy.", [{"id": "eff:Bright Aptitude", "on": "always", "do": [{"mod": {"acc": 10}}]}]),
    "Root Meditation": _world_eff("khoi_nguyen", "+3% cultivation speed.", "cultivation"),
    "Genesis Shield": _dao_eff(
        "khoi_nguyen",
        "At fight start, gain a 10% max HP shield.",
        [{"id": "eff:Genesis Shield", "on": "fight_start", "do": [{"shield": {"share": 0.10}}]}],
    ),
    "Hale Body": _dao_eff("khoi_nguyen", "+8% heal taken.", [{"id": "eff:Hale Body", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}]),
    "Full Dantian": _dao_eff("khoi_nguyen", "+8% linh lực regen.", [{"id": "eff:Full Dantian", "on": "always", "do": [{"mod": {"regen": 8}}]}]),
    "Fountainhead of Arts": _dao_eff(
        "khoi_nguyen",
        "At fight start, restore 10% max linh lực and gain +10% art speed for 5 s.",
        [{"id": "eff:Fountainhead of Arts", "on": "fight_start", "do": [{"gain_qi": {"share": 0.10}}, {"mod": {"art_speed": 10, "for": 5.0}}]}],
    ),
    "Swift Opening": _dao_eff("khoi_nguyen", "+8% art speed.", [{"id": "eff:Swift Opening", "on": "always", "do": [{"mod": {"art_speed": 8}}]}]),
    "Root Study": _world_eff("khoi_nguyen", "+2% cultivation speed.", "cultivation"),
    "Dawn of the First Breath": _dao_eff(
        "khoi_nguyen",
        "At fight start, gain +40% opening haste; your first 3 arts deal +25% damage.",
        [
            {"id": "eff:Dawn of the First Breath haste", "on": "fight_start", "do": [{"mod": {"opening_haste": 40}}, {"counter": {"id": "khoi_nguyen_dawn", "set": 3}}]},
            {"id": "eff:Dawn of the First Breath art", "on": "art_fired", "if": [{"read": "own.counter.khoi_nguyen_dawn", "op": ">", "value": 0}], "do": [{"counter": {"id": "khoi_nguyen_dawn", "add": -1}}, {"mod": {"dmg_more": 25}}]},
            {"id": "eff:Dawn of the First Breath closes", "on": "always", "do": [{"mod": {"status_resist": -15}}], "fixed": True},
        ],
        counters=[{"id": "khoi_nguyen_dawn", "cap": 3}],
    ),
    "Uncarved Foundation": _dao_eff(
        "khoi_nguyen",
        "Gain +18% basic hit coefficient, +15% accuracy, and +12% damage.",
        [
            {"id": "eff:Uncarved Foundation", "on": "always", "do": [{"mod": {"basic_coef": 18, "acc": 15, "dmg_more": 12}}]},
            {"id": "eff:Uncarved Foundation closes", "on": "always", "do": [{"mod": {"art_speed": -12}}], "fixed": True},
        ],
    ),
    "Genesis Reservoir": _dao_eff(
        "khoi_nguyen",
        "At fight start, gain a 14% max HP shield and +20% opening haste.",
        [
            {"id": "eff:Genesis Reservoir", "on": "fight_start", "do": [{"shield": {"share": 0.14}}, {"mod": {"opening_haste": 20}}]},
            {"id": "eff:Genesis Reservoir closes", "on": "always", "do": [{"mod": {"crit_mult": -15}}], "fixed": True},
        ],
    ),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "tuong_khac": {
        "name": "Tương Khắc Đạo",
        "title": "Ngũ Hành Tương Khắc",
        "gloss": "Đạo của Tương Khắc",
        "summary": "Khai thác nhược điểm ngũ hành và xuyên kháng để phá vỡ hộ pháp đối nghịch.",
    },
    "tuong_sinh": {
        "name": "Tương Sinh Đạo",
        "title": "Ngũ Hành Tương Sinh",
        "gloss": "Đạo của Tương Sinh",
        "summary": "Nối tiếp các chiêu thức ngũ hành tương sinh để chiêu trước nuôi dưỡng chiêu sau.",
    },
    "luan_ly": {
        "name": "Luân Lý Đạo",
        "title": "Quy Củ Phương Viên",
        "gloss": "Đạo của Trật Tự và Tiết Độ",
        "summary": "Tôn vinh nhịp đánh xen kẽ chuẩn mực giữa chiêu thường và pháp thuật, trừng phạt sự hỗn loạn.",
    },
    "luu_chuyen": {
        "name": "Lưu Chuyển Đạo",
        "title": "Chu Lưu Bất Tức",
        "gloss": "Đạo của Lưu Chuyển Vĩnh Hằng",
        "summary": "Chuyển hóa năng lượng hộ tráo hấp thu được thành hồi phục linh lực và tốc độ thi triển.",
    },
    "hoa_giai": {
        "name": "Hóa Giải Đạo",
        "title": "Hòa Khí Tiêu Dung",
        "gloss": "Đạo của Hóa Giải",
        "summary": "Thanh tẩy nhịp đếm của đối thủ và làm tiêu tan các tầng bất lợi trong tĩnh lặng.",
    },
    "ky_luat": {
        "name": "Kỷ Luật Đạo",
        "title": "Thiết Luật Bất Di",
        "gloss": "Đạo của Thiết Luật",
        "summary": "Khóa chặt tiết tấu trong thế đứng vững chãi để tích lũy độ chính xác và khả năng chống đỡ.",
    },
    "hu_vo": {
        "name": "Hư Vô Đạo",
        "title": "Vạn Pháp Quy Không",
        "gloss": "Đạo của Hư Vô và Tịch Diệt",
        "summary": "Dập tắt thế công tích lũy khi trúng đòn của địch và rút cạn cường độ giao tranh về không.",
    },
    "khoi_nguyen": {
        "name": "Bản Nguyên Đạo",
        "title": "Thái Sơ Bản Nguyên",
        "gloss": "Đạo của Căn Nguyên Sơ Khai",
        "summary": "Khuếch đại tốc độ khởi đầu giao tranh và làm sắc bén nền tảng chiêu thức căn bản.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "tuong_khac": {
        "name": "Tương Khắc Đạo",
        "title": "Ngũ Hành Tương Khắc",
        "gloss": "Way of Mutual Restraint",
        "summary": "Exploit elemental weaknesses and resist penetration to shatter opposing buffs.",
    },
    "tuong_sinh": {
        "name": "Tương Sinh Đạo",
        "title": "Ngũ Hành Tương Sinh",
        "gloss": "Way of Mutual Generation",
        "summary": "Chain elemental arts in living succession so each strike feeds the next element.",
    },
    "luan_ly": {
        "name": "Luân Lý Đạo",
        "title": "Quy Củ Phương Viên",
        "gloss": "Way of Order & Measure",
        "summary": "Reward strict basic-art-basic cadence with rising precision and punish chaotic bursts.",
    },
    "luu_chuyen": {
        "name": "Lưu Chuyển Đạo",
        "title": "Chu Lưu Bất Tức",
        "gloss": "Way of Eternal Flux",
        "summary": "Cycle absorbed ward energy directly into linh lực recovery and surging art speed.",
    },
    "hoa_giai": {
        "name": "Hóa Giải Đạo",
        "title": "Hòa Khí Tiêu Dung",
        "gloss": "Way of Dissolution",
        "summary": "Peacefully cleanse enemy countdown timers and erode hostile debuff stacks to stillness.",
    },
    "ky_luat": {
        "name": "Kỷ Luật Đạo",
        "title": "Thiết Luật Bất Di",
        "gloss": "Way of Iron Discipline",
        "summary": "Lock your tempo in rigid iron poise to build compounding accuracy and unwavering block.",
    },
    "hu_vo": {
        "name": "Hư Vô Đạo",
        "title": "Vạn Pháp Quy Không",
        "gloss": "Way of Void & Annihilation",
        "summary": "Quench enemy on-hit momentum and drain combat intensity toward absolute zero.",
    },
    "khoi_nguyen": {
        "name": "Bản Nguyên Đạo",
        "title": "Thái Sơ Bản Nguyên",
        "gloss": "Way of Genesis Root",
        "summary": "Amplify opening-cycle speed and sharpen foundational basic and art clarity.",
    },
}

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # 279. tuong_khac
    "Opposing Phase Strike": {"name": "Khắc Chế Tương Phản", "summary": "Tăng 14% xuyên kháng và +10% sát thương trước mục tiêu có trạng thái tăng ích."},
    "Bane Edge": {"name": "Mũi Nhọn Khắc Tinh", "summary": "+10% xuyên kháng."},
    "Five-Phase Reading": {"name": "Đoán Mệnh Ngũ Hành", "summary": "+8% chính xác."},
    "Aspect-Shattering Blow": {"name": "Phá Tướng Đoạt Thế", "summary": "Đòn bạo kích xóa bỏ 1 tầng tăng ích của địch (mỗi 3 giây một lần)."},
    "Cracked Spirit Plate": {"name": "Rạn Nứt Linh Giáp", "summary": "Đòn bạo kích gây 1 tầng Phá Giáp trong 4 giây (mỗi 1,5 giây một lần)."},
    "Counter-Core Thrust": {"name": "Đâm Thẳng Tâm", "summary": "+8% xuyên thấu."},
    "Bone-Deep Penetration": {"name": "Thấu Cốt Phá Kháng", "summary": "Mỗi đòn đánh trúng thứ 3 bỏ qua 25% kháng của địch và tăng 10% sát thương bạo kích trong 4 giây."},
    "Deep Restraint Mark": {"name": "Khắc Ấn Sâu", "summary": "+12% thời gian duy trì trạng thái."},
    "Restraint Keen Edge": {"name": "Đánh Vào Khe", "summary": "+10% sát thương bạo kích."},
    "Suppressing Counter": {"name": "Áp Chế Tương Khắc", "summary": "Khi tung đòn bạo kích, tăng 12% sát thương trong 4 giây (mỗi 2 giây một lần)."},
    "Lock the Counter": {"name": "Khóa Mạch Khắc", "summary": "Pháp thuật gây 1 tầng Sơ Hở trong 4 giây (mỗi 2 giây một lần)."},
    "Five-Phase Lore": {"name": "Luận Ngũ Hành", "summary": "Tăng 10% tỷ lệ thành công khi luyện khí vật liệu ngũ hành."},
    "Law of Returning Bane": {"name": "Tuần Hoàn Khắc Luật", "summary": "Thi triển pháp thuật tăng 8% xuyên kháng trong 5 giây (tối đa 3 tầng)."},
    "Restraint Edge": {"name": "Cạnh Sắc Khắc", "summary": "+6% tỷ lệ bạo kích."},
    "Spirit Bane": {"name": "Linh Khắc", "summary": "+8% sát thương."},
    "Fivefold Cycle Breaker": {"name": "Ngũ Hành Tương Khắc", "summary": "Tăng 25% xuyên kháng và +15% sát thương. Đổi lại: giảm 15% kháng."},
    "Sever the Aspect": {"name": "Đoạn Tướng Phá Mệnh", "summary": "Bạo kích xóa 1 tầng tăng ích của địch và tăng 18% sát thương trong 3 giây (mỗi 2 giây một lần). Đổi lại: giảm 20% hồi phục."},
    "Iron Law of Restraint": {"name": "Khắc Tinh Tuyệt Luật", "summary": "Tăng 20% xuyên kháng và +15% xuyên thấu; bạo kích gây 2 tầng Phá Giáp. Đổi lại: giảm 12% né tránh."},

    # 280. tuong_sinh
    "Wood Kindles Flame": {"name": "Mộc Dẫn Hỏa Thế", "summary": "Mỗi pháp thuật tích 1 tầng Tương Sinh (tối đa 5); đủ 5 tầng giúp pháp thuật kế tiếp gây +22% sát thương."},
    "First Spark": {"name": "Tia Lửa Đầu", "summary": "+8% sát thương."},
    "Burning Cadence": {"name": "Nhịp Cháy", "summary": "+8% tốc độ pháp thuật."},
    "Ash Forges Earth": {"name": "Hỏa Luyện Thành Thổ", "summary": "Khi thi triển pháp thuật, nhận hộ thuẫn bằng 5% sinh lực tối đa (mỗi 3 giây một lần)."},
    "Thickened Layers": {"name": "Tầng Dày", "summary": "+10% hiệu quả tầng."},
    "Enduring Ground": {"name": "Bền Vững", "summary": "+10% thời gian tầng."},
    "Ore Yields Bright Metal": {"name": "Thổ Uẩn Kim Hoa", "summary": "Thi triển pháp thuật tăng 6% tốc độ pháp thuật trong 5 giây (tối đa 4 tầng)."},
    "Swift Forging": {"name": "Rèn Nhanh", "summary": "+8% tốc độ đánh thường."},
    "Five-Phase Refining": {"name": "Tinh Luyện Ngũ Hành", "summary": "Tăng 10% tỷ lệ thành công khi luyện đan ngũ hành."},
    "Metal Condenses Dew": {"name": "Kim Ngưng Bạch Lộ", "summary": "Mỗi 2 pháp thuật thi triển hồi 5% linh lực tối đa."},
    "Cool Stream": {"name": "Dòng Mát", "summary": "+10% hồi phục linh lực."},
    "Pure Flow": {"name": "Thuần Khiết", "summary": "+8% hiệu quả trị liệu."},
    "Water Feeds the Grove": {"name": "Thủy Nhuần Vạn Mộc", "summary": "Mỗi pháp thuật thứ 3 hồi 5% sinh lực tối đa."},
    "Green Sprout": {"name": "Mầm Xanh", "summary": "+10% hiệu quả trị liệu."},
    "Fresh Bloom": {"name": "Nảy Nở", "summary": "+8% sát thương."},
    "Endless Generation Wheel": {"name": "Ngũ Hành Tương Sinh", "summary": "Đủ 5 tầng Tương Sinh sẽ tiêu hao để tăng 25% sát thương pháp thuật kế và hồi 12% linh lực tối đa. Đổi lại: giảm 15% tỷ lệ bạo kích."},
    "Forge of Five Mothers": {"name": "Ngũ Mẫu Luyện Kim", "summary": "Mỗi pháp thuật tăng 6% tốc độ pháp thuật và +5% hiệu quả tầng trong 6 giây (tối đa 4 tầng). Đổi lại: giảm 15% né tránh."},
    "Wellspring of Mutual Birth": {"name": "Sinh Sinh Bất Tức", "summary": "Mỗi pháp thuật thứ 3 hồi 5% sinh lực tối đa và 6% linh lực tối đa. Đổi lại: giảm 15% xuyên thấu."},

    # 281. luan_ly
    "Measured Cadence": {"name": "Nhịp Điệu Chuẩn Mực", "summary": "Mỗi đòn đánh thường giúp pháp thuật kế tiếp gây +14% sát thương trong 5 giây."},
    "Cadence Beat": {"name": "Đúng Nhịp", "summary": "+8% tốc độ đánh thường."},
    "No Misstep": {"name": "Không Sai Sót", "summary": "+10% chính xác."},
    "Basic Before Art": {"name": "Tiên Cơ Hậu Thuật", "summary": "Thi triển pháp thuật giúp đòn đánh thường kế tăng 20% sát thương và +12% chính xác."},
    "Measured Cost": {"name": "Tiết Kiệm Linh Lực", "summary": "+8% giảm tiêu hao linh lực."},
    "Ordered Form": {"name": "Chỉnh Tề", "summary": "+8% tốc độ pháp thuật."},
    "Balanced Scale": {"name": "Thiên Bình Định Thế", "summary": "Khi còn trên 50% linh lực, tăng 14% đỡ đòn."},
    "Poised Stance": {"name": "Vững Chãi", "summary": "+10% kháng."},
    "Timely Parry": {"name": "Đỡ Đúng Lúc", "summary": "+10% đỡ đòn."},
    "Sanction of Excess": {"name": "Trừng Phạt Loạn Thế", "summary": "Khi địch thi triển pháp thuật, tăng 12% đỡ đòn trong 4 giây và đẩy nhanh nhịp kế 0,4 giây (mỗi 3 giây một lần)."},
    "Strict Rule": {"name": "Kỷ Cương", "summary": "+8% sát thương."},
    "Study of Measure": {"name": "Đọc Sách Giữ Lễ", "summary": "Tăng 10% thu nhập từ nhiệm vụ tông môn."},
    "Upright Cycle": {"name": "Chính Đạo Tuần Hoàn", "summary": "Mỗi 4 hành động luân phiên (đánh thường hoặc pháp thuật) hồi 6% linh lực tối đa."},
    "Calm Measure": {"name": "Tâm Tĩnh", "summary": "+10% kháng nhịp đếm."},
    "Exact Strike": {"name": "Chính Xác", "summary": "+8% chính xác."},
    "Unbroken Cadence": {"name": "Tiết Tấu Bất Loạn", "summary": "Luân phiên đánh thường và pháp thuật tích tầng Tiết Tấu (tối đa 6), mỗi tầng tăng 5% sát thương và +4% chính xác. Đổi lại: giảm 20% sát thương bạo kích."},
    "One Basic, One Art": {"name": "Nhất Khởi Nhất Thuật", "summary": "Sau đòn đánh thường, pháp thuật kế giảm 25% tiêu hao linh lực và tăng 22% sát thương. Đổi lại: giảm 15% tốc độ đánh thường."},
    "Censure of Chaos": {"name": "Truất Loạn Quy Củ", "summary": "Khi địch thi triển pháp thuật, tăng 15% đỡ đòn trong 4 giây và đẩy nhanh nhịp kế 0,6 giây (mỗi 2 giây một lần). Đổi lại: giảm 12% né tránh."},

    # 282. luu_chuyen
    "Ward Returns Spirit": {"name": "Hộ Tráo Hoàn Linh", "summary": "Khi hộ tráo hấp thu sát thương, hồi 2,5% linh lực tối đa (mỗi 1,5 giây một lần)."},
    "Resilient Ward": {"name": "Tráo Bền", "summary": "+10% hiệu quả hộ tráo."},
    "Light Current": {"name": "Dòng Nhẹ", "summary": "+8% hồi phục linh lực."},
    "Ward Into Haste": {"name": "Chuyển Tráo Thành Tốc", "summary": "Khi hộ tráo hấp thu sát thương, tăng 10% tốc độ pháp thuật trong 4 giây (tối đa 3 tầng)."},
    "Lasting Ward": {"name": "Hộ Tráo Dài Lâu", "summary": "+12% thời gian hộ tráo."},
    "Swift Conduit": {"name": "Vận Chuyển Nhanh", "summary": "+8% tốc độ pháp thuật."},
    "Current Speeds the Boat": {"name": "Thuận Thủy Thôi Chu", "summary": "Khi đang có hộ thuẫn, tăng 14% tốc độ pháp thuật và +10% hồi phục linh lực."},
    "Spirit Reservoir": {"name": "Biển Linh Lực", "summary": "+10% hồi phục linh lực."},
    "Unbroken Stream": {"name": "Nước Chảy Không Dừng", "summary": "+6% né tránh."},
    "Circulating Bastion": {"name": "Tuần Hoàn Hộ Thân", "summary": "Mỗi 3 pháp thuật thi triển tạo hộ thuẫn bằng 6% sinh lực tối đa."},
    "Spirit Armor": {"name": "Giáp Khí", "summary": "+10% hiệu quả hộ tráo."},
    "Circulating Meditation": {"name": "Dẫn Khí Tu Luyện", "summary": "+4% tốc độ tu luyện."},
    "Ward Overflow Surge": {"name": "Phản Tráo Xung Kích", "summary": "Khi hộ thuẫn vỡ, đẩy nhanh pháp thuật kế 0,8 giây và hồi 8% linh lực tối đa."},
    "Soft Deflection": {"name": "Đỡ Nhẹ", "summary": "+8% kháng."},
    "Ward Echo": {"name": "Dư Âm Hộ Tráo", "summary": "+8% thời gian hộ tráo."},
    "Ward-to-Spirit Turbine": {"name": "Tráo Khí Hoàn Nguyên", "summary": "Khi hộ tráo hấp thu sát thương, hồi 3% linh lực tối đa và tăng 8% tốc độ pháp thuật trong 4 giây (tối đa 4 tầng). Đổi lại: giảm 15% đỡ đòn."},
    "Endless Conduit": {"name": "Lưu Chuyển Vô Ngại", "summary": "Tăng 25% hiệu quả hộ tráo và +20% thời gian hộ tráo; khi hộ thuẫn vỡ hồi 15% linh lực tối đa. Đổi lại: giảm 12% sát thương."},
    "Tide of the Dao": {"name": "Đạo Triều Tuần Hoàn", "summary": "Mỗi nhịp: tăng 12% tốc độ pháp thuật khi có hộ thuẫn, hoặc chuyển 4% linh lực tối đa thành 6% hộ thuẫn khi mất hộ thuẫn. Đổi lại: giảm 15% trị liệu."},

    # 283. hoa_giai
    "Breeze Disperses Calamity": {"name": "Thanh Phong Tán Ách", "summary": "Mỗi 4 nhịp, thanh tẩy 1 bất lợi trên bản thân và đẩy lùi nhịp kế của địch 0,5 giây."},
    "Timer Ward": {"name": "Kháng Thời Hạn", "summary": "+12% kháng nhịp đếm."},
    "Status Calm": {"name": "Kháng Trạng Thái", "summary": "+10% kháng trạng thái."},
    "Untie and Renew": {"name": "Giải Kết Sinh Xuân", "summary": "Mỗi khi thanh tẩy bất lợi, hồi 3,5% sinh lực tối đa (mỗi 2 giây một lần)."},
    "Gentle Unravel": {"name": "Tháo Gỡ", "summary": "+10% hiệu quả trị liệu."},
    "Slip Free": {"name": "Thoát Thân", "summary": "+6% né tránh."},
    "Serenity Softens Force": {"name": "Bình Hòa Hóa Lực", "summary": "Khi trúng pháp thuật, giảm 12% sát thương nhận vào trong 3 giây (mỗi 3 giây một lần)."},
    "Cushion Impact": {"name": "Giảm Xung Kích", "summary": "+8% kháng."},
    "Settle the Storm": {"name": "Lắng Dịu", "summary": "+8% hồi phục linh lực."},
    "Stillness Dissolves Demons": {"name": "Tâm Tĩnh Ma Tiêu", "summary": "Tăng 25% kháng nhịp đếm và +20% kháng trạng thái khi trên 50% sinh lực."},
    "Clear Stray Thought": {"name": "Trừ Tà Niệm", "summary": "+12% kháng trạng thái."},
    "Peaceful Seclusion": {"name": "Tịnh Tâm Dưỡng Tính", "summary": "Tăng 10% hiệu quả hồi phục khi bế quan."},
    "Return and Wash Dust": {"name": "Quy Chân Tẩy Trần", "summary": "Khi né tránh thành công, thanh tẩy 1 bất lợi (mỗi 2 giây một lần)."},
    "Weightless": {"name": "Nhẹ Nhàng", "summary": "+8% né tránh."},
    "Pure Current": {"name": "Dòng Thanh Tịnh", "summary": "+10% hồi phục linh lực."},
    "Peaceful Dissolution": {"name": "Hòa Khí Tiêu Tai", "summary": "Mỗi 3 nhịp, thanh tẩy 2 bất lợi và đẩy lùi nhịp kế của địch 0,8 giây. Đổi lại: giảm 15% tỷ lệ bạo kích."},
    "Untie All Knots": {"name": "Giải Kết Vạn Nan", "summary": "Tăng 35% kháng nhịp đếm và +25% kháng trạng thái; mỗi lần thanh tẩy hồi 4% sinh lực tối đa. Đổi lại: giảm 15% xuyên thấu."},
    "Still Water Dissolves Fire": {"name": "Tĩnh Thủy Hóa Viêm", "summary": "Khi trúng pháp thuật, thanh tẩy 1 bất lợi và giảm 10% sát thương nhận vào trong 3 giây. Đổi lại: giảm 15% sát thương bạo kích."},

    # 284. ky_luat
    "Iron-Poised Body": {"name": "Thiết Thân Bất Động", "summary": "Tăng 15% đỡ đòn và miễn nhiễm trạng thái Trì Trệ Thời Gian."},
    "Steadfast": {"name": "Cứng Cỏi", "summary": "+10% đỡ đòn."},
    "Iron Plate": {"name": "Giáp Sắt", "summary": "+10% kháng."},
    "Restraint Sharpens Aim": {"name": "Kiểm Thúc Thành Chuẩn", "summary": "Mỗi lần đỡ đòn thành công tăng 6% chính xác trong 6 giây (tối đa 5 tầng)."},
    "Unwavering Sightline": {"name": "Mắt Không Chớp", "summary": "+12% chính xác."},
    "Firm Resolve": {"name": "Vững Ý", "summary": "+10% kháng nhịp đếm."},
    "Unbreached Discipline": {"name": "Nghiêm Chỉnh Bất Xâm", "summary": "Tăng 20% kháng nhịp đếm và +18% kháng trạng thái."},
    "Hold the Clock": {"name": "Kháng Thời", "summary": "+12% kháng nhịp đếm."},
    "Steady Nerves": {"name": "Kháng Loạn", "summary": "+10% kháng trạng thái."},
    "Vigilant Counter": {"name": "Thủ Tiết Phản Kích", "summary": "Khi đỡ đòn thành công, tung đòn phản kích miễn phí (mỗi 2 giây một lần)."},
    "Thick Vitality": {"name": "Khí Huyết Dày", "summary": "+8% trị liệu nhận vào."},
    "Drill Discipline": {"name": "Luyện Quân Kỷ", "summary": "Tăng 10% hiệu quả duy trì trận pháp."},
    "Poised Readiness": {"name": "Tích Thế Đợi Thời", "summary": "Khi đỡ đòn thành công, tăng 8% sát thương cho đòn kế (tối đa 3 tầng)."},
    "Hardened Guard": {"name": "Kháng Bền", "summary": "+8% kháng."},
    "Solid Guard": {"name": "Đỡ Chắc", "summary": "+8% đỡ đòn."},
    "Iron-Locked Poise": {"name": "Thiết Luật Bất Động", "summary": "Khóa tốc độ và miễn nhiễm trì hoãn; tăng 30% đỡ đòn và +25% chính xác. Đổi lại: không thể né tránh."},
    "Compounding Sight": {"name": "Nghiêm Minh Nhãn Giới", "summary": "Mỗi lần đỡ đòn tăng 6% chính xác và +5% sát thương trong 6 giây (tối đa 5 tầng). Đổi lại: giảm 15% tốc độ đánh thường."},
    "Unbroken Vigil": {"name": "Thủ Vững Quân Kỷ", "summary": "Tăng 20% đỡ đòn và +20% kháng nhịp đếm; đỡ đòn hồi 2% linh lực tối đa. Đổi lại: giảm 15% né tránh."},

    # 285. hu_vo
    "Quench Momentum": {"name": "Tịch Diệt Phong Mang", "summary": "Khi tung đòn bạo kích, đẩy lùi nhịp kế của địch 0,5 giây (mỗi 2,5 giây một lần)."},
    "Void Pierce": {"name": "Xuyên Hư", "summary": "+10% xuyên kháng."},
    "Void Drift": {"name": "Tránh Hư", "summary": "+6% né tránh."},
    "Sever the Clamor": {"name": "Thoát Tục Tiêu Thanh", "summary": "Tăng 14% kháng hồn và giảm 10% sát thương nhận vào."},
    "Shadowless": {"name": "Vô Ảnh", "summary": "+6% né tránh."},
    "Hollow Guard": {"name": "Tĩnh Hồn", "summary": "+10% kháng hồn."},
    "Void Drains Spirit": {"name": "Hư Vô Hút Linh", "summary": "Đòn đánh đốt 2,5% linh lực của địch (mỗi 1,5 giây một lần)."},
    "Void Soul Pressure": {"name": "Áp Chế Thần Hồn", "summary": "+8% sát thương hồn phụ trợ."},
    "Deep Hollow": {"name": "Khoảng Không Sâu", "summary": "+10% xuyên kháng."},
    "Formless and Untouched": {"name": "Vô Hình Vô Tướng", "summary": "Mỗi 4 nhịp, tăng 15% né tránh trong 3 giây."},
    "Void Untouched": {"name": "Không Dính Trần", "summary": "+10% kháng trạng thái."},
    "Void Seclusion": {"name": "Ẩn Mình Giữa Hư Không", "summary": "Tăng 10% ẩn nấp khi du hành và thoát thân."},
    "All Laws Return to Zero": {"name": "Vạn Pháp Quy Không", "summary": "Pháp thuật gây 1 tầng Ngưng Trệ trong 4 giây (mỗi 2 giây một lần)."},
    "Zero Heart": {"name": "Tịch Tâm", "summary": "+10% kháng nhịp đếm."},
    "Void Pulse": {"name": "Hư Không Chấn", "summary": "+8% kháng hồn."},
    "Void-Quench Extinguish": {"name": "Diệt Hỏa Quy Hư", "summary": "Đòn đánh ngăn địch kích hoạt hiệu ứng khi trúng đòn và xóa 1 tăng ích khi bạo kích (mỗi 3 giây một lần). Đổi lại: bản thân cũng mất hiệu ứng khi trúng đòn."},
    "Drain to Zero": {"name": "Hút Cạn Linh Triều", "summary": "Đòn đánh đốt 3% linh lực của địch và gây 1 tầng Ngưng Trệ (mỗi 1,5 giây một lần). Đổi lại: giảm 15% trị liệu."},
    "Zero-Point Stillness": {"name": "Quy Không Vô Tướng", "summary": "Khi địch thi triển pháp thuật, xóa 1 tầng tăng ích của địch (mỗi 3 giây một lần) và giảm 12% sát thương nhận vào. Đổi lại: giảm 15% tỷ lệ bạo kích."},

    # 286. khoi_nguyen
    "First-Breath Surge": {"name": "Thái Sơ Tiên Phát", "summary": "Khi khai chiến, tăng 25% tốc độ khởi đầu."},
    "Genesis Quick Start": {"name": "Nhanh Tay", "summary": "+8% tốc độ đánh thường."},
    "First Cast": {"name": "Khởi Thuật", "summary": "+8% tốc độ pháp thuật."},
    "Pure Foundation": {"name": "Căn Cơ Thuần Hậu", "summary": "Đòn đánh thường tăng 14% hệ số cơ bản và +8% chính xác."},
    "Root Form": {"name": "Chiêu Cơ Bản", "summary": "+8% sát thương."},
    "Clear Target": {"name": "Đánh Trúng Đích", "summary": "+10% chính xác."},
    "Genesis Clarity": {"name": "Minh Triết Bản Nguyên", "summary": "Khi khai chiến, tăng 12% sát thương và +12% chính xác trong 8 giây."},
    "Bright Aptitude": {"name": "Tư Chất Sáng", "summary": "+10% chính xác."},
    "Root Meditation": {"name": "Tĩnh Tâm Ngộ Đạo", "summary": "+3% tốc độ tu luyện."},
    "Genesis Shield": {"name": "Nguyên Khí Hộ Thân", "summary": "Khi khai chiến, nhận hộ thuẫn bằng 10% sinh lực tối đa."},
    "Hale Body": {"name": "Thân Khỏe", "summary": "+8% trị liệu nhận vào."},
    "Full Dantian": {"name": "Đạo Nguyên Sung Mãn", "summary": "+8% hồi phục linh lực."},
    "Fountainhead of Arts": {"name": "Vạn Pháp Chi Nguyên", "summary": "Khi khai chiến, hồi 10% linh lực tối đa và tăng 10% tốc độ pháp thuật trong 5 giây."},
    "Swift Opening": {"name": "Khởi Pháp Nhanh", "summary": "+8% tốc độ pháp thuật."},
    "Root Study": {"name": "Truyền Thừa Căn Bản", "summary": "+2% tốc độ tu luyện."},
    "Dawn of the First Breath": {"name": "Thái Sơ Khai Nguyên", "summary": "Khi khai chiến, tăng 40% tốc độ khởi đầu; 3 pháp thuật đầu tiên gây +25% sát thương. Đổi lại: giảm 15% kháng trạng thái."},
    "Uncarved Foundation": {"name": "Phản Phác Quy Chân", "summary": "Tăng 18% hệ số đánh thường, +15% chính xác và +12% sát thương. Đổi lại: giảm 12% tốc độ pháp thuật."},
    "Genesis Reservoir": {"name": "Nguyên Khí Tràn Đầy", "summary": "Khi khai chiến, nhận hộ thuẫn 14% sinh lực tối đa và +20% tốc độ khởi đầu. Đổi lại: giảm 15% sát thương bạo kích."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
