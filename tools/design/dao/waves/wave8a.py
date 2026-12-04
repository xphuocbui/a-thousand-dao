#!/usr/bin/env python3
"""Wave 8a modular Dao Way definitions (8 Craft Ways, Docs 111-118).

Ways:
  111. y_med       — Y Đạo (Way of Medicine) [craft]
  112. dinh_tripod — Đỉnh Đạo (Way of the Nine Tripods) [craft]
  113. mac_ink     — Mặc Đạo (Way of Ink & Script) [craft]
  114. khoi_loi    — Khôi Lỗi Đạo (Way of the Automaton) [craft]
  115. kien_abode  — Kiến Đạo (Way of Sacred Architecture) [craft]
  116. tu_bao      — Tụ Bảo Đạo (Way of Commerce & Hoards) [craft]
  117. nong        — Nông Đạo (Way of Spirit Husbandry) [craft]
  118. giam_thach  — Giám Thạch Đạo (Way of Ore-Appraisal) [craft]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave8a import SILHOUETTES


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
    # 111. Y Đạo — Way of Medicine (craft)
    # ------------------------------------------------------------------
    {
        "id": "y_med",
        "name": "Y Đạo",
        "title": "Hạnh Lâm Diệu Thủ",
        "gloss": "Way of Medicine",
        "summary": "Diagnostic cleanse, pill-toxin and injury resistance, and soothing restorative pulse chains.",
        "category": "craft",
        "accent": "#7CE8B5",
        "req": {},
        "silhouette": "sil_y_med",
        "road_name": "Thanh Nang Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Ngộ Y (First Glimpse of Medicine)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "health_regen_pct", "health_regen_inc_pct",
            "dan_doc_resist_pct", "status_resist_pct", "pill_effect_pct", "alchemy_success",
        ],
        "facets": [
            {
                "id": "vong_chan", "name": "Vọng Chẩn", "gloss": "Pulse Diagnosis",
                "small_name": "Chẩn Khí", "small": [("healing_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Tứ Chẩn (Four Diagnostics)", [("healing_pct", [], 2.5)]),
                    ("Bắt Mạch (Read the Pulse)", [("status_resist_pct", [], 2.5)]),
                    ("Thấu Bệnh (See the Root)", [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Vọng Khí Tầm Nguyên (Pulse-Reading Cleanse)", "Pulse-Reading Cleanse", "major",
                             "Every 6 s, cleanse 1 debuff from yourself and restore 2.5% max health."),
                "minors": [
                    eff("Định Mạch (Physician Steady Pulse)", "Physician Steady Pulse", "minor", "+10% healing power."),
                    eff("Minh Nhãn (Clear Eye)", "Clear Eye", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "khu_doc", "name": "Khử Độc", "gloss": "Antidote Cleanse",
                "small_name": "Độc Khí", "small": [("dan_doc_resist_pct", [], 2.0), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Giải Độc Tán (Antidote Powder)", [("dan_doc_resist_pct", [], 3.0)]),
                    ("Thanh Huyết (Purify Blood)", [("status_resist_pct", [], 2.5)]),
                    ("Hóa Giải (Neutralize)", [("dan_doc_resist_pct", [], 2.0), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Ngân Châm Tẩy Độc (Silver-Needle Detox)", "Silver-Needle Detox", "major",
                             "Whenever you cleanse a debuff, gain +12% all resistance for 4 s and 1 Wood buff stack (once per 2 s)."),
                "minors": [
                    eff("Cam Thảo (Licorice Root)", "Licorice Root", "minor", "+12% dan_doc resistance."),
                    eff("Đuổi Tà (Expel Miasma)", "Expel Miasma", "minor", "When hit while afflicted by a debuff, cleanse 1 debuff (once per 7 s)."),
                ],
            },
            {
                "id": "hoi_xuan", "name": "Hồi Xuân", "gloss": "Spring Renewal",
                "small_name": "Xuân Khí", "small": [("health_regen_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Khô Mộc Phùng Xuân (Spring on Dry Wood)", [("health_regen_pct", [], 2.5)]),
                    ("Sinh Cơ (Vital Sprout)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Hòa Khí (Gentle Breath)", [("health_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Nang Hồi Xuân (Jade-Pouch Spring Pulse)", "Jade-Pouch Spring Pulse", "major",
                             "Every 4 s, heal 2% max health; if below 50% health, heal 4% instead."),
                "minors": [
                    eff("Dưỡng Nguyên (Nourish Origin)", "Nourish Origin", "minor", "+15% health regeneration."),
                    eff("Hơi Ấm (Physician Warm Pulse)", "Physician Warm Pulse", "minor", "+12% incoming healing."),
                ],
            },
            {
                "id": "luyen_dan", "name": "Luyện Đan", "gloss": "Pill Mastery",
                "small_name": "Đan Khí", "small": [("pill_effect_pct", [], 1.5), ("alchemy_success", [], 1.5)],
                "notables": [
                    ("Thần Nông Dược (Shennong Herbcraft)", [("pill_effect_pct", [], 2.5)]),
                    ("Hỏa Hầu Chuẩn (Exact Flame)", [("alchemy_success", [], 2.5)]),
                    ("Ngưng Đan (Condense Elixir)", [("pill_effect_pct", [], 1.5), ("dan_doc_resist_pct", [], 2.0)]),
                ],
                "major": eff("Dược Thạch Tương Sinh (Dual-Elixir Synergy)", "Dual-Elixir Synergy", "major",
                             "Each time you restore health in combat, gain +8% healing power for 5 s (stacks up to 3 times)."),
                "minors": [
                    eff("Tinh Dược (Refined Herb)", "Refined Herb", "minor", "+12% pill effect."),
                    eff("Lọc Cặn (Filter Dregs)", "Filter Dregs", "minor", "+10% alchemy success rate."),
                ],
            },
            {
                "id": "cham_cuu", "name": "Châm Cứu", "gloss": "Meridian Soothing",
                "small_name": "Cứu Khí", "small": [("healing_taken_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Thông Kinh Lạc (Unblock Meridians)", [("healing_taken_pct", [], 2.5)]),
                    ("Cứu Đắc Kịp (Timely Moxa)", [("healing_pct", [], 2.5)]),
                    ("Ôn Dưỡng (Warm Mending)", [("healing_taken_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Ngải Cứu Hộ Mạch (Moxa Meridian Guard)", "Moxa Meridian Guard", "major",
                             "When healed in combat, gain a 3% max-health shield for 4 s (once per 3 s)."),
                "minors": [
                    eff("An Thần (Physician Calm Spirit)", "Physician Calm Spirit", "minor", "+10% incoming healing."),
                    eff("Thuốc Đắng (Bitter Draught)", "Bitter Draught", "minor", "Reduce incoming over-time damage by 12%."),
                ],
            },
        ],
        "capstones": [
            cap("khu_doc", "Bách Độc Bất Xâm (Immune to Ten Thousand Poisons)", "Immune to Ten Thousand Poisons", "keystone",
                "When a debuff is applied to you, immediately cleanse 1 debuff (once per 3 s) and gain +25% status resistance.",
                "Your attack is reduced by 10%"),
            cap("hoi_xuan", "Cửu Chuyển Hồi Xuân (Nine-Turn Spring Revival)", "Nine-Turn Spring Revival", "keystone",
                "Once per fight, refuse down, restore 22% max health, and cleanse 2 debuffs.",
                "You cannot gain body shield"),
            cap("vong_chan", "Hạnh Lâm Tế Thế (Apricot Grove Pulse)", "Apricot Grove Pulse", "keystone",
                "Each pulse, restore 1.5% max health and grant +6% all resistance for 3 s (stacks up to 3 times).",
                "Crit damage is reduced by 18%"),
        ],
    },

    # ------------------------------------------------------------------
    # 112. Đỉnh Đạo — Way of the Nine Tripods (craft)
    # ------------------------------------------------------------------
    {
        "id": "dinh_tripod",
        "name": "Đỉnh Đạo",
        "title": "Cửu Đỉnh Trấn Nhạc",
        "gloss": "Way of the Nine Tripods",
        "summary": "Crushing cauldron mass, suppressive weighed and pressed auras, furnace refining mastery, and unyielding stance.",
        "category": "craft",
        "accent": "#D98A4E",
        "req": {},
        "silhouette": "sil_dinh_tripod",
        "road_name": "Cửu Đỉnh Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Đỉnh (First Glimpse of the Nine Tripods)",
        "theme_stats": [
            "defense_pct", "khi_huyet_pct", "attack_pct", "block_rating",
            "resist_pct", "refine_grade_chance", "refining_success", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "trung_dinh", "name": "Trọng Đỉnh", "gloss": "Heavy Cauldron",
                "small_name": "Trọng Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Đồng Bì (Bronze Wall)", [("defense_pct", [], 2.5)]),
                    ("Khí Huyết Trầm (Deep Vessel)", [("khi_huyet_pct", [], 2.5)]),
                    ("Vững Như Đỉnh (Cauldron Weight)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Trọng Đỉnh Trấn Khí (Cauldron Mass Anchor)", "Cauldron Mass Anchor", "major",
                             "You cannot be displaced; gain +12% defense and +8% max health."),
                "minors": [
                    eff("Vỏ Đồng (Bronze Rim)", "Bronze Rim", "minor", "+10% defense."),
                    eff("Đáy Dày (Thick Base)", "Thick Base", "minor", "+8% max health."),
                ],
            },
            {
                "id": "tran_ap", "name": "Trấn Áp", "gloss": "Suppressive Weight",
                "small_name": "Áp Khí", "small": [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Sơn Nhạc Áp (Mountain Press)", [("attack_pct", [], 2.5)]),
                    ("Đỉnh Uy (Tripod Majesty)", [("resist_pct", [], 2.5)]),
                    ("Trầm Trọng (Heavy Strike)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thái Sơn Đỉnh Trấn (Mount Tai Tripod Aura)", "Mount Tai Tripod Aura", "major",
                             "Every 4 s, apply 1 Weighed stack to the foe for 5 s; your hits deal +12% more damage against Weighed foes."),
                "minors": [
                    eff("Áp Thế (Tripod Heavy Aura)", "Tripod Heavy Aura", "minor", "Your crits apply Pressed for 3 s (once per 4 s)."),
                    eff("Khí Trầm (Sunken Might)", "Sunken Might", "minor", "+8% attack."),
                ],
            },
            {
                "id": "lo_hoa", "name": "Lò Hỏa", "gloss": "Furnace Temper",
                "small_name": "Lò Khí", "small": [("refine_grade_chance", [], 1.5), ("refining_success", [], 1.5)],
                "notables": [
                    ("Lửa Tam Muội (True Furnace Flame)", [("refine_grade_chance", [], 2.5)]),
                    ("Thuần Khí (Pure Temper)", [("refining_success", [], 2.5)]),
                    ("Bách Luyện (Hundredfold Forging)", [("refine_grade_chance", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Đỉnh Hỏa Phần Tâm (Cauldron Hearth Flame)", "Cauldron Hearth Flame", "major",
                             "When you fire an art, gain 1 Fire buff stack and +10% all resistance for 4 s (once per 3 s)."),
                "minors": [
                    eff("Đỏ Lửa (Tripod Glowing Coals)", "Tripod Glowing Coals", "minor", "+12% weapon-refining grade chance."),
                    eff("Tẩy Tạp (Purge Slag)", "Purge Slag", "minor", "+10% refining success rate."),
                ],
            },
            {
                "id": "tam_tuc", "name": "Tam Túc", "gloss": "Three-Legged Stance",
                "small_name": "Túc Khí", "small": [("block_rating", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Ba Chân Vững (Three Firm Legs)", [("block_rating", [], 2.5)]),
                    ("Không Lung Lay (Unshaken)", [("status_resist_pct", [], 2.5)]),
                    ("Chống Đỡ (Brace Impact)", [("block_rating", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tam Túc Đỉnh Lập (Three-Legged Tripod Stand)", "Three-Legged Tripod Stand", "major",
                             "When you block an attack, apply 1 Weighed stack to the attacker and gain a 3% max-health shield for 4 s (once per 2 s)."),
                "minors": [
                    eff("Chân Đỉnh (Tripod Foot)", "Tripod Foot", "minor", "+10 block rating."),
                    eff("Định Thần (Steady Core)", "Steady Core", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "luyen_khi", "name": "Luyện Khí", "gloss": "Vessel Forging",
                "small_name": "Khí Khí", "small": [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Rèn Thân (Forge the Body)", [("defense_pct", [], 2.0), ("khi_huyet_pct", [], 1.0)]),
                    ("Nặng Tựa Núi (Heavy Blow)", [("attack_pct", [], 2.5)]),
                    ("Đúc Đỉnh (Cast the Vessel)", [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Chuyển Luyện Đỉnh (Nine-Turn Tripod Forge)", "Nine-Turn Tripod Forge", "major",
                             "Every 3 hits you land grant 1 Earth buff stack and +6% defense for 6 s (stacks up to 4 times)."),
                "minors": [
                    eff("Búa Rèn (Forging Hammer)", "Forging Hammer", "minor", "+10% basic attack coefficient."),
                    eff("Chống Lửa (Heat-Tempered)", "Heat-Tempered", "minor", "+8% all resistance."),
                ],
            },
        ],
        "capstones": [
            cap("trung_dinh", "Cửu Đỉnh Trấn Sơn Hà (Nine Tripods Anchor the Realm)", "Nine Tripods Anchor the Realm", "keystone",
                "Every 3 s, apply 1 Weighed stack to the foe and gain +6% defense (stacks up to 5 times).",
                "Your evade is reduced by 15%"),
            cap("tran_ap", "Thiên Quân Đỉnh Áp (Thousand-Ton Tripod Crush)", "Thousand-Ton Tripod Crush", "keystone",
                "Your hits against Weighed or Pressed foes deal +24% more damage and apply Pressed for 3 s (once per 4 s).",
                "Your basic speed is reduced by 12%"),
            cap("tam_tuc", "Tam Túc Định Càn Khôn (Three Legs Steady Heaven)", "Three Legs Steady Heaven", "keystone",
                "While above 50% health, gain +22 block rating and +16% all resistance.",
                "Your escape chance is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 113. Mặc Đạo — Way of Ink & Script (craft)
    # ------------------------------------------------------------------
    {
        "id": "mac_ink",
        "name": "Mặc Đạo",
        "title": "Lạc Bút Sinh Linh",
        "gloss": "Way of Ink & Script",
        "summary": "Living calligraphy strokes, rune-bound ink slows and binds, talisman ink synergy, and sweeping brush arcs.",
        "category": "craft",
        "accent": "#5C6B8A",
        "req": {},
        "silhouette": "sil_mac_ink",
        "road_name": "Thanh Mặc Lộ",
        "road_spec": [("talisman_ink_pct", [], 2.0)],
        "start_name": "Ngộ Mặc (First Glimpse of Ink & Script)",
        "theme_stats": [
            "talisman_ink_pct", "talisman_power_pct", "talisman_success", "art_speed_pct",
            "status_duration_pct", "accuracy_pct", "linh_luc_pct", "stack_duration_pct",
        ],
        "facets": [
            {
                "id": "khai_but", "name": "Khai Bút", "gloss": "First Brushstroke",
                "small_name": "Bút Khí", "small": [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Lạc Bút (Drop the Brush)", [("art_speed_pct", [], 2.5)]),
                    ("Điểm Nhãn (Dot the Eye)", [("accuracy_pct", [], 2.5)]),
                    ("Thanh Tốc (Swift Stroke)", [("art_speed_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Khai Bút Thành Trận (Calligraphy Opening Stroke)", "Calligraphy Opening Stroke", "major",
                             "At fight start, gain +25% art speed for 6 s and apply 1 Snared stack to the foe."),
                "minors": [
                    eff("Nét Sắc (Sharp Stroke)", "Sharp Stroke", "minor", "+10% accuracy."),
                    eff("Vẩy Mực (Flick of Ink)", "Flick of Ink", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "mac_tran", "name": "Mặc Trận", "gloss": "Ink Binding",
                "small_name": "Mặc Khí", "small": [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Mực Khóa (Ink Lock)", [("status_duration_pct", [], 2.5)]),
                    ("Lưu Hồn Nét (Lingering Stroke)", [("stack_duration_pct", [], 2.5)]),
                    ("Vòng Mực (Ink Circle)", [("status_duration_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Mặc Triền Thân (Ink-Wash Entanglement)", "Ink-Wash Entanglement", "major",
                             "When you fire an art, apply 1 Snared stack to the foe for 4 s (once per 2 s); deal +12% more damage to Snared or Bound foes."),
                "minors": [
                    eff("Mực Đậm (Dense Ink)", "Dense Ink", "minor", "+12% debuff duration."),
                    eff("Nét Kéo Dài (Drawn-Out Stroke)", "Drawn-Out Stroke", "minor", "+10% stack duration."),
                ],
            },
            {
                "id": "phu_luc", "name": "Phù Lục", "gloss": "Talisman Script",
                "small_name": "Phù Khí", "small": [("talisman_ink_pct", [], 1.5), ("talisman_power_pct", [], 1.5)],
                "notables": [
                    ("Chu Sa Mặc (Vermilion Ink)", [("talisman_ink_pct", [], 2.5)]),
                    ("Linh Phù (Spirit Talisman)", [("talisman_power_pct", [], 2.5)]),
                    ("Thư Phù (Inscribe Sigil)", [("talisman_ink_pct", [], 1.5), ("talisman_success", [], 1.5)]),
                ],
                "major": eff("Linh Mặc Thư Phù (Spirit-Ink Talisman)", "Spirit-Ink Talisman", "major",
                             "Talismans resolve faster and firing an art grants +10% art speed for 4 s (stacks up to 3 times)."),
                "minors": [
                    eff("Tiết Mực (Calligraphy Ink Economy)", "Calligraphy Ink Economy", "minor", "+12% talisman ink efficiency."),
                    eff("Vẽ Bùa (Sigil Craft)", "Sigil Craft", "minor", "+10% talisman power."),
                ],
            },
            {
                "id": "thao_thu", "name": "Thảo Thư", "gloss": "Cursive Torrent",
                "small_name": "Thảo Khí", "small": [("linh_luc_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Long Xà Bút (Dragon-Serpent Brush)", [("art_speed_pct", [], 2.5)]),
                    ("Mực Hải (Ocean of Ink)", [("linh_luc_pct", [], 2.5)]),
                    ("Cuồng Thảo (Wild Cursive)", [("linh_luc_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Thảo Phi Bút (Wild Cursive Brush)", "Wild Cursive Brush", "major",
                             "Every 3 arts you fire grant a free brush micro-hit (c_trig 0.4) and restore 4% max linh lực."),
                "minors": [
                    eff("Mực Tràn (Overflowing Inkwell)", "Overflowing Inkwell", "minor", "+8% max linh lực."),
                    eff("Nét Bay (Flying Stroke)", "Flying Stroke", "minor", "+10% opening haste."),
                ],
            },
            {
                "id": "tich_mac", "name": "Tích Mặc", "gloss": "Ink Reservoir",
                "small_name": "Tích Khí", "small": [("talisman_success", [], 1.5), ("talisman_ink_pct", [], 1.5)],
                "notables": [
                    ("Mài Mực (Grind the Inkstick)", [("talisman_success", [], 2.5)]),
                    ("Giữ Nét (Preserve the Script)", [("talisman_ink_pct", [], 2.5)]),
                    ("Trầm Hương Mặc (Agarwood Ink)", [("talisman_success", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Tích Mặc Thành Uyên (Inkwell Depth)", "Inkwell Depth", "major",
                             "Art linh lực costs are reduced by 10% and crits restore 2% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Vững Tay Bút (Steady Brushhand)", "Steady Brushhand", "minor", "+10% talisman crafting success."),
                    eff("Thấm Giấy (Soak the Parchment)", "Soak the Parchment", "minor", "+10% status application chance."),
                ],
            },
        ],
        "capstones": [
            cap("mac_tran", "Mặc Tỏa Cửu U (Nine-Fold Ink Binding)", "Nine-Fold Ink Binding", "keystone",
                "Your arts apply Bound for 2 s (once per 6 s) and +25% status duration.",
                "Your basic speed is reduced by 10%"),
            cap("phu_luc", "Chu Sa Thanh Mặc Phù (Vermilion-Ink Living Talisman)", "Vermilion-Ink Living Talisman", "keystone",
                "Talismans cast rapidly; each art fired grants +10% damage more for 5 s (stacks up to 3 times).",
                "Your defense is reduced by 10%"),
            cap("thao_thu", "Cuồng Thảo Độc Bộ (Wild Cursive Unbound)", "Wild Cursive Unbound", "keystone",
                "Every 3rd art costs 30% less linh lực and looses a sweeping ink strike (c_trig 0.5).",
                "Your max health is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 114. Khôi Lỗi Đạo — Way of the Automaton (craft)
    # ------------------------------------------------------------------
    {
        "id": "khoi_loi",
        "name": "Khôi Lỗi Đạo",
        "title": "Cơ Quan Bách Biến",
        "gloss": "Way of the Automaton",
        "summary": "Clockwork decoy shells, synchronized artifact volleys, mechanical self-repair, and precision puppeteering.",
        "category": "craft",
        "accent": "#B89F72",
        "req": {},
        "silhouette": "sil_khoi_loi",
        "road_name": "Cơ Quan Lộ",
        "road_spec": [("artifact_power_pct", [], 2.0)],
        "start_name": "Ngộ Khôi Lỗi (First Glimpse of the Automaton)",
        "theme_stats": [
            "artifact_power_pct", "artifact_attack_pct", "artifact_defense_pct",
            "companion_power_pct", "companion_speed_pct", "companion_health_pct",
            "block_rating", "evade_pct",
        ],
        "facets": [
            {
                "id": "khoi_giap", "name": "Khôi Giáp", "gloss": "Puppet Shell",
                "small_name": "Giáp Khí", "small": [("artifact_defense_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Vỏ Gỗ Thần (Spiritwood Shell)", [("artifact_defense_pct", [], 2.5)]),
                    ("Khớp Sắt (Iron Joint)", [("block_rating", [], 2.5)]),
                    ("Giáp Cơ Quan (Clockwork Plate)", [("artifact_defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Khôi Giáp Hộ Chủ (Puppet-Shell Guard)", "Puppet-Shell Guard", "major",
                             "At fight start and every 12 s, gain a 6% max-health shell shield for 6 s."),
                "minors": [
                    eff("Đinh Tán Chắc (Riveted Seam)", "Riveted Seam", "minor", "+10 block rating."),
                    eff("Khung Đồng (Bronze Frame)", "Bronze Frame", "minor", "+10% artifact defense."),
                ],
            },
            {
                "id": "co_quan", "name": "Cơ Quan", "gloss": "Clockwork Springs",
                "small_name": "Cơ Khí", "small": [("companion_speed_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Dây Cót Căng (Wound Spring)", [("companion_speed_pct", [], 2.5)]),
                    ("Lách Mình (Pivot Step)", [("evade_pct", [], 2.5)]),
                    ("Chuyển Nhịp (Gear Shift)", [("companion_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Linh Xảo Cơ Quan (Clockwork Pivot)", "Clockwork Pivot", "major",
                             "When you evade or block an attack, fire a counter clockwork dart (c_trig 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Bánh Răng Nhanh (Swift Gear)", "Swift Gear", "minor", "+12% companion speed."),
                    eff("Trục Xoay (Swivel Axis)", "Swivel Axis", "minor", "+6% evade."),
                ],
            },
            {
                "id": "dong_tam", "name": "Đồng Tâm", "gloss": "Synchronized Volley",
                "small_name": "Đồng Khí", "small": [("artifact_power_pct", [], 1.5), ("artifact_attack_pct", [], 1.5)],
                "notables": [
                    ("Hợp Nhịp (Synced Gear)", [("artifact_power_pct", [], 2.5)]),
                    ("Nỏ Liên Châu (Repeating Bolt)", [("artifact_attack_pct", [], 2.5)]),
                    ("Phối Hợp (Joint Strike)", [("artifact_power_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                ],
                "major": eff("Cơ Quan Tề Phát (Synchronized Automaton Volley)", "Synchronized Automaton Volley", "major",
                             "Every 4 hits you land trigger an extra clockwork bolt (c_trig 0.40) and grant +10% companion power for 4 s."),
                "minors": [
                    eff("Lò Xo Nén (Coiled Tension)", "Coiled Tension", "minor", "+10% artifact power."),
                    eff("Mũi Tên Máy (Mechanical Bolt)", "Mechanical Bolt", "minor", "+10% artifact attack."),
                ],
            },
            {
                "id": "tu_bo", "name": "Tu Bổ", "gloss": "Mechanical Repair",
                "small_name": "Bổ Khí", "small": [("companion_health_pct", [], 1.5), ("artifact_defense_pct", [], 1.5)],
                "notables": [
                    ("Thay Khớp (Replace Joint)", [("companion_health_pct", [], 2.5)]),
                    ("Dầu Bôi Trơn (Lubricated Core)", [("artifact_defense_pct", [], 2.5)]),
                    ("Bền Bỉ (Tireless Frame)", [("companion_health_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Tự Động Tu Bổ (Self-Repairing Gearwork)", "Self-Repairing Gearwork", "major",
                             "Every 5 s, repair 2.5% max health and gain +10% block rating for 4 s."),
                "minors": [
                    eff("Gỗ Bách (Cypress Core)", "Cypress Core", "minor", "+12% companion health."),
                    eff("Vỏ Kép (Double Casing)", "Double Casing", "minor", "Reduce incoming hit damage by 8% while shielded."),
                ],
            },
            {
                "id": "thien_co", "name": "Thiên Cơ", "gloss": "Master Puppeteer",
                "small_name": "Thiên Khí", "small": [("companion_power_pct", [], 1.5), ("artifact_power_pct", [], 1.5)],
                "notables": [
                    ("Tơ Vô Hình (Invisible Strings)", [("companion_power_pct", [], 2.5)]),
                    ("Linh Hạch (Spirit Core)", [("artifact_power_pct", [], 2.5)]),
                    ("Điều Khiển (Fine Control)", [("companion_power_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Cơ Dẫn Tuyến (Heavenly Puppet Strings)", "Heavenly Puppet Strings", "major",
                             "+15% companion power and +15% companion speed; your hits apply Off-Guard for 2 s (once per 5 s)."),
                "minors": [
                    eff("Ngón Khéo (Nimble Fingers)", "Nimble Fingers", "minor", "+10% companion power."),
                    eff("Mắt Máy (Brass Lens)", "Brass Lens", "minor", "+10% accuracy."),
                ],
            },
        ],
        "capstones": [
            cap("khoi_giap", "Thế Thân Khôi Lỗi (Substitute Automaton Shell)", "Substitute Automaton Shell", "keystone",
                "At fight start and every 14 s, gain an 8% max-health decoy shell; while shielded, reduce damage taken by 20%.",
                "Your incoming healing is reduced by 15%"),
            cap("dong_tam", "Bách Cơ Tề Phát (Hundred-Gear Synchronized Volley)", "Hundred-Gear Synchronized Volley", "keystone",
                "Every 4 hits you land fire a clockwork bolt (c_trig 0.45) and grant +20% companion speed.",
                "Your evade is reduced by 10%"),
            cap("tu_bo", "Vĩnh Động Cơ Tâm (Perpetual Clockwork Core)", "Perpetual Clockwork Core", "keystone",
                "Every 4 s, repair 3.5% max health and gain +12 block rating.",
                "Your linh lực regeneration is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 115. Kiến Đạo — Way of Sacred Architecture (craft)
    # ------------------------------------------------------------------
    {
        "id": "kien_abode",
        "name": "Kiến Đạo",
        "title": "Định Trụ Lập Cương",
        "gloss": "Way of Sacred Architecture",
        "summary": "Anchor pillars, formation upkeep and power scaling, sanctuary ward fortification, and unshakeable geometry.",
        "category": "craft",
        "accent": "#8AB8C7",
        "req": {},
        "silhouette": "sil_kien_abode",
        "road_name": "Định Trụ Lộ",
        "road_spec": [("formation_power_pct", [], 2.0)],
        "start_name": "Ngộ Kiến (First Glimpse of Sacred Architecture)",
        "theme_stats": [
            "formation_power_pct", "formation_upkeep_pct", "ward_efficiency_pct", "cast_ward_duration_pct",
            "defense_pct", "body_shield_pct", "resist_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "lap_tru", "name": "Lập Trụ", "gloss": "Cornerstone Pillar",
                "small_name": "Trụ Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Đá Tảng (Cornerstone)", [("defense_pct", [], 2.5)]),
                    ("Trụ Đá (Stone Pillar)", [("body_shield_pct", [], 2.5)]),
                    ("Đặt Móng (Lay Foundation)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Lập Trụ Bất Di (Cornerstone Pillar Anchor)", "Cornerstone Pillar Anchor", "major",
                             "You cannot be displaced; while holding a shield, gain +14% defense and +10% all resistance."),
                "minors": [
                    eff("Móng Sâu (Abode Deep Footing)", "Abode Deep Footing", "minor", "+10% defense."),
                    eff("Tường Đá (Ashlar Wall)", "Ashlar Wall", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "ho_trao", "name": "Hộ Tráo", "gloss": "Sanctuary Ward",
                "small_name": "Tráo Khí", "small": [("ward_efficiency_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)],
                "notables": [
                    ("Mái Vòm (Vaulted Dome)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Trường Tồn (Enduring Span)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Hộ Điện (Sanctum Ward)", [("ward_efficiency_pct", [], 1.5), ("body_shield_pct", [], 1.5)]),
                ],
                "major": eff("Thánh Điện Hộ Tráo (Sanctuary Dome Ward)", "Sanctuary Dome Ward", "major",
                             "At fight start and every 10 s, gain a 6% max-health ward shield for 6 s; cast wards last 20% longer."),
                "minors": [
                    eff("Kèo Vững (Braced Rafters)", "Braced Rafters", "minor", "+12% ward efficiency."),
                    eff("Cột Chống (Load-Bearing Beam)", "Load-Bearing Beam", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "tran_cuoc", "name": "Trận Cước", "gloss": "Formation Footing",
                "small_name": "Trận Khí", "small": [("formation_power_pct", [], 1.5), ("formation_upkeep_pct", [], 1.5)],
                "notables": [
                    ("Bố Cục (Sacred Layout)", [("formation_power_pct", [], 2.5)]),
                    ("Tiết Khí (Low Upkeep)", [("formation_upkeep_pct", [], 2.5)]),
                    ("Địa Mạch (Leyline Seat)", [("formation_power_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Địa Mạch Trận Cước (Leyline Formation Seat)", "Leyline Formation Seat", "major",
                             "When your ward absorbs damage, gain 1 Earth buff stack and +8% all resistance for 4 s (once per 2 s)."),
                "minors": [
                    eff("Tụ Linh Trận (Leyline Node)", "Leyline Node", "minor", "+12% formation power."),
                    eff("Giảm Hao Trận (Balanced Upkeep)", "Balanced Upkeep", "minor", "+12% formation upkeep efficiency."),
                ],
            },
            {
                "id": "cuu_cung", "name": "Cửu Cung", "gloss": "Nine-Palace Harmony",
                "small_name": "Cung Khí", "small": [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Cân Bằng (Symmetry)", [("resist_pct", [], 2.5)]),
                    ("Tĩnh Điện (Quiet Hall)", [("status_resist_pct", [], 2.5)]),
                    ("Bát Quái Đường (Octagon Hall)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Cung Điều Hòa (Nine-Palace Balance)", "Nine-Palace Balance", "major",
                             "Every 6 s, cleanse 1 debuff and reduce incoming damage by 10% for 3 s."),
                "minors": [
                    eff("Tường Kháng (Insulated Wall)", "Insulated Wall", "minor", "+8% all resistance."),
                    eff("Cửa Kín (Sealed Threshold)", "Sealed Threshold", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "kien_truc", "name": "Kiến Trúc", "gloss": "Sacred Blueprint",
                "small_name": "Kiến Khí", "small": [("formation_power_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Thước Chuẩn (Plumb Line)", [("formation_power_pct", [], 2.0), ("status_resist_pct", [], 1.0)]),
                    ("Đồ Hình (Master Blueprint)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Dựng Lầu (Raise the Pavilion)", [("defense_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)]),
                ],
                "major": eff("Cung Khuyết Hộ Thể (Pavilion Frame Guard)", "Pavilion Frame Guard", "major",
                             "When you fire an art, gain a 4% max-health shield for 4 s (once per 4 s)."),
                "minors": [
                    eff("Thước Mộc (Carpenter Square)", "Carpenter Square", "minor", "Cave-abode formation power +12%."),
                    eff("Xà Ngang (Crossbeam)", "Crossbeam", "minor", "+10% shield efficiency."),
                ],
            },
        ],
        "capstones": [
            cap("lap_tru", "Kình Thiên Cự Trụ (Sky-Propping Pillar)", "Sky-Propping Pillar", "keystone",
                "You cannot be displaced; while holding a shield, gain +18% defense and +15% all resistance.",
                "Your escape chance is reduced by 20%"),
            cap("ho_trao", "Cửu Cung Kim Thành Tráo (Nine-Palace Golden Sanctuary)", "Nine-Palace Golden Sanctuary", "keystone",
                "Cast wards last 30% longer and shields are 30% stronger; when your ward absorbs damage, heal 1.5% max health (once per 2 s).",
                "Your attack is reduced by 10%"),
            cap("cuu_cung", "Bất Bại Căn Cơ (Unshakeable Foundation)", "Unshakeable Foundation", "keystone",
                "Every 5 s, gain a 4% max-health shield and cleanse 1 debuff.",
                "Your basic speed is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 116. Tụ Bảo Đạo — Way of Commerce & Hoards (craft)
    # ------------------------------------------------------------------
    {
        "id": "tu_bao",
        "name": "Tụ Bảo Đạo",
        "title": "Nạp Bách Bảo Khí",
        "gloss": "Way of Commerce & Hoards",
        "summary": "Artifact-power treasure scaling, mission income and bargain leverage, and opulent shield-bank bursts.",
        "category": "craft",
        "accent": "#E8C55A",
        "req": {},
        "silhouette": "sil_tu_bao",
        "road_name": "Kim Bảo Lộ",
        "road_spec": [("artifact_power_pct", [], 2.0)],
        "start_name": "Ngộ Tụ Bảo (First Glimpse of Commerce & Hoards)",
        "theme_stats": [
            "artifact_power_pct", "artifact_attack_pct", "artifact_defense_pct",
            "mission_income_pct", "co_duyen_pct", "khi_van",
            "ward_efficiency_pct", "linh_luc_pct",
        ],
        "facets": [
            {
                "id": "tu_tai", "name": "Tụ Tài", "gloss": "Gathering Wealth",
                "small_name": "Tài Khí", "small": [("mission_income_pct", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Thương Lộ Thông (Open Trade Road)", [("mission_income_pct", [], 2.5)]),
                    ("Cơ Duyên Tụ (Fortunate Encounter)", [("co_duyen_pct", [], 2.5)]),
                    ("Tính Toán Sắc (Sharp Ledger)", [("mission_income_pct", [], 1.5), ("khi_van", [], 1.5)]),
                ],
                "major": eff("Tài Nguyên Cổn Cổn (Rolling Treasure Flow)", "Rolling Treasure Flow", "major",
                             "At fight start, gain +12% attack and +12% linh lực regeneration for 8 s."),
                "minors": [
                    eff("Lợi Tức (Steady Interest)", "Steady Interest", "minor", "+15% mission income."),
                    eff("Duyên Buôn (Merchant Luck)", "Merchant Luck", "minor", "+10% fortunate encounter chance."),
                ],
            },
            {
                "id": "bao_khi", "name": "Bảo Khí", "gloss": "Treasure Resonance",
                "small_name": "Bảo Khí", "small": [("artifact_power_pct", [], 1.5), ("artifact_attack_pct", [], 1.5)],
                "notables": [
                    ("Quang Bảo (Treasure Gleam)", [("artifact_power_pct", [], 2.5)]),
                    ("Kiếm Bảo Sắc (Gilded Edge)", [("artifact_attack_pct", [], 2.5)]),
                    ("Ngân Khố (Vault Resonance)", [("artifact_power_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Bách Bảo Trợ Uy (Hundred-Treasure Might)", "Hundred-Treasure Might", "major",
                             "While holding a shield, gain +15% damage more and +10% crit chance."),
                "minors": [
                    eff("Linh Bảo (Treasure Spirit)", "Treasure Spirit", "minor", "+12% artifact power."),
                    eff("Ánh Vàng (Golden Gleam)", "Golden Gleam", "minor", "+10% artifact attack."),
                ],
            },
            {
                "id": "kim_giap", "name": "Kim Giáp", "gloss": "Gilded Ward",
                "small_name": "Kim Khí", "small": [("artifact_defense_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Giáp Vàng (Gilded Plate)", [("artifact_defense_pct", [], 2.5)]),
                    ("Tường Tiền (Coin Rampart)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Bảo Thân (Precious Guard)", [("artifact_defense_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Kim Tiền Hộ Thuẫn (Coin-Shield Reserve)", "Coin-Shield Reserve", "major",
                             "At fight start, gain a 10% max-health shield for 8 s; when a shield breaks, deal a golden burst hit (c_trig 0.45)."),
                "minors": [
                    eff("Lá Chắn Vàng (Gold Buckler)", "Gold Buckler", "minor", "+10% artifact defense."),
                    eff("Tráo Dày (Gilded Ward)", "Gilded Ward", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "kim_ngan", "name": "Kim Ngân", "gloss": "Coin-Bank Flow",
                "small_name": "Ngân Khí", "small": [("linh_luc_pct", [], 1.5), ("khi_van", [], 1.5)],
                "notables": [
                    ("Kho Linh Khí (Spirit Vault)", [("linh_luc_pct", [], 2.5)]),
                    ("Vận Khí Vượng (Prosperous Qi)", [("khi_van", [], 2.5)]),
                    ("Chi Phí Khéo (Clever Spend)", [("linh_luc_pct", [], 1.5), ("artifact_power_pct", [], 1.5)]),
                ],
                "major": eff("Tụ Bảo Sinh Linh (Hoard-to-Qi Exchange)", "Hoard-to-Qi Exchange", "major",
                             "When you fire an art, gain a 3% max-health shield for 4 s and restore 3% max linh lực (once per 3 s)."),
                "minors": [
                    eff("Túi Càn Khôn (Vault Satchel)", "Vault Satchel", "minor", "+8% max linh lực."),
                    eff("Cân Vàng (Golden Scales)", "Golden Scales", "minor", "+10% mission rewards and world bargain fortune."),
                ],
            },
            {
                "id": "thuong_dao", "name": "Thương Đạo", "gloss": "Merchant Leverage",
                "small_name": "Thương Khí", "small": [("co_duyen_pct", [], 1.5), ("artifact_power_pct", [], 1.5)],
                "notables": [
                    ("Cân Bằng Lợi (Fair Bargain)", [("co_duyen_pct", [], 2.0), ("mission_income_pct", [], 1.0)]),
                    ("Bảo Vật Quý (Rare Relic)", [("artifact_power_pct", [], 2.5)]),
                    ("Chốt Giao Kèo (Seal the Deal)", [("artifact_attack_pct", [], 1.5), ("artifact_defense_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Nặc Thiên Kim (Golden Oath Strike)", "Golden Oath Strike", "major",
                             "Every 5th hit you land deals +20% more damage and grants 1 Metal buff stack."),
                "minors": [
                    eff("Khéo Léo (Shrewd Eye)", "Shrewd Eye", "minor", "+8% fortunate encounter chance."),
                    eff("Bảo Kê (Vault Guard)", "Vault Guard", "minor", "+10% artifact defense."),
                ],
            },
        ],
        "capstones": [
            cap("bao_khi", "Vạn Bảo Quy Tông (Ten Thousand Treasures Converge)", "Ten Thousand Treasures Converge", "keystone",
                "While holding a shield, gain +22% damage more; every 5th hit triggers a golden treasure burst (c_trig 0.45).",
                "Your status resistance is reduced by 15%"),
            cap("kim_giap", "Kim Sơn Hộ Thân (Golden Mountain Shield-Bank)", "Golden Mountain Shield-Bank", "keystone",
                "At fight start, gain a 14% max-health shield; when a shield breaks, restore 20% max linh lực and gain +20% damage more for 4 s.",
                "Your evade is reduced by 10%"),
            cap("kim_ngan", "Nhất Trịch Thiên Kim (Golden Sovereign Spend)", "Golden Sovereign Spend", "keystone",
                "When you fire an art while above 50% linh lực, gain a 5% max-health shield and +18% crit chance for 3 s.",
                "Art linh lực costs are increased by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 117. Nông Đạo — Way of Spirit Husbandry (craft, moc=30)
    # ------------------------------------------------------------------
    {
        "id": "nong",
        "name": "Nông Đạo",
        "title": "Tứ Thời Canh Tác",
        "gloss": "Way of Spirit Husbandry",
        "summary": "Seasonal sowing and reaping stacked growth, herb_growth and regeneration, and deep root nourishment.",
        "category": "craft",
        "accent": "#67C46B",
        "req": {"elements": {"moc": 30}},
        "silhouette": "sil_nong",
        "road_name": "Thanh Điền Lộ",
        "road_spec": [("herb_growth_pct", [], 2.0)],
        "start_name": "Ngộ Nông (First Glimpse of Spirit Husbandry)",
        "theme_stats": [
            "herb_growth_pct", "health_regen_pct", "health_regen_inc_pct", "khi_huyet_pct",
            "linh_luc_regen_pct", "healing_pct", "lifespan_pct", "stack_duration_pct",
        ],
        "facets": [
            {
                "id": "xuan_canh", "name": "Xuân Canh", "gloss": "Spring Sowing",
                "small_name": "Xuân Khí", "small": [("herb_growth_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Gieo Hạt (Sow the Seed)", [("herb_growth_pct", [], 2.5)]),
                    ("Mầm Non (Tender Shoot)", [("health_regen_pct", [], 2.5)]),
                    ("Mưa Xuân (Spring Rain)", [("herb_growth_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Xuân Vũ Nhuận Điền (Spring Rain Nourishment)", "Spring Rain Nourishment", "major",
                             "Every 4 s, gain 1 Wood buff stack and heal 1.8% max health."),
                "minors": [
                    eff("Đất Tơi (Fertile Loam)", "Fertile Loam", "minor", "+15% spirit herb growth."),
                    eff("Nảy Mầm (First Sprout)", "First Sprout", "minor", "+12% health regeneration."),
                ],
            },
            {
                "id": "ha_van", "name": "Hạ Vân", "gloss": "Summer Flourish",
                "small_name": "Hạ Khí", "small": [("health_regen_inc_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Cành Xum Xuê (Lush Canopy)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Hút Linh Khí (Draw Earth Qi)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Sinh Trưởng (Vigorous Growth)", [("health_regen_inc_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Hạ Nhật Sinh Cơ (Midsummer Vitality)", "Midsummer Vitality", "major",
                             "While above 50% health, gain +25% health regeneration and +15% linh lực regeneration."),
                "minors": [
                    eff("Tưới Nước (Irrigate)", "Irrigate", "minor", "+12% health regeneration scaling."),
                    eff("Sương Sớm (Harvest Morning Dew)", "Harvest Morning Dew", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "thu_hoach", "name": "Thu Hoạch", "gloss": "Autumn Harvest",
                "small_name": "Thu Khí", "small": [("healing_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Gặt Hái (Golden Sickle)", [("healing_pct", [], 2.5)]),
                    ("Tích Lũy (Stored Grain)", [("stack_duration_pct", [], 2.5)]),
                    ("Mùa Vàng (Bountiful Yield)", [("healing_pct", [], 1.5), ("herb_growth_pct", [], 1.5)]),
                ],
                "major": eff("Thu Liễm Quy Nguyên (Autumn Reap)", "Autumn Reap", "major",
                             "Every 4 hits you land heal 2.5% max health and extend your active buff stacks."),
                "minors": [
                    eff("Hạt Chắc (Full Grain)", "Full Grain", "minor", "+12% healing power."),
                    eff("Giữ Mùa (Preserve Crop)", "Preserve Crop", "minor", "+12% stack duration."),
                ],
            },
            {
                "id": "dong_tang", "name": "Đông Tàng", "gloss": "Winter Store",
                "small_name": "Đông Khí", "small": [("khi_huyet_pct", [], 1.5), ("lifespan_pct", [], 1.5)],
                "notables": [
                    ("Kho Đông (Winter Granary)", [("khi_huyet_pct", [], 2.5)]),
                    ("Trường Sinh (Long Season)", [("lifespan_pct", [], 2.5)]),
                    ("Ủ Ấm (Banked Hearth)", [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Đông Tàng Dưỡng Nguyên (Winter Granary Reserve)", "Winter Granary Reserve", "major",
                             "+12% max health; when health drops below 40%, heal 8% max health and gain +20% incoming healing for 5 s (once per 15 s)."),
                "minors": [
                    eff("Rễ Sâu (Harvest Deep Taproot)", "Harvest Deep Taproot", "minor", "+8% max health."),
                    eff("Tuổi Thọ Dài (Seasonal Longevity)", "Seasonal Longevity", "minor", "+10% lifespan."),
                ],
            },
            {
                "id": "can_co", "name": "Căn Cố", "gloss": "Deep Root",
                "small_name": "Căn Khí", "small": [("health_regen_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Bám Đất (Grip the Soil)", [("khi_huyet_pct", [], 2.5)]),
                    ("Hút Mạch (Draw the Vein)", [("health_regen_pct", [], 2.5)]),
                    ("Cây Cổ (Ancient Root)", [("herb_growth_pct", [], 1.5), ("lifespan_pct", [], 1.5)]),
                ],
                "major": eff("Thâm Căn Cố Đế (Deep-Rooted Stillness)", "Deep-Rooted Stillness", "major",
                             "You cannot be displaced; gain +12% all resistance and +20% health regeneration."),
                "minors": [
                    eff("Mạch Đất (Soil Vein)", "Soil Vein", "minor", "+10% spirit herb yield."),
                    eff("Xanh Bền (Evergreen)", "Evergreen", "minor", "+10% healing power."),
                ],
            },
        ],
        "capstones": [
            cap("xuan_canh", "Xuân Sinh Vạn Vật (Spring Birth of Ten Thousand Herbs)", "Spring Birth of Ten Thousand Herbs", "keystone",
                "Every 3 s, gain 1 Sow stack (cap 6); each stack grants +4% health regeneration and +3% damage more.",
                "Your crit chance is reduced by 10%"),
            cap("thu_hoach", "Thu Thập Kim Mạch (Golden Autumn Reap)", "Golden Autumn Reap", "keystone",
                "Every 6th hit you land triggers a harvest burst: heal 8% max health and deal +30% more damage on that hit.",
                "Your basic speed is reduced by 12%"),
            cap("dong_tang", "Sinh Tức Bất Tuyệt (Unbroken Seasonal Cycle)", "Unbroken Seasonal Cycle", "keystone",
                "+40% health regeneration and +25% incoming healing; cleanse 1 debuff every 6 s.",
                "Your attack is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 118. Giám Thạch Đạo — Way of Ore-Appraisal (craft, tho=30)
    # ------------------------------------------------------------------
    {
        "id": "giam_thach",
        "name": "Giám Thạch Đạo",
        "title": "Điểm Thạch Thành Kim",
        "gloss": "Way of Ore-Appraisal",
        "summary": "Expose structural seams in stone and armor, sundered and critical precision, and refine-grade sharpness.",
        "category": "craft",
        "accent": "#9EA8B8",
        "req": {"elements": {"tho": 30}},
        "silhouette": "sil_giam_thach",
        "road_name": "Giám Bảo Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Giám Thạch (First Glimpse of Ore-Appraisal)",
        "theme_stats": [
            "pierce_pct", "resist_pen_pct", "crit_chance_pct", "crit_damage_pct",
            "accuracy_pct", "refine_grade_chance", "refining_success", "attack_pct",
        ],
        "facets": [
            {
                "id": "quan_mach", "name": "Quan Mạch", "gloss": "Read the Vein",
                "small_name": "Mạch Khí", "small": [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Soi Đá (Inspect the Stone)", [("accuracy_pct", [], 2.5)]),
                    ("Tìm Điểm Yếu (Spot the Flaw)", [("crit_chance_pct", [], 2.0)]),
                    ("Mắt Tinh (Appraiser Eye)", [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nhãn Lực Phân Thạch (Seam-Reading Gaze)", "Seam-Reading Gaze", "major",
                             "Your hits gain +12% accuracy and +8% crit chance; every 5th hit applies Exposed for 3 s."),
                "minors": [
                    eff("Đoán Vết Nứt (Trace the Crack)", "Trace the Crack", "minor", "+10% accuracy."),
                    eff("Ánh Mắt Sắc (Keen Appraisal)", "Keen Appraisal", "minor", "+6% crit chance."),
                ],
            },
            {
                "id": "phan_thach", "name": "Phân Thạch", "gloss": "Split the Seam",
                "small_name": "Phân Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Tách Đá (Split the Vein)", [("pierce_pct", [], 2.5)]),
                    ("Xuyên Khoáng (Piercing Chisel)", [("resist_pen_pct", [], 2.5)]),
                    ("Mở Kẽ (Open the Seam)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Khai Khoáng Phá Giáp (Ore-Splitting Chisel)", "Ore-Splitting Chisel", "major",
                             "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s) and gain +14% armor penetration."),
                "minors": [
                    eff("Mũi Đục Sắc (Sharp Chisel)", "Sharp Chisel", "minor", "+10% pierce."),
                    eff("Xuyên Tầng Đá (Cut the Stratum)", "Cut the Stratum", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "tram_ngoc", "name": "Trảm Ngọc", "gloss": "Cleave the Jade",
                "small_name": "Ngọc Khí", "small": [("crit_damage_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Cắt Ngọc (Jade Cut)", [("crit_damage_pct", [], 2.5)]),
                    ("Nhát Chém Chuẩn (Clean Cleave)", [("attack_pct", [], 2.5)]),
                    ("Phá Thạch (Stone Breaker)", [("crit_damage_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Trảm Ngọc Đoạn Thạch (Jade-Cleaving Strike)", "Jade-Cleaving Strike", "major",
                             "Your crits deal +22% crit damage and gain +12% ward bypass."),
                "minors": [
                    eff("Lưỡi Cắt Sắc (Honed Edge)", "Honed Edge", "minor", "+15% crit damage."),
                    eff("Đòn Nặng (Stonecutter Blow)", "Stonecutter Blow", "minor", "+8% attack."),
                ],
            },
            {
                "id": "tinh_luyen", "name": "Tinh Luyện", "gloss": "Grade Refinement",
                "small_name": "Luyện Khí", "small": [("refine_grade_chance", [], 1.5), ("refining_success", [], 1.5)],
                "notables": [
                    ("Chọn Phôi Tốt (Pick Pure Ore)", [("refine_grade_chance", [], 2.5)]),
                    ("Giữ Tinh Hoa (Preserve Essence)", [("refining_success", [], 2.5)]),
                    ("Rèn Tinh (Fine Temper)", [("refine_grade_chance", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Khoáng Tẩy Tạp (Pure-Ore Temper)", "Pure-Ore Temper", "major",
                             "Gain +10% attack and +10% armor penetration; your hits against Sundered foes deal +12% more damage."),
                "minors": [
                    eff("Ngọc Thô (Raw Jade Eye)", "Raw Jade Eye", "minor", "+12% refining grade chance."),
                    eff("Khéo Lò (Sure Refine)", "Sure Refine", "minor", "+10% refining success rate."),
                ],
            },
            {
                "id": "diem_kim", "name": "Điểm Kim", "gloss": "Touch of Gold",
                "small_name": "Kim Khí", "small": [("crit_chance_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Chạm Vàng (Golden Touch)", [("crit_chance_pct", [], 2.0)]),
                    ("Phá Mạch (Break the Seam)", [("pierce_pct", [], 2.5)]),
                    ("Chuẩn Xác (Exact Strike)", [("accuracy_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Điểm Thạch Phá Hộ (Stone-Tapping Shatter)", "Stone-Tapping Shatter", "major",
                             "Your hits gain +20% ward bypass against shielded foes and +8% crit chance."),
                "minors": [
                    eff("Thử Đá (Probe the Seam)", "Probe the Seam", "minor", "+8% pierce."),
                    eff("Mạch Vàng (Gold Vein)", "Gold Vein", "minor", "+10% refining material yield."),
                ],
            },
        ],
        "capstones": [
            cap("quan_mach", "Nhất Nhãn Thấu Thạch (Single Glance Pierces Stone)", "Single Glance Pierces Stone", "keystone",
                "Every 4th hit you land is a guaranteed crit.",
                "Your max health is reduced by 10%"),
            cap("phan_thach", "Phá Thạch Đoạn Mạch (Sunder the Fault Line)", "Sunder the Fault Line", "keystone",
                "Your crits apply 1 Sundered stack and Exposed for 4 s (once per 2 s) and gain +25% armor penetration.",
                "Your defense is reduced by 12%"),
            cap("tram_ngoc", "Điểm Thạch Thành Kim (Turn Stone to Gold)", "Turn Stone to Gold", "keystone",
                "Deal +40% crit damage and +18% pierce against Sundered or Exposed targets.",
                "Your evade is reduced by 15%"),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("y_med", "Immune to Ten Thousand Poisons"), ("giam_thach", "Sunder the Fault Line")),
    (("dinh_tripod", "Nine Tripods Anchor the Realm"), ("mac_ink", "Wild Cursive Unbound")),
    (("khoi_loi", "Substitute Automaton Shell"), ("tu_bao", "Ten Thousand Treasures Converge")),
    (("kien_abode", "Nine-Palace Golden Sanctuary"), ("nong", "Golden Autumn Reap")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}

EFFECTS: dict[str, dict[str, Any]] = {
    # --- y_med ---
    "Pulse-Reading Cleanse": _dao_eff("y_med", "Every 6 s, cleanse 1 debuff from yourself and restore 2.5% max health.", [
        {"id": "eff:Pulse-Reading Cleanse", "on": "pulse", "limit": {"cooldown": 6.0},
         "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}, {"heal": {"share": 0.025}}]},
    ]),
    "Physician Steady Pulse": _dao_eff("y_med", "+10% healing power.", [
        {"id": "eff:Physician Steady Pulse", "on": "always", "do": [{"mod": {"healing": 10}}]},
    ]),
    "Clear Eye": _dao_eff("y_med", "+10% status resistance.", [
        {"id": "eff:Clear Eye", "on": "always", "do": [{"mod": {"status_resist": 10}}]},
    ]),
    "Silver-Needle Detox": _dao_eff("y_med", "Whenever you cleanse a debuff, gain +12% all resistance for 4 s and 1 Wood buff stack (once per 2 s).", [
        {"id": "eff:Silver-Needle Detox", "on": "cleansed", "limit": {"cooldown": 2.0},
         "do": [{"mod": {"resist": 12, "for": 4}}, {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]},
    ]),
    "Licorice Root": _dao_eff("y_med", "+12% dan_doc resistance.", [
        {"id": "eff:Licorice Root", "on": "always", "do": [{"mod": {"status_resist": 12}}]},
    ]),
    "Expel Miasma": _dao_eff("y_med", "When hit while afflicted by a debuff, cleanse 1 debuff (once per 7 s).", [
        {"id": "eff:Expel Miasma", "on": "was_hit", "limit": {"cooldown": 7.0},
         "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
    ]),
    "Jade-Pouch Spring Pulse": _dao_eff("y_med", "Every 4 s, heal 2% max health; if below 50% health, heal 4% instead.", [
        {"id": "eff:Jade-Pouch Spring Pulse lo", "on": "pulse", "limit": {"cooldown": 4.0},
         "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
         "do": [{"heal": {"share": 0.04}}]},
        {"id": "eff:Jade-Pouch Spring Pulse hi", "on": "pulse", "limit": {"cooldown": 4.0},
         "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
         "do": [{"heal": {"share": 0.02}}]},
    ]),
    "Nourish Origin": _dao_eff("y_med", "+15% health regeneration.", [
        {"id": "eff:Nourish Origin", "on": "always", "do": [{"mod": {"hregen": 15}}]},
    ]),
    "Physician Warm Pulse": _dao_eff("y_med", "+12% incoming healing.", [
        {"id": "eff:Physician Warm Pulse", "on": "always", "do": [{"mod": {"heal_taken": 12}}]},
    ]),
    "Dual-Elixir Synergy": _dao_eff("y_med", "Each time you restore health in combat, gain +8% healing power for 5 s (stacks up to 3 times).",
        counters=[{"id": "y_med_elixir_cnt", "cap": 3, "dur": 5.0}],
        records=[
            {"id": "eff:Dual-Elixir Synergy add", "on": "heal_restored", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "y_med_elixir_cnt", "add": 1}}]},
            {"id": "eff:Dual-Elixir Synergy mod", "on": "always",
             "scale": {"read": "own.counter.y_med_elixir_cnt", "per": 1, "cap": 3},
             "do": [{"mod": {"healing": 8}}]},
        ],
    ),
    "Refined Herb": _world_eff("y_med", "+12% pill effect.", "alchemy"),
    "Filter Dregs": _world_eff("y_med", "+10% alchemy success rate.", "alchemy"),
    "Moxa Meridian Guard": _dao_eff("y_med", "When healed in combat, gain a 3% max-health shield for 4 s (once per 3 s).", [
        {"id": "eff:Moxa Meridian Guard", "on": "heal_restored", "limit": {"cooldown": 3.0},
         "do": [{"shield": {"share": 0.03, "for": 4}}]},
    ]),
    "Physician Calm Spirit": _dao_eff("y_med", "+10% incoming healing.", [
        {"id": "eff:Physician Calm Spirit", "on": "always", "do": [{"mod": {"heal_taken": 10}}]},
    ]),
    "Bitter Draught": _dao_eff("y_med", "Reduce incoming over-time damage by 12%.", [
        {"id": "eff:Bitter Draught", "on": "always", "do": [{"mod": {"dampen_taken": 12}}]},
    ]),
    "Immune to Ten Thousand Poisons": _dao_eff("y_med", "When a debuff is applied to you, immediately cleanse 1 debuff (once per 3 s) and gain +25% status resistance; your attack is reduced by 10%.", [
        {"id": "eff:Immune to Ten Thousand Poisons mod", "on": "always", "do": [{"mod": {"status_resist": 25, "dmg_more": -10}}]},
        {"id": "eff:Immune to Ten Thousand Poisons cln", "on": "status_applied", "limit": {"cooldown": 3.0},
         "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
    ]),
    "Nine-Turn Spring Revival": _dao_eff("y_med", "Once per fight, refuse down, restore 22% max health, and cleanse 2 debuffs; you cannot gain body shield.", [
        {"id": "eff:Nine-Turn Spring Revival mod", "on": "always", "do": [{"mod": {"no_body_shield": 1}}]},
        {"id": "eff:Nine-Turn Spring Revival down", "on": "down", "limit": {"per_fight": 1},
         "do": [{"refuse_down": {"heal_share": 0.22}}, {"cleanse": {"target": "own", "kind": "debuff", "n": 2}}]},
    ]),
    "Apricot Grove Pulse": _dao_eff("y_med", "Each pulse, restore 1.5% max health and grant +6% all resistance for 3 s (stacks up to 3 times); crit damage is reduced by 18%.",
        counters=[{"id": "y_med_apricot_cnt", "cap": 3, "dur": 3.0}],
        records=[
            {"id": "eff:Apricot Grove Pulse base", "on": "always", "do": [{"mod": {"crit_mult": -18}}]},
            {"id": "eff:Apricot Grove Pulse pulse", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"heal": {"share": 0.015}}, {"counter": {"id": "y_med_apricot_cnt", "add": 1}}]},
            {"id": "eff:Apricot Grove Pulse mod", "on": "always",
             "scale": {"read": "own.counter.y_med_apricot_cnt", "per": 1, "cap": 3},
             "do": [{"mod": {"resist": 6}}]},
        ],
    ),

    # --- dinh_tripod ---
    "Cauldron Mass Anchor": _dao_eff("dinh_tripod", "You cannot be displaced; gain +12% defense and +8% max health.", [
        {"id": "eff:Cauldron Mass Anchor", "on": "always", "do": [{"mod": {"unmoved": 1, "L1": 12, "L2": 8}}]},
    ]),
    "Bronze Rim": _dao_eff("dinh_tripod", "+10% defense.", [
        {"id": "eff:Bronze Rim", "on": "always", "do": [{"mod": {"L1": 10}}]},
    ]),
    "Thick Base": _dao_eff("dinh_tripod", "+8% max health.", [
        {"id": "eff:Thick Base", "on": "always", "do": [{"mod": {"L2": 8}}]},
    ]),
    "Mount Tai Tripod Aura": _dao_eff("dinh_tripod", "Every 4 s, apply 1 Weighed stack to the foe for 5 s; your hits deal +12% more damage against Weighed foes.", [
        {"id": "eff:Mount Tai Tripod Aura pulse", "on": "pulse", "limit": {"cooldown": 4.0},
         "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 5}}]},
        {"id": "eff:Mount Tai Tripod Aura dmg", "on": "hit_landed",
         "if": [{"read": "foe.status.weighed", "op": ">=", "value": 1}],
         "do": [{"mod": {"dmg_more": 12, "for": 1}}]},
    ]),
    "Tripod Heavy Aura": _dao_eff("dinh_tripod", "Your crits apply Pressed for 3 s (once per 4 s).", [
        {"id": "eff:Tripod Heavy Aura", "on": "crit", "limit": {"cooldown": 4.0},
         "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
    ]),
    "Sunken Might": _dao_eff("dinh_tripod", "+8% attack.", [
        {"id": "eff:Sunken Might", "on": "always", "do": [{"mod": {"L3": 8}}]},
    ]),
    "Cauldron Hearth Flame": _dao_eff("dinh_tripod", "When you fire an art, gain 1 Fire buff stack and +10% all resistance for 4 s (once per 3 s).", [
        {"id": "eff:Cauldron Hearth Flame", "on": "art_fired", "limit": {"cooldown": 3.0},
         "do": [{"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}, {"mod": {"resist": 10, "for": 4}}]},
    ]),
    "Tripod Glowing Coals": _world_eff("dinh_tripod", "+12% weapon-refining grade chance.", "refining"),
    "Purge Slag": _world_eff("dinh_tripod", "+10% refining success rate.", "refining"),
    "Three-Legged Tripod Stand": _dao_eff("dinh_tripod", "When you block an attack, apply 1 Weighed stack to the attacker and gain a 3% max-health shield for 4 s (once per 2 s).", [
        {"id": "eff:Three-Legged Tripod Stand", "on": "blocked", "limit": {"cooldown": 2.0},
         "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}, {"shield": {"share": 0.03, "for": 4}}]},
    ]),
    "Tripod Foot": _dao_eff("dinh_tripod", "+10 block rating.", [
        {"id": "eff:Tripod Foot", "on": "always", "do": [{"mod": {"block": 10}}]},
    ]),
    "Steady Core": _dao_eff("dinh_tripod", "+10% status resistance.", [
        {"id": "eff:Steady Core", "on": "always", "do": [{"mod": {"status_resist": 10}}]},
    ]),
    "Nine-Turn Tripod Forge": _dao_eff("dinh_tripod", "Every 3 hits you land grant 1 Earth buff stack and +6% defense for 6 s (stacks up to 4 times).",
        counters=[{"id": "dinh_tripod_hit_cnt", "cap": 3}, {"id": "dinh_tripod_def_cnt", "cap": 4, "dur": 6.0}],
        records=[
            {"id": "eff:Nine-Turn Tripod Forge hit", "on": "hit_landed",
             "do": [{"counter": {"id": "dinh_tripod_hit_cnt", "add": 1}}]},
            {"id": "eff:Nine-Turn Tripod Forge proc", "on": "hit_landed",
             "if": [{"read": "own.counter.dinh_tripod_hit_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "dinh_tripod_hit_cnt", "set": 0}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}},
                    {"counter": {"id": "dinh_tripod_def_cnt", "add": 1}}]},
            {"id": "eff:Nine-Turn Tripod Forge mod", "on": "always",
             "scale": {"read": "own.counter.dinh_tripod_def_cnt", "per": 1, "cap": 4},
             "do": [{"mod": {"L1": 6}}]},
        ],
    ),
    "Forging Hammer": _dao_eff("dinh_tripod", "+10% basic attack coefficient.", [
        {"id": "eff:Forging Hammer", "on": "always", "do": [{"mod": {"basic_coef": 10}}]},
    ]),
    "Heat-Tempered": _dao_eff("dinh_tripod", "+8% all resistance.", [
        {"id": "eff:Heat-Tempered", "on": "always", "do": [{"mod": {"resist": 8}}]},
    ]),
    "Nine Tripods Anchor the Realm": _dao_eff("dinh_tripod", "Every 3 s, apply 1 Weighed stack to the foe and gain +6% defense (stacks up to 5 times); your evade is reduced by 15%.",
        counters=[{"id": "dinh_tripod_anchor_cnt", "cap": 5}],
        records=[
            {"id": "eff:Nine Tripods Anchor base", "on": "always", "do": [{"mod": {"evade": -15}}]},
            {"id": "eff:Nine Tripods Anchor pulse", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 5}},
                    {"counter": {"id": "dinh_tripod_anchor_cnt", "add": 1}}]},
            {"id": "eff:Nine Tripods Anchor mod", "on": "always",
             "scale": {"read": "own.counter.dinh_tripod_anchor_cnt", "per": 1, "cap": 5},
             "do": [{"mod": {"L1": 6}}]},
        ],
    ),
    "Thousand-Ton Tripod Crush": _dao_eff("dinh_tripod", "Your hits against Weighed or Pressed foes deal +24% more damage and apply Pressed for 3 s (once per 4 s); your basic speed is reduced by 12%.", [
        {"id": "eff:Thousand-Ton Tripod Crush base", "on": "always", "do": [{"mod": {"basic_speed": -12}}]},
        {"id": "eff:Thousand-Ton Tripod Crush hit", "on": "hit_landed",
         "if": [{"read": "foe.status.weighed", "op": ">=", "value": 1}],
         "do": [{"mod": {"dmg_more": 24, "for": 1}}]},
        {"id": "eff:Thousand-Ton Tripod Crush press", "on": "hit_landed", "limit": {"cooldown": 4.0},
         "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
    ]),
    "Three Legs Steady Heaven": _dao_eff("dinh_tripod", "While above 50% health, gain +22 block rating and +16% all resistance; your escape chance is reduced by 15%.", [
        {"id": "eff:Three Legs Steady Heaven base", "on": "always", "do": [{"mod": {"escape": -15}}]},
        {"id": "eff:Three Legs Steady Heaven hi", "on": "always",
         "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
         "do": [{"mod": {"block": 22, "resist": 16}}]},
    ]),

    # --- mac_ink ---
    "Calligraphy Opening Stroke": _dao_eff("mac_ink", "At fight start, gain +25% art speed for 6 s and apply 1 Snared stack to the foe.", [
        {"id": "eff:Calligraphy Opening Stroke", "on": "fight_start",
         "do": [{"mod": {"art_speed": 25, "for": 6}}, {"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 4}}]},
    ]),
    "Sharp Stroke": _dao_eff("mac_ink", "+10% accuracy.", [
        {"id": "eff:Sharp Stroke", "on": "always", "do": [{"mod": {"acc": 10}}]},
    ]),
    "Flick of Ink": _dao_eff("mac_ink", "+8% art speed.", [
        {"id": "eff:Flick of Ink", "on": "always", "do": [{"mod": {"art_speed": 8}}]},
    ]),
    "Ink-Wash Entanglement": _dao_eff("mac_ink", "When you fire an art, apply 1 Snared stack to the foe for 4 s (once per 2 s); deal +12% more damage to Snared or Bound foes.", [
        {"id": "eff:Ink-Wash Entanglement snare", "on": "art_fired", "limit": {"cooldown": 2.0},
         "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 4}}]},
        {"id": "eff:Ink-Wash Entanglement dmg", "on": "hit_landed",
         "if": [{"read": "foe.status.snared", "op": ">=", "value": 1}],
         "do": [{"mod": {"dmg_more": 12, "for": 1}}]},
    ]),
    "Dense Ink": _dao_eff("mac_ink", "+12% debuff duration.", [
        {"id": "eff:Dense Ink", "on": "always", "do": [{"mod": {"status_dur": 12}}]},
    ]),
    "Drawn-Out Stroke": _dao_eff("mac_ink", "+10% stack duration.", [
        {"id": "eff:Drawn-Out Stroke", "on": "always", "do": [{"mod": {"stack_dur": 10}}]},
    ]),
    "Spirit-Ink Talisman": _dao_eff("mac_ink", "Talismans resolve faster and firing an art grants +10% art speed for 4 s (stacks up to 3 times).",
        counters=[{"id": "mac_ink_tali_cnt", "cap": 3, "dur": 4.0}],
        records=[
            {"id": "eff:Spirit-Ink Talisman fast", "on": "always", "do": [{"mod": {"talisman_fast": 1}}]},
            {"id": "eff:Spirit-Ink Talisman add", "on": "art_fired",
             "do": [{"counter": {"id": "mac_ink_tali_cnt", "add": 1}}]},
            {"id": "eff:Spirit-Ink Talisman mod", "on": "always",
             "scale": {"read": "own.counter.mac_ink_tali_cnt", "per": 1, "cap": 3},
             "do": [{"mod": {"art_speed": 10}}]},
        ],
    ),
    "Calligraphy Ink Economy": _world_eff("mac_ink", "+12% talisman ink efficiency.", "talisman_craft"),
    "Sigil Craft": _world_eff("mac_ink", "+10% talisman power.", "talisman_craft"),
    "Wild Cursive Brush": _dao_eff("mac_ink", "Every 3 arts you fire grant a free brush micro-hit (c_trig 0.4) and restore 4% max linh lực.",
        counters=[{"id": "mac_ink_cursive_cnt", "cap": 3}],
        records=[
            {"id": "eff:Wild Cursive Brush add", "on": "art_fired",
             "do": [{"counter": {"id": "mac_ink_cursive_cnt", "add": 1}}]},
            {"id": "eff:Wild Cursive Brush proc", "on": "art_fired",
             "if": [{"read": "own.counter.mac_ink_cursive_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "mac_ink_cursive_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.4, "tags": ["art"]}},
                    {"gain_qi": {"share": 0.04}}]},
        ],
    ),
    "Overflowing Inkwell": _dao_eff("mac_ink", "+8% max linh lực.", [
        {"id": "eff:Overflowing Inkwell", "on": "always", "do": [{"mod": {"L4": 8}}]},
    ]),
    "Flying Stroke": _dao_eff("mac_ink", "+10% opening haste.", [
        {"id": "eff:Flying Stroke", "on": "always", "do": [{"mod": {"opening_haste": 10}}]},
    ]),
    "Inkwell Depth": _dao_eff("mac_ink", "Art linh lực costs are reduced by 10% and crits restore 2% max linh lực (once per 1.5 s).", [
        {"id": "eff:Inkwell Depth mod", "on": "always", "do": [{"mod": {"cost_red": 0.10}}]},
        {"id": "eff:Inkwell Depth crit", "on": "crit", "limit": {"cooldown": 1.5},
         "do": [{"gain_qi": {"share": 0.02}}]},
    ]),
    "Steady Brushhand": _world_eff("mac_ink", "+10% talisman crafting success.", "talisman_craft"),
    "Soak the Parchment": _dao_eff("mac_ink", "+10% status application chance.", [
        {"id": "eff:Soak the Parchment", "on": "always", "do": [{"mod": {"status_chance_pct": 10}}]},
    ]),
    "Nine-Fold Ink Binding": _dao_eff("mac_ink", "Your arts apply Bound for 2 s (once per 6 s) and +25% status duration; your basic speed is reduced by 10%.", [
        {"id": "eff:Nine-Fold Ink Binding base", "on": "always", "do": [{"mod": {"status_dur": 25, "basic_speed": -10}}]},
        {"id": "eff:Nine-Fold Ink Binding art", "on": "art_fired", "limit": {"cooldown": 6.0},
         "do": [{"status": {"target": "foe", "id": "bound", "stacks": 1, "dur": 2}}]},
    ]),
    "Vermilion-Ink Living Talisman": _dao_eff("mac_ink", "Talismans cast rapidly; each art fired grants +10% damage more for 5 s (stacks up to 3 times); your defense is reduced by 10%.",
        counters=[{"id": "mac_ink_vermilion_cnt", "cap": 3, "dur": 5.0}],
        records=[
            {"id": "eff:Vermilion-Ink Living Talisman base", "on": "always", "do": [{"mod": {"talisman_fast": 1, "L1": -10}}]},
            {"id": "eff:Vermilion-Ink Living Talisman add", "on": "art_fired",
             "do": [{"counter": {"id": "mac_ink_vermilion_cnt", "add": 1}}]},
            {"id": "eff:Vermilion-Ink Living Talisman mod", "on": "always",
             "scale": {"read": "own.counter.mac_ink_vermilion_cnt", "per": 1, "cap": 3},
             "do": [{"mod": {"dmg_more": 10}}]},
        ],
    ),
    "Wild Cursive Unbound": _dao_eff("mac_ink", "Every 3rd art costs 30% less linh lực and looses a sweeping ink strike (c_trig 0.5); your max health is reduced by 12%.",
        counters=[{"id": "mac_ink_unbound_cnt", "cap": 3}],
        records=[
            {"id": "eff:Wild Cursive Unbound base", "on": "always", "do": [{"mod": {"L2": -12}}]},
            {"id": "eff:Wild Cursive Unbound add", "on": "art_fired",
             "do": [{"counter": {"id": "mac_ink_unbound_cnt", "add": 1}}]},
            {"id": "eff:Wild Cursive Unbound proc", "on": "art_fired",
             "if": [{"read": "own.counter.mac_ink_unbound_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "mac_ink_unbound_cnt", "set": 0}},
                    {"mod": {"next_art_cost": -30}},
                    {"free_hit": {"c_trig": 0.5, "tags": ["art"]}}]},
        ],
    ),

    # --- khoi_loi ---
    "Puppet-Shell Guard": _dao_eff("khoi_loi", "At fight start and every 12 s, gain a 6% max-health shell shield for 6 s.", [
        {"id": "eff:Puppet-Shell Guard start", "on": "fight_start", "do": [{"shield": {"share": 0.06, "for": 6}}]},
        {"id": "eff:Puppet-Shell Guard pulse", "on": "pulse", "limit": {"cooldown": 12.0}, "do": [{"shield": {"share": 0.06, "for": 6}}]},
    ]),
    "Riveted Seam": _dao_eff("khoi_loi", "+10 block rating.", [
        {"id": "eff:Riveted Seam", "on": "always", "do": [{"mod": {"block": 10}}]},
    ]),
    "Bronze Frame": _dao_eff("khoi_loi", "+10% artifact defense.", [
        {"id": "eff:Bronze Frame", "on": "always", "do": [{"mod": {"L1": 10}}]},
    ]),
    "Clockwork Pivot": _dao_eff("khoi_loi", "When you evade or block an attack, fire a counter clockwork dart (c_trig 0.35, once per 1.5 s).", [
        {"id": "eff:Clockwork Pivot ev", "on": "evaded", "limit": {"cooldown": 1.5}, "do": [{"free_hit": {"c_trig": 0.35, "tags": ["artifact"]}}]},
        {"id": "eff:Clockwork Pivot bl", "on": "blocked", "limit": {"cooldown": 1.5}, "do": [{"free_hit": {"c_trig": 0.35, "tags": ["artifact"]}}]},
    ]),
    "Swift Gear": _dao_eff("khoi_loi", "+12% companion speed.", [
        {"id": "eff:Swift Gear", "on": "always", "do": [{"mod": {"companion_speed": 12}}]},
    ]),
    "Swivel Axis": _dao_eff("khoi_loi", "+6% evade.", [
        {"id": "eff:Swivel Axis", "on": "always", "do": [{"mod": {"evade": 6}}]},
    ]),
    "Synchronized Automaton Volley": _dao_eff("khoi_loi", "Every 4 hits you land trigger an extra clockwork bolt (c_trig 0.40) and grant +10% companion power for 4 s.",
        counters=[{"id": "khoi_loi_volley_cnt", "cap": 4}],
        records=[
            {"id": "eff:Synchronized Automaton Volley add", "on": "hit_landed",
             "do": [{"counter": {"id": "khoi_loi_volley_cnt", "add": 1}}]},
            {"id": "eff:Synchronized Automaton Volley proc", "on": "hit_landed",
             "if": [{"read": "own.counter.khoi_loi_volley_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "khoi_loi_volley_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.40, "tags": ["artifact"]}},
                    {"mod": {"companion_power": 10, "for": 4}}]},
        ],
    ),
    "Coiled Tension": _world_eff("khoi_loi", "+10% artifact power.", "equip"),
    "Mechanical Bolt": _world_eff("khoi_loi", "+10% artifact attack.", "equip"),
    "Self-Repairing Gearwork": _dao_eff("khoi_loi", "Every 5 s, repair 2.5% max health and gain +10% block rating for 4 s.", [
        {"id": "eff:Self-Repairing Gearwork", "on": "pulse", "limit": {"cooldown": 5.0},
         "do": [{"heal": {"share": 0.025}}, {"mod": {"block": 10, "for": 4}}]},
    ]),
    "Cypress Core": _dao_eff("khoi_loi", "+12% companion health.", [
        {"id": "eff:Cypress Core", "on": "always", "do": [{"mod": {"L2": 12}}]},
    ]),
    "Double Casing": _dao_eff("khoi_loi", "Reduce incoming hit damage by 8% while shielded.", [
        {"id": "eff:Double Casing", "on": "always",
         "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
         "do": [{"mod": {"dmg_more": -8}}]},
    ]),
    "Heavenly Puppet Strings": _dao_eff("khoi_loi", "+15% companion power and +15% companion speed; your hits apply Off-Guard for 2 s (once per 5 s).", [
        {"id": "eff:Heavenly Puppet Strings mod", "on": "always", "do": [{"mod": {"companion_power": 15, "companion_speed": 15}}]},
        {"id": "eff:Heavenly Puppet Strings hit", "on": "hit_landed", "limit": {"cooldown": 5.0},
         "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 2}}]},
    ]),
    "Nimble Fingers": _dao_eff("khoi_loi", "+10% companion power.", [
        {"id": "eff:Nimble Fingers", "on": "always", "do": [{"mod": {"companion_power": 10}}]},
    ]),
    "Brass Lens": _dao_eff("khoi_loi", "+10% accuracy.", [
        {"id": "eff:Brass Lens", "on": "always", "do": [{"mod": {"acc": 10}}]},
    ]),
    "Substitute Automaton Shell": _dao_eff("khoi_loi", "At fight start and every 14 s, gain an 8% max-health decoy shell; while shielded, reduce damage taken by 20%; your incoming healing is reduced by 15%.", [
        {"id": "eff:Substitute Automaton Shell base", "on": "always", "do": [{"mod": {"heal_taken": -15}}]},
        {"id": "eff:Substitute Automaton Shell start", "on": "fight_start", "do": [{"shield": {"share": 0.08, "for": 6}}]},
        {"id": "eff:Substitute Automaton Shell pulse", "on": "pulse", "limit": {"cooldown": 14.0}, "do": [{"shield": {"share": 0.08, "for": 6}}]},
        {"id": "eff:Substitute Automaton Shell ward", "on": "always",
         "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
         "do": [{"mod": {"dmg_more": -20}}]},
    ]),
    "Hundred-Gear Synchronized Volley": _dao_eff("khoi_loi", "Every 4 hits you land fire a clockwork bolt (c_trig 0.45) and grant +20% companion speed; your evade is reduced by 10%.",
        counters=[{"id": "khoi_loi_hundred_cnt", "cap": 4}],
        records=[
            {"id": "eff:Hundred-Gear Synchronized Volley base", "on": "always", "do": [{"mod": {"companion_speed": 20, "evade": -10}}]},
            {"id": "eff:Hundred-Gear Synchronized Volley add", "on": "hit_landed",
             "do": [{"counter": {"id": "khoi_loi_hundred_cnt", "add": 1}}]},
            {"id": "eff:Hundred-Gear Synchronized Volley proc", "on": "hit_landed",
             "if": [{"read": "own.counter.khoi_loi_hundred_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "khoi_loi_hundred_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45, "tags": ["artifact"]}}]},
        ],
    ),
    "Perpetual Clockwork Core": _dao_eff("khoi_loi", "Every 4 s, repair 3.5% max health and gain +12 block rating; your linh lực regeneration is reduced by 15%.", [
        {"id": "eff:Perpetual Clockwork Core mod", "on": "always", "do": [{"mod": {"block": 12, "regen": -15}}]},
        {"id": "eff:Perpetual Clockwork Core pulse", "on": "pulse", "limit": {"cooldown": 4.0},
         "do": [{"heal": {"share": 0.035}}]},
    ]),

    # --- kien_abode ---
    "Cornerstone Pillar Anchor": _dao_eff("kien_abode", "You cannot be displaced; while holding a shield, gain +14% defense and +10% all resistance.", [
        {"id": "eff:Cornerstone Pillar Anchor base", "on": "always", "do": [{"mod": {"unmoved": 1}}]},
        {"id": "eff:Cornerstone Pillar Anchor sh", "on": "always",
         "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
         "do": [{"mod": {"L1": 14, "resist": 10}}]},
    ]),
    "Abode Deep Footing": _dao_eff("kien_abode", "+10% defense.", [
        {"id": "eff:Abode Deep Footing", "on": "always", "do": [{"mod": {"L1": 10}}]},
    ]),
    "Ashlar Wall": _dao_eff("kien_abode", "+10% body shield.", [
        {"id": "eff:Ashlar Wall", "on": "always", "do": [{"mod": {"ward_pct": 10}}]},
    ]),
    "Sanctuary Dome Ward": _dao_eff("kien_abode", "At fight start and every 10 s, gain a 6% max-health ward shield for 6 s; cast wards last 20% longer.", [
        {"id": "eff:Sanctuary Dome Ward dur", "on": "always", "do": [{"mod": {"cast_ward_dur": 20}}]},
        {"id": "eff:Sanctuary Dome Ward start", "on": "fight_start", "do": [{"shield": {"share": 0.06, "for": 6}}]},
        {"id": "eff:Sanctuary Dome Ward pulse", "on": "pulse", "limit": {"cooldown": 10.0}, "do": [{"shield": {"share": 0.06, "for": 6}}]},
    ]),
    "Braced Rafters": _dao_eff("kien_abode", "+12% ward efficiency.", [
        {"id": "eff:Braced Rafters", "on": "always", "do": [{"mod": {"ward_pct": 12}}]},
    ]),
    "Load-Bearing Beam": _dao_eff("kien_abode", "+12% cast ward duration.", [
        {"id": "eff:Load-Bearing Beam", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]},
    ]),
    "Leyline Formation Seat": _dao_eff("kien_abode", "When your ward absorbs damage, gain 1 Earth buff stack and +8% all resistance for 4 s (once per 2 s).", [
        {"id": "eff:Leyline Formation Seat", "on": "ward_absorbed", "limit": {"cooldown": 2.0},
         "do": [{"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}}, {"mod": {"resist": 8, "for": 4}}]},
    ]),
    "Leyline Node": _world_eff("kien_abode", "+12% formation power.", "formation_craft"),
    "Balanced Upkeep": _world_eff("kien_abode", "+12% formation upkeep efficiency.", "formation_upkeep"),
    "Nine-Palace Balance": _dao_eff("kien_abode", "Every 6 s, cleanse 1 debuff and reduce incoming damage by 10% for 3 s.", [
        {"id": "eff:Nine-Palace Balance", "on": "pulse", "limit": {"cooldown": 6.0},
         "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}, {"mod": {"dmg_more": -10, "for": 3}}]},
    ]),
    "Insulated Wall": _dao_eff("kien_abode", "+8% all resistance.", [
        {"id": "eff:Insulated Wall", "on": "always", "do": [{"mod": {"resist": 8}}]},
    ]),
    "Sealed Threshold": _dao_eff("kien_abode", "+10% status resistance.", [
        {"id": "eff:Sealed Threshold", "on": "always", "do": [{"mod": {"status_resist": 10}}]},
    ]),
    "Pavilion Frame Guard": _dao_eff("kien_abode", "When you fire an art, gain a 4% max-health shield for 4 s (once per 4 s).", [
        {"id": "eff:Pavilion Frame Guard", "on": "art_fired", "limit": {"cooldown": 4.0},
         "do": [{"shield": {"share": 0.04, "for": 4}}]},
    ]),
    "Carpenter Square": _world_eff("kien_abode", "Cave-abode formation power +12%.", "cave_abode"),
    "Crossbeam": _dao_eff("kien_abode", "+10% shield efficiency.", [
        {"id": "eff:Crossbeam", "on": "always", "do": [{"mod": {"ward_pct": 10}}]},
    ]),
    "Sky-Propping Pillar": _dao_eff("kien_abode", "You cannot be displaced; while holding a shield, gain +18% defense and +15% all resistance; your escape chance is reduced by 20%.", [
        {"id": "eff:Sky-Propping Pillar base", "on": "always", "do": [{"mod": {"unmoved": 1, "escape": -20}}]},
        {"id": "eff:Sky-Propping Pillar sh", "on": "always",
         "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
         "do": [{"mod": {"L1": 18, "resist": 15}}]},
    ]),
    "Nine-Palace Golden Sanctuary": _dao_eff("kien_abode", "Cast wards last 30% longer and shields are 30% stronger; when your ward absorbs damage, heal 1.5% max health (once per 2 s); your attack is reduced by 10%.", [
        {"id": "eff:Nine-Palace Golden Sanctuary mod", "on": "always", "do": [{"mod": {"cast_ward_dur": 30, "ward_pct": 30, "L3": -10}}]},
        {"id": "eff:Nine-Palace Golden Sanctuary ward", "on": "ward_absorbed", "limit": {"cooldown": 2.0},
         "do": [{"heal": {"share": 0.015}}]},
    ]),
    "Unshakeable Foundation": _dao_eff("kien_abode", "Every 5 s, gain a 4% max-health shield and cleanse 1 debuff; your basic speed is reduced by 12%.", [
        {"id": "eff:Unshakeable Foundation mod", "on": "always", "do": [{"mod": {"basic_speed": -12}}]},
        {"id": "eff:Unshakeable Foundation pulse", "on": "pulse", "limit": {"cooldown": 5.0},
         "do": [{"shield": {"share": 0.04, "for": 4}}, {"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
    ]),

    # --- tu_bao ---
    "Rolling Treasure Flow": _dao_eff("tu_bao", "At fight start, gain +12% attack and +12% linh lực regeneration for 8 s.", [
        {"id": "eff:Rolling Treasure Flow", "on": "fight_start", "do": [{"mod": {"L3": 12, "regen": 12, "for": 8}}]},
    ]),
    "Steady Interest": _world_eff("tu_bao", "+15% mission income.", "missions"),
    "Merchant Luck": _world_eff("tu_bao", "+10% fortunate encounter chance.", "events"),
    "Hundred-Treasure Might": _dao_eff("tu_bao", "While holding a shield, gain +15% damage more and +10% crit chance.", [
        {"id": "eff:Hundred-Treasure Might", "on": "always",
         "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
         "do": [{"mod": {"dmg_more": 15, "crit": 10}}]},
    ]),
    "Treasure Spirit": _world_eff("tu_bao", "+12% artifact power.", "equip"),
    "Golden Gleam": _world_eff("tu_bao", "+10% artifact attack.", "equip"),
    "Coin-Shield Reserve": _dao_eff("tu_bao", "At fight start, gain a 10% max-health shield for 8 s; when a shield breaks, deal a golden burst hit (c_trig 0.45).", [
        {"id": "eff:Coin-Shield Reserve start", "on": "fight_start", "do": [{"shield": {"share": 0.10, "for": 8}}]},
        {"id": "eff:Coin-Shield Reserve brk", "on": "shield_broken", "do": [{"free_hit": {"c_trig": 0.45, "tags": ["artifact"]}}]},
    ]),
    "Gold Buckler": _dao_eff("tu_bao", "+10% artifact defense.", [
        {"id": "eff:Gold Buckler", "on": "always", "do": [{"mod": {"L1": 10}}]},
    ]),
    "Gilded Ward": _dao_eff("tu_bao", "+10% ward efficiency.", [
        {"id": "eff:Gilded Ward", "on": "always", "do": [{"mod": {"ward_pct": 10}}]},
    ]),
    "Hoard-to-Qi Exchange": _dao_eff("tu_bao", "When you fire an art, gain a 3% max-health shield for 4 s and restore 3% max linh lực (once per 3 s).", [
        {"id": "eff:Hoard-to-Qi Exchange", "on": "art_fired", "limit": {"cooldown": 3.0},
         "do": [{"shield": {"share": 0.03, "for": 4}}, {"gain_qi": {"share": 0.03}}]},
    ]),
    "Vault Satchel": _dao_eff("tu_bao", "+8% max linh lực.", [
        {"id": "eff:Vault Satchel", "on": "always", "do": [{"mod": {"L4": 8}}]},
    ]),
    "Golden Scales": _world_eff("tu_bao", "+10% mission rewards and world bargain fortune.", "economy"),
    "Golden Oath Strike": _dao_eff("tu_bao", "Every 5th hit you land deals +20% more damage and grants 1 Metal buff stack.",
        counters=[{"id": "tu_bao_oath_cnt", "cap": 5}],
        records=[
            {"id": "eff:Golden Oath Strike add", "on": "hit_landed",
             "do": [{"counter": {"id": "tu_bao_oath_cnt", "add": 1}}]},
            {"id": "eff:Golden Oath Strike proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tu_bao_oath_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tu_bao_oath_cnt", "set": 0}},
                    {"mod": {"dmg_more": 20, "for": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "metal", "n": 1}}]},
        ],
    ),
    "Shrewd Eye": _world_eff("tu_bao", "+8% fortunate encounter chance.", "events"),
    "Vault Guard": _dao_eff("tu_bao", "+10% artifact defense.", [
        {"id": "eff:Vault Guard", "on": "always", "do": [{"mod": {"L1": 10}}]},
    ]),
    "Ten Thousand Treasures Converge": _dao_eff("tu_bao", "While holding a shield, gain +22% damage more; every 5th hit triggers a golden treasure burst (c_trig 0.45); your status resistance is reduced by 15%.",
        counters=[{"id": "tu_bao_converge_cnt", "cap": 5}],
        records=[
            {"id": "eff:Ten Thousand Treasures Converge base", "on": "always", "do": [{"mod": {"status_resist": -15}}]},
            {"id": "eff:Ten Thousand Treasures Converge sh", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 22}}]},
            {"id": "eff:Ten Thousand Treasures Converge add", "on": "hit_landed",
             "do": [{"counter": {"id": "tu_bao_converge_cnt", "add": 1}}]},
            {"id": "eff:Ten Thousand Treasures Converge proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tu_bao_converge_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tu_bao_converge_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45, "tags": ["artifact"]}}]},
        ],
    ),
    "Golden Mountain Shield-Bank": _dao_eff("tu_bao", "At fight start, gain a 14% max-health shield; when a shield breaks, restore 20% max linh lực and gain +20% damage more for 4 s; your evade is reduced by 10%.", [
        {"id": "eff:Golden Mountain Shield-Bank base", "on": "always", "do": [{"mod": {"evade": -10}}]},
        {"id": "eff:Golden Mountain Shield-Bank start", "on": "fight_start", "do": [{"shield": {"share": 0.14, "for": 8}}]},
        {"id": "eff:Golden Mountain Shield-Bank brk", "on": "shield_broken",
         "do": [{"gain_qi": {"share": 0.20}}, {"mod": {"dmg_more": 20, "for": 4}}]},
    ]),
    "Golden Sovereign Spend": _dao_eff("tu_bao", "When you fire an art while above 50% linh lực, gain a 5% max-health shield and +18% crit chance for 3 s; art linh lực costs are increased by 12%.", [
        {"id": "eff:Golden Sovereign Spend base", "on": "always", "do": [{"mod": {"cost_red": -0.12}}]},
        {"id": "eff:Golden Sovereign Spend art", "on": "art_fired",
         "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
         "do": [{"shield": {"share": 0.05, "for": 3}}, {"mod": {"crit": 18, "for": 3}}]},
    ]),

    # --- nong ---
    "Spring Rain Nourishment": _dao_eff("nong", "Every 4 s, gain 1 Wood buff stack and heal 1.8% max health.", [
        {"id": "eff:Spring Rain Nourishment", "on": "pulse", "limit": {"cooldown": 4.0},
         "do": [{"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}, {"heal": {"share": 0.018}}]},
    ]),
    "Fertile Loam": _world_eff("nong", "+15% spirit herb growth.", "herb_field"),
    "First Sprout": _dao_eff("nong", "+12% health regeneration.", [
        {"id": "eff:First Sprout", "on": "always", "do": [{"mod": {"hregen": 12}}]},
    ]),
    "Midsummer Vitality": _dao_eff("nong", "While above 50% health, gain +25% health regeneration and +15% linh lực regeneration.", [
        {"id": "eff:Midsummer Vitality", "on": "always",
         "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
         "do": [{"mod": {"hregen": 25, "regen": 15}}]},
    ]),
    "Irrigate": _dao_eff("nong", "+12% health regeneration scaling.", [
        {"id": "eff:Irrigate", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]},
    ]),
    "Harvest Morning Dew": _dao_eff("nong", "+10% linh lực regeneration.", [
        {"id": "eff:Harvest Morning Dew", "on": "always", "do": [{"mod": {"regen": 10}}]},
    ]),
    "Autumn Reap": _dao_eff("nong", "Every 4 hits you land heal 2.5% max health and extend your active buff stacks.",
        counters=[{"id": "nong_reap_cnt", "cap": 4}],
        records=[
            {"id": "eff:Autumn Reap mod", "on": "always", "do": [{"mod": {"stack_dur": 10}}]},
            {"id": "eff:Autumn Reap add", "on": "hit_landed",
             "do": [{"counter": {"id": "nong_reap_cnt", "add": 1}}]},
            {"id": "eff:Autumn Reap proc", "on": "hit_landed",
             "if": [{"read": "own.counter.nong_reap_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "nong_reap_cnt", "set": 0}}, {"heal": {"share": 0.025}}]},
        ],
    ),
    "Full Grain": _dao_eff("nong", "+12% healing power.", [
        {"id": "eff:Full Grain", "on": "always", "do": [{"mod": {"healing": 12}}]},
    ]),
    "Preserve Crop": _dao_eff("nong", "+12% stack duration.", [
        {"id": "eff:Preserve Crop", "on": "always", "do": [{"mod": {"stack_dur": 12}}]},
    ]),
    "Winter Granary Reserve": _dao_eff("nong", "+12% max health; when health drops below 40%, heal 8% max health and gain +20% incoming healing for 5 s (once per 15 s).", [
        {"id": "eff:Winter Granary Reserve base", "on": "always", "do": [{"mod": {"L2": 12}}]},
        {"id": "eff:Winter Granary Reserve save", "on": "was_hit", "limit": {"cooldown": 15.0},
         "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
         "do": [{"heal": {"share": 0.08}}, {"mod": {"heal_taken": 20, "for": 5}}]},
    ]),
    "Harvest Deep Taproot": _dao_eff("nong", "+8% max health.", [
        {"id": "eff:Harvest Deep Taproot", "on": "always", "do": [{"mod": {"L2": 8}}]},
    ]),
    "Seasonal Longevity": _world_eff("nong", "+10% lifespan.", "lifespan"),
    "Deep-Rooted Stillness": _dao_eff("nong", "You cannot be displaced; gain +12% all resistance and +20% health regeneration.", [
        {"id": "eff:Deep-Rooted Stillness", "on": "always", "do": [{"mod": {"unmoved": 1, "resist": 12, "hregen": 20}}]},
    ]),
    "Soil Vein": _world_eff("nong", "+10% spirit herb yield.", "herb_field"),
    "Evergreen": _dao_eff("nong", "+10% healing power.", [
        {"id": "eff:Evergreen", "on": "always", "do": [{"mod": {"healing": 10}}]},
    ]),
    "Spring Birth of Ten Thousand Herbs": _dao_eff("nong", "Every 3 s, gain 1 Sow stack (cap 6); each stack grants +4% health regeneration and +3% damage more; your crit chance is reduced by 10%.",
        counters=[{"id": "nong_sow_cnt", "cap": 6, "growing": True}],
        records=[
            {"id": "eff:Spring Birth of Ten Thousand Herbs base", "on": "always", "do": [{"mod": {"crit": -10}}]},
            {"id": "eff:Spring Birth of Ten Thousand Herbs pulse", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "nong_sow_cnt", "add": 1}}]},
            {"id": "eff:Spring Birth of Ten Thousand Herbs mod", "on": "always",
             "scale": {"read": "own.counter.nong_sow_cnt", "per": 1, "cap": 6},
             "do": [{"mod": {"hregen": 4, "dmg_more": 3}}]},
        ],
    ),
    "Golden Autumn Reap": _dao_eff("nong", "Every 6th hit you land triggers a harvest burst: heal 8% max health and deal +30% more damage on that hit; your basic speed is reduced by 12%.",
        counters=[{"id": "nong_golden_cnt", "cap": 6}],
        records=[
            {"id": "eff:Golden Autumn Reap base", "on": "always", "do": [{"mod": {"basic_speed": -12}}]},
            {"id": "eff:Golden Autumn Reap add", "on": "hit_landed",
             "do": [{"counter": {"id": "nong_golden_cnt", "add": 1}}]},
            {"id": "eff:Golden Autumn Reap proc", "on": "hit_landed",
             "if": [{"read": "own.counter.nong_golden_cnt", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "nong_golden_cnt", "set": 0}},
                    {"heal": {"share": 0.08}},
                    {"mod": {"dmg_more": 30, "for": 1}}]},
        ],
    ),
    "Unbroken Seasonal Cycle": _dao_eff("nong", "+40% health regeneration and +25% incoming healing; cleanse 1 debuff every 6 s; your attack is reduced by 10%.", [
        {"id": "eff:Unbroken Seasonal Cycle base", "on": "always", "do": [{"mod": {"hregen": 40, "heal_taken": 25, "L3": -10}}]},
        {"id": "eff:Unbroken Seasonal Cycle pulse", "on": "pulse", "limit": {"cooldown": 6.0},
         "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
    ]),

    # --- giam_thach ---
    "Seam-Reading Gaze": _dao_eff("giam_thach", "Your hits gain +12% accuracy and +8% crit chance; every 5th hit applies Exposed for 3 s.",
        counters=[{"id": "giam_thach_seam_cnt", "cap": 5}],
        records=[
            {"id": "eff:Seam-Reading Gaze base", "on": "always", "do": [{"mod": {"acc": 12, "crit": 8}}]},
            {"id": "eff:Seam-Reading Gaze add", "on": "hit_landed",
             "do": [{"counter": {"id": "giam_thach_seam_cnt", "add": 1}}]},
            {"id": "eff:Seam-Reading Gaze proc", "on": "hit_landed",
             "if": [{"read": "own.counter.giam_thach_seam_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "giam_thach_seam_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Trace the Crack": _dao_eff("giam_thach", "+10% accuracy.", [
        {"id": "eff:Trace the Crack", "on": "always", "do": [{"mod": {"acc": 10}}]},
    ]),
    "Keen Appraisal": _dao_eff("giam_thach", "+6% crit chance.", [
        {"id": "eff:Keen Appraisal", "on": "always", "do": [{"mod": {"crit": 6}}]},
    ]),
    "Ore-Splitting Chisel": _dao_eff("giam_thach", "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s) and gain +14% armor penetration.", [
        {"id": "eff:Ore-Splitting Chisel pen", "on": "always", "do": [{"mod": {"pen": 14}}]},
        {"id": "eff:Ore-Splitting Chisel crit", "on": "crit", "limit": {"cooldown": 1.5},
         "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]},
    ]),
    "Sharp Chisel": _dao_eff("giam_thach", "+10% pierce.", [
        {"id": "eff:Sharp Chisel", "on": "always", "do": [{"mod": {"pierce": 10}}]},
    ]),
    "Cut the Stratum": _dao_eff("giam_thach", "+10% resistance penetration.", [
        {"id": "eff:Cut the Stratum", "on": "always", "do": [{"mod": {"pen": 10}}]},
    ]),
    "Jade-Cleaving Strike": _dao_eff("giam_thach", "Your crits deal +22% crit damage and gain +12% ward bypass.", [
        {"id": "eff:Jade-Cleaving Strike", "on": "always", "do": [{"mod": {"crit_mult": 22, "bypass": 12}}]},
    ]),
    "Honed Edge": _dao_eff("giam_thach", "+15% crit damage.", [
        {"id": "eff:Honed Edge", "on": "always", "do": [{"mod": {"crit_mult": 15}}]},
    ]),
    "Stonecutter Blow": _dao_eff("giam_thach", "+8% attack.", [
        {"id": "eff:Stonecutter Blow", "on": "always", "do": [{"mod": {"L3": 8}}]},
    ]),
    "Pure-Ore Temper": _dao_eff("giam_thach", "Gain +10% attack and +10% armor penetration; your hits against Sundered foes deal +12% more damage.", [
        {"id": "eff:Pure-Ore Temper base", "on": "always", "do": [{"mod": {"L3": 10, "pen": 10}}]},
        {"id": "eff:Pure-Ore Temper hit", "on": "hit_landed",
         "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
         "do": [{"mod": {"dmg_more": 12, "for": 1}}]},
    ]),
    "Raw Jade Eye": _world_eff("giam_thach", "+12% refining grade chance.", "refining"),
    "Sure Refine": _world_eff("giam_thach", "+10% refining success rate.", "refining"),
    "Stone-Tapping Shatter": _dao_eff("giam_thach", "Your hits gain +20% ward bypass against shielded foes and +8% crit chance.", [
        {"id": "eff:Stone-Tapping Shatter", "on": "always", "do": [{"mod": {"bypass": 20, "crit": 8}}]},
    ]),
    "Probe the Seam": _dao_eff("giam_thach", "+8% pierce.", [
        {"id": "eff:Probe the Seam", "on": "always", "do": [{"mod": {"pierce": 8}}]},
    ]),
    "Gold Vein": _world_eff("giam_thach", "+10% refining material yield.", "refining"),
    "Single Glance Pierces Stone": _dao_eff("giam_thach", "Every 4th hit you land is a guaranteed crit; your max health is reduced by 10%.",
        counters=[{"id": "giam_thach_glance_cnt", "cap": 4}],
        records=[
            {"id": "eff:Single Glance Pierces Stone base", "on": "always", "do": [{"mod": {"L2": -10}}]},
            {"id": "eff:Single Glance Pierces Stone add", "on": "hit_landed",
             "do": [{"counter": {"id": "giam_thach_glance_cnt", "add": 1}}]},
            {"id": "eff:Single Glance Pierces Stone proc", "on": "hit_landed",
             "if": [{"read": "own.counter.giam_thach_glance_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "giam_thach_glance_cnt", "set": 0}}, {"mod": {"sure_crit": 1, "for": 1}}]},
        ],
    ),
    "Sunder the Fault Line": _dao_eff("giam_thach", "Your crits apply 1 Sundered stack and Exposed for 4 s (once per 2 s) and gain +25% armor penetration; your defense is reduced by 12%.", [
        {"id": "eff:Sunder the Fault Line base", "on": "always", "do": [{"mod": {"pen": 25, "L1": -12}}]},
        {"id": "eff:Sunder the Fault Line crit", "on": "crit", "limit": {"cooldown": 2.0},
         "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 4}}]},
    ]),
    "Turn Stone to Gold": _dao_eff("giam_thach", "Deal +40% crit damage and +18% pierce against Sundered or Exposed targets; your evade is reduced by 15%.", [
        {"id": "eff:Turn Stone to Gold base", "on": "always", "do": [{"mod": {"evade": -15}}]},
        {"id": "eff:Turn Stone to Gold hit", "on": "hit_landed",
         "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
         "do": [{"mod": {"crit_mult": 40, "pierce": 18, "for": 1}}]},
    ]),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "y_med": {
        "name": "Y Đạo",
        "title": "Hạnh Lâm Diệu Thủ",
        "gloss": "Đạo Y Dược",
        "summary": "Bắt mạch tẩy độc, kháng đan độc thương tổn và nối nhịp hồi phục nhu hòa.",
    },
    "dinh_tripod": {
        "name": "Đỉnh Đạo",
        "title": "Cửu Đỉnh Trấn Nhạc",
        "gloss": "Đạo Cửu Đỉnh",
        "summary": "Sức nặng trấn áp của đỉnh đồng, áp chế đối thủ và tăng phẩm chất luyện khí.",
    },
    "mac_ink": {
        "name": "Mặc Đạo",
        "title": "Lạc Bút Sinh Linh",
        "gloss": "Đạo Thư Mặc",
        "summary": "Nét bút linh động, trận mực trói bước, cộng hưởng phù mực và thảo thư liên hoàn.",
    },
    "khoi_loi": {
        "name": "Khôi Lỗi Đạo",
        "title": "Cơ Quan Bách Biến",
        "gloss": "Đạo Khôi Lỗi",
        "summary": "Vỏ thế thân cơ quan, loạt tiễn đồng bộ từ pháp bảo và tự động tu bổ.",
    },
    "kien_abode": {
        "name": "Kiến Đạo",
        "title": "Định Trụ Lập Cương",
        "gloss": "Đạo Kiến Trúc",
        "summary": "Trụ đá định cương, tăng cường trận pháp động phủ và hộ tráo thánh điện kiên cố.",
    },
    "tu_bao": {
        "name": "Tụ Bảo Đạo",
        "title": "Nạp Bách Bảo Khí",
        "gloss": "Đạo Tụ Bảo",
        "summary": "Cộng hưởng linh bảo, tăng lợi tức thương lộ và bùng nổ hộ thuẫn kim ngân.",
    },
    "nong": {
        "name": "Nông Đạo",
        "title": "Tứ Thời Canh Tác",
        "gloss": "Đạo Linh Nông",
        "summary": "Gieo trồng thu hái theo bốn mùa, tăng trưởng linh thảo và hồi phục bền bỉ.",
    },
    "giam_thach": {
        "name": "Giám Thạch Đạo",
        "title": "Điểm Thạch Thành Kim",
        "gloss": "Đạo Giám Thạch",
        "summary": "Soi thấu khe nứt khoáng thạch, phá giáp bạo kích chuẩn xác và tinh luyện thượng phẩm.",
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
    # y_med
    "Pulse-Reading Cleanse": {"name": "Vọng Khí Tầm Nguyên", "summary": "Mỗi 6 giây, thanh tẩy 1 trạng thái bất lợi và hồi 2,5% sinh lực tối đa."},
    "Physician Steady Pulse": {"name": "Định Mạch", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Clear Eye": {"name": "Minh Nhãn", "summary": "Tăng 10% kháng trạng thái."},
    "Silver-Needle Detox": {"name": "Ngân Châm Tẩy Độc", "summary": "Mỗi khi thanh tẩy trạng thái bất lợi, tăng 12% mọi kháng tính trong 4 giây và nhận 1 tầng Mộc (tối đa mỗi 2 giây)."},
    "Licorice Root": {"name": "Cam Thảo", "summary": "Tăng 12% kháng đan độc."},
    "Expel Miasma": {"name": "Đuổi Tà", "summary": "Khi bị đánh lúc đang mang trạng thái bất lợi, thanh tẩy 1 trạng thái bất lợi (tối đa mỗi 7 giây)."},
    "Jade-Pouch Spring Pulse": {"name": "Thanh Nang Hồi Xuân", "summary": "Mỗi 4 giây hồi 2% sinh lực tối đa; nếu dưới 50% sinh lực thì hồi 4%."},
    "Nourish Origin": {"name": "Dưỡng Nguyên", "summary": "Tăng 15% hồi phục sinh lực."},
    "Physician Warm Pulse": {"name": "Hơi Ấm", "summary": "Tăng 12% lượng trị liệu nhận vào."},
    "Dual-Elixir Synergy": {"name": "Dược Thạch Tương Sinh", "summary": "Mỗi lần hồi sinh lực trong chiến đấu, tăng 8% hiệu quả trị liệu trong 5 giây (tối đa 3 tầng)."},
    "Refined Herb": {"name": "Tinh Dược", "summary": "Tăng 12% hiệu quả đan dược."},
    "Filter Dregs": {"name": "Lọc Cặn", "summary": "Tăng 10% tỷ lệ luyện đan thành công."},
    "Moxa Meridian Guard": {"name": "Ngải Cứu Hộ Mạch", "summary": "Khi được hồi phục trong chiến đấu, nhận hộ thuẫn 3% sinh lực tối đa trong 4 giây (tối đa mỗi 3 giây)."},
    "Physician Calm Spirit": {"name": "An Thần", "summary": "Tăng 10% lượng trị liệu nhận vào."},
    "Bitter Draught": {"name": "Thuốc Đắng", "summary": "Giảm 12% sát thương theo nhịp nhận vào."},
    "Immune to Ten Thousand Poisons": {"name": "Bách Độc Bất Xâm", "summary": "Khi chịu trạng thái bất lợi, lập tức thanh tẩy 1 trạng thái (tối đa mỗi 3 giây) và tăng 25% kháng trạng thái; giảm 10% công kích."},
    "Nine-Turn Spring Revival": {"name": "Cửu Chuyển Hồi Xuân", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 22% sinh lực tối đa và thanh tẩy 2 trạng thái bất lợi; không thể nhận hộ thể."},
    "Apricot Grove Pulse": {"name": "Hạnh Lâm Tế Thế", "summary": "Mỗi nhịp hồi 1,5% sinh lực tối đa và tăng 6% mọi kháng tính trong 3 giây (tối đa 3 tầng); giảm 18% sát thương bạo kích."},
    # dinh_tripod
    "Cauldron Mass Anchor": {"name": "Trọng Đỉnh Trấn Khí", "summary": "Không thể bị đẩy lùi; tăng 12% phòng ngự và 8% sinh lực tối đa."},
    "Bronze Rim": {"name": "Vỏ Đồng", "summary": "Tăng 10% phòng ngự."},
    "Thick Base": {"name": "Đáy Dày", "summary": "Tăng 8% sinh lực tối đa."},
    "Mount Tai Tripod Aura": {"name": "Thái Sơn Đỉnh Trấn", "summary": "Mỗi 4 giây áp đặt 1 tầng Trĩu Nặng lên kẻ địch trong 5 giây; đòn đánh lên kẻ địch bị Trĩu Nặng gây thêm 12% sát thương."},
    "Tripod Heavy Aura": {"name": "Áp Thế", "summary": "Đòn bạo kích gây Trấn Áp trong 3 giây (tối đa mỗi 4 giây)."},
    "Sunken Might": {"name": "Khí Trầm", "summary": "Tăng 8% công kích."},
    "Cauldron Hearth Flame": {"name": "Đỉnh Hỏa Phần Tâm", "summary": "Khi thi triển pháp quyết, nhận 1 tầng Hỏa và tăng 10% mọi kháng tính trong 4 giây (tối đa mỗi 3 giây)."},
    "Tripod Glowing Coals": {"name": "Đỏ Lửa", "summary": "Tăng 12% cơ hội thăng phẩm khi luyện khí."},
    "Purge Slag": {"name": "Tẩy Tạp", "summary": "Tăng 10% tỷ lệ luyện khí thành công."},
    "Three-Legged Tripod Stand": {"name": "Tam Túc Đỉnh Lập", "summary": "Khi đỡ gạt thành công, áp đặt 1 tầng Trĩu Nặng lên kẻ tấn công và nhận hộ thuẫn 3% sinh lực tối đa trong 4 giây (tối đa mỗi 2 giây)."},
    "Tripod Foot": {"name": "Chân Đỉnh", "summary": "Tăng 10 điểm đỡ gạt."},
    "Steady Core": {"name": "Định Thần", "summary": "Tăng 10% kháng trạng thái."},
    "Nine-Turn Tripod Forge": {"name": "Cửu Chuyển Luyện Đỉnh", "summary": "Mỗi 3 đòn đánh trúng, nhận 1 tầng Thổ và tăng 6% phòng ngự trong 6 giây (tối đa 4 tầng)."},
    "Forging Hammer": {"name": "Búa Rèn", "summary": "Tăng 10% hệ số công kích cơ bản."},
    "Heat-Tempered": {"name": "Chống Lửa", "summary": "Tăng 8% mọi kháng tính."},
    "Nine Tripods Anchor the Realm": {"name": "Cửu Đỉnh Trấn Sơn Hà", "summary": "Mỗi 3 giây áp đặt 1 tầng Trĩu Nặng lên kẻ địch và tăng 6% phòng ngự (tối đa 5 tầng); giảm 15% né tránh."},
    "Thousand-Ton Tripod Crush": {"name": "Thiên Quân Đỉnh Áp", "summary": "Đòn đánh lên kẻ địch bị Trĩu Nặng hoặc Trấn Áp gây thêm 24% sát thương và gây Trấn Áp trong 3 giây (tối đa mỗi 4 giây); giảm 12% tốc độ đánh cơ bản."},
    "Three Legs Steady Heaven": {"name": "Tam Túc Định Càn Khôn", "summary": "Khi sinh lực trên 50%, tăng 22 điểm đỡ gạt và 16% mọi kháng tính; giảm 15% tỷ lệ thoát thân."},
    # mac_ink
    "Calligraphy Opening Stroke": {"name": "Khai Bút Thành Trận", "summary": "Đầu trận, tăng 25% tốc độ thi triển pháp quyết trong 6 giây và gây 1 tầng Trói Chân lên kẻ địch."},
    "Sharp Stroke": {"name": "Nét Sắc", "summary": "Tăng 10% chính xác."},
    "Flick of Ink": {"name": "Vẩy Mực", "summary": "Tăng 8% tốc độ thi triển pháp quyết."},
    "Ink-Wash Entanglement": {"name": "Thủy Mặc Triền Thân", "summary": "Khi thi triển pháp quyết, gây 1 tầng Trói Chân trong 4 giây (tối đa mỗi 2 giây); gây thêm 12% sát thương lên mục tiêu bị Trói Chân hoặc Giam Hãm."},
    "Dense Ink": {"name": "Mực Đậm", "summary": "Tăng 12% thời gian duy trì trạng thái bất lợi."},
    "Drawn-Out Stroke": {"name": "Nét Kéo Dài", "summary": "Tăng 10% thời gian duy trì tầng hiệu ứng."},
    "Spirit-Ink Talisman": {"name": "Linh Mặc Thư Phù", "summary": "Phù chú phát động nhanh hơn; mỗi pháp quyết thi triển tăng 10% tốc độ pháp quyết trong 4 giây (tối đa 3 tầng)."},
    "Calligraphy Ink Economy": {"name": "Tiết Mực", "summary": "Tăng 12% hiệu suất mực phù."},
    "Sigil Craft": {"name": "Vẽ Bùa", "summary": "Tăng 10% uy lực phù chú."},
    "Wild Cursive Brush": {"name": "Cuồng Thảo Phi Bút", "summary": "Mỗi 3 pháp quyết thi triển tung thêm một nét bút phụ (hệ số 0,4) và hồi 4% linh lực tối đa."},
    "Overflowing Inkwell": {"name": "Mực Tràn", "summary": "Tăng 8% linh lực tối đa."},
    "Flying Stroke": {"name": "Nét Bay", "summary": "Tăng 10% tốc độ khai cuộc."},
    "Inkwell Depth": {"name": "Tích Mặc Thành Uyên", "summary": "Giảm 10% tiêu hao linh lực pháp quyết; đòn bạo kích hồi 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Steady Brushhand": {"name": "Vững Tay Bút", "summary": "Tăng 10% tỷ lệ chế phù thành công."},
    "Soak the Parchment": {"name": "Thấm Giấy", "summary": "Tăng 10% xác suất gây trạng thái."},
    "Nine-Fold Ink Binding": {"name": "Mặc Tỏa Cửu U", "summary": "Pháp quyết gây Giam Hãm trong 2 giây (tối đa mỗi 6 giây) và tăng 25% thời gian trạng thái; giảm 10% tốc độ đánh cơ bản."},
    "Vermilion-Ink Living Talisman": {"name": "Chu Sa Thanh Mặc Phù", "summary": "Phù chú thi triển cấp tốc; mỗi pháp quyết tăng 10% sát thương trong 5 giây (tối đa 3 tầng); giảm 10% phòng ngự."},
    "Wild Cursive Unbound": {"name": "Cuồng Thảo Độc Bộ", "summary": "Mỗi pháp quyết thứ 3 giảm 30% linh lực tiêu hao và tung thêm một nhát quét mực (hệ số 0,5); giảm 12% sinh lực tối đa."},
    # khoi_loi
    "Puppet-Shell Guard": {"name": "Khôi Giáp Hộ Chủ", "summary": "Đầu trận và mỗi 12 giây, nhận hộ thuẫn vỏ rối 6% sinh lực tối đa trong 6 giây."},
    "Riveted Seam": {"name": "Đinh Tán Chắc", "summary": "Tăng 10 điểm đỡ gạt."},
    "Bronze Frame": {"name": "Khung Đồng", "summary": "Tăng 10% phòng ngự pháp bảo."},
    "Clockwork Pivot": {"name": "Linh Xảo Cơ Quan", "summary": "Khi né tránh hoặc đỡ gạt thành công, bắn ra một mũi tên cơ quan phản công (hệ số 0,35, tối đa mỗi 1,5 giây)."},
    "Swift Gear": {"name": "Bánh Răng Nhanh", "summary": "Tăng 12% tốc độ linh thú và khôi lỗi."},
    "Swivel Axis": {"name": "Trục Xoay", "summary": "Tăng 6% né tránh."},
    "Synchronized Automaton Volley": {"name": "Cơ Quan Tề Phát", "summary": "Mỗi 4 đòn đánh trúng bắn thêm một phát cơ quan (hệ số 0,40) và tăng 10% uy lực đồng hành trong 4 giây."},
    "Coiled Tension": {"name": "Lò Xo Nén", "summary": "Tăng 10% uy lực pháp bảo."},
    "Mechanical Bolt": {"name": "Mũi Tên Máy", "summary": "Tăng 10% công kích pháp bảo."},
    "Self-Repairing Gearwork": {"name": "Tự Động Tu Bổ", "summary": "Mỗi 5 giây tự sửa 2,5% sinh lực tối đa và tăng 10 điểm đỡ gạt trong 4 giây."},
    "Cypress Core": {"name": "Gỗ Bách", "summary": "Tăng 12% sinh lực đồng hành."},
    "Double Casing": {"name": "Vỏ Kép", "summary": "Giảm 8% sát thương nhận vào khi đang có hộ thuẫn."},
    "Heavenly Puppet Strings": {"name": "Thiên Cơ Dẫn Tuyến", "summary": "Tăng 15% uy lực và tốc độ đồng hành; đòn đánh gây Thất Thủ trong 2 giây (tối đa mỗi 5 giây)."},
    "Nimble Fingers": {"name": "Ngón Khéo", "summary": "Tăng 10% uy lực đồng hành."},
    "Brass Lens": {"name": "Mắt Máy", "summary": "Tăng 10% chính xác."},
    "Substitute Automaton Shell": {"name": "Thế Thân Khôi Lỗi", "summary": "Đầu trận và mỗi 14 giây, nhận vỏ thế thân 8% sinh lực tối đa; khi còn hộ thuẫn, giảm 20% sát thương nhận vào; giảm 15% hồi phục nhận vào."},
    "Hundred-Gear Synchronized Volley": {"name": "Bách Cơ Tề Phát", "summary": "Mỗi 4 đòn đánh trúng bắn thêm tiễn cơ quan (hệ số 0,45) và tăng 20% tốc độ đồng hành; giảm 10% né tránh."},
    "Perpetual Clockwork Core": {"name": "Vĩnh Động Cơ Tâm", "summary": "Mỗi 4 giây sửa 3,5% sinh lực tối đa và tăng 12 điểm đỡ gạt; giảm 15% hồi phục linh lực."},
    # kien_abode
    "Cornerstone Pillar Anchor": {"name": "Lập Trụ Bất Di", "summary": "Không thể bị đẩy lùi; khi đang có hộ thuẫn, tăng 14% phòng ngự và 10% mọi kháng tính."},
    "Abode Deep Footing": {"name": "Móng Sâu", "summary": "Tăng 10% phòng ngự."},
    "Ashlar Wall": {"name": "Tường Đá", "summary": "Tăng 10% hộ thể."},
    "Sanctuary Dome Ward": {"name": "Thánh Điện Hộ Tráo", "summary": "Đầu trận và mỗi 10 giây, nhận hộ tráo 6% sinh lực tối đa trong 6 giây; hộ tráo thi triển duy trì lâu hơn 20%."},
    "Braced Rafters": {"name": "Kèo Vững", "summary": "Tăng 12% hiệu quả hộ tráo."},
    "Load-Bearing Beam": {"name": "Cột Chống", "summary": "Tăng 12% thời gian duy trì hộ tráo."},
    "Leyline Formation Seat": {"name": "Địa Mạch Trận Cước", "summary": "Khi hộ tráo hấp thụ sát thương, nhận 1 tầng Thổ và tăng 8% mọi kháng tính trong 4 giây (tối đa mỗi 2 giây)."},
    "Leyline Node": {"name": "Tụ Linh Trận", "summary": "Tăng 12% uy lực trận pháp."},
    "Balanced Upkeep": {"name": "Giảm Hao Trận", "summary": "Giảm 12% tiêu hao duy trì trận pháp."},
    "Nine-Palace Balance": {"name": "Cửu Cung Điều Hòa", "summary": "Mỗi 6 giây thanh tẩy 1 trạng thái bất lợi và giảm 10% sát thương nhận vào trong 3 giây."},
    "Insulated Wall": {"name": "Tường Kháng", "summary": "Tăng 8% mọi kháng tính."},
    "Sealed Threshold": {"name": "Cửa Kín", "summary": "Tăng 10% kháng trạng thái."},
    "Pavilion Frame Guard": {"name": "Cung Khuyết Hộ Thể", "summary": "Khi thi triển pháp quyết, nhận hộ thuẫn 4% sinh lực tối đa trong 4 giây (tối đa mỗi 4 giây)."},
    "Carpenter Square": {"name": "Thước Mộc", "summary": "Tăng 12% uy lực trận pháp động phủ."},
    "Crossbeam": {"name": "Xà Ngang", "summary": "Tăng 10% hiệu quả hộ thuẫn."},
    "Sky-Propping Pillar": {"name": "Kình Thiên Cự Trụ", "summary": "Không thể bị đẩy lùi; khi còn hộ thuẫn, tăng 18% phòng ngự và 15% mọi kháng tính; giảm 20% tỷ lệ thoát thân."},
    "Nine-Palace Golden Sanctuary": {"name": "Cửu Cung Kim Thành Tráo", "summary": "Hộ tráo duy trì lâu hơn 30% và mạnh hơn 30%; khi hộ tráo hấp thụ sát thương, hồi 1,5% sinh lực tối đa (tối đa mỗi 2 giây); giảm 10% công kích."},
    "Unshakeable Foundation": {"name": "Bất Bại Căn Cơ", "summary": "Mỗi 5 giây nhận hộ thuẫn 4% sinh lực tối đa và thanh tẩy 1 trạng thái bất lợi; giảm 12% tốc độ đánh cơ bản."},
    # tu_bao
    "Rolling Treasure Flow": {"name": "Tài Nguyên Cổn Cổn", "summary": "Đầu trận, tăng 12% công kích và 12% hồi phục linh lực trong 8 giây."},
    "Steady Interest": {"name": "Lợi Tức", "summary": "Tăng 15% thu nhập nhiệm vụ."},
    "Merchant Luck": {"name": "Duyên Buôn", "summary": "Tăng 10% cơ duyên gặp kỳ ngộ."},
    "Hundred-Treasure Might": {"name": "Bách Bảo Trợ Uy", "summary": "Khi đang có hộ thuẫn, tăng 15% sát thương gây ra và 10% tỷ lệ bạo kích."},
    "Treasure Spirit": {"name": "Linh Bảo", "summary": "Tăng 12% uy lực pháp bảo."},
    "Golden Gleam": {"name": "Ánh Vàng", "summary": "Tăng 10% công kích pháp bảo."},
    "Coin-Shield Reserve": {"name": "Kim Tiền Hộ Thuẫn", "summary": "Đầu trận nhận hộ thuẫn 10% sinh lực tối đa trong 8 giây; khi hộ thuẫn vỡ, tung một đòn kim quang phản nổ (hệ số 0,45)."},
    "Gold Buckler": {"name": "Lá Chắn Vàng", "summary": "Tăng 10% phòng ngự pháp bảo."},
    "Gilded Ward": {"name": "Tráo Dày", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Hoard-to-Qi Exchange": {"name": "Tụ Bảo Sinh Linh", "summary": "Khi thi triển pháp quyết, nhận hộ thuẫn 3% sinh lực tối đa trong 4 giây và hồi 3% linh lực tối đa (tối đa mỗi 3 giây)."},
    "Vault Satchel": {"name": "Túi Càn Khôn", "summary": "Tăng 8% linh lực tối đa."},
    "Golden Scales": {"name": "Cân Vàng", "summary": "Tăng 10% phần thưởng nhiệm vụ và vận buôn."},
    "Golden Oath Strike": {"name": "Nhất Nặc Thiên Kim", "summary": "Mỗi đòn thứ 5 gây thêm 20% sát thương và nhận 1 tầng Kim."},
    "Shrewd Eye": {"name": "Khéo Léo", "summary": "Tăng 8% cơ duyên."},
    "Vault Guard": {"name": "Bảo Kê", "summary": "Tăng 10% phòng ngự pháp bảo."},
    "Ten Thousand Treasures Converge": {"name": "Vạn Bảo Quy Tông", "summary": "Khi đang có hộ thuẫn, tăng 22% sát thương; mỗi đòn thứ 5 kích nổ bảo quang (hệ số 0,45); giảm 15% kháng trạng thái."},
    "Golden Mountain Shield-Bank": {"name": "Kim Sơn Hộ Thân", "summary": "Đầu trận nhận hộ thuẫn 14% sinh lực tối đa; khi hộ thuẫn vỡ, hồi 20% linh lực tối đa và tăng 20% sát thương trong 4 giây; giảm 10% né tránh."},
    "Golden Sovereign Spend": {"name": "Nhất Trịch Thiên Kim", "summary": "Khi thi triển pháp quyết lúc trên 50% linh lực, nhận hộ thuẫn 5% sinh lực tối đa và tăng 18% tỷ lệ bạo kích trong 3 giây; tiêu hao linh lực pháp quyết tăng 12%."},
    # nong
    "Spring Rain Nourishment": {"name": "Xuân Vũ Nhuận Điền", "summary": "Mỗi 4 giây nhận 1 tầng Mộc và hồi 1,8% sinh lực tối đa."},
    "Fertile Loam": {"name": "Đất Tơi", "summary": "Tăng 15% tốc độ sinh trưởng linh thảo."},
    "First Sprout": {"name": "Nảy Mầm", "summary": "Tăng 12% hồi phục sinh lực."},
    "Midsummer Vitality": {"name": "Hạ Nhật Sinh Cơ", "summary": "Khi sinh lực trên 50%, tăng 25% hồi phục sinh lực và 15% hồi phục linh lực."},
    "Irrigate": {"name": "Tưới Nước", "summary": "Tăng 12% hệ số hồi phục sinh lực."},
    "Harvest Morning Dew": {"name": "Sương Sớm", "summary": "Tăng 10% hồi phục linh lực."},
    "Autumn Reap": {"name": "Thu Liễm Quy Nguyên", "summary": "Mỗi 4 đòn đánh trúng hồi 2,5% sinh lực tối đa và kéo dài thời gian tầng tăng cường."},
    "Full Grain": {"name": "Hạt Chắc", "summary": "Tăng 12% hiệu quả trị liệu."},
    "Preserve Crop": {"name": "Giữ Mùa", "summary": "Tăng 12% thời gian duy trì tầng hiệu ứng."},
    "Winter Granary Reserve": {"name": "Đông Tàng Dưỡng Nguyên", "summary": "Tăng 12% sinh lực tối đa; khi sinh lực xuống dưới 40%, hồi 8% sinh lực tối đa và tăng 20% trị liệu nhận vào trong 5 giây (tối đa mỗi 15 giây)."},
    "Harvest Deep Taproot": {"name": "Rễ Sâu", "summary": "Tăng 8% sinh lực tối đa."},
    "Seasonal Longevity": {"name": "Tuổi Thọ Dài", "summary": "Tăng 10% thọ nguyên."},
    "Deep-Rooted Stillness": {"name": "Thâm Căn Cố Đế", "summary": "Không thể bị đẩy lùi; tăng 12% mọi kháng tính và 20% hồi phục sinh lực."},
    "Soil Vein": {"name": "Mạch Đất", "summary": "Tăng 10% sản lượng linh thảo."},
    "Evergreen": {"name": "Xanh Bền", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Spring Birth of Ten Thousand Herbs": {"name": "Xuân Sinh Vạn Vật", "summary": "Mỗi 3 giây nhận 1 tầng Gieo Hạt (tối đa 6), mỗi tầng tăng 4% hồi phục sinh lực và 3% sát thương; giảm 10% tỷ lệ bạo kích."},
    "Golden Autumn Reap": {"name": "Thu Thập Kim Mạch", "summary": "Mỗi đòn thứ 6 kích hoạt thu hoạch: hồi 8% sinh lực tối đa và gây thêm 30% sát thương ở đòn đó; giảm 12% tốc độ đánh cơ bản."},
    "Unbroken Seasonal Cycle": {"name": "Sinh Tức Bất Tuyệt", "summary": "Tăng 40% hồi phục sinh lực và 25% trị liệu nhận vào; mỗi 6 giây thanh tẩy 1 trạng thái bất lợi; giảm 10% công kích."},
    # giam_thach
    "Seam-Reading Gaze": {"name": "Nhãn Lực Phân Thạch", "summary": "Tăng 12% chính xác và 8% tỷ lệ bạo kích; mỗi đòn thứ 5 gây Phơi Bày trong 3 giây."},
    "Trace the Crack": {"name": "Đoán Vết Nứt", "summary": "Tăng 10% chính xác."},
    "Keen Appraisal": {"name": "Ánh Mắt Sắc", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Ore-Splitting Chisel": {"name": "Khai Khoáng Phá Giáp", "summary": "Đòn bạo kích gây 1 tầng Phá Giáp trong 4 giây (tối đa mỗi 1,5 giây) và tăng 14% xuyên giáp."},
    "Sharp Chisel": {"name": "Mũi Đục Sắc", "summary": "Tăng 10% xuyên thấu."},
    "Cut the Stratum": {"name": "Xuyên Tầng Đá", "summary": "Tăng 10% xuyên kháng tính."},
    "Jade-Cleaving Strike": {"name": "Trảm Ngọc Đoạn Thạch", "summary": "Đòn bạo kích tăng 22% sát thương bạo kích và 12% xuyên hộ tráo."},
    "Honed Edge": {"name": "Lưỡi Cắt Sắc", "summary": "Tăng 15% sát thương bạo kích."},
    "Stonecutter Blow": {"name": "Đòn Nặng", "summary": "Tăng 8% công kích."},
    "Pure-Ore Temper": {"name": "Tinh Khoáng Tẩy Tạp", "summary": "Tăng 10% công kích và 10% xuyên giáp; đánh vào mục tiêu bị Phá Giáp gây thêm 12% sát thương."},
    "Raw Jade Eye": {"name": "Ngọc Thô", "summary": "Tăng 12% cơ hội thăng phẩm khi luyện khí."},
    "Sure Refine": {"name": "Khéo Lò", "summary": "Tăng 10% tỷ lệ luyện khí thành công."},
    "Stone-Tapping Shatter": {"name": "Điểm Thạch Phá Hộ", "summary": "Đòn đánh tăng 20% xuyên hộ tráo trước mục tiêu có hộ thuẫn và tăng 8% tỷ lệ bạo kích."},
    "Probe the Seam": {"name": "Thử Đá", "summary": "Tăng 8% xuyên thấu."},
    "Gold Vein": {"name": "Mạch Vàng", "summary": "Tăng 10% sản lượng vật liệu tinh luyện."},
    "Single Glance Pierces Stone": {"name": "Nhất Nhãn Thấu Thạch", "summary": "Mỗi đòn thứ 4 chắc chắn bạo kích; giảm 10% sinh lực tối đa."},
    "Sunder the Fault Line": {"name": "Phá Thạch Đoạn Mạch", "summary": "Đòn bạo kích gây 1 tầng Phá Giáp và Phơi Bày trong 4 giây (tối đa mỗi 2 giây) và tăng 25% xuyên giáp; giảm 12% phòng ngự."},
    "Turn Stone to Gold": {"name": "Điểm Thạch Thành Kim", "summary": "Tăng 40% sát thương bạo kích và 18% xuyên thấu lên mục tiêu bị Phá Giáp hoặc Phơi Bày; giảm 15% né tránh."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
