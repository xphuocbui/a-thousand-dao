#!/usr/bin/env python3
"""Wave 9b modular Dao Way definitions (8 Open Heaven Ways, Docs 135-142).

Ways:
  135. nhat_thuc  — Nhật Thực Đạo (Way of the Eclipse) [heaven]
  136. thai_hu    — Thái Hư Đạo (Way of the Great Vacuum) [heaven]
  137. thai_co    — Thái Cổ Đạo (Way of Primordial Antiquity) [heaven]
  138. tam_dang   — Tâm Đăng Đạo (Way of the Soul-Lamp) [heaven]
  139. hanh_lo    — Hành Lộ Đạo (Way of the Long Pilgrimage) [heaven]
  140. son_ha     — Sơn Hà Đạo (Way of Mountains & Rivers) [heaven]
  141. tue_nguyet — Tuế Nguyệt Đạo (Way of Passing Years) [heaven]
  142. tao_hoa    — Tạo Hóa Đạo (Way of Genesis & Providence) [heaven]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave9b import SILHOUETTES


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
    # 135. Nhật Thực Đạo — Way of the Eclipse (heaven)
    # ------------------------------------------------------------------
    {
        "id": "nhat_thuc",
        "name": "Nhật Thực Đạo",
        "title": "Nhật Thực Thiên Quang",
        "gloss": "Way of the Eclipse",
        "summary": "Fuses Darkness (Ám) eclipse veils and Light (Quang) corona supernovas — blinding and eroding foes through Shadow Veil evasion before detonating amplified Solar crits.",
        "category": "heaven",
        "accent": "#4B3B78",
        "req": {},
        "silhouette": "sil_nhat_thuc",
        "road_name": "Nhật Thực Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Nhật Thực (First Glimpse of the Eclipse)",
        "theme_stats": [
            "accuracy_pct", "evade_pct", "crit_chance_pct", "crit_damage_pct",
            "attack_pct", "resist_pen_pct", "pierce_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "am_nhat", "name": "Ám Nhật", "gloss": "Darkening Sun",
                "small_name": "Ám Khí", "small": [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Thực Ảnh (Eclipse Shadow)", [("evade_pct", [], 2.5)]),
                    ("Hắc Mục (Darkened Gaze)", [("accuracy_pct", [], 2.5)]),
                    ("Bán Ảnh (Penumbra Step)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nhật Thực Tế Nhật (Eclipse Veil)", "Eclipse Veil", "major",
                             "At fight start and every 8 s, enter Eclipse Veil for 3.5 s, gaining Veiled, +22% evade, and +2 Shadow Veil (Darkness) buff stacks, while applying 1 Blinded and 1 Shadow Erosion (Darkness) debuff stack to the foe."),
                "minors": [
                    eff("Nguyệt Ảnh Già Thiên (Shadow Crescent)", "Shadow Crescent", "minor",
                        "+10% evade; your Darkness (Chaos) hits grant 1 Shadow Veil (Darkness) buff stack for 6 s (once per 2 s)."),
                    eff("Ảm Mục (Dimmed Gaze)", "Dimmed Gaze", "minor",
                        "Your hits have a 30% chance to apply 1 Blinded stack for 3 s (once per 1.5 s); Light and Darkness hits always apply 1 Blinded stack (once per 2.5 s)."),
                ],
            },
            {
                "id": "nhat_quan", "name": "Nhật Quán", "gloss": "Corona Halo",
                "small_name": "Quang Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Kim Ô Quán (Golden Corona)", [("crit_chance_pct", [], 2.5)]),
                    ("Liệt Dương (Blazing Rim)", [("crit_damage_pct", [], 3.5)]),
                    ("Quang Bạo (Solar Flare)", [("crit_chance_pct", [], 1.5), ("attack_pct", ["light"], 1.5)]),
                ],
                "major": eff("Nhật Miện Bộc Phát (Blazing Corona Eruption)", "Blazing Corona Eruption", "major",
                             "Every 8 s (first at 3 s), unleash a 4 s Corona surge granting +25% crit chance, +40% crit damage, and +14% more Light and Darkness damage."),
                "minors": [
                    eff("Quang Viền (Solar Rim)", "Solar Rim", "minor",
                        "+8% crit chance (+10% additional crit chance for Light and Darkness hits)."),
                    eff("Hỏa Hoa Nhật Miện (Corona Spark)", "Corona Spark", "minor",
                        "Your crits deal +25% crit damage against Blinded foes, plus +10% crit damage per Shadow Erosion stack on the foe (up to +50%)."),
                ],
            },
            {
                "id": "thien_cau", "name": "Thiên Cẩu", "gloss": "Celestial Hound Devour",
                "small_name": "Phệ Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Thực Nhật (Sun-Eater)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Vân (Pierce the Cloud)", [("pierce_pct", [], 2.5)]),
                    ("Ám Phệ (Shadow Fang)", [("attack_pct", ["chaos"], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Cẩu Thực Nhật (Devour the Light)", "Devour the Light", "major",
                             "Hitting a Blinded, Eroded, or Shadow-Eroded foe drains 3% of their max linh lực to yourself, inflicts 1 Eroded stack (4 s), and grants +18% more damage for 2.5 s (once per 2 s)."),
                "minors": [
                    eff("Thực Quang Xuyên Phá (Piercing Eclipse)", "Piercing Eclipse", "minor",
                        "+10% pierce; your Light hits bypass 15% of enemy ward shields."),
                    eff("Ám Thực (Umbral Bite)", "Umbral Bite", "minor",
                        "+12% more damage against Blinded foes, plus +4% more damage per Eroded stack on the foe (up to +20%)."),
                ],
            },
            {
                "id": "hoan_quang", "name": "Hoàn Quang", "gloss": "Returning Radiance",
                "small_name": "Hoàn Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Phục Minh (Returning Dawn)", [("art_speed_pct", [], 2.5)]),
                    ("Thấu Quang (Penetrating Ray)", [("resist_pen_pct", [], 2.5)]),
                    ("Tinh Quang (Starlight Pulse)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Toàn Thực Phục Quang (Dawn After Totality)", "Dawn After Totality", "major",
                             "When you fire an art, restore 4% max linh lực, cleanse 1 debuff stack, and gain +15% art speed for 4 s (once per 3 s)."),
                "minors": [
                    eff("Xuyên Quang (Penetrating Ray)", "Penetrating Ray", "minor",
                        "+50 resist penetration (+100 total for Light and Darkness hits)."),
                    eff("Chiêm Tinh Thực Nhật (Eclipse Foresight)", "Eclipse Foresight", "minor",
                        "During world events, sense celestial omens more clearly (+10% escape)."),
                ],
            },
            {
                "id": "tinh_huy", "name": "Tinh Huy", "gloss": "Star-Shadow Alignment",
                "small_name": "Tinh Khí", "small": [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Giao Thực (Conjunction)", [("evade_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                    ("Lệ Quang (Sharp Corona)", [("accuracy_pct", [], 2.5)]),
                    ("Nguyệt Miện (Lunar Rim)", [("crit_damage_pct", [], 3.0)]),
                ],
                "major": eff("Bản Ảnh Phản Diệu (Umbral Counter-Flare)", "Umbral Counter-Flare", "major",
                             "When you evade an attack, loose a counter Light flare (c 0.65) that applies 1 Blinded stack (3 s) and restores 2% max linh lực (once per 1.2 s)."),
                "minors": [
                    eff("Bán Ảnh Bộ (Penumbra Stride)", "Penumbra Stride", "minor", "+8% evade and +10% tick evade."),
                    eff("Lệ Nhãn (Eclipse Sharp Sight)", "Eclipse Sharp Sight", "minor", "+15% accuracy and +1.5% max linh lực restored on crit."),
                ],
            },
        ],
        "capstones": [
            cap("am_nhat", "Toàn Nhật Thực Cảnh (Total Eclipse Totality)", "Total Eclipse Totality", "keystone",
                "At fight start, become untargetable for 2 s and gain 3 Shadow Veil stacks; during Eclipse Veil gain +25% evade and +20% tick evade.",
                "You cannot hold a body shield."),
            cap("nhat_quan", "Nhật Miện Phần Thiên (Corona Supernova)", "Corona Supernova", "keystone",
                "Your crits against Blinded foes deal +35% more damage, refresh Blinded (3 s), and inflict 1 Eroded stack (4 s).",
                "Your basic attacks deal 15% less damage."),
            cap("thien_cau", "Nhật Nguyệt Giao Thực (Twin-Phase Orbit)", "Twin-Phase Orbit", "keystone",
                "Every 3rd hit toggles between Umbra (+18% evade, +2 Shadow Veil stacks) and Corona (+25% more damage, +15% art speed for 4 s) phases.",
                "Your block rating is reduced by 20."),
        ],
    },

    # ------------------------------------------------------------------
    # 136. Thái Hư Đạo — Way of the Great Vacuum (heaven)
    # ------------------------------------------------------------------
    {
        "id": "thai_hu",
        "name": "Thái Hư Đạo",
        "title": "Thái Hư Vô Ngại",
        "gloss": "Way of the Great Vacuum",
        "summary": "Ethereal empty-space phasing with high evade, tick dodging, and near-weightless linh lực casting cost.",
        "category": "heaven",
        "accent": "#B8E1FF",
        "req": {},
        "silhouette": "sil_thai_hu",
        "road_name": "Thái Hư Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Thái Hư (First Glimpse of the Great Vacuum)",
        "theme_stats": [
            "evade_pct", "art_cost_pct", "art_speed_pct", "than_thuc_cost_pct",
            "linh_luc_regen_pct", "escape_pct", "soul_res_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "hu_khong", "name": "Hư Không", "gloss": "Empty Space",
                "small_name": "Hư Khí", "small": [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Không Bộ (Void Step)", [("evade_pct", [], 2.5)]),
                    ("Độn Tích (Vanishing Trace)", [("escape_pct", [], 2.5)]),
                    ("Phiêu Diêu (Weightless Drift)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Độn Nhập Thái Hư (Phase Into Vacuum)", "Phase Into Vacuum", "major",
                             "Every 6 s, phase into the Vacuum for 2 s, gaining +22% evade and +15% tick evade."),
                "minors": [
                    eff("Hư Bộ (Void Step)", "Void Step", "minor", "+8% evade."),
                    eff("Không Ảnh (Hollow Silhouette)", "Hollow Silhouette", "minor", "+12% escape."),
                ],
            },
            {
                "id": "tiet_khi", "name": "Tiết Khí", "gloss": "Effortless Cast",
                "small_name": "Tiết Khí", "small": [("art_cost_pct", [], 1.5), ("than_thuc_cost_pct", [], 1.5)],
                "notables": [
                    ("Khinh Chú (Light Chant)", [("art_cost_pct", [], 2.5)]),
                    ("Tĩnh Thức (Quiet Sense)", [("than_thuc_cost_pct", [], 2.5)]),
                    ("Vô Trở (Frictionless)", [("art_cost_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vô Ngại Thi Triển (Weightless Casting)", "Weightless Casting", "major",
                             "Reduce art linh lực cost by 15% and gain +10% art speed while above 50% linh lực."),
                "minors": [
                    eff("Sơ Kinh (Sparse Meridian)", "Sparse Meridian", "minor", "Reduce art linh lực cost by 8%."),
                    eff("Trừng Thức (Clear Mind-Sea)", "Clear Mind-Sea", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "vo_tuong", "name": "Vô Tướng", "gloss": "Formless Phasing",
                "small_name": "Vô Tướng Khí", "small": [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Tán Lực (Dispersing Void)", [("resist_pct", [], 2.5)]),
                    ("Hư Tâm (Empty Mind)", [("soul_res_pct", [], 2.5)]),
                    ("Vô Hình (Formless)", [("evade_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Vô Tướng Tán Lực (Formless Dispersion)", "Formless Dispersion", "major",
                             "When hit, dampen incoming damage by 18% and gain +8% evade for 2 s (once per 2 s)."),
                "minors": [
                    eff("Hư Chu (Empty Vacuum Vessel)", "Empty Vacuum Vessel", "minor", "+8% soul resistance."),
                    eff("Khinh Khí (Thin Ether)", "Thin Ether", "minor", "+8% elemental resistance."),
                ],
            },
            {
                "id": "hoi_luu", "name": "Hồi Lưu", "gloss": "Vacuum Return",
                "small_name": "Hồi Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Tức Lưu (Quiet Stream)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tật Ảnh (Swift Flow)", [("art_speed_pct", [], 2.5)]),
                    ("Hồi Hư (Void Reflux)", [("linh_luc_regen_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Thái Hư Hồi Lưu (Vacuum Refill)", "Vacuum Refill", "major",
                             "When you evade an attack, restore 5% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Tịch Tức (Void Quiet Breath)", "Void Quiet Breath", "minor", "+10% linh lực regeneration."),
                    eff("Tật Hư (Swift Void)", "Swift Void", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "van_hanh", "name": "Vận Hành", "gloss": "Void Circulation",
                "small_name": "Vận Khí", "small": [("evade_pct", [], 1.5), ("art_cost_pct", [], 1.5)],
                "notables": [
                    ("Du Hư (Astral Drift)", [("evade_pct", [], 2.0), ("art_cost_pct", [], 1.5)]),
                    ("Thanh Phong (Clear Wind)", [("escape_pct", [], 2.5)]),
                    ("Hư Âm (Hollow Echo)", [("linh_luc_regen_pct", [], 2.5)]),
                ],
                "major": eff("Du Hư Ngoại Cảnh (Astral Drift)", "Astral Drift", "major",
                             "Every 3rd art you fire costs 35% less linh lực and grants +15% evade for 3 s."),
                "minors": [
                    eff("Tự Tại Hành (Free Passage)", "Free Passage", "minor",
                        "During world travel, slip past minor ambushes (+12% travel speed)."),
                    eff("Hư Âm (Hollow Echo)", "Hollow Echo", "minor", "+10% linh lực regeneration."),
                ],
            },
        ],
        "capstones": [
            cap("hu_khong", "Chân Hư Pháp Thân (True Vacuum Body)", "True Vacuum Body", "keystone",
                "+18% evade and +20% tick evade; evading grants a 1 s ward equal to 4% max HP (once per 2 s).",
                "You cannot block (block rating reduced to 0)."),
            cap("tiet_khi", "Vô Lậu Đạo Vận (Zero-Friction Dao)", "Zero-Friction Dao", "keystone",
                "All arts cost 25% less linh lực and fire 15% faster.",
                "Your max health is reduced by 15%."),
            cap("hoi_luu", "Thái Hư Phản Chiếu (Void Mirror Reversal)", "Void Mirror Reversal", "keystone",
                "When you evade a foe's art, summon a void decoy pulse that counters for 12% of your max linh lực (once per 2 s).",
                "Your basic attack damage is reduced by 18%."),
        ],
    },

    # ------------------------------------------------------------------
    # 137. Thái Cổ Đạo — Way of Primordial Antiquity (heaven)
    # ------------------------------------------------------------------
    {
        "id": "thai_co",
        "name": "Thái Cổ Đạo",
        "title": "Thái Cổ Bất Hủ",
        "gloss": "Way of Primordial Antiquity",
        "summary": "Ancient monolith poise with high base defense, elemental & status suppression, and strong timer resistance.",
        "category": "heaven",
        "accent": "#A68B6B",
        "req": {},
        "silhouette": "sil_thai_co",
        "road_name": "Thái Cổ Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Thái Cổ (First Glimpse of Primordial Antiquity)",
        "theme_stats": [
            "defense_pct", "resist_pct", "timer_resist_pct", "status_resist_pct",
            "khi_huyet_pct", "body_shield_pct", "block_rating", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "co_thach", "name": "Cổ Thạch", "gloss": "Ancient Monolith",
                "small_name": "Thạch Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Bàn Thạch (Bedrock)", [("defense_pct", [], 2.5)]),
                    ("Thâm Căn (Deep Root)", [("khi_huyet_pct", [], 2.5)]),
                    ("Cổ Ngạc (Ancient Crag)", [("defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Thái Cổ Bàn Thạch (Monolith Poise)", "Monolith Poise", "major",
                             "Gain +18% defense and Unmoved poise; reduce incoming hit damage by 10%."),
                "minors": [
                    eff("Phong Hóa Thạch (Weathered Stone)", "Weathered Stone", "minor", "+10% defense."),
                    eff("Thạch Tủy (Stone Marrow)", "Stone Marrow", "minor", "+8% max khí huyết."),
                ],
            },
            {
                "id": "tran_ap", "name": "Trấn Áp", "gloss": "Primordial Suppression",
                "small_name": "Trấn Khí", "small": [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Cổ Tráo (Elder Ward)", [("resist_pct", [], 2.5)]),
                    ("Bất Động Tâm (Unshaken Will)", [("status_resist_pct", [], 2.5)]),
                    ("Trấn Ngục (Suppressing Seal)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thái Cổ Trấn Áp (Antiquity Suppression)", "Antiquity Suppression", "major",
                             "Gain +14% elemental resistance, +15% status resistance, and dampen incoming burst damage by 8%."),
                "minors": [
                    eff("Cổ Tĩnh Tráo (Ancient Resist)", "Ancient Resist", "minor", "+8% elemental resistance."),
                    eff("Trấn Tâm (Unshaken Antiquity)", "Unshaken Antiquity", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "bat_hu", "name": "Bất Hủ", "gloss": "Imperishable Time",
                "small_name": "Hủ Khí", "small": [("timer_resist_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Vạn Cổ (Ten Thousand Ages)", [("timer_resist_pct", [], 2.5)]),
                    ("Cổ Tĩnh (Ancient Calm)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Bất Diệt (Imperishable)", [("timer_resist_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Cổ Bất Hủ (Timeless Endurance)", "Timeless Endurance", "major",
                             "Gain +25% timer resistance; every 8 s, cleanse 1 debuff stack and restore 3% max HP."),
                "minors": [
                    eff("Kỷ Nguyên Xác (Epoch Shell)", "Epoch Shell", "minor", "+12% timer resistance."),
                    eff("Tâm Cổ (Elder Mind)", "Elder Mind", "minor", "+10% tâm ma resistance."),
                ],
            },
            {
                "id": "trong_luy", "name": "Trọng Lũy", "gloss": "Heavy Bastion",
                "small_name": "Lũy Khí", "small": [("block_rating", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Đồng Trụ (Bronze Pillar)", [("block_rating", [], 2.5)]),
                    ("Thiết Bàn (Iron Bedrock)", [("body_shield_pct", [], 2.5)]),
                    ("Hộ Thân (Ancient Aegis)", [("block_rating", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hồng Hoang Hộ Thân (Primordial Aegis)", "Primordial Aegis", "major",
                             "At fight start, gain a body shield equal to 14% max HP; blocking reinforces your shield by 3% max HP (once per 2 s)."),
                "minors": [
                    eff("Thạch Thuẫn (Stone Buckler)", "Stone Buckler", "minor", "+10% block rating."),
                    eff("Hậu Thổ Giáp (Thick Earth Plate)", "Thick Earth Plate", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "nguyen_so", "name": "Nguyên Sơ", "gloss": "Origin Law",
                "small_name": "Sơ Khí", "small": [("defense_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Thái Sơ (First Era)", [("defense_pct", [], 2.0), ("resist_pct", [], 1.5)]),
                    ("Trọng Lực (Primal Weight)", [("status_resist_pct", [], 2.5)]),
                    ("Hồng Mông (Primordial Mist)", [("khi_huyet_pct", [], 2.5)]),
                ],
                "major": eff("Thái Sơ Pháp Tắc (Law of the First Era)", "Law of the First Era", "major",
                             "Foes hitting you suffer 1 Weighed stack for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Di Bảo Tồn Lưu (Relic Preservation)", "Relic Preservation", "minor",
                        "During artifact refining, ancient intuition stabilizes the furnace (+8% refining success)."),
                    eff("Cổ Cốt (Elder Bone)", "Elder Bone", "minor", "+8% max khí huyết."),
                ],
            },
        ],
        "capstones": [
            cap("co_thach", "Thái Cổ Đỉnh Phong (Immovable Primordial Peak)", "Immovable Primordial Peak", "keystone",
                "+30% defense and +20% elemental resistance; you cannot be displaced (Unmoved).",
                "Your evade is reduced by 20%."),
            cap("bat_hu", "Tuế Nguyệt Bất Xâm (Ageless Monolith)", "Ageless Monolith", "keystone",
                "+40% timer resistance and +25% status resistance; immune to Stagnation and Slowed Time.",
                "Your art speed is reduced by 12%."),
            cap("trong_luy", "Hồng Mông Kim Thân (Genesis Bulwark)", "Genesis Bulwark", "keystone",
                "Cap any single incoming hit to at most 28% of your max HP.",
                "Your crit chance is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 138. Tâm Đăng Đạo — Way of the Soul-Lamp (heaven)
    # ------------------------------------------------------------------
    {
        "id": "tam_dang",
        "name": "Tâm Đăng Đạo",
        "title": "Tâm Đăng Trường Minh",
        "gloss": "Way of the Soul-Lamp",
        "summary": "Unquenchable inner lantern offering clutch low-HP wards, heart-demon resistance, and soul clarity.",
        "category": "heaven",
        "accent": "#FFB74D",
        "req": {},
        "silhouette": "sil_tam_dang",
        "road_name": "Tâm Đăng Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Ngộ Tâm Đăng (First Glimpse of the Soul-Lamp)",
        "theme_stats": [
            "tam_ma_resist_pct", "soul_res_pct", "dao_tam", "ward_efficiency_pct",
            "healing_pct", "health_regen_pct", "than_thuc_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "minh_dang", "name": "Minh Đăng", "gloss": "Bright Inner Lamp",
                "small_name": "Đăng Khí", "small": [("tam_ma_resist_pct", [], 1.8), ("dao_tam", [], 1.8)],
                "notables": [
                    ("Tĩnh Hỏa (Steady Wick)", [("tam_ma_resist_pct", [], 3.0)]),
                    ("Đạo Tâm Minh (Lucid Heart)", [("dao_tam", [], 3.0)]),
                    ("Chiếu Hồn (Soul Lantern)", [("soul_res_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Đăng Bất Diệt (Unquenchable Flame)", "Unquenchable Flame", "major",
                             "Gain +18% tâm ma resistance and +15% soul resistance; gain +20% healing while below 50% HP."),
                "minors": [
                    eff("Tĩnh Tâm Hỏa (Steady Wick)", "Steady Wick", "minor", "+10% tâm ma resistance."),
                    eff("Minh Chiếu (Clear Lantern)", "Clear Lantern", "minor", "+8% soul resistance."),
                ],
            },
            {
                "id": "cuu_nan", "name": "Cứu Nạn", "gloss": "Clutch Lantern Ward",
                "small_name": "Cứu Khí", "small": [("ward_efficiency_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Ấm Dầu (Warm Oil)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Vi Quang (Gentle Glow)", [("healing_pct", [], 4.5), ("health_regen_pct", [], 1.5)]),
                    ("Hộ Tâm Tráo (Lantern Ward)", [("ward_efficiency_pct", [], 2.0), ("soul_res_pct", [], 2.5)]),
                ],
                "major": eff("Ám Dạ Cứu Đăng (Lantern in the Dark)", "Lantern in the Dark", "major",
                             "When dropping below 35% HP, ignite a Soul-Lamp ward equal to 22% max HP and heal 10% max HP (once per 18 s)."),
                "minors": [
                    eff("Đăng Tráo (Lantern Shield)", "Lantern Shield", "minor", "+10% ward efficiency."),
                    eff("Từ Quang (Merciful Glow)", "Merciful Glow", "minor", "+8% healing."),
                ],
            },
            {
                "id": "tinh_than", "name": "Tịnh Thần", "gloss": "Soul Clarity",
                "small_name": "Tịnh Khí", "small": [("than_thuc_pct", [], 2.0), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Thanh Hỏa (Lucid Flame)", [("than_thuc_pct", [], 3.0)]),
                    ("An Thần (Calm Marrow)", [("health_regen_pct", [], 3.0)]),
                    ("Tịnh Hồn (Pure Soul)", [("soul_res_pct", [], 2.5), ("dao_tam", [], 2.0)]),
                ],
                "major": eff("Tẩy Tịnh Tâm Ma (Purify the Heart-Demon)", "Purify the Heart-Demon", "major",
                             "Every 6 s, cleanse 1 debuff stack and restore 4% max linh lực."),
                "minors": [
                    eff("Hồn Quang (Soul Clarity)", "Soul Clarity", "minor", "+8% thần thức."),
                    eff("An Dưỡng (Quiet Restoration)", "Quiet Restoration", "minor", "+10% health regeneration."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Lantern Radiance",
                "small_name": "Chiếu Khí", "small": [("x_soul", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Dư Hỏa (Ember Wick)", [("x_soul", [], 3.0)]),
                    ("Tàn Tinh (Lasting Spark)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Đăng Ảnh (Lamp Reflection)", [("x_soul", [], 2.0), ("than_thuc_pct", [], 2.0)]),
                ],
                "major": eff("Tâm Hỏa Phản Chiếu (Soul-Lamp Reckoning)", "Soul-Lamp Reckoning", "major",
                             "Deal +15% soul damage and reflect 15% of incoming soul damage."),
                "minors": [
                    eff("Hồn Hỏa (Soul Ember)", "Soul Ember", "minor", "+10% soul damage."),
                    eff("Trường Đăng (Long-Burning Wick)", "Long-Burning Wick", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "truyen_dang", "name": "Truyền Đăng", "gloss": "Passing the Lamp",
                "small_name": "Truyền Khí", "small": [("health_regen_pct", [], 2.0), ("tam_ma_resist_pct", [], 2.0)],
                "notables": [
                    ("Tục Hỏa (Relit Flame)", [("health_regen_pct", [], 3.0)]),
                    ("Quang Lộ (Bright Path)", [("healing_pct", [], 4.5), ("dao_tam", [], 1.5)]),
                    ("Tâm Truyền (Heart Transmission)", [("dao_tam", [], 3.0)]),
                ],
                "major": eff("Truyền Đăng Tục Hỏa (Kindle the Inner Wick)", "Kindle the Inner Wick", "major",
                             "Every 5 s, restore 3% max HP and gain +10% healing taken for 3 s."),
                "minors": [
                    eff("Thủ Dạ (Night Watch)", "Night Watch", "minor",
                        "During seclusion, the inner lamp wards off heart demons (+12% tâm ma resistance)."),
                    eff("Hòa Quang (Warm Radiance)", "Warm Radiance", "minor", "+10% healing."),
                ],
            },
        ],
        "capstones": [
            cap("minh_dang", "Vĩnh Minh Tâm Đăng (Eternal Heart-Lamp)", "Eternal Heart-Lamp", "keystone",
                "Once per fight, refuse going down at 1 HP, ignite a ward equal to 30% max HP, and gain status immunity for 2 s.",
                "Your max linh lực is reduced by 12%."),
            cap("cuu_nan", "Thanh Tâm Chiếu Thế (Beacon of Clarity)", "Beacon of Clarity", "keystone",
                "While above 50% HP, gain +25% ward efficiency; while below 50% HP, gain +35% healing.",
                "Your direct physical attack is reduced by 15%."),
            cap("phan_chieu", "Phần Tâm Đăng Hỏa (Scorching Soul-Wick)", "Scorching Soul-Wick", "keystone",
                "Your soul hits apply 1 Ghost Fire stack (once per 1.5 s) and deal +20% more damage.",
                "Your body shield capacity is reduced by 20%."),
        ],
    },

    # ------------------------------------------------------------------
    # 139. Hành Lộ Đạo — Way of the Long Pilgrimage (heaven)
    # ------------------------------------------------------------------
    {
        "id": "hanh_lo",
        "name": "Hành Lộ Đạo",
        "title": "Vạn Lý Hành Giả",
        "gloss": "Way of the Long Pilgrimage",
        "summary": "Travel-hardened stride that accelerates world journeys and builds unstoppable late-fight stamina and momentum.",
        "category": "heaven",
        "accent": "#7FB069",
        "req": {},
        "silhouette": "sil_hanh_lo",
        "road_name": "Hành Lộ Lộ",
        "road_spec": [("travel_speed_pct", [], 2.0)],
        "start_name": "Ngộ Hành Lộ (First Glimpse of the Long Pilgrimage)",
        "theme_stats": [
            "travel_speed_pct", "escape_pct", "khi_huyet_pct", "health_regen_pct",
            "linh_luc_regen_pct", "evade_pct", "basic_speed_pct", "co_duyen_pct",
        ],
        "facets": [
            {
                "id": "buoc_dai", "name": "Bước Dài", "gloss": "Long Stride",
                "small_name": "Bộ Khí", "small": [("travel_speed_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Khinh Lý (Light Sandals)", [("evade_pct", [], 2.5)]),
                    ("Tật Bộ (Swift Pace)", [("basic_speed_pct", [], 2.5)]),
                    ("Viễn Hành (Far Stride)", [("travel_speed_pct", [], 2.5)]),
                ],
                "major": eff("Thiên Lý Hành Bộ (Pilgrim's Stride)", "Pilgrim's Stride", "major",
                             "Gain +10% evade; every 5 s in combat, gain 1 Stride stack (max 5, +4% evade and +4% basic speed per stack)."),
                "minors": [
                    eff("Thảo Lý (Straw Sandals)", "Straw Sandals", "minor", "+8% evade."),
                    eff("Khoái Bộ (Brisk Step)", "Brisk Step", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "ben_bi", "name": "Bền Bỉ", "gloss": "Travel-Hardened Stamina",
                "small_name": "Bền Khí", "small": [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Hành Lương (Road Rations)", [("khi_huyet_pct", [], 2.5)]),
                    ("Đều Hơi (Steady Breathing)", [("health_regen_pct", [], 2.5)]),
                    ("Trường Tức (Long Breath)", [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Trường Đồ Dưỡng Khí (Second Wind on the Road)", "Second Wind on the Road", "major",
                             "After 12 s in combat, gain +25% health regeneration and +25% linh lực regeneration."),
                "minors": [
                    eff("Tích Lương (Stored Stamina)", "Stored Stamina", "minor", "+10% max khí huyết."),
                    eff("Hồi Hơi (Catch Breath)", "Catch Breath", "minor", "+12% health regeneration."),
                ],
            },
            {
                "id": "thoat_than", "name": "Thoát Thân", "gloss": "Road Escape",
                "small_name": "Thoát Khí", "small": [("escape_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Khoáng Dã (Open Horizon)", [("escape_pct", [], 2.5)]),
                    ("Thuận Phong (Wind at Back)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Khinh Thân (Light Body)", [("escape_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Trần Ai Thoát Tích (Dust on the Horizon)", "Dust on the Horizon", "major",
                             "Gain +20% escape; when below 40% HP, gain +18% evade and cleanse 1 debuff (once per 8 s)."),
                "minors": [
                    eff("Viễn Độn (Far Retreat)", "Far Retreat", "minor", "+12% escape."),
                    eff("Thanh Phong Tức (Breeze Breath)", "Breeze Breath", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "phong_tran", "name": "Phong Trần", "gloss": "Wind & Dust",
                "small_name": "Trần Khí", "small": [("basic_speed_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Phong Sương (Wind & Frost)", [("khi_huyet_pct", [], 2.5)]),
                    ("Thiết Đế (Iron Soles)", [("basic_speed_pct", [], 2.0), ("evade_pct", [], 1.5)]),
                    ("Vạn Lý (Ten Thousand Miles)", [("travel_speed_pct", [], 2.5)]),
                ],
                "major": eff("Vạn Lý Phong Trần (Ten-Thousand-Mile Momentum)", "Ten-Thousand-Mile Momentum", "major",
                             "Each pulse, gain 1 Journey stack (max 15): +1% attack and +1% defense per stack."),
                "minors": [
                    eff("Khai Lộ (Trailblazer)", "Trailblazer", "minor",
                        "During world travel, move faster across regions (+15% travel speed)."),
                    eff("Nhẫn Sương (Frost-Hardened)", "Frost-Hardened", "minor", "+8% status resistance."),
                ],
            },
            {
                "id": "co_duyen_duong", "name": "Cơ Duyên Đường", "gloss": "Road Providence",
                "small_name": "Duyên Khí", "small": [("co_duyen_pct", [], 1.5), ("travel_speed_pct", [], 1.5)],
                "notables": [
                    ("Lữ Duyên (Wayfarer's Luck)", [("co_duyen_pct", [], 2.5)]),
                    ("Viễn Vọng (Clear Horizon)", [("travel_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                    ("Phúc Tinh (Guiding Star)", [("co_duyen_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hành Giả Cơ Duyên (Pilgrim's Fortune)", "Pilgrim's Fortune", "major",
                             "At fight start, gain +12% evade for 5 s; every 6 s, restore 3% max linh lực."),
                "minors": [
                    eff("Lữ Khách Duyên (Wayfarer's Encounter)", "Wayfarer's Encounter", "minor",
                        "On the road, encounter auspicious opportunities more often (+10% cơ duyên)."),
                    eff("Minh Mục (Clear Horizon)", "Clear Horizon", "minor", "+10% accuracy."),
                ],
            },
        ],
        "capstones": [
            cap("buoc_dai", "Vô Tận Hành Lộ (Endless Horizon Stride)", "Endless Horizon Stride", "keystone",
                "Gain +8% basic speed and +8% art speed per 6 s in combat (up to 4 times).",
                "Your block rating is reduced by 25%."),
            cap("ben_bi", "Bất Quyện Hành Giả (Unbreakable Pilgrim)", "Unbreakable Pilgrim", "keystone",
                "After 10 s in combat, heal 4% max HP every 4 s and gain +20% status resistance.",
                "During the first 4 s of combat, your damage is reduced by 20%."),
            cap("phong_tran", "Thiên Lý Bôn Tập (Thousand-League Surge)", "Thousand-League Surge", "keystone",
                "Every 3rd hit deals +25% bonus damage and grants +10% evade for 2 s.",
                "Your max shield capacity is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 140. Sơn Hà Đạo — Way of Mountains & Rivers (heaven)
    # ------------------------------------------------------------------
    {
        "id": "son_ha",
        "name": "Sơn Hà Đạo",
        "title": "Sơn Hà Tương Tế",
        "gloss": "Way of Mountains & Rivers",
        "summary": "Fuses immovable mountain defense and heavy body shields with fluid river linh lực regeneration and art flow.",
        "category": "heaven",
        "accent": "#3D7A68",
        "req": {},
        "silhouette": "sil_son_ha",
        "road_name": "Sơn Hà Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Sơn Hà (First Glimpse of Mountains & Rivers)",
        "theme_stats": [
            "defense_pct", "linh_luc_regen_pct", "khi_huyet_pct", "body_shield_pct",
            "ward_efficiency_pct", "art_speed_pct", "resist_pct", "attack_pct",
        ],
        "facets": [
            {
                "id": "trung_son", "name": "Trùng Sơn", "gloss": "Immovable Mountain",
                "small_name": "Sơn Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Thạch Đỉnh (Granite Peak)", [("defense_pct", [], 2.5)]),
                    ("Trọng Lĩnh (Heavy Ridge)", [("body_shield_pct", [], 2.5)]),
                    ("Sơn Nhạc (Twin Peaks)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Trùng Sơn Bất Động (Mountain Stance)", "Mountain Stance", "major",
                             "Gain +16% defense and +15% body shield; when hit, gain 1 Mountain stack (max 4, +4% defense each)."),
                "minors": [
                    eff("Nham Thạch (Bedrock Ridge)", "Bedrock Ridge", "minor", "+10% defense."),
                    eff("Sơn Giáp (Mountain Plate)", "Mountain Plate", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "truong_ha", "name": "Trường Hà", "gloss": "Fluid River Qi",
                "small_name": "Hà Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Tuyền Nguyên (Springhead)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Cấp Lưu (Swift Rapids)", [("art_speed_pct", [], 2.5)]),
                    ("Lưu Thủy (Flowing Water)", [("linh_luc_regen_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Trường Hà Lưu Chuyển (River Current Flow)", "River Current Flow", "major",
                             "Gain +14% linh lực regeneration and +10% art speed; firing an art restores 3% max HP."),
                "minors": [
                    eff("Thanh Tuyền (Landscape Clear Spring)", "Landscape Clear Spring", "minor", "+12% linh lực regeneration."),
                    eff("Thuận Lưu (Smooth Current)", "Smooth Current", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "son_ha_hop", "name": "Sơn Hà Hợp", "gloss": "Mountain-River Harmony",
                "small_name": "Hợp Khí", "small": [("khi_huyet_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Thâm Cốc (Deep Valley)", [("khi_huyet_pct", [], 2.5)]),
                    ("Vân Thạch (Mist & Stone)", [("resist_pct", [], 2.5)]),
                    ("Sơn Thủy (Peak & Stream)", [("defense_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Sơn Hà Tương Tế (Earth and Water Balance)", "Earth and Water Balance", "major",
                             "While shielded, gain +14% art speed; while unshielded, gain +18% defense."),
                "minors": [
                    eff("U Cốc (Quiet Valley)", "Quiet Valley", "minor", "+8% max khí huyết."),
                    eff("Thủy Thạch (Stone and Stream)", "Stone and Stream", "minor", "+8% elemental resistance."),
                ],
            },
            {
                "id": "ho_trao_son", "name": "Hộ Tráo Sơn", "gloss": "Riverbed Ward",
                "small_name": "Ngạn Khí", "small": [("ward_efficiency_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Thạch Ngạn (Stone Bank)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Hộ Lưu (Shielded Stream)", [("defense_pct", [], 2.0), ("ward_efficiency_pct", [], 1.5)]),
                    ("Thanh Đàm (Jade Pool)", [("khi_huyet_pct", [], 2.5)]),
                ],
                "major": eff("Triều Tịch Hộ Thành (Tidal Bastion)", "Tidal Bastion", "major",
                             "Every 6 s, gain a ward equal to 8% max HP; while warded, deal +12% damage."),
                "minors": [
                    eff("Đê Đá (Stone Dike)", "Stone Dike", "minor", "+10% ward efficiency."),
                    eff("Thanh Khê (Clear Brook)", "Clear Brook", "minor", "+10% healing."),
                ],
            },
            {
                "id": "nhat_thong", "name": "Nhất Thống", "gloss": "Sovereign Terrain",
                "small_name": "Thống Khí", "small": [("attack_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Sơn Bộc (Peak Waterfall)", [("attack_pct", [], 2.5)]),
                    ("Địa Mạch (Earth Vein)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Trấn Nhạc (Peak Authority)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Sơn Hà Trấn Nhạc (Weight of the Land)", "Weight of the Land", "major",
                             "Your arts apply 1 Pressed stack to the foe for 3 s (once per 2 s)."),
                "minors": [
                    eff("Quan Sơn Hà (Survey the Realm)", "Survey the Realm", "minor",
                        "When undertaking sect or regional tasks, gain +10% mission income."),
                    eff("Hùng Phong (Majestic Peak)", "Majestic Peak", "minor", "+8% attack."),
                ],
            },
        ],
        "capstones": [
            cap("trung_son", "Cửu Nhạc Trấn Thiên (Nine-Peak Sovereign)", "Nine-Peak Sovereign", "keystone",
                "Gain +25% defense and +15% dampen against incoming hits.",
                "Your evade is reduced by 18%."),
            cap("truong_ha", "Bách Xuyên Quy Hải (Boundless River Sea)", "Boundless River Sea", "keystone",
                "Every 4 s, restore 6% max linh lực and gain a ward equal to 6% max HP.",
                "Your crit damage is reduced by 25%."),
            cap("son_ha_hop", "Sơn Hà Xã Tắc (Sovereign Landscape)", "Sovereign Landscape", "keystone",
                "Firing an art heals 4% max HP and boosts your next hit by +18% damage (once per 2.5 s).",
                "Your basic attack speed is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 141. Tuế Nguyệt Đạo — Way of Passing Years (heaven)
    # ------------------------------------------------------------------
    {
        "id": "tue_nguyet",
        "name": "Tuế Nguyệt Đạo",
        "title": "Tuế Nguyệt Trường Lưu",
        "gloss": "Way of Passing Years",
        "summary": "Xianxia passage of time: weathers foes with Stagnation and Withering while ripening your own power across pulses.",
        "category": "heaven",
        "accent": "#9E95B8",
        "req": {},
        "silhouette": "sil_tue_nguyet",
        "road_name": "Tuế Nguyệt Lộ",
        "road_spec": [("timer_resist_pct", [], 2.0)],
        "start_name": "Ngộ Tuế Nguyệt (First Glimpse of Passing Years)",
        "theme_stats": [
            "timer_resist_pct", "status_duration_pct", "stack_duration_pct", "linh_luc_regen_pct",
            "resist_pct", "lifespan_pct", "cultivation_speed_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "nien_luan", "name": "Niên Luân", "gloss": "Annual Rings",
                "small_name": "Niên Khí", "small": [("timer_resist_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Trường Kỷ (Patient Era)", [("timer_resist_pct", [], 2.5)]),
                    ("Thương Bì (Seasoned Bark)", [("resist_pct", [], 2.5)]),
                    ("Tuế Tích (Aged Ring)", [("timer_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Niên Luân Tích Lũy (Rings of Time)", "Rings of Time", "major",
                             "Every 4 s in combat, gain 1 Year-Ring stack (max 6): +4% attack and +3% defense per stack."),
                "minors": [
                    eff("Định Thời (Time Anchor)", "Time Anchor", "minor", "+10% timer resistance."),
                    eff("Tuế Giáp (Weathered Shell)", "Weathered Shell", "minor", "+8% elemental resistance."),
                ],
            },
            {
                "id": "kho_moc", "name": "Khô Mộc", "gloss": "Weathering & Withering",
                "small_name": "Khô Khí", "small": [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Trường Đông (Long Winter)", [("status_duration_pct", [], 2.5)]),
                    ("Hủ Thực (Slow Decay)", [("stack_duration_pct", [], 2.5)]),
                    ("Điêu Tàn (Autumn Frost)", [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.5)]),
                ],
                "major": eff("Tuế Nguyệt Điêu Linh (Wither of Seasons)", "Wither of Seasons", "major",
                             "Your hits apply 1 Withering stack for 4 s (once per 2 s)."),
                "minors": [
                    eff("Hàn Lộ (Cold Dew)", "Cold Dew", "minor", "+12% status duration."),
                    eff("Tàn Diệp (Falling Leaf)", "Falling Leaf", "minor", "+12% stack duration."),
                ],
            },
            {
                "id": "tre_buoc", "name": "Trệ Bước", "gloss": "Stagnation",
                "small_name": "Trệ Khí", "small": [("timer_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Trầm Sa (Heavy Hourglass)", [("status_duration_pct", [], 2.5)]),
                    ("Trần Kính (Dusty Mirror)", [("soul_res_pct", [], 2.5)]),
                    ("Ngưng Lưu (Still Current)", [("timer_resist_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thập Niên Ngưng Trệ (Stillness of Decades)", "Stillness of Decades", "major",
                             "Every 7 s, inflict 1 Stagnation stack and 1 Slowed Time stack on the foe for 3 s."),
                "minors": [
                    eff("Sa Lậu (Sandglass)", "Sandglass", "minor", "+10% status chance."),
                    eff("Cổ Kính (Old Mirror)", "Old Mirror", "minor", "+8% soul resistance."),
                ],
            },
            {
                "id": "tich_luy", "name": "Tích Lũy", "gloss": "Ripening Power",
                "small_name": "Tích Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Tĩnh Lưu (Quiet River)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Trần Niên (Deep Vintage)", [("stack_duration_pct", [], 2.5)]),
                    ("Hậu Tích (Deep Reserve)", [("linh_luc_regen_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Niên Trần Nhưỡng (Aged Wine Potency)", "Aged Wine Potency", "major",
                             "After 15 s in combat, gain +22% damage and +20% stack duration."),
                "minors": [
                    eff("Trường Lưu (Long Current)", "Long Current", "minor", "+10% linh lực regeneration."),
                    eff("Trần Hương (Aged Aroma)", "Aged Aroma", "minor", "+10% stack duration."),
                ],
            },
            {
                "id": "truong_sinh", "name": "Trường Sinh", "gloss": "Long Years",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Thọ Nguyên (Natural Span)", [("lifespan_pct", [], 3.0)]),
                    ("Tịch Tĩnh (Quiet Meditation)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Bất Lão (Ageless)", [("lifespan_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tuế Nguyệt Trường Tồn (Undying Calendar)", "Undying Calendar", "major",
                             "Every 6 s, restore 3.5% max HP and +4% max linh lực."),
                "minors": [
                    eff("Trường Thọ Tức (Longevity Breath)", "Longevity Breath", "minor",
                        "Extend natural vitality across the years (+8% lifespan)."),
                    eff("An Tu (Peaceful Years)", "Peaceful Years", "minor", "+10% timer resistance."),
                ],
            },
        ],
        "capstones": [
            cap("nien_luan", "Thiên Cổ Độc Tôn (Epochal Ascendancy)", "Epochal Ascendancy", "keystone",
                "Every 4 s, gain +4% art speed and +5% attack (stacks up to 8 times).",
                "During the first 5 s of combat, your damage is reduced by 20%."),
            cap("kho_moc", "Tuế Nguyệt Tàn Thực (Erosion of Ages)", "Erosion of Ages", "keystone",
                "Your Withering and debuff durations are increased by 40% and tick damage deals +25% more.",
                "Your crit damage is reduced by 30%."),
            cap("tre_buoc", "Nhất Niệm Ngưng Thời (Frozen Moment)", "Frozen Moment", "keystone",
                "Every 8 s, apply 2 Slowed Time stacks to the foe for 3 s and extend their debuffs.",
                "Your evade is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 142. Tạo Hóa Đạo — Way of Genesis & Providence (heaven)
    # ------------------------------------------------------------------
    {
        "id": "tao_hoa",
        "name": "Tạo Hóa Đạo",
        "title": "Tạo Hóa Sinh Sinh",
        "gloss": "Way of Genesis & Providence",
        "summary": "Creative healing catalysts, linh lực refunds, pill mastery, and celestial providence.",
        "category": "heaven",
        "accent": "#6EE7B7",
        "req": {},
        "silhouette": "sil_tao_hoa",
        "road_name": "Tạo Hóa Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Ngộ Tạo Hóa (First Glimpse of Genesis & Providence)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "co_duyen_pct", "alchemy_success",
            "pill_effect_pct", "pill_quality_chance", "linh_luc_regen_pct", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "sinh_co", "name": "Sinh Cơ", "gloss": "Spark of Life",
                "small_name": "Sinh Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Tân Nha (Green Sprout)", [("healing_pct", [], 2.5)]),
                    ("Thụ Sinh (Receptive Vessel)", [("healing_taken_pct", [], 2.5)]),
                    ("Xuân Ý (Spring Breath)", [("healing_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Tạo Hóa Sinh Cơ (Fountain of Genesis)", "Fountain of Genesis", "major",
                             "Gain +16% healing and +12% healing taken; every 5 s, heal 4% max HP."),
                "minors": [
                    eff("Mầm Xanh (New Sprout)", "New Sprout", "minor", "+10% healing."),
                    eff("Dung Nạp (Open Vessel)", "Open Vessel", "minor", "+10% healing taken."),
                ],
            },
            {
                "id": "hoi_nguyen", "name": "Hồi Nguyên", "gloss": "Qi Refund & Renewal",
                "small_name": "Nguyên Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Nguyên Tuyền (Wellspring)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Sinh Căn (Vitality Root)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tuần Hoàn (Vital Cycle)", [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Tạo Hóa Hồi Nguyên (Providence Refund)", "Providence Refund", "major",
                             "Whenever you heal, restore 4% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Linh Tuyền (Spirit Spring)", "Spirit Spring", "minor", "+12% linh lực regeneration."),
                    eff("Cố Bản (Firm Root)", "Firm Root", "minor", "+8% max khí huyết."),
                ],
            },
            {
                "id": "dan_duoc", "name": "Đan Dược", "gloss": "Alchemy & Pill Catalyst",
                "small_name": "Đan Khí", "small": [("pill_effect_pct", [], 1.5), ("alchemy_success", [], 1.5)],
                "notables": [
                    ("Diệu Đan (Wondrous Pill)", [("pill_effect_pct", [], 2.5)]),
                    ("Luyện Đỉnh (Alchemy Cauldron)", [("alchemy_success", [], 2.5)]),
                    ("Thượng Phẩm (Top-Grade Elixir)", [("pill_quality_chance", [], 2.5)]),
                ],
                "major": eff("Linh Đan Tạo Hóa (Elixir Catalyst)", "Elixir Catalyst", "major",
                             "When you burn a pill in combat, gain a ward equal to 10% max HP and +15% healing for 5 s."),
                "minors": [
                    eff("Tịnh Đỉnh (Pure Cauldron)", "Pure Cauldron", "minor",
                        "During alchemy, stabilize medicinal essence (+10% alchemy success)."),
                    eff("Ngọc Đan (Refined Pellet)", "Refined Pellet", "minor",
                        "During alchemy, higher chance of top-grade pills (+10% pill quality chance)."),
                ],
            },
            {
                "id": "co_duyen_thien", "name": "Cơ Duyên Thiên", "gloss": "Celestial Providence",
                "small_name": "Phúc Khí", "small": [("co_duyen_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Cát Tinh (Auspicious Star)", [("co_duyen_pct", [], 2.5)]),
                    ("Thiên Ân (Heavenly Grace)", [("healing_pct", [], 2.0), ("co_duyen_pct", [], 1.5)]),
                    ("Dư Ân (Overflowing Grace)", [("healing_taken_pct", [], 2.5)]),
                ],
                "major": eff("Thiên Địa Cơ Duyên (Blessing of Providence)", "Blessing of Providence", "major",
                             "On heal overflow or crit, gain +12% attack and +12% defense for 4 s (once per 3 s)."),
                "minors": [
                    eff("Phúc Duyên (Fortuitous Star)", "Fortuitous Star", "minor",
                        "When exploring ruins or Secret Domains, attract rare finds (+12% cơ duyên)."),
                    eff("Cam Lộ Tức (Dewdrop Breath)", "Dewdrop Breath", "minor", "+10% health regeneration."),
                ],
            },
            {
                "id": "van_vat", "name": "Vạn Vật", "gloss": "Myriad Creation",
                "small_name": "Hòa Khí", "small": [("healing_taken_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Tương Sinh (Mutual Generation)", [("healing_pct", [], 2.5)]),
                    ("Hòa Khí (Harmonic Qi)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Vạn Sinh (Myriad Sprouts)", [("khi_huyet_pct", [], 2.5)]),
                ],
                "major": eff("Vạn Vật Tương Sinh (Cycle of Renewal)", "Cycle of Renewal", "major",
                             "Every time you heal above max HP, gain a ward equal to 6% max HP (once per 2 s)."),
                "minors": [
                    eff("Cam Lộ (Dewdrop Grace)", "Dewdrop Grace", "minor", "+10% healing."),
                    eff("Điều Hòa (Gentle Harmony)", "Gentle Harmony", "minor", "+8% elemental resistance."),
                ],
            },
        ],
        "capstones": [
            cap("sinh_co", "Tạo Hóa Thanh Liên (Genesis Lotus)", "Genesis Lotus", "keystone",
                "Every time you heal, deal 6% of your max HP as bonus counter damage to the foe (once per 2 s).",
                "Your max crit chance is capped at 35%."),
            cap("hoi_nguyen", "Sinh Sinh Bất Tức (Infinite Providence Loop)", "Infinite Providence Loop", "keystone",
                "Firing an art heals you for 4% max HP, and receiving a heal restores 4% max linh lực (once per 2 s).",
                "Your basic attack speed is reduced by 15%."),
            cap("dan_duoc", "Cửu Chuyển Tạo Hóa Đan (Nine-Turn Creation Pill)", "Nine-Turn Creation Pill", "keystone",
                "Your pills trigger twice in combat and grant +15% attack and +15% defense for 4 s.",
                "Your ward shield efficiency is reduced by 20%."),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("nhat_thuc", "Total Eclipse Totality"), ("thai_co", "Immovable Primordial Peak")),
    (("nhat_thuc", "Total Eclipse Totality"), ("son_ha", "Nine-Peak Sovereign")),
    (("thai_hu", "True Vacuum Body"), ("thai_co", "Immovable Primordial Peak")),
    (("thai_hu", "True Vacuum Body"), ("son_ha", "Nine-Peak Sovereign")),
    (("tue_nguyet", "Erosion of Ages"), ("tao_hoa", "Genesis Lotus")),
    (("tam_dang", "Eternal Heart-Lamp"), ("tue_nguyet", "Frozen Moment")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("thai_hu", "True Vacuum Body"): (["evade"], ["block"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 135. nhat_thuc ===
    "Eclipse Veil": _dao_eff(
        "nhat_thuc",
        "At fight start and every 8 s, enter Eclipse Veil for 3.5 s, gaining Veiled, +22% evade, and +2 Shadow Veil (Darkness) buff stacks, while applying 1 Blinded and 1 Shadow Erosion (Darkness) debuff stack to the foe.",
        [
            {"id": "eff:Eclipse Veil start", "on": "fight_start",
             "do": [{"counter": {"id": "nhat_thuc_veil", "set": 1}},
                    {"status": {"side": "own", "id": "veiled", "stacks": 1, "dur": 3}},
                    {"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3.5}},
                    {"stacks": {"el": "dark", "n": 2, "for": 8, "side": "own", "kind": "buff"}},
                    {"stacks": {"el": "dark", "n": 1, "for": 8, "side": "foe", "kind": "debuff"}}]},
            {"id": "eff:Eclipse Veil pulse", "on": "pulse",
             "do": [{"counter": {"id": "nhat_thuc_veil_cd", "add": 1}}]},
            {"id": "eff:Eclipse Veil cycle", "on": "pulse",
             "if": [{"read": "own.counter.nhat_thuc_veil_cd", "op": ">=", "value": 8}],
             "do": [{"counter": {"id": "nhat_thuc_veil_cd", "set": 0}},
                    {"counter": {"id": "nhat_thuc_veil", "set": 1}},
                    {"status": {"side": "own", "id": "veiled", "stacks": 1, "dur": 3}},
                    {"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3.5}},
                    {"stacks": {"el": "dark", "n": 2, "for": 8, "side": "own", "kind": "buff"}},
                    {"stacks": {"el": "dark", "n": 1, "for": 8, "side": "foe", "kind": "debuff"}}]},
            {"id": "eff:Eclipse Veil mod", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_veil", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 22}}]},
        ],
        counters=[{"id": "nhat_thuc_veil_cd", "cap": 8}, {"id": "nhat_thuc_veil", "cap": 1, "each_for": 3.5}],
    ),
    "Shadow Crescent": _dao_eff(
        "nhat_thuc",
        "+10% evade; your Darkness (Chaos) hits grant 1 Shadow Veil (Darkness) buff stack for 6 s (once per 2 s).",
        [
            {"id": "eff:Shadow Crescent", "on": "always", "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Shadow Crescent veil", "on": "hit_landed", "filter": {"dtype": "chaos"},
             "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "dark", "n": 1, "for": 6, "side": "own", "kind": "buff"}}]},
        ],
    ),
    "Dimmed Gaze": _dao_eff(
        "nhat_thuc",
        "Your hits have a 30% chance to apply 1 Blinded stack for 3 s (once per 1.5 s); Light and Darkness hits always apply 1 Blinded stack (once per 2.5 s).",
        [
            {"id": "eff:Dimmed Gaze", "on": "hit_landed", "chance": 0.30, "limit": {"cooldown": 1.5},
             "do": [{"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Dimmed Gaze light", "on": "hit_landed", "filter": {"dtype": "light"}, "limit": {"cooldown": 2.5},
             "do": [{"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Dimmed Gaze dark", "on": "hit_landed", "filter": {"dtype": "chaos"}, "limit": {"cooldown": 2.5},
             "do": [{"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Blazing Corona Eruption": _dao_eff(
        "nhat_thuc",
        "Every 8 s (first at 3 s), unleash a 4 s Corona surge granting +25% crit chance, +40% crit damage, and +14% more Light and Darkness damage.",
        [
            {"id": "eff:Blazing Corona Eruption init", "on": "fight_start",
             "do": [{"counter": {"id": "nhat_thuc_corona_cd", "set": 5}}]},
            {"id": "eff:Blazing Corona Eruption tick", "on": "pulse",
             "do": [{"counter": {"id": "nhat_thuc_corona_cd", "add": 1}}]},
            {"id": "eff:Blazing Corona Eruption trigger", "on": "pulse",
             "if": [{"read": "own.counter.nhat_thuc_corona_cd", "op": ">=", "value": 8}],
             "do": [{"counter": {"id": "nhat_thuc_corona_cd", "set": 0}},
                    {"counter": {"id": "nhat_thuc_corona", "set": 1}}]},
            {"id": "eff:Blazing Corona Eruption mod", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_corona", "op": ">", "value": 0}],
             "do": [{"mod": {"crit": 25, "crit_mult": 40}},
                    {"mod": {"dmg_more": 0.14, "dtype": "light"}},
                    {"mod": {"dmg_more": 0.14, "dtype": "chaos"}}]},
        ],
        counters=[{"id": "nhat_thuc_corona_cd", "cap": 8}, {"id": "nhat_thuc_corona", "cap": 1, "each_for": 4}],
    ),
    "Solar Rim": _dao_eff(
        "nhat_thuc",
        "+8% crit chance (+10% additional crit chance for Light and Darkness hits).",
        [{"id": "eff:Solar Rim", "on": "always",
          "do": [{"mod": {"crit": 8}},
                 {"mod": {"crit": 10, "dtype": "light"}},
                 {"mod": {"crit": 10, "dtype": "chaos"}}]}],
    ),
    "Corona Spark": _dao_eff(
        "nhat_thuc",
        "Your crits deal +25% crit damage against Blinded foes, plus +10% crit damage per Shadow Erosion stack on the foe (up to +50%).",
        [
            {"id": "eff:Corona Spark", "on": "always",
             "if": [{"read": "foe.status.blinded", "op": ">", "value": 0}],
             "do": [{"mod": {"crit_mult": 25}}]},
            {"id": "eff:Corona Spark dark", "on": "always",
             "scale": {"read": "foe.debuff.dark", "per": 1, "cap": 5},
             "do": [{"mod": {"crit_mult": 10}}]},
        ],
    ),
    "Devour the Light": _dao_eff(
        "nhat_thuc",
        "Hitting a Blinded, Eroded, or Shadow-Eroded foe drains 3% of their max linh lực to yourself, inflicts 1 Eroded stack (4 s), and grants +18% more damage for 2.5 s (once per 2 s).",
        [{"id": "eff:Devour the Light", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"any": [
              {"read": "foe.status.blinded", "op": ">", "value": 0},
              {"read": "foe.status.eroded", "op": ">", "value": 0},
              {"read": "foe.debuff.dark", "op": ">", "value": 0},
          ]}],
          "do": [{"burn_qi": {"of": "qi_max", "share": 0.03, "to_self": 1.0}},
                 {"status": {"side": "foe", "id": "eroded", "stacks": 1, "dur": 4}},
                 {"mod": {"dmg_more": 0.18, "for": 2.5}}]}],
    ),
    "Piercing Eclipse": _dao_eff(
        "nhat_thuc",
        "+10% pierce; your Light hits bypass 15% of enemy ward shields.",
        [{"id": "eff:Piercing Eclipse", "on": "always",
          "do": [{"mod": {"pierce": 10}},
                 {"mod": {"bypass": 0.15, "dtype": "light"}}]}],
    ),
    "Umbral Bite": _dao_eff(
        "nhat_thuc",
        "+12% more damage against Blinded foes, plus +4% more damage per Eroded stack on the foe (up to +20%).",
        [
            {"id": "eff:Umbral Bite", "on": "always",
             "if": [{"read": "foe.status.blinded", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 0.12}}]},
            {"id": "eff:Umbral Bite eroded", "on": "always",
             "scale": {"read": "foe.status.eroded", "per": 1, "cap": 5},
             "do": [{"mod": {"dmg_more": 0.04}}]},
        ],
    ),
    "Dawn After Totality": _dao_eff(
        "nhat_thuc",
        "When you fire an art, restore 4% max linh lực, cleanse 1 debuff stack, and gain +15% art speed for 4 s (once per 3 s).",
        [
            {"id": "eff:Dawn After Totality proc", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"gain_qi": {"share": 0.04}},
                    {"cleanse": {"n": 1}},
                    {"counter": {"id": "nhat_thuc_dawn", "set": 1}}]},
            {"id": "eff:Dawn After Totality mod", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_dawn", "op": ">", "value": 0}],
             "do": [{"mod": {"art_speed": 15}}]},
        ],
        counters=[{"id": "nhat_thuc_dawn", "cap": 1, "each_for": 4}],
    ),
    "Penetrating Ray": _dao_eff(
        "nhat_thuc",
        "+50 resist penetration (+100 total for Light and Darkness hits).",
        [{"id": "eff:Penetrating Ray", "on": "always",
          "do": [{"mod": {"pen": 50}},
                 {"mod": {"pen": 50, "dtype": "light"}},
                 {"mod": {"pen": 50, "dtype": "chaos"}}]}],
    ),
    "Eclipse Foresight": _world_eff(
        "nhat_thuc",
        "During world events, sense celestial omens more clearly (+10% escape).",
        "events",
    ),
    "Umbral Counter-Flare": _dao_eff(
        "nhat_thuc",
        "When you evade an attack, loose a counter Light flare (c 0.65) that applies 1 Blinded stack (3 s) and restores 2% max linh lực (once per 1.2 s).",
        [{"id": "eff:Umbral Counter-Flare", "on": "evaded", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c": 0.65, "dtype": "light"}},
                 {"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3}},
                 {"gain_qi": {"share": 0.02}}]}],
    ),
    "Penumbra Stride": _dao_eff(
        "nhat_thuc",
        "+8% evade and +10% tick evade.",
        [{"id": "eff:Penumbra Stride", "on": "always", "do": [{"mod": {"evade": 8, "tick_evade": 10}}]}],
    ),
    "Eclipse Sharp Sight": _dao_eff(
        "nhat_thuc",
        "+15% accuracy and +1.5% max linh lực restored on crit.",
        [{"id": "eff:Eclipse Sharp Sight", "on": "always", "do": [{"mod": {"acc": 15, "qi_on_crit": 1.5}}]}],
    ),
    "Total Eclipse Totality": _dao_eff(
        "nhat_thuc",
        "At fight start, become untargetable for 2 s and gain 3 Shadow Veil stacks; during Eclipse Veil gain +25% evade and +20% tick evade. You cannot hold a body shield.",
        [
            {"id": "eff:Total Eclipse Totality start", "on": "fight_start",
             "do": [{"counter": {"id": "nhat_thuc_totality", "set": 1}},
                    {"stacks": {"el": "dark", "n": 3, "for": 10, "side": "own", "kind": "buff"}}]},
            {"id": "eff:Total Eclipse Totality untargetable", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_totality", "op": ">", "value": 0}],
             "do": [{"mod": {"untargetable": 1}}]},
            {"id": "eff:Total Eclipse Totality veil", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_veil", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 25, "tick_evade": 20}}]},
            {"id": "eff:Total Eclipse Totality cost", "on": "always",
             "do": [{"mod": {"no_body_shield": 1}}]},
        ],
        counters=[{"id": "nhat_thuc_totality", "cap": 1, "each_for": 2}, {"id": "nhat_thuc_veil", "cap": 1, "each_for": 3.5}],
    ),
    "Corona Supernova": _dao_eff(
        "nhat_thuc",
        "Your crits against Blinded foes deal +35% more damage, refresh Blinded (3 s), and inflict 1 Eroded stack (4 s). Your basic attacks deal 15% less damage.",
        [
            {"id": "eff:Corona Supernova mod", "on": "always",
             "if": [{"read": "foe.status.blinded", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 0.35, "is_crit": True}}]},
            {"id": "eff:Corona Supernova crit", "on": "crit",
             "if": [{"read": "foe.status.blinded", "op": ">", "value": 0}],
             "do": [{"status": {"side": "foe", "id": "blinded", "stacks": 1, "dur": 3}},
                    {"status": {"side": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Corona Supernova noncrit", "on": "always",
             "do": [{"mod": {"basic_coef": -0.15}}]},
        ],
    ),
    "Twin-Phase Orbit": _dao_eff(
        "nhat_thuc",
        "Every 3rd hit toggles between Umbra (+18% evade, +2 Shadow Veil stacks) and Corona (+25% more damage, +15% art speed for 4 s) phases. Your block rating is reduced by 20.",
        [
            {"id": "eff:Twin-Phase Orbit count", "on": "hit_landed",
             "do": [{"counter": {"id": "nhat_thuc_orbit_cnt", "add": 1}}]},
            {"id": "eff:Twin-Phase Orbit toggle", "on": "hit_landed",
             "if": [{"read": "own.counter.nhat_thuc_orbit_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "nhat_thuc_orbit_cnt", "set": 0}},
                    {"counter": {"id": "nhat_thuc_corona_phase", "set": 1}},
                    {"stacks": {"el": "dark", "n": 2, "for": 8, "side": "own", "kind": "buff"}}]},
            {"id": "eff:Twin-Phase Orbit umbra", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_corona_phase", "op": "==", "value": 0}],
             "do": [{"mod": {"evade": 18}}]},
            {"id": "eff:Twin-Phase Orbit corona", "on": "always",
             "if": [{"read": "own.counter.nhat_thuc_corona_phase", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 0.25, "art_speed": 15}}]},
            {"id": "eff:Twin-Phase Orbit cost", "on": "always",
             "do": [{"mod": {"block": -20}}]},
        ],
        counters=[{"id": "nhat_thuc_orbit_cnt", "cap": 3}, {"id": "nhat_thuc_corona_phase", "cap": 1, "each_for": 4}],
    ),

    # === 136. thai_hu ===
    "Phase Into Vacuum": _dao_eff(
        "thai_hu",
        "Every 6 s, phase into the Vacuum for 2 s, gaining +22% evade and +15% tick evade.",
        [
            {"id": "eff:Phase Into Vacuum tick", "on": "pulse",
             "do": [{"counter": {"id": "thai_hu_phase_cd", "add": 1}}]},
            {"id": "eff:Phase Into Vacuum trigger", "on": "pulse",
             "if": [{"read": "own.counter.thai_hu_phase_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "thai_hu_phase_cd", "set": 0}},
                    {"counter": {"id": "thai_hu_phase", "set": 1}}]},
            {"id": "eff:Phase Into Vacuum mod", "on": "always",
             "if": [{"read": "own.counter.thai_hu_phase", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 22, "tick_evade": 15}}]},
        ],
        counters=[{"id": "thai_hu_phase_cd", "cap": 6}, {"id": "thai_hu_phase", "cap": 1, "each_for": 2}],
    ),
    "Void Step": _dao_eff(
        "thai_hu",
        "+8% evade.",
        [{"id": "eff:Void Step", "on": "always", "do": [{"mod": {"evade": 8}}]}],
    ),
    "Hollow Silhouette": _dao_eff(
        "thai_hu",
        "+12% escape.",
        [{"id": "eff:Hollow Silhouette", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Weightless Casting": _dao_eff(
        "thai_hu",
        "Reduce art linh lực cost by 15% and gain +10% art speed while above 50% linh lực.",
        [
            {"id": "eff:Weightless Casting cost", "on": "always", "do": [{"mod": {"cost_red": 0.15}}]},
            {"id": "eff:Weightless Casting speed", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"art_speed": 10}}]},
        ],
    ),
    "Sparse Meridian": _dao_eff(
        "thai_hu",
        "Reduce art linh lực cost by 8%.",
        [{"id": "eff:Sparse Meridian", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Clear Mind-Sea": _dao_eff(
        "thai_hu",
        "+10% soul resistance.",
        [{"id": "eff:Clear Mind-Sea", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Formless Dispersion": _dao_eff(
        "thai_hu",
        "When hit, dampen incoming damage by 18% and gain +8% evade for 2 s (once per 2 s).",
        [
            {"id": "eff:Formless Dispersion hit", "on": "was_hit", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "thai_hu_disperse", "set": 1}}]},
            {"id": "eff:Formless Dispersion mod", "on": "always",
             "if": [{"read": "own.counter.thai_hu_disperse", "op": ">", "value": 0}],
             "do": [{"mod": {"dampen_taken": 18, "evade": 8}}]},
        ],
        counters=[{"id": "thai_hu_disperse", "cap": 1, "each_for": 2}],
    ),
    "Empty Vacuum Vessel": _dao_eff(
        "thai_hu",
        "+8% soul resistance.",
        [{"id": "eff:Empty Vacuum Vessel", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Thin Ether": _dao_eff(
        "thai_hu",
        "+8% elemental resistance.",
        [{"id": "eff:Thin Ether", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Vacuum Refill": _dao_eff(
        "thai_hu",
        "When you evade an attack, restore 5% max linh lực (once per 1.5 s).",
        [{"id": "eff:Vacuum Refill", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"pct": 5}}]}],
    ),
    "Void Quiet Breath": _dao_eff(
        "thai_hu",
        "+10% linh lực regeneration.",
        [{"id": "eff:Void Quiet Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Swift Void": _dao_eff(
        "thai_hu",
        "+8% art speed.",
        [{"id": "eff:Swift Void", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Astral Drift": _dao_eff(
        "thai_hu",
        "Every 3rd art you fire costs 35% less linh lực and grants +15% evade for 3 s.",
        [
            {"id": "eff:Astral Drift count", "on": "art_fired",
             "do": [{"counter": {"id": "thai_hu_art_cnt", "add": 1}}]},
            {"id": "eff:Astral Drift proc", "on": "art_fired",
             "if": [{"read": "own.counter.thai_hu_art_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "thai_hu_art_cnt", "set": 0}},
                    {"mod": {"next_art_cost": -35}},
                    {"counter": {"id": "thai_hu_drift", "set": 1}}]},
            {"id": "eff:Astral Drift mod", "on": "always",
             "if": [{"read": "own.counter.thai_hu_drift", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 15}}]},
        ],
        counters=[{"id": "thai_hu_art_cnt", "cap": 3}, {"id": "thai_hu_drift", "cap": 1, "each_for": 3}],
    ),
    "Free Passage": _world_eff(
        "thai_hu",
        "During world travel, slip past minor ambushes (+12% travel speed).",
        "travel",
    ),
    "Hollow Echo": _dao_eff(
        "thai_hu",
        "+10% linh lực regeneration.",
        [{"id": "eff:Hollow Echo", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "True Vacuum Body": _dao_eff(
        "thai_hu",
        "+18% evade and +20% tick evade; evading grants a 1 s ward equal to 4% max HP (once per 2 s). You cannot block.",
        [
            {"id": "eff:True Vacuum Body mod", "on": "always",
             "do": [{"mod": {"evade": 18, "tick_evade": 20, "no_block": 1}}]},
            {"id": "eff:True Vacuum Body evade", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"pct": 4, "dur": 1}}]},
        ],
    ),
    "Zero-Friction Dao": _dao_eff(
        "thai_hu",
        "All arts cost 25% less linh lực and fire 15% faster. Your max health is reduced by 15%.",
        [{"id": "eff:Zero-Friction Dao", "on": "always",
          "do": [{"mod": {"cost_red": 0.25, "art_speed": 15, "heal_cap": -15}}]}],
    ),
    "Void Mirror Reversal": _dao_eff(
        "thai_hu",
        "When you evade a foe's art, summon a void decoy pulse that counters for 12% of your max linh lực (once per 2 s). Your basic attack damage is reduced by 18%.",
        [
            {"id": "eff:Void Mirror Reversal evade", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"decoy": {"hp_pct": 10}}, {"free_hit": {"c_trig": 0.4}}]},
            {"id": "eff:Void Mirror Reversal cost", "on": "always",
             "do": [{"mod": {"basic_coef": -18}}]},
        ],
    ),

    # === 137. thai_co ===
    "Monolith Poise": _dao_eff(
        "thai_co",
        "Gain +18% defense and Unmoved poise; reduce incoming hit damage by 10%.",
        [{"id": "eff:Monolith Poise", "on": "always",
          "do": [{"mod": {"L2": 18, "unmoved": 1, "dampen_taken": 10}}]}],
    ),
    "Weathered Stone": _dao_eff(
        "thai_co",
        "+10% defense.",
        [{"id": "eff:Weathered Stone", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Stone Marrow": _dao_eff(
        "thai_co",
        "+8% max khí huyết.",
        [{"id": "eff:Stone Marrow", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Antiquity Suppression": _dao_eff(
        "thai_co",
        "Gain +14% elemental resistance, +15% status resistance, and dampen incoming burst damage by 8%.",
        [{"id": "eff:Antiquity Suppression", "on": "always",
          "do": [{"mod": {"resist": 14, "status_resist": 15, "dampen_taken": 8}}]}],
    ),
    "Ancient Resist": _dao_eff(
        "thai_co",
        "+8% elemental resistance.",
        [{"id": "eff:Ancient Resist", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unshaken Antiquity": _dao_eff(
        "thai_co",
        "+10% status resistance.",
        [{"id": "eff:Unshaken Antiquity", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Timeless Endurance": _dao_eff(
        "thai_co",
        "Gain +25% timer resistance; every 8 s, cleanse 1 debuff stack and restore 3% max HP.",
        [
            {"id": "eff:Timeless Endurance mod", "on": "always",
             "do": [{"mod": {"timer_resist": 25}}]},
            {"id": "eff:Timeless Endurance tick", "on": "pulse",
             "do": [{"counter": {"id": "thai_co_endure_cd", "add": 1}}]},
            {"id": "eff:Timeless Endurance proc", "on": "pulse",
             "if": [{"read": "own.counter.thai_co_endure_cd", "op": ">=", "value": 8}],
             "do": [{"counter": {"id": "thai_co_endure_cd", "set": 0}},
                    {"cleanse": {"stacks": 1}},
                    {"heal": {"pct": 3}}]},
        ],
        counters=[{"id": "thai_co_endure_cd", "cap": 8}],
    ),
    "Epoch Shell": _dao_eff(
        "thai_co",
        "+12% timer resistance.",
        [{"id": "eff:Epoch Shell", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Elder Mind": _dao_eff(
        "thai_co",
        "+10% tâm ma resistance.",
        [{"id": "eff:Elder Mind", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Primordial Aegis": _dao_eff(
        "thai_co",
        "At fight start, gain a body shield equal to 14% max HP; blocking reinforces your shield by 3% max HP (once per 2 s).",
        [
            {"id": "eff:Primordial Aegis start", "on": "fight_start",
             "do": [{"shield": {"pct": 14, "dur": 8}}]},
            {"id": "eff:Primordial Aegis block", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"pct": 3, "dur": 4}}]},
        ],
    ),
    "Stone Buckler": _dao_eff(
        "thai_co",
        "+10% block rating.",
        [{"id": "eff:Stone Buckler", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Thick Earth Plate": _dao_eff(
        "thai_co",
        "+10% body shield.",
        [{"id": "eff:Thick Earth Plate", "on": "always", "do": [{"mod": {"shield_hold": 10}}]}],
    ),
    "Law of the First Era": _dao_eff(
        "thai_co",
        "Foes hitting you suffer 1 Weighed stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Law of the First Era", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 3}}]}],
    ),
    "Relic Preservation": _world_eff(
        "thai_co",
        "During artifact refining, ancient intuition stabilizes the furnace (+8% refining success).",
        "refining",
    ),
    "Elder Bone": _dao_eff(
        "thai_co",
        "+8% max khí huyết.",
        [{"id": "eff:Elder Bone", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Immovable Primordial Peak": _dao_eff(
        "thai_co",
        "+30% defense and +20% elemental resistance; you cannot be displaced (Unmoved). Your evade is reduced by 20%.",
        [{"id": "eff:Immovable Primordial Peak", "on": "always",
          "do": [{"mod": {"L2": 30, "resist": 20, "unmoved": 1, "evade": -20}}]}],
    ),
    "Ageless Monolith": _dao_eff(
        "thai_co",
        "+40% timer resistance and +25% status resistance; immune to Stagnation and Slowed Time. Your art speed is reduced by 12%.",
        [{"id": "eff:Ageless Monolith", "on": "always",
          "do": [{"mod": {"timer_resist": 40, "status_resist": 25, "delay_immune": 1, "art_speed": -12}}]}],
    ),
    "Genesis Bulwark": _dao_eff(
        "thai_co",
        "Cap any single incoming hit to at most 28% of your max HP. Your crit chance is reduced by 12%.",
        [{"id": "eff:Genesis Bulwark", "on": "always",
          "do": [{"mod": {"max_hit_hp_share": 28, "crit": -12}}]}],
    ),

    # === 138. tam_dang ===
    "Unquenchable Flame": _dao_eff(
        "tam_dang",
        "Gain +18% tâm ma resistance and +15% soul resistance; gain +20% healing while below 50% HP.",
        [
            {"id": "eff:Unquenchable Flame base", "on": "always",
             "do": [{"mod": {"soul_res": 15, "status_resist": 10}}]},
            {"id": "eff:Unquenchable Flame low", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"mod": {"healing": 20}}]},
        ],
    ),
    "Steady Wick": _dao_eff(
        "tam_dang",
        "+10% tâm ma resistance.",
        [{"id": "eff:Steady Wick", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Clear Lantern": _dao_eff(
        "tam_dang",
        "+8% soul resistance.",
        [{"id": "eff:Clear Lantern", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Lantern in the Dark": _dao_eff(
        "tam_dang",
        "When dropping below 35% HP, ignite a Soul-Lamp ward equal to 22% max HP and heal 10% max HP (once per 18 s).",
        [{"id": "eff:Lantern in the Dark", "on": "was_hit", "limit": {"cooldown": 18.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.35}],
          "do": [{"shield": {"pct": 22, "dur": 6}}, {"heal": {"pct": 10}}]}],
    ),
    "Lantern Shield": _dao_eff(
        "tam_dang",
        "+10% ward efficiency.",
        [{"id": "eff:Lantern Shield", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Merciful Glow": _dao_eff(
        "tam_dang",
        "+8% healing.",
        [{"id": "eff:Merciful Glow", "on": "always", "do": [{"mod": {"healing": 8}}]}],
    ),
    "Purify the Heart-Demon": _dao_eff(
        "tam_dang",
        "Every 6 s, cleanse 1 debuff stack and restore 4% max linh lực.",
        [
            {"id": "eff:Purify the Heart-Demon tick", "on": "pulse",
             "do": [{"counter": {"id": "tam_dang_purify_cd", "add": 1}}]},
            {"id": "eff:Purify the Heart-Demon proc", "on": "pulse",
             "if": [{"read": "own.counter.tam_dang_purify_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "tam_dang_purify_cd", "set": 0}},
                    {"cleanse": {"stacks": 1}},
                    {"gain_qi": {"pct": 4}}]},
        ],
        counters=[{"id": "tam_dang_purify_cd", "cap": 6}],
    ),
    "Soul Clarity": _dao_eff(
        "tam_dang",
        "+8% thần thức.",
        [{"id": "eff:Soul Clarity", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Quiet Restoration": _dao_eff(
        "tam_dang",
        "+10% health regeneration.",
        [{"id": "eff:Quiet Restoration", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Soul-Lamp Reckoning": _dao_eff(
        "tam_dang",
        "Deal +15% soul damage and reflect 15% of incoming soul damage.",
        [{"id": "eff:Soul-Lamp Reckoning", "on": "always",
          "do": [{"mod": {"x_soul": 15, "soul_reflect": 15}}]}],
    ),
    "Soul Ember": _dao_eff(
        "tam_dang",
        "+10% soul damage.",
        [{"id": "eff:Soul Ember", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Long-Burning Wick": _dao_eff(
        "tam_dang",
        "+10% ward efficiency.",
        [{"id": "eff:Long-Burning Wick", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Kindle the Inner Wick": _dao_eff(
        "tam_dang",
        "Every 5 s, restore 3% max HP and gain +10% healing taken for 3 s.",
        [
            {"id": "eff:Kindle the Inner Wick tick", "on": "pulse",
             "do": [{"counter": {"id": "tam_dang_kindle_cd", "add": 1}}]},
            {"id": "eff:Kindle the Inner Wick proc", "on": "pulse",
             "if": [{"read": "own.counter.tam_dang_kindle_cd", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tam_dang_kindle_cd", "set": 0}},
                    {"heal": {"pct": 3}},
                    {"counter": {"id": "tam_dang_warmth", "set": 1}}]},
            {"id": "eff:Kindle the Inner Wick mod", "on": "always",
             "if": [{"read": "own.counter.tam_dang_warmth", "op": ">", "value": 0}],
             "do": [{"mod": {"heal_taken": 10}}]},
        ],
        counters=[{"id": "tam_dang_kindle_cd", "cap": 5}, {"id": "tam_dang_warmth", "cap": 1, "each_for": 3}],
    ),
    "Night Watch": _world_eff(
        "tam_dang",
        "During seclusion, the inner lamp wards off heart demons (+12% tâm ma resistance).",
        "seclusion",
    ),
    "Warm Radiance": _dao_eff(
        "tam_dang",
        "+10% healing.",
        [{"id": "eff:Warm Radiance", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Eternal Heart-Lamp": _dao_eff(
        "tam_dang",
        "Once per fight, refuse going down at 1 HP, ignite a ward equal to 30% max HP, and gain status immunity for 2 s. Your max linh lực is reduced by 12%.",
        [
            {"id": "eff:Eternal Heart-Lamp save", "on": "down", "limit": {"once": True},
             "do": [{"refuse_down": {"hp": 1}},
                    {"shield": {"pct": 30, "dur": 6}},
                    {"counter": {"id": "tam_dang_immune", "set": 1}}]},
            {"id": "eff:Eternal Heart-Lamp mod", "on": "always",
             "if": [{"read": "own.counter.tam_dang_immune", "op": ">", "value": 0}],
             "do": [{"mod": {"status_immune": 1}}]},
            {"id": "eff:Eternal Heart-Lamp cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.12}}]},
        ],
        counters=[{"id": "tam_dang_immune", "cap": 1, "each_for": 2}],
    ),
    "Beacon of Clarity": _dao_eff(
        "tam_dang",
        "While above 50% HP, gain +25% ward efficiency; while below 50% HP, gain +35% healing. Your direct physical attack is reduced by 15%.",
        [
            {"id": "eff:Beacon of Clarity high", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"ward_pct": 25}}]},
            {"id": "eff:Beacon of Clarity low", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
             "do": [{"mod": {"healing": 35}}]},
            {"id": "eff:Beacon of Clarity cost", "on": "always",
             "do": [{"mod": {"basic_coef": -15}}]},
        ],
    ),
    "Scorching Soul-Wick": _dao_eff(
        "tam_dang",
        "Your soul hits apply 1 Ghost Fire stack (once per 1.5 s) and deal +20% more damage. Your body shield capacity is reduced by 20%.",
        [
            {"id": "eff:Scorching Soul-Wick hit", "on": "soul_hit", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Scorching Soul-Wick mod", "on": "always",
             "do": [{"mod": {"x_soul": 20, "no_body_shield": 1}}]},
        ],
    ),

    # === 139. hanh_lo ===
    "Pilgrim's Stride": _dao_eff(
        "hanh_lo",
        "Gain +10% evade; every 5 s in combat, gain 1 Stride stack (max 5, +4% evade and +4% basic speed per stack).",
        [
            {"id": "eff:Pilgrim's Stride base", "on": "always", "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Pilgrim's Stride tick", "on": "pulse",
             "do": [{"counter": {"id": "hanh_lo_stride_cd", "add": 1}}]},
            {"id": "eff:Pilgrim's Stride gain", "on": "pulse",
             "if": [{"read": "own.counter.hanh_lo_stride_cd", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "hanh_lo_stride_cd", "set": 0}},
                    {"counter": {"id": "hanh_lo_stride", "add": 1}}]},
            {"id": "eff:Pilgrim's Stride scale", "on": "always",
             "scale": {"read": "own.counter.hanh_lo_stride", "per": 1, "cap": 5},
             "do": [{"mod": {"evade": 4, "basic_speed": 4}}]},
        ],
        counters=[{"id": "hanh_lo_stride_cd", "cap": 5}, {"id": "hanh_lo_stride", "cap": 5}],
    ),
    "Straw Sandals": _dao_eff(
        "hanh_lo",
        "+8% evade.",
        [{"id": "eff:Straw Sandals", "on": "always", "do": [{"mod": {"evade": 8}}]}],
    ),
    "Brisk Step": _dao_eff(
        "hanh_lo",
        "+8% basic speed.",
        [{"id": "eff:Brisk Step", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Second Wind on the Road": _dao_eff(
        "hanh_lo",
        "After 12 s in combat, gain +25% health regeneration and +25% linh lực regeneration.",
        [{"id": "eff:Second Wind on the Road", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 12}],
          "do": [{"mod": {"hregen": 25, "regen": 25}}]}],
    ),
    "Stored Stamina": _dao_eff(
        "hanh_lo",
        "+10% max khí huyết.",
        [{"id": "eff:Stored Stamina", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Catch Breath": _dao_eff(
        "hanh_lo",
        "+12% health regeneration.",
        [{"id": "eff:Catch Breath", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Dust on the Horizon": _dao_eff(
        "hanh_lo",
        "Gain +20% escape; when below 40% HP, gain +18% evade and cleanse 1 debuff (once per 8 s).",
        [
            {"id": "eff:Dust on the Horizon base", "on": "always", "do": [{"mod": {"escape": 20}}]},
            {"id": "eff:Dust on the Horizon low", "on": "was_hit", "limit": {"cooldown": 8.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
             "do": [{"cleanse": {"stacks": 1}}, {"counter": {"id": "hanh_lo_dust", "set": 1}}]},
            {"id": "eff:Dust on the Horizon mod", "on": "always",
             "if": [{"read": "own.counter.hanh_lo_dust", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 18}}]},
        ],
        counters=[{"id": "hanh_lo_dust", "cap": 1, "each_for": 4}],
    ),
    "Far Retreat": _dao_eff(
        "hanh_lo",
        "+12% escape.",
        [{"id": "eff:Far Retreat", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Breeze Breath": _dao_eff(
        "hanh_lo",
        "+10% linh lực regeneration.",
        [{"id": "eff:Breeze Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Ten-Thousand-Mile Momentum": _dao_eff(
        "hanh_lo",
        "Each pulse, gain 1 Journey stack (max 15): +1% attack and +1% defense per stack.",
        [
            {"id": "eff:Ten-Thousand-Mile Momentum tick", "on": "pulse",
             "do": [{"counter": {"id": "hanh_lo_journey", "add": 1}}]},
            {"id": "eff:Ten-Thousand-Mile Momentum scale", "on": "always",
             "scale": {"read": "own.counter.hanh_lo_journey", "per": 1, "cap": 15},
             "do": [{"mod": {"dmg_more": 1, "L2": 1}}]},
        ],
        counters=[{"id": "hanh_lo_journey", "cap": 15}],
    ),
    "Trailblazer": _world_eff(
        "hanh_lo",
        "During world travel, move faster across regions (+15% travel speed).",
        "travel",
    ),
    "Frost-Hardened": _dao_eff(
        "hanh_lo",
        "+8% status resistance.",
        [{"id": "eff:Frost-Hardened", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Pilgrim's Fortune": _dao_eff(
        "hanh_lo",
        "At fight start, gain +12% evade for 5 s; every 6 s, restore 3% max linh lực.",
        [
            {"id": "eff:Pilgrim's Fortune start", "on": "fight_start",
             "do": [{"counter": {"id": "hanh_lo_fortune", "set": 1}}]},
            {"id": "eff:Pilgrim's Fortune mod", "on": "always",
             "if": [{"read": "own.counter.hanh_lo_fortune", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 12}}]},
            {"id": "eff:Pilgrim's Fortune tick", "on": "pulse",
             "do": [{"counter": {"id": "hanh_lo_fortune_cd", "add": 1}}]},
            {"id": "eff:Pilgrim's Fortune qi", "on": "pulse",
             "if": [{"read": "own.counter.hanh_lo_fortune_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "hanh_lo_fortune_cd", "set": 0}},
                    {"gain_qi": {"pct": 3}}]},
        ],
        counters=[{"id": "hanh_lo_fortune_cd", "cap": 6}, {"id": "hanh_lo_fortune", "cap": 1, "each_for": 5}],
    ),
    "Wayfarer's Encounter": _world_eff(
        "hanh_lo",
        "On the road, encounter auspicious opportunities more often (+10% cơ duyên).",
        "world_events",
    ),
    "Clear Horizon": _dao_eff(
        "hanh_lo",
        "+10% accuracy.",
        [{"id": "eff:Clear Horizon", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Endless Horizon Stride": _dao_eff(
        "hanh_lo",
        "Gain +8% basic speed and +8% art speed per 6 s in combat (up to 4 times). Your block rating is reduced by 25%.",
        [
            {"id": "eff:Endless Horizon Stride tick", "on": "pulse",
             "do": [{"counter": {"id": "hanh_lo_endless_cd", "add": 1}}]},
            {"id": "eff:Endless Horizon Stride stack", "on": "pulse",
             "if": [{"read": "own.counter.hanh_lo_endless_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "hanh_lo_endless_cd", "set": 0}},
                    {"counter": {"id": "hanh_lo_endless", "add": 1}}]},
            {"id": "eff:Endless Horizon Stride scale", "on": "always",
             "scale": {"read": "own.counter.hanh_lo_endless", "per": 1, "cap": 4},
             "do": [{"mod": {"basic_speed": 8, "art_speed": 8}}]},
            {"id": "eff:Endless Horizon Stride cost", "on": "always",
             "do": [{"mod": {"block": -25}}]},
        ],
        counters=[{"id": "hanh_lo_endless_cd", "cap": 6}, {"id": "hanh_lo_endless", "cap": 4}],
    ),
    "Unbreakable Pilgrim": _dao_eff(
        "hanh_lo",
        "After 10 s in combat, heal 4% max HP every 4 s and gain +20% status resistance. During the first 4 s of combat, your damage is reduced by 20%.",
        [
            {"id": "eff:Unbreakable Pilgrim early", "on": "always",
             "if": [{"read": "time", "op": "<", "value": 4}],
             "do": [{"mod": {"dmg_more": -20}}]},
            {"id": "eff:Unbreakable Pilgrim late", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 10}],
             "do": [{"mod": {"status_resist": 20}}]},
            {"id": "eff:Unbreakable Pilgrim tick", "on": "pulse",
             "if": [{"read": "time", "op": ">=", "value": 10}],
             "do": [{"counter": {"id": "hanh_lo_pilgrim_cd", "add": 1}}]},
            {"id": "eff:Unbreakable Pilgrim heal", "on": "pulse",
             "if": [{"read": "own.counter.hanh_lo_pilgrim_cd", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "hanh_lo_pilgrim_cd", "set": 0}},
                    {"heal": {"pct": 4}}]},
        ],
        counters=[{"id": "hanh_lo_pilgrim_cd", "cap": 4}],
    ),
    "Thousand-League Surge": _dao_eff(
        "hanh_lo",
        "Every 3rd hit deals +25% bonus damage and grants +10% evade for 2 s. Your max shield capacity is reduced by 15%.",
        [
            {"id": "eff:Thousand-League Surge count", "on": "hit_landed",
             "do": [{"counter": {"id": "hanh_lo_surge_cnt", "add": 1}}]},
            {"id": "eff:Thousand-League Surge proc", "on": "hit_landed",
             "if": [{"read": "own.counter.hanh_lo_surge_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "hanh_lo_surge_cnt", "set": 0}},
                    {"mod": {"dmg_more": 25, "for": 1}},
                    {"counter": {"id": "hanh_lo_surge", "set": 1}}]},
            {"id": "eff:Thousand-League Surge mod", "on": "always",
             "if": [{"read": "own.counter.hanh_lo_surge", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 10}}]},
            {"id": "eff:Thousand-League Surge cost", "on": "always",
             "do": [{"mod": {"ward_pct": -15}}]},
        ],
        counters=[{"id": "hanh_lo_surge_cnt", "cap": 3}, {"id": "hanh_lo_surge", "cap": 1, "each_for": 2}],
    ),

    # === 140. son_ha ===
    "Mountain Stance": _dao_eff(
        "son_ha",
        "Gain +16% defense and +15% body shield; when hit, gain 1 Mountain stack (max 4, +4% defense each).",
        [
            {"id": "eff:Mountain Stance base", "on": "always",
             "do": [{"mod": {"L2": 16, "shield_hold": 15}}]},
            {"id": "eff:Mountain Stance hit", "on": "was_hit",
             "do": [{"counter": {"id": "son_ha_mtn", "add": 1}}]},
            {"id": "eff:Mountain Stance scale", "on": "always",
             "scale": {"read": "own.counter.son_ha_mtn", "per": 1, "cap": 4},
             "do": [{"mod": {"L2": 4}}]},
        ],
        counters=[{"id": "son_ha_mtn", "cap": 4}],
    ),
    "Bedrock Ridge": _dao_eff(
        "son_ha",
        "+10% defense.",
        [{"id": "eff:Bedrock Ridge", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Mountain Plate": _dao_eff(
        "son_ha",
        "+10% body shield.",
        [{"id": "eff:Mountain Plate", "on": "always", "do": [{"mod": {"shield_hold": 10}}]}],
    ),
    "River Current Flow": _dao_eff(
        "son_ha",
        "Gain +14% linh lực regeneration and +10% art speed; firing an art restores 3% max HP.",
        [
            {"id": "eff:River Current Flow mod", "on": "always",
             "do": [{"mod": {"regen": 14, "art_speed": 10}}]},
            {"id": "eff:River Current Flow art", "on": "art_fired",
             "do": [{"heal": {"pct": 3}}]},
        ],
    ),
    "Landscape Clear Spring": _dao_eff(
        "son_ha",
        "+12% linh lực regeneration.",
        [{"id": "eff:Landscape Clear Spring", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Smooth Current": _dao_eff(
        "son_ha",
        "+8% art speed.",
        [{"id": "eff:Smooth Current", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Earth and Water Balance": _dao_eff(
        "son_ha",
        "While shielded, gain +14% art speed; while unshielded, gain +18% defense.",
        [
            {"id": "eff:Earth and Water Balance shielded", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"art_speed": 14}}]},
            {"id": "eff:Earth and Water Balance unshielded", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": "==", "value": 0}],
             "do": [{"mod": {"L2": 18}}]},
        ],
    ),
    "Quiet Valley": _dao_eff(
        "son_ha",
        "+8% max khí huyết.",
        [{"id": "eff:Quiet Valley", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Stone and Stream": _dao_eff(
        "son_ha",
        "+8% elemental resistance.",
        [{"id": "eff:Stone and Stream", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Tidal Bastion": _dao_eff(
        "son_ha",
        "Every 6 s, gain a ward equal to 8% max HP; while warded, deal +12% damage.",
        [
            {"id": "eff:Tidal Bastion tick", "on": "pulse",
             "do": [{"counter": {"id": "son_ha_tide_cd", "add": 1}}]},
            {"id": "eff:Tidal Bastion proc", "on": "pulse",
             "if": [{"read": "own.counter.son_ha_tide_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "son_ha_tide_cd", "set": 0}},
                    {"shield": {"pct": 8, "dur": 5}}]},
            {"id": "eff:Tidal Bastion dmg", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
        counters=[{"id": "son_ha_tide_cd", "cap": 6}],
    ),
    "Stone Dike": _dao_eff(
        "son_ha",
        "+10% ward efficiency.",
        [{"id": "eff:Stone Dike", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Clear Brook": _dao_eff(
        "son_ha",
        "+10% healing.",
        [{"id": "eff:Clear Brook", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Weight of the Land": _dao_eff(
        "son_ha",
        "Your arts apply 1 Pressed stack to the foe for 3 s (once per 2 s).",
        [{"id": "eff:Weight of the Land", "on": "art_fired", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]}],
    ),
    "Survey the Realm": _world_eff(
        "son_ha",
        "When undertaking sect or regional tasks, gain +10% mission income.",
        "missions",
    ),
    "Majestic Peak": _dao_eff(
        "son_ha",
        "+8% attack.",
        [{"id": "eff:Majestic Peak", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Nine-Peak Sovereign": _dao_eff(
        "son_ha",
        "Gain +25% defense and +15% dampen against incoming hits. Your evade is reduced by 18%.",
        [{"id": "eff:Nine-Peak Sovereign", "on": "always",
          "do": [{"mod": {"L2": 25, "dampen_taken": 15, "evade": -18}}]}],
    ),
    "Boundless River Sea": _dao_eff(
        "son_ha",
        "Every 4 s, restore 6% max linh lực and gain a ward equal to 6% max HP. Your crit damage is reduced by 25%.",
        [
            {"id": "eff:Boundless River Sea tick", "on": "pulse",
             "do": [{"counter": {"id": "son_ha_sea_cd", "add": 1}}]},
            {"id": "eff:Boundless River Sea proc", "on": "pulse",
             "if": [{"read": "own.counter.son_ha_sea_cd", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "son_ha_sea_cd", "set": 0}},
                    {"gain_qi": {"pct": 6}},
                    {"shield": {"pct": 6, "dur": 4}}]},
            {"id": "eff:Boundless River Sea cost", "on": "always",
             "do": [{"mod": {"crit_mult": -25}}]},
        ],
        counters=[{"id": "son_ha_sea_cd", "cap": 4}],
    ),
    "Sovereign Landscape": _dao_eff(
        "son_ha",
        "Firing an art heals 4% max HP and boosts your next hit by +18% damage (once per 2.5 s). Your basic attack speed is reduced by 15%.",
        [
            {"id": "eff:Sovereign Landscape art", "on": "art_fired", "limit": {"cooldown": 2.5},
             "do": [{"heal": {"pct": 4}}, {"mod": {"dmg_more": 18, "for": 1}}]},
            {"id": "eff:Sovereign Landscape cost", "on": "always",
             "do": [{"mod": {"basic_speed": -15}}]},
        ],
    ),

    # === 141. tue_nguyet ===
    "Rings of Time": _dao_eff(
        "tue_nguyet",
        "Every 4 s in combat, gain 1 Year-Ring stack (max 6): +4% attack and +3% defense per stack.",
        [
            {"id": "eff:Rings of Time tick", "on": "pulse",
             "do": [{"counter": {"id": "tue_nguyet_ring_cd", "add": 1}}]},
            {"id": "eff:Rings of Time gain", "on": "pulse",
             "if": [{"read": "own.counter.tue_nguyet_ring_cd", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tue_nguyet_ring_cd", "set": 0}},
                    {"counter": {"id": "tue_nguyet_rings", "add": 1}}]},
            {"id": "eff:Rings of Time scale", "on": "always",
             "scale": {"read": "own.counter.tue_nguyet_rings", "per": 1, "cap": 6},
             "do": [{"mod": {"dmg_more": 4, "L2": 3}}]},
        ],
        counters=[{"id": "tue_nguyet_ring_cd", "cap": 4}, {"id": "tue_nguyet_rings", "cap": 6}],
    ),
    "Time Anchor": _dao_eff(
        "tue_nguyet",
        "+10% timer resistance.",
        [{"id": "eff:Time Anchor", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Weathered Shell": _dao_eff(
        "tue_nguyet",
        "+8% elemental resistance.",
        [{"id": "eff:Weathered Shell", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Wither of Seasons": _dao_eff(
        "tue_nguyet",
        "Your hits apply 1 Withering stack for 4 s (once per 2 s).",
        [{"id": "eff:Wither of Seasons", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 4}}]}],
    ),
    "Cold Dew": _dao_eff(
        "tue_nguyet",
        "+12% status duration.",
        [{"id": "eff:Cold Dew", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Falling Leaf": _dao_eff(
        "tue_nguyet",
        "+12% stack duration.",
        [{"id": "eff:Falling Leaf", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Stillness of Decades": _dao_eff(
        "tue_nguyet",
        "Every 7 s, inflict 1 Stagnation stack and 1 Slowed Time stack on the foe for 3 s.",
        [
            {"id": "eff:Stillness of Decades tick", "on": "pulse",
             "do": [{"counter": {"id": "tue_nguyet_still_cd", "add": 1}}]},
            {"id": "eff:Stillness of Decades proc", "on": "pulse",
             "if": [{"read": "own.counter.tue_nguyet_still_cd", "op": ">=", "value": 7}],
             "do": [{"counter": {"id": "tue_nguyet_still_cd", "set": 0}},
                    {"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "tue_nguyet_still_cd", "cap": 7}],
    ),
    "Sandglass": _dao_eff(
        "tue_nguyet",
        "+10% status chance.",
        [{"id": "eff:Sandglass", "on": "always", "do": [{"mod": {"status_chance_pct": 10}}]}],
    ),
    "Old Mirror": _dao_eff(
        "tue_nguyet",
        "+8% soul resistance.",
        [{"id": "eff:Old Mirror", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Aged Wine Potency": _dao_eff(
        "tue_nguyet",
        "After 15 s in combat, gain +22% damage and +20% stack duration.",
        [{"id": "eff:Aged Wine Potency", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 15}],
          "do": [{"mod": {"dmg_more": 22, "stack_dur": 20}}]}],
    ),
    "Long Current": _dao_eff(
        "tue_nguyet",
        "+10% linh lực regeneration.",
        [{"id": "eff:Long Current", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Aged Aroma": _dao_eff(
        "tue_nguyet",
        "+10% stack duration.",
        [{"id": "eff:Aged Aroma", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Undying Calendar": _dao_eff(
        "tue_nguyet",
        "Every 6 s, restore 3.5% max HP and +4% max linh lực.",
        [
            {"id": "eff:Undying Calendar tick", "on": "pulse",
             "do": [{"counter": {"id": "tue_nguyet_cal_cd", "add": 1}}]},
            {"id": "eff:Undying Calendar proc", "on": "pulse",
             "if": [{"read": "own.counter.tue_nguyet_cal_cd", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "tue_nguyet_cal_cd", "set": 0}},
                    {"heal": {"pct": 3.5}},
                    {"gain_qi": {"pct": 4}}]},
        ],
        counters=[{"id": "tue_nguyet_cal_cd", "cap": 6}],
    ),
    "Longevity Breath": _world_eff(
        "tue_nguyet",
        "Extend natural vitality across the years (+8% lifespan).",
        "lifespan",
    ),
    "Peaceful Years": _dao_eff(
        "tue_nguyet",
        "+10% timer resistance.",
        [{"id": "eff:Peaceful Years", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Epochal Ascendancy": _dao_eff(
        "tue_nguyet",
        "Every 4 s, gain +4% art speed and +5% attack (stacks up to 8 times). During the first 5 s of combat, your damage is reduced by 20%.",
        [
            {"id": "eff:Epochal Ascendancy early", "on": "always",
             "if": [{"read": "time", "op": "<", "value": 5}],
             "do": [{"mod": {"dmg_more": -20}}]},
            {"id": "eff:Epochal Ascendancy tick", "on": "pulse",
             "do": [{"counter": {"id": "tue_nguyet_epoch_cd", "add": 1}}]},
            {"id": "eff:Epochal Ascendancy gain", "on": "pulse",
             "if": [{"read": "own.counter.tue_nguyet_epoch_cd", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tue_nguyet_epoch_cd", "set": 0}},
                    {"counter": {"id": "tue_nguyet_epoch", "add": 1}}]},
            {"id": "eff:Epochal Ascendancy scale", "on": "always",
             "scale": {"read": "own.counter.tue_nguyet_epoch", "per": 1, "cap": 8},
             "do": [{"mod": {"art_speed": 4, "dmg_more": 5}}]},
        ],
        counters=[{"id": "tue_nguyet_epoch_cd", "cap": 4}, {"id": "tue_nguyet_epoch", "cap": 8}],
    ),
    "Erosion of Ages": _dao_eff(
        "tue_nguyet",
        "Your Withering and debuff durations are increased by 40% and tick damage deals +25% more. Your crit damage is reduced by 30%.",
        [{"id": "eff:Erosion of Ages", "on": "always",
          "do": [{"mod": {"status_dur": 40, "stack_dur": 25, "crit_mult": -30}}]}],
    ),
    "Frozen Moment": _dao_eff(
        "tue_nguyet",
        "Every 8 s, apply 2 Slowed Time stacks to the foe for 3 s and extend their debuffs. Your evade is reduced by 15%.",
        [
            {"id": "eff:Frozen Moment tick", "on": "pulse",
             "do": [{"counter": {"id": "tue_nguyet_frozen_cd", "add": 1}}]},
            {"id": "eff:Frozen Moment proc", "on": "pulse",
             "if": [{"read": "own.counter.tue_nguyet_frozen_cd", "op": ">=", "value": 8}],
             "do": [{"counter": {"id": "tue_nguyet_frozen_cd", "set": 0}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 2, "dur": 3}}]},
            {"id": "eff:Frozen Moment cost", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
        counters=[{"id": "tue_nguyet_frozen_cd", "cap": 8}],
    ),

    # === 142. tao_hoa ===
    "Fountain of Genesis": _dao_eff(
        "tao_hoa",
        "Gain +16% healing and +12% healing taken; every 5 s, heal 4% max HP.",
        [
            {"id": "eff:Fountain of Genesis mod", "on": "always",
             "do": [{"mod": {"healing": 16, "heal_taken": 12}}]},
            {"id": "eff:Fountain of Genesis tick", "on": "pulse",
             "do": [{"counter": {"id": "tao_hoa_fountain_cd", "add": 1}}]},
            {"id": "eff:Fountain of Genesis heal", "on": "pulse",
             "if": [{"read": "own.counter.tao_hoa_fountain_cd", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tao_hoa_fountain_cd", "set": 0}},
                    {"heal": {"pct": 4}}]},
        ],
        counters=[{"id": "tao_hoa_fountain_cd", "cap": 5}],
    ),
    "New Sprout": _dao_eff(
        "tao_hoa",
        "+10% healing.",
        [{"id": "eff:New Sprout", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Open Vessel": _dao_eff(
        "tao_hoa",
        "+10% healing taken.",
        [{"id": "eff:Open Vessel", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Providence Refund": _dao_eff(
        "tao_hoa",
        "Whenever you heal, restore 4% max linh lực (once per 2 s).",
        [{"id": "eff:Providence Refund", "on": "heal_restored", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"pct": 4}}]}],
    ),
    "Spirit Spring": _dao_eff(
        "tao_hoa",
        "+12% linh lực regeneration.",
        [{"id": "eff:Spirit Spring", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Firm Root": _dao_eff(
        "tao_hoa",
        "+8% max khí huyết.",
        [{"id": "eff:Firm Root", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Elixir Catalyst": _dao_eff(
        "tao_hoa",
        "When you burn a pill in combat, gain a ward equal to 10% max HP and +15% healing for 5 s.",
        [
            {"id": "eff:Elixir Catalyst pill", "on": "pill_burned",
             "do": [{"shield": {"pct": 10, "dur": 5}},
                    {"counter": {"id": "tao_hoa_elixir", "set": 1}}]},
            {"id": "eff:Elixir Catalyst mod", "on": "always",
             "if": [{"read": "own.counter.tao_hoa_elixir", "op": ">", "value": 0}],
             "do": [{"mod": {"healing": 15}}]},
        ],
        counters=[{"id": "tao_hoa_elixir", "cap": 1, "each_for": 5}],
    ),
    "Pure Cauldron": _world_eff(
        "tao_hoa",
        "During alchemy, stabilize medicinal essence (+10% alchemy success).",
        "alchemy",
    ),
    "Refined Pellet": _world_eff(
        "tao_hoa",
        "During alchemy, higher chance of top-grade pills (+10% pill quality chance).",
        "alchemy",
    ),
    "Blessing of Providence": _dao_eff(
        "tao_hoa",
        "On heal overflow or crit, gain +12% attack and +12% defense for 4 s (once per 3 s).",
        [
            {"id": "eff:Blessing of Providence overflow", "on": "heal_overflow", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "tao_hoa_bless", "set": 1}}]},
            {"id": "eff:Blessing of Providence crit", "on": "crit", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "tao_hoa_bless", "set": 1}}]},
            {"id": "eff:Blessing of Providence mod", "on": "always",
             "if": [{"read": "own.counter.tao_hoa_bless", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 12, "L2": 12}}]},
        ],
        counters=[{"id": "tao_hoa_bless", "cap": 1, "each_for": 4}],
    ),
    "Fortuitous Star": _world_eff(
        "tao_hoa",
        "When exploring ruins or Secret Domains, attract rare finds (+12% cơ duyên).",
        "world_events",
    ),
    "Dewdrop Breath": _dao_eff(
        "tao_hoa",
        "+10% health regeneration.",
        [{"id": "eff:Dewdrop Breath", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Cycle of Renewal": _dao_eff(
        "tao_hoa",
        "Every time you heal above max HP, gain a ward equal to 6% max HP (once per 2 s).",
        [{"id": "eff:Cycle of Renewal", "on": "heal_overflow", "limit": {"cooldown": 2.0},
          "do": [{"shield": {"pct": 6, "dur": 4}}]}],
    ),
    "Dewdrop Grace": _dao_eff(
        "tao_hoa",
        "+10% healing.",
        [{"id": "eff:Dewdrop Grace", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Gentle Harmony": _dao_eff(
        "tao_hoa",
        "+8% elemental resistance.",
        [{"id": "eff:Gentle Harmony", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Genesis Lotus": _dao_eff(
        "tao_hoa",
        "Every time you heal, deal 6% of your max HP as bonus counter damage to the foe (once per 2 s). Your max crit chance is capped at 35%.",
        [
            {"id": "eff:Genesis Lotus heal", "on": "heal_restored", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.45}}]},
            {"id": "eff:Genesis Lotus cost", "on": "always",
             "do": [{"mod": {"crit_cap_to": 35}}]},
        ],
    ),
    "Infinite Providence Loop": _dao_eff(
        "tao_hoa",
        "Firing an art heals you for 4% max HP, and receiving a heal restores 4% max linh lực (once per 2 s). Your basic attack speed is reduced by 15%.",
        [
            {"id": "eff:Infinite Providence Loop art", "on": "art_fired", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"pct": 4}}]},
            {"id": "eff:Infinite Providence Loop heal", "on": "heal_restored", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"pct": 4}}]},
            {"id": "eff:Infinite Providence Loop cost", "on": "always",
             "do": [{"mod": {"basic_speed": -15}}]},
        ],
    ),
    "Nine-Turn Creation Pill": _dao_eff(
        "tao_hoa",
        "Your pills trigger twice in combat and grant +15% attack and +15% defense for 4 s. Your ward shield efficiency is reduced by 20%.",
        [
            {"id": "eff:Nine-Turn Creation Pill double", "on": "always",
             "do": [{"mod": {"pill_double": 1, "ward_pct": -20}}]},
            {"id": "eff:Nine-Turn Creation Pill pill", "on": "pill_burned",
             "do": [{"counter": {"id": "tao_hoa_9turn", "set": 1}}]},
            {"id": "eff:Nine-Turn Creation Pill mod", "on": "always",
             "if": [{"read": "own.counter.tao_hoa_9turn", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 15, "L2": 15}}]},
        ],
        counters=[{"id": "tao_hoa_9turn", "cap": 1, "each_for": 4}],
    ),
}


# ----------------------------------------------------------------------
# L10n Tables
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "nhat_thuc": {
        "name": "Nhật Thực Đạo",
        "title": "Nhật Thực Thiên Quang",
        "gloss": "Đạo của Nhật Thực",
        "summary": "Dung hợp màn Ám Ảnh nhật thực che mắt, ăn mòn kẻ địch bằng né tránh với đợt bộc phát Quang Minh nhật miện bạo kích rực cháy.",
    },
    "thai_hu": {
        "name": "Thái Hư Đạo",
        "title": "Thái Hư Vô Ngại",
        "gloss": "Đạo của Thái Hư",
        "summary": "Hóa thân vào hư không vô tướng, né tránh siêu việt và thi triển pháp quyết gần như không hao tổn linh lực.",
    },
    "thai_co": {
        "name": "Thái Cổ Đạo",
        "title": "Thái Cổ Bất Hủ",
        "gloss": "Đạo của Thái Cổ",
        "summary": "Thế đứng bàn thạch viễn cổ vững chãi, phòng ngự và kháng tính vượt trội, bất động trước sự bào mòn của thời gian.",
    },
    "tam_dang": {
        "name": "Tâm Đăng Đạo",
        "title": "Tâm Đăng Trường Minh",
        "gloss": "Đạo của Tâm Đăng",
        "summary": "Ngọn đèn tâm bất diệt soi sáng trong nghịch cảnh, bật hộ tráo cứu nguy khi thấp máu và tịnh hóa tâm ma.",
    },
    "hanh_lo": {
        "name": "Hành Lộ Đạo",
        "title": "Vạn Lý Hành Giả",
        "gloss": "Đạo của Hành Lộ",
        "summary": "Bước chân hành giả dẻo dai qua vạn dặm phong trần, tăng tốc viễn hành và càng đánh lâu càng bền bỉ, sắc bén.",
    },
    "son_ha": {
        "name": "Sơn Hà Đạo",
        "title": "Sơn Hà Tương Tế",
        "gloss": "Đạo của Sơn Hà",
        "summary": "Kết hợp sự vững chãi bất di của trùng sơn với dòng chảy linh lực cuồn cuộn không ngừng của trường hà.",
    },
    "tue_nguyet": {
        "name": "Tuế Nguyệt Đạo",
        "title": "Tuế Nguyệt Trường Lưu",
        "gloss": "Đạo của Tuế Nguyệt",
        "summary": "Ý cảnh năm tháng trôi qua: làm đối thủ suy tàn, ngưng trệ theo thời gian trong khi bồi đắp nội lực bản thân qua từng nhịp.",
    },
    "tao_hoa": {
        "name": "Tạo Hóa Đạo",
        "title": "Tạo Hóa Sinh Sinh",
        "gloss": "Đạo của Tạo Hóa",
        "summary": "Khởi nguồn sinh cơ và cơ duyên thiên địa: hồi phục dồi dào, hoàn trả linh lực và thúc đẩy linh đan diệu dược.",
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
    # nhat_thuc
    "Eclipse Veil": {"name": "Nhật Thực Tế Nhật", "summary": "Khi khai chiến và mỗi 8 giây, vào trạng thái Nhật Thực 3,5 giây: nhận Ẩn Thân, tăng 22% né tránh và 2 tầng Màn Bóng Tối (Ám), đồng thời gây 1 tầng Mù Lòa và 1 tầng Bào Mòn Bóng Tối lên địch."},
    "Shadow Crescent": {"name": "Nguyệt Ảnh Già Thiên", "summary": "Tăng 10% né tránh; đòn Ám (Hỗn Mang) đánh trúng cho 1 tầng Màn Bóng Tối trong 6 giây (tối đa mỗi 2 giây)."},
    "Dimmed Gaze": {"name": "Ảm Mục", "summary": "Đòn đánh có 30% xác suất gây 1 tầng Mù Lòa trong 3 giây (tối đa mỗi 1,5 giây); đòn Quang và Ám chắc chắn gây 1 tầng Mù Lòa (tối đa mỗi 2,5 giây)."},
    "Blazing Corona Eruption": {"name": "Nhật Miện Bộc Phát", "summary": "Mỗi 8 giây (lần đầu ở giây thứ 3), bộc phát nhật miện 4 giây: tăng 25% tỷ lệ bạo kích, 40% sát thương bạo kích và thêm 14% sát thương Quang và Ám."},
    "Solar Rim": {"name": "Quang Viền", "summary": "Tăng 8% tỷ lệ bạo kích (thêm 10% tỷ lệ bạo kích cho đòn Quang và Ám)."},
    "Corona Spark": {"name": "Hỏa Hoa Nhật Miện", "summary": "Đòn bạo kích gây thêm 25% sát thương bạo kích lên địch đang bị Mù Lòa, cộng thêm 10% với mỗi tầng Bào Mòn Bóng Tối trên địch (tối đa 50%)."},
    "Devour the Light": {"name": "Thiên Cẩu Thực Nhật", "summary": "Đánh trúng địch đang bị Mù Lòa, Ăn Mòn hoặc Bào Mòn Bóng Tối sẽ hút 3% linh lực tối đa của địch về mình, gây 1 tầng Ăn Mòn (4 giây) và tăng 18% sát thương trong 2,5 giây (tối đa mỗi 2 giây)."},
    "Piercing Eclipse": {"name": "Thực Quang Xuyên Phá", "summary": "Tăng 10% xuyên thủng; đòn Quang bỏ qua 15% hộ tráo của địch."},
    "Umbral Bite": {"name": "Ám Thực", "summary": "Tăng 12% sát thương lên địch đang bị Mù Lòa, cộng thêm 4% với mỗi tầng Ăn Mòn trên địch (tối đa 20%)."},
    "Dawn After Totality": {"name": "Toàn Thực Phục Quang", "summary": "Khi thi triển pháp quyết, hồi 4% linh lực tối đa, thanh tẩy 1 tầng bất lợi và tăng 15% tốc độ thi triển trong 4 giây (tối đa mỗi 3 giây)."},
    "Penetrating Ray": {"name": "Xuyên Quang", "summary": "Tăng 50 xuyên kháng (tổng 100 xuyên kháng cho đòn Quang và Ám)."},
    "Eclipse Foresight": {"name": "Chiêm Tinh Thực Nhật", "summary": "Trong các sự kiện thế giới, cảm nhận thiên tượng rõ hơn (tăng 10% thoát thân)."},
    "Umbral Counter-Flare": {"name": "Bản Ảnh Phản Diệu", "summary": "Khi né tránh thành công, tung ngay một tia Quang phản kích gây 1 tầng Mù Lòa (3 giây) và hồi 2% linh lực tối đa (tối đa mỗi 1,2 giây)."},
    "Penumbra Stride": {"name": "Bán Ảnh Bộ", "summary": "Tăng 8% né tránh và 10% né tránh sát thương theo nhịp."},
    "Eclipse Sharp Sight": {"name": "Lệ Nhãn", "summary": "Tăng 15% độ chính xác và hồi 1,5% linh lực tối đa khi bạo kích."},
    "Total Eclipse Totality": {"name": "Toàn Nhật Thực Cảnh", "summary": "Khi khai chiến, ẩn hình không thể bị chọn trong 2 giây và nhận 3 tầng Màn Bóng Tối; trong Nhật Thực tăng 25% né tránh và 20% né tránh theo nhịp; bù lại không thể mang hộ thuẫn thân thể."},
    "Corona Supernova": {"name": "Nhật Miện Phần Thiên", "summary": "Đòn bạo kích lên địch đang bị Mù Lòa gây thêm 35% sát thương, làm mới Mù Lòa (3 giây) và gây 1 tầng Ăn Mòn (4 giây); đòn đánh thường giảm 15% sát thương."},
    "Twin-Phase Orbit": {"name": "Nhật Nguyệt Giao Thực", "summary": "Mỗi đòn trúng thứ 3 luân phiên giữa thế Nhật Thực (tăng 18% né tránh, thêm 2 tầng Màn Bóng Tối) và Nhật Miện (tăng 25% sát thương và 15% tốc độ thi triển trong 4 giây); tỷ lệ đỡ đòn giảm 20."},

    # thai_hu
    "Phase Into Vacuum": {"name": "Độn Nhập Thái Hư", "summary": "Mỗi 6 giây, ẩn vào Thái Hư trong 2 giây, tăng 22% né tránh và 15% né tránh sát thương theo nhịp."},
    "Void Step": {"name": "Hư Bộ", "summary": "Tăng 8% né tránh."},
    "Hollow Silhouette": {"name": "Không Ảnh", "summary": "Tăng 12% thoát thân."},
    "Weightless Casting": {"name": "Vô Ngại Thi Triển", "summary": "Giảm 15% tiêu hao linh lực pháp quyết và tăng 10% tốc độ thi triển khi linh lực trên 50%."},
    "Sparse Meridian": {"name": "Sơ Kinh", "summary": "Giảm 8% tiêu hao linh lực pháp quyết."},
    "Clear Mind-Sea": {"name": "Trừng Thức", "summary": "Tăng 10% kháng thần hồn."},
    "Formless Dispersion": {"name": "Vô Tướng Tán Lực", "summary": "Khi trúng đòn, giảm 18% sát thương nhận vào và tăng 8% né tránh trong 2 giây (tối đa mỗi 2 giây)."},
    "Empty Vacuum Vessel": {"name": "Hư Chu", "summary": "Tăng 8% kháng thần hồn."},
    "Thin Ether": {"name": "Khinh Khí", "summary": "Tăng 8% kháng nguyên tố."},
    "Vacuum Refill": {"name": "Thái Hư Hồi Lưu", "summary": "Khi né tránh thành công, hồi 5% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Void Quiet Breath": {"name": "Tịch Tức", "summary": "Tăng 10% hồi phục linh lực."},
    "Swift Void": {"name": "Tật Hư", "summary": "Tăng 8% tốc độ thi triển."},
    "Astral Drift": {"name": "Du Hư Ngoại Cảnh", "summary": "Mỗi pháp quyết thứ 3 giảm 35% tiêu hao linh lực và tăng 15% né tránh trong 3 giây."},
    "Free Passage": {"name": "Tự Tại Hành", "summary": "Khi du hành qua các vùng đất, lướt qua phục kích dễ dàng hơn (tăng 12% tốc độ di chuyển)."},
    "Hollow Echo": {"name": "Hư Âm", "summary": "Tăng 10% hồi phục linh lực."},
    "True Vacuum Body": {"name": "Chân Hư Pháp Thân", "summary": "Tăng 18% né tránh và 20% né tránh theo nhịp; khi né tránh nhận hộ tráo bằng 4% khí huyết tối đa trong 1 giây; không thể đỡ đòn."},
    "Zero-Friction Dao": {"name": "Vô Lậu Đạo Vận", "summary": "Mọi pháp quyết giảm 25% tiêu hao linh lực và thi triển nhanh hơn 15%; khí huyết tối đa giảm 15%."},
    "Void Mirror Reversal": {"name": "Thái Hư Phản Chiếu", "summary": "Khi né tránh thành công, tạo phân thân hư ảnh và tung đòn phản kích (tối đa mỗi 2 giây); sát thương đánh thường giảm 18%."},

    # thai_co
    "Monolith Poise": {"name": "Thái Cổ Bàn Thạch", "summary": "Tăng 18% phòng ngự, giữ thế Bất Di và giảm 10% sát thương đòn đánh nhận vào."},
    "Weathered Stone": {"name": "Phong Hóa Thạch", "summary": "Tăng 10% phòng ngự."},
    "Stone Marrow": {"name": "Thạch Tủy", "summary": "Tăng 8% hồi phục khí huyết."},
    "Antiquity Suppression": {"name": "Thái Cổ Trấn Áp", "summary": "Tăng 14% kháng nguyên tố, 15% kháng trạng thái và giảm 8% sát thương nhận vào."},
    "Ancient Resist": {"name": "Cổ Tĩnh Tráo", "summary": "Tăng 8% kháng nguyên tố."},
    "Unshaken Antiquity": {"name": "Trấn Tâm", "summary": "Tăng 10% kháng trạng thái."},
    "Timeless Endurance": {"name": "Vạn Cổ Bất Hủ", "summary": "Tăng 25% kháng thời gian; mỗi 8 giây thanh tẩy 1 tầng bất lợi và hồi 3% khí huyết tối đa."},
    "Epoch Shell": {"name": "Kỷ Nguyên Xác", "summary": "Tăng 12% kháng thời gian."},
    "Elder Mind": {"name": "Tâm Cổ", "summary": "Tăng 10% kháng thần hồn."},
    "Primordial Aegis": {"name": "Hồng Hoang Hộ Thân", "summary": "Khi khai chiến nhận hộ thuẫn bằng 14% khí huyết tối đa; đỡ đòn thành công gia cố thêm 3% khí huyết tối đa (tối đa mỗi 2 giây)."},
    "Stone Buckler": {"name": "Thạch Thuẫn", "summary": "Tăng 10% tỷ lệ đỡ đòn."},
    "Thick Earth Plate": {"name": "Hậu Thổ Giáp", "summary": "Tăng 10% độ bền hộ thuẫn."},
    "Law of the First Era": {"name": "Thái Sơ Pháp Tắc", "summary": "Kẻ địch đánh trúng ngươi sẽ chịu 1 tầng Nặng Nề trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Relic Preservation": {"name": "Di Bảo Tồn Lưu", "summary": "Khi luyện khí, trực giác cổ xưa giúp ổn định lò luyện (tăng 8% tỷ lệ thành công)."},
    "Elder Bone": {"name": "Cổ Cốt", "summary": "Tăng 8% hồi phục khí huyết."},
    "Immovable Primordial Peak": {"name": "Thái Cổ Đỉnh Phong", "summary": "Tăng 30% phòng ngự, 20% kháng nguyên tố và bất di bất dịch; né tránh giảm 20%."},
    "Ageless Monolith": {"name": "Tuế Nguyệt Bất Xâm", "summary": "Tăng 40% kháng thời gian, 25% kháng trạng thái và miễn nhiễm trì hoãn nhịp; tốc độ thi triển giảm 12%."},
    "Genesis Bulwark": {"name": "Hồng Mông Kim Thân", "summary": "Giới hạn mỗi đòn nhận vào không vượt quá 28% khí huyết tối đa; tỷ lệ bạo kích giảm 12%."},

    # tam_dang
    "Unquenchable Flame": {"name": "Tâm Đăng Bất Diệt", "summary": "Tăng 15% kháng thần hồn và 10% kháng trạng thái; khi khí huyết dưới 50%, tăng 20% hiệu quả hồi phục."},
    "Steady Wick": {"name": "Tĩnh Tâm Hỏa", "summary": "Tăng 10% kháng thần hồn."},
    "Clear Lantern": {"name": "Minh Chiếu", "summary": "Tăng 8% kháng thần hồn."},
    "Lantern in the Dark": {"name": "Ám Dạ Cứu Đăng", "summary": "Khi khí huyết xuống dưới 35%, thắp hộ tráo Tâm Đăng bằng 22% khí huyết tối đa và hồi 10% khí huyết tối đa (tối đa mỗi 18 giây)."},
    "Lantern Shield": {"name": "Đăng Tráo", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Merciful Glow": {"name": "Từ Quang", "summary": "Tăng 8% hiệu quả hồi phục."},
    "Purify the Heart-Demon": {"name": "Tẩy Tịnh Tâm Ma", "summary": "Mỗi 6 giây thanh tẩy 1 tầng bất lợi và hồi 4% linh lực tối đa."},
    "Soul Clarity": {"name": "Hồn Quang", "summary": "Tăng 8% sát thương thần hồn."},
    "Quiet Restoration": {"name": "An Dưỡng", "summary": "Tăng 10% hồi phục khí huyết."},
    "Soul-Lamp Reckoning": {"name": "Tâm Hỏa Phản Chiếu", "summary": "Tăng 15% sát thương thần hồn và phản lại 15% sát thương thần hồn nhận vào."},
    "Soul Ember": {"name": "Hồn Hỏa", "summary": "Tăng 10% sát thương thần hồn."},
    "Long-Burning Wick": {"name": "Trường Đăng", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Kindle the Inner Wick": {"name": "Truyền Đăng Tục Hỏa", "summary": "Mỗi 5 giây hồi 3% khí huyết tối đa và tăng 10% hồi phục nhận vào trong 3 giây."},
    "Night Watch": {"name": "Thủ Dạ", "summary": "Khi bế quan, ngọn đèn tâm giúp xua tan tạp niệm (tăng 12% kháng tâm ma)."},
    "Warm Radiance": {"name": "Hòa Quang", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Eternal Heart-Lamp": {"name": "Vĩnh Minh Tâm Đăng", "summary": "Một lần mỗi trận, từ chối gục ngã ở 1 khí huyết, bật hộ tráo 30% khí huyết tối đa và miễn nhiễm trạng thái 2 giây; tiêu hao linh lực tăng 12%."},
    "Beacon of Clarity": {"name": "Thanh Tâm Chiếu Thế", "summary": "Khi trên 50% khí huyết tăng 25% hiệu quả hộ tráo; khi dưới 50% khí huyết tăng 35% hồi phục; sát thương đánh thường giảm 15%."},
    "Scorching Soul-Wick": {"name": "Phần Tâm Đăng Hỏa", "summary": "Đòn thần hồn gây 1 tầng Quỷ Hỏa (tối đa mỗi 1,5 giây) và tăng 20% sát thương thần hồn; mất khả năng mang hộ thuẫn thân thể."},

    # hanh_lo
    "Pilgrim's Stride": {"name": "Thiên Lý Hành Bộ", "summary": "Tăng 10% né tránh; mỗi 5 giây tích 1 tầng Hành Bộ (tối đa 5 tầng), mỗi tầng tăng 4% né tránh và 4% tốc độ đánh thường."},
    "Straw Sandals": {"name": "Thảo Lý", "summary": "Tăng 8% né tránh."},
    "Brisk Step": {"name": "Khoái Bộ", "summary": "Tăng 8% tốc độ đánh thường."},
    "Second Wind on the Road": {"name": "Trường Đồ Dưỡng Khí", "summary": "Sau 12 giây giao chiến, tăng 25% hồi phục khí huyết và 25% hồi phục linh lực."},
    "Stored Stamina": {"name": "Tích Lương", "summary": "Tăng 10% hồi phục khí huyết."},
    "Catch Breath": {"name": "Hồi Hơi", "summary": "Tăng 12% hồi phục khí huyết."},
    "Dust on the Horizon": {"name": "Trần Ai Thoát Tích", "summary": "Tăng 20% thoát thân; khi dưới 40% khí huyết, tăng 18% né tránh và thanh tẩy 1 tầng bất lợi (tối đa mỗi 8 giây)."},
    "Far Retreat": {"name": "Viễn Độn", "summary": "Tăng 12% thoát thân."},
    "Breeze Breath": {"name": "Thanh Phong Tức", "summary": "Tăng 10% hồi phục linh lực."},
    "Ten-Thousand-Mile Momentum": {"name": "Vạn Lý Phong Trần", "summary": "Mỗi nhịp tích 1 tầng Hành Trình (tối đa 15): tăng 1% sát thương và 1% phòng ngự mỗi tầng."},
    "Trailblazer": {"name": "Khai Lộ", "summary": "Khi du hành giữa các vùng đất, di chuyển nhanh nhẹn hơn (tăng 15% tốc độ di chuyển)."},
    "Frost-Hardened": {"name": "Nhẫn Sương", "summary": "Tăng 8% kháng trạng thái."},
    "Pilgrim's Fortune": {"name": "Hành Giả Cơ Duyên", "summary": "Khi khai chiến tăng 12% né tránh trong 5 giây; mỗi 6 giây hồi 3% linh lực tối đa."},
    "Wayfarer's Encounter": {"name": "Lữ Khách Duyên", "summary": "Trên đường hành tẩu dễ gặp cơ duyên tốt lành hơn (tăng 10% cơ duyên)."},
    "Clear Horizon": {"name": "Minh Mục", "summary": "Tăng 10% độ chính xác."},
    "Endless Horizon Stride": {"name": "Vô Tận Hành Lộ", "summary": "Mỗi 6 giây tăng 8% tốc độ đánh thường và 8% tốc độ thi triển (tối đa 4 lần); tỷ lệ đỡ đòn giảm 25%."},
    "Unbreakable Pilgrim": {"name": "Bất Quyện Hành Giả", "summary": "Sau 10 giây giao chiến, hồi 4% khí huyết mỗi 4 giây và tăng 20% kháng trạng thái; 4 giây đầu trận sát thương giảm 20%."},
    "Thousand-League Surge": {"name": "Thiên Lý Bôn Tập", "summary": "Mỗi đòn trúng thứ 3 gây thêm 25% sát thương và tăng 10% né tránh trong 2 giây; hiệu quả hộ tráo giảm 15%."},

    # son_ha
    "Mountain Stance": {"name": "Trùng Sơn Bất Động", "summary": "Tăng 16% phòng ngự và 15% độ bền hộ thuẫn; khi trúng đòn tích 1 tầng Trùng Sơn (tối đa 4, mỗi tầng tăng 4% phòng ngự)."},
    "Bedrock Ridge": {"name": "Nham Thạch", "summary": "Tăng 10% phòng ngự."},
    "Mountain Plate": {"name": "Sơn Giáp", "summary": "Tăng 10% độ bền hộ thuẫn."},
    "River Current Flow": {"name": "Trường Hà Lưu Chuyển", "summary": "Tăng 14% hồi phục linh lực và 10% tốc độ thi triển; khi thi triển pháp quyết hồi 3% khí huyết tối đa."},
    "Landscape Clear Spring": {"name": "Thanh Tuyền", "summary": "Tăng 12% hồi phục linh lực."},
    "Smooth Current": {"name": "Thuận Lưu", "summary": "Tăng 8% tốc độ thi triển."},
    "Earth and Water Balance": {"name": "Sơn Hà Tương Tế", "summary": "Khi có hộ thuẫn tăng 14% tốc độ thi triển; khi không có hộ thuẫn tăng 18% phòng ngự."},
    "Quiet Valley": {"name": "U Cốc", "summary": "Tăng 8% hồi phục khí huyết."},
    "Stone and Stream": {"name": "Thủy Thạch", "summary": "Tăng 8% kháng nguyên tố."},
    "Tidal Bastion": {"name": "Triều Tịch Hộ Thành", "summary": "Mỗi 6 giây nhận hộ tráo bằng 8% khí huyết tối đa; khi có hộ thuẫn tăng 12% sát thương."},
    "Stone Dike": {"name": "Đê Đá", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Clear Brook": {"name": "Thanh Khê", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Weight of the Land": {"name": "Sơn Hà Trấn Nhạc", "summary": "Pháp quyết gây 1 tầng Áp Bức lên địch trong 3 giây (tối đa mỗi 2 giây)."},
    "Survey the Realm": {"name": "Quan Sơn Hà", "summary": "Khi nhận nhiệm vụ tông môn hoặc địa phương, tăng 10% thu nhập nhiệm vụ."},
    "Majestic Peak": {"name": "Hùng Phong", "summary": "Tăng 8% sát thương."},
    "Nine-Peak Sovereign": {"name": "Cửu Nhạc Trấn Thiên", "summary": "Tăng 25% phòng ngự và giảm 15% sát thương nhận vào; né tránh giảm 18%."},
    "Boundless River Sea": {"name": "Bách Xuyên Quy Hải", "summary": "Mỗi 4 giây hồi 6% linh lực tối đa và nhận hộ tráo 6% khí huyết tối đa; sát thương bạo kích giảm 25%."},
    "Sovereign Landscape": {"name": "Sơn Hà Xã Tắc", "summary": "Khi thi triển pháp quyết hồi 4% khí huyết tối đa và tăng 18% sát thương đòn kế tiếp (tối đa mỗi 2,5 giây); tốc độ đánh thường giảm 15%."},

    # tue_nguyet
    "Rings of Time": {"name": "Niên Luân Tích Lũy", "summary": "Mỗi 4 giây giao chiến tích 1 tầng Niên Luân (tối đa 6): mỗi tầng tăng 4% sát thương và 3% phòng ngự."},
    "Time Anchor": {"name": "Định Thời", "summary": "Tăng 10% kháng thời gian."},
    "Weathered Shell": {"name": "Tuế Giáp", "summary": "Tăng 8% kháng nguyên tố."},
    "Wither of Seasons": {"name": "Tuế Nguyệt Điêu Linh", "summary": "Đòn đánh gây 1 tầng Khô Héo lên địch trong 4 giây (tối đa mỗi 2 giây)."},
    "Cold Dew": {"name": "Hàn Lộ", "summary": "Tăng 12% thời hạn trạng thái gây ra."},
    "Falling Leaf": {"name": "Tàn Diệp", "summary": "Tăng 12% thời hạn tầng hiệu ứng."},
    "Stillness of Decades": {"name": "Thập Niên Ngưng Trệ", "summary": "Mỗi 7 giây gây 1 tầng Ngưng Trệ và 1 tầng Chậm Thời Gian lên địch trong 3 giây."},
    "Sandglass": {"name": "Sa Lậu", "summary": "Tăng 10% xác suất gây trạng thái."},
    "Old Mirror": {"name": "Cổ Kính", "summary": "Tăng 8% kháng thần hồn."},
    "Aged Wine Potency": {"name": "Cửu Niên Trần Nhưỡng", "summary": "Sau 15 giây giao chiến, tăng 22% sát thương và 20% thời hạn tầng hiệu ứng."},
    "Long Current": {"name": "Trường Lưu", "summary": "Tăng 10% hồi phục linh lực."},
    "Aged Aroma": {"name": "Trần Hương", "summary": "Tăng 10% thời hạn tầng hiệu ứng."},
    "Undying Calendar": {"name": "Tuế Nguyệt Trường Tồn", "summary": "Mỗi 6 giây hồi 3,5% khí huyết tối đa và 4% linh lực tối đa."},
    "Longevity Breath": {"name": "Trường Thọ Tức", "summary": "Bồi đắp sinh mệnh nguyên khí qua năm tháng (tăng 8% tuổi thọ)."},
    "Peaceful Years": {"name": "An Tu", "summary": "Tăng 10% kháng thời gian."},
    "Epochal Ascendancy": {"name": "Thiên Cổ Độc Tôn", "summary": "Mỗi 4 giây tăng 4% tốc độ thi triển và 5% sát thương (tối đa 8 tầng); 5 giây đầu trận sát thương giảm 20%."},
    "Erosion of Ages": {"name": "Tuế Nguyệt Tàn Thực", "summary": "Tăng 40% thời hạn trạng thái và 25% thời hạn tầng bất lợi gây ra; sát thương bạo kích giảm 30%."},
    "Frozen Moment": {"name": "Nhất Niệm Ngưng Thời", "summary": "Mỗi 8 giây gây 2 tầng Chậm Thời Gian lên địch trong 3 giây; né tránh giảm 15%."},

    # tao_hoa
    "Fountain of Genesis": {"name": "Tạo Hóa Sinh Cơ", "summary": "Tăng 16% hiệu quả hồi phục và 12% hồi phục nhận vào; mỗi 5 giây hồi 4% khí huyết tối đa."},
    "New Sprout": {"name": "Mầm Xanh", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Open Vessel": {"name": "Dung Nạp", "summary": "Tăng 10% hồi phục nhận vào."},
    "Providence Refund": {"name": "Tạo Hóa Hồi Nguyên", "summary": "Mỗi khi hồi máu, hoàn trả 4% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Spirit Spring": {"name": "Linh Tuyền", "summary": "Tăng 12% hồi phục linh lực."},
    "Firm Root": {"name": "Cố Bản", "summary": "Tăng 8% hồi phục khí huyết."},
    "Elixir Catalyst": {"name": "Linh Đan Tạo Hóa", "summary": "Khi dùng đan dược trong chiến đấu, nhận hộ tráo 10% khí huyết tối đa và tăng 15% hồi phục trong 5 giây."},
    "Pure Cauldron": {"name": "Tịnh Đỉnh", "summary": "Khi luyện đan, ổn định dược tính tinh hoa (tăng 10% tỷ lệ thành công luyện đan)."},
    "Refined Pellet": {"name": "Ngọc Đan", "summary": "Khi luyện đan, tăng 10% cơ hội thành phẩm phẩm chất cao."},
    "Blessing of Providence": {"name": "Thiên Địa Cơ Duyên", "summary": "Khi hồi máu tràn hoặc bạo kích, tăng 12% sát thương và 12% phòng ngự trong 4 giây (tối đa mỗi 3 giây)."},
    "Fortuitous Star": {"name": "Phúc Duyên", "summary": "Khi thám hiểm di tích hoặc bí cảnh, dễ thu hút kỳ ngộ hiếm có (tăng 12% cơ duyên)."},
    "Dewdrop Breath": {"name": "Cam Lộ Tức", "summary": "Tăng 10% hồi phục khí huyết."},
    "Cycle of Renewal": {"name": "Vạn Vật Tương Sinh", "summary": "Mỗi khi hồi máu vượt mức tối đa, nhận hộ tráo bằng 6% khí huyết tối đa (tối đa mỗi 2 giây)."},
    "Dewdrop Grace": {"name": "Cam Lộ", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Gentle Harmony": {"name": "Điều Hòa", "summary": "Tăng 8% kháng nguyên tố."},
    "Genesis Lotus": {"name": "Tạo Hóa Thanh Liên", "summary": "Mỗi khi hồi máu, tung một đòn phản kích gây sát thương phụ lên địch (tối đa mỗi 2 giây); tỷ lệ bạo kích tối đa bị giới hạn ở 35%."},
    "Infinite Providence Loop": {"name": "Sinh Sinh Bất Tức", "summary": "Thi triển pháp quyết hồi 4% khí huyết tối đa, và khi hồi máu lại hồi 4% linh lực tối đa (tối đa mỗi 2 giây); tốc độ đánh thường giảm 15%."},
    "Nine-Turn Creation Pill": {"name": "Cửu Chuyển Tạo Hóa Đan", "summary": "Đan dược kích hoạt hai lần trong chiến đấu và tăng 15% sát thương cùng 15% phòng ngự trong 4 giây; hiệu quả hộ tráo giảm 20%."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
