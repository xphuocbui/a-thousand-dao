#!/usr/bin/env python3
"""Wave 16b modular Dao Way definitions (8 Open Heaven Ways, Docs 247-254).

Ways:
  247. bat_quai   — Bát Quái Đạo (Way of the Eight Trigrams) [heaven]
  248. ngu_van    — Ngũ Vận Đạo (Way of the Five Heavenly Motions) [heaven]
  249. tuong_so   — Tượng Số Đạo (Way of Cosmic Numerology) [heaven]
  250. tinh_tu    — Tinh Tú Đạo (Way of the Constellations) [heaven]
  251. am_tinh    — U Minh Đạo (Way of the Nine Springs Abyss) [heaven]
  252. cuu_tieu   — Cửu Tiêu Đạo (Way of the Nine Empyreans) [heaven]
  253. thai_cuc   — Thái Cực Đạo (Way of the Supreme Ultimate) [heaven]
  254. vinh_hang  — Vĩnh Hằng Đạo (Way of Eternity) [heaven]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave16b import SILHOUETTES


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
    # 247. Bát Quái Đạo — Way of the Eight Trigrams (heaven)
    # ------------------------------------------------------------------
    {
        "id": "bat_quai",
        "name": "Bát Quái Đạo",
        "title": "Tiên Thiên Bát Quái",
        "gloss": "Way of the Eight Trigrams",
        "summary": "Cyclical trigram wheel shifting between offense, evade, ward, and counter blessings.",
        "category": "heaven",
        "accent": "#E8D28A",
        "req": {},
        "silhouette": "sil_bat_quai",
        "road_name": "Bát Quái Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Quái (First Glimpse of the Eight Trigrams)",
        "theme_stats": [
            "element_affinity_pct", "attack_pct", "evade_pct", "ward_efficiency_pct",
            "cast_ward_duration_pct", "art_speed_pct", "resist_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "can_trach", "name": "Càn Trạch", "gloss": "Heaven & Lake",
                "small_name": "Càn Khí", "small": [("attack_pct", [], 1.5), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Thiên Hành Kiện (Tireless Heaven)", [("attack_pct", [], 2.5)]),
                    ("Đoài Trạch Nhu (Lake-Mirror Edge)", [("element_affinity_pct", [], 2.5)]),
                    ("Càn Đoài Tương Ứng (Heaven-Lake Accord)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Càn Thiên Trảm (Heaven-Trigram Cleave)", "Heaven-Trigram Cleave", "major",
                             "Every 4th art fired invokes the Heaven Trigram, dealing +24% damage and granting +12% armor penetration for that art."),
                "minors": [
                    eff("Càn Dương Lực (Yang Heaven Force)", "Yang Heaven Force", "minor", "+10% attack."),
                    eff("Trạch Minh Ý (Clear Lake Intent)", "Clear Lake Intent", "minor", "+10% elemental affinity."),
                ],
            },
            {
                "id": "ly_chan", "name": "Ly Chấn", "gloss": "Fire & Thunder",
                "small_name": "Ly Khí", "small": [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Chấn Lôi Động (Stirring Thunder)", [("art_speed_pct", [], 2.5)]),
                    ("Ly Hỏa Minh (Radiant Flame)", [("element_affinity_pct", [], 2.5)]),
                    ("Lôi Hỏa Tương Bác (Thunder-Fire Clash)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Ly Chấn Kinh Lôi (Thunder-Fire Trigram Surge)", "Thunder-Fire Trigram Surge", "major",
                             "When you land a critical hit, enter Thunder-Fire Trigram for 4 s (+15% art speed and +10% critical damage, once per 3 s)."),
                "minors": [
                    eff("Tật Chấn (Swift Thunder)", "Swift Thunder", "minor", "+8% art speed."),
                    eff("Hỏa Chiếu (Illuminating Flame)", "Illuminating Flame", "minor", "Your arts have +8% critical chance."),
                ],
            },
            {
                "id": "kham_ton", "name": "Khảm Tốn", "gloss": "Water & Wind",
                "small_name": "Khảm Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Tốn Phong Hành (Wind-Gale Step)", [("evade_pct", [], 2.5)]),
                    ("Khảm Thủy Lưu (Deep Water Flow)", [("resist_pct", [], 2.5)]),
                    ("Phong Thủy Tương Tùy (Wind-Water Drift)", [("evade_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Khảm Tốn Lưu Phong (Water-Wind Trigram Shift)", "Water-Wind Trigram Shift", "major",
                             "When you evade an attack, restore 2% max linh lực and gain +10% evade for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Phong Tấn (Wind Agility)", "Wind Agility", "minor", "+6% evade."),
                    eff("Thủy Nhuận (Nourishing Current)", "Nourishing Current", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "khon_can", "name": "Khôn Cấn", "gloss": "Earth & Mountain",
                "small_name": "Khôn Khí", "small": [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Cấn Sơn Chỉ (Still Mountain)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Khôn Hậu Tải (Thick Earth)", [("resist_pct", [], 2.5)]),
                    ("Sơn Địa Tĩnh Thủ (Mountain-Earth Guard)", [("cast_ward_duration_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Khôn Cấn Hộ Trận (Earth-Mountain Trigram Ward)", "Earth-Mountain Trigram Ward", "major",
                             "When you take a hit while your ward is active, gain a shield equal to 6% max health and +12% all resistance for 3 s (once per 3 s)."),
                "minors": [
                    eff("Cấn Tĩnh (Mountain Stillness)", "Mountain Stillness", "minor", "+12% ward efficiency."),
                    eff("Khôn Hậu (Broad Earth)", "Broad Earth", "minor", "+8% all resistance."),
                ],
            },
            {
                "id": "luan_quai", "name": "Luân Quái", "gloss": "Trigram Rotation",
                "small_name": "Quái Khí", "small": [("element_affinity_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Bát Phương Dịch (Eight-Direction Shift)", [("element_affinity_pct", [], 2.5)]),
                    ("Định Quái Tâm (Diviner's Poise)", [("dao_tam", [], 2.5)]),
                    ("Chu Lưu Bất Tức (Ceaseless Cycle)", [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Bát Quái Luân Chuyển (Eight-Trigram Wheel)", "Eight-Trigram Wheel", "major",
                             "Each art fired advances the Trigram Wheel (cap 8); every 2nd step grants +12% evade for 2.5 s, and at 8 steps release a counter strike (c_trig 0.55) and reset."),
                "minors": [
                    eff("Chuyển Quái (Turn the Trigram)", "Turn the Trigram", "minor", "+10% cast ward duration."),
                    eff("Chiêm Quái (Trigram Omen)", "Trigram Omen", "minor", "Gain +10% encounter luck during world events."),
                ],
            },
        ],
        "capstones": [
            cap("luan_quai", "Bát Quái Chu Thiên (Eight-Trigram Grand Cycle)", "Eight-Trigram Grand Cycle", "keystone",
                "While the Trigram Wheel has 4+ steps, gain +14% attack, +10% evade, and +12% ward efficiency.",
                "At 0–1 wheel steps, your art speed is reduced by 10%"),
            cap("can_trach", "Tiên Thiên Càn Khôn (Primordial Heaven-Earth Inversion)", "Primordial Heaven-Earth Inversion", "keystone",
                "Every 4th art also triggers a 4% max health ward shield and strips 1 buff stack from the foe.",
                "Your critical damage is reduced by 15%"),
            cap("khon_can", "Bát Môn Định Trận (Eight-Gate Formation Lock)", "Eight-Gate Formation Lock", "keystone",
                "Whenever a ward absorbs damage, fire a counter pulse (c_trig 0.45, once per 1.5 s) and gain +8% elemental affinity for 4 s.",
                "Your evade is reduced by 8%"),
        ],
    },

    # ------------------------------------------------------------------
    # 248. Ngũ Vận Đạo — Way of the Five Heavenly Motions (heaven)
    # ------------------------------------------------------------------
    {
        "id": "ngu_van",
        "name": "Ngũ Vận Đạo",
        "title": "Ngũ Vận Lục Khí",
        "gloss": "Way of the Five Heavenly Motions",
        "summary": "Seasonal cosmic flux escalating elemental affinity across prolonged fights.",
        "category": "heaven",
        "accent": "#7AD49E",
        "req": {},
        "silhouette": "sil_ngu_van",
        "road_name": "Ngũ Vận Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Vận (First Glimpse of the Five Motions)",
        "theme_stats": [
            "element_affinity_pct", "stack_effect_pct", "stack_duration_pct", "attack_pct",
            "resist_pct", "resist_pen_pct", "linh_luc_regen_pct", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "giap_moc", "name": "Giáp Mộc", "gloss": "Spring Wood",
                "small_name": "Mộc Khí", "small": [("element_affinity_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Xuân Sinh (Spring Awakening)", [("element_affinity_pct", [], 2.5)]),
                    ("Thanh Dương (Azure Growth)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Mộc Vận Trường (Long Wood Motion)", [("stack_duration_pct", [], 1.5), ("cultivation_speed_pct", [], 2.0)]),
                ],
                "major": eff("Giáp Mộc Sinh Phát (Spring Wood Escalation)", "Spring Wood Escalation", "major",
                             "Every 3 pulses in combat, gain 1 Cosmic Motion stack (cap 10, +3% elemental affinity and +2% attack per stack)."),
                "minors": [
                    eff("Sinh Khí (Vital Sprout)", "Vital Sprout", "minor", "+12% linh lực regeneration."),
                    eff("Dưỡng Nguyên (Seasonal Nourishment)", "Seasonal Nourishment", "minor", "Gain +8% cultivation speed during seasonal shifts."),
                ],
            },
            {
                "id": "binh_hoa", "name": "Bính Hỏa", "gloss": "Summer Fire",
                "small_name": "Hỏa Khí", "small": [("attack_pct", [], 1.5), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Hạ Trưởng (Summer Surge)", [("attack_pct", [], 2.5)]),
                    ("Viêm Dương (Blazing Zenith)", [("stack_effect_pct", [], 2.5)]),
                    ("Hỏa Vận Sí (Fierce Fire Motion)", [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Bính Hỏa Thăng Đằng (Summer Fire Zenith)", "Summer Fire Zenith", "major",
                             "At 5+ Cosmic Motion stacks, your elemental hits gain +18% stack potency and apply 1 Burn stack (once per 2 s)."),
                "minors": [
                    eff("Nhiệt Lưu (Thermal Current)", "Thermal Current", "minor", "+12% stack potency."),
                    eff("Dương Sí (Sunlit Flare)", "Sunlit Flare", "minor", "+10% attack."),
                ],
            },
            {
                "id": "mau_tho", "name": "Mậu Thổ", "gloss": "Late-Summer Earth",
                "small_name": "Thổ Khí", "small": [("resist_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Trường Hạ Tĩnh (Late-Summer Calm)", [("resist_pct", [], 2.5)]),
                    ("Thổ Đôn Hậu (Sturdy Earth)", [("stack_duration_pct", [], 2.5)]),
                    ("Trung Ương Trấn (Central Anchor)", [("resist_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Mậu Thổ Hóa Dục (Central Earth Stabilization)", "Central Earth Stabilization", "major",
                             "Each Cosmic Motion stack also grants +2% all resistance and +2% stack duration."),
                "minors": [
                    eff("Hậu Đức (Enduring Earth)", "Enduring Earth", "minor", "+10% all resistance."),
                    eff("Trì Cửu (Long Duration)", "Long Duration", "minor", "+12% stack duration."),
                ],
            },
            {
                "id": "canh_kim", "name": "Canh Kim", "gloss": "Autumn Metal",
                "small_name": "Kim Khí", "small": [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thu Thu Liễm (Autumn Harvest)", [("resist_pen_pct", [], 2.5)]),
                    ("Bạch Đế Lệnh (White Emperor Edge)", [("attack_pct", [], 2.5)]),
                    ("Kim Vận Túc Sát (Crisp Metal Motion)", [("resist_pen_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Canh Kim Túc Sát (Autumn Metal Edge)", "Autumn Metal Edge", "major",
                             "Every 4th hit at 4+ Cosmic Motion stacks gains +22% resistance penetration and applies 1 Eroded stack for 4 s."),
                "minors": [
                    eff("Thu Phong Sắc (Sharp Autumn Wind)", "Sharp Autumn Wind", "minor", "+10% resistance penetration."),
                    eff("Kim Cương Ý (Tempered Metal)", "Tempered Metal", "minor", "+8% elemental affinity."),
                ],
            },
            {
                "id": "nham_thuy", "name": "Nhâm Thủy", "gloss": "Winter Water",
                "small_name": "Thủy Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("stack_duration_pct", [], 1.0)],
                "notables": [
                    ("Đông Tàng (Winter Storage)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Huyền Minh (Dark Abyssal Tide)", [("element_affinity_pct", [], 2.5)]),
                    ("Thủy Vận Miên Trường (Enduring Water Motion)", [("stack_duration_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Nhâm Thủy Tàng Nguyên (Winter Water Reservoir)", "Winter Water Reservoir", "major",
                             "When Cosmic Motion reaches 10 stacks, restore 10% max linh lực and gain +20% elemental affinity for the rest of the fight (once per fight)."),
                "minors": [
                    eff("Tàng Khí (Stored Essence)", "Stored Essence", "minor", "+10% elemental affinity."),
                    eff("Hàn Lưu (Deep Current)", "Deep Current", "minor", "Your hits apply 1 Drowned stack for 3 s (once per 2 s)."),
                ],
            },
        ],
        "capstones": [
            cap("giap_moc", "Ngũ Vận Tương Sinh (Five Motions Mutual Generation)", "Five Motions Mutual Generation", "keystone",
                "Cosmic Motion stacks build twice as fast and each stack grants an extra +2% stack potency.",
                "During the first 3 s of combat, you deal 15% less damage"),
            cap("binh_hoa", "Lục Khí Tuần Hoàn (Six Qi Seasonal Cycle)", "Six Qi Seasonal Cycle", "keystone",
                "At 6+ Cosmic Motion stacks, firing an art emits an elemental echo hit (c_trig 0.45, once per 1.5 s).",
                "Your basic hit damage is reduced by 15%"),
            cap("nham_thuy", "Tuế Vận Trường Lưu (Endless Annual Flux)", "Endless Annual Flux", "keystone",
                "Cosmic Motion cap increases to 14; above 10 stacks, gain +3% healing received and +3% resistance per extra stack.",
                "Your art cost is increased by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 249. Tượng Số Đạo — Way of Cosmic Numerology (heaven)
    # ------------------------------------------------------------------
    {
        "id": "tuong_so",
        "name": "Tượng Số Đạo",
        "title": "Hà Lạc Diễn Số",
        "gloss": "Way of Cosmic Numerology",
        "summary": "Auspicious numbered cast cadences granting cost refunds and guaranteed precision.",
        "category": "heaven",
        "accent": "#A7C8FF",
        "req": {},
        "silhouette": "sil_tuong_so",
        "road_name": "Hà Lạc Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Số (First Glimpse of Cosmic Numerology)",
        "theme_stats": [
            "art_cost_pct", "accuracy_pct", "crit_chance_pct", "crit_damage_pct",
            "art_speed_pct", "linh_luc_pct", "co_duyen_pct", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "tam_tai", "name": "Tam Tài", "gloss": "Triad Cadence",
                "small_name": "Tam Khí", "small": [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Thiên Địa Nhân (Heaven-Earth-Man)", [("accuracy_pct", [], 2.5)]),
                    ("Tam Hợp Minh (Three-Fold Harmony)", [("crit_chance_pct", [], 2.5)]),
                    ("Tam Tài Định Vị (Triad Alignment)", [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tam Tài Quy Chuẩn (Triad Precision Cadence)", "Triad Precision Cadence", "major",
                             "Every 3rd hit you land cannot be evaded and gains +25% critical chance."),
                "minors": [
                    eff("Định Số (Fixed Count)", "Fixed Count", "minor", "+12% accuracy."),
                    eff("Tam Phân Lực (Three-Part Strike)", "Three-Part Strike", "minor", "+6% critical chance."),
                ],
            },
            {
                "id": "tu_tuong", "name": "Tứ Tượng", "gloss": "Four Symbols",
                "small_name": "Tứ Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_pct", [], 1.0)],
                "notables": [
                    ("Tứ Tượng Phân Minh (Four-Symbol Clarity)", [("art_cost_pct", [], 2.5)]),
                    ("Khí Hải Hàm Số (Sea of Numbers)", [("linh_luc_pct", [], 2.5)]),
                    ("Tứ Thời Tương Đáp (Fourfold Measure)", [("art_cost_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tứ Tượng Hoàn Nguyên (Four-Symbol Cost Refund)", "Four-Symbol Cost Refund", "major",
                             "Every 4th art you cast refunds 25% of its linh lực cost and grants +10% art speed for 3 s."),
                "minors": [
                    eff("Tiết Linh (Measured Expenditure)", "Measured Expenditure", "minor", "-8% art linh lực cost."),
                    eff("Tứ Phương Tụ (Four-Quarter Pool)", "Four-Quarter Pool", "minor", "+8% max linh lực."),
                ],
            },
            {
                "id": "ngu_hanh_so", "name": "Ngũ Hành Số", "gloss": "Five-Count Resonance",
                "small_name": "Ngũ Số", "small": [("crit_damage_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Thiên Ngũ Địa Lục (Five-Six Ratio)", [("crit_damage_pct", [], 3.0)]),
                    ("Ngũ Số Tương Thông (Five-Count Flow)", [("art_speed_pct", [], 2.5)]),
                    ("Sinh Thành Chi Số (Generative Number)", [("accuracy_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Ngũ Số Định Âm (Five-Count Critical Resonance)", "Five-Count Critical Resonance", "major",
                             "Every 5th hit deals +30% critical damage and grants +15% armor penetration for that hit."),
                "minors": [
                    eff("Chuẩn Tắc (Exact Measure)", "Exact Measure", "minor", "+12% critical damage."),
                    eff("Nhịp Lẻ (Odd Cadence)", "Odd Cadence", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "cuu_cung", "name": "Cửu Cung", "gloss": "Nine Palaces",
                "small_name": "Cửu Khí", "small": [("linh_luc_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Lạc Thư Cửu Cung (Nine-Palace Grid)", [("accuracy_pct", [], 2.5)]),
                    ("Trung Cung Thái Ất (Central Palace)", [("art_cost_pct", [], 2.5)]),
                    ("Cửu Biến Quy Nguyên (Ninefold Return)", [("linh_luc_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Cung Huyền Toán (Nine-Palace Grand Calculation)", "Nine-Palace Grand Calculation", "major",
                             "Each art fired increments Nine-Palace Count (cap 9); at 9, the next art costs 40% less linh lực, is a guaranteed crit, and resets the count."),
                "minors": [
                    eff("Lạc Thư Bộ (Lo-Shu Step)", "Lo-Shu Step", "minor", "+10% accuracy."),
                    eff("Cửu Khí (Nine Breaths)", "Nine Breaths", "minor", "Critical hits restore 1.5% max linh lực (once per 1 s)."),
                ],
            },
            {
                "id": "dien_so", "name": "Diễn Số", "gloss": "Divinatory Calculation",
                "small_name": "Diễn Khí", "small": [("ngo_tinh", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Suy Diễn Thiên Cơ (Calculate Heaven's Loom)", [("ngo_tinh", [], 2.5)]),
                    ("Cơ Duyên Tương Phùng (Calculated Fortune)", [("co_duyen_pct", [], 2.5)]),
                    ("Minh Toán (Clear Reckoning)", [("accuracy_pct", [], 1.5), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Hà Đồ Suy Mệnh (River-Chart Foresight)", "River-Chart Foresight", "major",
                             "At fight start, lock in Foresight for 6 s (+25% accuracy and +15% critical chance) and gain 3 Nine-Palace Count stacks."),
                "minors": [
                    eff("Bói Cát (Auspicious Omen)", "Auspicious Omen", "minor", "+12% encounter fortune on world expeditions."),
                    eff("Tính Kỹ (Fine Reckoning)", "Fine Reckoning", "minor", "+8% critical chance."),
                ],
            },
        ],
        "capstones": [
            cap("cuu_cung", "Đại Diễn Chi Số (Number of the Great Expansion)", "Number of the Great Expansion", "keystone",
                "Nine-Palace Grand Calculation triggers at 7 counts instead of 9 and also fires a free precision bolt (c_trig 0.45).",
                "Your evade is reduced by 10%"),
            cap("tam_tai", "Tam Cực Quy Nhất (Three Extremes Converge)", "Three Extremes Converge", "keystone",
                "Every 3rd hit and every 4th art also refund 10% of your last art's linh lực cost and apply 1 Off-Guard stack for 3 s.",
                "Your max health is reduced by 10%"),
            cap("dien_so", "Tiên Tri Tất Trúng (Foreseen Inevitable Strike)", "Foreseen Inevitable Strike", "keystone",
                "Your hits ignore 30% of enemy evade and your guaranteed critical hits deal +25% more damage.",
                "Your non-critical hits deal 15% less damage"),
        ],
    },

    # ------------------------------------------------------------------
    # 250. Tinh Tú Đạo — Way of the Constellations (heaven)
    # ------------------------------------------------------------------
    {
        "id": "tinh_tu",
        "name": "Tinh Tú Đạo",
        "title": "Chu Thiên Tinh Tú",
        "gloss": "Way of the Constellations",
        "summary": "Orbiting starlight stacks releasing periodic celestial bolt strikes.",
        "category": "heaven",
        "accent": "#9BB2FF",
        "req": {},
        "silhouette": "sil_tinh_tu",
        "road_name": "Tinh Hà Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Tinh (First Glimpse of the Constellations)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "art_speed_pct",
            "element_affinity_pct", "accuracy_pct", "linh_luc_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tu_vi", "name": "Tử Vi", "gloss": "North Star Throne",
                "small_name": "Tử Khí", "small": [("attack_pct", [], 1.5), ("linh_luc_pct", [], 1.0)],
                "notables": [
                    ("Đế Tinh Chiếu (Emperor Star)", [("attack_pct", [], 2.5)]),
                    ("Bắc Cực Định (Polar Anchor)", [("accuracy_pct", [], 2.5)]),
                    ("Tử Vi Đế Khí (Purple Throne Aura)", [("attack_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Tử Vi Quần Tinh (Orbiting Starlight)", "Orbiting Starlight", "major",
                             "Every 2 s in combat, gain 1 Starlight stack (cap 8); at 4+ stacks, firing an art releases a celestial bolt (c_trig 0.40, consumes 2 stacks)."),
                "minors": [
                    eff("Tinh Huy (Starlight Sheen)", "Starlight Sheen", "minor", "+10% attack."),
                    eff("Tinh Hải (Astral Reservoir)", "Astral Reservoir", "minor", "+8% max linh lực."),
                ],
            },
            {
                "id": "thanh_long_tinh", "name": "Thanh Long Tinh", "gloss": "Azure Dragon Mansions",
                "small_name": "Long Tinh", "small": [("art_speed_pct", [], 1.5), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Giác Cang Khởi (Horn & Neck Rise)", [("art_speed_pct", [], 2.5)]),
                    ("Đông Phương Thanh Huy (Eastern Azure Glow)", [("element_affinity_pct", [], 2.5)]),
                    ("Long Tinh Tật Dược (Dragon Leap)", [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Long Thất Tú (Seven Azure Mansions)", "Seven Azure Mansions", "major",
                             "Each art fired grants 1 Starlight stack and +8% art speed for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Đông Tinh (Eastern Star)", "Eastern Star", "minor", "+8% art speed."),
                    eff("Thanh Mang (Azure Ray)", "Azure Ray", "minor", "+10% elemental affinity."),
                ],
            },
            {
                "id": "bach_ho_tinh", "name": "Bạch Hổ Tinh", "gloss": "White Tiger Mansions",
                "small_name": "Hổ Tinh", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Khuê Lâu Lệ (Sharp Western Stars)", [("crit_chance_pct", [], 2.5)]),
                    ("Canh Kim Tinh Mang (Metal Starlight)", [("crit_damage_pct", [], 3.0)]),
                    ("Bạch Hổ Sát Huy (Tiger Glare)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Bạch Hổ Thất Tú (Seven White Tiger Mansions)", "Seven White Tiger Mansions", "major",
                             "Your critical hits deal +18% critical damage and grant 1 Starlight stack (once per 1.2 s)."),
                "minors": [
                    eff("Tây Tinh (Western Star)", "Western Star", "minor", "+6% critical chance."),
                    eff("Sát Mang (Piercing Ray)", "Piercing Ray", "minor", "+12% critical damage."),
                ],
            },
            {
                "id": "chu_tuoc_tinh", "name": "Chu Tước Tinh", "gloss": "Vermilion Bird Mansions",
                "small_name": "Tước Tinh", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tỉnh Quỷ Chiếu (Southern Radiance)", [("accuracy_pct", [], 2.5)]),
                    ("Tinh Hỏa Dực (Starfire Wings)", [("element_affinity_pct", [], 2.5)]),
                    ("Nam Phương Thần Huy (Southern Brilliance)", [("crit_damage_pct", [], 2.0), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Chu Tước Thất Tú (Seven Vermilion Mansions)", "Seven Vermilion Mansions", "major",
                             "Your celestial bolts and crits apply 1 Burn stack for 4 s and deal +15% more damage against Burning foes."),
                "minors": [
                    eff("Nam Tinh (Southern Star)", "Southern Star", "minor", "+10% accuracy."),
                    eff("Ngưỡng Vọng Tinh Không (Stargazing)", "Stargazing", "minor", "+8% thần thức."),
                ],
            },
            {
                "id": "huyen_vu_tinh", "name": "Huyền Vũ Tinh", "gloss": "Black Tortoise Mansions",
                "small_name": "Vũ Tinh", "small": [("than_thuc_pct", [], 1.5), ("linh_luc_pct", [], 1.0)],
                "notables": [
                    ("Đẩu Ngưu Trấn (Dipper & Ox Guard)", [("than_thuc_pct", [], 2.5)]),
                    ("Bắc Phương Huyền Quang (Northern Astral Veil)", [("linh_luc_pct", [], 2.5)]),
                    ("Huyền Vũ Tĩnh Chiếu (Tortoise Starlight)", [("than_thuc_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Vũ Thất Tú (Seven Black Tortoise Mansions)", "Seven Black Tortoise Mansions", "major",
                             "When Starlight reaches 6+ stacks, gain a 5% max health ward shield and +12% all resistance for 4 s (once per 5 s)."),
                "minors": [
                    eff("Bắc Tinh (Northern Star)", "Northern Star", "minor", "Start combat with 3 Starlight stacks."),
                    eff("Tĩnh Chiếu (Quiet Starlight)", "Quiet Starlight", "minor", "Gain +10% breakthrough insight when meditating under night skies."),
                ],
            },
        ],
        "capstones": [
            cap("tu_vi", "Nhị Thập Bát Tú (Twenty-Eight Lunar Mansions)", "Twenty-Eight Lunar Mansions", "keystone",
                "Orbiting Starlight stacks cap at 12; each active Starlight stack grants +2.5% attack and +2% critical chance.",
                "Your max health is reduced by 10%"),
            cap("thanh_long_tinh", "Tinh Vẫn Thiên Giáng (Meteor Fall from the Firmament)", "Meteor Fall from the Firmament", "keystone",
                "At 8+ Starlight stacks, your next art unleashes a 3-bolt meteor salvo (c_trig 0.35 each) and consumes 4 stacks.",
                "Your basic hit speed is reduced by 12%"),
            cap("huyen_vu_tinh", "Bắc Đẩu Hộ Mệnh (Northern Dipper Life-Star)", "Northern Dipper Life-Star", "keystone",
                "Once per fight, on fatal damage while holding 4+ Starlight stacks, refuse defeat at 15% health and consume all Starlight.",
                "Your healing received is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 251. U Minh Đạo — Way of the Nine Springs Abyss (heaven)
    # ------------------------------------------------------------------
    {
        "id": "am_tinh",
        "name": "U Minh Đạo",
        "title": "Cửu Tuyền U Minh",
        "gloss": "Way of the Nine Springs Abyss",
        "summary": "Cold subterranean hush amplifying dark/soul pressure against reckless attackers.",
        "category": "heaven",
        "accent": "#6E79B8",
        "req": {},
        "silhouette": "sil_am_tinh",
        "road_name": "Hoàng Tuyền Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ U Minh (First Glimpse of the Nine Springs Abyss)",
        "theme_stats": [
            "x_soul", "soul_res_pct", "resist_pen_pct", "status_duration_pct",
            "evade_pct", "stealth", "defense_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "cuu_tuyen", "name": "Cửu Tuyền", "gloss": "Nine Springs",
                "small_name": "Tuyền Khí", "small": [("x_soul", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Hàn Tuyền Thẩm (Cold Spring Seep)", [("x_soul", [], 2.5)]),
                    ("U Khí Xâm Cốt (Abyssal Chill)", [("resist_pen_pct", [], 2.5)]),
                    ("Cửu Tuyền Áp Bách (Nine-Spring Pressure)", [("x_soul", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Tuyền Hàn Sát (Nine Springs Soul Chill)", "Nine Springs Soul Chill", "major",
                             "Your hits apply 1 Slackened Soul stack for 4 s and deal +15% soul pressure against foes with 2+ debuffs (once per 1.5 s)."),
                "minors": [
                    eff("Hàn Tuyền (Cold Spring)", "Cold Spring", "minor", "+10% soul attack."),
                    eff("Thẩm Thấu (Abyssal Seep)", "Abyssal Seep", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "u_tinh", "name": "U Tĩnh", "gloss": "Abyssal Hush",
                "small_name": "Tĩnh Khí", "small": [("status_duration_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Vạn Lại Câu Tịch (All Sound Silenced)", [("status_duration_pct", [], 2.5)]),
                    ("U Ám Hộ Thân (Abyssal Shroud)", [("defense_pct", [], 2.5)]),
                    ("Tịch Mịch Chi Cảnh (Realm of Hush)", [("soul_res_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("U Tĩnh Tỏa Thần (Abyssal Hush Seal)", "Abyssal Hush Seal", "major",
                             "When hit by a foe's art, apply 1 Silence stack for 2 s and dampen incoming damage by 10% (once per 3.5 s)."),
                "minors": [
                    eff("Vô Thanh (Hushed Breath)", "Hushed Breath", "minor", "+12% debuff duration."),
                    eff("Trầm Mặc (Silent Guard)", "Silent Guard", "minor", "+10% defense."),
                ],
            },
            {
                "id": "vong_xuyen", "name": "Vong Xuyên", "gloss": "River of Oblivion",
                "small_name": "Xuyên Khí", "small": [("x_soul", [], 1.5), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Vong Xuyên Lưu (Oblivion Current)", [("x_soul", [], 2.5)]),
                    ("Bỉ Ngạn Mê (Shore of Forgetfulness)", [("status_duration_pct", [], 2.5)]),
                    ("Hồn Du Vong Xuyên (Drifting Spirit)", [("soul_res_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Vong Xuyên Đoạt Phách (Oblivion Soul Drain)", "Oblivion Soul Drain", "major",
                             "Every 3rd hit against a foe with Slackened Soul drains 3% of their max linh lực and restores 2% of your max linh lực."),
                "minors": [
                    eff("Thủy Lãnh (Icy Water)", "Icy Water", "minor", "Your hits reduce foe soul resistance by 8% for 3 s."),
                    eff("Định Hồn (Anchored Soul)", "Anchored Soul", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "minh_nguc", "name": "Minh Ngục", "gloss": "Nether Prison",
                "small_name": "Ngục Khí", "small": [("defense_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Thiết Vi Trấn (Iron-Ring Ward)", [("defense_pct", [], 2.5)]),
                    ("Phản Sát Tội Nghiệt (Reckless Retribution)", [("x_soul", [], 2.5)]),
                    ("U Ngục Kìm Tỏa (Nether Shackle)", [("resist_pen_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Minh Ngục Phản Áp (Nether Prison Backlash)", "Nether Prison Backlash", "major",
                             "Every time an enemy hits you, they gain 1 Reckless stack (cap 5); at 5 stacks, consume them to deal return soul damage and apply Afraid for 2 s."),
                "minors": [
                    eff("Ngục Tỏa (Prison Lock)", "Prison Lock", "minor", "When hit, apply 1 Weighed stack for 3 s (once per 2 s)."),
                    eff("Âm Hàn Giáp (Cold Nether Mail)", "Cold Nether Mail", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "tich_dich", "name": "Tịch Diệt", "gloss": "Silent Stillness",
                "small_name": "Diệt Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.5)],
                "notables": [
                    ("Ẩn Thân U Ảnh (Shadowed Form)", [("stealth", [], 2.5)]),
                    ("Lướt Bóng (Shadow Glide)", [("evade_pct", [], 2.5)]),
                    ("Tịch Diệt Vô Tung (Traceless Stillness)", [("evade_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tịch Diệt Vô Ảnh (Silent Abyssal Veil)", "Silent Abyssal Veil", "major",
                             "When you evade an attack, apply 1 Veiled stack on yourself and 1 Fogged stack on the foe for 3 s (once per 2 s)."),
                "minors": [
                    eff("Ảnh Bộ (Shadow Step)", "Shadow Step", "minor", "+6% evade."),
                    eff("Dạ Hành (Night Stalker)", "Night Stalker", "minor", "+12% stealth during night exploration."),
                ],
            },
        ],
        "capstones": [
            cap("cuu_tuyen", "Cửu U Trầm Luân (Nine Abysses Submersion)", "Nine Abysses Submersion", "keystone",
                "Against foes with 3+ debuff stacks, your soul pressure deals +28% more damage and ignores 25% soul resistance.",
                "Your healing received is reduced by 15%"),
            cap("minh_nguc", "Hoàng Tuyền Phản Phệ (Yellow Springs Backlash)", "Yellow Springs Backlash", "keystone",
                "Nether Prison Backlash triggers at 3 Reckless stacks instead of 5 and strips 1 buff stack from the attacker.",
                "Your basic hit speed is reduced by 10%"),
            cap("tich_dich", "Vô Thanh Quy Khư (Soundless Return to the Void)", "Soundless Return to the Void", "keystone",
                "At combat start and on evading, gain 2 s of stealth-like Veiled (-15% incoming hit accuracy) and +15% soul attack.",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 252. Cửu Tiêu Đạo — Way of the Nine Empyreans (heaven)
    # ------------------------------------------------------------------
    {
        "id": "cuu_tieu",
        "name": "Cửu Tiêu Đạo",
        "title": "Cửu Tiêu Lăng Phong",
        "gloss": "Way of the Nine Empyreans",
        "summary": "Soaring sky height elevating evade and thunderous plunging impacts.",
        "category": "heaven",
        "accent": "#8CE2FF",
        "req": {},
        "silhouette": "sil_cuu_tieu",
        "road_name": "Thanh Vân Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Cửu Tiêu (First Glimpse of the Nine Empyreans)",
        "theme_stats": [
            "evade_pct", "basic_speed_pct", "attack_pct", "crit_damage_pct",
            "pierce_pct", "travel_speed_pct", "escape_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "thanh_van", "name": "Thanh Vân", "gloss": "Azure Clouds",
                "small_name": "Vân Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Đạp Vân Bộ (Cloud-Treading Step)", [("evade_pct", [], 2.5)]),
                    ("Thanh Vân Khinh Thân (Light Cloud Body)", [("basic_speed_pct", [], 2.5)]),
                    ("Vân Cao Vô Ảnh (High-Cloud Veil)", [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Vân Thăng Tiêu (Azure Cloud Ascent)", "Azure Cloud Ascent", "major",
                             "Each evade or art fired grants 1 Sky Height stack (cap 6, +3% evade and +3% attack per stack)."),
                "minors": [
                    eff("Khinh Vân (Weightless Cloud)", "Weightless Cloud", "minor", "+6% evade."),
                    eff("Vân Tung (Cloud Trail)", "Cloud Trail", "minor", "+12% escape chance."),
                ],
            },
            {
                "id": "thien_phong", "name": "Thiên Phong", "gloss": "Celestial Gale",
                "small_name": "Phong Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Cửu Thiên Cuồng Phong (High-Sky Gale)", [("basic_speed_pct", [], 2.5)]),
                    ("Tật Phong Quyết (Swift Gale Art)", [("art_speed_pct", [], 2.5)]),
                    ("Ngự Phong Nhi Hành (Wind-Riding Grace)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Phong Tật Ảnh (Celestial Gale Dash)", "Celestial Gale Dash", "major",
                             "At 3+ Sky Height stacks, gain +15% basic attack speed and +12% art speed."),
                "minors": [
                    eff("Phong Tốc (Gale Velocity)", "Gale Velocity", "minor", "+10% basic attack speed."),
                    eff("Thiên Nhai (Sky Horizon)", "Sky Horizon", "minor", "+12% travel speed on the world map."),
                ],
            },
            {
                "id": "cuu_thien_loi", "name": "Cửu Thiên Lôi", "gloss": "Empyrean Thunder",
                "small_name": "Lôi Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Thiên Lôi Chấn (Sky-Thunder Crack)", [("attack_pct", [], 2.5)]),
                    ("Lôi Kích Xuyên Không (Sky-Splitting Bolt)", [("pierce_pct", [], 2.5)]),
                    ("Cửu Tiêu Chấn Động (Empyrean Shock)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Cửu Thiên Lôi Trụy (Empyrean Thunder Plunge)", "Empyrean Thunder Plunge", "major",
                             "At 6 Sky Height stacks, your next hit consumes all stacks to deal +35% damage, +20% pierce, and apply 1 Paralytic stack for 2.5 s."),
                "minors": [
                    eff("Lôi Minh (Thunder Peal)", "Thunder Peal", "minor", "+10% attack."),
                    eff("Xuyên Vân (Cloud-Piercer)", "Cloud-Piercer", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "lang_khong", "name": "Lăng Không", "gloss": "Sky-Treading",
                "small_name": "Không Khí", "small": [("evade_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Lăng Hư Bộ (Void-Treading Step)", [("evade_pct", [], 2.5)]),
                    ("Phản Kích Không Trung (Mid-Air Counter)", [("attack_pct", [], 2.5)]),
                    ("Cao Không Vô Địch (Skyline Poise)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Lăng Không Phản Kích (Sky-Treading Counter)", "Sky-Treading Counter", "major",
                             "When you evade an attack while holding 2+ Sky Height stacks, immediately launch a plunging counter hit (c_trig 0.45, once per 1.2 s)."),
                "minors": [
                    eff("Đảo Hư (Step on Air)", "Step on Air", "minor", "+8% art speed."),
                    eff("Thừa Phong (Ride the Updraft)", "Ride the Updraft", "minor", "Start combat with 2 Sky Height stacks."),
                ],
            },
            {
                "id": "phi_thang", "name": "Phi Thăng", "gloss": "Ascendant Plunge",
                "small_name": "Thăng Khí", "small": [("crit_damage_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Trực Thượng Cửu Tiêu (Straight to the Ninth Sky)", [("crit_damage_pct", [], 3.0)]),
                    ("Thiên Ngoại Trọng Kích (Meteor Dive)", [("pierce_pct", [], 2.5)]),
                    ("Phi Long Tại Thiên (Soaring Sky Dragon)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Phi Thăng Trọng Lạc (Ascendant Sky-Dive)", "Ascendant Sky-Dive", "major",
                             "Your plunging hits and arts fired at 4+ Sky Height stacks deal +22% critical damage and ignore 20% of enemy block."),
                "minors": [
                    eff("Trụy Lực (Plunge Force)", "Plunge Force", "minor", "+12% critical damage."),
                    eff("Phá Phong (Wind-Break)", "Wind-Break", "minor", "Hits against Paralytic foes deal +10% damage."),
                ],
            },
        ],
        "capstones": [
            cap("thanh_van", "Cửu Tiêu Đạp Vân (Treading the Nine Empyreans)", "Treading the Nine Empyreans", "keystone",
                "Sky Height cap rises to 9; while at 5+ stacks, gain +15% evade and enemies suffer -15% accuracy against you.",
                "Your defense is reduced by 12%"),
            cap("cuu_thien_loi", "Thiên Lôi Trụy Kích (Falling Sky-Thunder Dive)", "Falling Sky-Thunder Dive", "keystone",
                "Empyrean Thunder Plunge no longer consumes all stacks—it consumes only 3 stacks and fires an extra thunder shockwave (c_trig 0.40).",
                "Your art cost is increased by 10%"),
            cap("phi_thang", "Vạn Lý Ngự Phong (Ten-Thousand-Li Wind Rider)", "Ten-Thousand-Li Wind Rider", "keystone",
                "During the first 5 s of combat, gain +25% opening speed and +18% evade, and every evade grants 2 Sky Height stacks.",
                "Your ward efficiency is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 253. Thái Cực Đạo — Way of the Supreme Ultimate (heaven)
    # ------------------------------------------------------------------
    {
        "id": "thai_cuc",
        "name": "Thái Cực Đạo",
        "title": "Thái Cực Viên Chuyển",
        "gloss": "Way of the Supreme Ultimate",
        "summary": "Circular soft-hard parrying redirecting enemy heavy hits into counter power.",
        "category": "heaven",
        "accent": "#F0F0F5",
        "req": {},
        "silhouette": "sil_thai_cuc",
        "road_name": "Vô Cực Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Ngộ Thái Cực (First Glimpse of the Supreme Ultimate)",
        "theme_stats": [
            "block_rating", "evade_pct", "defense_pct", "attack_pct",
            "ward_efficiency_pct", "body_shield_pct", "resist_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "ta_nhu", "name": "Tả Nhu", "gloss": "Yielding Softness",
                "small_name": "Nhu Khí", "small": [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Nhu Thủy Hóa Kình (Water Yields to Force)", [("evade_pct", [], 2.5)]),
                    ("Miên Chưởng Hộ Thân (Silk-Palm Ward)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Lấy Nhu Khắc Cương (Soft Overcomes Hard)", [("defense_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Nhu Kình Hóa Giải (Yielding Force Absorption)", "Yielding Force Absorption", "major",
                             "When you block or evade a hit, gain 1 Taiji Momentum stack (cap 6) and dampen the next incoming hit by 10% (once per 1 s)."),
                "minors": [
                    eff("Nhu Bộ (Soft Step)", "Soft Step", "minor", "+6% evade."),
                    eff("Khinh Hóa (Gentle Deflection)", "Gentle Deflection", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "huu_cuong", "name": "Hữu Cương", "gloss": "Unyielding Hardness",
                "small_name": "Cương Khí", "small": [("block_rating", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Cương Kình Bộc Phát (Hard-Force Burst)", [("attack_pct", [], 2.5)]),
                    ("Bàn Thạch Định Trụ (Stone Pillar Stance)", [("block_rating", [], 3.0)]),
                    ("Nhu Trung Hữu Cương (Steel in Silk)", [("block_rating", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Cương Kình Phản Chấn (Hard-Force Counter)", "Hard-Force Counter", "major",
                             "When you hold 4+ Taiji Momentum stacks, your next hit consumes 3 stacks to deal +30% damage and apply 1 Off-Guard stack for 3 s."),
                "minors": [
                    eff("Tụ Kình (Coiled Force)", "Coiled Force", "minor", "+10% attack."),
                    eff("Định Chưởng (Firm Palm)", "Firm Palm", "minor", "+12% block rating."),
                ],
            },
            {
                "id": "vien_chuyen", "name": "Viên Chuyển", "gloss": "Circular Flow",
                "small_name": "Viên Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Vòng Tròn Bất Đoạn (Unbroken Circle)", [("defense_pct", [], 2.5)]),
                    ("Hộ Thể Viên Quang (Circular Body Shield)", [("body_shield_pct", [], 3.0)]),
                    ("Chu Lưu Tương Tế (Flowing Equilibrium)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Viên Chuyển Bất Tức (Ceaseless Circular Parry)", "Ceaseless Circular Parry", "major",
                             "When you block an attack, restore 2% max health and gain +10% block rating for 3 s (once per 1.8 s)."),
                "minors": [
                    eff("Thủ Thế Viên Dung (Rounded Guard)", "Rounded Guard", "minor", "+10% body shield."),
                    eff("Bất Động Tâm (Unshaken Center)", "Unshaken Center", "minor", "+10% all resistance."),
                ],
            },
            {
                "id": "ta_luc_da_luc", "name": "Tá Lực Đả Lực", "gloss": "Borrowed Force",
                "small_name": "Tá Khí", "small": [("block_rating", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Dẫn Lực Quy Không (Lead Force to Emptiness)", [("block_rating", [], 3.0)]),
                    ("Phản Chấn Địch Kình (Turn the Blow Back)", [("attack_pct", [], 2.5)]),
                    ("Tá Thế Thành Công (Seize the Momentum)", [("dao_tam", [], 2.0), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Tá Lực Đả Lực (Redirect Borrowed Force)", "Redirect Borrowed Force", "major",
                             "When hit by a heavy attack or foe art, reflect 25% of the damage back and gain 2 Taiji Momentum stacks (once per 1.5 s)."),
                "minors": [
                    eff("Dẫn Lạc (Deflect Aside)", "Deflect Aside", "minor", "Gain +10% return damage on blocked hits."),
                    eff("Thối Bộ Hóa Giải (Yielding Step)", "Yielding Step", "minor", "+10% defense."),
                ],
            },
            {
                "id": "vo_cuc_sinh", "name": "Vô Cực Sinh", "gloss": "Limitless Origin",
                "small_name": "Vô Khí", "small": [("dao_tam", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Vô Cực Nhi Thái Cực (From Limitless to Taiji)", [("dao_tam", [], 2.5)]),
                    ("Tâm Tĩnh Khí Hòa (Calm Heart, Even Breath)", [("resist_pct", [], 2.5)]),
                    ("Âm Dương Điều Hòa (Harmonized Breath)", [("body_shield_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Vô Cực Quy Tông (Limitless Center Recovery)", "Limitless Center Recovery", "major",
                             "Every 5 pulses, if you hold at least 2 Taiji Momentum stacks, cleanse 1 debuff and gain a 4% max health shield."),
                "minors": [
                    eff("Tĩnh Tâm (Taiji Still Mind)", "Taiji Still Mind", "minor", "+8% status resistance."),
                    eff("Điều Hòa Tu Hành (Balanced Practice)", "Balanced Practice", "minor", "+10% seclusion recovery efficiency."),
                ],
            },
        ],
        "capstones": [
            cap("ta_nhu", "Âm Dương Tương Tế (Yin-Yang Mutual Aid)", "Yin-Yang Mutual Aid", "keystone",
                "Every block grants +12% evade for 3 s, and every evade grants +15% block rating for 3 s.",
                "Your art speed is reduced by 10%"),
            cap("ta_luc_da_luc", "Tứ Lượng Bạt Thiên Cân (Four Taels Move a Thousand Catties)", "Four Taels Move a Thousand Catties", "keystone",
                "When you block or evade a foe's art, immediately fire a free counter strike (c_trig 0.55) and apply Sundered for 3 s (once per 2 s).",
                "Your critical chance is reduced by 10%"),
            cap("huu_cuong", "Thái Cực Viên Dung (Supreme Ultimate Harmony)", "Supreme Ultimate Harmony", "keystone",
                "Taiji Momentum stacks cap at 10; each stack grants +2% defense and +2% attack, and Hard-Force Counter deals +45% damage.",
                "You cannot gain opening haste at combat start"),
        ],
    },

    # ------------------------------------------------------------------
    # 254. Vĩnh Hằng Đạo — Way of Eternity (heaven)
    # ------------------------------------------------------------------
    {
        "id": "vinh_hang",
        "name": "Vĩnh Hằng Đạo",
        "title": "Thiên Địa Đồng Thọ",
        "gloss": "Way of Eternity",
        "summary": "Xianxia Pháp Tắc: timeless durability resisting timers/decay and thriving in ultra-long fights.",
        "category": "heaven",
        "accent": "#E6C77A",
        "req": {},
        "silhouette": "sil_vinh_hang",
        "road_name": "Bất Hủ Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Vĩnh Hằng (First Glimpse of Eternity)",
        "theme_stats": [
            "timer_resist_pct", "lifespan_pct", "status_resist_pct", "khi_huyet_pct",
            "health_regen_pct", "defense_pct", "resist_pct", "healing_taken_pct",
        ],
        "facets": [
            {
                "id": "bat_hu", "name": "Bất Hủ", "gloss": "Undying Form",
                "small_name": "Bất Hủ Khí", "small": [("timer_resist_pct", [], 2.0), ("khi_huyet_pct", [], 2.0)],
                "notables": [
                    ("Kim Thân Bất Hủ (Imperishable Body)", [("khi_huyet_pct", [], 4.0)]),
                    ("Trường Sinh Chi Khu (Ageless Frame)", [("timer_resist_pct", [], 4.5)]),
                    ("Bất Hủ Căn Cơ (Eternal Foundation)", [("defense_pct", [], 2.0), ("timer_resist_pct", [], 2.5)]),
                ],
                "major": eff("Bất Hủ Kim Thân (Imperishable Golden Frame)", "Imperishable Golden Frame", "major",
                             "Gain +20% timer resistance and +12% max health; incoming hits cannot exceed 25% of your max health in a single blow."),
                "minors": [
                    eff("Kháng Tuế Nguyệt (Resist the Years)", "Resist the Years", "minor", "+15% timer resistance."),
                    eff("Thọ Nguyên Căn (Longevity Root)", "Longevity Root", "minor", "+10% max health."),
                ],
            },
            {
                "id": "bat_diet", "name": "Bất Diệt", "gloss": "Unquenchable Vitality",
                "small_name": "Bất Diệt Khí", "small": [("health_regen_pct", [], 2.0), ("healing_taken_pct", [], 2.0)],
                "notables": [
                    ("Sinh Tức Bất Tuyệt (Ceaseless Breath)", [("health_regen_pct", [], 3.5)]),
                    ("Hồi Xuân Chi Lực (Spring Return)", [("healing_taken_pct", [], 3.5)]),
                    ("Huyết Mạch Trường Lưu (Endless Bloodstream)", [("health_regen_pct", [], 2.0), ("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Bất Diệt Sinh Cơ (Unquenchable Life-Spark)", "Unquenchable Life-Spark", "major",
                             "While below 50% health, your health regeneration is doubled and you gain +18% healing received."),
                "minors": [
                    eff("Sinh Cơ (Vital Pulse)", "Vital Pulse", "minor", "+15% health regeneration."),
                    eff("Thụ Dưỡng (Ever-Nourished Vessel)", "Ever-Nourished Vessel", "minor", "+12% healing received."),
                ],
            },
            {
                "id": "co_tinh", "name": "Cố Tĩnh", "gloss": "Timeless Stillness",
                "small_name": "Cố Khí", "small": [("status_resist_pct", [], 2.0), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Tâm Như Cổ Tỉnh (Ancient Well Calm)", [("status_resist_pct", [], 5.0)]),
                    ("Bất Dịch Chi Thể (Unchanging Body)", [("defense_pct", [], 2.5)]),
                    ("Vạn Kiếp Bất Ma (Unworn by Tribulations)", [("timer_resist_pct", [], 3.0), ("status_resist_pct", [], 2.5)]),
                ],
                "major": eff("Cố Tĩnh Bất Dịch (Timeless Unchanging Poise)", "Timeless Unchanging Poise", "major",
                             "Every 6 pulses, cleanse 1 debuff stack and gain +10% status resistance and +8% all resistance for 4 s."),
                "minors": [
                    eff("Định Tính (Steadfast Nature)", "Steadfast Nature", "minor", "+12% status resistance."),
                    eff("Bất Xâm (Untouched by Decay)", "Untouched by Decay", "minor", "+10% all resistance."),
                ],
            },
            {
                "id": "truong_ton", "name": "Trường Tồn", "gloss": "Endless Endurance",
                "small_name": "Trường Khí", "small": [("defense_pct", [], 2.0), ("health_regen_pct", [], 2.0)],
                "notables": [
                    ("Càng Đánh Càng Bền (Hardened by Time)", [("defense_pct", [], 3.5)]),
                    ("Hậu Tích Bạc Phát (Deep Reservoir)", [("khi_huyet_pct", [], 3.5)]),
                    ("Trường Tồn Chi Thế (Enduring Stance)", [("defense_pct", [], 2.0), ("healing_taken_pct", [], 2.0)]),
                ],
                "major": eff("Trường Tồn Tuế Nguyệt (Ages of Endurance)", "Ages of Endurance", "major",
                             "Every 4 s in combat, gain 1 Eternity stack (cap 12, +3% defense, +2% all resistance, and +2% attack per stack)."),
                "minors": [
                    eff("Kiên Trì (Endure)", "Endure", "minor", "+10% defense."),
                    eff("Bền Bỉ (Tireless)", "Tireless", "minor", "Your shields decay 20% slower."),
                ],
            },
            {
                "id": "thien_tho", "name": "Thiên Thọ", "gloss": "Heaven-Matched Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 2.5), ("timer_resist_pct", [], 2.0)],
                "notables": [
                    ("Thọ Dữ Thiên Tề (Lifespan Matching Heaven)", [("lifespan_pct", [], 3.5)]),
                    ("Trường Mệnh Bách Thế (Hundred-Age Thread)", [("timer_resist_pct", [], 3.5)]),
                    ("Vĩnh Thế Bất Suy (Unfading Longevity)", [("lifespan_pct", [], 2.5), ("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Thiên Thọ Vô Cương (Boundless Heavenly Lifespan)", "Boundless Heavenly Lifespan", "major",
                             "Once per fight, when taking fatal damage, refuse defeat at 20% health and gain a 10% max health shield for 4 s."),
                "minors": [
                    eff("Diên Niên (Ageless Span)", "Ageless Span", "minor", "+12% lifespan."),
                    eff("Cổ Thụ Căn (Ancient Tree Root)", "Ancient Tree Root", "minor", "+12% lifespan preservation during breakthroughs."),
                ],
            },
        ],
        "capstones": [
            cap("bat_hu", "Vĩnh Hằng Bất Diệt (Eternal and Imperishable)", "Eternal and Imperishable", "keystone",
                "All Eternity stacks also grant +2% health regeneration and +1.5% timer resistance per stack; debuffs on you expire 20% faster.",
                "Your attack speed is reduced by 10%"),
            cap("truong_ton", "Tuế Nguyệt Vô Xâm (Untouched by the Ages)", "Untouched by the Ages", "keystone",
                "At 8+ Eternity stacks, become immune to Slowed Time and Eroded, and deal +22% more damage in prolonged fights.",
                "During the first 4 s of combat, your defense is reduced by 12%"),
            cap("thien_tho", "Thiên Địa Đồng Thọ (Co-Eternal with Heaven and Earth)", "Co-Eternal with Heaven and Earth", "keystone",
                "Boundless Heavenly Lifespan can trigger a second time if you hold 10+ Eternity stacks (restoring 12% health and consuming 6 stacks).",
                "Your critical damage is reduced by 20%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rivalries & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("bat_quai", "Eight-Trigram Grand Cycle"), ("tuong_so", "Number of the Great Expansion")),
    (("ngu_van", "Five Motions Mutual Generation"), ("vinh_hang", "Untouched by the Ages")),
    (("cuu_tieu", "Treading the Nine Empyreans"), ("am_tinh", "Nine Abysses Submersion")),
    (("thai_cuc", "Four Taels Move a Thousand Catties"), ("tinh_tu", "Meteor Fall from the Firmament")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # --- 247. bat_quai ---
    "Heaven-Trigram Cleave": _dao_eff(
        "bat_quai",
        "Every 4th art fired invokes the Heaven Trigram, dealing +24% damage and granting +12% armor penetration for that art.",
        [
            {"id": "eff:Heaven-Trigram Cleave cnt", "on": "art_fired",
             "do": [{"counter": {"id": "bat_quai_can_cnt", "add": 1}}]},
            {"id": "eff:Heaven-Trigram Cleave proc", "on": "art_fired",
             "if": [{"read": "own.counter.bat_quai_can_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "bat_quai_can_cnt", "set": 0}},
                    {"mod": {"dmg_more": 24, "pen": 12, "for": 1}}]},
        ],
        counters=[{"id": "bat_quai_can_cnt", "cap": 4}],
    ),
    "Yang Heaven Force": _dao_eff(
        "bat_quai",
        "+10% attack.",
        [{"id": "eff:Yang Heaven Force", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Clear Lake Intent": _dao_eff(
        "bat_quai",
        "+10% elemental affinity.",
        [{"id": "eff:Clear Lake Intent", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Thunder-Fire Trigram Surge": _dao_eff(
        "bat_quai",
        "When you land a critical hit, enter Thunder-Fire Trigram for 4 s (+15% art speed and +10% critical damage, once per 3 s).",
        [
            {"id": "eff:Thunder-Fire Trigram Surge trig", "on": "crit", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"art_speed": 15, "crit_mult": 10, "for": 4}}]},
        ],
    ),
    "Swift Thunder": _dao_eff(
        "bat_quai",
        "+8% art speed.",
        [{"id": "eff:Swift Thunder", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Illuminating Flame": _dao_eff(
        "bat_quai",
        "Your arts have +8% critical chance.",
        [{"id": "eff:Illuminating Flame", "on": "art_fired", "do": [{"mod": {"crit": 8, "for": 1}}]}],
    ),
    "Water-Wind Trigram Shift": _dao_eff(
        "bat_quai",
        "When you evade an attack, restore 2% max linh lực and gain +10% evade for 3 s (once per 1.5 s).",
        [
            {"id": "eff:Water-Wind Trigram Shift trig", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"pct": 2}},
                    {"mod": {"evade": 10, "for": 3}}]},
        ],
    ),
    "Wind Agility": _dao_eff(
        "bat_quai",
        "+6% evade.",
        [{"id": "eff:Wind Agility", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Nourishing Current": _dao_eff(
        "bat_quai",
        "+10% linh lực regeneration.",
        [{"id": "eff:Nourishing Current", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Earth-Mountain Trigram Ward": _dao_eff(
        "bat_quai",
        "When you take a hit while your ward is active, gain a shield equal to 6% max health and +12% all resistance for 3 s (once per 3 s).",
        [
            {"id": "eff:Earth-Mountain Trigram Ward trig", "on": "ward_absorbed", "limit": {"cooldown": 3.0},
             "do": [{"shield": {"pct": 6, "dur": 3}},
                    {"mod": {"resist": 12, "for": 3}}]},
        ],
    ),
    "Mountain Stillness": _dao_eff(
        "bat_quai",
        "+12% ward efficiency.",
        [{"id": "eff:Mountain Stillness", "on": "always", "do": [{"mod": {"ward_pct": 12}}]}],
    ),
    "Broad Earth": _dao_eff(
        "bat_quai",
        "+8% all resistance.",
        [{"id": "eff:Broad Earth", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Eight-Trigram Wheel": _dao_eff(
        "bat_quai",
        "Each art fired advances the Trigram Wheel (cap 8); every 2nd step grants +12% evade for 2.5 s, and at 8 steps release a counter strike (c_trig 0.55) and reset.",
        [
            {"id": "eff:Eight-Trigram Wheel step", "on": "art_fired",
             "do": [{"counter": {"id": "bat_quai_wheel", "add": 1}},
                    {"mod": {"evade": 12, "for": 2.5}}]},
            {"id": "eff:Eight-Trigram Wheel release", "on": "art_fired",
             "if": [{"read": "own.counter.bat_quai_wheel", "op": ">=", "value": 8}],
             "do": [{"counter": {"id": "bat_quai_wheel", "set": 0}},
                    {"free_hit": {"c_trig": 0.55}}]},
        ],
        counters=[{"id": "bat_quai_wheel", "cap": 8}],
    ),
    "Turn the Trigram": _dao_eff(
        "bat_quai",
        "+10% cast ward duration.",
        [{"id": "eff:Turn the Trigram", "on": "always", "do": [{"mod": {"cast_ward_dur": 10}}]}],
    ),
    "Trigram Omen": _world_eff(
        "bat_quai",
        "Gain +10% encounter luck during world events.",
        "world_events",
    ),
    "Eight-Trigram Grand Cycle": _dao_eff(
        "bat_quai",
        "While the Trigram Wheel has 4+ steps, gain +14% attack, +10% evade, and +12% ward efficiency.",
        [{"id": "eff:Eight-Trigram Grand Cycle", "on": "always",
          "if": [{"read": "own.counter.bat_quai_wheel", "op": ">=", "value": 4}],
          "do": [{"mod": {"L1": 14, "evade": 10, "ward_pct": 12}}]}],
    ),
    "Primordial Heaven-Earth Inversion": _dao_eff(
        "bat_quai",
        "Every 4th art also triggers a 4% max health ward shield and strips 1 buff stack from the foe.",
        [{"id": "eff:Primordial Heaven-Earth Inversion", "on": "art_fired",
          "if": [{"read": "own.counter.bat_quai_can_cnt", "op": "==", "value": 0}],
          "do": [{"shield": {"pct": 4, "dur": 3}}, {"strip": {"target": "foe", "count": 1}}]}],
    ),
    "Eight-Gate Formation Lock": _dao_eff(
        "bat_quai",
        "Whenever a ward absorbs damage, fire a counter pulse (c_trig 0.45, once per 1.5 s) and gain +8% elemental affinity for 4 s.",
        [
            {"id": "eff:Eight-Gate Formation Lock trig", "on": "ward_absorbed", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c_trig": 0.45}},
                    {"mod": {"L2": 8, "for": 4}}]},
        ],
    ),

    # --- 248. ngu_van ---
    "Spring Wood Escalation": _dao_eff(
        "ngu_van",
        "Every 3 pulses in combat, gain 1 Cosmic Motion stack (cap 10, +3% elemental affinity and +2% attack per stack).",
        [
            {"id": "eff:Spring Wood Escalation tick", "on": "pulse",
             "do": [{"counter": {"id": "ngu_van_pulse", "add": 1}}]},
            {"id": "eff:Spring Wood Escalation gain", "on": "pulse",
             "if": [{"read": "own.counter.ngu_van_pulse", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "ngu_van_pulse", "set": 0}},
                    {"counter": {"id": "ngu_van_motion", "add": 1}}]},
            {"id": "eff:Spring Wood Escalation scale", "on": "always",
             "scale": {"read": "own.counter.ngu_van_motion", "per": 1},
             "do": [{"mod": {"L2": 3, "L1": 2}}]},
        ],
        counters=[{"id": "ngu_van_pulse", "cap": 3}, {"id": "ngu_van_motion", "cap": 14}],
    ),
    "Vital Sprout": _dao_eff(
        "ngu_van",
        "+12% linh lực regeneration.",
        [{"id": "eff:Vital Sprout", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Seasonal Nourishment": _world_eff(
        "ngu_van",
        "Gain +8% cultivation speed during seasonal shifts.",
        "cultivation",
    ),
    "Summer Fire Zenith": _dao_eff(
        "ngu_van",
        "At 5+ Cosmic Motion stacks, your elemental hits gain +18% stack potency and apply 1 Burn stack (once per 2 s).",
        [{"id": "eff:Summer Fire Zenith", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "own.counter.ngu_van_motion", "op": ">=", "value": 5}],
          "do": [{"mod": {"stack_more": 18, "for": 1}},
                 {"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]}],
    ),
    "Thermal Current": _dao_eff(
        "ngu_van",
        "+12% stack potency.",
        [{"id": "eff:Thermal Current", "on": "always", "do": [{"mod": {"stack_more": 12}}]}],
    ),
    "Sunlit Flare": _dao_eff(
        "ngu_van",
        "+10% attack.",
        [{"id": "eff:Sunlit Flare", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Central Earth Stabilization": _dao_eff(
        "ngu_van",
        "Each Cosmic Motion stack also grants +2% all resistance and +2% stack duration.",
        [{"id": "eff:Central Earth Stabilization", "on": "always",
          "scale": {"read": "own.counter.ngu_van_motion", "per": 1},
          "do": [{"mod": {"resist": 2, "stack_dur": 2}}]}],
    ),
    "Enduring Earth": _dao_eff(
        "ngu_van",
        "+10% all resistance.",
        [{"id": "eff:Enduring Earth", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Long Duration": _dao_eff(
        "ngu_van",
        "+12% stack duration.",
        [{"id": "eff:Long Duration", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Autumn Metal Edge": _dao_eff(
        "ngu_van",
        "Every 4th hit at 4+ Cosmic Motion stacks gains +22% resistance penetration and applies 1 Eroded stack for 4 s.",
        [
            {"id": "eff:Autumn Metal Edge cnt", "on": "hit_landed",
             "if": [{"read": "own.counter.ngu_van_motion", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "ngu_van_metal_cnt", "add": 1}}]},
            {"id": "eff:Autumn Metal Edge proc", "on": "hit_landed",
             "if": [{"read": "own.counter.ngu_van_metal_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "ngu_van_metal_cnt", "set": 0}},
                    {"mod": {"pen": 22, "for": 1}},
                    {"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "ngu_van_metal_cnt", "cap": 4}],
    ),
    "Sharp Autumn Wind": _dao_eff(
        "ngu_van",
        "+10% resistance penetration.",
        [{"id": "eff:Sharp Autumn Wind", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Tempered Metal": _dao_eff(
        "ngu_van",
        "+8% elemental affinity.",
        [{"id": "eff:Tempered Metal", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Winter Water Reservoir": _dao_eff(
        "ngu_van",
        "When Cosmic Motion reaches 10 stacks, restore 10% max linh lực and gain +20% elemental affinity for the rest of the fight (once per fight).",
        [{"id": "eff:Winter Water Reservoir", "on": "pulse", "limit": {"per_fight": 1},
          "if": [{"read": "own.counter.ngu_van_motion", "op": ">=", "value": 10}],
          "do": [{"gain_qi": {"pct": 10}}, {"mod": {"L2": 20}}]}],
    ),
    "Stored Essence": _dao_eff(
        "ngu_van",
        "+10% elemental affinity.",
        [{"id": "eff:Stored Essence", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Deep Current": _dao_eff(
        "ngu_van",
        "Your hits apply 1 Drowned stack for 3 s (once per 2 s).",
        [{"id": "eff:Deep Current", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 3}}]}],
    ),
    "Five Motions Mutual Generation": _dao_eff(
        "ngu_van",
        "Cosmic Motion stacks build twice as fast and each stack grants an extra +2% stack potency.",
        [
            {"id": "eff:Five Motions Mutual Generation gain", "on": "pulse",
             "if": [{"read": "own.counter.ngu_van_pulse", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "ngu_van_motion", "add": 1}}]},
            {"id": "eff:Five Motions Mutual Generation scale", "on": "always",
             "scale": {"read": "own.counter.ngu_van_motion", "per": 1},
             "do": [{"mod": {"stack_more": 2}}]},
        ],
        counters=[{"id": "ngu_van_motion", "cap": 14}],
    ),
    "Six Qi Seasonal Cycle": _dao_eff(
        "ngu_van",
        "At 6+ Cosmic Motion stacks, firing an art emits an elemental echo hit (c_trig 0.45, once per 1.5 s).",
        [{"id": "eff:Six Qi Seasonal Cycle", "on": "art_fired", "limit": {"cooldown": 1.5},
          "if": [{"read": "own.counter.ngu_van_motion", "op": ">=", "value": 6}],
          "do": [{"free_hit": {"c_trig": 0.45}}]}],
    ),
    "Endless Annual Flux": _dao_eff(
        "ngu_van",
        "Cosmic Motion cap increases to 14; above 10 stacks, gain +3% healing received and +3% resistance per extra stack.",
        [{"id": "eff:Endless Annual Flux", "on": "always",
          "if": [{"read": "own.counter.ngu_van_motion", "op": ">=", "value": 11}],
          "scale": {"read": "own.counter.ngu_van_motion", "per": 1},
          "do": [{"mod": {"heal_taken": 3, "resist": 3}}]}],
    ),

    # --- 249. tuong_so ---
    "Triad Precision Cadence": _dao_eff(
        "tuong_so",
        "Every 3rd hit you land cannot be evaded and gains +25% critical chance.",
        [
            {"id": "eff:Triad Precision Cadence cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tuong_so_triad", "add": 1}}]},
            {"id": "eff:Triad Precision Cadence proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tuong_so_triad", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tuong_so_triad", "set": 0}},
                    {"mod": {"acc": 100, "crit": 25, "for": 1}}]},
        ],
        counters=[{"id": "tuong_so_triad", "cap": 3}],
    ),
    "Fixed Count": _dao_eff(
        "tuong_so",
        "+12% accuracy.",
        [{"id": "eff:Fixed Count", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Three-Part Strike": _dao_eff(
        "tuong_so",
        "+6% critical chance.",
        [{"id": "eff:Three-Part Strike", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Four-Symbol Cost Refund": _dao_eff(
        "tuong_so",
        "Every 4th art you cast refunds 25% of its linh lực cost and grants +10% art speed for 3 s.",
        [
            {"id": "eff:Four-Symbol Cost Refund cnt", "on": "art_fired",
             "do": [{"counter": {"id": "tuong_so_four", "add": 1}}]},
            {"id": "eff:Four-Symbol Cost Refund proc", "on": "art_fired",
             "if": [{"read": "own.counter.tuong_so_four", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tuong_so_four", "set": 0}},
                    {"refund": {"pct": 25}},
                    {"mod": {"art_speed": 10, "for": 3}}]},
        ],
        counters=[{"id": "tuong_so_four", "cap": 4}],
    ),
    "Measured Expenditure": _dao_eff(
        "tuong_so",
        "-8% art linh lực cost.",
        [{"id": "eff:Measured Expenditure", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Four-Quarter Pool": _dao_eff(
        "tuong_so",
        "+8% max linh lực.",
        [{"id": "eff:Four-Quarter Pool", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Five-Count Critical Resonance": _dao_eff(
        "tuong_so",
        "Every 5th hit deals +30% critical damage and grants +15% armor penetration for that hit.",
        [
            {"id": "eff:Five-Count Critical Resonance cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tuong_so_five", "add": 1}}]},
            {"id": "eff:Five-Count Critical Resonance proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tuong_so_five", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tuong_so_five", "set": 0}},
                    {"mod": {"crit_mult": 30, "pen": 15, "for": 1}}]},
        ],
        counters=[{"id": "tuong_so_five", "cap": 5}],
    ),
    "Exact Measure": _dao_eff(
        "tuong_so",
        "+12% critical damage.",
        [{"id": "eff:Exact Measure", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Odd Cadence": _dao_eff(
        "tuong_so",
        "+8% art speed.",
        [{"id": "eff:Odd Cadence", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Nine-Palace Grand Calculation": _dao_eff(
        "tuong_so",
        "Each art fired increments Nine-Palace Count (cap 9); at 9, the next art costs 40% less linh lực, is a guaranteed crit, and resets the count.",
        [
            {"id": "eff:Nine-Palace Grand Calculation cnt", "on": "art_fired",
             "do": [{"counter": {"id": "tuong_so_nine", "add": 1}}]},
            {"id": "eff:Nine-Palace Grand Calculation proc", "on": "art_fired",
             "if": [{"read": "own.counter.tuong_so_nine", "op": ">=", "value": 9}],
             "do": [{"counter": {"id": "tuong_so_nine", "set": 0}},
                    {"mod": {"cost_red": 0.40, "sure_crit": 1, "for": 1}}]},
        ],
        counters=[{"id": "tuong_so_nine", "cap": 9}],
    ),
    "Lo-Shu Step": _dao_eff(
        "tuong_so",
        "+10% accuracy.",
        [{"id": "eff:Lo-Shu Step", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Nine Breaths": _dao_eff(
        "tuong_so",
        "Critical hits restore 1.5% max linh lực (once per 1 s).",
        [{"id": "eff:Nine Breaths", "on": "crit", "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"pct": 1.5}}]}],
    ),
    "River-Chart Foresight": _dao_eff(
        "tuong_so",
        "At fight start, lock in Foresight for 6 s (+25% accuracy and +15% critical chance) and gain 3 Nine-Palace Count stacks.",
        [
            {"id": "eff:River-Chart Foresight trig", "on": "fight_start",
             "do": [{"mod": {"acc": 25, "crit": 15, "for": 6}},
                    {"counter": {"id": "tuong_so_nine", "add": 3}}]},
        ],
        counters=[{"id": "tuong_so_nine", "cap": 9}],
    ),
    "Auspicious Omen": _world_eff(
        "tuong_so",
        "+12% encounter fortune on world expeditions.",
        "world_events",
    ),
    "Fine Reckoning": _dao_eff(
        "tuong_so",
        "+8% critical chance.",
        [{"id": "eff:Fine Reckoning", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Number of the Great Expansion": _dao_eff(
        "tuong_so",
        "Nine-Palace Grand Calculation triggers at 7 counts instead of 9 and also fires a free precision bolt (c_trig 0.45).",
        [{"id": "eff:Number of the Great Expansion", "on": "art_fired",
          "if": [{"read": "own.counter.tuong_so_nine", "op": ">=", "value": 7}],
          "do": [{"counter": {"id": "tuong_so_nine", "set": 0}},
                 {"mod": {"cost_red": 0.40, "sure_crit": 1, "for": 1}},
                 {"free_hit": {"c_trig": 0.45}}]}],
        counters=[{"id": "tuong_so_nine", "cap": 9}],
    ),
    "Three Extremes Converge": _dao_eff(
        "tuong_so",
        "Every 3rd hit and every 4th art also refund 10% of your last art's linh lực cost and apply 1 Off-Guard stack for 3 s.",
        [{"id": "eff:Three Extremes Converge", "on": "hit_landed",
          "if": [{"read": "own.counter.tuong_so_triad", "op": "==", "value": 0}],
          "do": [{"refund": {"pct": 10}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Foreseen Inevitable Strike": _dao_eff(
        "tuong_so",
        "Your hits ignore 30% of enemy evade and your guaranteed critical hits deal +25% more damage.",
        [{"id": "eff:Foreseen Inevitable Strike", "on": "hit_landed",
          "do": [{"mod": {"acc": 30, "dmg_more": 15, "for": 1}}]}],
    ),

    # --- 250. tinh_tu ---
    "Orbiting Starlight": _dao_eff(
        "tinh_tu",
        "Every 2 s in combat, gain 1 Starlight stack (cap 8); at 4+ stacks, firing an art releases a celestial bolt (c_trig 0.40, consumes 2 stacks).",
        [
            {"id": "eff:Orbiting Starlight tick", "on": "pulse",
             "do": [{"counter": {"id": "tinh_tu_pulse", "add": 1}}]},
            {"id": "eff:Orbiting Starlight gain", "on": "pulse",
             "if": [{"read": "own.counter.tinh_tu_pulse", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "tinh_tu_pulse", "set": 0}},
                    {"counter": {"id": "tinh_tu_star", "add": 1}}]},
            {"id": "eff:Orbiting Starlight bolt", "on": "art_fired",
             "if": [{"read": "own.counter.tinh_tu_star", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tinh_tu_star", "add": -2}},
                    {"free_hit": {"c_trig": 0.40}}]},
        ],
        counters=[{"id": "tinh_tu_pulse", "cap": 2}, {"id": "tinh_tu_star", "cap": 12}],
    ),
    "Starlight Sheen": _dao_eff(
        "tinh_tu",
        "+10% attack.",
        [{"id": "eff:Starlight Sheen", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Astral Reservoir": _dao_eff(
        "tinh_tu",
        "+8% max linh lực.",
        [{"id": "eff:Astral Reservoir", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Seven Azure Mansions": _dao_eff(
        "tinh_tu",
        "Each art fired grants 1 Starlight stack and +8% art speed for 3 s (once per 1.5 s).",
        [
            {"id": "eff:Seven Azure Mansions trig", "on": "art_fired", "limit": {"cooldown": 1.5},
             "do": [{"counter": {"id": "tinh_tu_star", "add": 1}},
                    {"mod": {"art_speed": 8, "for": 3}}]},
        ],
        counters=[{"id": "tinh_tu_star", "cap": 12}],
    ),
    "Eastern Star": _dao_eff(
        "tinh_tu",
        "+8% art speed.",
        [{"id": "eff:Eastern Star", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Azure Ray": _dao_eff(
        "tinh_tu",
        "+10% elemental affinity.",
        [{"id": "eff:Azure Ray", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Seven White Tiger Mansions": _dao_eff(
        "tinh_tu",
        "Your critical hits deal +18% critical damage and grant 1 Starlight stack (once per 1.2 s).",
        [{"id": "eff:Seven White Tiger Mansions", "on": "crit", "limit": {"cooldown": 1.2},
          "do": [{"mod": {"crit_mult": 18, "for": 1}},
                 {"counter": {"id": "tinh_tu_star", "add": 1}}]}],
        counters=[{"id": "tinh_tu_star", "cap": 12}],
    ),
    "Western Star": _dao_eff(
        "tinh_tu",
        "+6% critical chance.",
        [{"id": "eff:Western Star", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Piercing Ray": _dao_eff(
        "tinh_tu",
        "+12% critical damage.",
        [{"id": "eff:Piercing Ray", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Seven Vermilion Mansions": _dao_eff(
        "tinh_tu",
        "Your celestial bolts and crits apply 1 Burn stack for 4 s and deal +15% more damage against Burning foes.",
        [
            {"id": "eff:Seven Vermilion Mansions apply", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Seven Vermilion Mansions bonus", "on": "hit_landed",
             "if": [{"read": "foe.status.heat_haze", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15, "for": 1}}]},
        ],
    ),
    "Southern Star": _dao_eff(
        "tinh_tu",
        "+10% accuracy.",
        [{"id": "eff:Southern Star", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Stargazing": _dao_eff(
        "tinh_tu",
        "+8% thần thức.",
        [{"id": "eff:Stargazing", "on": "always", "do": [{"mod": {"L4": 8}}]}],
    ),
    "Seven Black Tortoise Mansions": _dao_eff(
        "tinh_tu",
        "When Starlight reaches 6+ stacks, gain a 5% max health ward shield and +12% all resistance for 4 s (once per 5 s).",
        [
            {"id": "eff:Seven Black Tortoise Mansions trig", "on": "pulse", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.counter.tinh_tu_star", "op": ">=", "value": 6}],
             "do": [{"shield": {"pct": 5, "dur": 4}},
                    {"mod": {"resist": 12, "for": 4}}]},
        ],
    ),
    "Northern Star": _dao_eff(
        "tinh_tu",
        "Start combat with 3 Starlight stacks.",
        [{"id": "eff:Northern Star", "on": "fight_start",
          "do": [{"counter": {"id": "tinh_tu_star", "add": 3}}]}],
        counters=[{"id": "tinh_tu_star", "cap": 12}],
    ),
    "Quiet Starlight": _world_eff(
        "tinh_tu",
        "Gain +10% breakthrough insight when meditating under night skies.",
        "breakthrough",
    ),
    "Twenty-Eight Lunar Mansions": _dao_eff(
        "tinh_tu",
        "Orbiting Starlight stacks cap at 12; each active Starlight stack grants +2.5% attack and +2% critical chance.",
        [{"id": "eff:Twenty-Eight Lunar Mansions", "on": "always",
          "scale": {"read": "own.counter.tinh_tu_star", "per": 1},
          "do": [{"mod": {"L1": 2.5, "crit": 2}}]}],
    ),
    "Meteor Fall from the Firmament": _dao_eff(
        "tinh_tu",
        "At 8+ Starlight stacks, your next art unleashes a 3-bolt meteor salvo (c_trig 0.35 each) and consumes 4 stacks.",
        [{"id": "eff:Meteor Fall from the Firmament", "on": "art_fired",
          "if": [{"read": "own.counter.tinh_tu_star", "op": ">=", "value": 8}],
          "do": [{"counter": {"id": "tinh_tu_star", "add": -4}},
                 {"free_hit": {"c_trig": 0.35}},
                 {"free_hit": {"c_trig": 0.35}},
                 {"free_hit": {"c_trig": 0.35}}]}],
        counters=[{"id": "tinh_tu_star", "cap": 12}],
    ),
    "Northern Dipper Life-Star": _dao_eff(
        "tinh_tu",
        "Once per fight, on fatal damage while holding 4+ Starlight stacks, refuse defeat at 15% health and consume all Starlight.",
        [{"id": "eff:Northern Dipper Life-Star", "on": "down", "limit": {"per_fight": 1},
          "if": [{"read": "own.counter.tinh_tu_star", "op": ">=", "value": 4}],
          "do": [{"counter": {"id": "tinh_tu_star", "set": 0}},
                 {"refuse_down": {"hp_pct": 15}}]}],
        counters=[{"id": "tinh_tu_star", "cap": 12}],
    ),

    # --- 251. am_tinh ---
    "Nine Springs Soul Chill": _dao_eff(
        "am_tinh",
        "Your hits apply 1 Slackened Soul stack for 4 s and deal +15% soul pressure against foes with 2+ debuffs (once per 1.5 s).",
        [
            {"id": "eff:Nine Springs Soul Chill apply", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "slackened_soul", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Nine Springs Soul Chill bonus", "on": "hit_landed",
             "if": [{"read": "foe.status.slackened_soul", "op": ">=", "value": 2}],
             "do": [{"mod": {"dmg_more": 15, "for": 1}}]},
        ],
    ),
    "Cold Spring": _dao_eff(
        "am_tinh",
        "+10% soul attack.",
        [{"id": "eff:Cold Spring", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Abyssal Seep": _dao_eff(
        "am_tinh",
        "+10% resistance penetration.",
        [{"id": "eff:Abyssal Seep", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Abyssal Hush Seal": _dao_eff(
        "am_tinh",
        "When hit by a foe's art, apply 1 Silence stack for 2 s and dampen incoming damage by 10% (once per 3.5 s).",
        [
            {"id": "eff:Abyssal Hush Seal trig", "on": "foe_art_fired", "limit": {"cooldown": 3.5},
             "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}},
                    {"mod": {"dampen_taken": 10, "for": 2}}]},
        ],
    ),
    "Hushed Breath": _dao_eff(
        "am_tinh",
        "+12% debuff duration.",
        [{"id": "eff:Hushed Breath", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Silent Guard": _dao_eff(
        "am_tinh",
        "+10% defense.",
        [{"id": "eff:Silent Guard", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Oblivion Soul Drain": _dao_eff(
        "am_tinh",
        "Every 3rd hit against a foe with Slackened Soul drains 3% of their max linh lực and restores 2% of your max linh lực.",
        [
            {"id": "eff:Oblivion Soul Drain cnt", "on": "hit_landed",
             "if": [{"read": "foe.status.slackened_soul", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "am_tinh_drain_cnt", "add": 1}}]},
            {"id": "eff:Oblivion Soul Drain proc", "on": "hit_landed",
             "if": [{"read": "own.counter.am_tinh_drain_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "am_tinh_drain_cnt", "set": 0}},
                    {"burn_qi": {"target": "foe", "pct": 3}},
                    {"gain_qi": {"pct": 2}}]},
        ],
        counters=[{"id": "am_tinh_drain_cnt", "cap": 3}],
    ),
    "Icy Water": _dao_eff(
        "am_tinh",
        "Your hits reduce foe soul resistance by 8% for 3 s.",
        [{"id": "eff:Icy Water", "on": "hit_landed",
          "do": [{"mod": {"foe_soul_res": -8, "for": 1}}]}],
    ),
    "Anchored Soul": _dao_eff(
        "am_tinh",
        "+12% heart demon resistance.",
        [{"id": "eff:Anchored Soul", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Nether Prison Backlash": _dao_eff(
        "am_tinh",
        "Every time an enemy hits you, they gain 1 Reckless stack (cap 5); at 5 stacks, consume them to deal return soul damage and apply Afraid for 2 s.",
        [
            {"id": "eff:Nether Prison Backlash cnt", "on": "was_hit",
             "do": [{"counter": {"id": "am_tinh_reckless", "add": 1}}]},
            {"id": "eff:Nether Prison Backlash proc", "on": "was_hit",
             "if": [{"read": "own.counter.am_tinh_reckless", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "am_tinh_reckless", "set": 0}},
                    {"return_damage": {"pct": 30}},
                    {"status": {"target": "foe", "id": "afraid", "stacks": 1, "dur": 2}}]},
        ],
        counters=[{"id": "am_tinh_reckless", "cap": 5}],
    ),
    "Prison Lock": _dao_eff(
        "am_tinh",
        "When hit, apply 1 Weighed stack for 3 s (once per 2 s).",
        [{"id": "eff:Prison Lock", "on": "was_hit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 3}}]}],
    ),
    "Cold Nether Mail": _dao_eff(
        "am_tinh",
        "+10% soul resistance.",
        [{"id": "eff:Cold Nether Mail", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Silent Abyssal Veil": _dao_eff(
        "am_tinh",
        "When you evade an attack, apply 1 Veiled stack on yourself and 1 Fogged stack on the foe for 3 s (once per 2 s).",
        [{"id": "eff:Silent Abyssal Veil", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]}],
    ),
    "Shadow Step": _dao_eff(
        "am_tinh",
        "+6% evade.",
        [{"id": "eff:Shadow Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Night Stalker": _world_eff(
        "am_tinh",
        "+12% stealth during night exploration.",
        "travel",
    ),
    "Nine Abysses Submersion": _dao_eff(
        "am_tinh",
        "Against foes with 3+ debuff stacks, your soul pressure deals +28% more damage and ignores 25% soul resistance.",
        [{"id": "eff:Nine Abysses Submersion", "on": "hit_landed",
          "if": [{"read": "foe.status.slackened_soul", "op": ">=", "value": 3}],
          "do": [{"mod": {"dmg_more": 28, "foe_soul_res": -25, "for": 1}}]}],
    ),
    "Yellow Springs Backlash": _dao_eff(
        "am_tinh",
        "Nether Prison Backlash triggers at 3 Reckless stacks instead of 5 and strips 1 buff stack from the attacker.",
        [{"id": "eff:Yellow Springs Backlash", "on": "was_hit",
          "if": [{"read": "own.counter.am_tinh_reckless", "op": ">=", "value": 3}],
          "do": [{"counter": {"id": "am_tinh_reckless", "set": 0}},
                 {"return_damage": {"pct": 30}},
                 {"strip": {"target": "foe", "count": 1}}]}],
        counters=[{"id": "am_tinh_reckless", "cap": 5}],
    ),
    "Soundless Return to the Void": _dao_eff(
        "am_tinh",
        "At combat start and on evading, gain 2 s of stealth-like Veiled (-15% incoming hit accuracy) and +15% soul attack.",
        [{"id": "eff:Soundless Return to the Void", "on": "fight_start",
          "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2}},
                 {"mod": {"x_soul": 15}}]}],
    ),

    # --- 252. cuu_tieu ---
    "Azure Cloud Ascent": _dao_eff(
        "cuu_tieu",
        "Each evade or art fired grants 1 Sky Height stack (cap 6, +3% evade and +3% attack per stack).",
        [
            {"id": "eff:Azure Cloud Ascent ev", "on": "evaded",
             "do": [{"counter": {"id": "cuu_tieu_sky", "add": 1}}]},
            {"id": "eff:Azure Cloud Ascent art", "on": "art_fired",
             "do": [{"counter": {"id": "cuu_tieu_sky", "add": 1}}]},
            {"id": "eff:Azure Cloud Ascent scale", "on": "always",
             "scale": {"read": "own.counter.cuu_tieu_sky", "per": 1},
             "do": [{"mod": {"evade": 3, "L1": 3}}]},
        ],
        counters=[{"id": "cuu_tieu_sky", "cap": 9}],
    ),
    "Weightless Cloud": _dao_eff(
        "cuu_tieu",
        "+6% evade.",
        [{"id": "eff:Weightless Cloud", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Cloud Trail": _dao_eff(
        "cuu_tieu",
        "+12% escape chance.",
        [{"id": "eff:Cloud Trail", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Celestial Gale Dash": _dao_eff(
        "cuu_tieu",
        "At 3+ Sky Height stacks, gain +15% basic attack speed and +12% art speed.",
        [{"id": "eff:Celestial Gale Dash", "on": "always",
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 3}],
          "do": [{"mod": {"basic_speed": 15, "art_speed": 12}}]}],
    ),
    "Gale Velocity": _dao_eff(
        "cuu_tieu",
        "+10% basic attack speed.",
        [{"id": "eff:Gale Velocity", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Sky Horizon": _world_eff(
        "cuu_tieu",
        "+12% travel speed on the world map.",
        "travel",
    ),
    "Empyrean Thunder Plunge": _dao_eff(
        "cuu_tieu",
        "At 6 Sky Height stacks, your next hit consumes all stacks to deal +35% damage, +20% pierce, and apply 1 Paralytic stack for 2.5 s.",
        [{"id": "eff:Empyrean Thunder Plunge", "on": "hit_landed",
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 6}],
          "do": [{"counter": {"id": "cuu_tieu_sky", "set": 0}},
                 {"mod": {"dmg_more": 35, "pierce": 20, "for": 1}},
                 {"status": {"target": "foe", "id": "paralytic", "stacks": 1, "dur": 2.5}}]}],
        counters=[{"id": "cuu_tieu_sky", "cap": 9}],
    ),
    "Thunder Peal": _dao_eff(
        "cuu_tieu",
        "+10% attack.",
        [{"id": "eff:Thunder Peal", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Cloud-Piercer": _dao_eff(
        "cuu_tieu",
        "+10% pierce.",
        [{"id": "eff:Cloud-Piercer", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Sky-Treading Counter": _dao_eff(
        "cuu_tieu",
        "When you evade an attack while holding 2+ Sky Height stacks, immediately launch a plunging counter hit (c_trig 0.45, once per 1.2 s).",
        [{"id": "eff:Sky-Treading Counter", "on": "evaded", "limit": {"cooldown": 1.2},
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 2}],
          "do": [{"free_hit": {"c_trig": 0.45}}]}],
    ),
    "Step on Air": _dao_eff(
        "cuu_tieu",
        "+8% art speed.",
        [{"id": "eff:Step on Air", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Ride the Updraft": _dao_eff(
        "cuu_tieu",
        "Start combat with 2 Sky Height stacks.",
        [{"id": "eff:Ride the Updraft", "on": "fight_start",
          "do": [{"counter": {"id": "cuu_tieu_sky", "add": 2}}]}],
        counters=[{"id": "cuu_tieu_sky", "cap": 9}],
    ),
    "Ascendant Sky-Dive": _dao_eff(
        "cuu_tieu",
        "Your plunging hits and arts fired at 4+ Sky Height stacks deal +22% critical damage and ignore 20% of enemy block.",
        [{"id": "eff:Ascendant Sky-Dive", "on": "hit_landed",
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 4}],
          "do": [{"mod": {"crit_mult": 22, "ignore_block": 20, "for": 1}}]}],
    ),
    "Plunge Force": _dao_eff(
        "cuu_tieu",
        "+12% critical damage.",
        [{"id": "eff:Plunge Force", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Wind-Break": _dao_eff(
        "cuu_tieu",
        "Hits against Paralytic foes deal +10% damage.",
        [{"id": "eff:Wind-Break", "on": "hit_landed",
          "if": [{"read": "foe.status.paralytic", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 10, "for": 1}}]}],
    ),
    "Treading the Nine Empyreans": _dao_eff(
        "cuu_tieu",
        "Sky Height cap rises to 9; while at 5+ stacks, gain +15% evade and enemies suffer -15% accuracy against you.",
        [{"id": "eff:Treading the Nine Empyreans", "on": "always",
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 5}],
          "do": [{"mod": {"evade": 15}}]}],
    ),
    "Falling Sky-Thunder Dive": _dao_eff(
        "cuu_tieu",
        "Empyrean Thunder Plunge no longer consumes all stacks—it consumes only 3 stacks and fires an extra thunder shockwave (c_trig 0.40).",
        [{"id": "eff:Falling Sky-Thunder Dive", "on": "hit_landed",
          "if": [{"read": "own.counter.cuu_tieu_sky", "op": ">=", "value": 6}],
          "do": [{"counter": {"id": "cuu_tieu_sky", "add": 3}},
                 {"free_hit": {"c_trig": 0.40}}]}],
        counters=[{"id": "cuu_tieu_sky", "cap": 9}],
    ),
    "Ten-Thousand-Li Wind Rider": _dao_eff(
        "cuu_tieu",
        "During the first 5 s of combat, gain +25% opening speed and +18% evade, and every evade grants 2 Sky Height stacks.",
        [
            {"id": "eff:Ten-Thousand-Li Wind Rider open", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 25, "evade": 18, "for": 5}}]},
            {"id": "eff:Ten-Thousand-Li Wind Rider ev", "on": "evaded",
             "do": [{"counter": {"id": "cuu_tieu_sky", "add": 1}}]},
        ],
        counters=[{"id": "cuu_tieu_sky", "cap": 9}],
    ),

    # --- 253. thai_cuc ---
    "Yielding Force Absorption": _dao_eff(
        "thai_cuc",
        "When you block or evade a hit, gain 1 Taiji Momentum stack (cap 6) and dampen the next incoming hit by 10% (once per 1 s).",
        [
            {"id": "eff:Yielding Force Absorption blk", "on": "blocked", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "thai_cuc_mom", "add": 1}},
                    {"mod": {"dampen_taken": 10, "for": 2}}]},
            {"id": "eff:Yielding Force Absorption ev", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "thai_cuc_mom", "add": 1}},
                    {"mod": {"dampen_taken": 10, "for": 2}}]},
        ],
        counters=[{"id": "thai_cuc_mom", "cap": 10}],
    ),
    "Soft Step": _dao_eff(
        "thai_cuc",
        "+6% evade.",
        [{"id": "eff:Soft Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Gentle Deflection": _dao_eff(
        "thai_cuc",
        "+10% ward efficiency.",
        [{"id": "eff:Gentle Deflection", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Hard-Force Counter": _dao_eff(
        "thai_cuc",
        "When you hold 4+ Taiji Momentum stacks, your next hit consumes 3 stacks to deal +30% damage and apply 1 Off-Guard stack for 3 s.",
        [{"id": "eff:Hard-Force Counter", "on": "hit_landed",
          "if": [{"read": "own.counter.thai_cuc_mom", "op": ">=", "value": 4}],
          "do": [{"counter": {"id": "thai_cuc_mom", "add": -3}},
                 {"mod": {"dmg_more": 30, "for": 1}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
        counters=[{"id": "thai_cuc_mom", "cap": 10}],
    ),
    "Coiled Force": _dao_eff(
        "thai_cuc",
        "+10% attack.",
        [{"id": "eff:Coiled Force", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Firm Palm": _dao_eff(
        "thai_cuc",
        "+12% block rating.",
        [{"id": "eff:Firm Palm", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Ceaseless Circular Parry": _dao_eff(
        "thai_cuc",
        "When you block an attack, restore 2% max health and gain +10% block rating for 3 s (once per 1.8 s).",
        [
            {"id": "eff:Ceaseless Circular Parry trig", "on": "blocked", "limit": {"cooldown": 1.8},
             "do": [{"heal": {"pct": 2}},
                    {"mod": {"block": 10, "for": 3}}]},
        ],
    ),
    "Rounded Guard": _dao_eff(
        "thai_cuc",
        "+10% body shield.",
        [{"id": "eff:Rounded Guard", "on": "always", "do": [{"mod": {"shield_hold": 10}}]}],
    ),
    "Unshaken Center": _dao_eff(
        "thai_cuc",
        "+10% all resistance.",
        [{"id": "eff:Unshaken Center", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Redirect Borrowed Force": _dao_eff(
        "thai_cuc",
        "When hit by a heavy attack or foe art, reflect 25% of the damage back and gain 2 Taiji Momentum stacks (once per 1.5 s).",
        [{"id": "eff:Redirect Borrowed Force", "on": "foe_art_fired", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"pct": 25}},
                 {"counter": {"id": "thai_cuc_mom", "add": 2}}]}],
        counters=[{"id": "thai_cuc_mom", "cap": 10}],
    ),
    "Deflect Aside": _dao_eff(
        "thai_cuc",
        "Gain +10% return damage on blocked hits.",
        [{"id": "eff:Deflect Aside", "on": "blocked",
          "do": [{"return_damage": {"pct": 10}}]}],
    ),
    "Yielding Step": _dao_eff(
        "thai_cuc",
        "+10% defense.",
        [{"id": "eff:Yielding Step", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Limitless Center Recovery": _dao_eff(
        "thai_cuc",
        "Every 5 pulses, if you hold at least 2 Taiji Momentum stacks, cleanse 1 debuff and gain a 4% max health shield.",
        [
            {"id": "eff:Limitless Center Recovery cnt", "on": "pulse",
             "do": [{"counter": {"id": "thai_cuc_pulse", "add": 1}}]},
            {"id": "eff:Limitless Center Recovery proc", "on": "pulse",
             "if": [{"read": "own.counter.thai_cuc_pulse", "op": ">=", "value": 5},
                    {"read": "own.counter.thai_cuc_mom", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "thai_cuc_pulse", "set": 0}},
                    {"cleanse": {"target": "own", "count": 1}},
                    {"shield": {"pct": 4, "dur": 4}}]},
        ],
        counters=[{"id": "thai_cuc_pulse", "cap": 5}],
    ),
    "Taiji Still Mind": _dao_eff(
        "thai_cuc",
        "+8% status resistance.",
        [{"id": "eff:Taiji Still Mind", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Balanced Practice": _world_eff(
        "thai_cuc",
        "+10% seclusion recovery efficiency.",
        "seclusion",
    ),
    "Yin-Yang Mutual Aid": _dao_eff(
        "thai_cuc",
        "Every block grants +12% evade for 3 s, and every evade grants +15% block rating for 3 s.",
        [
            {"id": "eff:Yin-Yang Mutual Aid blk", "on": "blocked",
             "do": [{"mod": {"evade": 12, "for": 3}}]},
            {"id": "eff:Yin-Yang Mutual Aid ev", "on": "evaded",
             "do": [{"mod": {"block": 15, "for": 3}}]},
        ],
    ),
    "Four Taels Move a Thousand Catties": _dao_eff(
        "thai_cuc",
        "When you block or evade a foe's art, immediately fire a free counter strike (c_trig 0.55) and apply Sundered for 3 s (once per 2 s).",
        [{"id": "eff:Four Taels Move a Thousand Catties", "on": "blocked", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c_trig": 0.55}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]}],
    ),
    "Supreme Ultimate Harmony": _dao_eff(
        "thai_cuc",
        "Taiji Momentum stacks cap at 10; each stack grants +2% defense and +2% attack, and Hard-Force Counter deals +45% damage.",
        [{"id": "eff:Supreme Ultimate Harmony", "on": "always",
          "scale": {"read": "own.counter.thai_cuc_mom", "per": 1},
          "do": [{"mod": {"L5": 2, "L1": 2}}]}],
    ),

    # --- 254. vinh_hang ---
    "Imperishable Golden Frame": _dao_eff(
        "vinh_hang",
        "Gain +20% timer resistance and +12% max health; incoming hits cannot exceed 25% of your max health in a single blow.",
        [{"id": "eff:Imperishable Golden Frame", "on": "always",
          "do": [{"mod": {"timer_resist": 20, "max_hit_hp_share": 25}}]}],
    ),
    "Resist the Years": _dao_eff(
        "vinh_hang",
        "+15% timer resistance.",
        [{"id": "eff:Resist the Years", "on": "always", "do": [{"mod": {"timer_resist": 15}}]}],
    ),
    "Longevity Root": _dao_eff(
        "vinh_hang",
        "+10% max health.",
        [{"id": "eff:Longevity Root", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Unquenchable Life-Spark": _dao_eff(
        "vinh_hang",
        "While below 50% health, your health regeneration is doubled and you gain +18% healing received.",
        [{"id": "eff:Unquenchable Life-Spark", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.50}],
          "do": [{"mod": {"hregen_inc": 100, "heal_taken": 18}}]}],
    ),
    "Vital Pulse": _dao_eff(
        "vinh_hang",
        "+15% health regeneration.",
        [{"id": "eff:Vital Pulse", "on": "always", "do": [{"mod": {"hregen": 15}}]}],
    ),
    "Ever-Nourished Vessel": _dao_eff(
        "vinh_hang",
        "+12% healing received.",
        [{"id": "eff:Ever-Nourished Vessel", "on": "always", "do": [{"mod": {"heal_taken": 12}}]}],
    ),
    "Timeless Unchanging Poise": _dao_eff(
        "vinh_hang",
        "Every 6 pulses, cleanse 1 debuff stack and gain +10% status resistance and +8% all resistance for 4 s.",
        [
            {"id": "eff:Timeless Unchanging Poise cnt", "on": "pulse",
             "do": [{"counter": {"id": "vinh_hang_poise", "add": 1}}]},
            {"id": "eff:Timeless Unchanging Poise proc", "on": "pulse",
             "if": [{"read": "own.counter.vinh_hang_poise", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "vinh_hang_poise", "set": 0}},
                    {"cleanse": {"target": "own", "count": 1}},
                    {"mod": {"status_resist": 10, "resist": 8, "for": 4}}]},
        ],
        counters=[{"id": "vinh_hang_poise", "cap": 6}],
    ),
    "Steadfast Nature": _dao_eff(
        "vinh_hang",
        "+12% status resistance.",
        [{"id": "eff:Steadfast Nature", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Untouched by Decay": _dao_eff(
        "vinh_hang",
        "+10% all resistance.",
        [{"id": "eff:Untouched by Decay", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Ages of Endurance": _dao_eff(
        "vinh_hang",
        "Every 4 s in combat, gain 1 Eternity stack (cap 12, +3% defense, +2% all resistance, and +2% attack per stack).",
        [
            {"id": "eff:Ages of Endurance cnt", "on": "pulse",
             "do": [{"counter": {"id": "vinh_hang_pulse", "add": 1}}]},
            {"id": "eff:Ages of Endurance gain", "on": "pulse",
             "if": [{"read": "own.counter.vinh_hang_pulse", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "vinh_hang_pulse", "set": 0}},
                    {"counter": {"id": "vinh_hang_eternity", "add": 1}}]},
            {"id": "eff:Ages of Endurance scale", "on": "always",
             "scale": {"read": "own.counter.vinh_hang_eternity", "per": 1},
             "do": [{"mod": {"L5": 3, "resist": 2, "L1": 2}}]},
        ],
        counters=[{"id": "vinh_hang_pulse", "cap": 4}, {"id": "vinh_hang_eternity", "cap": 12}],
    ),
    "Endure": _dao_eff(
        "vinh_hang",
        "+10% defense.",
        [{"id": "eff:Endure", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Tireless": _dao_eff(
        "vinh_hang",
        "Your shields decay 20% slower.",
        [{"id": "eff:Tireless", "on": "always", "do": [{"mod": {"shield_no_wear": 1}}]}],
    ),
    "Boundless Heavenly Lifespan": _dao_eff(
        "vinh_hang",
        "Once per fight, when taking fatal damage, refuse defeat at 20% health and gain a 10% max health shield for 4 s.",
        [{"id": "eff:Boundless Heavenly Lifespan", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"hp_pct": 20}},
                 {"shield": {"pct": 10, "dur": 4}}]}],
    ),
    "Ageless Span": _world_eff(
        "vinh_hang",
        "+12% lifespan.",
        "lifespan",
    ),
    "Ancient Tree Root": _world_eff(
        "vinh_hang",
        "+12% lifespan preservation during breakthroughs.",
        "breakthrough",
    ),
    "Eternal and Imperishable": _dao_eff(
        "vinh_hang",
        "All Eternity stacks also grant +2% health regeneration and +1.5% timer resistance per stack; debuffs on you expire 20% faster.",
        [{"id": "eff:Eternal and Imperishable", "on": "always",
          "scale": {"read": "own.counter.vinh_hang_eternity", "per": 1},
          "do": [{"mod": {"hregen": 2, "timer_resist": 1.5, "status_dur": -20}}]}],
    ),
    "Untouched by the Ages": _dao_eff(
        "vinh_hang",
        "At 8+ Eternity stacks, become immune to Slowed Time and Eroded, and deal +22% more damage in prolonged fights.",
        [{"id": "eff:Untouched by the Ages", "on": "always",
          "if": [{"read": "own.counter.vinh_hang_eternity", "op": ">=", "value": 8}],
          "do": [{"mod": {"status_immune": ["slowed_time", "eroded"], "dmg_more": 22}}]}],
    ),
    "Co-Eternal with Heaven and Earth": _dao_eff(
        "vinh_hang",
        "Boundless Heavenly Lifespan can trigger a second time if you hold 10+ Eternity stacks (restoring 12% health and consuming 6 stacks).",
        [{"id": "eff:Co-Eternal with Heaven and Earth", "on": "down", "limit": {"per_fight": 1},
          "if": [{"read": "own.counter.vinh_hang_eternity", "op": ">=", "value": 10}],
          "do": [{"counter": {"id": "vinh_hang_eternity", "add": -6}},
                 {"refuse_down": {"hp_pct": 12}}]}],
        counters=[{"id": "vinh_hang_eternity", "cap": 12}],
    ),
}


# ----------------------------------------------------------------------
# L10N
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "bat_quai": {
        "name": "Bát Quái Đạo",
        "title": "Tiên Thiên Bát Quái",
        "gloss": "Đạo của Bát Quái",
        "summary": "Bánh xe bát quái xoay chuyển luân phiên giữa công kích, né tránh, hộ tráo và phản kích.",
    },
    "ngu_van": {
        "name": "Ngũ Vận Đạo",
        "title": "Ngũ Vận Lục Khí",
        "gloss": "Đạo của Ngũ Vận",
        "summary": "Khí vận bốn mùa chuyển hóa không ngừng, càng đánh lâu nguyên tố thân hòa càng tăng mạnh.",
    },
    "tuong_so": {
        "name": "Tượng Số Đạo",
        "title": "Hà Lạc Diễn Số",
        "gloss": "Đạo của Tượng Số",
        "summary": "Nhịp xuất chiêu theo quẻ số cát tường giúp hoàn trả linh lực và chuẩn xác tuyệt đối.",
    },
    "tinh_tu": {
        "name": "Tinh Tú Đạo",
        "title": "Chu Thiên Tinh Tú",
        "gloss": "Đạo của Tinh Tú",
        "summary": "Tích tụ tầng tinh quang xoay quanh thân, định kỳ giáng xuống những tia tinh lôi uy lực.",
    },
    "am_tinh": {
        "name": "U Minh Đạo",
        "title": "Cửu Tuyền U Minh",
        "gloss": "Đạo của U Minh",
        "summary": "Hàn khí chín suối tĩnh mịch khuếch đại áp lực hồn phách lên những kẻ tấn công liều lĩnh.",
    },
    "cuu_tieu": {
        "name": "Cửu Tiêu Đạo",
        "title": "Cửu Tiêu Lăng Phong",
        "gloss": "Đạo của Cửu Tiêu",
        "summary": "Bay cao tận chín tầng mây để tăng né tránh rồi giáng xuống những đòn lôi kích sấm sét.",
    },
    "thai_cuc": {
        "name": "Thái Cực Đạo",
        "title": "Thái Cực Viên Chuyển",
        "gloss": "Đạo của Thái Cực",
        "summary": "Vận kình cương nhu viên chuyển, hóa giải đòn nặng của địch thành thế phản kích.",
    },
    "vinh_hang": {
        "name": "Vĩnh Hằng Đạo",
        "title": "Thiên Địa Đồng Thọ",
        "gloss": "Đạo của Vĩnh Hằng",
        "summary": "Pháp tắc bất hủ kháng lại thời gian và suy tàn, càng giao chiến lâu dài càng bất khả xâm phạm.",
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
    # bat_quai
    "Heaven-Trigram Cleave": {"name": "Càn Thiên Trảm", "summary": "Mỗi pháp quyết thứ 4 dẫn động quẻ Càn, gây thêm 24% sát thương và tăng 12% xuyên giáp."},
    "Yang Heaven Force": {"name": "Càn Dương Lực", "summary": "Tăng 10% công kích."},
    "Clear Lake Intent": {"name": "Trạch Minh Ý", "summary": "Tăng 10% nguyên tố thân hòa."},
    "Thunder-Fire Trigram Surge": {"name": "Ly Chấn Kinh Lôi", "summary": "Khi bạo kích, vào thế Ly Chấn 4 giây (+15% tốc độ thi triển, +10% sát thương bạo kích, mỗi 3 giây)."},
    "Swift Thunder": {"name": "Tật Chấn", "summary": "Tăng 8% tốc độ thi triển."},
    "Illuminating Flame": {"name": "Hỏa Chiếu", "summary": "Pháp quyết có thêm 8% tỷ lệ bạo kích."},
    "Water-Wind Trigram Shift": {"name": "Khảm Tốn Lưu Phong", "summary": "Khi né tránh thành công, hồi 2% linh lực tối đa và tăng 10% né tránh trong 3 giây (mỗi 1,5 giây)."},
    "Wind Agility": {"name": "Phong Tấn", "summary": "Tăng 6% né tránh."},
    "Nourishing Current": {"name": "Thủy Nhuận", "summary": "Tăng 10% hồi phục linh lực."},
    "Earth-Mountain Trigram Ward": {"name": "Khôn Cấn Hộ Trận", "summary": "Khi hộ tráo chắn đòn, nhận hộ thuẫn bằng 6% khí huyết tối đa và +12% kháng tính trong 3 giây (mỗi 3 giây)."},
    "Mountain Stillness": {"name": "Cấn Tĩnh", "summary": "Tăng 12% hiệu suất hộ tráo."},
    "Broad Earth": {"name": "Khôn Hậu", "summary": "Tăng 8% toàn bộ kháng tính."},
    "Eight-Trigram Wheel": {"name": "Bát Quái Luân Chuyển", "summary": "Mỗi pháp quyết xoay bánh xe Bát Quái (tối đa 8); tăng 12% né tránh 2,5 giây và ở bước 8 tung đòn phản kích."},
    "Turn the Trigram": {"name": "Chuyển Quái", "summary": "Tăng 10% thời gian hộ tráo."},
    "Trigram Omen": {"name": "Chiêm Quái", "summary": "Tăng 10% cơ duyên trong các sự kiện thế giới."},
    "Eight-Trigram Grand Cycle": {"name": "Bát Quái Chu Thiên", "summary": "Khi bánh xe đạt 4 bước trở lên, tăng 14% công kích, 10% né tránh và 12% hiệu suất hộ tráo."},
    "Primordial Heaven-Earth Inversion": {"name": "Tiên Thiên Càn Khôn", "summary": "Mỗi pháp quyết thứ 4 tạo hộ thuẫn 4% khí huyết tối đa và tước 1 tầng tăng cường của địch."},
    "Eight-Gate Formation Lock": {"name": "Bát Môn Định Trận", "summary": "Mỗi khi hộ tráo hấp thụ sát thương, phát xung phản kích và tăng 8% nguyên tố thân hòa trong 4 giây."},

    # ngu_van
    "Spring Wood Escalation": {"name": "Giáp Mộc Sinh Phát", "summary": "Mỗi 3 nhịp giao chiến tích 1 tầng Thiên Vận (tối đa 10, mỗi tầng +3% nguyên tố thân hòa và +2% công kích)."},
    "Vital Sprout": {"name": "Sinh Khí", "summary": "Tăng 12% hồi phục linh lực."},
    "Seasonal Nourishment": {"name": "Dưỡng Nguyên", "summary": "Tăng 8% tốc độ tu luyện khi chuyển mùa."},
    "Summer Fire Zenith": {"name": "Bính Hỏa Thăng Đằng", "summary": "Từ 5 tầng Thiên Vận trở lên, đòn đánh tăng 18% uy lực hiệu ứng cộng dồn và gây Thiêu Đốt 4 giây."},
    "Thermal Current": {"name": "Nhiệt Lưu", "summary": "Tăng 12% uy lực hiệu ứng cộng dồn."},
    "Sunlit Flare": {"name": "Dương Sí", "summary": "Tăng 10% công kích."},
    "Central Earth Stabilization": {"name": "Mậu Thổ Hóa Dục", "summary": "Mỗi tầng Thiên Vận tăng thêm 2% kháng tính và 2% thời gian hiệu ứng cộng dồn."},
    "Enduring Earth": {"name": "Hậu Đức", "summary": "Tăng 10% toàn bộ kháng tính."},
    "Long Duration": {"name": "Trì Cửu", "summary": "Tăng 12% thời gian hiệu ứng cộng dồn."},
    "Autumn Metal Edge": {"name": "Canh Kim Túc Sát", "summary": "Mỗi đòn thứ 4 khi có 4 tầng Thiên Vận trở lên tăng 22% xuyên kháng và gây 1 tầng Xói Mòn."},
    "Sharp Autumn Wind": {"name": "Thu Phong Sắc", "summary": "Tăng 10% xuyên kháng."},
    "Tempered Metal": {"name": "Kim Cương Ý", "summary": "Tăng 8% nguyên tố thân hòa."},
    "Winter Water Reservoir": {"name": "Nhâm Thủy Tàng Nguyên", "summary": "Khi đạt 10 tầng Thiên Vận, hồi 10% linh lực tối đa và tăng 20% nguyên tố thân hòa hết trận."},
    "Stored Essence": {"name": "Tàng Khí", "summary": "Tăng 10% nguyên tố thân hòa."},
    "Deep Current": {"name": "Hàn Lưu", "summary": "Đòn đánh gây 1 tầng Chết Đuối trong 3 giây (tối đa mỗi 2 giây)."},
    "Five Motions Mutual Generation": {"name": "Ngũ Vận Tương Sinh", "summary": "Thiên Vận tích tụ nhanh gấp đôi và mỗi tầng tăng thêm 2% uy lực hiệu ứng cộng dồn."},
    "Six Qi Seasonal Cycle": {"name": "Lục Khí Tuần Hoàn", "summary": "Từ 6 tầng Thiên Vận trở lên, thi triển pháp quyết phát ra thêm một tia cộng hưởng nguyên tố."},
    "Endless Annual Flux": {"name": "Tuế Vận Trường Lưu", "summary": "Giới hạn Thiên Vận tăng lên 14; từ tầng 11 trở lên tăng 3% hiệu quả hồi máu và 3% kháng tính mỗi tầng."},

    # tuong_so
    "Triad Precision Cadence": {"name": "Tam Tài Quy Chuẩn", "summary": "Mỗi đòn thứ 3 không thể bị né và tăng 25% tỷ lệ bạo kích."},
    "Fixed Count": {"name": "Định Số", "summary": "Tăng 12% độ chính xác."},
    "Three-Part Strike": {"name": "Tam Phân Lực", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Four-Symbol Cost Refund": {"name": "Tứ Tượng Hoàn Nguyên", "summary": "Mỗi pháp quyết thứ 4 hoàn trả 25% linh lực tiêu hao và tăng 10% tốc độ thi triển 3 giây."},
    "Measured Expenditure": {"name": "Tiết Linh", "summary": "Giảm 8% linh lực tiêu hao pháp quyết."},
    "Four-Quarter Pool": {"name": "Tứ Phương Tụ", "summary": "Tăng 8% linh lực tối đa."},
    "Five-Count Critical Resonance": {"name": "Ngũ Số Định Âm", "summary": "Mỗi đòn thứ 5 tăng 30% sát thương bạo kích và 15% xuyên giáp."},
    "Exact Measure": {"name": "Chuẩn Tắc", "summary": "Tăng 12% sát thương bạo kích."},
    "Odd Cadence": {"name": "Nhịp Lẻ", "summary": "Tăng 8% tốc độ thi triển."},
    "Nine-Palace Grand Calculation": {"name": "Cửu Cung Huyền Toán", "summary": "Mỗi pháp quyết tăng 1 tầng Cửu Cung; ở tầng 9, pháp quyết kế tiếp giảm 40% tiêu hao và chắc chắn bạo kích."},
    "Lo-Shu Step": {"name": "Lạc Thư Bộ", "summary": "Tăng 10% độ chính xác."},
    "Nine Breaths": {"name": "Cửu Khí", "summary": "Bạo kích hồi 1,5% linh lực tối đa (tối đa mỗi 1 giây)."},
    "River-Chart Foresight": {"name": "Hà Đồ Suy Mệnh", "summary": "Đầu trận tăng 25% độ chính xác và 15% tỷ lệ bạo kích trong 6 giây, kèm 3 tầng Cửu Cung."},
    "Auspicious Omen": {"name": "Bói Cát", "summary": "Tăng 12% cơ duyên khi du lịch trên bản đồ thế giới."},
    "Fine Reckoning": {"name": "Tính Kỹ", "summary": "Tăng 8% tỷ lệ bạo kích."},
    "Number of the Great Expansion": {"name": "Đại Diễn Chi Số", "summary": "Cửu Cung Huyền Toán kích hoạt ở 7 tầng thay vì 9 và bắn thêm một tia chuẩn xác miễn phí."},
    "Three Extremes Converge": {"name": "Tam Cực Quy Nhất", "summary": "Mỗi đòn thứ 3 hoàn trả 10% linh lực và khiến địch Thất Thế trong 3 giây."},
    "Foreseen Inevitable Strike": {"name": "Tiên Tri Tất Trúng", "summary": "Đòn đánh bỏ qua 30% né tránh của địch và tăng 15% sát thương."},

    # tinh_tu
    "Orbiting Starlight": {"name": "Tử Vi Quần Tinh", "summary": "Mỗi 2 giây tích 1 tầng Tinh Quang (tối đa 8); khi có 4 tầng trở lên, thi triển pháp quyết phóng ra tinh lôi."},
    "Starlight Sheen": {"name": "Tinh Huy", "summary": "Tăng 10% công kích."},
    "Astral Reservoir": {"name": "Tinh Hải", "summary": "Tăng 8% linh lực tối đa."},
    "Seven Azure Mansions": {"name": "Thanh Long Thất Tú", "summary": "Mỗi pháp quyết tích 1 tầng Tinh Quang và tăng 8% tốc độ thi triển trong 3 giây (mỗi 1,5 giây)."},
    "Eastern Star": {"name": "Đông Tinh", "summary": "Tăng 8% tốc độ thi triển."},
    "Azure Ray": {"name": "Thanh Mang", "summary": "Tăng 10% nguyên tố thân hòa."},
    "Seven White Tiger Mansions": {"name": "Bạch Hổ Thất Tú", "summary": "Bạo kích tăng 18% sát thương bạo kích và tích 1 tầng Tinh Quang (mỗi 1,2 giây)."},
    "Western Star": {"name": "Tây Tinh", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Piercing Ray": {"name": "Sát Mang", "summary": "Tăng 12% sát thương bạo kích."},
    "Seven Vermilion Mansions": {"name": "Chu Tước Thất Tú", "summary": "Đòn bạo kích gây 1 tầng Thiêu Đốt trong 4 giây và gây thêm 15% sát thương lên địch đang cháy."},
    "Southern Star": {"name": "Nam Tinh", "summary": "Tăng 10% độ chính xác."},
    "Stargazing": {"name": "Ngưỡng Vọng Tinh Không", "summary": "Tăng 8% thần thức."},
    "Seven Black Tortoise Mansions": {"name": "Huyền Vũ Thất Tú", "summary": "Khi có 6 tầng Tinh Quang trở lên, nhận hộ thuẫn 5% khí huyết tối đa và +12% kháng tính trong 4 giây."},
    "Northern Star": {"name": "Bắc Tinh", "summary": "Khởi đầu trận với 3 tầng Tinh Quang."},
    "Quiet Starlight": {"name": "Tĩnh Chiếu", "summary": "Tăng 10% ngộ đạo khi đột phá dưới bầu trời đêm."},
    "Twenty-Eight Lunar Mansions": {"name": "Nhị Thập Bát Tú", "summary": "Giới hạn Tinh Quang tăng lên 12; mỗi tầng tăng 2,5% công kích và 2% tỷ lệ bạo kích."},
    "Meteor Fall from the Firmament": {"name": "Tinh Vẫn Thiên Giáng", "summary": "Khi đủ 8 tầng Tinh Quang, pháp quyết kế tiếp giáng 3 đạo tinh lôi liên tiếp và tiêu hao 4 tầng."},
    "Northern Dipper Life-Star": {"name": "Bắc Đẩu Hộ Mệnh", "summary": "Một lần mỗi trận, khi chịu đòn chí mạng lúc có 4 tầng Tinh Quang trở lên, giữ lại 15% khí huyết."},

    # am_tinh
    "Nine Springs Soul Chill": {"name": "Cửu Tuyền Hàn Sát", "summary": "Đòn đánh gây 1 tầng Suy Hồn trong 4 giây và tăng 15% sát thương hồn phách lên địch có 2 tầng bất lợi."},
    "Cold Spring": {"name": "Hàn Tuyền", "summary": "Tăng 10% công kích hồn phách."},
    "Abyssal Seep": {"name": "Thẩm Thấu", "summary": "Tăng 10% xuyên kháng."},
    "Abyssal Hush Seal": {"name": "U Tĩnh Tỏa Thần", "summary": "Khi địch thi triển pháp quyết, gây 1 tầng Trầm Mặc trong 2 giây và giảm 10% sát thương nhận vào."},
    "Hushed Breath": {"name": "Vô Thanh", "summary": "Tăng 12% thời gian duy trì bất lợi."},
    "Silent Guard": {"name": "Trầm Mặc", "summary": "Tăng 10% phòng ngự."},
    "Oblivion Soul Drain": {"name": "Vong Xuyên Đoạt Phách", "summary": "Mỗi đòn thứ 3 trúng địch đang Suy Hồn hút 3% linh lực tối đa của địch và hồi 2% cho bản thân."},
    "Icy Water": {"name": "Thủy Lãnh", "summary": "Đòn đánh giảm 8% kháng hồn phách của địch trong 3 giây."},
    "Anchored Soul": {"name": "Định Hồn", "summary": "Tăng 12% kháng tâm ma."},
    "Nether Prison Backlash": {"name": "Minh Ngục Phản Áp", "summary": "Địch đánh trúng bạn tích 1 tầng Khinh Suất; ở 5 tầng phát nổ sát thương hồn phản lại và gây Hoảng Sợ 2 giây."},
    "Prison Lock": {"name": "Ngục Tỏa", "summary": "Khi bị đánh trúng, gây 1 tầng Trì Nặng lên địch trong 3 giây (mỗi 2 giây)."},
    "Cold Nether Mail": {"name": "Âm Hàn Giáp", "summary": "Tăng 10% kháng hồn phách."},
    "Silent Abyssal Veil": {"name": "Tịch Diệt Vô Ảnh", "summary": "Khi né tránh thành công, bản thân nhận Ẩn Thân và địch dính Sương Mù 3 giây (mỗi 2 giây)."},
    "Shadow Step": {"name": "Ảnh Bộ", "summary": "Tăng 6% né tránh."},
    "Night Stalker": {"name": "Dạ Hành", "summary": "Tăng 12% ẩn nấp khi thám hiểm ban đêm."},
    "Nine Abysses Submersion": {"name": "Cửu U Trầm Luân", "summary": "Gặp địch có 3 tầng Suy Hồn trở lên, tăng 28% sát thương hồn phách và xuyên 25% kháng hồn."},
    "Yellow Springs Backlash": {"name": "Hoàng Tuyền Phản Phệ", "summary": "Minh Ngục Phản Áp kích hoạt ở 3 tầng Khinh Suất và tước 1 tầng tăng cường của địch."},
    "Soundless Return to the Void": {"name": "Vô Thanh Quy Khư", "summary": "Đầu trận nhận 2 giây Ẩn Thân và tăng 15% công kích hồn phách."},

    # cuu_tieu
    "Azure Cloud Ascent": {"name": "Thanh Vân Thăng Tiêu", "summary": "Mỗi lần né hoặc thi triển pháp quyết tích 1 tầng Không Cao (tối đa 6, mỗi tầng +3% né tránh và +3% công kích)."},
    "Weightless Cloud": {"name": "Khinh Vân", "summary": "Tăng 6% né tránh."},
    "Cloud Trail": {"name": "Vân Tung", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Celestial Gale Dash": {"name": "Thiên Phong Tật Ảnh", "summary": "Từ 3 tầng Không Cao trở lên, tăng 15% tốc độ đánh thường và 12% tốc độ thi triển."},
    "Gale Velocity": {"name": "Phong Tốc", "summary": "Tăng 10% tốc độ đánh thường."},
    "Sky Horizon": {"name": "Thiên Nhai", "summary": "Tăng 12% tốc độ di chuyển trên bản đồ thế giới."},
    "Empyrean Thunder Plunge": {"name": "Cửu Thiên Lôi Trụy", "summary": "Ở 6 tầng Không Cao, đòn kế tiếp tiêu hao toàn bộ để gây thêm 35% sát thương, +20% xuyên thủng và Tê Liệt 2,5 giây."},
    "Thunder Peal": {"name": "Lôi Minh", "summary": "Tăng 10% công kích."},
    "Cloud-Piercer": {"name": "Xuyên Vân", "summary": "Tăng 10% xuyên thủng."},
    "Sky-Treading Counter": {"name": "Lăng Không Phản Kích", "summary": "Khi né đòn lúc có 2 tầng Không Cao trở lên, tung ngay một đòn phản kích từ trên không."},
    "Step on Air": {"name": "Đảo Hư", "summary": "Tăng 8% tốc độ thi triển."},
    "Ride the Updraft": {"name": "Thừa Phong", "summary": "Khởi đầu trận với 2 tầng Không Cao."},
    "Ascendant Sky-Dive": {"name": "Phi Thăng Trọng Lạc", "summary": "Ở 4 tầng Không Cao trở lên, tăng 22% sát thương bạo kích và bỏ qua 20% đỡ đòn của địch."},
    "Plunge Force": {"name": "Trụy Lực", "summary": "Tăng 12% sát thương bạo kích."},
    "Wind-Break": {"name": "Phá Phong", "summary": "Đánh trúng địch đang bị Tê Liệt gây thêm 10% sát thương."},
    "Treading the Nine Empyreans": {"name": "Cửu Tiêu Đạp Vân", "summary": "Giới hạn Không Cao tăng lên 9; từ 5 tầng trở lên tăng 15% né tránh."},
    "Falling Sky-Thunder Dive": {"name": "Thiên Lôi Trụy Kích", "summary": "Cửu Thiên Lôi Trụy chỉ tiêu hao 3 tầng và phóng thêm một xung chấn sấm sét."},
    "Ten-Thousand-Li Wind Rider": {"name": "Vạn Lý Ngự Phong", "summary": "Trong 5 giây đầu trận tăng 25% tốc độ khai cuộc và 18% né tránh; mỗi lần né nhận thêm 1 tầng Không Cao."},

    # thai_cuc
    "Yielding Force Absorption": {"name": "Nhu Kình Hóa Giải", "summary": "Khi đỡ hoặc né đòn, tích 1 tầng Thái Cực Thế (tối đa 6) và giảm 10% sát thương nhận kế tiếp."},
    "Soft Step": {"name": "Nhu Bộ", "summary": "Tăng 6% né tránh."},
    "Gentle Deflection": {"name": "Khinh Hóa", "summary": "Tăng 10% hiệu suất hộ tráo."},
    "Hard-Force Counter": {"name": "Cương Kình Phản Chấn", "summary": "Khi có 4 tầng Thái Cực Thế trở lên, đòn kế tiêu hao 3 tầng để gây thêm 30% sát thương và khiến địch Thất Thế 3 giây."},
    "Coiled Force": {"name": "Tụ Kình", "summary": "Tăng 10% công kích."},
    "Firm Palm": {"name": "Định Chưởng", "summary": "Tăng 12% tỷ lệ đỡ đòn."},
    "Ceaseless Circular Parry": {"name": "Viên Chuyển Bất Tức", "summary": "Khi đỡ đòn thành công, hồi 2% khí huyết tối đa và tăng 10% tỷ lệ đỡ đòn trong 3 giây."},
    "Rounded Guard": {"name": "Thủ Thế Viên Dung", "summary": "Tăng 10% hộ thể kình."},
    "Unshaken Center": {"name": "Bất Động Tâm", "summary": "Tăng 10% toàn bộ kháng tính."},
    "Redirect Borrowed Force": {"name": "Tá Lực Đả Lực", "summary": "Khi bị pháp quyết địch đánh trúng, phản lại 25% sát thương và nhận 2 tầng Thái Cực Thế."},
    "Deflect Aside": {"name": "Dẫn Lạc", "summary": "Phản lại 10% sát thương mỗi khi đỡ đòn."},
    "Yielding Step": {"name": "Thối Bộ Hóa Giải", "summary": "Tăng 10% phòng ngự."},
    "Limitless Center Recovery": {"name": "Vô Cực Quy Tông", "summary": "Mỗi 5 nhịp, nếu có 2 tầng Thái Cực Thế trở lên, thanh tẩy 1 bất lợi và nhận hộ thuẫn 4% khí huyết."},
    "Taiji Still Mind": {"name": "Tĩnh Tâm", "summary": "Tăng 8% kháng trạng thái bất lợi."},
    "Balanced Practice": {"name": "Điều Hòa Tu Hành", "summary": "Tăng 10% hiệu quả hồi phục khi bế quan."},
    "Yin-Yang Mutual Aid": {"name": "Âm Dương Tương Tế", "summary": "Mỗi lần đỡ đòn tăng 12% né tránh 3 giây; mỗi lần né tránh tăng 15% tỷ lệ đỡ đòn 3 giây."},
    "Four Taels Move a Thousand Catties": {"name": "Tứ Lượng Bạt Thiên Cân", "summary": "Khi đỡ được đòn đánh, tung ngay một đòn phản kích miễn phí và gây Phá Giáp 3 giây."},
    "Supreme Ultimate Harmony": {"name": "Thái Cực Viên Dung", "summary": "Giới hạn Thái Cực Thế tăng lên 10; mỗi tầng tăng 2% phòng ngự và 2% công kích."},

    # vinh_hang
    "Imperishable Golden Frame": {"name": "Bất Hủ Kim Thân", "summary": "Tăng 20% kháng thời gian; mỗi đòn nhận vào không thể vượt quá 25% khí huyết tối đa."},
    "Resist the Years": {"name": "Kháng Tuế Nguyệt", "summary": "Tăng 15% kháng thời gian."},
    "Longevity Root": {"name": "Thọ Nguyên Căn", "summary": "Tăng 10% khí huyết tối đa."},
    "Unquenchable Life-Spark": {"name": "Bất Diệt Sinh Cơ", "summary": "Khi khí huyết dưới 50%, hồi máu tự nhiên tăng gấp đôi và nhận thêm 18% hiệu quả trị liệu."},
    "Vital Pulse": {"name": "Sinh Cơ", "summary": "Tăng 15% hồi phục khí huyết."},
    "Ever-Nourished Vessel": {"name": "Thụ Dưỡng", "summary": "Tăng 12% hiệu quả trị liệu nhận vào."},
    "Timeless Unchanging Poise": {"name": "Cố Tĩnh Bất Dịch", "summary": "Mỗi 6 nhịp thanh tẩy 1 tầng bất lợi và tăng 10% kháng trạng thái, 8% kháng tính trong 4 giây."},
    "Steadfast Nature": {"name": "Định Tính", "summary": "Tăng 12% kháng trạng thái."},
    "Untouched by Decay": {"name": "Bất Xâm", "summary": "Tăng 10% toàn bộ kháng tính."},
    "Ages of Endurance": {"name": "Trường Tồn Tuế Nguyệt", "summary": "Mỗi 4 giây tích 1 tầng Vĩnh Hằng (tối đa 12, mỗi tầng +3% phòng ngự, +2% kháng tính, +2% công kích)."},
    "Endure": {"name": "Kiên Trì", "summary": "Tăng 10% phòng ngự."},
    "Tireless": {"name": "Bền Bỉ", "summary": "Hộ thuẫn của bạn không bị suy giảm theo thời gian."},
    "Boundless Heavenly Lifespan": {"name": "Thiên Thọ Vô Cương", "summary": "Một lần mỗi trận, khi chịu đòn chí mạng, giữ lại 20% khí huyết và nhận hộ thuẫn 10% khí huyết trong 4 giây."},
    "Ageless Span": {"name": "Diên Niên", "summary": "Tăng 12% thọ nguyên."},
    "Ancient Tree Root": {"name": "Cổ Thụ Căn", "summary": "Giảm 12% hao tổn thọ nguyên khi đột phá thất bại."},
    "Eternal and Imperishable": {"name": "Vĩnh Hằng Bất Diệt", "summary": "Mỗi tầng Vĩnh Hằng tăng thêm 2% hồi phục khí huyết và 1,5% kháng thời gian; bất lợi trên thân hết nhanh hơn 20%."},
    "Untouched by the Ages": {"name": "Tuế Nguyệt Vô Xâm", "summary": "Từ 8 tầng Vĩnh Hằng trở lên, miễn nhiễm Ngưng Trệ và Xói Mòn, đồng thời gây thêm 22% sát thương."},
    "Co-Eternal with Heaven and Earth": {"name": "Thiên Địa Đồng Thọ", "summary": "Thiên Thọ Vô Cương có thể kích hoạt thêm lần thứ hai nếu đang giữ 10 tầng Vĩnh Hằng trở lên."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
