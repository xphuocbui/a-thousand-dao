#!/usr/bin/env python3
"""Wave 9a modular Dao Way definitions (8 Element Ways, Docs 127-134).

Ways:
  127. trieu       — Triều Đạo (Way of Tides) [element]
  128. tu_magnet   — Từ Đạo (Way of Magnetism) [element]
  129. luu_sa      — Lưu Sa Đạo (Way of Shifting Sands) [element]
  130. van_tinh    — Vẫn Tinh Đạo (Way of Fallen Stars) [element]
  131. cau_vong    — Cầu Vồng Đạo (Way of the Sevenfold Prism) [element]
  132. thanh_am    — Thanh Âm Đạo (Way of Resonance & Echo) [element]
  133. chan_quake  — Chấn Đạo (Way of Tectonic Shock) [element]
  134. van_cloud   — Vân Đạo (Way of Drifting Clouds) [element]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave9a import SILHOUETTES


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
    # 127. Triều Đạo — Way of Tides (element)
    # ------------------------------------------------------------------
    {
        "id": "trieu",
        "name": "Triều Đạo",
        "title": "Hải Triều Tức Dũng",
        "gloss": "Way of Tides",
        "summary": "Cyclical ebb-and-flow surges, rhythmic qi recovery, and crushing wave releases.",
        "category": "element",
        "accent": "#3A9BDC",
        "req": {"elements": {"thuy": 30}},
        "silhouette": "sil_trieu",
        "road_name": "Triều Tín Lộ",
        "road_spec": [("linh_luc_regen_pct", [], 2.0)],
        "start_name": "Ngộ Triều (First Glimpse of Tides)",
        "theme_stats": [
            "linh_luc_regen_pct", "linh_luc_pct", "attack_pct", "defense_pct",
            "cast_ward_duration_pct", "ward_efficiency_pct", "healing_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "thoai_trieu", "name": "Thoái Triều", "gloss": "Ebbing Tide",
                "small_name": "Thoái Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Hồi Lưu (Returning Current)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Triều Tĩnh (Still Tide)", [("defense_pct", [], 2.5)]),
                    ("Thủy Tức (Tidal Breath)", [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thoái Triều Dưỡng Khí (Ebb Recovery)", "Ebb Recovery", "major",
                             "Every 4 s, restore 6% max qi and gain 1 Ebb stack (up to 3)."),
                "minors": [
                    eff("Dòng Chảy Ngược (Receding Current)", "Receding Current", "minor", "+10% qi regeneration."),
                    eff("Hộ Tráo Ngầm (Undertow Guard)", "Undertow Guard", "minor", "+8% ward efficiency."),
                ],
            },
            {
                "id": "hung_trieu", "name": "Hưng Triều", "gloss": "Rising Tide",
                "small_name": "Hưng Khí", "small": [("linh_luc_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Triều Khởi (Rising Swell)", [("linh_luc_pct", [], 2.5)]),
                    ("Sóng Đẩy (Surging Push)", [("attack_pct", [], 2.5)]),
                    ("Hải Uyên (Deep Reservoir)", [("linh_luc_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Triều Dũng Kinh Đào (Rising Surge)", "Rising Surge", "major",
                             "When you fire an art while above 60% qi, deal +16% more damage and apply 1 Drowned stack for 4 s."),
                "minors": [
                    eff("Ngọn Sóng Cao (Swelling Crest)", "Swelling Crest", "minor", "+12% max qi."),
                    eff("Thế Nước Mạnh (Tidal Momentum)", "Tidal Momentum", "minor", "+8% attack."),
                ],
            },
            {
                "id": "cuong_lan", "name": "Cuồng Lan", "gloss": "Crushing Wave",
                "small_name": "Lan Khí", "small": [("attack_pct", [], 1.5), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Đập Bờ (Breaker Impact)", [("attack_pct", [], 2.5)]),
                    ("Sóng Cuộn (Rolling Foam)", [("status_duration_pct", [], 2.5)]),
                    ("Băng Lãng (Crashing Billow)", [("attack_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Lan Phá Ngạn (Crushing Wave Release)", "Crushing Wave Release", "major",
                             "Every 3rd art consumes all Ebb stacks to deal +14% more damage per stack and grant a 8% max health shield for 4 s."),
                "minors": [
                    eff("Bọt Sóng Vỡ (Foam Breaker)", "Foam Breaker", "minor", "Your crits apply 1 Drowned stack for 3 s (once per 1.5 s)."),
                    eff("Triều Dâng Lâu (Heavy Swell)", "Heavy Swell", "minor", "+12% status duration."),
                ],
            },
            {
                "id": "thuy_tin", "name": "Thủy Tín", "gloss": "Tidal Rhythm",
                "small_name": "Tín Khí", "small": [("cast_ward_duration_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.0)],
                "notables": [
                    ("Nhịp Triều (Tidal Cadence)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Nguyệt Triều (Moon-Pulled Flow)", [("linh_luc_regen_pct", [], 2.0), ("healing_pct", [], 1.0)]),
                    ("Triều Định (Steady Cycle)", [("cast_ward_duration_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Triều Tín Tuần Hoàn (Rhythmic Tide-Clock)", "Rhythmic Tide-Clock", "major",
                             "Every 6 s, gain +12% art speed and +10% healing for 3 s."),
                "minors": [
                    eff("Ánh Trăng Dẫn Sóng (Moonlit Pull)", "Moonlit Pull", "minor", "+12% cast ward duration."),
                    eff("Gió Biển Dẫn Đường (Salt-Misted Shore)", "Salt-Misted Shore", "minor", "When traveling across coastal or river regions, move 10% faster."),
                ],
            },
            {
                "id": "hai_uyen", "name": "Hải Uyên", "gloss": "Abyssal Depth",
                "small_name": "Uyên Khí", "small": [("ward_efficiency_pct", [], 1.5), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Thâm Hải (Deep Trench)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Thủy Nhuận (Nourishing Tide)", [("healing_pct", [], 2.5)]),
                    ("Tĩnh Hải (Abyssal Calm)", [("defense_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Thâm Uyên Tụ Thủy (Tidal Abyssal Reservoir)", "Tidal Abyssal Reservoir", "major",
                             "While below 40% qi, gain +25% qi regeneration and +15% damage dampening."),
                "minors": [
                    eff("Tâm Tĩnh Như Biển (Deep-Sea Calm)", "Deep-Sea Calm", "minor", "+10% healing."),
                    eff("Tráo Muối Biển (Brine Ward)", "Brine Ward", "minor", "+10% defense while shielded."),
                ],
            },
        ],
        "capstones": [
            cap("thoai_trieu", "Triều Tịch Vô Cùng (Infinite Ebb and Flow)", "Infinite Ebb and Flow", "keystone",
                "Whenever you rise above 70% qi, gain a 12% max health shield and +10% more damage for 3 s (once per 5 s).",
                "Cannot benefit from immovable stance effects"),
            cap("cuong_lan", "Vạn Trượng Hải Tiêu (Ten-Thousand-Fathom Tidal Bore)", "Ten-Thousand-Fathom Tidal Bore", "keystone",
                "Arts fired at 3 Ebb stacks deal +35% more damage and apply 2 Drowned stacks.",
                "Art qi cost is increased by 15%"),
            cap("thuy_tin", "Nguyệt Dẫn Hải Tâm (Moon-Pulled Sea Heart)", "Moon-Pulled Sea Heart", "keystone",
                "While above 60% qi, gain +20% art speed and Drowned ticks heal you for 25% of tick damage.",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 128. Từ Đạo — Way of Magnetism (element)
    # ------------------------------------------------------------------
    {
        "id": "tu_magnet",
        "name": "Từ Đạo",
        "title": "Cực Từ Nhiếp Khí",
        "gloss": "Way of Magnetism",
        "summary": "Polarized pull and repel charges, artifact interference, and magnetic ward bypass.",
        "category": "element",
        "accent": "#8AA8C7",
        "req": {"elements": {"kim": 30}},
        "silhouette": "sil_tu_magnet",
        "road_name": "Lưỡng Cực Lộ",
        "road_spec": [("artifact_power_pct", [], 2.0)],
        "start_name": "Ngộ Từ (First Glimpse of Magnetism)",
        "theme_stats": [
            "artifact_power_pct", "artifact_attack_pct", "artifact_defense_pct", "pierce_pct",
            "resist_pen_pct", "accuracy_pct", "block_rating", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "am_cuc", "name": "Âm Cực", "gloss": "South Pole Pull",
                "small_name": "Dẫn Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Thiết Sa Định Điểm (Iron-Filing Lock)", [("accuracy_pct", [], 2.5)]),
                    ("Từ Lực Xuyên Thấu (Magnetic Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Nhiếp Hồn Dẫn (Pole Traction)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Âm Cực Nhiếp Dẫn (Magnetic Pull)", "Magnetic Pull", "major",
                             "Your hits apply 1 Snared stack for 3 s (once per 1.5 s) and gain +10% accuracy against snared foes."),
                "minors": [
                    eff("Định Vị Thiết Sa (Iron-Filing Aim)", "Iron-Filing Aim", "minor", "+12% accuracy."),
                    eff("Lực Hút Từ Thạch (Lodestone Drag)", "Lodestone Drag", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "duong_cuc", "name": "Dương Cực", "gloss": "North Pole Repel",
                "small_name": "Kháng Khí", "small": [("block_rating", [], 1.5), ("artifact_defense_pct", [], 1.0)],
                "notables": [
                    ("Cực Đẩy Hộ Thân (Repel Ward)", [("artifact_defense_pct", [], 2.5)]),
                    ("Từ Thuẫn Chấn Khí (Flux Block)", [("block_rating", [], 2.5)]),
                    ("Nghịch Từ Giáp (Reverse Polarity Plate)", [("block_rating", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Dương Cực Phản Xung (Repulsive Field)", "Repulsive Field", "major",
                             "When hit, deal 25% return damage and gain +10% block rating for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Hộ Tráo Lưỡng Cực (Polarity Ward)", "Polarity Ward", "minor", "+10% artifact defense."),
                    eff("Từ Lưu Đẩy Lệch (Deflecting Flux)", "Deflecting Flux", "minor", "+8% block rating."),
                ],
            },
            {
                "id": "nhiep_khi", "name": "Nhiếp Khí", "gloss": "Artifact Interference",
                "small_name": "Nhiếp Khí", "small": [("artifact_power_pct", [], 1.5), ("artifact_attack_pct", [], 1.0)],
                "notables": [
                    ("Khí Mạch Cảm Ứng (Artifact Resonance)", [("artifact_power_pct", [], 2.5)]),
                    ("Phá Khí Phong Mang (Disruptive Edge)", [("artifact_attack_pct", [], 2.5)]),
                    ("Từ Kim Hợp Nhất (Magnetized Armament)", [("artifact_power_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nhiếp Khí Đoạt Bảo (Artifact Interference)", "Artifact Interference", "major",
                             "Hits against shielded foes strip 1 buff stack and apply 1 Leaking Ward stack for 4 s (once per 3 s)."),
                "minors": [
                    eff("Mũi Khí Nhiễm Từ (Magnetized Edge)", "Magnetized Edge", "minor", "+10% artifact attack."),
                    eff("Hạch Tâm Cộng Hưởng (Resonant Core)", "Resonant Core", "minor", "+8% artifact power."),
                ],
            },
            {
                "id": "tu_truong", "name": "Từ Trường", "gloss": "Magnetic Field",
                "small_name": "Trường Khí", "small": [("resist_pen_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Xuyên Kháng Từ Vực (Flux Penetration)", [("resist_pen_pct", [], 2.5)]),
                    ("Định Hướng La Bàn (Compass Alignment)", [("status_resist_pct", [], 2.5)]),
                    ("Lưỡng Cực Giao Thoa (Bipolar Crossover)", [("resist_pen_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Lưỡng Cực Hoán Chuyển (Polarized Shift)", "Polarized Shift", "major",
                             "Every 5 s, toggle Polarity: Pull grants +18% ward bypass; Repel grants +15% damage dampening."),
                "minors": [
                    eff("Từ Lưu Xuyên Thấu (Flux Pierce)", "Flux Pierce", "minor", "+10% resistance penetration."),
                    eff("La Bàn Luyện Khí (Compass Sense)", "Compass Sense", "minor", "During refining, sense metallic impurities (+10% refining success)."),
                ],
            },
            {
                "id": "huyen_thiet", "name": "Huyền Thiết", "gloss": "Lodestone Iron",
                "small_name": "Thiết Khí", "small": [("artifact_power_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Từ Thạch Trọng Giáp (Lodestone Armor)", [("artifact_defense_pct", [], 2.5)]),
                    ("Bất Động Thiết Căn (Grounded Iron)", [("status_resist_pct", [], 2.5)]),
                    ("Huyền Thiết Chấn Phong (Heavy Iron Edge)", [("artifact_attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Thiết Định Cực (Lodestone Anchor)", "Lodestone Anchor", "major",
                             "While shielded, gain +15% status resistance and +12% armor penetration."),
                "minors": [
                    eff("Thiết Cốt Ngưng Từ (Tempered Magnetite)", "Tempered Magnetite", "minor", "+8% artifact power."),
                    eff("Cực Địa Vững Bền (Grounded Pole)", "Grounded Pole", "minor", "+10% status resistance."),
                ],
            },
        ],
        "capstones": [
            cap("nhiep_khi", "Lưỡng Cực Đoạt Khí (Dual-Pole Disarm)", "Dual-Pole Disarm", "keystone",
                "On crit, apply Exposed for 3 s (once per 2 s); deal +22% more damage to foes with Snared or Leaking Ward.",
                "Your evade rating is reduced by 20%"),
            cap("tu_truong", "Toái La Từ Vực (Shattered Compass Field)", "Shattered Compass Field", "keystone",
                "Your attacks gain +30% ward bypass and +15% pierce against shielded foes.",
                "Your own ward efficiency is reduced by 15%"),
            cap("am_cuc", "Thiết Tinh Tụ Cực (Iron-Star Singularity)", "Iron-Star Singularity", "keystone",
                "Every 4 hits, unleash a magnetic pulse applying 1 Snared and 1 Sundered stack and restoring 4% max qi.",
                "Art speed is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 129. Lưu Sa Đạo — Way of Shifting Sands (element)
    # ------------------------------------------------------------------
    {
        "id": "luu_sa",
        "name": "Lưu Sa Đạo",
        "title": "Hoàng Sa Trầm Luân",
        "gloss": "Way of Shifting Sands",
        "summary": "Sinking quicksand attrition with weighed and snared stacks, blinding grit, and burial shield-drain.",
        "category": "element",
        "accent": "#D9A75A",
        "req": {"elements": {"tho": 30}},
        "silhouette": "sil_luu_sa",
        "road_name": "Sa Lậu Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Ngộ Lưu Sa (First Glimpse of Shifting Sands)",
        "theme_stats": [
            "status_duration_pct", "stack_duration_pct", "defense_pct", "khi_huyet_pct",
            "resist_pct", "pierce_pct", "evade_pct", "healing_taken_pct",
        ],
        "facets": [
            {
                "id": "sa_lau", "name": "Sa Lậu", "gloss": "Quicksand Vortex",
                "small_name": "Trầm Khí", "small": [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.0)],
                "notables": [
                    ("Hố Cát Sâu (Deepening Pit)", [("status_duration_pct", [], 2.5)]),
                    ("Cát Lún Khó Thoát (Grain Bind)", [("stack_duration_pct", [], 2.5)]),
                    ("Xoáy Cát Cuốn Chân (Vortex Drag)", [("status_duration_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Lưu Sa Trầm Hãm (Sinking Quicksand)", "Sinking Quicksand", "major",
                             "Your hits apply 1 Weighed stack for 4 s (once per 1.5 s); if the foe already has 3+ Weighed stacks, also apply 1 Snared stack."),
                "minors": [
                    eff("Đáy Cát Sâu Thẳm (Abyssal Sandpit)", "Abyssal Sandpit", "minor", "+12% status duration."),
                    eff("Hạt Cát Bám Dai (Clinging Grit)", "Clinging Grit", "minor", "+10% stack duration."),
                ],
            },
            {
                "id": "phong_sa", "name": "Phong Sa", "gloss": "Blinding Sandstorm",
                "small_name": "Sa Khí", "small": [("evade_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Màn Cát Mù (Sirocco Veil)", [("evade_pct", [], 2.5)]),
                    ("Cát Bay Mài Giáp (Abrasive Wind)", [("pierce_pct", [], 2.5)]),
                    ("Bão Cát Ẩn Hình (Dune Mirage)", [("evade_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Hoàng Sa Mê Nhãn (Blind Grit)", "Blind Grit", "major",
                             "Every 3rd hit applies 1 Blinded stack for 3 s and grants +8% evade for 3 s."),
                "minors": [
                    eff("Làn Sương Cát (Sand Veil)", "Sand Veil", "minor", "+6% evade."),
                    eff("Cát Sắc Xé Tráo (Grit Shear)", "Grit Shear", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "mai_thien", "name": "Mai Thiên", "gloss": "Burial Dune",
                "small_name": "Mai Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Đồi Cát Vững (Dune Bulk)", [("khi_huyet_pct", [], 2.5)]),
                    ("Phù Sa Nén Chặt (Packed Silt)", [("defense_pct", [], 2.5)]),
                    ("Cát Vùi Giáp Trụ (Buried Plate)", [("defense_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Hoàng Sa Thực Thuẫn (Burial Shield-Drain)", "Burial Shield-Drain", "major",
                             "Deal +14% more damage against Weighed or Snared foes; breaking a shield heals you for 4% max health."),
                "minors": [
                    eff("Thân Như Cồn Cát (Sand-Dune Body)", "Sand-Dune Body", "minor", "+10% max health."),
                    eff("Đất Cát Dày Đặc (Dense Silt)", "Dense Silt", "minor", "+10% defense."),
                ],
            },
            {
                "id": "tran_ai", "name": "Trần Ai", "gloss": "Dust & Grit",
                "small_name": "Trần Khí", "small": [("resist_pct", [], 1.5), ("healing_taken_pct", [], 1.0)],
                "notables": [
                    ("Bền Bỉ Sa Mạc (Desert Endurance)", [("resist_pct", [], 2.5)]),
                    ("Ốc Đảo Dưỡng Thân (Oasis Rest)", [("healing_taken_pct", [], 2.5)]),
                    ("Trần Thổ Hộ Thể (Dust Shroud)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Sa Trần Khô Kiệt (Earthen Attrition)", "Earthen Attrition", "major",
                             "While the foe is Weighed, deal +15% more damage and apply 1 Withering stack every 4 s."),
                "minors": [
                    eff("Da Dày Chịu Nắng (Sun-Hardened Skin)", "Sun-Hardened Skin", "minor", "+10% resistance."),
                    eff("Lối Mòn Sa Mạc (Dry Oasis)", "Dry Oasis", "minor", "When traveling across desert or ruin regions, move 10% faster."),
                ],
            },
            {
                "id": "hoang_moc", "name": "Hoàng Mạc", "gloss": "Endless Desert",
                "small_name": "Mạc Khí", "small": [("khi_huyet_pct", [], 1.5), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Bộ Pháp Ảo Ảnh (Mirage Step)", [("evade_pct", [], 2.0), ("healing_taken_pct", [], 1.0)]),
                    ("Vỏ Cát Nung Nắng (Sun-Baked Shell)", [("defense_pct", [], 2.5)]),
                    ("Hoang Mạc Vô Tận (Boundless Waste)", [("khi_huyet_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Cát Lún Lệch Bộ (Shifting Footing)", "Shifting Footing", "major",
                             "When you evade an attack, apply 1 Weighed stack and 1 Off-Guard stack to the foe for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Dưỡng Sinh Sa Hải (Desert Vitality)", "Desert Vitality", "minor", "+8% healing taken."),
                    eff("Lớp Cát Dày (Sun-Baked Crust)", "Sun-Baked Crust", "minor", "+10% damage dampening while above 50% health."),
                ],
            },
        ],
        "capstones": [
            cap("sa_lau", "Vô Để Lưu Sa (Bottomless Quicksand Abyss)", "Bottomless Quicksand Abyss", "keystone",
                "Weighed and Snared last 35% longer; foes afflicted with both take +25% more damage from your hits.",
                "Basic attack speed is reduced by 10%"),
            cap("phong_sa", "Táng Thiên Sa Bạo (Sky-Burying Sandstorm)", "Sky-Burying Sandstorm", "keystone",
                "At fight start and every 8 s, apply Blinded for 2 s and Weighed for 4 s to the foe.",
                "Your accuracy is reduced by 8%"),
            cap("mai_thien", "Hoàng Sa Cổ Mộ (Golden Dune Tomb)", "Golden Dune Tomb", "keystone",
                "Gain +25% ward bypass against Weighed foes and gain a 6% max health shield whenever you apply Snared (once per 4 s).",
                "Your max qi is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 130. Vẫn Tinh Đạo — Way of Fallen Stars (element)
    # ------------------------------------------------------------------
    {
        "id": "van_tinh",
        "name": "Vẫn Tinh Đạo",
        "title": "Tinh Vẫn Thiên Giáng",
        "gloss": "Way of Fallen Stars",
        "summary": "Delayed countdown meteor impacts, crater shockwaves, and burning astral iron.",
        "category": "element",
        "accent": "#9B7EDE",
        "req": {},
        "silhouette": "sil_van_tinh",
        "road_name": "Vẫn Tinh Lộ",
        "road_spec": [("crit_damage_pct", [], 2.0)],
        "start_name": "Ngộ Vẫn Tinh (First Glimpse of Fallen Stars)",
        "theme_stats": [
            "crit_damage_pct", "crit_chance_pct", "attack_pct", "art_speed_pct",
            "pierce_pct", "resist_pen_pct", "element_affinity_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "tinh_van", "name": "Tinh Vẫn", "gloss": "Starfall Countdown",
                "small_name": "Vẫn Khí", "small": [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Quỹ Đạo Rơi (Falling Trajectory)", [("attack_pct", [], 2.5)]),
                    ("Lực Hút Thiên Thể (Orbital Pull)", [("art_speed_pct", [], 2.5)]),
                    ("Tinh Hạch Giáng Thế (Starfall Descent)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Vẫn Đếm Nhịp (Meteor Countdown)", "Meteor Countdown", "major",
                             "Every 6 s, call down a delayed astral impact (free hit) and apply 1 Exposed stack for 3 s."),
                "minors": [
                    eff("Đà Rơi Thiên Thạch (Meteor Momentum)", "Meteor Momentum", "minor", "+10% attack."),
                    eff("Dẫn Tinh Nhanh (Swift Star-Call)", "Swift Star-Call", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "thien_hoa", "name": "Thiên Hỏa", "gloss": "Burning Astral Iron",
                "small_name": "Hỏa Khí", "small": [("crit_damage_pct", [], 1.5), ("element_affinity_pct", [], 1.0)],
                "notables": [
                    ("Ánh Lửa Thiên Thiết (Meteoritic Glow)", [("crit_damage_pct", [], 2.5)]),
                    ("Tinh Hỏa Tương Thông (Starfire Affinity)", [("element_affinity_pct", [], 2.5)]),
                    ("Hạch Nhiệt Bạo Kích (Thermal Impact)", [("crit_damage_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Thiết Thiêu Đốt (Astral Iron Scorch)", "Astral Iron Scorch", "major",
                             "Your crits apply 1 Heat Haze stack for 4 s (once per 1.5 s) and deal +18% crit damage against Exposed foes."),
                "minors": [
                    eff("Tinh Quang Chói Lòa (Blazing Starlight)", "Blazing Starlight", "minor", "+12% critical damage."),
                    eff("Hòa Hợp Tinh Hỏa (Astral Resonance)", "Astral Resonance", "minor", "+8% element affinity."),
                ],
            },
            {
                "id": "chan_khang", "name": "Chấn Khang", "gloss": "Crater Shock",
                "small_name": "Khang Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Chấn Nứt Bề Mặt (Impact Fracture)", [("pierce_pct", [], 2.5)]),
                    ("Dung Nham Tinh Hạch (Molten Core)", [("resist_pen_pct", [], 2.5)]),
                    ("Phá Khanh Xuyên Thấu (Crater Breach)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Khanh Chấn Sóng (Crater Shockwave)", "Crater Shockwave", "major",
                             "When you fire an art, apply 1 Off-Guard and 1 Sundered stack for 3 s (once per 3 s)."),
                "minors": [
                    eff("Mảnh Vỡ Thiên Thạch (Meteor Shards)", "Meteor Shards", "minor", "+10% pierce."),
                    eff("Xuyên Kháng Tinh Lực (Astral Penetration)", "Astral Penetration", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "tinh_tu", "name": "Tinh Tú", "gloss": "Starlight Omen",
                "small_name": "Tú Khí", "small": [("crit_chance_pct", [], 1.5), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Tia Sáng Thiên Tinh (Celestial Spark)", [("crit_chance_pct", [], 2.5)]),
                    ("Thần Thức Quan Tinh (Star-Gazer Sense)", [("than_thuc_pct", [], 2.5)]),
                    ("Dấu Hiệu Sao Rơi (Falling Omen)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Mục Đoạt Phá (Astral Sight)", "Astral Sight", "major",
                             "Gain +10% critical chance and +12% accuracy against Exposed or Off-Guard foes."),
                "minors": [
                    eff("Tia Tinh Quang (Starlight Spark)", "Starlight Spark", "minor", "+6% critical chance."),
                    eff("Ngắm Sao Luyện Khí (Night Sky Gazing)", "Night Sky Gazing", "minor", "During refining, astral alignment grants +8% refining grade chance."),
                ],
            },
            {
                "id": "thien_thach", "name": "Thiên Thạch", "gloss": "Meteorite Mass",
                "small_name": "Thạch Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Khối Thiên Thiết (Iron Meteor)", [("attack_pct", [], 2.5)]),
                    ("Thế Rơi Cực Đại (Terminal Drop)", [("crit_damage_pct", [], 2.5)]),
                    ("Trọng Lực Tinh Cầu (Planetary Mass)", [("pierce_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Cực Tốc Thiên Giáng (Terminal Velocity)", "Terminal Velocity", "major",
                             "When you fire an art, deal +18% more damage and accelerate your next art cooldown by 0.75 s."),
                "minors": [
                    eff("Thiên Thiết Nặng Nề (Heavy Astral Iron)", "Heavy Astral Iron", "minor", "+8% basic attack power."),
                    eff("Vững Tâm Đón Sao (Sky-Fallen Poise)", "Sky-Fallen Poise", "minor", "+10% critical damage."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_van", "Song Tinh Vẫn Lạc (Twin-Star Cataclysm)", "Twin-Star Cataclysm", "keystone",
                "Meteor Countdown strikes twice in rapid succession, and the impact ignores block.",
                "Your basic attacks deal 15% less damage"),
            cap("thien_hoa", "Tinh Hạch Phần Thiên (Incandescent Astral Core)", "Incandescent Astral Core", "keystone",
                "Your crits apply 2 Heat Haze stacks and deal +25% more critical damage.",
                "Your evade rating is reduced by 15%"),
            cap("chan_khang", "Toái Thiên Tinh Khanh (Heaven-Shattering Crater)", "Heaven-Shattering Crater", "keystone",
                "Deal +25% more damage to shielded foes and gain +25% ward bypass.",
                "Art qi cost is increased by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 131. Cầu Vồng Đạo — Way of the Sevenfold Prism (element)
    # ------------------------------------------------------------------
    {
        "id": "cau_vong",
        "name": "Cầu Vồng Đạo",
        "title": "Thất Sắc Chiết Quang",
        "gloss": "Way of the Sevenfold Prism",
        "summary": "Refracting multi-element streaks, element affinity scaling, and prismatic buff stacking.",
        "category": "element",
        "accent": "#E87EA1",
        "req": {},
        "silhouette": "sil_cau_vong",
        "road_name": "Thất Thải Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Cầu Vồng (First Glimpse of the Sevenfold Prism)",
        "theme_stats": [
            "element_affinity_pct", "stack_effect_pct", "stack_duration_pct", "art_speed_pct",
            "crit_chance_pct", "resist_pct", "status_resist_pct", "co_duyen_pct",
        ],
        "facets": [
            {
                "id": "that_sac", "name": "Thất Sắc", "gloss": "Sevenfold Hue",
                "small_name": "Sắc Khí", "small": [("element_affinity_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Lưỡi Quang Phổ (Spectrum Edge)", [("element_affinity_pct", [], 2.5)]),
                    ("Tia Sáng Nhanh (Swift Beam)", [("art_speed_pct", [], 2.5)]),
                    ("Thất Thải Giao Huy (Prism Radiance)", [("element_affinity_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thất Sắc Chiết Ảnh (Sevenfold Refraction)", "Sevenfold Refraction", "major",
                             "Each art fired grants 1 Prism stack (cap 7); each stack grants +3% more damage."),
                "minors": [
                    eff("Cạnh Lăng Kính (Prism Edge)", "Prism Edge", "minor", "+10% element affinity."),
                    eff("Chùm Sáng Xuyên (Light Beam)", "Light Beam", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "chiet_quang", "name": "Chiết Quang", "gloss": "Prism Splitting",
                "small_name": "Chiết Khí", "small": [("crit_chance_pct", [], 1.5), ("stack_effect_pct", [], 1.0)],
                "notables": [
                    ("Tia Lóe Chiết Quang (Refracted Glint)", [("crit_chance_pct", [], 2.5)]),
                    ("Ánh Sáng Chồng Lớp (Layered Sheen)", [("stack_effect_pct", [], 2.5)]),
                    ("Quang Ảnh Phân Thân (Split Spectrum)", [("crit_chance_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Thất Thải Liên Hoàn (Prismatic Streak)", "Prismatic Streak", "major",
                             "Every 3rd hit grants 1 fire or wind elemental buff stack for 4 s."),
                "minors": [
                    eff("Ánh Lóe Sắc Bén (Sharp Glint)", "Sharp Glint", "minor", "+6% critical chance."),
                    eff("Lớp Sắc Tăng Cường (Enhanced Sheen)", "Enhanced Sheen", "minor", "+10% stack effect."),
                ],
            },
            {
                "id": "ngu_hanh_giao", "name": "Ngũ Hành Giao", "gloss": "Five-Element Convergence",
                "small_name": "Giao Khí", "small": [("stack_duration_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Cầu Vồng Lưu Lại (Lingering Rainbow)", [("stack_duration_pct", [], 2.5)]),
                    ("Quang Phổ Cân Bằng (Balanced Spectrum)", [("resist_pct", [], 2.5)]),
                    ("Ngũ Khí Tương Sinh (Elemental Harmony)", [("stack_duration_pct", [], 1.5), ("stack_effect_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Khí Cộng Minh (Rainbow Harmonic Convergence)", "Rainbow Harmonic Convergence", "major",
                             "While you have active buffs, gain +12% resistance and +12% art speed."),
                "minors": [
                    eff("Sắc Cầu Vồng Bền (Enduring Rainbow)", "Enduring Rainbow", "minor", "+12% stack duration."),
                    eff("Hộ Thân Ngũ Sắc (Five-Hue Guard)", "Five-Hue Guard", "minor", "+10% resistance."),
                ],
            },
            {
                "id": "thien_quang", "name": "Thiên Quang", "gloss": "Sky Radiance",
                "small_name": "Quang Khí", "small": [("status_resist_pct", [], 1.5), ("co_duyen_pct", [], 1.0)],
                "notables": [
                    ("Lăng Kính Trong Trẻo (Clear Prism)", [("status_resist_pct", [], 2.5)]),
                    ("Vầng Sáng Cát Tường (Auspicious Halo)", [("co_duyen_pct", [], 2.5)]),
                    ("Thiên Quang Chiếu Rọi (Sky Illumination)", [("status_resist_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Quang Tịnh Hóa (Radiant Cleanse)", "Radiant Cleanse", "major",
                             "When you gain a buff, cleanse 1 debuff stack (once per 3 s)."),
                "minors": [
                    eff("Tâm Kính Sáng Trong (Lucid Prism)", "Lucid Prism", "minor", "+10% status resistance."),
                    eff("Cầu Vồng Sau Mưa (After-Rain Omen)", "After-Rain Omen", "minor", "After rain or rainbow weather, gain +10% serendipity in world discovery."),
                ],
            },
            {
                "id": "huyen_thai", "name": "Huyền Thải", "gloss": "Iridescent Aura",
                "small_name": "Thải Khí", "small": [("element_affinity_pct", [], 1.5), ("stack_effect_pct", [], 1.0)],
                "notables": [
                    ("Ánh Sắc Huyền Ảo (Chromatic Sheen)", [("element_affinity_pct", [], 2.5)]),
                    ("Tụ Quang Lăng Kính (Prism Focus)", [("art_speed_pct", [], 2.5)]),
                    ("Hào Quang Đa Sắc (Iridescent Guard)", [("stack_effect_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Chiết Quang Công Nhược (Convert Least Resisted)", "Convert Least Resisted", "major",
                             "Your hits convert toward the target's least resisted element and gain +10% resistance penetration."),
                "minors": [
                    eff("Lớp Sắc Bảo Hộ (Chromatic Ward)", "Chromatic Ward", "minor", "+10% stack effect."),
                    eff("Quang Mạch Thông Suốt (Radiant Flow)", "Radiant Flow", "minor", "+8% art speed."),
                ],
            },
        ],
        "capstones": [
            cap("that_sac", "Thất Sắc Đạo Quang (Seven-Hue Crown)", "Seven-Hue Crown", "keystone",
                "At 7 Prism stacks, consume 4 stacks to unleash a free prismatic hit and gain +25% critical chance for 3 s.",
                "Your max health is reduced by 10%"),
            cap("chiet_quang", "Chiết Quang Vô Tận (Refracted Infinity)", "Refracted Infinity", "keystone",
                "All your status and buff stacks last 35% longer, and while buffed you deal +20% more damage.",
                "Basic attack power is reduced by 15%"),
            cap("ngu_hanh_giao", "Vô Sắc Quy Nhất (Achromatic Purity)", "Achromatic Purity", "keystone",
                "Convert elemental hits to the target's least resisted element and gain +20% status resistance.",
                "Critical damage is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 132. Thanh Âm Đạo — Way of Resonance & Echo (element)
    # ------------------------------------------------------------------
    {
        "id": "thanh_am",
        "name": "Thanh Âm Đạo",
        "title": "Dư Âm Nhiễu Lương",
        "gloss": "Way of Resonance & Echo",
        "summary": "Sonic waves that bypass block, delayed echoing secondary hits, and time-slowing chimes.",
        "category": "element",
        "accent": "#6EE7B7",
        "req": {},
        "silhouette": "sil_thanh_am",
        "road_name": "Dư Âm Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Thanh Âm (First Glimpse of Resonance)",
        "theme_stats": [
            "art_speed_pct", "pierce_pct", "resist_pen_pct", "than_thuc_pct",
            "timer_resist_pct", "status_duration_pct", "accuracy_pct", "basic_speed_pct",
        ],
        "facets": [
            {
                "id": "du_am", "name": "Dư Âm", "gloss": "Lingering Echo",
                "small_name": "Âm Khí", "small": [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Âm Vực Cộng Hưởng (Resonant Pitch)", [("art_speed_pct", [], 2.5)]),
                    ("Chính Âm Vô Sai (True Tone)", [("accuracy_pct", [], 2.5)]),
                    ("Thanh Sóng Nhanh (Sonic Cadence)", [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Dư Âm Điệp Kích (Echoing Strike)", "Echoing Strike", "major",
                             "When you fire an art, loose a secondary Echo hit (once per 3 s)."),
                "minors": [
                    eff("Điệu Nhạc Gấp (Quick Pitch)", "Quick Pitch", "minor", "+10% art speed."),
                    eff("Âm Chuẩn Xác (True Pitch)", "True Pitch", "minor", "+12% accuracy."),
                ],
            },
            {
                "id": "xuyen_thinh", "name": "Xuyên Thính", "gloss": "Block-Bypassing Wave",
                "small_name": "Thính Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Mũi Âm Rung Động (Vibrating Edge)", [("pierce_pct", [], 2.5)]),
                    ("Chuông Rỗng Xuyên Tâm (Hollow Bell)", [("resist_pen_pct", [], 2.5)]),
                    ("Sóng Âm Xuyên Giáp (Sonic Piercing)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Ba Xuyên Thuẫn (Sonic Bypass)", "Sonic Bypass", "major",
                             "Your hits gain +15% ward bypass and +15% armor penetration."),
                "minors": [
                    eff("Âm Ba Chấn Giáp (Resonant Edge)", "Resonant Edge", "minor", "+10% pierce."),
                    eff("Vang Vọng Nội Tâm (Inner Echo)", "Inner Echo", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "chung_dinh", "name": "Chung Định", "gloss": "Time-Slowing Chime",
                "small_name": "Chung Khí", "small": [("status_duration_pct", [], 1.5), ("timer_resist_pct", [], 1.0)],
                "notables": [
                    ("Nhịp Chuông Định Thần (Steady Metronome)", [("timer_resist_pct", [], 2.5)]),
                    ("Dư Âm Kéo Dài (Drawn-Out Note)", [("status_duration_pct", [], 2.5)]),
                    ("Chung Thanh Trầm Tĩnh (Still Chime)", [("timer_resist_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Định Thời Cổ Chung (Chime of Stillness)", "Chime of Stillness", "major",
                             "Every 4th hit applies 1 Slowed Time stack to the foe for 3 s (once per 2 s)."),
                "minors": [
                    eff("Vững Nhịp Thời Gian (Resonance Steady Tempo)", "Resonance Steady Tempo", "minor", "+12% timer resistance."),
                    eff("Tiếng Ngân Lâu Dài (Sustained Note)", "Sustained Note", "minor", "+10% status duration."),
                ],
            },
            {
                "id": "cong_huong", "name": "Cộng Hưởng", "gloss": "Harmonic Resonance",
                "small_name": "Hưởng Khí", "small": [("than_thuc_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Thanh Tâm Minh Tịnh (Clear Mind Chime)", [("than_thuc_pct", [], 2.5)]),
                    ("Tiết Tấu Nhanh Nhẹn (Quick Cadence)", [("basic_speed_pct", [], 2.5)]),
                    ("Hòa Âm Dẫn Khí (Harmonic Flow)", [("than_thuc_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Đồng Thanh Tương Ứng (Harmonic Feedback)", "Harmonic Feedback", "major",
                             "Hits against foes with Slowed Time or Silence deal +18% more damage and restore 2% max qi (once per 1.5 s)."),
                "minors": [
                    eff("Thần Thức Minh Mẫn (Lucid Chime)", "Lucid Chime", "minor", "+10% soul sense."),
                    eff("Nhịp Đánh Nhanh (Rapid Cadence)", "Rapid Cadence", "minor", "+8% basic attack speed."),
                ],
            },
            {
                "id": "vo_thanh", "name": "Vô Thanh", "gloss": "Silent Vibration",
                "small_name": "Tĩnh Khí", "small": [("pierce_pct", [], 1.5), ("than_thuc_pct", [], 1.0)],
                "notables": [
                    ("Âm Ngầm Chấn Phế (Infrasonic Pulse)", [("resist_pen_pct", [], 2.5)]),
                    ("Tĩnh Mịch Vô Thanh (Soundless Step)", [("accuracy_pct", [], 2.5)]),
                    ("Chuông Hộ Thần Hồn (Bell-Cast Soul)", [("than_thuc_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thứ Âm Vô Hình (Infrasonic Tremor)", "Infrasonic Tremor", "major",
                             "Your crits apply 1 Silence stack for 2 s (once per 4 s)."),
                "minors": [
                    eff("Bước Chân Không Tiếng (Muted Footstep)", "Muted Footstep", "minor", "+8% basic attack speed."),
                    eff("Thanh Tâm Hộ Kính (Bell-Cast Ward)", "Bell-Cast Ward", "minor", "During seclusion, clear chimes calm heart demons (+10% timer resistance)."),
                ],
            },
        ],
        "capstones": [
            cap("du_am", "Tam Điệp Dư Âm (Three-Fold Lingering Echo)", "Three-Fold Lingering Echo", "keystone",
                "Echoing Strike fires a second extra Echo hit and cannot be blocked.",
                "Your direct hit damage is reduced by 12%"),
            cap("xuyen_thinh", "Thiên Chung Phá Giáp (Heaven-Bell Shatters Defense)", "Heaven-Bell Shatters Defense", "keystone",
                "All your attacks ignore block completely and gain +20% armor penetration.",
                "Your block rating is set to 0"),
            cap("chung_dinh", "Vĩnh Kiếp Hồng Chung (Eternal Bronze Chime)", "Eternal Bronze Chime", "keystone",
                "Each art fired delays the foe's next art cooldown by 0.5 s and grants +15% art speed for 3 s.",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 133. Chấn Đạo — Way of Tectonic Shock (element)
    # ------------------------------------------------------------------
    {
        "id": "chan_quake",
        "name": "Chấn Đạo",
        "title": "Địa Mạch Kinh Lôi",
        "gloss": "Way of Tectonic Shock",
        "summary": "Seismic pulses inflicting off-guard and pressed, shattering enemy ground stances.",
        "category": "element",
        "accent": "#B4693E",
        "req": {"elements": {"tho": 30}},
        "silhouette": "sil_chan_quake",
        "road_name": "Địa Chấn Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Chấn (First Glimpse of Tectonic Shock)",
        "theme_stats": [
            "attack_pct", "pierce_pct", "khi_huyet_pct", "defense_pct",
            "block_rating", "crit_damage_pct", "resist_pen_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "dia_mach", "name": "Địa Mạch", "gloss": "Fault-Line Pulse",
                "small_name": "Mạch Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Đứt Gãy Sâu (Deep Fault)", [("attack_pct", [], 2.5)]),
                    ("Lưỡi Đá Xẻ Núi (Rock Cleaver)", [("pierce_pct", [], 2.5)]),
                    ("Chấn Mạch Xung Kích (Fault Surge)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Địa Mạch Chấn Động (Seismic Pulse)", "Seismic Pulse", "major",
                             "Every 4 s, emit a ground tremor that applies 1 Off-Guard stack to the foe for 3 s."),
                "minors": [
                    eff("Khe Nứt Địa Tầng (Deep Faultline)", "Deep Faultline", "minor", "+10% attack."),
                    eff("Phá Thạch Kích (Stone Splitter)", "Stone Splitter", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "ap_bach", "name": "Áp Bách", "gloss": "Crushing Pressure",
                "small_name": "Áp Khí", "small": [("defense_pct", [], 1.5), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Trọng Lực Trấn Áp (Gravity Surge)", [("status_duration_pct", [], 2.5)]),
                    ("Thế Đá Huyền Vũ (Basalt Stance)", [("defense_pct", [], 2.5)]),
                    ("Sơn Áp Trầm Trọng (Mountain Weight)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Địa Áp Trầm Trọng (Tectonic Pressure)", "Tectonic Pressure", "major",
                             "Your crits and art hits apply 1 Pressed stack for 3 s (once per 2 s)."),
                "minors": [
                    eff("Trọng Lực Kéo Dài (Lasting Gravity)", "Lasting Gravity", "minor", "+10% status duration."),
                    eff("Thân Đá Cứng Rắn (Basalt Hide)", "Basalt Hide", "minor", "+10% defense."),
                ],
            },
            {
                "id": "toai_thach", "name": "Toái Thạch", "gloss": "Stance Shatter",
                "small_name": "Toái Khí", "small": [("crit_damage_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Nứt Tầng Đá Gốc (Cracked Bedrock)", [("crit_damage_pct", [], 2.5)]),
                    ("Xuyên Kháng Địa Chấn (Seismic Penetration)", [("resist_pen_pct", [], 2.5)]),
                    ("Phá Thế Lập Địa (Stance Breaker)", [("crit_damage_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Toái Thạch Phá Thế (Shatter Ground Stance)", "Shatter Ground Stance", "major",
                             "Hits against Off-Guard or Pressed foes deal +18% more damage and gain +25% ward bypass."),
                "minors": [
                    eff("Đá Vỡ Sắc Bén (Shattered Stone)", "Shattered Stone", "minor", "+12% critical damage."),
                    eff("Chấn Xuyên Thấu (Tremor Penetration)", "Tremor Penetration", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "son_bang", "name": "Sơn Băng", "gloss": "Mountain Collapse",
                "small_name": "Sơn Khí", "small": [("khi_huyet_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Khối Núi Vững Chắc (Mountain Mass)", [("khi_huyet_pct", [], 2.5)]),
                    ("Khiên Đá Bất Động (Bedrock Shield)", [("block_rating", [], 2.5)]),
                    ("Thế Núi Không Lay (Unshaken Peak)", [("block_rating", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Bàn Thạch Bất Di (Unmovable Bedrock)", "Unmovable Bedrock", "major",
                             "While above 50% health, gain +15% block rating and immunity to knockback/displacement."),
                "minors": [
                    eff("Thân Như Thái Sơn (Mountain Bulk)", "Mountain Bulk", "minor", "+10% max health."),
                    eff("Mạch Khoáng Địa Tầng (Quarry Sense)", "Quarry Sense", "minor", "During refining, sense earth-vein ores (+10% refining success)."),
                ],
            },
            {
                "id": "du_chan", "name": "Dư Chấn", "gloss": "Aftershock",
                "small_name": "Chấn Khí", "small": [("attack_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Vòng Sóng Dư Chấn (Tremor Ring)", [("attack_pct", [], 2.5)]),
                    ("Thiết Căn Bám Đất (Iron-Rooted)", [("block_rating", [], 2.5)]),
                    ("Chấn Kình Phản Kích (Seismic Counter)", [("defense_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Dư Chấn Đập Đất (Aftershock Slam)", "Aftershock Slam", "major",
                             "When you land a crit or break a shield, trigger a free seismic hit and apply 1 Pressed stack (once per 2.5 s)."),
                "minors": [
                    eff("Sóng Rung Chấn (Shock Ring)", "Shock Ring", "minor", "+8% basic attack power."),
                    eff("Chân Đứng Bất Di (Rooted Stance)", "Rooted Stance", "minor", "+10% block rating."),
                ],
            },
        ],
        "capstones": [
            cap("dia_mach", "Đại Địa Liệt Ngân (Continental Rift)", "Continental Rift", "keystone",
                "Seismic Pulse fires every 2.5 s, applying both Off-Guard and Pressed and dealing a free seismic hit.",
                "Your evade rating is reduced by 15%"),
            cap("toai_thach", "Bất Chu Sơn Băng (Shattered Mountain Pillar)", "Shattered Mountain Pillar", "keystone",
                "Foes afflicted with both Off-Guard and Pressed take +30% more damage and your hits ignore block.",
                "Basic attack speed is reduced by 12%"),
            cap("du_chan", "Dư Chấn Bất Tuyệt (Endless Aftershock)", "Endless Aftershock", "keystone",
                "Every art you fire triggers an Aftershock Slam free hit and applies 1 Sundered stack.",
                "Art qi cost is increased by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 134. Vân Đạo — Way of Drifting Clouds (element)
    # ------------------------------------------------------------------
    {
        "id": "van_cloud",
        "name": "Vân Đạo",
        "title": "Bạch Vân Vô Tích",
        "gloss": "Way of Drifting Clouds",
        "summary": "Intangible cloudstep evasion, veiled and fogged shrouds, and effortless travel.",
        "category": "element",
        "accent": "#E2E8F0",
        "req": {"variants": {"phong": 30}},
        "silhouette": "sil_van_cloud",
        "road_name": "Bạch Vân Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Vân (First Glimpse of Drifting Clouds)",
        "theme_stats": [
            "evade_pct", "travel_speed_pct", "escape_pct", "stealth",
            "art_speed_pct", "basic_speed_pct", "cast_ward_duration_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "van_bo", "name": "Vân Bộ", "gloss": "Cloudstep",
                "small_name": "Bộ Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Bộ Chân Nhẹ Tựa Lông (Feather-Light Foot)", [("evade_pct", [], 2.5)]),
                    ("Nhịp Gió Nhẹ (Breeze Pace)", [("basic_speed_pct", [], 2.5)]),
                    ("Vân Ảnh Xoay Mình (Cloud Turn)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vân Bộ Vô Hình (Intangible Cloudstep)", "Intangible Cloudstep", "major",
                             "When you evade an attack, gain +12% art speed and +10% evade for 3 s (once per 2 s)."),
                "minors": [
                    eff("Gót Chân Mây (Cloud Heel)", "Cloud Heel", "minor", "+6% evade."),
                    eff("Gió Thoảng Nhẹ (Gentle Gust)", "Gentle Gust", "minor", "+8% basic attack speed."),
                ],
            },
            {
                "id": "suong_mu", "name": "Sương Mù", "gloss": "Veiled Shroud",
                "small_name": "Sương Khí", "small": [("stealth", [], 1.5), ("cast_ward_duration_pct", [], 1.0)],
                "notables": [
                    ("Áo Choàng Sương Mù (Mist Cloak)", [("stealth", [], 2.5)]),
                    ("Hơi Sương Lưu Lại (Lingering Vapor)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Mây Phủ Thân Hình (Veiled Form)", [("stealth", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Vân Vụ Che Thân (Cloud Shroud)", "Cloud Shroud", "major",
                             "At fight start and every 7 s, gain 1 Veiled stack and apply 1 Fogged stack to the foe for 3 s."),
                "minors": [
                    eff("Màn Sương Ẩn Tích (Hidden Mist)", "Hidden Mist", "minor", "+10% stealth."),
                    eff("Khí Sương Bền Bỉ (Vapor Ward)", "Vapor Ward", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "tieu_dao", "name": "Tiêu Dao", "gloss": "Effortless Travel",
                "small_name": "Dao Khí", "small": [("travel_speed_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Đạp Mây Ngàn Dặm (Cloud-Borne Stride)", [("travel_speed_pct", [], 2.5)]),
                    ("Hóa Sương Thoát Thân (Mist Slip)", [("escape_pct", [], 2.5)]),
                    ("Tiêu Dao Tự Tại (Carefree Drift)", [("travel_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tiêu Dao Thoát Tục (Effortless Escape)", "Effortless Escape", "major",
                             "Gain +20% escape chance and +15% tick evade against damage-over-time effects."),
                "minors": [
                    eff("Cưỡi Mây Vượt Núi (Sky-Striding Cloud)", "Sky-Striding Cloud", "minor", "+12% travel speed."),
                    eff("Lẩn Vào Sương Trắng (White-Mist Retreat)", "White-Mist Retreat", "minor", "+10% escape chance."),
                ],
            },
            {
                "id": "khinh_linh", "name": "Khinh Linh", "gloss": "Light Spirit",
                "small_name": "Linh Khí", "small": [("art_speed_pct", [], 1.5), ("status_resist_pct", [], 1.0)],
                "notables": [
                    ("Trời Quang Mây Tạnh (Clear Sky)", [("status_resist_pct", [], 2.5)]),
                    ("Khí Mây Trôi Nhẹ (Drifting Qi)", [("art_speed_pct", [], 2.5)]),
                    ("Tâm Không Vướng Bụi (Untethered Mind)", [("status_resist_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)]),
                ],
                "major": eff("Khinh Vân Vô Lụy (Untethered Mist)", "Untethered Mist", "major",
                             "While Veiled, gain +15% status resistance and +15% qi regeneration."),
                "minors": [
                    eff("Lòng Trời Thanh Khiết (Serene Sky)", "Serene Sky", "minor", "+10% status resistance."),
                    eff("Mây Trôi Nhẹ Nhàng (Swift Drift)", "Swift Drift", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "hoan_van", "name": "Hoán Vân", "gloss": "Cloud Dispersal",
                "small_name": "Hoán Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Tán Khí Né Đòn (Vapor Dodge)", [("evade_pct", [], 2.5)]),
                    ("Mây Tan Tụ Lại (Reforming Cloud)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Thanh Vân Lưu Chuyển (Flowing Cloud)", [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tán Vân Hóa Vụ (Dispersing Form)", "Dispersing Form", "major",
                             "When hit, gain +15% damage dampening for 2 s and 1 Veiled stack (once per 4 s)."),
                "minors": [
                    eff("Tán Sương Tránh Độc (Vapor Tick-Dodge)", "Vapor Tick-Dodge", "minor", "+10% tick evade."),
                    eff("Tĩnh Khí Trường Đồ (High-Altitude Calm)", "High-Altitude Calm", "minor", "During long journeys, drifting clouds ease travel fatigue (+8% travel speed)."),
                ],
            },
        ],
        "capstones": [
            cap("van_bo", "Thân Tự Phù Vân (Body Like Drifting Cloud)", "Body Like Drifting Cloud", "keystone",
                "Each time you evade an attack, restore 4% max health and 4% max qi (once per 1.5 s).",
                "Your defense is reduced by 20%"),
            cap("suong_mu", "Vạn Lý Vân Hải (Ten-Thousand-Li Cloud Sea)", "Ten-Thousand-Li Cloud Sea", "keystone",
                "At fight start, gain 2 Veiled stacks; while Veiled, deal +25% more damage.",
                "Your block rating is set to 0"),
            cap("tieu_dao", "Cửu Tiêu Đạp Vân (Nine-Heaven Cloud-Treading)", "Nine-Heaven Cloud-Treading", "keystone",
                "Gain +25% travel speed and +20% evade; your arts cost 20% less qi.",
                "Your max health is reduced by 12%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("trieu", "Ten-Thousand-Fathom Tidal Bore"), ("luu_sa", "Golden Dune Tomb")),
    (("tu_magnet", "Dual-Pole Disarm"), ("cau_vong", "Refracted Infinity")),
    (("van_tinh", "Twin-Star Cataclysm"), ("van_cloud", "Body Like Drifting Cloud")),
    (("thanh_am", "Heaven-Bell Shatters Defense"), ("chan_quake", "Shattered Mountain Pillar")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 127. trieu ===
    "Ebb Recovery": _dao_eff(
        "trieu",
        "Every 4 s, restore 6% max qi and gain 1 Ebb stack (up to 3).",
        [
            {"id": "eff:Ebb Recovery", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"gain_qi": {"share": 0.06}}, {"counter": {"id": "trieu_ebb", "add": 1}}]},
        ],
        counters=[{"id": "trieu_ebb", "cap": 3, "growing": True}],
    ),
    "Receding Current": _dao_eff(
        "trieu",
        "+10% qi regeneration.",
        [{"id": "eff:Receding Current", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Undertow Guard": _dao_eff(
        "trieu",
        "+8% ward efficiency.",
        [{"id": "eff:Undertow Guard", "on": "always", "do": [{"mod": {"ward_pct": 8}}]}],
    ),
    "Rising Surge": _dao_eff(
        "trieu",
        "When you fire an art while above 60% qi, deal +16% more damage and apply 1 Drowned stack for 4 s.",
        [
            {"id": "eff:Rising Surge", "on": "art_fired",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}],
             "do": [{"mod": {"dmg_more": 16, "for": 1}},
                    {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Swelling Crest": _dao_eff(
        "trieu",
        "+12% max qi.",
        [{"id": "eff:Swelling Crest", "on": "always", "do": [{"mod": {"L2": 12}}]}],
    ),
    "Tidal Momentum": _dao_eff(
        "trieu",
        "+8% attack.",
        [{"id": "eff:Tidal Momentum", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Crushing Wave Release": _dao_eff(
        "trieu",
        "Every 3rd art consumes all Ebb stacks to deal +14% more damage per stack and grant an 8% max health shield for 4 s.",
        [
            {"id": "eff:Crushing Wave Release cnt", "on": "art_fired",
             "do": [{"counter": {"id": "trieu_art_cnt", "add": 1}}]},
            {"id": "eff:Crushing Wave Release proc", "on": "art_fired",
             "if": [{"read": "own.counter.trieu_art_cnt", "op": ">=", "value": 3}],
             "scale": {"read": "own.counter.trieu_ebb", "per": 1, "cap": 3},
             "do": [{"counter": {"id": "trieu_art_cnt", "set": 0}},
                    {"counter": {"id": "trieu_ebb", "set": 0}},
                    {"mod": {"dmg_more": 14, "for": 1}},
                    {"shield": {"share": 0.08, "for": 4}}]},
        ],
        counters=[{"id": "trieu_art_cnt", "cap": 3}, {"id": "trieu_ebb", "cap": 3, "growing": True}],
    ),
    "Foam Breaker": _dao_eff(
        "trieu",
        "Your crits apply 1 Drowned stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Foam Breaker", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 3}}]}],
    ),
    "Heavy Swell": _dao_eff(
        "trieu",
        "+12% status duration.",
        [{"id": "eff:Heavy Swell", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Rhythmic Tide-Clock": _dao_eff(
        "trieu",
        "Every 6 s, gain +12% art speed and +10% healing for 3 s.",
        [{"id": "eff:Rhythmic Tide-Clock", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"mod": {"art_speed": 12, "healing": 10, "for": 3}}]}],
    ),
    "Moonlit Pull": _dao_eff(
        "trieu",
        "+12% cast ward duration.",
        [{"id": "eff:Moonlit Pull", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Salt-Misted Shore": _world_eff(
        "trieu",
        "When traveling across coastal or river regions, move 10% faster.",
        "travel",
    ),
    "Tidal Abyssal Reservoir": _dao_eff(
        "trieu",
        "While below 40% qi, gain +25% qi regeneration and +15% damage dampening.",
        [{"id": "eff:Tidal Abyssal Reservoir", "on": "always",
          "if": [{"read": "own.qi_share", "op": "<=", "value": 0.4}],
          "do": [{"mod": {"regen": 25, "dampen_taken": 15}}]}],
    ),
    "Deep-Sea Calm": _dao_eff(
        "trieu",
        "+10% healing.",
        [{"id": "eff:Deep-Sea Calm", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Brine Ward": _dao_eff(
        "trieu",
        "+10% defense while shielded.",
        [{"id": "eff:Brine Ward", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"L4": 10}}]}],
    ),
    "Infinite Ebb and Flow": _dao_eff(
        "trieu",
        "Whenever you rise above 70% qi, gain a 12% max health shield and +10% more damage for 3 s (once per 5 s).",
        [{"id": "eff:Infinite Ebb and Flow", "on": "pulse", "limit": {"cooldown": 5.0},
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.7}],
          "do": [{"shield": {"share": 0.12, "for": 3}}, {"mod": {"dmg_more": 10, "for": 3}}]}],
    ),
    "Ten-Thousand-Fathom Tidal Bore": _dao_eff(
        "trieu",
        "Arts fired at 3 Ebb stacks deal +35% more damage and apply 2 Drowned stacks.",
        [
            {"id": "eff:Ten-Thousand-Fathom Tidal Bore atk", "on": "art_fired",
             "if": [{"read": "own.counter.trieu_ebb", "op": ">=", "value": 3}],
             "do": [{"mod": {"dmg_more": 35, "for": 1}},
                    {"status": {"target": "foe", "id": "drowned", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Ten-Thousand-Fathom Tidal Bore cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),
    "Moon-Pulled Sea Heart": _dao_eff(
        "trieu",
        "While above 60% qi, gain +20% art speed and Drowned ticks heal you for 25% of tick damage.",
        [
            {"id": "eff:Moon-Pulled Sea Heart spd", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}],
             "do": [{"mod": {"art_speed": 20}}]},
            {"id": "eff:Moon-Pulled Sea Heart heal", "on": "tick_dealt", "limit": {"cooldown": 1.0},
             "do": [{"heal": {"share": 0.02}}]},
            {"id": "eff:Moon-Pulled Sea Heart hp", "on": "always",
             "do": [{"mod": {"L1": -10}}]},
        ],
    ),

    # === 128. tu_magnet ===
    "Magnetic Pull": _dao_eff(
        "tu_magnet",
        "Your hits apply 1 Snared stack for 3 s (once per 1.5 s) and gain +10% accuracy against snared foes.",
        [
            {"id": "eff:Magnetic Pull hit", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Magnetic Pull acc", "on": "always",
             "if": [{"read": "foe.status.snared", "op": "==", "value": 1}],
             "do": [{"mod": {"acc": 10}}]},
        ],
    ),
    "Iron-Filing Aim": _dao_eff(
        "tu_magnet",
        "+12% accuracy.",
        [{"id": "eff:Iron-Filing Aim", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Lodestone Drag": _dao_eff(
        "tu_magnet",
        "+8% pierce.",
        [{"id": "eff:Lodestone Drag", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Repulsive Field": _dao_eff(
        "tu_magnet",
        "When hit, deal 25% return damage and gain +10% block rating for 3 s (once per 1.5 s).",
        [{"id": "eff:Repulsive Field", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"share": 0.25}}, {"mod": {"block": 10, "for": 3}}]}],
    ),
    "Polarity Ward": _dao_eff(
        "tu_magnet",
        "+10% artifact defense.",
        [{"id": "eff:Polarity Ward", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Deflecting Flux": _dao_eff(
        "tu_magnet",
        "+8% block rating.",
        [{"id": "eff:Deflecting Flux", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Artifact Interference": _dao_eff(
        "tu_magnet",
        "Hits against shielded foes strip 1 buff stack and apply 1 Leaking Ward stack for 4 s (once per 3 s).",
        [{"id": "eff:Artifact Interference", "on": "hit_landed", "limit": {"cooldown": 3.0},
          "if": [{"read": "foe.body_shield_share", "op": "==", "value": 1}],
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"status": {"target": "foe", "id": "leaking_ward", "stacks": 1, "dur": 4}}]}],
    ),
    "Magnetized Edge": _dao_eff(
        "tu_magnet",
        "+10% artifact attack.",
        [{"id": "eff:Magnetized Edge", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Resonant Core": _dao_eff(
        "tu_magnet",
        "+8% artifact power.",
        [{"id": "eff:Resonant Core", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Polarized Shift": _dao_eff(
        "tu_magnet",
        "Every 5 s, toggle Polarity: Pull grants +18% ward bypass; Repel grants +15% damage dampening.",
        [
            {"id": "eff:Polarized Shift tog", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"counter": {"id": "tu_magnet_repel", "set": 1}}]},
            {"id": "eff:Polarized Shift pull", "on": "always",
             "if": [{"read": "own.counter.tu_magnet_repel", "op": "==", "value": 0}],
             "do": [{"mod": {"bypass": 18}}]},
            {"id": "eff:Polarized Shift repel", "on": "always",
             "if": [{"read": "own.counter.tu_magnet_repel", "op": "==", "value": 1}],
             "do": [{"mod": {"dampen_taken": 15}}]},
        ],
        counters=[{"id": "tu_magnet_repel", "cap": 1, "each_for": 5.0}],
    ),
    "Flux Pierce": _dao_eff(
        "tu_magnet",
        "+10% resistance penetration.",
        [{"id": "eff:Flux Pierce", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Compass Sense": _world_eff(
        "tu_magnet",
        "During refining, sense metallic impurities (+10% refining success).",
        "refining",
    ),
    "Lodestone Anchor": _dao_eff(
        "tu_magnet",
        "While shielded, gain +15% status resistance and +12% armor penetration.",
        [{"id": "eff:Lodestone Anchor", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"status_resist": 15, "pen": 12}}]}],
    ),
    "Tempered Magnetite": _dao_eff(
        "tu_magnet",
        "+8% defense.",
        [{"id": "eff:Tempered Magnetite", "on": "always", "do": [{"mod": {"L4": 8}}]}],
    ),
    "Grounded Pole": _dao_eff(
        "tu_magnet",
        "+10% status resistance.",
        [{"id": "eff:Grounded Pole", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Dual-Pole Disarm": _dao_eff(
        "tu_magnet",
        "On crit, apply Exposed for 3 s (once per 2 s); deal +22% more damage to foes with Snared or Leaking Ward.",
        [
            {"id": "eff:Dual-Pole Disarm crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Dual-Pole Disarm dmg", "on": "always",
             "if": [{"read": "foe.status.snared", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 22}}]},
            {"id": "eff:Dual-Pole Disarm evd", "on": "always",
             "do": [{"mod": {"evade": -20}}]},
        ],
    ),
    "Shattered Compass Field": _dao_eff(
        "tu_magnet",
        "Your attacks gain +30% ward bypass and +15% pierce against shielded foes.",
        [
            {"id": "eff:Shattered Compass Field atk", "on": "always",
             "if": [{"read": "foe.body_shield_share", "op": "==", "value": 1}],
             "do": [{"mod": {"bypass": 30, "pierce": 15}}]},
            {"id": "eff:Shattered Compass Field pen", "on": "always",
             "do": [{"mod": {"ward_pct": -15}}]},
        ],
    ),
    "Iron-Star Singularity": _dao_eff(
        "tu_magnet",
        "Every 4 hits, unleash a magnetic pulse applying 1 Snared and 1 Sundered stack and restoring 4% max qi.",
        [
            {"id": "eff:Iron-Star Singularity cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tu_magnet_sing_cnt", "add": 1}}]},
            {"id": "eff:Iron-Star Singularity proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tu_magnet_sing_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tu_magnet_sing_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}},
                    {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}},
                    {"gain_qi": {"share": 0.04}}]},
            {"id": "eff:Iron-Star Singularity spd", "on": "always",
             "do": [{"mod": {"art_speed": -10}}]},
        ],
        counters=[{"id": "tu_magnet_sing_cnt", "cap": 4}],
    ),

    # === 129. luu_sa ===
    "Sinking Quicksand": _dao_eff(
        "luu_sa",
        "Your hits apply 1 Weighed stack for 4 s (once per 1.5 s); if the foe already has 3+ Weighed stacks, also apply 1 Snared stack.",
        [
            {"id": "eff:Sinking Quicksand hit", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Sinking Quicksand snare", "on": "hit_landed", "limit": {"cooldown": 3.0},
             "if": [{"read": "foe.status.weighed", "op": ">=", "value": 3}],
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Abyssal Sandpit": _dao_eff(
        "luu_sa",
        "+12% status duration.",
        [{"id": "eff:Abyssal Sandpit", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Clinging Grit": _dao_eff(
        "luu_sa",
        "+10% stack duration.",
        [{"id": "eff:Clinging Grit", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Blind Grit": _dao_eff(
        "luu_sa",
        "Every 3rd hit applies 1 Blinded stack for 3 s and grants +8% evade for 3 s.",
        [
            {"id": "eff:Blind Grit cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "luu_sa_grit_cnt", "add": 1}}]},
            {"id": "eff:Blind Grit proc", "on": "hit_landed",
             "if": [{"read": "own.counter.luu_sa_grit_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "luu_sa_grit_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}},
                    {"mod": {"evade": 8, "for": 3}}]},
        ],
        counters=[{"id": "luu_sa_grit_cnt", "cap": 3}],
    ),
    "Sand Veil": _dao_eff(
        "luu_sa",
        "+6% evade.",
        [{"id": "eff:Sand Veil", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Grit Shear": _dao_eff(
        "luu_sa",
        "+8% pierce.",
        [{"id": "eff:Grit Shear", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Burial Shield-Drain": _dao_eff(
        "luu_sa",
        "Deal +14% more damage against Weighed or Snared foes; breaking a shield heals you for 4% max health.",
        [
            {"id": "eff:Burial Shield-Drain dmg", "on": "always",
             "if": [{"read": "foe.status.weighed", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 14}}]},
            {"id": "eff:Burial Shield-Drain heal", "on": "shield_broken", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.04}}]},
        ],
    ),
    "Sand-Dune Body": _dao_eff(
        "luu_sa",
        "+10% max health.",
        [{"id": "eff:Sand-Dune Body", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Dense Silt": _dao_eff(
        "luu_sa",
        "+10% defense.",
        [{"id": "eff:Dense Silt", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Earthen Attrition": _dao_eff(
        "luu_sa",
        "While the foe is Weighed, deal +15% more damage and apply 1 Withering stack every 4 s.",
        [
            {"id": "eff:Earthen Attrition dmg", "on": "always",
             "if": [{"read": "foe.status.weighed", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Earthen Attrition dot", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "foe.status.weighed", "op": "==", "value": 1}],
             "do": [{"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Sun-Hardened Skin": _dao_eff(
        "luu_sa",
        "+10% resistance.",
        [{"id": "eff:Sun-Hardened Skin", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Dry Oasis": _world_eff(
        "luu_sa",
        "When traveling across desert or ruin regions, move 10% faster.",
        "travel",
    ),
    "Shifting Footing": _dao_eff(
        "luu_sa",
        "When you evade an attack, apply 1 Weighed stack and 1 Off-Guard stack to the foe for 3 s (once per 1.5 s).",
        [{"id": "eff:Shifting Footing", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Desert Vitality": _dao_eff(
        "luu_sa",
        "+8% healing taken.",
        [{"id": "eff:Desert Vitality", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}],
    ),
    "Sun-Baked Crust": _dao_eff(
        "luu_sa",
        "+10% damage dampening while above 50% health.",
        [{"id": "eff:Sun-Baked Crust", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Bottomless Quicksand Abyss": _dao_eff(
        "luu_sa",
        "Weighed and Snared last 35% longer; foes afflicted with both take +25% more damage from your hits.",
        [
            {"id": "eff:Bottomless Quicksand Abyss dur", "on": "always",
             "do": [{"mod": {"status_dur": 35}}]},
            {"id": "eff:Bottomless Quicksand Abyss dmg", "on": "always",
             "if": [{"read": "foe.status.weighed", "op": "==", "value": 1},
                    {"read": "foe.status.snared", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 25}}]},
            {"id": "eff:Bottomless Quicksand Abyss spd", "on": "always",
             "do": [{"mod": {"basic_speed": -10}}]},
        ],
    ),
    "Sky-Burying Sandstorm": _dao_eff(
        "luu_sa",
        "At fight start and every 8 s, apply Blinded for 2 s and Weighed for 4 s to the foe.",
        [
            {"id": "eff:Sky-Burying Sandstorm start", "on": "fight_start",
             "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}},
                    {"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Sky-Burying Sandstorm pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}},
                    {"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Sky-Burying Sandstorm acc", "on": "always",
             "do": [{"mod": {"acc": -8}}]},
        ],
    ),
    "Golden Dune Tomb": _dao_eff(
        "luu_sa",
        "Gain +25% ward bypass against Weighed foes and gain a 6% max health shield whenever you apply Snared (once per 4 s).",
        [
            {"id": "eff:Golden Dune Tomb byp", "on": "always",
             "if": [{"read": "foe.status.weighed", "op": "==", "value": 1}],
             "do": [{"mod": {"bypass": 25}}]},
            {"id": "eff:Golden Dune Tomb shd", "on": "status_applied", "limit": {"cooldown": 4.0},
             "do": [{"shield": {"share": 0.06, "for": 4}}]},
            {"id": "eff:Golden Dune Tomb qi", "on": "always",
             "do": [{"mod": {"L2": -12}}]},
        ],
    ),

    # === 130. van_tinh ===
    "Meteor Countdown": _dao_eff(
        "van_tinh",
        "Every 6 s, call down a delayed astral impact (free hit) and apply 1 Exposed stack for 3 s.",
        [{"id": "eff:Meteor Countdown", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"free_hit": {"c_trig": 0.65, "tags": ["art"]}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
    ),
    "Meteor Momentum": _dao_eff(
        "van_tinh",
        "+10% attack.",
        [{"id": "eff:Meteor Momentum", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Swift Star-Call": _dao_eff(
        "van_tinh",
        "+8% art speed.",
        [{"id": "eff:Swift Star-Call", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Astral Iron Scorch": _dao_eff(
        "van_tinh",
        "Your crits apply 1 Heat Haze stack for 4 s (once per 1.5 s) and deal +18% crit damage against Exposed foes.",
        [
            {"id": "eff:Astral Iron Scorch crit", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Astral Iron Scorch exp", "on": "always",
             "if": [{"read": "foe.status.exposed", "op": "==", "value": 1}],
             "do": [{"mod": {"crit_mult": 18}}]},
        ],
    ),
    "Blazing Starlight": _dao_eff(
        "van_tinh",
        "+12% critical damage.",
        [{"id": "eff:Blazing Starlight", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Astral Resonance": _dao_eff(
        "van_tinh",
        "+8% element affinity.",
        [{"id": "eff:Astral Resonance", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Crater Shockwave": _dao_eff(
        "van_tinh",
        "When you fire an art, apply 1 Off-Guard and 1 Sundered stack for 3 s (once per 3 s).",
        [{"id": "eff:Crater Shockwave", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]}],
    ),
    "Meteor Shards": _dao_eff(
        "van_tinh",
        "+10% pierce.",
        [{"id": "eff:Meteor Shards", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Astral Penetration": _dao_eff(
        "van_tinh",
        "+10% resistance penetration.",
        [{"id": "eff:Astral Penetration", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Astral Sight": _dao_eff(
        "van_tinh",
        "Gain +10% critical chance and +12% accuracy against Exposed or Off-Guard foes.",
        [{"id": "eff:Astral Sight", "on": "always",
          "if": [{"read": "foe.status.exposed", "op": "==", "value": 1}],
          "do": [{"mod": {"crit": 10, "acc": 12}}]}],
    ),
    "Starlight Spark": _dao_eff(
        "van_tinh",
        "+6% critical chance.",
        [{"id": "eff:Starlight Spark", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Night Sky Gazing": _world_eff(
        "van_tinh",
        "During refining, astral alignment grants +8% refining grade chance.",
        "refining",
    ),
    "Terminal Velocity": _dao_eff(
        "van_tinh",
        "When you fire an art, deal +18% more damage and accelerate your next art cooldown by 0.75 s.",
        [{"id": "eff:Terminal Velocity", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"dmg_more": 18, "for": 1}},
                 {"timer": {"side": "own", "which": "next", "by": -0.75}}]}],
    ),
    "Heavy Astral Iron": _dao_eff(
        "van_tinh",
        "+8% basic attack power.",
        [{"id": "eff:Heavy Astral Iron", "on": "always", "do": [{"mod": {"basic_coef": 8}}]}],
    ),
    "Sky-Fallen Poise": _dao_eff(
        "van_tinh",
        "+10% critical damage.",
        [{"id": "eff:Sky-Fallen Poise", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Twin-Star Cataclysm": _dao_eff(
        "van_tinh",
        "Meteor Countdown strikes twice in rapid succession, and the impact ignores block.",
        [
            {"id": "eff:Twin-Star Cataclysm hit", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"free_hit": {"c_trig": 0.5, "tags": ["art"]}}]},
            {"id": "eff:Twin-Star Cataclysm blk", "on": "always",
             "do": [{"mod": {"ignore_block": True, "basic_coef": -15}}]},
        ],
    ),
    "Incandescent Astral Core": _dao_eff(
        "van_tinh",
        "Your crits apply 2 Heat Haze stacks and deal +25% more critical damage.",
        [
            {"id": "eff:Incandescent Astral Core crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "heat_haze", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Incandescent Astral Core mod", "on": "always",
             "do": [{"mod": {"crit_mult": 25, "evade": -15}}]},
        ],
    ),
    "Heaven-Shattering Crater": _dao_eff(
        "van_tinh",
        "Deal +25% more damage to shielded foes and gain +25% ward bypass.",
        [
            {"id": "eff:Heaven-Shattering Crater shd", "on": "always",
             "if": [{"read": "foe.body_shield_share", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 25, "bypass": 25}}]},
            {"id": "eff:Heaven-Shattering Crater cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),

    # === 131. cau_vong ===
    "Sevenfold Refraction": _dao_eff(
        "cau_vong",
        "Each art fired grants 1 Prism stack (cap 7); each stack grants +3% more damage.",
        [
            {"id": "eff:Sevenfold Refraction add", "on": "art_fired",
             "do": [{"counter": {"id": "cau_vong_prism", "add": 1}}]},
            {"id": "eff:Sevenfold Refraction mod", "on": "always",
             "scale": {"read": "own.counter.cau_vong_prism", "per": 1, "cap": 7},
             "do": [{"mod": {"dmg_more": 3}}]},
        ],
        counters=[{"id": "cau_vong_prism", "cap": 7, "growing": True}],
    ),
    "Prism Edge": _dao_eff(
        "cau_vong",
        "+10% element affinity.",
        [{"id": "eff:Prism Edge", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Light Beam": _dao_eff(
        "cau_vong",
        "+8% art speed.",
        [{"id": "eff:Light Beam", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Prismatic Streak": _dao_eff(
        "cau_vong",
        "Every 3rd hit grants 1 fire or wind elemental buff stack for 4 s.",
        [
            {"id": "eff:Prismatic Streak cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "cau_vong_hit_cnt", "add": 1}}]},
            {"id": "eff:Prismatic Streak proc", "on": "hit_landed",
             "if": [{"read": "own.counter.cau_vong_hit_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "cau_vong_hit_cnt", "set": 0}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1, "for": 4}}]},
        ],
        counters=[{"id": "cau_vong_hit_cnt", "cap": 3}],
    ),
    "Sharp Glint": _dao_eff(
        "cau_vong",
        "+6% critical chance.",
        [{"id": "eff:Sharp Glint", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Enhanced Sheen": _dao_eff(
        "cau_vong",
        "+10% stack effect.",
        [{"id": "eff:Enhanced Sheen", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Rainbow Harmonic Convergence": _dao_eff(
        "cau_vong",
        "While you have active buffs, gain +12% resistance and +12% art speed.",
        [{"id": "eff:Rainbow Harmonic Convergence", "on": "always",
          "if": [{"read": "own.buff_elements", "op": ">=", "value": 1}],
          "do": [{"mod": {"resist": 12, "art_speed": 12}}]}],
    ),
    "Enduring Rainbow": _dao_eff(
        "cau_vong",
        "+12% stack duration.",
        [{"id": "eff:Enduring Rainbow", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Five-Hue Guard": _dao_eff(
        "cau_vong",
        "+10% resistance.",
        [{"id": "eff:Five-Hue Guard", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Radiant Cleanse": _dao_eff(
        "cau_vong",
        "When you gain a buff, cleanse 1 debuff stack (once per 3 s).",
        [{"id": "eff:Radiant Cleanse", "on": "buff_gained", "limit": {"cooldown": 3.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]}],
    ),
    "Lucid Prism": _dao_eff(
        "cau_vong",
        "+10% status resistance.",
        [{"id": "eff:Lucid Prism", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "After-Rain Omen": _world_eff(
        "cau_vong",
        "After rain or rainbow weather, gain +10% serendipity in world discovery.",
        "world_events",
    ),
    "Convert Least Resisted": _dao_eff(
        "cau_vong",
        "Your hits convert toward the target's least resisted element and gain +10% resistance penetration.",
        [{"id": "eff:Convert Least Resisted", "on": "always",
          "do": [{"mod": {"convert_least_resisted": True, "pen": 10}}]}],
    ),
    "Chromatic Ward": _dao_eff(
        "cau_vong",
        "+10% stack effect.",
        [{"id": "eff:Chromatic Ward", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Radiant Flow": _dao_eff(
        "cau_vong",
        "+8% art speed.",
        [{"id": "eff:Radiant Flow", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Seven-Hue Crown": _dao_eff(
        "cau_vong",
        "At 7 Prism stacks, consume 4 stacks to unleash a free prismatic hit and gain +25% critical chance for 3 s.",
        [
            {"id": "eff:Seven-Hue Crown proc", "on": "art_fired",
             "if": [{"read": "own.counter.cau_vong_prism", "op": ">=", "value": 7}],
             "do": [{"counter": {"id": "cau_vong_prism", "add": -4}},
                    {"free_hit": {"c_trig": 0.6, "tags": ["art"]}},
                    {"mod": {"crit": 25, "for": 3}}]},
            {"id": "eff:Seven-Hue Crown hp", "on": "always",
             "do": [{"mod": {"L1": -10}}]},
        ],
        counters=[{"id": "cau_vong_prism", "cap": 7, "growing": True}],
    ),
    "Refracted Infinity": _dao_eff(
        "cau_vong",
        "All your status and buff stacks last 35% longer, and while buffed you deal +20% more damage.",
        [
            {"id": "eff:Refracted Infinity dur", "on": "always",
             "do": [{"mod": {"stack_dur": 35, "basic_coef": -15}}]},
            {"id": "eff:Refracted Infinity dmg", "on": "always",
             "if": [{"read": "own.buff_elements", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 20}}]},
        ],
    ),
    "Achromatic Purity": _dao_eff(
        "cau_vong",
        "Convert elemental hits to the target's least resisted element and gain +20% status resistance.",
        [{"id": "eff:Achromatic Purity", "on": "always",
          "do": [{"mod": {"convert_least_resisted": True, "status_resist": 20, "crit_mult": -15}}]}],
    ),

    # === 132. thanh_am ===
    "Echoing Strike": _dao_eff(
        "thanh_am",
        "When you fire an art, loose a secondary Echo hit (once per 3 s).",
        [{"id": "eff:Echoing Strike", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"free_hit": {"c_trig": 0.4, "tags": ["art"]}}]}],
    ),
    "Quick Pitch": _dao_eff(
        "thanh_am",
        "+10% art speed.",
        [{"id": "eff:Quick Pitch", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "True Pitch": _dao_eff(
        "thanh_am",
        "+12% accuracy.",
        [{"id": "eff:True Pitch", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Sonic Bypass": _dao_eff(
        "thanh_am",
        "Your hits gain +15% ward bypass and +15% armor penetration.",
        [{"id": "eff:Sonic Bypass", "on": "always", "do": [{"mod": {"bypass": 15, "pen": 15}}]}],
    ),
    "Resonant Edge": _dao_eff(
        "thanh_am",
        "+10% pierce.",
        [{"id": "eff:Resonant Edge", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Inner Echo": _dao_eff(
        "thanh_am",
        "+10% resistance penetration.",
        [{"id": "eff:Inner Echo", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Chime of Stillness": _dao_eff(
        "thanh_am",
        "Every 4th hit applies 1 Slowed Time stack to the foe for 3 s (once per 2 s).",
        [
            {"id": "eff:Chime of Stillness cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "thanh_am_chime_cnt", "add": 1}}]},
            {"id": "eff:Chime of Stillness proc", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.thanh_am_chime_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "thanh_am_chime_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "thanh_am_chime_cnt", "cap": 4}],
    ),
    "Resonance Steady Tempo": _dao_eff(
        "thanh_am",
        "+12% timer resistance.",
        [{"id": "eff:Resonance Steady Tempo", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Sustained Note": _dao_eff(
        "thanh_am",
        "+10% status duration.",
        [{"id": "eff:Sustained Note", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Harmonic Feedback": _dao_eff(
        "thanh_am",
        "Hits against foes with Slowed Time or Silence deal +18% more damage and restore 2% max qi (once per 1.5 s).",
        [
            {"id": "eff:Harmonic Feedback dmg", "on": "always",
             "if": [{"read": "foe.status.slowed_time", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 18}}]},
            {"id": "eff:Harmonic Feedback qi", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "foe.status.slowed_time", "op": "==", "value": 1}],
             "do": [{"gain_qi": {"share": 0.02}}]},
        ],
    ),
    "Lucid Chime": _dao_eff(
        "thanh_am",
        "+10% soul sense.",
        [{"id": "eff:Lucid Chime", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Rapid Cadence": _dao_eff(
        "thanh_am",
        "+8% basic attack speed.",
        [{"id": "eff:Rapid Cadence", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Infrasonic Tremor": _dao_eff(
        "thanh_am",
        "Your crits apply 1 Silence stack for 2 s (once per 4 s).",
        [{"id": "eff:Infrasonic Tremor", "on": "crit", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}]}],
    ),
    "Muted Footstep": _dao_eff(
        "thanh_am",
        "+8% basic attack speed.",
        [{"id": "eff:Muted Footstep", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Bell-Cast Ward": _world_eff(
        "thanh_am",
        "During seclusion, clear chimes calm heart demons (+10% timer resistance).",
        "seclusion",
    ),
    "Three-Fold Lingering Echo": _dao_eff(
        "thanh_am",
        "Echoing Strike fires a second extra Echo hit and cannot be blocked.",
        [
            {"id": "eff:Three-Fold Lingering Echo hit", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c_trig": 0.35, "tags": ["art"]}}]},
            {"id": "eff:Three-Fold Lingering Echo blk", "on": "always",
             "do": [{"mod": {"ignore_block": True, "dmg_more": -12}}]},
        ],
    ),
    "Heaven-Bell Shatters Defense": _dao_eff(
        "thanh_am",
        "All your attacks ignore block completely and gain +20% armor penetration.",
        [{"id": "eff:Heaven-Bell Shatters Defense", "on": "always",
          "do": [{"mod": {"ignore_block": True, "pen": 20, "no_block": True}}]}],
    ),
    "Eternal Bronze Chime": _dao_eff(
        "thanh_am",
        "Each art fired delays the foe's next art cooldown by 0.5 s and grants +15% art speed for 3 s.",
        [
            {"id": "eff:Eternal Bronze Chime art", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"timer": {"side": "foe", "which": "next", "by": 0.5}},
                    {"mod": {"art_speed": 15, "for": 3}}]},
            {"id": "eff:Eternal Bronze Chime hp", "on": "always",
             "do": [{"mod": {"L1": -10}}]},
        ],
    ),

    # === 133. chan_quake ===
    "Seismic Pulse": _dao_eff(
        "chan_quake",
        "Every 4 s, emit a ground tremor that applies 1 Off-Guard stack to the foe for 3 s.",
        [{"id": "eff:Seismic Pulse", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Deep Faultline": _dao_eff(
        "chan_quake",
        "+10% attack.",
        [{"id": "eff:Deep Faultline", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Stone Splitter": _dao_eff(
        "chan_quake",
        "+8% pierce.",
        [{"id": "eff:Stone Splitter", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Tectonic Pressure": _dao_eff(
        "chan_quake",
        "Your crits and art hits apply 1 Pressed stack for 3 s (once per 2 s).",
        [{"id": "eff:Tectonic Pressure", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]}],
    ),
    "Lasting Gravity": _dao_eff(
        "chan_quake",
        "+10% status duration.",
        [{"id": "eff:Lasting Gravity", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Basalt Hide": _dao_eff(
        "chan_quake",
        "+10% defense.",
        [{"id": "eff:Basalt Hide", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Shatter Ground Stance": _dao_eff(
        "chan_quake",
        "Hits against Off-Guard or Pressed foes deal +18% more damage and gain +25% ward bypass.",
        [{"id": "eff:Shatter Ground Stance", "on": "always",
          "if": [{"read": "foe.status.off_guard", "op": "==", "value": 1}],
          "do": [{"mod": {"dmg_more": 18, "bypass": 25}}]}],
    ),
    "Shattered Stone": _dao_eff(
        "chan_quake",
        "+12% critical damage.",
        [{"id": "eff:Shattered Stone", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Tremor Penetration": _dao_eff(
        "chan_quake",
        "+10% resistance penetration.",
        [{"id": "eff:Tremor Penetration", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Unmovable Bedrock": _dao_eff(
        "chan_quake",
        "While above 50% health, gain +15% block rating and immunity to knockback/displacement.",
        [{"id": "eff:Unmovable Bedrock", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"block": 15, "unmoved": True}}]}],
    ),
    "Mountain Bulk": _dao_eff(
        "chan_quake",
        "+10% max health.",
        [{"id": "eff:Mountain Bulk", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Quarry Sense": _world_eff(
        "chan_quake",
        "During refining, sense earth-vein ores (+10% refining success).",
        "refining",
    ),
    "Aftershock Slam": _dao_eff(
        "chan_quake",
        "When you land a crit or break a shield, trigger a free seismic hit and apply 1 Pressed stack (once per 2.5 s).",
        [{"id": "eff:Aftershock Slam", "on": "crit", "limit": {"cooldown": 2.5},
          "do": [{"free_hit": {"c_trig": 0.5, "tags": ["force"]}},
                 {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]}],
    ),
    "Shock Ring": _dao_eff(
        "chan_quake",
        "+8% basic attack power.",
        [{"id": "eff:Shock Ring", "on": "always", "do": [{"mod": {"basic_coef": 8}}]}],
    ),
    "Rooted Stance": _dao_eff(
        "chan_quake",
        "+10% block rating.",
        [{"id": "eff:Rooted Stance", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Continental Rift": _dao_eff(
        "chan_quake",
        "Seismic Pulse fires every 2.5 s, applying both Off-Guard and Pressed and dealing a free seismic hit.",
        [
            {"id": "eff:Continental Rift pulse", "on": "pulse", "limit": {"cooldown": 2.5},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                    {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}},
                    {"free_hit": {"c_trig": 0.45, "tags": ["force"]}}]},
            {"id": "eff:Continental Rift evd", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Shattered Mountain Pillar": _dao_eff(
        "chan_quake",
        "Foes afflicted with both Off-Guard and Pressed take +30% more damage and your hits ignore block.",
        [
            {"id": "eff:Shattered Mountain Pillar dmg", "on": "always",
             "if": [{"read": "foe.status.off_guard", "op": "==", "value": 1},
                    {"read": "foe.status.pressed", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 30, "ignore_block": True}}]},
            {"id": "eff:Shattered Mountain Pillar spd", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),
    "Endless Aftershock": _dao_eff(
        "chan_quake",
        "Every art you fire triggers an Aftershock Slam free hit and applies 1 Sundered stack.",
        [
            {"id": "eff:Endless Aftershock hit", "on": "art_fired", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.45, "tags": ["force"]}},
                    {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Endless Aftershock cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),

    # === 134. van_cloud ===
    "Intangible Cloudstep": _dao_eff(
        "van_cloud",
        "When you evade an attack, gain +12% art speed and +10% evade for 3 s (once per 2 s).",
        [{"id": "eff:Intangible Cloudstep", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"art_speed": 12, "evade": 10, "for": 3}}]}],
    ),
    "Cloud Heel": _dao_eff(
        "van_cloud",
        "+6% evade.",
        [{"id": "eff:Cloud Heel", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Gentle Gust": _dao_eff(
        "van_cloud",
        "+8% basic attack speed.",
        [{"id": "eff:Gentle Gust", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Cloud Shroud": _dao_eff(
        "van_cloud",
        "At fight start and every 7 s, gain 1 Veiled stack and apply 1 Fogged stack to the foe for 3 s.",
        [
            {"id": "eff:Cloud Shroud start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 4}},
                    {"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Cloud Shroud pulse", "on": "pulse", "limit": {"cooldown": 7.0},
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 4}},
                    {"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Hidden Mist": _dao_eff(
        "van_cloud",
        "+10% stealth.",
        [{"id": "eff:Hidden Mist", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Vapor Ward": _dao_eff(
        "van_cloud",
        "+12% cast ward duration.",
        [{"id": "eff:Vapor Ward", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Effortless Escape": _dao_eff(
        "van_cloud",
        "Gain +20% escape chance and +15% tick evade against damage-over-time effects.",
        [{"id": "eff:Effortless Escape", "on": "always",
          "do": [{"mod": {"escape": 20, "tick_evade": 15}}]}],
    ),
    "Sky-Striding Cloud": _world_eff(
        "van_cloud",
        "+12% travel speed across the world.",
        "travel",
    ),
    "White-Mist Retreat": _dao_eff(
        "van_cloud",
        "+10% escape chance.",
        [{"id": "eff:White-Mist Retreat", "on": "always", "do": [{"mod": {"escape": 10}}]}],
    ),
    "Untethered Mist": _dao_eff(
        "van_cloud",
        "While Veiled, gain +15% status resistance and +15% qi regeneration.",
        [{"id": "eff:Untethered Mist", "on": "always",
          "if": [{"read": "own.status.veiled", "op": "==", "value": 1}],
          "do": [{"mod": {"status_resist": 15, "regen": 15}}]}],
    ),
    "Serene Sky": _dao_eff(
        "van_cloud",
        "+10% status resistance.",
        [{"id": "eff:Serene Sky", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Swift Drift": _dao_eff(
        "van_cloud",
        "+8% art speed.",
        [{"id": "eff:Swift Drift", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Dispersing Form": _dao_eff(
        "van_cloud",
        "When hit, gain +15% damage dampening for 2 s and 1 Veiled stack (once per 4 s).",
        [{"id": "eff:Dispersing Form", "on": "was_hit", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"dampen_taken": 15, "for": 2}},
                 {"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}]}],
    ),
    "Vapor Tick-Dodge": _dao_eff(
        "van_cloud",
        "+10% tick evade.",
        [{"id": "eff:Vapor Tick-Dodge", "on": "always", "do": [{"mod": {"tick_evade": 10}}]}],
    ),
    "High-Altitude Calm": _world_eff(
        "van_cloud",
        "During long journeys, drifting clouds ease travel fatigue (+8% travel speed).",
        "travel",
    ),
    "Body Like Drifting Cloud": _dao_eff(
        "van_cloud",
        "Each time you evade an attack, restore 4% max health and 4% max qi (once per 1.5 s).",
        [
            {"id": "eff:Body Like Drifting Cloud evd", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"heal": {"share": 0.04}}, {"gain_qi": {"share": 0.04}}]},
            {"id": "eff:Body Like Drifting Cloud def", "on": "always",
             "do": [{"mod": {"L4": -20}}]},
        ],
    ),
    "Ten-Thousand-Li Cloud Sea": _dao_eff(
        "van_cloud",
        "At fight start, gain 2 Veiled stacks; while Veiled, deal +25% more damage.",
        [
            {"id": "eff:Ten-Thousand-Li Cloud Sea start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 2, "dur": 5}}]},
            {"id": "eff:Ten-Thousand-Li Cloud Sea dmg", "on": "always",
             "if": [{"read": "own.status.veiled", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 25}}]},
            {"id": "eff:Ten-Thousand-Li Cloud Sea blk", "on": "always",
             "do": [{"mod": {"no_block": True}}]},
        ],
    ),
    "Nine-Heaven Cloud-Treading": _dao_eff(
        "van_cloud",
        "Gain +25% travel speed and +20% evade; your arts cost 20% less qi.",
        [{"id": "eff:Nine-Heaven Cloud-Treading", "on": "always",
          "do": [{"mod": {"evade": 20, "cost_red": 0.20, "L1": -12}}]}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "trieu": {
        "name": "Triều Đạo",
        "title": "Hải Triều Tức Dũng",
        "gloss": "Đạo của Thủy Triều",
        "summary": "Thủy triều lên xuống tuần hoàn, hồi phục linh lực theo nhịp rồi phóng thích sóng dữ công phá.",
    },
    "tu_magnet": {
        "name": "Từ Đạo",
        "title": "Cực Từ Nhiếp Khí",
        "gloss": "Đạo của Từ Lực",
        "summary": "Âm dương lưỡng cực hút đẩy, nhiễu loạn pháp bảo đối phương, trói chân và xuyên phá hộ tráo.",
    },
    "luu_sa": {
        "name": "Lưu Sa Đạo",
        "title": "Hoàng Sa Trầm Luân",
        "gloss": "Đạo của Lưu Sa",
        "summary": "Cát lún trì trệ kéo nặng thân pháp, bão cát che mắt và vùi lấp hộ thuẫn địch thủ.",
    },
    "van_tinh": {
        "name": "Vẫn Tinh Đạo",
        "title": "Tinh Vẫn Thiên Giáng",
        "gloss": "Đạo của Vẫn Tinh",
        "summary": "Gọi sao sa rơi xuống theo nhịp đếm ngược, chấn nứt mặt đất và thiêu đốt bằng thiên thiết.",
    },
    "cau_vong": {
        "name": "Cầu Vồng Đạo",
        "title": "Thất Sắc Chiết Quang",
        "gloss": "Đạo của Cầu Vồng",
        "summary": "Chiết quang thất sắc đa nguyên tố, cộng hưởng ngũ hành và chồng tầng tăng cường.",
    },
    "thanh_am": {
        "name": "Thanh Âm Đạo",
        "title": "Dư Âm Nhiễu Lương",
        "gloss": "Đạo của Thanh Âm",
        "summary": "Sóng âm xuyên thấu đỡ gạt, dư âm vọng kích liên hoàn và tiếng chuông làm chậm thời gian.",
    },
    "chan_quake": {
        "name": "Chấn Đạo",
        "title": "Địa Mạch Kinh Lôi",
        "gloss": "Đạo của Địa Chấn",
        "summary": "Xung chấn địa mạch làm lộ sơ hở và áp bách đối phương, đập tan thế đứng kiên cố.",
    },
    "van_cloud": {
        "name": "Vân Đạo",
        "title": "Bạch Vân Vô Tích",
        "gloss": "Đạo của Bạch Vân",
        "summary": "Thân pháp vân bộ vô hình né tránh, màn sương che khuất và tiêu dao du hành không mỏi.",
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
    # trieu
    "Ebb Recovery": {"name": "Thoái Triều Dưỡng Khí", "summary": "Mỗi 4 giây hồi 6% linh lực tối đa và tích 1 tầng Thoái Triều (tối đa 3)."},
    "Receding Current": {"name": "Dòng Chảy Ngược", "summary": "Tăng 10% tốc độ hồi phục linh lực."},
    "Undertow Guard": {"name": "Hộ Tráo Ngầm", "summary": "Tăng 8% hiệu suất hộ tráo."},
    "Rising Surge": {"name": "Triều Dũng Kinh Đào", "summary": "Khi thi triển pháp quyết lúc linh lực trên 60%, gây thêm 16% sát thương và 1 tầng Ngập Nước trong 4 giây."},
    "Swelling Crest": {"name": "Ngọn Sóng Cao", "summary": "Tăng 12% linh lực tối đa."},
    "Tidal Momentum": {"name": "Thế Nước Mạnh", "summary": "Tăng 8% công kích."},
    "Crushing Wave Release": {"name": "Cuồng Lan Phá Ngạn", "summary": "Mỗi pháp quyết thứ 3 tiêu hao toàn bộ tầng Thoái Triều để gây thêm 14% sát thương mỗi tầng và tạo hộ thuẫn 8% sinh mệnh tối đa."},
    "Foam Breaker": {"name": "Bọt Sóng Vỡ", "summary": "Đòn bạo kích gây 1 tầng Ngập Nước trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Heavy Swell": {"name": "Triều Dâng Lâu", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Rhythmic Tide-Clock": {"name": "Triều Tín Tuần Hoàn", "summary": "Mỗi 6 giây tăng 12% tốc độ thi triển và 10% hiệu quả hồi phục trong 3 giây."},
    "Moonlit Pull": {"name": "Ánh Trăng Dẫn Sóng", "summary": "Tăng 12% thời gian hộ tráo pháp quyết."},
    "Salt-Misted Shore": {"name": "Gió Biển Dẫn Đường", "summary": "Di chuyển nhanh hơn 10% tại vùng ven biển hoặc sông ngòi."},
    "Tidal Abyssal Reservoir": {"name": "Thâm Uyên Tụ Thủy", "summary": "Khi linh lực dưới 40%, tăng 25% hồi phục linh lực và 15% giảm sát thương gánh chịu."},
    "Deep-Sea Calm": {"name": "Tâm Tĩnh Như Biển", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Brine Ward": {"name": "Tráo Muối Biển", "summary": "Tăng 10% phòng ngự khi đang có hộ thuẫn."},
    "Infinite Ebb and Flow": {"name": "Triều Tịch Vô Cùng", "summary": "Khi linh lực vượt 70%, nhận hộ thuẫn 12% sinh mệnh tối đa và thêm 10% sát thương trong 3 giây (tối đa mỗi 5 giây)."},
    "Ten-Thousand-Fathom Tidal Bore": {"name": "Vạn Trượng Hải Tiêu", "summary": "Pháp quyết khi đủ 3 tầng Thoái Triều gây thêm 35% sát thương và 2 tầng Ngập Nước."},
    "Moon-Pulled Sea Heart": {"name": "Nguyệt Dẫn Hải Tâm", "summary": "Khi linh lực trên 60%, tăng 20% tốc độ thi triển và sát thương Ngập Nước hồi lại một phần sinh mệnh."},

    # tu_magnet
    "Magnetic Pull": {"name": "Âm Cực Nhiếp Dẫn", "summary": "Đòn đánh gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 1,5 giây) và tăng 10% độ chính xác lên mục tiêu bị trói."},
    "Iron-Filing Aim": {"name": "Định Vị Thiết Sa", "summary": "Tăng 12% độ chính xác."},
    "Lodestone Drag": {"name": "Lực Hút Từ Thạch", "summary": "Tăng 8% xuyên thủng."},
    "Repulsive Field": {"name": "Dương Cực Phản Xung", "summary": "Khi trúng đòn, phản lại 25% sát thương và tăng 10% đỡ gạt trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Polarity Ward": {"name": "Hộ Tráo Lưỡng Cực", "summary": "Tăng 10% phòng ngự pháp bảo."},
    "Deflecting Flux": {"name": "Từ Lưu Đẩy Lệch", "summary": "Tăng 8% tỷ lệ đỡ gạt."},
    "Artifact Interference": {"name": "Nhiếp Khí Đoạt Bảo", "summary": "Đánh trúng mục tiêu có hộ thuẫn sẽ tước 1 tầng tăng cường và gây 1 tầng Rò Rỉ Hộ Tráo trong 4 giây (tối đa mỗi 3 giây)."},
    "Magnetized Edge": {"name": "Mũi Khí Nhiễm Từ", "summary": "Tăng 10% công kích pháp bảo."},
    "Resonant Core": {"name": "Hạch Tâm Cộng Hưởng", "summary": "Tăng 8% uy lực pháp bảo."},
    "Polarized Shift": {"name": "Lưỡng Cực Hoán Chuyển", "summary": "Mỗi 5 giây luân phiên hai cực: Cực Hút bỏ qua thêm 18% hộ thuẫn, Cực Đẩy giảm 15% sát thương gánh chịu."},
    "Flux Pierce": {"name": "Từ Lưu Xuyên Thấu", "summary": "Tăng 10% xuyên kháng."},
    "Compass Sense": {"name": "La Bàn Luyện Khí", "summary": "Khi luyện khí, cảm nhận tạp chất kim loại giúp tăng 10% tỷ lệ thành công."},
    "Lodestone Anchor": {"name": "Huyền Thiết Định Cực", "summary": "Khi có hộ thuẫn, tăng 15% kháng trạng thái và 12% xuyên giáp."},
    "Tempered Magnetite": {"name": "Thiết Cốt Ngưng Từ", "summary": "Tăng 8% phòng ngự."},
    "Grounded Pole": {"name": "Cực Địa Vững Bền", "summary": "Tăng 10% kháng trạng thái."},
    "Dual-Pole Disarm": {"name": "Lưỡng Cực Đoạt Khí", "summary": "Bạo kích gây Hở Sườn trong 3 giây; gây thêm 22% sát thương lên mục tiêu bị Trói Chân."},
    "Shattered Compass Field": {"name": "Toái La Từ Vực", "summary": "Đòn đánh bỏ qua thêm 30% hộ thuẫn và tăng 15% xuyên thủng lên mục tiêu có hộ thuẫn."},
    "Iron-Star Singularity": {"name": "Thiết Tinh Tụ Cực", "summary": "Mỗi 4 đòn trúng phóng xung từ gây 1 tầng Trói Chân, 1 tầng Phá Giáp và hồi 4% linh lực tối đa."},

    # luu_sa
    "Sinking Quicksand": {"name": "Lưu Sa Trầm Hãm", "summary": "Đòn đánh gây 1 tầng Nặng Nề trong 4 giây; khi địch có từ 3 tầng trở lên sẽ gây thêm 1 tầng Trói Chân."},
    "Abyssal Sandpit": {"name": "Đáy Cát Sâu Thẳm", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Clinging Grit": {"name": "Hạt Cát Bám Dai", "summary": "Tăng 10% thời gian duy trì tầng hiệu ứng."},
    "Blind Grit": {"name": "Hoàng Sa Mê Nhãn", "summary": "Mỗi đòn trúng thứ 3 gây 1 tầng Mù Lòa trong 3 giây và tăng 8% né tránh trong 3 giây."},
    "Sand Veil": {"name": "Làn Sương Cát", "summary": "Tăng 6% né tránh."},
    "Grit Shear": {"name": "Cát Sắc Xé Tráo", "summary": "Tăng 8% xuyên thủng."},
    "Burial Shield-Drain": {"name": "Hoàng Sa Thực Thuẫn", "summary": "Gây thêm 14% sát thương lên mục tiêu bị Nặng Nề; phá vỡ hộ thuẫn sẽ hồi 4% sinh mệnh tối đa."},
    "Sand-Dune Body": {"name": "Thân Như Cồn Cát", "summary": "Tăng 10% sinh mệnh tối đa."},
    "Dense Silt": {"name": "Đất Cát Dày Đặc", "summary": "Tăng 10% phòng ngự."},
    "Earthen Attrition": {"name": "Sa Trần Khô Kiệt", "summary": "Khi mục tiêu bị Nặng Nề, gây thêm 15% sát thương và mỗi 4 giây gây 1 tầng Khô Héo."},
    "Sun-Hardened Skin": {"name": "Da Dày Chịu Nắng", "summary": "Tăng 10% kháng tính."},
    "Dry Oasis": {"name": "Lối Mòn Sa Mạc", "summary": "Di chuyển nhanh hơn 10% tại vùng sa mạc hoặc phế tích."},
    "Shifting Footing": {"name": "Cát Lún Lệch Bộ", "summary": "Khi né tránh thành công, gây 1 tầng Nặng Nề và 1 tầng Mất Thăng Bằng cho địch trong 3 giây."},
    "Desert Vitality": {"name": "Dưỡng Sinh Sa Hải", "summary": "Tăng 8% hiệu quả hồi phục nhận vào."},
    "Sun-Baked Crust": {"name": "Lớp Cát Dày", "summary": "Giảm 10% sát thương gánh chịu khi sinh mệnh trên 50%."},
    "Bottomless Quicksand Abyss": {"name": "Vô Để Lưu Sa", "summary": "Nặng Nề và Trói Chân kéo dài thêm 35%; mục tiêu chịu cả hai trạng thái nhận thêm 25% sát thương."},
    "Sky-Burying Sandstorm": {"name": "Táng Thiên Sa Bạo", "summary": "Đầu trận và mỗi 8 giây gây Mù Lòa 2 giây và Nặng Nề 4 giây cho đối phương."},
    "Golden Dune Tomb": {"name": "Hoàng Sa Cổ Mộ", "summary": "Bỏ qua thêm 25% hộ thuẫn trước mục tiêu Nặng Nề và nhận hộ thuẫn 6% sinh mệnh tối đa khi gây trạng thái."},

    # van_tinh
    "Meteor Countdown": {"name": "Tinh Vẫn Đếm Nhịp", "summary": "Mỗi 6 giây giáng một đòn sao sa phụ và gây 1 tầng Hở Sườn trong 3 giây."},
    "Meteor Momentum": {"name": "Đà Rơi Thiên Thạch", "summary": "Tăng 10% công kích."},
    "Swift Star-Call": {"name": "Dẫn Tinh Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Astral Iron Scorch": {"name": "Thiên Thiết Thiêu Đốt", "summary": "Bạo kích gây 1 tầng Khí Nóng trong 4 giây và tăng 18% sát thương bạo kích lên mục tiêu Hở Sườn."},
    "Blazing Starlight": {"name": "Tinh Quang Chói Lòa", "summary": "Tăng 12% sát thương bạo kích."},
    "Astral Resonance": {"name": "Hòa Hợp Tinh Hỏa", "summary": "Tăng 8% thân hòa nguyên tố."},
    "Crater Shockwave": {"name": "Tinh Khanh Chấn Sóng", "summary": "Khi thi triển pháp quyết, gây 1 tầng Mất Thăng Bằng và 1 tầng Phá Giáp trong 3 giây."},
    "Meteor Shards": {"name": "Mảnh Vỡ Thiên Thạch", "summary": "Tăng 10% xuyên thủng."},
    "Astral Penetration": {"name": "Xuyên Kháng Tinh Lực", "summary": "Tăng 10% xuyên kháng."},
    "Astral Sight": {"name": "Tinh Mục Đoạt Phá", "summary": "Tăng 10% tỷ lệ bạo kích và 12% độ chính xác lên mục tiêu đang Hở Sườn."},
    "Starlight Spark": {"name": "Tia Tinh Quang", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Night Sky Gazing": {"name": "Ngắm Sao Luyện Khí", "summary": "Khi luyện khí, tinh tượng tương hợp tăng 8% tỷ lệ thăng phẩm."},
    "Terminal Velocity": {"name": "Cực Tốc Thiên Giáng", "summary": "Khi thi triển pháp quyết, gây thêm 18% sát thương và rút ngắn hồi chiêu pháp quyết kế tiếp 0,75 giây."},
    "Heavy Astral Iron": {"name": "Thiên Thiết Nặng Nề", "summary": "Tăng 8% uy lực đòn đánh thường."},
    "Sky-Fallen Poise": {"name": "Vững Tâm Đón Sao", "summary": "Tăng 10% sát thương bạo kích."},
    "Twin-Star Cataclysm": {"name": "Song Tinh Vẫn Lạc", "summary": "Tinh Vẫn Đếm Nhịp giáng xuống hai lần liên tiếp và bỏ qua đỡ gạt."},
    "Incandescent Astral Core": {"name": "Tinh Hạch Phần Thiên", "summary": "Bạo kích gây 2 tầng Khí Nóng và tăng thêm 25% sát thương bạo kích."},
    "Heaven-Shattering Crater": {"name": "Toái Thiên Tinh Khanh", "summary": "Gây thêm 25% sát thương lên mục tiêu có hộ thuẫn và bỏ qua thêm 25% hộ thuẫn."},

    # cau_vong
    "Sevenfold Refraction": {"name": "Thất Sắc Chiết Ảnh", "summary": "Mỗi pháp quyết tích 1 tầng Lăng Kính (tối đa 7); mỗi tầng tăng 3% sát thương."},
    "Prism Edge": {"name": "Cạnh Lăng Kính", "summary": "Tăng 10% thân hòa nguyên tố."},
    "Light Beam": {"name": "Chùm Sáng Xuyên", "summary": "Tăng 8% tốc độ thi triển."},
    "Prismatic Streak": {"name": "Thất Thải Liên Hoàn", "summary": "Mỗi đòn trúng thứ 3 nhận 1 tầng tăng cường nguyên tố trong 4 giây."},
    "Sharp Glint": {"name": "Ánh Lóe Sắc Bén", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Enhanced Sheen": {"name": "Lớp Sắc Tăng Cường", "summary": "Tăng 10% hiệu quả tầng."},
    "Rainbow Harmonic Convergence": {"name": "Ngũ Khí Cộng Minh", "summary": "Khi đang có tầng tăng cường, tăng 12% kháng tính và 12% tốc độ thi triển."},
    "Enduring Rainbow": {"name": "Sắc Cầu Vồng Bền", "summary": "Tăng 12% thời gian duy trì tầng hiệu ứng."},
    "Five-Hue Guard": {"name": "Hộ Thân Ngũ Sắc", "summary": "Tăng 10% kháng tính."},
    "Radiant Cleanse": {"name": "Thiên Quang Tịnh Hóa", "summary": "Khi nhận tầng tăng cường, thanh tẩy 1 tầng bất lợi (tối đa mỗi 3 giây)."},
    "Lucid Prism": {"name": "Tâm Kính Sáng Trong", "summary": "Tăng 10% kháng trạng thái."},
    "After-Rain Omen": {"name": "Cầu Vồng Sau Mưa", "summary": "Sau cơn mưa hoặc cầu vồng, tăng 10% cơ duyên khi khám phá thế giới."},
    "Convert Least Resisted": {"name": "Chiết Quang Công Nhược", "summary": "Đòn đánh chuyển hóa theo nguyên tố địch kháng yếu nhất và tăng 10% xuyên kháng."},
    "Chromatic Ward": {"name": "Lớp Sắc Bảo Hộ", "summary": "Tăng 10% hiệu quả tầng."},
    "Radiant Flow": {"name": "Quang Mạch Thông Suốt", "summary": "Tăng 8% tốc độ thi triển."},
    "Seven-Hue Crown": {"name": "Thất Sắc Đạo Quang", "summary": "Đủ 7 tầng Lăng Kính sẽ tiêu hao 4 tầng để phóng kích cầu vồng phụ và tăng 25% tỷ lệ bạo kích trong 3 giây."},
    "Refracted Infinity": {"name": "Chiết Quang Vô Tận", "summary": "Tất cả tầng hiệu ứng kéo dài thêm 35% và khi có tăng cường sẽ gây thêm 20% sát thương."},
    "Achromatic Purity": {"name": "Vô Sắc Quy Nhất", "summary": "Chuyển hóa sát thương nguyên tố sang điểm yếu nhất của địch và tăng 20% kháng trạng thái."},

    # thanh_am
    "Echoing Strike": {"name": "Dư Âm Điệp Kích", "summary": "Khi thi triển pháp quyết, phóng thêm một đòn dư âm phụ (tối đa mỗi 3 giây)."},
    "Quick Pitch": {"name": "Điệu Nhạc Gấp", "summary": "Tăng 10% tốc độ thi triển."},
    "True Pitch": {"name": "Âm Chuẩn Xác", "summary": "Tăng 12% độ chính xác."},
    "Sonic Bypass": {"name": "Thanh Ba Xuyên Thuẫn", "summary": "Đòn đánh bỏ qua thêm 15% hộ thuẫn và tăng 15% xuyên giáp."},
    "Resonant Edge": {"name": "Âm Ba Chấn Giáp", "summary": "Tăng 10% xuyên thủng."},
    "Inner Echo": {"name": "Vang Vọng Nội Tâm", "summary": "Tăng 10% xuyên kháng."},
    "Chime of Stillness": {"name": "Định Thời Cổ Chung", "summary": "Mỗi đòn trúng thứ 4 gây 1 tầng Trì Trệ Thời Gian trong 3 giây (tối đa mỗi 2 giây)."},
    "Resonance Steady Tempo": {"name": "Vững Nhịp Thời Gian", "summary": "Tăng 12% kháng hiệu ứng thời gian."},
    "Sustained Note": {"name": "Tiếng Ngân Lâu Dài", "summary": "Tăng 10% thời gian duy trì trạng thái."},
    "Harmonic Feedback": {"name": "Đồng Thanh Tương Ứng", "summary": "Đánh trúng mục tiêu đang Trì Trệ Thời Gian gây thêm 18% sát thương và hồi 2% linh lực tối đa."},
    "Lucid Chime": {"name": "Thần Thức Minh Mẫn", "summary": "Tăng 10% thần hồn."},
    "Rapid Cadence": {"name": "Nhịp Đánh Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Infrasonic Tremor": {"name": "Thứ Âm Vô Hình", "summary": "Bạo kích gây 1 tầng Câm Lặng trong 2 giây (tối đa mỗi 4 giây)."},
    "Muted Footstep": {"name": "Bước Chân Không Tiếng", "summary": "Tăng 8% tốc độ đánh thường."},
    "Bell-Cast Ward": {"name": "Thanh Tâm Hộ Kính", "summary": "Khi bế quan, tiếng chuông thanh tịnh giúp tăng 10% kháng tâm ma."},
    "Three-Fold Lingering Echo": {"name": "Tam Điệp Dư Âm", "summary": "Dư Âm Điệp Kích phóng thêm một lần nữa và không thể bị đỡ gạt."},
    "Heaven-Bell Shatters Defense": {"name": "Thiên Chung Phá Giáp", "summary": "Mọi đòn đánh bỏ qua hoàn toàn đỡ gạt và tăng 20% xuyên giáp."},
    "Eternal Bronze Chime": {"name": "Vĩnh Kiếp Hồng Chung", "summary": "Mỗi pháp quyết làm chậm hồi chiêu kế tiếp của địch 0,5 giây và tăng 15% tốc độ thi triển trong 3 giây."},

    # chan_quake
    "Seismic Pulse": {"name": "Địa Mạch Chấn Động", "summary": "Mỗi 4 giây phát xung chấn địa mạch gây 1 tầng Mất Thăng Bằng cho địch trong 3 giây."},
    "Deep Faultline": {"name": "Khe Nứt Địa Tầng", "summary": "Tăng 10% công kích."},
    "Stone Splitter": {"name": "Phá Thạch Kích", "summary": "Tăng 8% xuyên thủng."},
    "Tectonic Pressure": {"name": "Địa Áp Trầm Trọng", "summary": "Đòn bạo kích gây 1 tầng Áp Bách trong 3 giây (tối đa mỗi 2 giây)."},
    "Lasting Gravity": {"name": "Trọng Lực Kéo Dài", "summary": "Tăng 10% thời gian duy trì trạng thái."},
    "Basalt Hide": {"name": "Thân Đá Cứng Rắn", "summary": "Tăng 10% phòng ngự."},
    "Shatter Ground Stance": {"name": "Toái Thạch Phá Thế", "summary": "Đánh trúng mục tiêu Mất Thăng Bằng gây thêm 18% sát thương và bỏ qua thêm 25% hộ thuẫn."},
    "Shattered Stone": {"name": "Đá Vỡ Sắc Bén", "summary": "Tăng 12% sát thương bạo kích."},
    "Tremor Penetration": {"name": "Chấn Xuyên Thấu", "summary": "Tăng 10% xuyên kháng."},
    "Unmovable Bedrock": {"name": "Bàn Thạch Bất Di", "summary": "Khi sinh mệnh trên 50%, tăng 15% đỡ gạt và miễn nhiễm đánh bật thế đứng."},
    "Mountain Bulk": {"name": "Thân Như Thái Sơn", "summary": "Tăng 10% sinh mệnh tối đa."},
    "Quarry Sense": {"name": "Mạch Khoáng Địa Tầng", "summary": "Khi luyện khí, cảm nhận khoáng thạch mạch đất giúp tăng 10% tỷ lệ thành công."},
    "Aftershock Slam": {"name": "Dư Chấn Đập Đất", "summary": "Khi bạo kích, kích hoạt một đòn chấn kích phụ và gây 1 tầng Áp Bách trong 3 giây (tối đa mỗi 2,5 giây)."},
    "Shock Ring": {"name": "Sóng Rung Chấn", "summary": "Tăng 8% uy lực đòn đánh thường."},
    "Rooted Stance": {"name": "Chân Đứng Bất Di", "summary": "Tăng 10% tỷ lệ đỡ gạt."},
    "Continental Rift": {"name": "Đại Địa Liệt Ngân", "summary": "Địa Mạch Chấn Động kích hoạt mỗi 2,5 giây, gây cả Mất Thăng Bằng lẫn Áp Bách kèm một đòn chấn kích."},
    "Shattered Mountain Pillar": {"name": "Bất Chu Sơn Băng", "summary": "Mục tiêu chịu cả Mất Thăng Bằng và Áp Bách nhận thêm 30% sát thương và không thể đỡ gạt đòn đánh của ngươi."},
    "Endless Aftershock": {"name": "Dư Chấn Bất Tuyệt", "summary": "Mỗi pháp quyết thi triển kích hoạt ngay Dư Chấn Đập Đất và gây 1 tầng Phá Giáp."},

    # van_cloud
    "Intangible Cloudstep": {"name": "Vân Bộ Vô Hình", "summary": "Khi né tránh thành công, tăng 12% tốc độ thi triển và 10% né tránh trong 3 giây (tối đa mỗi 2 giây)."},
    "Cloud Heel": {"name": "Gót Chân Mây", "summary": "Tăng 6% né tránh."},
    "Gentle Gust": {"name": "Gió Thoảng Nhẹ", "summary": "Tăng 8% tốc độ đánh thường."},
    "Cloud Shroud": {"name": "Vân Vụ Che Thân", "summary": "Đầu trận và mỗi 7 giây nhận 1 tầng Ẩn Mây và gây 1 tầng Sương Mù lên địch trong 3 giây."},
    "Hidden Mist": {"name": "Màn Sương Ẩn Tích", "summary": "Tăng 10% ẩn thân."},
    "Vapor Ward": {"name": "Khí Sương Bền Bỉ", "summary": "Tăng 12% thời gian hộ tráo pháp quyết."},
    "Effortless Escape": {"name": "Tiêu Dao Thoát Tục", "summary": "Tăng 20% tỷ lệ đào thoát và 15% né tránh sát thương kéo dài."},
    "Sky-Striding Cloud": {"name": "Đạp Mây Ngàn Dặm", "summary": "Tăng 12% tốc độ di chuyển trên thế giới."},
    "White-Mist Retreat": {"name": "Lẩn Vào Sương Trắng", "summary": "Tăng 10% tỷ lệ đào thoát."},
    "Untethered Mist": {"name": "Khinh Vân Vô Lụy", "summary": "Khi đang Ẩn Mây, tăng 15% kháng trạng thái và 15% hồi phục linh lực."},
    "Serene Sky": {"name": "Lòng Trời Thanh Khiết", "summary": "Tăng 10% kháng trạng thái."},
    "Swift Drift": {"name": "Mây Trôi Nhẹ Nhàng", "summary": "Tăng 8% tốc độ thi triển."},
    "Dispersing Form": {"name": "Tán Vân Hóa Vụ", "summary": "Khi trúng đòn, giảm 15% sát thương gánh chịu trong 2 giây và nhận 1 tầng Ẩn Mây (tối đa mỗi 4 giây)."},
    "Vapor Tick-Dodge": {"name": "Tán Sương Tránh Độc", "summary": "Tăng 10% né tránh sát thương theo nhịp."},
    "High-Altitude Calm": {"name": "Tĩnh Khí Trường Đồ", "summary": "Trong những chuyến đi xa, mây lành giúp giảm mệt mỏi (+8% tốc độ di chuyển)."},
    "Body Like Drifting Cloud": {"name": "Thân Tự Phù Vân", "summary": "Mỗi lần né tránh thành công hồi 4% sinh mệnh tối đa và 4% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Ten-Thousand-Li Cloud Sea": {"name": "Vạn Lý Vân Hải", "summary": "Đầu trận nhận 2 tầng Ẩn Mây; khi đang Ẩn Mây gây thêm 25% sát thương."},
    "Nine-Heaven Cloud-Treading": {"name": "Cửu Tiêu Đạp Vân", "summary": "Tăng 25% tốc độ di chuyển và 20% né tránh; pháp quyết tiêu hao ít hơn 20% linh lực."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
