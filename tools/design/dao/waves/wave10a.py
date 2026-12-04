#!/usr/bin/env python3
"""Wave 10a modular Dao Way definitions (8 Open Ways: 8 Arts, Docs 143-150).

Ways:
  143. thi_verse  — Thi Đạo (Way of Inscribed Verse) [arts]
  144. tra        — Trà Đạo (Way of the Tea Ceremony) [arts]
  145. huong      — Hương Đạo (Way of Sacred Incense) [arts]
  146. ba_hi      — Bá Hí Đạo (Way of the Painted Mask) [arts]
  147. su_chron   — Sử Đạo (Way of the Living Chronicle) [arts]
  148. chiem_omen — Chiêm Bốc Đạo (Way of Hexagrams & Omens) [arts]
  149. dieu_carve — Điêu Khắc Đạo (Way of Living Sculpture) [arts]
  150. chiet_cat  — Chiết Đoạn Đạo (Way of Clean Severance) [arts]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave10a import SILHOUETTES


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
    # 143. Thi Đạo — Way of Inscribed Verse (arts)
    # ------------------------------------------------------------------
    {
        "id": "thi_verse",
        "name": "Thi Đạo",
        "title": "Thi Vận Nhập Hồn",
        "gloss": "Way of Inscribed Verse",
        "summary": "Metered four-line art cadence crowning the fourth art with poetic burst, linh lực restoration, and crisp critical strikes.",
        "category": "arts",
        "accent": "#E8D7B4",
        "req": {},
        "silhouette": "sil_thi_verse",
        "road_name": "Thi Vận Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Thi (First Glimpse of Inscribed Verse)",
        "theme_stats": [
            "art_speed_pct", "art_cost_pct", "crit_chance_pct", "crit_damage_pct",
            "linh_luc_pct", "linh_luc_regen_pct", "ngo_tinh", "dao_tam",
        ],
        "facets": [
            {
                "id": "tu_cu", "name": "Tứ Cú", "gloss": "Four-Line Stanza",
                "small_name": "Tứ Khí", "small": [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Khởi Thừa (Opening Couple)", [("art_speed_pct", [], 2.5)]),
                    ("Chuyển Hợp (Turning Cadence)", [("crit_chance_pct", [], 2.0), ("art_speed_pct", [], 1.0)]),
                    ("Vần Tứ (Fourth Rhyme)", [("crit_damage_pct", [], 2.5)]),
                ],
                "major": eff("Tứ Cú Điệp Vận (Four-Line Cadence)", "Four-Line Cadence", "major",
                             "Each art adds 1 Stanza count (cap 4); at 4 counts, consume them so that art deals +28% damage and restores 6% max linh lực."),
                "minors": [
                    eff("Đề Thi Khởi Bút (Opening Brushstroke)", "Opening Brushstroke", "minor", "+10% art speed during the first 6 s of combat."),
                    eff("Nhịp Tứ Tuyệt (Quatrain Beat)", "Quatrain Beat", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "binh_trac", "name": "Bình Trắc", "gloss": "Tone & Meter",
                "small_name": "Vận Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Bình Thanh (Level Tone)", [("art_cost_pct", [], 2.5)]),
                    ("Trắc Thanh (Oblique Tone)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Niêm Luật (Strict Meter)", [("linh_luc_pct", [], 2.0), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Bình Trắc Điều Khí (Balanced Tone Meter)", "Balanced Tone Meter", "major",
                             "Each art fired reduces the linh lực cost of your next art by 12% and grants +6% art speed for 3 s (stacks up to 2 times)."),
                "minors": [
                    eff("Tiết Tấu Nhẹ (Light Cadence)", "Light Cadence", "minor", "-8% art linh lực cost."),
                    eff("Dư Âm Thanh Nhã (Graceful Echo)", "Graceful Echo", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "nhan_tu", "name": "Nhãn Tự", "gloss": "Word-Eye Precision",
                "small_name": "Nhãn Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Điểm Nhãn (Dot the Eye)", [("crit_chance_pct", [], 2.5)]),
                    ("Chữ Vàng (Gilded Word)", [("crit_damage_pct", [], 2.5)]),
                    ("Luyện Tự (Forged Diction)", [("crit_chance_pct", [], 1.5), ("ngo_tinh", [], 2.0)]),
                ],
                "major": eff("Thi Nhãn Phá Đề (Poem-Eye Strike)", "Poem-Eye Strike", "major",
                             "Your arts gain +14% critical chance and +20% critical damage."),
                "minors": [
                    eff("Tự Châu (Pearl Diction)", "Pearl Diction", "minor", "+6% critical chance."),
                    eff("Ý Bút Sắc (Sharp Ink Intent)", "Sharp Ink Intent", "minor", "+12% critical damage."),
                ],
            },
            {
                "id": "ky_van", "name": "Kỳ Vận", "gloss": "Inspired Rhyme",
                "small_name": "Kỳ Khí", "small": [("ngo_tinh", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Cảm Hứng (Poetic Spark)", [("ngo_tinh", [], 2.5)]),
                    ("Thi Tâm (Poet's Heart)", [("dao_tam", [], 2.5)]),
                    ("Vịnh Nguyệt (Ode to the Moon)", [("linh_luc_regen_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Vịnh Khí Sinh Linh (Rhyme-Born Inspiration)", "Rhyme-Born Inspiration", "major",
                             "When you land a critical strike with an art, restore 4% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Ngâm Vịnh Dưỡng Thần (Recital Nourishes Spirit)", "Recital Nourishes Spirit", "minor", "+8% max linh lực."),
                    eff("Độc Thư Minh Tâm (Verse Clears the Mind)", "Verse Clears the Mind", "minor", "Studying and comprehending new techniques grants +12% mastery progress."),
                ],
            },
            {
                "id": "tuyet_cu", "name": "Tuyệt Cú", "gloss": "Closing Couplet",
                "small_name": "Tuyệt Khí", "small": [("crit_damage_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Kết Chương (Final Couplet)", [("crit_damage_pct", [], 2.5)]),
                    ("Đoạn Vận (Crowned Rhyme)", [("art_speed_pct", [], 2.5)]),
                    ("Lưu Hương (Lingering Verse)", [("linh_luc_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Cú Kinh Thiên (Heaven-Startling Couplet)", "Heaven-Startling Couplet", "major",
                             "Arts against foes below 50% health deal +18% more damage."),
                "minors": [
                    eff("Hậu Vận Sâu (Deep After-Rhyme)", "Deep After-Rhyme", "minor", "When a foe drops below 35% health, gain +12% art speed for 4 s (once per fight)."),
                    eff("Thu Bút (Sheathe the Brush)", "Sheathe the Brush", "minor", "+10% critical damage while above 70% linh lực."),
                ],
            },
        ],
        "capstones": [
            cap("tu_cu", "Tứ Cú Thành Chương (Four Lines Complete the Poem)", "Four Lines Complete the Poem", "keystone",
                "Every 4th art fires a bonus ink-stroke hit (c_trig 0.45) and grants +15% art speed for 4 s.",
                "Basic attacks deal 20% less damage"),
            cap("nhan_tu", "Nhất Tự Định Càn Khôn (One Word Settles Heaven and Earth)", "One Word Settles Heaven and Earth", "keystone",
                "Your art crits apply Exposed for 3 s (once per 4 s) and deal +20% critical damage.",
                "Art linh lực cost increases by 12%"),
            cap("tuyet_cu", "Tuyệt Cú Vô Song (Peerless Closing Couplet)", "Peerless Closing Couplet", "keystone",
                "Arts against foes below 40% health deal +25% more damage and restore 4% max linh lực.",
                "Max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 144. Trà Đạo — Way of the Tea Ceremony (arts)
    # ------------------------------------------------------------------
    {
        "id": "tra",
        "name": "Trà Đạo",
        "title": "Tam Phẩm Thanh Trà",
        "gloss": "Way of the Tea Ceremony",
        "summary": "Three steepings progression: bitter early awakening, mellow mid-fight steadiness, and calm late-fight restoration.",
        "category": "arts",
        "accent": "#9DC183",
        "req": {},
        "silhouette": "sil_tra",
        "road_name": "Trà Hương Lộ",
        "road_spec": [("linh_luc_regen_pct", [], 2.0)],
        "start_name": "Ngộ Trà (First Glimpse of the Tea Ceremony)",
        "theme_stats": [
            "health_regen_pct", "linh_luc_regen_pct", "healing_pct", "status_resist_pct",
            "dao_tam", "tam_ma_resist_pct", "khi_huyet_pct", "linh_luc_pct",
        ],
        "facets": [
            {
                "id": "nhat_thuy", "name": "Nhất Thủy", "gloss": "First Steeping — Bitter Awakening",
                "small_name": "Khổ Khí", "small": [("status_resist_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Khổ Vị (Bitter Edge)", [("status_resist_pct", [], 2.5)]),
                    ("Tỉnh Thần (Wake the Spirit)", [("dao_tam", [], 2.5)]),
                    ("Sơ Phẩm (First Pour)", [("linh_luc_regen_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Thủy Tẩy Trần (First Steep Awakening)", "First Steep Awakening", "major",
                             "At fight start, cleanse 1 debuff and gain +12% accuracy and +10% art speed for 8 s."),
                "minors": [
                    eff("Đắng Đầu Môi (Bitter First Sip)", "Bitter First Sip", "minor", "+10% status resistance."),
                    eff("Khí Ấm Lò Trà (Warm Kettle Steam)", "Warm Kettle Steam", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "nhi_tra", "name": "Nhị Trà", "gloss": "Second Steeping — Mellow Steadiness",
                "small_name": "Hòa Khí", "small": [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Thuần Vị (Mellow Taste)", [("khi_huyet_pct", [], 2.5)]),
                    ("Ôn Hòa (Steady Warmth)", [("health_regen_pct", [], 2.5)]),
                    ("Hương Thuần (Pure Aroma)", [("status_resist_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Nhị Trà Dưỡng Chính (Second Steep Steadiness)", "Second Steep Steadiness", "major",
                             "Each pulse adds 1 Steep stack (cap 6); each stack grants +2% all resistances and +2% healing."),
                "minors": [
                    eff("Nước Hai Đậm (Rich Second Pour)", "Rich Second Pour", "minor", "+8% max health."),
                    eff("Giữ Nhiệt (Hold the Warmth)", "Hold the Warmth", "minor", "+10% health regeneration."),
                ],
            },
            {
                "id": "tam_du", "name": "Tam Dư", "gloss": "Third Steeping — Calm Restoration",
                "small_name": "Cam Khí", "small": [("healing_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Cam Tuyền (Sweet Spring)", [("healing_pct", [], 2.5)]),
                    ("Hồi Cam (Sweet Aftertaste)", [("linh_luc_pct", [], 2.5)]),
                    ("Dư Vị (Lingering Sweetness)", [("healing_pct", [], 2.0), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tam Dư Hồi Xuân (Third Steep Restoration)", "Third Steep Restoration", "major",
                             "Every 4 pulses, restore 3% max health and 3% max linh lực."),
                "minors": [
                    eff("Chén Trà Cuối (Final Bowl)", "Final Bowl", "minor", "+12% healing power."),
                    eff("Cam Lộ Thấm Tâm (Sweet Dew)", "Sweet Dew", "minor", "Healing received increases by 12% while below 50% health."),
                ],
            },
            {
                "id": "tinh_tam", "name": "Tĩnh Tâm", "gloss": "Still Kettle Mind",
                "small_name": "Tĩnh Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Tâm Bất Động (Unshaken Heart)", [("dao_tam", [], 2.5)]),
                    ("Trừ Tâm Ma (Clear Stray Demons)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Tĩnh Quan (Calm Observation)", [("status_resist_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Tĩnh Thủy Vô Ba (Still Water Without Ripples)", "Still Water Without Ripples", "major",
                             "Gain +15% status resistance and +15% timer resistance while above 50% health."),
                "minors": [
                    eff("Lắng Cặn (Settle the Dregs)", "Settle the Dregs", "minor", "+12% tâm ma resistance."),
                    eff("Ngồi Thiền Pha Trà (Tea Meditation)", "Tea Meditation", "minor", "During seclusion, calm tea rituals reduce tâm ma buildup by 15%."),
                ],
            },
            {
                "id": "hoa_thuy", "name": "Hòa Thủy", "gloss": "Harmonious Water",
                "small_name": "Thủy Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Suối Nguồn (Mountain Spring)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hòa Dược (Harmonize Herbs)", [("healing_pct", [], 2.5)]),
                    ("Thanh Lưu (Clear Current)", [("linh_luc_pct", [], 2.0), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Hỏa Tương Tế (Water and Fire in Harmony)", "Water and Fire in Harmony", "major",
                             "When you heal, gain a ward shield equal to 35% of the heal (once per 3 s)."),
                "minors": [
                    eff("Nước Sôi Vừa Độ (Measured Boil)", "Measured Boil", "minor", "+10% healing power while above 60% linh lực."),
                    eff("Tuyển Lá Trà (Select the Leaf)", "Select the Leaf", "minor", "During alchemy or cooking, gain +10% pill and tea quality chance."),
                ],
            },
        ],
        "capstones": [
            cap("nhat_thuy", "Khổ Tận Cam Lai (Bitterness Ends, Sweetness Comes)", "Bitterness Ends, Sweetness Comes", "keystone",
                "After 10 pulses in combat, cleanse 2 debuffs and gain +18% all resistances and +20% healing for the rest of the fight.",
                "Deal 12% less damage during the first 6 pulses"),
            cap("nhi_tra", "Ôn Thủy Dưỡng Thần (Warm Water Nourishes the Spirit)", "Warm Water Nourishes the Spirit", "keystone",
                "Every 3 pulses, restore 2.5% max health and 2.5% max linh lực.",
                "Basic attack speed is reduced by 15%"),
            cap("tam_du", "Nhất Oản Thanh Tâm (One Bowl Clears the Heart)", "One Bowl Clears the Heart", "keystone",
                "When you drop below 40% health, immediately heal 16% max health and gain a 12% max health ward shield (once per fight).",
                "Critical chance cannot exceed 25%"),
        ],
    },

    # ------------------------------------------------------------------
    # 145. Hương Đạo — Way of Sacred Incense (arts)
    # ------------------------------------------------------------------
    {
        "id": "huong",
        "name": "Hương Đạo",
        "title": "Thanh Hương Định Thần",
        "gloss": "Way of Sacred Incense",
        "summary": "Lingering aromatic mist that fogs foes, builds slow steady soul and regeneration buffers, and sharpens mental clarity.",
        "category": "arts",
        "accent": "#C9A9D6",
        "req": {},
        "silhouette": "sil_huong",
        "road_name": "Hương Vụ Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Ngộ Hương (First Glimpse of Sacred Incense)",
        "theme_stats": [
            "soul_res_pct", "x_soul", "than_thuc_pct", "linh_luc_regen_pct",
            "health_regen_pct", "status_resist_pct", "dao_tam", "evade_pct",
        ],
        "facets": [
            {
                "id": "khoi_lam", "name": "Khói Lam", "gloss": "Azure Smoke",
                "small_name": "Vụ Khí", "small": [("evade_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Khói Mỏng (Thin Smoke)", [("evade_pct", [], 2.5)]),
                    ("Làn Lam (Azure Haze)", [("soul_res_pct", [], 2.5)]),
                    ("Mê Tung (Veiled Trail)", [("evade_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Khói Nhiễu Tầm (Azure Smoke Haze)", "Azure Smoke Haze", "major",
                             "At fight start, apply 3 Fogged stacks to the foe for 6 s and gain +10% evade."),
                "minors": [
                    eff("Mùi Trầm Nhẹ (Faint Agarwood)", "Faint Agarwood", "minor", "+6% evade."),
                    eff("Làn Khói Che Thân (Smoke Veil)", "Smoke Veil", "minor", "When you evade an attack, apply 1 Fogged stack to the foe for 3 s."),
                ],
            },
            {
                "id": "dinh_huong", "name": "Định Hương", "gloss": "Mind Clarity",
                "small_name": "Định Khí", "small": [("than_thuc_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tâm Hương (Heart Incense)", [("dao_tam", [], 2.5)]),
                    ("Minh Thức (Clear Awareness)", [("than_thuc_pct", [], 2.5)]),
                    ("Tịnh Niệm (Pure Thought)", [("status_resist_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Định Hương Minh Tâm (Clarity of Sacred Incense)", "Clarity of Sacred Incense", "major",
                             "Every 5 pulses, cleanse 1 debuff and gain +8% status resistance for 4 s."),
                "minors": [
                    eff("Khử Tà (Banish Distraction)", "Banish Distraction", "minor", "+10% status resistance."),
                    eff("Ý Tĩnh (Quiet Intent)", "Quiet Intent", "minor", "+8% thần thức."),
                ],
            },
            {
                "id": "du_am", "name": "Dư Hương", "gloss": "Lingering Fragrance",
                "small_name": "Dư Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Hương Tàn Còn Vấn (Lingering Scent)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Ôn Nhuận (Gentle Nourishment)", [("health_regen_pct", [], 2.5)]),
                    ("Khí Tụ Lư (Censer Gathering)", [("linh_luc_regen_pct", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Lư Hương Tích Khí (Censer Mist Buffer)", "Censer Mist Buffer", "major",
                             "Every 2 pulses, gain 1 Incense Mist stack (cap 6); each stack grants +2% linh lực regen and +2% health regen."),
                "minors": [
                    eff("Tro Ấm (Warm Ash)", "Warm Ash", "minor", "+12% health regeneration."),
                    eff("Dây Khói Mảnh (Slender Smoke Thread)", "Slender Smoke Thread", "minor", "+12% linh lực regeneration."),
                ],
            },
            {
                "id": "hoan_hon", "name": "Hoàn Hồn Hương", "gloss": "Soul-Returning Incense",
                "small_name": "Hồn Khí", "small": [("soul_res_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Thủ Phách (Guard the Soul)", [("soul_res_pct", [], 2.5)]),
                    ("Hồn Ấn (Soul Seal)", [("x_soul", [], 2.5)]),
                    ("Định Hồn Lư (Soul-Anchor Censer)", [("soul_res_pct", [], 2.0), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Hoàn Hồn Tụ Phách (Soul-Returning Censer)", "Soul-Returning Censer", "major",
                             "Gain +18% soul resistance; when you take a soul hit, gain a 5% max health ward shield (once per 3 s)."),
                "minors": [
                    eff("Hương Trấn Hồn (Soul-Calming Scent)", "Soul-Calming Scent", "minor", "+10% soul resistance."),
                    eff("Tụ Linh Hồn (Gather Spirit)", "Gather Spirit", "minor", "+8% soul damage."),
                ],
            },
            {
                "id": "thien_nhien", "name": "Thiền Nhiên", "gloss": "Tranquil Censer",
                "small_name": "Thiền Khí", "small": [("status_resist_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Tọa Thiền (Seated Stillness)", [("dao_tam", [], 2.5)]),
                    ("Thanh Tịch (Serene Quiet)", [("status_resist_pct", [], 2.5)]),
                    ("Hương Đàn (Altar Scent)", [("evade_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Thiền Hương Hộ Thể (Tranquil Incense Ward)", "Tranquil Incense Ward", "major",
                             "While you have a ward shield, gain +12% all resistances and +8% evade."),
                "minors": [
                    eff("Khói Tỏa Tĩnh Thất (Chamber Incense)", "Chamber Incense", "minor", "During seclusion, burning sacred incense grants +10% breakthrough stability."),
                    eff("Hơi Thở Đều (Measured Breath)", "Measured Breath", "minor", "Restore 2% max linh lực whenever you cleanse a debuff."),
                ],
            },
        ],
        "capstones": [
            cap("khoi_lam", "Hương Vụ Mê Tâm (Aromatic Mist Veils the Senses)", "Aromatic Mist Veils the Senses", "keystone",
                "On pulse, apply 1 Fogged stack to the foe (max 8) and gain +2% evade per Fogged stack on the foe (cap +16%).",
                "Direct physical damage dealt is reduced by 15%"),
            cap("dinh_huong", "Thanh Tâm Diệt Tạp Niệm (Pure Scent Quiets Stray Thoughts)", "Pure Scent Quiets Stray Thoughts", "keystone",
                "Every 4 pulses, cleanse 1 debuff and restore 4% max linh lực.",
                "Art linh lực cost is increased by 10%"),
            cap("hoan_hon", "An Hồn Định Phách (Censer Anchors the Soul)", "Censer Anchors the Soul", "keystone",
                "Gain +25% soul resistance; when you take a soul hit, restore 4% max health and gain a 6% max health ward shield (once per 3 s).",
                "Block rating is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 146. Bá Hí Đạo — Way of the Painted Mask (arts)
    # ------------------------------------------------------------------
    {
        "id": "ba_hi",
        "name": "Bá Hí Đạo",
        "title": "Bách Diện Hí Trường",
        "gloss": "Way of the Painted Mask",
        "summary": "Theatrical mask-stance shifts, paper-decoy and veiled misdirection, and mimicry counter-rhythms.",
        "category": "arts",
        "accent": "#E06D53",
        "req": {},
        "silhouette": "sil_ba_hi",
        "road_name": "Bá Hí Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Hí (First Glimpse of the Painted Mask)",
        "theme_stats": [
            "evade_pct", "crit_chance_pct", "art_speed_pct", "accuracy_pct",
            "stealth", "escape_pct", "crit_damage_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "bien_dien", "name": "Biến Diện", "gloss": "Changing Faces",
                "small_name": "Diện Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Hoán Diện (Swap the Mask)", [("art_speed_pct", [], 2.5)]),
                    ("Ẩn Hình (Slip the Gaze)", [("evade_pct", [], 2.5)]),
                    ("Linh Hoạt (Stage Agility)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Nhị Diện Luân Chuyển (Two-Mask Shift)", "Two-Mask Shift", "major",
                             "Each art toggles your mask stance: Crimson Mask grants +12% critical chance; Pale Mask grants +12% evade."),
                "minors": [
                    eff("Xoay Mặt Nạ (Mask Flick)", "Mask Flick", "minor", "+8% art speed."),
                    eff("Bước Hí (Stage Step)", "Stage Step", "minor", "+5% evade."),
                ],
            },
            {
                "id": "the_than", "name": "Thế Thân", "gloss": "Paper Decoy",
                "small_name": "Thế Khí", "small": [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Hình Nhân Giấy (Paper Figure)", [("evade_pct", [], 2.5)]),
                    ("Thoát Xác (Shed the Shell)", [("escape_pct", [], 2.5)]),
                    ("Hư Ảnh (False Silhouette)", [("stealth", [], 2.0), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Giấy Nhân Thế Mạng (Paper Decoy Substitute)", "Paper Decoy Substitute", "major",
                             "When you are hit below 65% health, summon a Decoy to absorb the next strike (once per 12 s)."),
                "minors": [
                    eff("Màn Sương Sân Khấu (Stage Veil)", "Stage Veil", "minor", "When your decoy is struck, gain Veiled for 2 s."),
                    eff("Lẩn Bóng (Slip Into Wings)", "Slip Into Wings", "minor", "+10% escape chance."),
                ],
            },
            {
                "id": "nhai_anh", "name": "Nhại Ảnh", "gloss": "Mimicry Rhythm",
                "small_name": "Nhại Khí", "small": [("accuracy_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Bắt Nhịp (Catch the Beat)", [("art_speed_pct", [], 2.5)]),
                    ("Ánh Gương (Stage Mirror)", [("accuracy_pct", [], 2.5)]),
                    ("Đáp Lời (Cue Response)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Học Lỏm Chiêu Thức (Mimic's Cue)", "Mimic's Cue", "major",
                             "When the foe fires an art, gain +14% art speed and +10% accuracy for 3 s (once per 3 s)."),
                "minors": [
                    eff("Đoán Chiêu (Read the Cue)", "Read the Cue", "minor", "+10% accuracy."),
                    eff("Nhại Tiếng (Echoing Line)", "Echoing Line", "minor", "When you evade an attack, gain +10% critical chance for 3 s."),
                ],
            },
            {
                "id": "huyet_trang", "name": "Huyết Trang", "gloss": "Crimson Greasepaint",
                "small_name": "Trang Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Son Đỏ (Vermilion Paint)", [("crit_chance_pct", [], 2.5)]),
                    ("Ác Diện (Fierce Visage)", [("crit_damage_pct", [], 2.5)]),
                    ("Kịch Đỉnh (Climax Strike)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Trang Đoạt Mục (Crimson Stage Climax)", "Crimson Stage Climax", "major",
                             "While Veiled or right after evading, your next hit gains +22% critical chance and +20% critical damage."),
                "minors": [
                    eff("Nét Vẽ Sắc (Sharp Brushline)", "Sharp Brushline", "minor", "+6% critical chance."),
                    eff("Sắc Mặt Kinh Hồn (Startling Visage)", "Startling Visage", "minor", "Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s)."),
                ],
            },
            {
                "id": "vo_dai", "name": "Vũ Đài", "gloss": "Grand Stage",
                "small_name": "Đài Khí", "small": [("stealth", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Ẩn Tung (Stage Concealment)", [("stealth", [], 2.5)]),
                    ("Khí Thế Hí (Theatrical Presence)", [("attack_pct", [], 2.5)]),
                    ("Chuyển Cảnh (Scene Shift)", [("escape_pct", [], 2.0), ("stealth", [], 1.5)]),
                ],
                "major": eff("Hạ Màn Bất Ngờ (Curtain-Drop Feint)", "Curtain-Drop Feint", "major",
                             "At fight start, gain Veiled for 3 s and +15% art speed for 4 s."),
                "minors": [
                    eff("Khéo Ăn Nói (Stagecraft)", "Stagecraft", "minor", "During sect and social missions, theatrical charm grants +10% mission income."),
                    eff("Lối Thoát Kín (Backstage Exit)", "Backstage Exit", "minor", "+8% stealth."),
                ],
            },
        ],
        "capstones": [
            cap("bien_dien", "Bách Biến Hí Diện (Hundred-Faced Stage Mask)", "Hundred-Faced Stage Mask", "keystone",
                "Every time you fire an art, toggle mask stance: Red Mask grants +20% critical chance and +15% damage; White Mask grants +16% evade and +15% art speed.",
                "Max health is reduced by 12%"),
            cap("the_than", "Kim Thiền Thoát Xác (Golden Cicada Sheds Its Shell)", "Golden Cicada Sheds Its Shell", "keystone",
                "When you drop below 50% health, summon a Decoy and gain Veiled for 3 s (once per fight).",
                "Block rating is reduced by 25%"),
            cap("nhai_anh", "Dĩ Bỉ Chi Đạo (Mirror the Foe's Stage)", "Mirror the Foe's Stage", "keystone",
                "When the foe fires an art, gain +18% art speed for 3 s and loose a free counter micro-hit (c_trig 0.35, once per 3 s).",
                "Healing received is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 147. Sử Đạo — Way of the Living Chronicle (arts)
    # ------------------------------------------------------------------
    {
        "id": "su_chron",
        "name": "Sử Đạo",
        "title": "Sử Bút Ghi Công Tội",
        "gloss": "Way of the Living Chronicle",
        "summary": "Records hits dealt and taken into chronicle annal counters that empower weighted judgment arts and iron-willed resilience.",
        "category": "arts",
        "accent": "#B89B6A",
        "req": {},
        "silhouette": "sil_su_chron",
        "road_name": "Sử Bút Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Sử (First Glimpse of the Living Chronicle)",
        "theme_stats": [
            "attack_pct", "defense_pct", "accuracy_pct", "ngo_tinh",
            "dao_tam", "resist_pct", "crit_damage_pct", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "ghi_chep", "name": "Ghi Chép", "gloss": "Recording Brush",
                "small_name": "Bút Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Chép Thực (True Record)", [("accuracy_pct", [], 2.5)]),
                    ("Bút Lực (Brush Force)", [("attack_pct", [], 2.5)]),
                    ("Ký Sự (Annal Entry)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Nhật Ký Chiến Công (Chronicle of Deeds)", "Chronicle of Deeds", "major",
                             "Gain 1 Annal stack whenever you land a hit or take a hit (cap 10); each stack grants +1.5% attack."),
                "minors": [
                    eff("Mực Đậm (Deep Ink)", "Deep Ink", "minor", "+10% accuracy."),
                    eff("Ghi Nhớ (Retained Memory)", "Retained Memory", "minor", "+8% attack."),
                ],
            },
            {
                "id": "phan_quyet", "name": "Phán Quyết", "gloss": "Weighted Judgment",
                "small_name": "Phán Khí", "small": [("crit_damage_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Định Tội (Pass Judgment)", [("crit_damage_pct", [], 2.5)]),
                    ("Trọng Bút (Heavy Verdict)", [("attack_pct", [], 2.5)]),
                    ("Chí Công (Impartial Weight)", [("crit_damage_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Sử Bút Định Án (Chronicle Verdict)", "Chronicle Verdict", "major",
                             "At 8+ Annal stacks, your next art deals +26% damage and applies 1 Sundered stack for 4 s (once per 4 s)."),
                "minors": [
                    eff("Cân Công Tội (Weigh Merit and Fault)", "Weigh Merit and Fault", "minor", "+12% critical damage."),
                    eff("Án Văn Sắc (Sharp Verdict)", "Sharp Verdict", "minor", "Your arts gain +10% armor penetration against Sundered foes."),
                ],
            },
            {
                "id": "giam_co", "name": "Giám Cổ", "gloss": "Mirror of Antiquity",
                "small_name": "Giám Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Tiền Sự (Past Lessons)", [("defense_pct", [], 2.5)]),
                    ("Bất Dịch (Unchanged Principle)", [("resist_pct", [], 2.5)]),
                    ("Thủ Thành (Hold the Annals)", [("khi_huyet_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Ôn Cố Tri Tân (Learn From Every Blow)", "Learn From Every Blow", "major",
                             "Each time you are hit, gain +3% defense and +3% all resistances for 5 s (stacks up to 4 times)."),
                "minors": [
                    eff("Giáp Thẻ Tre (Bamboo-Slip Armor)", "Bamboo-Slip Armor", "minor", "+10% defense."),
                    eff("Chịu Đòn Ghi Nhớ (Endure and Record)", "Endure and Record", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "truyen_thua", "name": "Truyền Thừa", "gloss": "Living Lineage",
                "small_name": "Thừa Khí", "small": [("ngo_tinh", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Bác Học (Broad Learning)", [("ngo_tinh", [], 2.5)]),
                    ("Chí Thành (Steadfast Integrity)", [("dao_tam", [], 2.5)]),
                    ("Nối Dòng (Carry the Lineage)", [("ngo_tinh", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Văn Mạch Bất Tuyệt (Unbroken Lineage)", "Unbroken Lineage", "major",
                             "Gain +15% status resistance and restore 2% max linh lực whenever you fire an art at 5+ Annal stacks."),
                "minors": [
                    eff("Đọc Sử Minh Trí (Read the Annals)", "Read the Annals", "minor", "+10% max health."),
                    eff("Biên Soạn Dã Sử (Compile Field Notes)", "Compile Field Notes", "minor", "Recording ruins and lore grants +10% mission income."),
                ],
            },
            {
                "id": "thiet_but", "name": "Thiết Bút", "gloss": "Iron Brush",
                "small_name": "Thiết Khí", "small": [("accuracy_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Bút Thép (Steel Nib)", [("accuracy_pct", [], 2.5)]),
                    ("Thẳng Thắn (Unbending Spine)", [("khi_huyet_pct", [], 2.5)]),
                    ("Khắc Đá (Carved in Stone)", [("defense_pct", [], 2.0), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Trực Bút Bất Khuất (Unflinching Iron Brush)", "Unflinching Iron Brush", "major",
                             "Your arts ignore 15% of enemy block and deal +12% damage while above 60% health."),
                "minors": [
                    eff("Mũi Bút Cứng (Rigid Tip)", "Rigid Tip", "minor", "+10% armor penetration."),
                    eff("Tâm Vững Như Sơn (Mountain-Steady Heart)", "Mountain-Steady Heart", "minor", "+12% timer resistance."),
                ],
            },
        ],
        "capstones": [
            cap("ghi_chep", "Xuân Thu Thiết Bút (Iron Brush of the Annals)", "Iron Brush of the Annals", "keystone",
                "Gain 1 Annal stack whenever you land a hit or take a hit (cap 12); each stack grants +1.5% attack and +1.5% defense.",
                "Evade is reduced by 12%"),
            cap("phan_quyet", "Công Tội Phân Minh (Clear Judgment of Merit and Fault)", "Clear Judgment of Merit and Fault", "keystone",
                "At 10+ Annal stacks, your next art consumes 8 stacks to deal +38% damage and apply 2 Sundered stacks for 4 s.",
                "Basic attack speed is reduced by 12%"),
            cap("giam_co", "Dĩ Sử Vi Giám (History as a Mirror)", "History as a Mirror", "keystone",
                "Each time you are hit by a foe art, gain +8% all resistances for 5 s (stacks up to 3 times).",
                "Critical chance is reduced by 8%"),
        ],
    },

    # ------------------------------------------------------------------
    # 148. Chiêm Bốc Đạo — Way of Hexagrams & Omens (arts)
    # ------------------------------------------------------------------
    {
        "id": "chiem_omen",
        "name": "Chiêm Bốc Đạo",
        "title": "Lục Hào Tiên Tri",
        "gloss": "Way of Hexagrams & Omens",
        "summary": "Auspicious and inauspicious hexagram shifts, counted-meter foresight, guaranteed omen crits, and fortune-turning evasion.",
        "category": "arts",
        "accent": "#7FA8C9",
        "req": {},
        "silhouette": "sil_chiem_omen",
        "road_name": "Bốc Quái Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Quái (First Glimpse of Hexagrams & Omens)",
        "theme_stats": [
            "evade_pct", "crit_chance_pct", "accuracy_pct", "co_duyen_pct",
            "khi_van", "status_resist_pct", "art_speed_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "cat_quai", "name": "Cát Quái", "gloss": "Auspicious Hexagram",
                "small_name": "Cát Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Thượng Cát (High Auspice)", [("crit_chance_pct", [], 2.5)]),
                    ("Quẻ Lành (Fair Omen)", [("accuracy_pct", [], 2.5)]),
                    ("Hào Động (Stirring Line)", [("art_speed_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Cát Triệu Đắc Thời (Auspicious Timing)", "Auspicious Timing", "major",
                             "Every 4 pulses, gain 1 Omen stack (cap 3); your next art consumes 1 stack for +25% critical chance and +15% critical damage."),
                "minors": [
                    eff("Đọc Hào (Read the Line)", "Read the Line", "minor", "+6% critical chance."),
                    eff("Thuận Thế (With the Omen)", "With the Omen", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "hung_quai", "name": "Hung Quái", "gloss": "Inauspicious Omen",
                "small_name": "Hung Khí", "small": [("accuracy_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Cảnh Báo (Ill Warning)", [("art_speed_pct", [], 2.5)]),
                    ("Phá Khí (Break Luck)", [("accuracy_pct", [], 2.5)]),
                    ("Quẻ Hung (Dark Hexagram)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Hung Triệu Áp Địch (Ill Omen Weighs the Foe)", "Ill Omen Weighs the Foe", "major",
                             "Your arts have a 35% chance to inflict Afraid for 2 s (once per 4 s)."),
                "minors": [
                    eff("Lời Tiên Tri Xấu (Grim Forecast)", "Grim Forecast", "minor", "Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s)."),
                    eff("Quẻ Nghịch (Counter-Hexagram)", "Counter-Hexagram", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "tien_tri", "name": "Tiên Tri", "gloss": "Foresight",
                "small_name": "Tri Khí", "small": [("evade_pct", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Biết Trước (Foreknown Blow)", [("evade_pct", [], 2.5)]),
                    ("Cơ Duyên (Fated Chance)", [("co_duyen_pct", [], 2.5)]),
                    ("Lách Họa (Sidestep Calamity)", [("evade_pct", [], 2.0), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Tri Tỵ Hung (Foresight Evades Harm)", "Foresight Evades Harm", "major",
                             "At fight start, gain +14% evade for 6 s; whenever you evade, gain +8% art speed for 3 s (once per 2 s)."),
                "minors": [
                    eff("Tránh Sát (Dodge the Omen)", "Dodge the Omen", "minor", "+6% evade."),
                    eff("Bước Trước Một Nhịp (Half-Beat Ahead)", "Half-Beat Ahead", "minor", "When you evade, restore 2% max linh lực (once per 2 s)."),
                ],
            },
            {
                "id": "thien_co", "name": "Thiên Cơ", "gloss": "Celestial Pivot",
                "small_name": "Cơ Khí", "small": [("khi_van", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Thiên Cơ (Heaven's Pivot)", [("khi_van", [], 2.5)]),
                    ("Tĩnh Đoán (Calm Divination)", [("dao_tam", [], 2.5)]),
                    ("Ứng Mệnh (Answer Fate)", [("status_resist_pct", [], 2.0), ("khi_van", [], 1.5)]),
                ],
                "major": eff("Thiên Cơ Hộ Mệnh (Celestial Pivot Protection)", "Celestial Pivot Protection", "major",
                             "Gain +15% status resistance; once per fight, when a hit would drop you below 20% health, evade it instead."),
                "minors": [
                    eff("Vận Khí Hanh Thông (Smooth Fortune)", "Smooth Fortune", "minor", "+10% status resistance."),
                    eff("Gieo Quẻ Xuất Hành (Travel Divination)", "Travel Divination", "minor", "Divining omens before travel grants +10% encounter fortune."),
                ],
            },
            {
                "id": "chuyen_quai", "name": "Chuyển Quái", "gloss": "Turning the Hexagram",
                "small_name": "Chuyển Khí", "small": [("status_resist_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Đảo Quẻ (Invert the Hexagram)", [("evade_pct", [], 2.5)]),
                    ("Hóa Giải (Dissolve Ill Luck)", [("status_resist_pct", [], 2.5)]),
                    ("Thái Lai (Returning Peace)", [("dao_tam", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Đảo Quẻ Chuyển Vận (Invert the Hexagram)", "Invert the Hexagram", "major",
                             "When you are hit by a critical strike, gain +15% evade and +15% critical chance for 3 s (once per 4 s)."),
                "minors": [
                    eff("Gặp Hung Hóa Cát (Turn Bane to Boon)", "Turn Bane to Boon", "minor", "When afflicted with a debuff, restore 2% max health (once per 3 s)."),
                    eff("Xoay Càn Khôn (Turn the Wheel)", "Turn the Wheel", "minor", "+10% timer resistance."),
                ],
            },
        ],
        "capstones": [
            cap("cat_quai", "Lục Hào Cát Triệu (Six-Line Auspicious Omen)", "Six-Line Auspicious Omen", "keystone",
                "Every 5 pulses, gain 1 Auspicious Omen; your next art consumes it for a guaranteed critical strike and +25% critical damage.",
                "Basic attacks cannot critically strike"),
            cap("hung_quai", "Hung Triệu Lâm Môn (Ill Omen at the Gate)", "Ill Omen at the Gate", "keystone",
                "When you evade an attack, inflict Afraid and Off-Guard on the foe for 2 s (once per 4 s).",
                "Max health is reduced by 10%"),
            cap("chuyen_quai", "Bĩ Cực Thái Lai (Extremity Turns to Harmony)", "Extremity Turns to Harmony", "keystone",
                "When you are hit by a critical strike or afflicted with a debuff, gain +20% evade and +15% all resistances for 3 s (once per 4 s).",
                "Healing received is reduced by 18%"),
        ],
    },

    # ------------------------------------------------------------------
    # 149. Điêu Khắc Đạo — Way of Living Sculpture (arts)
    # ------------------------------------------------------------------
    {
        "id": "dieu_carve",
        "name": "Điêu Khắc Đạo",
        "title": "Nhất Đao Tạc Ngọc",
        "gloss": "Way of Living Sculpture",
        "summary": "Chisel away enemy armor and ward with every blow while cultivating unmoved jade-and-stone poise.",
        "category": "arts",
        "accent": "#D4C4A8",
        "req": {},
        "silhouette": "sil_dieu_carve",
        "road_name": "Điêu Ngọc Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Điêu (First Glimpse of Living Sculpture)",
        "theme_stats": [
            "pierce_pct", "resist_pen_pct", "defense_pct", "attack_pct",
            "body_shield_pct", "block_rating", "khi_huyet_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "khac_giap", "name": "Khắc Giáp", "gloss": "Chisel the Armor",
                "small_name": "Khắc Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Đục Đá (Chisel Stone)", [("pierce_pct", [], 2.5)]),
                    ("Tước Giáp (Strip the Plate)", [("resist_pen_pct", [], 2.5)]),
                    ("Khắc Sâu (Deep Carving)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Đao Khắc Vỡ Giáp (Armor-Chiseling Blow)", "Armor-Chiseling Blow", "major",
                             "Your hits apply 1 Eroded stack to the foe for 4 s (once per 1.2 s)."),
                "minors": [
                    eff("Mũi Đục Sắc (Keen Chisel)", "Keen Chisel", "minor", "+10% armor penetration."),
                    eff("Gọt Góc (Trim the Edge)", "Trim the Edge", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "tinh_thach", "name": "Tĩnh Thạch", "gloss": "Stone Poise",
                "small_name": "Thạch Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Thạch Thân (Stone Body)", [("defense_pct", [], 2.5)]),
                    ("Ngọc Giáp (Jade Shell)", [("body_shield_pct", [], 2.5)]),
                    ("Bất Động Tượng (Unmoved Statue)", [("block_rating", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Ngọc Thạch Hộ Thân (Living Stone Poise)", "Living Stone Poise", "major",
                             "Gain +14% defense and +10% body shield; you cannot be pushed out of stance."),
                "minors": [
                    eff("Đá Tảng (Monolith)", "Monolith", "minor", "+10% defense."),
                    eff("Lớp Ngọc Mỏng (Jade Glaze)", "Jade Glaze", "minor", "+10% block rating."),
                ],
            },
            {
                "id": "tieu_ngoc", "name": "Tiêu Ngọc", "gloss": "Jade Refinement",
                "small_name": "Ngọc Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Chuốt Ngọc (Polish Jade)", [("accuracy_pct", [], 2.5)]),
                    ("Tinh Công (Fine Craft)", [("attack_pct", [], 2.5)]),
                    ("Đường Nét Sắc (Clean Line)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tạc Ngọc Thành Hình (Carve Jade to Form)", "Carve Jade to Form", "major",
                             "Every 3rd hit deals +18% damage and ignores block."),
                "minors": [
                    eff("Mài Giũa (Fine Hone)", "Fine Hone", "minor", "+10% accuracy."),
                    eff("Chọn Phôi Ngọc (Select Raw Jade)", "Select Raw Jade", "minor", "During artifact refining, carving precision grants +10% grade-up chance."),
                ],
            },
            {
                "id": "hinh_tuong", "name": "Hình Tượng", "gloss": "Living Form",
                "small_name": "Tượng Khí", "small": [("khi_huyet_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Tượng Vững (Steady Statue)", [("khi_huyet_pct", [], 2.5)]),
                    ("Chắn Đòn (Stone Guard)", [("block_rating", [], 2.5)]),
                    ("Kiên Cố (Solid Frame)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Thạch Tượng Phản Chấn (Stone Statue Recoil)", "Stone Statue Recoil", "major",
                             "When you block an attack, apply 1 Eroded stack to the attacker and gain a 4% max health ward shield (once per 2 s)."),
                "minors": [
                    eff("Cốt Đá (Stone Core)", "Stone Core", "minor", "+10% max health."),
                    eff("Tĩnh Khí (Still Form)", "Still Form", "minor", "+10% status resistance while shielded."),
                ],
            },
            {
                "id": "pha_tuong", "name": "Phá Tượng", "gloss": "Shatter the Idol",
                "small_name": "Phá Khí", "small": [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Nứt Vỏ (Crack the Shell)", [("resist_pen_pct", [], 2.5)]),
                    ("Đập Tượng (Break the Idol)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Đá (Pierce the Stone)", [("pierce_pct", [], 2.0), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Toái Thạch Xuyên Tráo (Ward-Cracking Chisel)", "Ward-Cracking Chisel", "major",
                             "Your hits gain +20% ward bypass and apply 1 Rift stack for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Tìm Vết Nứt (Carve the Seam)", "Carve the Seam", "minor", "+12% ward bypass."),
                    eff("Đòn Nặng (Heavy Mallet)", "Heavy Mallet", "minor", "+8% attack."),
                ],
            },
        ],
        "capstones": [
            cap("khac_giap", "Nhất Đao Nhất Tượng (One Chisel, One Form)", "One Chisel, One Form", "keystone",
                "Every hit applies 1 Eroded stack (cap 5, 4 s) and deals +4% more damage per Eroded stack on the foe.",
                "Evade is reduced by 15%"),
            cap("tinh_thach", "Bàn Thạch Bất Di (Unmoved Living Stone)", "Unmoved Living Stone", "keystone",
                "Gain +22% defense and +15% body shield; while you have a shield, gain +25% status resistance.",
                "Art speed is reduced by 10%"),
            cap("pha_tuong", "Toái Ngọc Phá Tượng (Shatter Jade, Break the Idol)", "Shatter Jade, Break the Idol", "keystone",
                "Your hits gain +30% ward bypass and deal +20% more damage against shielded foes.",
                "Healing from pills and arts is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 150. Chiết Đoạn Đạo — Way of Clean Severance (arts)
    # ------------------------------------------------------------------
    {
        "id": "chiet_cat",
        "name": "Chiết Đoạn Đạo",
        "title": "Nhất Đao Đoạn Duyên",
        "gloss": "Way of Clean Severance",
        "summary": "Surgically strip enemy buffs, break channeling arts with silence, and sever ongoing timers and lingering curses.",
        "category": "arts",
        "accent": "#A8D8EA",
        "req": {},
        "silhouette": "sil_chiet_cat",
        "road_name": "Chiết Đoạn Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Chiết (First Glimpse of Clean Severance)",
        "theme_stats": [
            "pierce_pct", "resist_pen_pct", "accuracy_pct", "attack_pct",
            "art_speed_pct", "crit_chance_pct", "timer_resist_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "doan_gia", "name": "Đoạn Gia", "gloss": "Strip the Buff",
                "small_name": "Đoạn Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Tước Khí (Strip the Aura)", [("pierce_pct", [], 2.5)]),
                    ("Cắt Dứt (Clean Cut)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Hộ (Sever the Guard)", [("resist_pen_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Chiết Pháp Đoạn Gia (Buff-Severing Cut)", "Buff-Severing Cut", "major",
                             "Your critical strikes strip 1 buff from the foe (once per 3 s)."),
                "minors": [
                    eff("Lưỡi Kéo Bén (Keen Shears)", "Keen Shears", "minor", "+10% accuracy."),
                    eff("Đánh Vào Kẽ Hở (Strike the Seam)", "Strike the Seam", "minor", "Deal +10% more damage to foes with no active buffs."),
                ],
            },
            {
                "id": "cat_mach", "name": "Cắt Mạch", "gloss": "Break the Channel",
                "small_name": "Mạch Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Đoạn Vận (Break the Flow)", [("art_speed_pct", [], 2.5)]),
                    ("Ngắt Chiêu (Cut the Art)", [("resist_pen_pct", [], 2.5)]),
                    ("Phong Mạch (Seal the Pulse)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Đoạn Mạch Cấm Pháp (Channel-Breaking Cut)", "Channel-Breaking Cut", "major",
                             "Every 4th art inflicts Silence for 2 s on the foe."),
                "minors": [
                    eff("Ra Tay Dứt Khoát (Decisive Cut)", "Decisive Cut", "minor", "+8% art speed."),
                    eff("Khóa Hơi (Clip the Breath)", "Clip the Breath", "minor", "Your arts apply 1 Heavy Breath stack for 3 s (once per 4 s)."),
                ],
            },
            {
                "id": "tiet_thoi", "name": "Tiết Thời", "gloss": "Sever Timers",
                "small_name": "Tiết Khí", "small": [("timer_resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Cắt Độc (Sever Poison)", [("status_resist_pct", [], 2.5)]),
                    ("Đoạn Hạn (Cut the Timer)", [("timer_resist_pct", [], 2.5)]),
                    ("Thanh Tẩy (Clean Edge)", [("timer_resist_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tiết Thời Đoạn Lụy (Timer-Severing Poise)", "Timer-Severing Poise", "major",
                             "Every 4 pulses, cleanse 1 ongoing tick or debuff from yourself."),
                "minors": [
                    eff("Không Vướng Bận (Unentangled)", "Unentangled", "minor", "+15% timer resistance."),
                    eff("Nhát Cắt Sạch (Clean Incision)", "Clean Incision", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "tinh_chuan", "name": "Tinh Chuẩn", "gloss": "Surgical Edge",
                "small_name": "Chuẩn Khí", "small": [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Mũi Kéo Chuẩn (Surgical Tip)", [("crit_chance_pct", [], 2.5)]),
                    ("Nhất Kích (Single Cut)", [("attack_pct", [], 2.5)]),
                    ("Đoạn Căn (Sever the Root)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Đao Tịnh Khí (Surgical Single Cut)", "Surgical Single Cut", "major",
                             "Your arts gain +12% critical chance and +12% armor penetration."),
                "minors": [
                    eff("Độ Chính Xác Cao (Hairline Accuracy)", "Hairline Accuracy", "minor", "+6% critical chance."),
                    eff("Chiết Cành Tỉa Lá (Prune the Branch)", "Prune the Branch", "minor", "During herb gathering, clean pruning yields +10% herb growth."),
                ],
            },
            {
                "id": "ly_tran", "name": "Ly Trần", "gloss": "Severing Ties",
                "small_name": "Ly Khí", "small": [("attack_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Dứt Duyên (Cut Ties)", [("attack_pct", [], 2.5)]),
                    ("Tâm Bất Nhiễm (Untainted Mind)", [("status_resist_pct", [], 2.5)]),
                    ("Thoát Tục (Clean Departure)", [("art_speed_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Đoạn Duyên Bất Lưu (Sever Without Trace)", "Sever Without Trace", "major",
                             "When you cleanse a debuff or strip a buff, gain +12% damage for 3 s (once per 3 s)."),
                "minors": [
                    eff("Cắt Đuôi (Cut the Trail)", "Cut the Trail", "minor", "+10% escape chance."),
                    eff("Không Lưu Dư (No Lingering Debt)", "No Lingering Debt", "minor", "+10% armor penetration."),
                ],
            },
        ],
        "capstones": [
            cap("doan_gia", "Nhất Đao Đoạn Pháp (One Cut Severs All Buffs)", "One Cut Severs All Buffs", "keystone",
                "Your arts strip 1 buff from the foe (once per 3 s) and deal +15% more damage if a buff was stripped.",
                "Cannot gain buffs from your own arts"),
            cap("cat_mach", "Đoạn Kinh Tuyệt Mạch (Sever the Channel)", "Sever the Channel", "keystone",
                "Every 3rd art inflicts Silence for 2 s and Sealed Meridian for 2 s on the foe.",
                "Max linh lực is reduced by 12%"),
            cap("tiet_thoi", "Trảm Tục Liễu Duyên (Cut Ongoing Timers)", "Cut Ongoing Timers", "keystone",
                "Gain +25% timer resistance; when you land a critical strike, cleanse 1 ongoing tick or debuff from yourself (once per 3 s).",
                "Your own over-time effects deal 25% less damage"),
        ],
    },
]


RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("thi_verse", "One Word Settles Heaven and Earth"), ("chiet_cat", "One Cut Severs All Buffs")),
    (("tra", "Bitterness Ends, Sweetness Comes"), ("dieu_carve", "One Chisel, One Form")),
    (("huong", "Censer Anchors the Soul"), ("ba_hi", "Hundred-Faced Stage Mask")),
    (("su_chron", "Iron Brush of the Annals"), ("chiem_omen", "Six-Line Auspicious Omen")),
    (("ba_hi", "Hundred-Faced Stage Mask"), ("dieu_carve", "One Chisel, One Form")),
    (("ba_hi", "Hundred-Faced Stage Mask"), ("su_chron", "Iron Brush of the Annals")),
]


CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


EFFECTS: dict[str, dict[str, Any]] = {
    # ── 143. thi_verse ────────────────────────────────────────────────
    "Four-Line Cadence": _dao_eff(
        "thi_verse",
        "Each art adds 1 Stanza count (cap 4); at 4 counts, consume them so that art deals +28% damage and restores 6% max linh lực.",
        [
            {"id": "eff:Four-Line Cadence add", "on": "art_fired", "do": [{"counter": {"id": "thi_verse_stanza", "add": 1}}]},
            {"id": "eff:Four-Line Cadence burst", "on": "art_fired", "if": [{"read": "own.counter.thi_verse_stanza", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "thi_verse_stanza", "set": 0}}, {"mod": {"dmg_more": 28, "for": 1}}, {"gain_qi": {"share_max": 0.06}}]},
        ],
        counters=[{"id": "thi_verse_stanza", "cap": 4, "growing": True}],
    ),
    "Opening Brushstroke": _dao_eff(
        "thi_verse",
        "+10% art speed during the first 6 s of combat.",
        [{"id": "eff:Opening Brushstroke", "on": "fight_start", "do": [{"mod": {"art_speed": 10, "for": 6}}]}],
    ),
    "Quatrain Beat": _dao_eff(
        "thi_verse",
        "+8% art speed.",
        [{"id": "eff:Quatrain Beat", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Balanced Tone Meter": _dao_eff(
        "thi_verse",
        "Each art fired reduces the linh lực cost of your next art by 12% and grants +6% art speed for 3 s (stacks up to 2 times).",
        [
            {"id": "eff:Balanced Tone Meter cast", "on": "art_fired", "do": [{"mod": {"next_art_cost": -12}}, {"counter": {"id": "thi_verse_tone", "add": 1}}]},
            {"id": "eff:Balanced Tone Meter mod", "on": "always", "scale": {"read": "own.counter.thi_verse_tone", "per": 1, "cap": 2}, "do": [{"mod": {"art_speed": 6}}]},
        ],
        counters=[{"id": "thi_verse_tone", "cap": 2}],
    ),
    "Light Cadence": _dao_eff(
        "thi_verse",
        "-8% art linh lực cost.",
        [{"id": "eff:Light Cadence", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Graceful Echo": _dao_eff(
        "thi_verse",
        "+10% linh lực regeneration.",
        [{"id": "eff:Graceful Echo", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Poem-Eye Strike": _dao_eff(
        "thi_verse",
        "Your arts gain +14% critical chance and +20% critical damage.",
        [{"id": "eff:Poem-Eye Strike", "on": "always", "filter": {"kind": "art"}, "do": [{"mod": {"crit": 14, "crit_mult": 20}}]}],
    ),
    "Pearl Diction": _dao_eff(
        "thi_verse",
        "+6% critical chance.",
        [{"id": "eff:Pearl Diction", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Sharp Ink Intent": _dao_eff(
        "thi_verse",
        "+12% critical damage.",
        [{"id": "eff:Sharp Ink Intent", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Rhyme-Born Inspiration": _dao_eff(
        "thi_verse",
        "When you land a critical strike with an art, restore 4% max linh lực (once per 2 s).",
        [{"id": "eff:Rhyme-Born Inspiration", "on": "crit", "filter": {"kind": "art"}, "limit": {"cooldown": 2.0}, "do": [{"gain_qi": {"share_max": 0.04}}]}],
    ),
    "Recital Nourishes Spirit": _dao_eff(
        "thi_verse",
        "+8% max linh lực.",
        [{"id": "eff:Recital Nourishes Spirit", "on": "always", "do": [{"mod": {"L5": 8}}]}],
    ),
    "Verse Clears the Mind": _world_eff(
        "thi_verse",
        "Studying and comprehending new techniques grants +12% mastery progress.",
        "technique_mastery",
    ),
    "Heaven-Startling Couplet": _dao_eff(
        "thi_verse",
        "Arts against foes below 50% health deal +18% more damage.",
        [{"id": "eff:Heaven-Startling Couplet", "on": "art_fired", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.5}], "do": [{"mod": {"dmg_more": 18, "for": 1}}]}],
    ),
    "Deep After-Rhyme": _dao_eff(
        "thi_verse",
        "When a foe drops below 35% health, gain +12% art speed for 4 s (once per fight).",
        [{"id": "eff:Deep After-Rhyme", "on": "hit_landed", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.35}], "limit": {"per_fight": 1}, "do": [{"mod": {"art_speed": 12, "for": 4}}]}],
    ),
    "Sheathe the Brush": _dao_eff(
        "thi_verse",
        "+10% critical damage while above 70% linh lực.",
        [{"id": "eff:Sheathe the Brush", "on": "always", "if": [{"read": "own.qi_share", "op": ">=", "value": 0.7}], "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Four Lines Complete the Poem": _dao_eff(
        "thi_verse",
        "Every 4th art fires a bonus ink-stroke hit (c_trig 0.45) and grants +15% art speed for 4 s.",
        [
            {"id": "eff:Four Lines Complete add", "on": "art_fired", "do": [{"counter": {"id": "thi_verse_cap_stanza", "add": 1}}]},
            {"id": "eff:Four Lines Complete proc", "on": "art_fired", "if": [{"read": "own.counter.thi_verse_cap_stanza", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "thi_verse_cap_stanza", "set": 0}}, {"free_hit": {"c_trig": 0.45, "dtype": "force"}}, {"mod": {"art_speed": 15, "for": 4}}]},
            {"id": "eff:Four Lines Complete penalty", "on": "always", "filter": {"kind": "basic"}, "do": [{"mod": {"dmg_more": -20}}]},
        ],
        counters=[{"id": "thi_verse_cap_stanza", "cap": 4, "growing": True}],
    ),
    "One Word Settles Heaven and Earth": _dao_eff(
        "thi_verse",
        "Your art crits apply Exposed for 3 s (once per 4 s) and deal +20% critical damage.",
        [
            {"id": "eff:One Word Settles crit", "on": "crit", "filter": {"kind": "art"}, "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:One Word Settles mult", "on": "always", "filter": {"kind": "art"}, "do": [{"mod": {"crit_mult": 20}}]},
            {"id": "eff:One Word Settles penalty", "on": "always", "do": [{"mod": {"cost_red": -0.12}}]},
        ],
    ),
    "Peerless Closing Couplet": _dao_eff(
        "thi_verse",
        "Arts against foes below 40% health deal +25% more damage and restore 4% max linh lực.",
        [
            {"id": "eff:Peerless Closing Couplet", "on": "art_fired", "if": [{"read": "foe.hp_share", "op": "<", "value": 0.4}],
             "do": [{"mod": {"dmg_more": 25, "for": 1}}, {"gain_qi": {"share_max": 0.04}}]},
            {"id": "eff:Peerless Closing Couplet penalty", "on": "always", "do": [{"mod": {"L1": -10}}]},
        ],
    ),

    # ── 144. tra ──────────────────────────────────────────────────────
    "First Steep Awakening": _dao_eff(
        "tra",
        "At fight start, cleanse 1 debuff and gain +12% accuracy and +10% art speed for 8 s.",
        [{"id": "eff:First Steep Awakening", "on": "fight_start", "do": [{"cleanse": {"count": 1}}, {"mod": {"acc": 12, "art_speed": 10, "for": 8}}]}],
    ),
    "Bitter First Sip": _dao_eff(
        "tra",
        "+10% status resistance.",
        [{"id": "eff:Bitter First Sip", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Warm Kettle Steam": _dao_eff(
        "tra",
        "+10% linh lực regeneration.",
        [{"id": "eff:Warm Kettle Steam", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Second Steep Steadiness": _dao_eff(
        "tra",
        "Each pulse adds 1 Steep stack (cap 6); each stack grants +2% all resistances and +2% healing.",
        [
            {"id": "eff:Second Steep add", "on": "pulse", "do": [{"counter": {"id": "tra_steep", "add": 1}}]},
            {"id": "eff:Second Steep mod", "on": "always", "scale": {"read": "own.counter.tra_steep", "per": 1, "cap": 6}, "do": [{"mod": {"resist": 2, "healing": 2}}]},
        ],
        counters=[{"id": "tra_steep", "cap": 6, "growing": True}],
    ),
    "Rich Second Pour": _dao_eff(
        "tra",
        "+8% max health.",
        [{"id": "eff:Rich Second Pour", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Hold the Warmth": _dao_eff(
        "tra",
        "+10% health regeneration.",
        [{"id": "eff:Hold the Warmth", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Third Steep Restoration": _dao_eff(
        "tra",
        "Every 4 pulses, restore 3% max health and 3% max linh lực.",
        [
            {"id": "eff:Third Steep tick", "on": "pulse", "do": [{"counter": {"id": "tra_rest_cnt", "add": 1}}]},
            {"id": "eff:Third Steep proc", "on": "pulse", "if": [{"read": "own.counter.tra_rest_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tra_rest_cnt", "set": 0}}, {"heal": {"share_max": 0.03}}, {"gain_qi": {"share_max": 0.03}}]},
        ],
        counters=[{"id": "tra_rest_cnt", "cap": 4, "growing": True}],
    ),
    "Final Bowl": _dao_eff(
        "tra",
        "+12% healing power.",
        [{"id": "eff:Final Bowl", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Sweet Dew": _dao_eff(
        "tra",
        "Healing received increases by 12% while below 50% health.",
        [{"id": "eff:Sweet Dew", "on": "always", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}], "do": [{"mod": {"heal_taken": 12}}]}],
    ),
    "Still Water Without Ripples": _dao_eff(
        "tra",
        "Gain +15% status resistance and +15% timer resistance while above 50% health.",
        [{"id": "eff:Still Water Without Ripples", "on": "always", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}], "do": [{"mod": {"status_resist": 15, "timer_resist": 15}}]}],
    ),
    "Settle the Dregs": _dao_eff(
        "tra",
        "+12% tâm ma resistance.",
        [{"id": "eff:Settle the Dregs", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Tea Meditation": _world_eff(
        "tra",
        "During seclusion, calm tea rituals reduce tâm ma buildup by 15%.",
        "seclusion",
    ),
    "Water and Fire in Harmony": _dao_eff(
        "tra",
        "When you heal, gain a ward shield equal to 35% of the heal (once per 3 s).",
        [{"id": "eff:Water and Fire in Harmony", "on": "heal_restored", "limit": {"cooldown": 3.0}, "do": [{"shield": {"share_max": 0.04}}]}],
    ),
    "Measured Boil": _dao_eff(
        "tra",
        "+10% healing power while above 60% linh lực.",
        [{"id": "eff:Measured Boil", "on": "always", "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}], "do": [{"mod": {"healing": 10}}]}],
    ),
    "Select the Leaf": _world_eff(
        "tra",
        "During alchemy or cooking, gain +10% pill and tea quality chance.",
        "alchemy",
    ),
    "Bitterness Ends, Sweetness Comes": _dao_eff(
        "tra",
        "After 10 pulses in combat, cleanse 2 debuffs and gain +18% all resistances and +20% healing for the rest of the fight.",
        [
            {"id": "eff:Bitterness Ends tick", "on": "pulse", "do": [{"counter": {"id": "tra_pulse_total", "add": 1}}]},
            {"id": "eff:Bitterness Ends proc", "on": "pulse", "if": [{"read": "own.counter.tra_pulse_total", "op": ">=", "value": 10}],
             "limit": {"per_fight": 1}, "do": [{"cleanse": {"count": 2}}, {"counter": {"id": "tra_sweet_phase", "set": 1}}]},
            {"id": "eff:Bitterness Ends boon", "on": "always", "if": [{"read": "own.counter.tra_sweet_phase", "op": "==", "value": 1}], "do": [{"mod": {"resist": 18, "healing": 20}}]},
            {"id": "eff:Bitterness Ends penalty", "on": "always", "if": [{"read": "own.counter.tra_pulse_total", "op": "<", "value": 6}], "do": [{"mod": {"dmg_more": -12}}]},
        ],
        counters=[{"id": "tra_pulse_total", "cap": 20, "growing": True}, {"id": "tra_sweet_phase", "cap": 1}],
    ),
    "Warm Water Nourishes the Spirit": _dao_eff(
        "tra",
        "Every 3 pulses, restore 2.5% max health and 2.5% max linh lực.",
        [
            {"id": "eff:Warm Water tick", "on": "pulse", "do": [{"counter": {"id": "tra_warm_cnt", "add": 1}}]},
            {"id": "eff:Warm Water proc", "on": "pulse", "if": [{"read": "own.counter.tra_warm_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tra_warm_cnt", "set": 0}}, {"heal": {"share_max": 0.025}}, {"gain_qi": {"share_max": 0.025}}]},
            {"id": "eff:Warm Water penalty", "on": "always", "do": [{"mod": {"basic_speed": -15}}]},
        ],
        counters=[{"id": "tra_warm_cnt", "cap": 3, "growing": True}],
    ),
    "One Bowl Clears the Heart": _dao_eff(
        "tra",
        "When you drop below 40% health, immediately heal 16% max health and gain a 12% max health ward shield (once per fight).",
        [
            {"id": "eff:One Bowl Clears", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
             "limit": {"per_fight": 1}, "do": [{"heal": {"share_max": 0.16}}, {"shield": {"share_max": 0.12}}]},
            {"id": "eff:One Bowl penalty", "on": "always", "do": [{"mod": {"crit_cap_to": 25}}]},
        ],
    ),

    # ── 145. huong ────────────────────────────────────────────────────
    "Azure Smoke Haze": _dao_eff(
        "huong",
        "At fight start, apply 3 Fogged stacks to the foe for 6 s and gain +10% evade.",
        [
            {"id": "eff:Azure Smoke Haze start", "on": "fight_start", "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 3, "dur": 6}}]},
            {"id": "eff:Azure Smoke Haze evade", "on": "always", "do": [{"mod": {"evade": 10}}]},
        ],
    ),
    "Faint Agarwood": _dao_eff(
        "huong",
        "+6% evade.",
        [{"id": "eff:Faint Agarwood", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Smoke Veil": _dao_eff(
        "huong",
        "When you evade an attack, apply 1 Fogged stack to the foe for 3 s.",
        [{"id": "eff:Smoke Veil", "on": "evaded", "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]}],
    ),
    "Clarity of Sacred Incense": _dao_eff(
        "huong",
        "Every 5 pulses, cleanse 1 debuff and gain +8% status resistance for 4 s.",
        [
            {"id": "eff:Clarity Incense tick", "on": "pulse", "do": [{"counter": {"id": "huong_clarity_cnt", "add": 1}}]},
            {"id": "eff:Clarity Incense proc", "on": "pulse", "if": [{"read": "own.counter.huong_clarity_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "huong_clarity_cnt", "set": 0}}, {"cleanse": {"count": 1}}, {"mod": {"status_resist": 8, "for": 4}}]},
        ],
        counters=[{"id": "huong_clarity_cnt", "cap": 5, "growing": True}],
    ),
    "Banish Distraction": _dao_eff(
        "huong",
        "+10% status resistance.",
        [{"id": "eff:Banish Distraction", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Quiet Intent": _dao_eff(
        "huong",
        "+8% thần thức.",
        [{"id": "eff:Quiet Intent", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Censer Mist Buffer": _dao_eff(
        "huong",
        "Every 2 pulses, gain 1 Incense Mist stack (cap 6); each stack grants +2% linh lực regen and +2% health regen.",
        [
            {"id": "eff:Censer Mist tick", "on": "pulse", "do": [{"counter": {"id": "huong_mist_cnt", "add": 1}}]},
            {"id": "eff:Censer Mist mod", "on": "always", "scale": {"read": "own.counter.huong_mist_cnt", "per": 1, "cap": 6}, "do": [{"mod": {"regen": 2, "hregen": 2}}]},
        ],
        counters=[{"id": "huong_mist_cnt", "cap": 6, "growing": True}],
    ),
    "Warm Ash": _dao_eff(
        "huong",
        "+12% health regeneration.",
        [{"id": "eff:Warm Ash", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Slender Smoke Thread": _dao_eff(
        "huong",
        "+12% linh lực regeneration.",
        [{"id": "eff:Slender Smoke Thread", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Soul-Returning Censer": _dao_eff(
        "huong",
        "Gain +18% soul resistance; when you take a soul hit, gain a 5% max health ward shield (once per 3 s).",
        [
            {"id": "eff:Soul-Returning Censer res", "on": "always", "do": [{"mod": {"soul_res": 18}}]},
            {"id": "eff:Soul-Returning Censer ward", "on": "soul_taken", "limit": {"cooldown": 3.0}, "do": [{"shield": {"share_max": 0.05}}]},
        ],
    ),
    "Soul-Calming Scent": _dao_eff(
        "huong",
        "+10% soul resistance.",
        [{"id": "eff:Soul-Calming Scent", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Gather Spirit": _dao_eff(
        "huong",
        "+8% soul damage.",
        [{"id": "eff:Gather Spirit", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Tranquil Incense Ward": _dao_eff(
        "huong",
        "While you have a ward shield, gain +12% all resistances and +8% evade.",
        [{"id": "eff:Tranquil Incense Ward", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}], "do": [{"mod": {"resist": 12, "evade": 8}}]}],
    ),
    "Chamber Incense": _world_eff(
        "huong",
        "During seclusion, burning sacred incense grants +10% breakthrough stability.",
        "seclusion",
    ),
    "Measured Breath": _dao_eff(
        "huong",
        "Restore 2% max linh lực whenever you cleanse a debuff.",
        [{"id": "eff:Measured Breath", "on": "cleansed", "do": [{"gain_qi": {"share_max": 0.02}}]}],
    ),
    "Aromatic Mist Veils the Senses": _dao_eff(
        "huong",
        "On pulse, apply 1 Fogged stack to the foe (max 8) and gain +2% evade per Fogged stack on the foe (cap +16%).",
        [
            {"id": "eff:Aromatic Mist pulse", "on": "pulse", "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Aromatic Mist evade", "on": "always", "scale": {"read": "foe.status.fogged", "per": 1, "cap": 8}, "do": [{"mod": {"evade": 2}}]},
            {"id": "eff:Aromatic Mist penalty", "on": "always", "filter": {"dtype": "phys"}, "do": [{"mod": {"dmg_more": -15}}]},
        ],
    ),
    "Pure Scent Quiets Stray Thoughts": _dao_eff(
        "huong",
        "Every 4 pulses, cleanse 1 debuff and restore 4% max linh lực.",
        [
            {"id": "eff:Pure Scent tick", "on": "pulse", "do": [{"counter": {"id": "huong_pure_cnt", "add": 1}}]},
            {"id": "eff:Pure Scent proc", "on": "pulse", "if": [{"read": "own.counter.huong_pure_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "huong_pure_cnt", "set": 0}}, {"cleanse": {"count": 1}}, {"gain_qi": {"share_max": 0.04}}]},
            {"id": "eff:Pure Scent penalty", "on": "always", "do": [{"mod": {"cost_red": -0.10}}]},
        ],
        counters=[{"id": "huong_pure_cnt", "cap": 4, "growing": True}],
    ),
    "Censer Anchors the Soul": _dao_eff(
        "huong",
        "Gain +25% soul resistance; when you take a soul hit, restore 4% max health and gain a 6% max health ward shield (once per 3 s).",
        [
            {"id": "eff:Censer Anchors res", "on": "always", "do": [{"mod": {"soul_res": 25}}]},
            {"id": "eff:Censer Anchors proc", "on": "soul_taken", "limit": {"cooldown": 3.0}, "do": [{"heal": {"share_max": 0.04}}, {"shield": {"share_max": 0.06}}]},
            {"id": "eff:Censer Anchors penalty", "on": "always", "do": [{"mod": {"block": -20}}]},
        ],
    ),

    # ── 146. ba_hi ────────────────────────────────────────────────────
    "Two-Mask Shift": _dao_eff(
        "ba_hi",
        "Each art toggles your mask stance: Crimson Mask grants +12% critical chance; Pale Mask grants +12% evade.",
        [
            {"id": "eff:Two-Mask Shift inc", "on": "art_fired", "do": [{"counter": {"id": "ba_hi_crimson", "add": 1}}]},
            {"id": "eff:Two-Mask Shift wrap", "on": "art_fired", "if": [{"read": "own.counter.ba_hi_crimson", "op": ">=", "value": 2}], "do": [{"counter": {"id": "ba_hi_crimson", "set": 0}}]},
            {"id": "eff:Two-Mask Shift red", "on": "always", "if": [{"read": "own.counter.ba_hi_crimson", "op": "==", "value": 0}], "do": [{"mod": {"crit": 12}}]},
            {"id": "eff:Two-Mask Shift pale", "on": "always", "if": [{"read": "own.counter.ba_hi_crimson", "op": "==", "value": 1}], "do": [{"mod": {"evade": 12}}]},
        ],
        counters=[{"id": "ba_hi_crimson", "cap": 2}],
    ),
    "Mask Flick": _dao_eff(
        "ba_hi",
        "+8% art speed.",
        [{"id": "eff:Mask Flick", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Stage Step": _dao_eff(
        "ba_hi",
        "+5% evade.",
        [{"id": "eff:Stage Step", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Paper Decoy Substitute": _dao_eff(
        "ba_hi",
        "When you are hit below 65% health, summon a Decoy to absorb the next strike (once per 12 s).",
        [{"id": "eff:Paper Decoy Substitute", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.65}], "limit": {"cooldown": 12.0}, "do": [{"decoy": {"hp_share": 0.15, "dur": 4}}]}],
    ),
    "Stage Veil": _dao_eff(
        "ba_hi",
        "When your decoy is struck, gain Veiled for 2 s.",
        [{"id": "eff:Stage Veil", "on": "decoy_struck", "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2}}]}],
    ),
    "Slip Into Wings": _dao_eff(
        "ba_hi",
        "+10% escape chance.",
        [{"id": "eff:Slip Into Wings", "on": "always", "do": [{"mod": {"escape": 10}}]}],
    ),
    "Mimic's Cue": _dao_eff(
        "ba_hi",
        "When the foe fires an art, gain +14% art speed and +10% accuracy for 3 s (once per 3 s).",
        [{"id": "eff:Mimic's Cue", "on": "foe_art_fired", "limit": {"cooldown": 3.0}, "do": [{"mod": {"art_speed": 14, "acc": 10, "for": 3}}]}],
    ),
    "Read the Cue": _dao_eff(
        "ba_hi",
        "+10% accuracy.",
        [{"id": "eff:Read the Cue", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Echoing Line": _dao_eff(
        "ba_hi",
        "When you evade an attack, gain +10% critical chance for 3 s.",
        [{"id": "eff:Echoing Line", "on": "evaded", "do": [{"mod": {"crit": 10, "for": 3}}]}],
    ),
    "Crimson Stage Climax": _dao_eff(
        "ba_hi",
        "While Veiled or right after evading, your next hit gains +22% critical chance and +20% critical damage.",
        [
            {"id": "eff:Crimson Stage Climax veiled", "on": "always", "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}], "do": [{"mod": {"crit": 22, "crit_mult": 20}}]},
            {"id": "eff:Crimson Stage Climax evade", "on": "evaded", "do": [{"mod": {"crit": 22, "crit_mult": 20, "for": 1}}]},
        ],
    ),
    "Sharp Brushline": _dao_eff(
        "ba_hi",
        "+6% critical chance.",
        [{"id": "eff:Sharp Brushline", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Startling Visage": _dao_eff(
        "ba_hi",
        "Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s).",
        [{"id": "eff:Startling Visage", "on": "crit", "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 1}}]}],
    ),
    "Curtain-Drop Feint": _dao_eff(
        "ba_hi",
        "At fight start, gain Veiled for 3 s and +15% art speed for 4 s.",
        [{"id": "eff:Curtain-Drop Feint", "on": "fight_start", "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}, {"mod": {"art_speed": 15, "for": 4}}]}],
    ),
    "Stagecraft": _world_eff(
        "ba_hi",
        "During sect and social missions, theatrical charm grants +10% mission income.",
        "missions",
    ),
    "Backstage Exit": _dao_eff(
        "ba_hi",
        "+8% escape chance.",
        [{"id": "eff:Backstage Exit", "on": "always", "do": [{"mod": {"escape": 8}}]}],
    ),
    "Hundred-Faced Stage Mask": _dao_eff(
        "ba_hi",
        "Every time you fire an art, toggle mask stance: Red Mask grants +20% critical chance and +15% damage; White Mask grants +16% evade and +15% art speed.",
        [
            {"id": "eff:Hundred-Faced inc", "on": "art_fired", "do": [{"counter": {"id": "ba_hi_cap_red", "add": 1}}]},
            {"id": "eff:Hundred-Faced wrap", "on": "art_fired", "if": [{"read": "own.counter.ba_hi_cap_red", "op": ">=", "value": 2}], "do": [{"counter": {"id": "ba_hi_cap_red", "set": 0}}]},
            {"id": "eff:Hundred-Faced red", "on": "always", "if": [{"read": "own.counter.ba_hi_cap_red", "op": "==", "value": 0}], "do": [{"mod": {"crit": 20, "dmg_more": 15}}]},
            {"id": "eff:Hundred-Faced white", "on": "always", "if": [{"read": "own.counter.ba_hi_cap_red", "op": "==", "value": 1}], "do": [{"mod": {"evade": 16, "art_speed": 15}}]},
            {"id": "eff:Hundred-Faced penalty", "on": "always", "do": [{"mod": {"L1": -12}}]},
        ],
        counters=[{"id": "ba_hi_cap_red", "cap": 2}],
    ),
    "Golden Cicada Sheds Its Shell": _dao_eff(
        "ba_hi",
        "When you drop below 50% health, summon a Decoy and gain Veiled for 3 s (once per fight).",
        [
            {"id": "eff:Golden Cicada proc", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "limit": {"per_fight": 1}, "do": [{"decoy": {"hp_share": 0.2, "dur": 4}}, {"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Golden Cicada penalty", "on": "always", "do": [{"mod": {"block": -25}}]},
        ],
    ),
    "Mirror the Foe's Stage": _dao_eff(
        "ba_hi",
        "When the foe fires an art, gain +18% art speed for 3 s and loose a free counter micro-hit (c_trig 0.35, once per 3 s).",
        [
            {"id": "eff:Mirror the Foe's Stage", "on": "foe_art_fired", "limit": {"cooldown": 3.0}, "do": [{"mod": {"art_speed": 18, "for": 3}}, {"free_hit": {"c_trig": 0.35, "dtype": "force"}}]},
            {"id": "eff:Mirror Stage penalty", "on": "always", "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),

    # ── 147. su_chron ─────────────────────────────────────────────────
    "Chronicle of Deeds": _dao_eff(
        "su_chron",
        "Gain 1 Annal stack whenever you land a hit or take a hit (cap 10); each stack grants +1.5% attack.",
        [
            {"id": "eff:Chronicle of Deeds hit", "on": "hit_landed", "do": [{"counter": {"id": "su_chron_annal", "add": 1}}]},
            {"id": "eff:Chronicle of Deeds taken", "on": "was_hit", "do": [{"counter": {"id": "su_chron_annal", "add": 1}}]},
            {"id": "eff:Chronicle of Deeds mod", "on": "always", "scale": {"read": "own.counter.su_chron_annal", "per": 1, "cap": 10}, "do": [{"mod": {"L2": 1.5}}]},
        ],
        counters=[{"id": "su_chron_annal", "cap": 10, "growing": True}],
    ),
    "Deep Ink": _dao_eff(
        "su_chron",
        "+10% accuracy.",
        [{"id": "eff:Deep Ink", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Retained Memory": _dao_eff(
        "su_chron",
        "+8% attack.",
        [{"id": "eff:Retained Memory", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Chronicle Verdict": _dao_eff(
        "su_chron",
        "At 8+ Annal stacks, your next art deals +26% damage and applies 1 Sundered stack for 4 s (once per 4 s).",
        [{"id": "eff:Chronicle Verdict", "on": "art_fired", "if": [{"read": "own.counter.su_chron_annal", "op": ">=", "value": 8}],
          "limit": {"cooldown": 4.0}, "do": [{"mod": {"dmg_more": 26, "for": 1}}, {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Weigh Merit and Fault": _dao_eff(
        "su_chron",
        "+12% critical damage.",
        [{"id": "eff:Weigh Merit and Fault", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Sharp Verdict": _dao_eff(
        "su_chron",
        "Your arts gain +10% armor penetration against Sundered foes.",
        [{"id": "eff:Sharp Verdict", "on": "art_fired", "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}], "do": [{"mod": {"pen": 10, "for": 1}}]}],
    ),
    "Learn From Every Blow": _dao_eff(
        "su_chron",
        "Each time you are hit, gain +3% defense and +3% all resistances for 5 s (stacks up to 4 times).",
        [
            {"id": "eff:Learn From Every Blow hit", "on": "was_hit", "do": [{"counter": {"id": "su_chron_lesson", "add": 1}}]},
            {"id": "eff:Learn From Every Blow mod", "on": "always", "scale": {"read": "own.counter.su_chron_lesson", "per": 1, "cap": 4}, "do": [{"mod": {"L4": 3, "resist": 3}}]},
        ],
        counters=[{"id": "su_chron_lesson", "cap": 4}],
    ),
    "Bamboo-Slip Armor": _dao_eff(
        "su_chron",
        "+10% defense.",
        [{"id": "eff:Bamboo-Slip Armor", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Endure and Record": _dao_eff(
        "su_chron",
        "+8% all resistances.",
        [{"id": "eff:Endure and Record", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unbroken Lineage": _dao_eff(
        "su_chron",
        "Gain +15% status resistance and restore 2% max linh lực whenever you fire an art at 5+ Annal stacks.",
        [
            {"id": "eff:Unbroken Lineage res", "on": "always", "do": [{"mod": {"status_resist": 15}}]},
            {"id": "eff:Unbroken Lineage qi", "on": "art_fired", "if": [{"read": "own.counter.su_chron_annal", "op": ">=", "value": 5}], "limit": {"cooldown": 2.0}, "do": [{"gain_qi": {"share_max": 0.02}}]},
        ],
    ),
    "Read the Annals": _dao_eff(
        "su_chron",
        "+10% max health.",
        [{"id": "eff:Read the Annals", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Compile Field Notes": _world_eff(
        "su_chron",
        "Recording ruins and lore grants +10% mission income.",
        "missions",
    ),
    "Unflinching Iron Brush": _dao_eff(
        "su_chron",
        "Your arts ignore 15% of enemy block and deal +12% damage while above 60% health.",
        [
            {"id": "eff:Unflinching Iron Brush block", "on": "always", "filter": {"kind": "art"}, "do": [{"mod": {"pierce": 15}}]},
            {"id": "eff:Unflinching Iron Brush dmg", "on": "art_fired", "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}], "do": [{"mod": {"dmg_more": 12, "for": 1}}]},
        ],
    ),
    "Rigid Tip": _dao_eff(
        "su_chron",
        "+10% armor penetration.",
        [{"id": "eff:Rigid Tip", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Mountain-Steady Heart": _dao_eff(
        "su_chron",
        "+12% timer resistance.",
        [{"id": "eff:Mountain-Steady Heart", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Iron Brush of the Annals": _dao_eff(
        "su_chron",
        "Gain 1 Annal stack whenever you land a hit or take a hit (cap 12); each stack grants +1.5% attack and +1.5% defense.",
        [
            {"id": "eff:Iron Brush hit", "on": "hit_landed", "do": [{"counter": {"id": "su_chron_cap_annal", "add": 1}}]},
            {"id": "eff:Iron Brush taken", "on": "was_hit", "do": [{"counter": {"id": "su_chron_cap_annal", "add": 1}}]},
            {"id": "eff:Iron Brush mod", "on": "always", "scale": {"read": "own.counter.su_chron_cap_annal", "per": 1, "cap": 12}, "do": [{"mod": {"L2": 1.5, "L4": 1.5}}]},
            {"id": "eff:Iron Brush penalty", "on": "always", "do": [{"mod": {"evade": -12}}]},
        ],
        counters=[{"id": "su_chron_cap_annal", "cap": 12, "growing": True}],
    ),
    "Clear Judgment of Merit and Fault": _dao_eff(
        "su_chron",
        "At 10+ Annal stacks, your next art consumes 8 stacks to deal +38% damage and apply 2 Sundered stacks for 4 s.",
        [
            {"id": "eff:Clear Judgment hit", "on": "hit_landed", "do": [{"counter": {"id": "su_chron_judg_annal", "add": 1}}]},
            {"id": "eff:Clear Judgment taken", "on": "was_hit", "do": [{"counter": {"id": "su_chron_judg_annal", "add": 1}}]},
            {"id": "eff:Clear Judgment proc", "on": "art_fired", "if": [{"read": "own.counter.su_chron_judg_annal", "op": ">=", "value": 10}],
             "do": [{"counter": {"id": "su_chron_judg_annal", "add": -8}}, {"mod": {"dmg_more": 38, "for": 1}}, {"status": {"target": "foe", "id": "sundered", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Clear Judgment penalty", "on": "always", "do": [{"mod": {"basic_speed": -12}}]},
        ],
        counters=[{"id": "su_chron_judg_annal", "cap": 10, "growing": True}],
    ),
    "History as a Mirror": _dao_eff(
        "su_chron",
        "Each time you are hit by a foe art, gain +8% all resistances for 5 s (stacks up to 3 times).",
        [
            {"id": "eff:History Mirror hit", "on": "was_hit", "filter": {"kind": "art"}, "do": [{"counter": {"id": "su_chron_mirror", "add": 1}}]},
            {"id": "eff:History Mirror mod", "on": "always", "scale": {"read": "own.counter.su_chron_mirror", "per": 1, "cap": 3}, "do": [{"mod": {"resist": 8}}]},
            {"id": "eff:History Mirror penalty", "on": "always", "do": [{"mod": {"crit": -8}}]},
        ],
        counters=[{"id": "su_chron_mirror", "cap": 3}],
    ),

    # ── 148. chiem_omen ───────────────────────────────────────────────
    "Auspicious Timing": _dao_eff(
        "chiem_omen",
        "Every 4 pulses, gain 1 Omen stack (cap 3); your next art consumes 1 stack for +25% critical chance and +15% critical damage.",
        [
            {"id": "eff:Auspicious Timing tick", "on": "pulse", "do": [{"counter": {"id": "chiem_omen_tick", "add": 1}}]},
            {"id": "eff:Auspicious Timing gain", "on": "pulse", "if": [{"read": "own.counter.chiem_omen_tick", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "chiem_omen_tick", "set": 0}}, {"counter": {"id": "chiem_omen_stack", "add": 1}}]},
            {"id": "eff:Auspicious Timing spend", "on": "art_fired", "if": [{"read": "own.counter.chiem_omen_stack", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "chiem_omen_stack", "add": -1}}, {"mod": {"crit": 25, "crit_mult": 15, "for": 1}}]},
        ],
        counters=[{"id": "chiem_omen_tick", "cap": 4, "growing": True}, {"id": "chiem_omen_stack", "cap": 3, "growing": True}],
    ),
    "Read the Line": _dao_eff(
        "chiem_omen",
        "+6% critical chance.",
        [{"id": "eff:Read the Line", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "With the Omen": _dao_eff(
        "chiem_omen",
        "+10% accuracy.",
        [{"id": "eff:With the Omen", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Ill Omen Weighs the Foe": _dao_eff(
        "chiem_omen",
        "Your arts have a 35% chance to inflict Afraid for 2 s (once per 4 s).",
        [{"id": "eff:Ill Omen Weighs the Foe", "on": "art_fired", "chance": 0.35, "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "afraid", "stacks": 1, "dur": 2}}]}],
    ),
    "Grim Forecast": _dao_eff(
        "chiem_omen",
        "Your critical strikes apply 1 Off-Guard stack for 1 s (once per 4 s).",
        [{"id": "eff:Grim Forecast", "on": "crit", "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 1}}]}],
    ),
    "Counter-Hexagram": _dao_eff(
        "chiem_omen",
        "+8% art speed.",
        [{"id": "eff:Counter-Hexagram", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Foresight Evades Harm": _dao_eff(
        "chiem_omen",
        "At fight start, gain +14% evade for 6 s; whenever you evade, gain +8% art speed for 3 s (once per 2 s).",
        [
            {"id": "eff:Foresight Evades start", "on": "fight_start", "do": [{"mod": {"evade": 14, "for": 6}}]},
            {"id": "eff:Foresight Evades dodge", "on": "evaded", "limit": {"cooldown": 2.0}, "do": [{"mod": {"art_speed": 8, "for": 3}}]},
        ],
    ),
    "Dodge the Omen": _dao_eff(
        "chiem_omen",
        "+6% evade.",
        [{"id": "eff:Dodge the Omen", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Half-Beat Ahead": _dao_eff(
        "chiem_omen",
        "When you evade, restore 2% max linh lực (once per 2 s).",
        [{"id": "eff:Half-Beat Ahead", "on": "evaded", "limit": {"cooldown": 2.0}, "do": [{"gain_qi": {"share_max": 0.02}}]}],
    ),
    "Celestial Pivot Protection": _dao_eff(
        "chiem_omen",
        "Gain +15% status resistance; once per fight, when a hit would drop you below 20% health, evade it instead.",
        [
            {"id": "eff:Celestial Pivot res", "on": "always", "do": [{"mod": {"status_resist": 15}}]},
            {"id": "eff:Celestial Pivot save", "on": "was_hit", "if": [{"read": "own.hp_share", "op": "<", "value": 0.2}], "limit": {"per_fight": 1}, "do": [{"refuse_down": {"heal_share": 0.05}}]},
        ],
    ),
    "Smooth Fortune": _dao_eff(
        "chiem_omen",
        "+10% status resistance.",
        [{"id": "eff:Smooth Fortune", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Travel Divination": _world_eff(
        "chiem_omen",
        "Divining omens before travel grants +10% encounter fortune.",
        "travel",
    ),
    "Invert the Hexagram": _dao_eff(
        "chiem_omen",
        "When you are hit by a critical strike, gain +15% evade and +15% critical chance for 3 s (once per 4 s).",
        [{"id": "eff:Invert the Hexagram", "on": "was_hit", "filter": {"is_crit": True}, "limit": {"cooldown": 4.0}, "do": [{"mod": {"evade": 15, "crit": 15, "for": 3}}]}],
    ),
    "Turn Bane to Boon": _dao_eff(
        "chiem_omen",
        "When afflicted with a debuff, restore 2% max health (once per 3 s).",
        [{"id": "eff:Turn Bane to Boon", "on": "status_applied", "limit": {"cooldown": 3.0}, "do": [{"heal": {"share_max": 0.02}}]}],
    ),
    "Turn the Wheel": _dao_eff(
        "chiem_omen",
        "+10% timer resistance.",
        [{"id": "eff:Turn the Wheel", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Six-Line Auspicious Omen": _dao_eff(
        "chiem_omen",
        "Every 5 pulses, gain 1 Auspicious Omen; your next art consumes it for a guaranteed critical strike and +25% critical damage.",
        [
            {"id": "eff:Six-Line tick", "on": "pulse", "do": [{"counter": {"id": "chiem_cap_tick", "add": 1}}]},
            {"id": "eff:Six-Line gain", "on": "pulse", "if": [{"read": "own.counter.chiem_cap_tick", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "chiem_cap_tick", "set": 0}}, {"counter": {"id": "chiem_cap_omen", "add": 1}}]},
            {"id": "eff:Six-Line spend", "on": "art_fired", "if": [{"read": "own.counter.chiem_cap_omen", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "chiem_cap_omen", "add": -1}}, {"mod": {"sure_crit": True, "crit_mult": 25, "for": 1}}]},
            {"id": "eff:Six-Line penalty", "on": "always", "filter": {"kind": "basic"}, "do": [{"mod": {"crit_cap_to": 0}}]},
        ],
        counters=[{"id": "chiem_cap_tick", "cap": 5, "growing": True}, {"id": "chiem_cap_omen", "cap": 2, "growing": True}],
    ),
    "Ill Omen at the Gate": _dao_eff(
        "chiem_omen",
        "When you evade an attack, inflict Afraid and Off-Guard on the foe for 2 s (once per 4 s).",
        [
            {"id": "eff:Ill Omen Gate", "on": "evaded", "limit": {"cooldown": 4.0},
             "do": [{"status": {"target": "foe", "id": "afraid", "stacks": 1, "dur": 2}}, {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Ill Omen penalty", "on": "always", "do": [{"mod": {"L1": -10}}]},
        ],
    ),
    "Extremity Turns to Harmony": _dao_eff(
        "chiem_omen",
        "When you are hit by a critical strike or afflicted with a debuff, gain +20% evade and +15% all resistances for 3 s (once per 4 s).",
        [
            {"id": "eff:Extremity crit", "on": "was_hit", "filter": {"is_crit": True}, "limit": {"cooldown": 4.0}, "do": [{"mod": {"evade": 20, "resist": 15, "for": 3}}]},
            {"id": "eff:Extremity debuff", "on": "status_applied", "limit": {"cooldown": 4.0}, "do": [{"mod": {"evade": 20, "resist": 15, "for": 3}}]},
            {"id": "eff:Extremity penalty", "on": "always", "do": [{"mod": {"heal_taken": -18}}]},
        ],
    ),

    # ── 149. dieu_carve ───────────────────────────────────────────────
    "Armor-Chiseling Blow": _dao_eff(
        "dieu_carve",
        "Your hits apply 1 Eroded stack to the foe for 4 s (once per 1.2 s).",
        [{"id": "eff:Armor-Chiseling Blow", "on": "hit_landed", "limit": {"cooldown": 1.2}, "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]}],
    ),
    "Keen Chisel": _dao_eff(
        "dieu_carve",
        "+10% armor penetration.",
        [{"id": "eff:Keen Chisel", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Trim the Edge": _dao_eff(
        "dieu_carve",
        "+8% pierce.",
        [{"id": "eff:Trim the Edge", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Living Stone Poise": _dao_eff(
        "dieu_carve",
        "Gain +14% defense and +10% body shield; you cannot be pushed out of stance.",
        [{"id": "eff:Living Stone Poise", "on": "always", "do": [{"mod": {"L4": 14, "unmoved": True}}]}],
    ),
    "Monolith": _dao_eff(
        "dieu_carve",
        "+10% defense.",
        [{"id": "eff:Monolith", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Jade Glaze": _dao_eff(
        "dieu_carve",
        "+10% block rating.",
        [{"id": "eff:Jade Glaze", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Carve Jade to Form": _dao_eff(
        "dieu_carve",
        "Every 3rd hit deals +18% damage and ignores block.",
        [
            {"id": "eff:Carve Jade add", "on": "hit_landed", "do": [{"counter": {"id": "dieu_carve_hit", "add": 1}}]},
            {"id": "eff:Carve Jade proc", "on": "hit_landed", "if": [{"read": "own.counter.dieu_carve_hit", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "dieu_carve_hit", "set": 0}}, {"mod": {"dmg_more": 18, "ignore_block": True, "for": 1}}]},
        ],
        counters=[{"id": "dieu_carve_hit", "cap": 3, "growing": True}],
    ),
    "Fine Hone": _dao_eff(
        "dieu_carve",
        "+10% accuracy.",
        [{"id": "eff:Fine Hone", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Select Raw Jade": _world_eff(
        "dieu_carve",
        "During artifact refining, carving precision grants +10% grade-up chance.",
        "refining",
    ),
    "Stone Statue Recoil": _dao_eff(
        "dieu_carve",
        "When you block an attack, apply 1 Eroded stack to the attacker and gain a 4% max health ward shield (once per 2 s).",
        [{"id": "eff:Stone Statue Recoil", "on": "blocked", "limit": {"cooldown": 2.0}, "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}, {"shield": {"share_max": 0.04}}]}],
    ),
    "Stone Core": _dao_eff(
        "dieu_carve",
        "+10% max health.",
        [{"id": "eff:Stone Core", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Still Form": _dao_eff(
        "dieu_carve",
        "+10% status resistance while shielded.",
        [{"id": "eff:Still Form", "on": "always", "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}], "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Ward-Cracking Chisel": _dao_eff(
        "dieu_carve",
        "Your hits gain +20% ward bypass and apply 1 Rift stack for 3 s (once per 1.5 s).",
        [
            {"id": "eff:Ward-Cracking bypass", "on": "always", "do": [{"mod": {"bypass": 20}}]},
            {"id": "eff:Ward-Cracking rift", "on": "hit_landed", "limit": {"cooldown": 1.5}, "do": [{"status": {"target": "foe", "id": "rift", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Carve the Seam": _dao_eff(
        "dieu_carve",
        "+12% ward bypass.",
        [{"id": "eff:Carve the Seam", "on": "always", "do": [{"mod": {"bypass": 12}}]}],
    ),
    "Heavy Mallet": _dao_eff(
        "dieu_carve",
        "+8% attack.",
        [{"id": "eff:Heavy Mallet", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "One Chisel, One Form": _dao_eff(
        "dieu_carve",
        "Every hit applies 1 Eroded stack (cap 5, 4 s) and deals +4% more damage per Eroded stack on the foe.",
        [
            {"id": "eff:One Chisel apply", "on": "hit_landed", "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
            {"id": "eff:One Chisel scale", "on": "always", "scale": {"read": "foe.status.eroded", "per": 1, "cap": 5}, "do": [{"mod": {"dmg_more": 4}}]},
            {"id": "eff:One Chisel penalty", "on": "always", "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Unmoved Living Stone": _dao_eff(
        "dieu_carve",
        "Gain +22% defense and +15% body shield; while you have a shield, gain +25% status resistance.",
        [
            {"id": "eff:Unmoved Stone def", "on": "always", "do": [{"mod": {"L4": 22}}]},
            {"id": "eff:Unmoved Stone res", "on": "always", "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}], "do": [{"mod": {"status_resist": 25}}]},
            {"id": "eff:Unmoved Stone penalty", "on": "always", "do": [{"mod": {"art_speed": -10}}]},
        ],
    ),
    "Shatter Jade, Break the Idol": _dao_eff(
        "dieu_carve",
        "Your hits gain +30% ward bypass and deal +20% more damage against shielded foes.",
        [
            {"id": "eff:Shatter Jade bypass", "on": "always", "do": [{"mod": {"bypass": 30}}]},
            {"id": "eff:Shatter Jade dmg", "on": "hit_landed", "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}], "do": [{"mod": {"dmg_more": 20, "for": 1}}]},
            {"id": "eff:Shatter Jade penalty", "on": "always", "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),

    # ── 150. chiet_cat ────────────────────────────────────────────────
    "Buff-Severing Cut": _dao_eff(
        "chiet_cat",
        "Your critical strikes strip 1 buff from the foe (once per 3 s).",
        [{"id": "eff:Buff-Severing Cut", "on": "crit", "limit": {"cooldown": 3.0}, "do": [{"strip": {"count": 1}}]}],
    ),
    "Keen Shears": _dao_eff(
        "chiet_cat",
        "+10% accuracy.",
        [{"id": "eff:Keen Shears", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Strike the Seam": _dao_eff(
        "chiet_cat",
        "Deal +10% more damage to foes with no active buffs.",
        [{"id": "eff:Strike the Seam", "on": "always", "if": [{"read": "foe.buff_elements", "op": "==", "value": 0}], "do": [{"mod": {"dmg_more": 10}}]}],
    ),
    "Channel-Breaking Cut": _dao_eff(
        "chiet_cat",
        "Every 4th art inflicts Silence for 2 s on the foe.",
        [
            {"id": "eff:Channel-Breaking add", "on": "art_fired", "do": [{"counter": {"id": "chiet_cat_art", "add": 1}}]},
            {"id": "eff:Channel-Breaking proc", "on": "art_fired", "if": [{"read": "own.counter.chiet_cat_art", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "chiet_cat_art", "set": 0}}, {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}]},
        ],
        counters=[{"id": "chiet_cat_art", "cap": 4, "growing": True}],
    ),
    "Decisive Cut": _dao_eff(
        "chiet_cat",
        "+8% art speed.",
        [{"id": "eff:Decisive Cut", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Clip the Breath": _dao_eff(
        "chiet_cat",
        "Your arts apply 1 Heavy Breath stack for 3 s (once per 4 s).",
        [{"id": "eff:Clip the Breath", "on": "art_fired", "limit": {"cooldown": 4.0}, "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "dur": 3}}]}],
    ),
    "Timer-Severing Poise": _dao_eff(
        "chiet_cat",
        "Every 4 pulses, cleanse 1 ongoing tick or debuff from yourself.",
        [
            {"id": "eff:Timer-Severing tick", "on": "pulse", "do": [{"counter": {"id": "chiet_cat_cleanse", "add": 1}}]},
            {"id": "eff:Timer-Severing proc", "on": "pulse", "if": [{"read": "own.counter.chiet_cat_cleanse", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "chiet_cat_cleanse", "set": 0}}, {"cleanse": {"count": 1}}]},
        ],
        counters=[{"id": "chiet_cat_cleanse", "cap": 4, "growing": True}],
    ),
    "Unentangled": _dao_eff(
        "chiet_cat",
        "+15% timer resistance.",
        [{"id": "eff:Unentangled", "on": "always", "do": [{"mod": {"timer_resist": 15}}]}],
    ),
    "Clean Incision": _dao_eff(
        "chiet_cat",
        "+10% status resistance.",
        [{"id": "eff:Clean Incision", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Surgical Single Cut": _dao_eff(
        "chiet_cat",
        "Your arts gain +12% critical chance and +12% armor penetration.",
        [{"id": "eff:Surgical Single Cut", "on": "always", "filter": {"kind": "art"}, "do": [{"mod": {"crit": 12, "pen": 12}}]}],
    ),
    "Hairline Accuracy": _dao_eff(
        "chiet_cat",
        "+6% critical chance.",
        [{"id": "eff:Hairline Accuracy", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Prune the Branch": _world_eff(
        "chiet_cat",
        "During herb gathering, clean pruning yields +10% herb growth.",
        "herb_field",
    ),
    "Sever Without Trace": _dao_eff(
        "chiet_cat",
        "When you cleanse a debuff or strip a buff, gain +12% damage for 3 s (once per 3 s).",
        [{"id": "eff:Sever Without Trace", "on": "cleansed", "limit": {"cooldown": 3.0}, "do": [{"mod": {"dmg_more": 12, "for": 3}}]}],
    ),
    "Cut the Trail": _dao_eff(
        "chiet_cat",
        "+10% escape chance.",
        [{"id": "eff:Cut the Trail", "on": "always", "do": [{"mod": {"escape": 10}}]}],
    ),
    "No Lingering Debt": _dao_eff(
        "chiet_cat",
        "+10% armor penetration.",
        [{"id": "eff:No Lingering Debt", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "One Cut Severs All Buffs": _dao_eff(
        "chiet_cat",
        "Your arts strip 1 buff from the foe (once per 3 s) and deal +15% more damage if a buff was stripped.",
        [
            {"id": "eff:One Cut strip", "on": "art_fired", "limit": {"cooldown": 3.0}, "do": [{"strip": {"count": 1}}, {"mod": {"dmg_more": 15, "for": 1}}]},
            {"id": "eff:One Cut penalty", "on": "always", "do": [{"mod": {"no_gain_on_hit": True}}]},
        ],
    ),
    "Sever the Channel": _dao_eff(
        "chiet_cat",
        "Every 3rd art inflicts Silence for 2 s and Sealed Meridian for 2 s on the foe.",
        [
            {"id": "eff:Sever Channel add", "on": "art_fired", "do": [{"counter": {"id": "chiet_cat_cap_art", "add": 1}}]},
            {"id": "eff:Sever Channel proc", "on": "art_fired", "if": [{"read": "own.counter.chiet_cat_cap_art", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "chiet_cat_cap_art", "set": 0}}, {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}, {"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Sever Channel penalty", "on": "always", "do": [{"mod": {"L5": -12}}]},
        ],
        counters=[{"id": "chiet_cat_cap_art", "cap": 3, "growing": True}],
    ),
    "Cut Ongoing Timers": _dao_eff(
        "chiet_cat",
        "Gain +25% timer resistance; when you land a critical strike, cleanse 1 ongoing tick or debuff from yourself (once per 3 s).",
        [
            {"id": "eff:Cut Timers res", "on": "always", "do": [{"mod": {"timer_resist": 25}}]},
            {"id": "eff:Cut Timers cleanse", "on": "crit", "limit": {"cooldown": 3.0}, "do": [{"cleanse": {"count": 1}}]},
            {"id": "eff:Cut Timers penalty", "on": "always", "filter": {"kind": "tick"}, "do": [{"mod": {"dmg_more": -25}}]},
        ],
    ),
}


L10N_VI_DAO: dict[str, dict[str, str]] = {
    "thi_verse": {
        "name": "Thi Đạo",
        "title": "Thi Vận Nhập Hồn",
        "gloss": "Đạo của Thi Ca",
        "summary": "Nhịp điệu tứ cú dồn sức cho chiêu thứ tư bùng nổ uy lực, hồi linh lực và bạo kích sắc bén.",
    },
    "tra": {
        "name": "Trà Đạo",
        "title": "Tam Phẩm Thanh Trà",
        "gloss": "Đạo của Trà Lễ",
        "summary": "Ba tuần trà tuần tự: tuần đầu đắng tỉnh thần, tuần hai thuần hậu vững thế, tuần ba hồi phục an tâm.",
    },
    "huong": {
        "name": "Hương Đạo",
        "title": "Thanh Hương Định Thần",
        "gloss": "Đạo của Trầm Hương",
        "summary": "Làn khói trầm làm mờ mắt địch, nuôi dưỡng hồi phục và hộ hồn ổn định cùng tâm trí thanh minh.",
    },
    "ba_hi": {
        "name": "Bá Hí Đạo",
        "title": "Bách Diện Hí Trường",
        "gloss": "Đạo của Mặt Nạ Hí Kịch",
        "summary": "Xoay chuyển mặt nạ theo từng chiêu, dùng thế thân giấy và màn sương đánh lạc hướng cùng nhịp nhại phản đòn.",
    },
    "su_chron": {
        "name": "Sử Đạo",
        "title": "Sử Bút Ghi Công Tội",
        "gloss": "Đạo của Sử Ký",
        "summary": "Ghi chép mọi đòn đánh và đòn chịu vào thẻ sử để tụ thế phán quyết nặng nề cùng ý chí bất khuất.",
    },
    "chiem_omen": {
        "name": "Chiêm Bốc Đạo",
        "title": "Lục Hào Tiên Tri",
        "gloss": "Đạo của Quẻ Bói",
        "summary": "Xoay chuyển cát hung sáu hào, tích tầng tiên tri cho đòn bạo kích tất trúng và né tránh linh hoạt.",
    },
    "dieu_carve": {
        "name": "Điêu Khắc Đạo",
        "title": "Nhất Đao Tạc Ngọc",
        "gloss": "Đạo của Điêu Khắc",
        "summary": "Đục gọt từng lớp giáp và hộ tráo của địch qua mỗi đòn, đồng thời giữ thân pháp vững chãi như ngọc đá.",
    },
    "chiet_cat": {
        "name": "Chiết Đoạn Đạo",
        "title": "Nhất Đao Đoạn Duyên",
        "gloss": "Đạo của Cắt Đứt",
        "summary": "Tước bỏ tầng tăng cường của địch, cắt ngang chiêu đang vận và đoạn tuyệt các hiệu ứng kéo dài.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "thi_verse": {
        "name": "Way of Inscribed Verse",
        "title": "Poetic Cadence Entering the Soul",
        "gloss": "Way of Inscribed Verse",
        "summary": "Metered four-line art cadence crowning the fourth art with poetic burst, linh lực restoration, and crisp critical strikes.",
    },
    "tra": {
        "name": "Way of the Tea Ceremony",
        "title": "Three Steepings of Pure Tea",
        "gloss": "Way of the Tea Ceremony",
        "summary": "Three steepings progression: bitter early awakening, mellow mid-fight steadiness, and calm late-fight restoration.",
    },
    "huong": {
        "name": "Way of Sacred Incense",
        "title": "Pure Incense Anchoring the Spirit",
        "gloss": "Way of Sacred Incense",
        "summary": "Lingering aromatic mist that fogs foes, builds slow steady soul and regeneration buffers, and sharpens mental clarity.",
    },
    "ba_hi": {
        "name": "Way of the Painted Mask",
        "title": "Hundred-Faced Grand Stage",
        "gloss": "Way of the Painted Mask",
        "summary": "Theatrical mask-stance shifts, paper-decoy and veiled misdirection, and mimicry counter-rhythms.",
    },
    "su_chron": {
        "name": "Way of the Living Chronicle",
        "title": "Annals Recording Merit and Fault",
        "gloss": "Way of the Living Chronicle",
        "summary": "Records hits dealt and taken into chronicle annal counters that empower weighted judgment arts and iron-willed resilience.",
    },
    "chiem_omen": {
        "name": "Way of Hexagrams & Omens",
        "title": "Six-Line Foresight",
        "gloss": "Way of Hexagrams & Omens",
        "summary": "Auspicious and inauspicious hexagram shifts, counted-meter foresight, guaranteed omen crits, and fortune-turning evasion.",
    },
    "dieu_carve": {
        "name": "Way of Living Sculpture",
        "title": "One Chisel Carves the Jade",
        "gloss": "Way of Living Sculpture",
        "summary": "Chisel away enemy armor and ward with every blow while cultivating unmoved jade-and-stone poise.",
    },
    "chiet_cat": {
        "name": "Way of Clean Severance",
        "title": "One Cut Severs All Ties",
        "gloss": "Way of Clean Severance",
        "summary": "Surgically strip enemy buffs, break channeling arts with silence, and sever ongoing timers and lingering curses.",
    },
}


L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # 143. thi_verse
    "Four-Line Cadence": {"name": "Tứ Cú Điệp Vận", "summary": "Mỗi công pháp cộng 1 tầng Tứ Cú (tối đa 4); ở tầng 4, tiêu hao toàn bộ để chiêu đó gây thêm 28% sát thương và hồi 6% linh lực tối đa."},
    "Opening Brushstroke": {"name": "Đề Thi Khởi Bút", "summary": "Tăng 10% tốc độ thi triển công pháp trong 6 giây đầu giao chiến."},
    "Quatrain Beat": {"name": "Nhịp Tứ Tuyệt", "summary": "Tăng 8% tốc độ thi triển công pháp."},
    "Balanced Tone Meter": {"name": "Bình Trắc Điều Khí", "summary": "Mỗi công pháp thi triển giảm 12% tiêu hao linh lực của chiêu kế tiếp và tăng 6% tốc độ công pháp trong 3 giây (tối đa 2 tầng)."},
    "Light Cadence": {"name": "Tiết Tấu Nhẹ", "summary": "Giảm 8% tiêu hao linh lực công pháp."},
    "Graceful Echo": {"name": "Dư Âm Thanh Nhã", "summary": "Tăng 10% hồi phục linh lực."},
    "Poem-Eye Strike": {"name": "Thi Nhãn Phá Đề", "summary": "Công pháp của ngươi tăng 14% tỷ lệ bạo kích và 20% sát thương bạo kích."},
    "Pearl Diction": {"name": "Tự Châu", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Sharp Ink Intent": {"name": "Ý Bút Sắc", "summary": "Tăng 12% sát thương bạo kích."},
    "Rhyme-Born Inspiration": {"name": "Vịnh Khí Sinh Linh", "summary": "Khi công pháp đánh ra bạo kích, hồi 4% linh lực tối đa (mỗi 2 giây tối đa 1 lần)."},
    "Recital Nourishes Spirit": {"name": "Ngâm Vịnh Dưỡng Thần", "summary": "Tăng 8% linh lực tối đa."},
    "Verse Clears the Mind": {"name": "Độc Thư Minh Tâm", "summary": "Khi lĩnh hội công pháp mới, tăng 12% tiến độ thông thạo."},
    "Heaven-Startling Couplet": {"name": "Tuyệt Cú Kinh Thiên", "summary": "Công pháp đánh vào mục tiêu dưới 50% khí huyết gây thêm 18% sát thương."},
    "Deep After-Rhyme": {"name": "Hậu Vận Sâu", "summary": "Khi kẻ địch xuống dưới 35% khí huyết, tăng 12% tốc độ công pháp trong 4 giây (mỗi trận 1 lần)."},
    "Sheathe the Brush": {"name": "Thu Bút", "summary": "Tăng 10% sát thương bạo kích khi linh lực trên 70%."},
    "Four Lines Complete the Poem": {"name": "Tứ Cú Thành Chương", "summary": "Mỗi công pháp thứ 4 tung thêm một đòn bút khí phụ và tăng 15% tốc độ công pháp trong 4 giây, nhưng đòn đánh thường giảm 20% sát thương."},
    "One Word Settles Heaven and Earth": {"name": "Nhất Tự Định Càn Khôn", "summary": "Bạo kích từ công pháp gây Sơ Hở trong 3 giây (mỗi 4 giây 1 lần) và tăng 20% sát thương bạo kích, nhưng tiêu hao linh lực tăng 12%."},
    "Peerless Closing Couplet": {"name": "Tuyệt Cú Vô Song", "summary": "Công pháp đánh mục tiêu dưới 40% khí huyết gây thêm 25% sát thương và hồi 4% linh lực tối đa, nhưng khí huyết tối đa giảm 10%."},

    # 144. tra
    "First Steep Awakening": {"name": "Nhất Thủy Tẩy Trần", "summary": "Đầu trận hóa giải 1 trạng thái bất lợi, tăng 12% độ chính xác và 10% tốc độ công pháp trong 8 giây."},
    "Bitter First Sip": {"name": "Đắng Đầu Môi", "summary": "Tăng 10% kháng trạng thái."},
    "Warm Kettle Steam": {"name": "Khí Ấm Lò Trà", "summary": "Tăng 10% hồi phục linh lực."},
    "Second Steep Steadiness": {"name": "Nhị Trà Dưỡng Chính", "summary": "Mỗi nhịp cộng 1 tầng Ủ Trà (tối đa 6); mỗi tầng tăng 2% kháng tính và 2% hiệu lực hồi phục."},
    "Rich Second Pour": {"name": "Nước Hai Đậm", "summary": "Tăng 8% khí huyết tối đa."},
    "Hold the Warmth": {"name": "Giữ Nhiệt", "summary": "Tăng 10% hồi phục khí huyết."},
    "Third Steep Restoration": {"name": "Tam Dư Hồi Xuân", "summary": "Mỗi 4 nhịp hồi phục 3% khí huyết tối đa và 3% linh lực tối đa."},
    "Final Bowl": {"name": "Chén Trà Cuối", "summary": "Tăng 12% hiệu lực hồi phục."},
    "Sweet Dew": {"name": "Cam Lộ Thấm Tâm", "summary": "Tăng 12% lượng hồi phục nhận vào khi khí huyết dưới 50%."},
    "Still Water Without Ripples": {"name": "Tĩnh Thủy Vô Ba", "summary": "Tăng 15% kháng trạng thái và 15% kháng thời hạn khi khí huyết trên 50%."},
    "Settle the Dregs": {"name": "Lắng Cặn", "summary": "Tăng 8% kháng trạng thái."},
    "Tea Meditation": {"name": "Ngồi Thiền Pha Trà", "summary": "Khi bế quan, nghi thức trà đạo giúp giảm 15% tích tụ tâm ma."},
    "Water and Fire in Harmony": {"name": "Thủy Hỏa Tương Tế", "summary": "Khi hồi phục khí huyết, nhận hộ tráo bằng 4% khí huyết tối đa (mỗi 3 giây 1 lần)."},
    "Measured Boil": {"name": "Nước Sôi Vừa Độ", "summary": "Tăng 10% hiệu lực hồi phục khi linh lực trên 60%."},
    "Select the Leaf": {"name": "Tuyển Lá Trà", "summary": "Khi luyện đan hoặc nấu trà, tăng 10% tỷ lệ ra phẩm chất cao."},
    "Bitterness Ends, Sweetness Comes": {"name": "Khổ Tận Cam Lai", "summary": "Sau 10 nhịp giao chiến, hóa giải 2 bất lợi và tăng 18% kháng tính cùng 20% hồi phục suốt trận, nhưng 6 nhịp đầu gây ít hơn 12% sát thương."},
    "Warm Water Nourishes the Spirit": {"name": "Ôn Thủy Dưỡng Thần", "summary": "Mỗi 3 nhịp hồi 2,5% khí huyết và 2,5% linh lực tối đa, nhưng tốc độ đánh thường giảm 15%."},
    "One Bowl Clears the Heart": {"name": "Nhất Oản Thanh Tâm", "summary": "Khi khí huyết xuống dưới 40%, lập tức hồi 16% khí huyết tối đa và nhận hộ tráo 12% khí huyết (mỗi trận 1 lần), nhưng tỷ lệ bạo kích không vượt quá 25%."},

    # 145. huong
    "Azure Smoke Haze": {"name": "Thanh Khói Nhiễu Tầm", "summary": "Đầu trận gây 3 tầng Mờ Mắt lên địch trong 6 giây và tăng 10% né tránh."},
    "Faint Agarwood": {"name": "Mùi Trầm Nhẹ", "summary": "Tăng 6% né tránh."},
    "Smoke Veil": {"name": "Làn Khói Che Thân", "summary": "Khi né tránh đòn đánh, gây 1 tầng Mờ Mắt lên địch trong 3 giây."},
    "Clarity of Sacred Incense": {"name": "Định Hương Minh Tâm", "summary": "Mỗi 5 nhịp hóa giải 1 bất lợi và tăng 8% kháng trạng thái trong 4 giây."},
    "Banish Distraction": {"name": "Khử Tà", "summary": "Tăng 10% kháng trạng thái."},
    "Quiet Intent": {"name": "Ý Tĩnh", "summary": "Tăng 8% thần thức."},
    "Censer Mist Buffer": {"name": "Lư Hương Tích Khí", "summary": "Mỗi 2 nhịp cộng 1 tầng Khói Hương (tối đa 6); mỗi tầng tăng 2% hồi phục linh lực và 2% hồi phục khí huyết."},
    "Warm Ash": {"name": "Tro Ấm", "summary": "Tăng 12% hồi phục khí huyết."},
    "Slender Smoke Thread": {"name": "Dây Khói Mảnh", "summary": "Tăng 12% hồi phục linh lực."},
    "Soul-Returning Censer": {"name": "Hoàn Hồn Tụ Phách", "summary": "Tăng 18% kháng hồn; khi chịu sát thương hồn, nhận hộ tráo 5% khí huyết tối đa (mỗi 3 giây 1 lần)."},
    "Soul-Calming Scent": {"name": "Hương Trấn Hồn", "summary": "Tăng 10% kháng hồn."},
    "Gather Spirit": {"name": "Tụ Linh Hồn", "summary": "Tăng 8% sát thương hồn."},
    "Tranquil Incense Ward": {"name": "Thiền Hương Hộ Thể", "summary": "Khi đang có hộ tráo, tăng 12% kháng tính và 8% né tránh."},
    "Chamber Incense": {"name": "Khói Tỏa Tĩnh Thất", "summary": "Khi bế quan, đốt trầm hương giúp tăng 10% độ ổn định đột phá."},
    "Measured Breath": {"name": "Hơi Thở Đều", "summary": "Hồi 2% linh lực tối đa mỗi khi hóa giải một bất lợi."},
    "Aromatic Mist Veils the Senses": {"name": "Hương Vụ Mê Tâm", "summary": "Mỗi nhịp gây 1 tầng Mờ Mắt lên địch (tối đa 8) và tăng 2% né tránh theo mỗi tầng (tối đa 16%), nhưng sát thương vật lý giảm 15%."},
    "Pure Scent Quiets Stray Thoughts": {"name": "Thanh Tâm Diệt Tạp Niệm", "summary": "Mỗi 4 nhịp hóa giải 1 bất lợi và hồi 4% linh lực tối đa, nhưng tiêu hao linh lực tăng 10%."},
    "Censer Anchors the Soul": {"name": "An Hồn Định Phách", "summary": "Tăng 25% kháng hồn; khi chịu sát thương hồn, hồi 4% khí huyết và nhận hộ tráo 6% khí huyết (mỗi 3 giây 1 lần), nhưng tỷ lệ đỡ đòn giảm 20%."},

    # 146. ba_hi
    "Two-Mask Shift": {"name": "Nhị Diện Luân Chuyển", "summary": "Mỗi công pháp thi triển đổi thế mặt nạ: Mặt Đỏ tăng 12% bạo kích; Mặt Trắng tăng 12% né tránh."},
    "Mask Flick": {"name": "Xoay Mặt Nạ", "summary": "Tăng 8% tốc độ công pháp."},
    "Stage Step": {"name": "Bước Hí", "summary": "Tăng 5% né tránh."},
    "Paper Decoy Substitute": {"name": "Giấy Nhân Thế Mạng", "summary": "Khi trúng đòn dưới 65% khí huyết, triệu hồi hình nhân thế thân đỡ đòn kế tiếp (mỗi 12 giây 1 lần)."},
    "Stage Veil": {"name": "Màn Sương Sân Khấu", "summary": "Khi thế thân bị đánh trúng, nhận trạng thái Ẩn Màn trong 2 giây."},
    "Slip Into Wings": {"name": "Lẩn Bóng", "summary": "Tăng 10% tỷ lệ đào thoát."},
    "Mimic's Cue": {"name": "Học Lỏm Chiêu Thức", "summary": "Khi địch thi triển công pháp, tăng 14% tốc độ công pháp và 10% độ chính xác trong 3 giây (mỗi 3 giây 1 lần)."},
    "Read the Cue": {"name": "Đoán Chiêu", "summary": "Tăng 10% độ chính xác."},
    "Echoing Line": {"name": "Nhại Tiếng", "summary": "Khi né tránh đòn đánh, tăng 10% tỷ lệ bạo kích trong 3 giây."},
    "Crimson Stage Climax": {"name": "Huyết Trang Đoạt Mục", "summary": "Khi đang có Ẩn Màn hoặc vừa né tránh, đòn kế tiếp tăng 22% bạo kích và 20% sát thương bạo kích."},
    "Sharp Brushline": {"name": "Nét Vẽ Sắc", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Startling Visage": {"name": "Sắc Mặt Kinh Hồn", "summary": "Đòn bạo kích gây 1 tầng Lộ Sơ Hở trong 1 giây (mỗi 4 giây 1 lần)."},
    "Curtain-Drop Feint": {"name": "Hạ Màn Bất Ngờ", "summary": "Đầu trận nhận Ẩn Màn trong 3 giây và tăng 15% tốc độ công pháp trong 4 giây."},
    "Stagecraft": {"name": "Khéo Ăn Nói", "summary": "Trong các nhiệm vụ tông môn và giao tế, tăng 10% thu nhập nhiệm vụ."},
    "Backstage Exit": {"name": "Lối Thoát Kín", "summary": "Tăng 8% tỷ lệ đào thoát."},
    "Hundred-Faced Stage Mask": {"name": "Bách Biến Hí Diện", "summary": "Mỗi công pháp đổi thế mặt nạ: Mặt Đỏ tăng 20% bạo kích và 15% sát thương; Mặt Trắng tăng 16% né tránh và 15% tốc độ công pháp, nhưng khí huyết tối đa giảm 12%."},
    "Golden Cicada Sheds Its Shell": {"name": "Kim Thiền Thoát Xác", "summary": "Khi khí huyết xuống dưới 50%, triệu hồi thế thân và nhận Ẩn Màn trong 3 giây (mỗi trận 1 lần), nhưng tỷ lệ đỡ đòn giảm 25%."},
    "Mirror the Foe's Stage": {"name": "Dĩ Bỉ Chi Đạo", "summary": "Khi địch thi triển công pháp, tăng 18% tốc độ công pháp trong 3 giây và tung 1 đòn phản kích phụ (mỗi 3 giây 1 lần), nhưng lượng hồi phục nhận vào giảm 20%."},

    # 147. su_chron
    "Chronicle of Deeds": {"name": "Nhật Ký Chiến Công", "summary": "Mỗi đòn đánh trúng hoặc chịu đòn cộng 1 tầng Thẻ Sử (tối đa 10); mỗi tầng tăng 1,5% công kích."},
    "Deep Ink": {"name": "Mực Đậm", "summary": "Tăng 10% độ chính xác."},
    "Retained Memory": {"name": "Ghi Nhớ", "summary": "Tăng 8% công kích."},
    "Chronicle Verdict": {"name": "Sử Bút Định Án", "summary": "Khi có từ 8 tầng Thẻ Sử trở lên, công pháp kế tiếp gây thêm 26% sát thương và gây 1 tầng Phá Giáp trong 4 giây (mỗi 4 giây 1 lần)."},
    "Weigh Merit and Fault": {"name": "Cân Công Tội", "summary": "Tăng 12% sát thương bạo kích."},
    "Sharp Verdict": {"name": "Án Văn Sắc", "summary": "Công pháp tăng 10% xuyên giáp khi đánh vào mục tiêu đang bị Phá Giáp."},
    "Learn From Every Blow": {"name": "Ôn Cố Tri Tân", "summary": "Mỗi lần chịu đòn tăng 3% phòng ngự và 3% kháng tính trong 5 giây (tối đa 4 tầng)."},
    "Bamboo-Slip Armor": {"name": "Giáp Thẻ Tre", "summary": "Tăng 10% phòng ngự."},
    "Endure and Record": {"name": "Chịu Đòn Ghi Nhớ", "summary": "Tăng 8% kháng tính."},
    "Unbroken Lineage": {"name": "Văn Mạch Bất Tuyệt", "summary": "Tăng 15% kháng trạng thái và hồi 2% linh lực tối đa khi thi triển công pháp ở mức 5+ tầng Thẻ Sử."},
    "Read the Annals": {"name": "Đọc Sử Minh Trí", "summary": "Tăng 10% khí huyết tối đa."},
    "Compile Field Notes": {"name": "Biên Soạn Dã Sử", "summary": "Ghi chép di tích và điển cố giúp tăng 10% thu nhập nhiệm vụ."},
    "Unflinching Iron Brush": {"name": "Trực Bút Bất Khuất", "summary": "Công pháp bỏ qua 15% đỡ đòn và gây thêm 12% sát thương khi khí huyết trên 60%."},
    "Rigid Tip": {"name": "Mũi Bút Cứng", "summary": "Tăng 10% xuyên giáp."},
    "Mountain-Steady Heart": {"name": "Tâm Vững Như Sơn", "summary": "Tăng 12% kháng thời hạn."},
    "Iron Brush of the Annals": {"name": "Xuân Thu Thiết Bút", "summary": "Mỗi đòn đánh trúng hoặc chịu đòn cộng 1 tầng Thẻ Sử (tối đa 12); mỗi tầng tăng 1,5% công kích và 1,5% phòng ngự, nhưng né tránh giảm 12%."},
    "Clear Judgment of Merit and Fault": {"name": "Công Tội Phân Minh", "summary": "Ở 10+ tầng Thẻ Sử, công pháp kế tiếp tiêu hao 8 tầng để gây thêm 38% sát thương và 2 tầng Phá Giáp trong 4 giây, nhưng tốc độ đánh thường giảm 12%."},
    "History as a Mirror": {"name": "Dĩ Sử Vi Giám", "summary": "Mỗi lần trúng công pháp của địch, tăng 8% kháng tính trong 5 giây (tối đa 3 tầng), nhưng tỷ lệ bạo kích giảm 8%."},

    # 148. chiem_omen
    "Auspicious Timing": {"name": "Cát Triệu Đắc Thời", "summary": "Mỗi 4 nhịp nhận 1 tầng Quẻ Cát (tối đa 3); công pháp kế tiếp tiêu hao 1 tầng để tăng 25% bạo kích và 15% sát thương bạo kích."},
    "Read the Line": {"name": "Đọc Hào", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "With the Omen": {"name": "Thuận Thế", "summary": "Tăng 10% độ chính xác."},
    "Ill Omen Weighs the Foe": {"name": "Hung Triệu Áp Địch", "summary": "Công pháp có 35% xác suất gây Khiếp Sợ trong 2 giây (mỗi 4 giây 1 lần)."},
    "Grim Forecast": {"name": "Lời Tiên Tri Xấu", "summary": "Đòn bạo kích gây 1 tầng Lộ Sơ Hở trong 1 giây (mỗi 4 giây 1 lần)."},
    "Counter-Hexagram": {"name": "Quẻ Nghịch", "summary": "Tăng 8% tốc độ công pháp."},
    "Foresight Evades Harm": {"name": "Tiên Tri Tỵ Hung", "summary": "Đầu trận tăng 14% né tránh trong 6 giây; mỗi lần né tránh tăng 8% tốc độ công pháp trong 3 giây."},
    "Dodge the Omen": {"name": "Tránh Sát", "summary": "Tăng 6% né tránh."},
    "Half-Beat Ahead": {"name": "Bước Trước Một Nhịp", "summary": "Khi né tránh, hồi 2% linh lực tối đa (mỗi 2 giây 1 lần)."},
    "Celestial Pivot Protection": {"name": "Thiên Cơ Hộ Mệnh", "summary": "Tăng 15% kháng trạng thái; mỗi trận 1 lần, khi đòn đánh sắp hạ ngươi dưới 20% khí huyết, tự động né tránh thay thế."},
    "Smooth Fortune": {"name": "Vận Khí Hanh Thông", "summary": "Tăng 10% kháng trạng thái."},
    "Travel Divination": {"name": "Gieo Quẻ Xuất Hành", "summary": "Gieo quẻ trước khi lên đường tăng 10% cơ duyên gặp gỡ."},
    "Invert the Hexagram": {"name": "Đảo Quẻ Chuyển Vận", "summary": "Khi chịu đòn bạo kích, tăng 15% né tránh và 15% bạo kích trong 3 giây (mỗi 4 giây 1 lần)."},
    "Turn Bane to Boon": {"name": "Gặp Hung Hóa Cát", "summary": "Khi trúng trạng thái bất lợi, hồi 2% khí huyết tối đa (mỗi 3 giây 1 lần)."},
    "Turn the Wheel": {"name": "Xoay Càn Khôn", "summary": "Tăng 10% kháng thời hạn."},
    "Six-Line Auspicious Omen": {"name": "Lục Hào Cát Triệu", "summary": "Mỗi 5 nhịp nhận 1 Quẻ Cát; công pháp kế tiếp tiêu hao nó để chắc chắn bạo kích và tăng 25% sát thương bạo kích, nhưng đòn đánh thường không thể bạo kích."},
    "Ill Omen at the Gate": {"name": "Hung Triệu Lâm Môn", "summary": "Khi né tránh đòn đánh, gây Khiếp Sợ và Lộ Sơ Hở lên địch trong 2 giây (mỗi 4 giây 1 lần), nhưng khí huyết tối đa giảm 10%."},
    "Extremity Turns to Harmony": {"name": "Bĩ Cực Thái Lai", "summary": "Khi chịu bạo kích hoặc trúng bất lợi, tăng 20% né tránh và 15% kháng tính trong 3 giây (mỗi 4 giây 1 lần), nhưng hồi phục nhận vào giảm 18%."},

    # 149. dieu_carve
    "Armor-Chiseling Blow": {"name": "Đao Khắc Vỡ Giáp", "summary": "Đòn đánh trúng gây 1 tầng Mòn Giáp trong 4 giây (mỗi 1,2 giây 1 lần)."},
    "Keen Chisel": {"name": "Mũi Đục Sắc", "summary": "Tăng 10% xuyên giáp."},
    "Trim the Edge": {"name": "Gọt Góc", "summary": "Tăng 8% xuyên thấu."},
    "Living Stone Poise": {"name": "Ngọc Thạch Hộ Thân", "summary": "Tăng 14% phòng ngự và giữ thế vững không bị đẩy lùi."},
    "Monolith": {"name": "Đá Tảng", "summary": "Tăng 10% phòng ngự."},
    "Jade Glaze": {"name": "Lớp Ngọc Mỏng", "summary": "Tăng 10% tỷ lệ đỡ đòn."},
    "Carve Jade to Form": {"name": "Tạc Ngọc Thành Hình", "summary": "Mỗi đòn đánh thứ 3 gây thêm 18% sát thương và bỏ qua đỡ đòn."},
    "Fine Hone": {"name": "Mài Giũa", "summary": "Tăng 10% độ chính xác."},
    "Select Raw Jade": {"name": "Chọn Phôi Ngọc", "summary": "Khi luyện khí, tay nghề điêu khắc tăng 10% cơ hội thăng phẩm."},
    "Stone Statue Recoil": {"name": "Thạch Tượng Phản Chấn", "summary": "Khi đỡ đòn thành công, gây 1 tầng Mòn Giáp lên địch và nhận hộ tráo 4% khí huyết tối đa (mỗi 2 giây 1 lần)."},
    "Stone Core": {"name": "Cốt Đá", "summary": "Tăng 10% khí huyết tối đa."},
    "Still Form": {"name": "Tĩnh Khí", "summary": "Tăng 10% kháng trạng thái khi đang có hộ tráo."},
    "Ward-Cracking Chisel": {"name": "Toái Thạch Xuyên Tráo", "summary": "Đòn đánh tăng 20% xuyên hộ tráo và gây 1 tầng Rạn Nứt trong 3 giây (mỗi 1,5 giây 1 lần)."},
    "Carve the Seam": {"name": "Tìm Vết Nứt", "summary": "Tăng 12% xuyên hộ tráo."},
    "Heavy Mallet": {"name": "Đòn Nặng", "summary": "Tăng 8% công kích."},
    "One Chisel, One Form": {"name": "Nhất Đao Nhất Tượng", "summary": "Mỗi đòn đánh gây 1 tầng Mòn Giáp (tối đa 5, 4 giây) và gây thêm 4% sát thương mỗi tầng Mòn Giáp trên địch, nhưng né tránh giảm 15%."},
    "Unmoved Living Stone": {"name": "Bàn Thạch Bất Di", "summary": "Tăng 22% phòng ngự và 25% kháng trạng thái khi có hộ tráo, nhưng tốc độ công pháp giảm 10%."},
    "Shatter Jade, Break the Idol": {"name": "Toái Ngọc Phá Tượng", "summary": "Đòn đánh tăng 30% xuyên hộ tráo và gây thêm 20% sát thương lên mục tiêu có hộ tráo, nhưng lượng hồi phục nhận vào giảm 20%."},

    # 150. chiet_cat
    "Buff-Severing Cut": {"name": "Chiết Pháp Đoạn Gia", "summary": "Đòn bạo kích tước bỏ 1 tầng tăng cường của địch (mỗi 3 giây 1 lần)."},
    "Keen Shears": {"name": "Lưỡi Kéo Bén", "summary": "Tăng 10% độ chính xác."},
    "Strike the Seam": {"name": "Đánh Vào Kẽ Hở", "summary": "Gây thêm 10% sát thương lên mục tiêu không có tầng tăng cường."},
    "Channel-Breaking Cut": {"name": "Đoạn Mạch Cấm Pháp", "summary": "Mỗi công pháp thứ 4 gây Câm Lặng lên địch trong 2 giây."},
    "Decisive Cut": {"name": "Ra Tay Dứt Khoát", "summary": "Tăng 8% tốc độ công pháp."},
    "Clip the Breath": {"name": "Khóa Hơi", "summary": "Công pháp gây 1 tầng Hụt Hơi trong 3 giây (mỗi 4 giây 1 lần)."},
    "Timer-Severing Poise": {"name": "Tiết Thời Đoạn Lụy", "summary": "Mỗi 4 nhịp tự hóa giải 1 hiệu ứng kéo dài hoặc bất lợi trên bản thân."},
    "Unentangled": {"name": "Không Vướng Bận", "summary": "Tăng 15% kháng thời hạn."},
    "Clean Incision": {"name": "Nhát Cắt Sạch", "summary": "Tăng 10% kháng trạng thái."},
    "Surgical Single Cut": {"name": "Nhất Đao Tịnh Khí", "summary": "Công pháp tăng 12% tỷ lệ bạo kích và 12% xuyên giáp."},
    "Hairline Accuracy": {"name": "Độ Chính Xác Cao", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Prune the Branch": {"name": "Chiết Cành Tỉa Lá", "summary": "Khi thu hái linh thảo, cắt tỉa gọn gàng giúp tăng 10% sản lượng thảo dược."},
    "Sever Without Trace": {"name": "Đoạn Duyên Bất Lưu", "summary": "Khi hóa giải bất lợi, tăng 12% sát thương trong 3 giây (mỗi 3 giây 1 lần)."},
    "Cut the Trail": {"name": "Cắt Đuôi", "summary": "Tăng 10% tỷ lệ đào thoát."},
    "No Lingering Debt": {"name": "Không Lưu Dư", "summary": "Tăng 10% xuyên giáp."},
    "One Cut Severs All Buffs": {"name": "Nhất Đao Đoạn Pháp", "summary": "Công pháp tước 1 tầng tăng cường của địch (mỗi 3 giây 1 lần) và gây thêm 15% sát thương, nhưng không nhận hiệu ứng hồi phục khi đánh trúng."},
    "Sever the Channel": {"name": "Đoạn Kinh Tuyệt Mạch", "summary": "Mỗi công pháp thứ 3 gây Câm Lặng và Bế Huyệt trong 2 giây, nhưng linh lực tối đa giảm 12%."},
    "Cut Ongoing Timers": {"name": "Trảm Tục Liễu Duyên", "summary": "Tăng 25% kháng thời hạn; khi bạo kích, hóa giải 1 bất lợi trên bản thân (mỗi 3 giây 1 lần), nhưng sát thương theo thời gian của ngươi giảm 25%."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"].replace("thần thức", "spirit sense").replace("tâm ma", "heart demon")}
    for k, v in EFFECTS.items()
}
