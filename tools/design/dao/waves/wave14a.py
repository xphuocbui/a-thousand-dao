#!/usr/bin/env python3
"""Wave 14a modular Dao Way definitions (8 Exotic Element Daos, Docs 207-214).

Ways:
  207. suong       — Sương Đạo (Way of Hoarfrost) [element]
  208. nhat_duong  — Dương Viêm Đạo (Way of Solar Corona) [element]
  209. dung_nham   — Dung Nham Đạo (Way of Molten Magma) [element]
  210. chuong_khi  — Chướng Khí Đạo (Way of Miasma & Blight) [element]
  211. luyen_nguc  — Minh Hỏa Đạo (Way of Ghostfire) [element]
  212. hong_thuy   — Hồng Thủy Đạo (Way of the Deluge) [element]
  213. cuong_phong — Cuồng Phong Đạo (Way of the Tempest) [element]
  214. tinh_van    — Tinh Vân Đạo (Way of Stardust) [element]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave14a import SILHOUETTES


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
    # 207. Sương Đạo — Way of Hoarfrost (element)
    # ------------------------------------------------------------------
    {
        "id": "suong",
        "name": "Sương Đạo",
        "title": "Ngân Sương Ngưng Cốt",
        "gloss": "Way of Hoarfrost",
        "summary": "Brittle hoarfrost chill slowing fast strikes, shattering exposed guards, and freezing incoming blows.",
        "category": "element",
        "accent": "#D8F3FF",
        "req": {"variants": {"bang": 30}},
        "silhouette": "sil_suong",
        "road_name": "Hàn Sương Lộ",
        "road_spec": [("resist_pct", [], 2.0)],
        "start_name": "Ngộ Sương (First Glimpse of Hoarfrost)",
        "theme_stats": [
            "resist_pct", "status_duration_pct", "defense_pct", "pierce_pct",
            "crit_damage_pct", "accuracy_pct", "block_rating", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "suong_gia", "name": "Sương Giá", "gloss": "Hoarfrost Chill",
                "small_name": "Sương Khí", "small": [("resist_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Hàn Khí Thấm Da (Biting Rime)", [("resist_pct", [], 2.5)]),
                    ("Sương Đọng Lâu (Lingering Frost)", [("status_duration_pct", [], 2.5)]),
                    ("Ngưng Kết (Frostbound)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hàn Sương Trệ Tốc (Hoarfrost Veil)", "Hoarfrost Veil", "major",
                             "When hit, apply Stagnation for 3 s (once per 1.5 s) and slow the attacker's speed."),
                "minors": [
                    eff("Lưỡi Sương Lạnh (Frostbitten Edge)", "Frostbitten Edge", "minor", "Your hits apply 1 Stagnation stack for 3 s (once per 2 s)."),
                    eff("Băng Tuyết Kéo Dài (Rime Endurance)", "Rime Endurance", "minor", "+10% status duration."),
                ],
            },
            {
                "id": "bang_khuynh", "name": "Băng Khuynh", "gloss": "Brittle Shatter",
                "small_name": "Toái Khí", "small": [("pierce_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Băng Toái (Crystalline Crack)", [("pierce_pct", [], 2.5)]),
                    ("Sương Sát (Shatter Frost)", [("crit_damage_pct", [], 3.0)]),
                    ("Phá Giáp Hàn (Frost Breach)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Toái Băng Phá Sơ Hở (Brittle Shatter)", "Brittle Shatter", "major",
                             "Hits against Stagnation or Slowed Time foes apply Exposed for 3 s (once per 3 s) and gain +18% crit damage."),
                "minors": [
                    eff("Vết Nứt Băng (Crystalline Fracture)", "Crystalline Fracture", "minor", "+10% pierce."),
                    eff("Chém Vỡ Băng (Ice-Shard Cleave)", "Ice-Shard Cleave", "minor", "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s)."),
                ],
            },
            {
                "id": "ngung_suong", "name": "Ngưng Sương", "gloss": "Condensed Rime",
                "small_name": "Ngưng Khí", "small": [("defense_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Giáp Sương (Rime Mail)", [("defense_pct", [], 2.5)]),
                    ("Băng Thuẫn (Frost Buckler)", [("block_rating", [], 2.5)]),
                    ("Tuyết Ngưng (Condensed Snow)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Băng Giáp Ngưng Sương (Rime Carapace)", "Rime Carapace", "major",
                             "At fight start gain a 12% max HP shield for 5 s; while shielded, take 12% less damage."),
                "minors": [
                    eff("Hộ Vệ Băng (Frozen Guard)", "Frozen Guard", "minor", "+8 block rating."),
                    eff("Đông Tĩnh (Rime Seclusion)", "Rime Seclusion", "minor", "+10% seclusion calm efficiency."),
                ],
            },
            {
                "id": "han_phong", "name": "Hàn Phong", "gloss": "Piercing Frostwind",
                "small_name": "Hàn Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Mắt Sương (Frost Sight)", [("accuracy_pct", [], 2.5)]),
                    ("Gió Bấc (North Wind)", [("pierce_pct", [], 2.5)]),
                    ("Tê Liệt Kinh Mạch (Numbing Gust)", [("accuracy_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Bạch Sương Trì Hoãn (Whiteout Gust)", "Whiteout Gust", "major",
                             "Every 3rd hit inflicts Slowed Time for 2 s and grants +12% accuracy."),
                "minors": [
                    eff("Nhìn Xuyên Tuyết (Snow Sight)", "Snow Sight", "minor", "+10% accuracy."),
                    eff("Đông Lạnh Linh Mạch (Chill the Pulse)", "Chill the Pulse", "minor", "Hits against Exposed foes burn 2% of their max linh lực (once per 2 s)."),
                ],
            },
            {
                "id": "tinh_suong", "name": "Tĩnh Sương", "gloss": "Still Hoarfrost",
                "small_name": "Tĩnh Khí", "small": [("status_resist_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Tâm Băng (Frost Heart)", [("status_resist_pct", [], 2.5)]),
                    ("Sương Thanh (Clear Rime)", [("resist_pct", [], 2.5)]),
                    ("Tĩnh Thần (Quiet Chill)", [("status_resist_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Vĩnh Sương Định Tâm (Permafrost Poise)", "Permafrost Poise", "major",
                             "+15% status resist; whenever you cleanse a debuff, gain a 4% max HP shield (once per 2 s)."),
                "minors": [
                    eff("Sương Lành (Hoarfrost Clarity)", "Hoarfrost Clarity", "minor", "+10% resist."),
                    eff("Băng Tan Phản Kích (Quiet Thaw)", "Quiet Thaw", "minor", "When your shield breaks, deal 40% return damage to the attacker (once per 3 s)."),
                ],
            },
        ],
        "capstones": [
            cap("bang_khuynh", "Sương Toái Phá Phong (Hoarfrost Shatter-Seal)", "Hoarfrost Shatter-Seal", "keystone",
                "Hits against Exposed foes trigger a free ice shard micro-hit (c_trig 0.35, once per 1.2 s).",
                "Your basic speed cannot exceed +15%"),
            cap("suong_gia", "Tuyệt Đối Hàn Tĩnh (Absolute Zero Stillness)", "Absolute Zero Stillness", "keystone",
                "Foes affected by Stagnation deal 18% less damage to you.",
                "Your healing taken is reduced by 15%"),
            cap("tinh_suong", "Vĩnh Băng Hộ Lũy (Eternal Rime Bastion)", "Eternal Rime Bastion", "keystone",
                "Blocking an attack inflicts Stagnation and Sundered for 3 s (once per 1.5 s) and grants a 3% max HP shield.",
                "Your evade is reduced to 0%"),
        ],
    },

    # ------------------------------------------------------------------
    # 208. Dương Viêm Đạo — Way of Solar Corona (element)
    # ------------------------------------------------------------------
    {
        "id": "nhat_duong",
        "name": "Dương Viêm Đạo",
        "title": "Thái Dương Viêm Quang",
        "gloss": "Way of Solar Corona",
        "summary": "Blinding solar corona bursts, heat haze pressure, and radiant flares that pierce shadow and stealth.",
        "category": "element",
        "accent": "#FFD166",
        "req": {"elements": {"hoa": 30}},
        "silhouette": "sil_nhat_duong",
        "road_name": "Viêm Dương Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Dương Viêm (First Glimpse of Solar Corona)",
        "theme_stats": [
            "attack_pct", "accuracy_pct", "crit_chance_pct", "crit_damage_pct",
            "resist_pen_pct", "art_speed_pct", "element_affinity_pct", "pierce_pct",
        ],
        "facets": [
            {
                "id": "quang_hoan", "name": "Quang Hoàn", "gloss": "Solar Corona",
                "small_name": "Quang Khí", "small": [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Nhật Quang (Sunlight)", [("attack_pct", [], 2.5)]),
                    ("Chói Mắt (Dazzling Ray)", [("accuracy_pct", [], 2.5)]),
                    ("Vầng Hào Quang (Corona Ring)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhật Viêm Chói Lòa (Corona Flare)", "Corona Flare", "major",
                             "Every 4 hits apply Blinded for 2 s and Heat Haze for 4 s."),
                "minors": [
                    eff("Mắt Mặt Trời (Unblinking Sun)", "Unblinking Sun", "minor", "+12% accuracy."),
                    eff("Lưỡi Quang Viêm (Radiant Edge)", "Radiant Edge", "minor", "+8% attack."),
                ],
            },
            {
                "id": "thieu_quang", "name": "Thiêu Quang", "gloss": "Searing Radiance",
                "small_name": "Viêm Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Điểm Cháy (Sunspot)", [("crit_chance_pct", [], 2.5)]),
                    ("Quang Bạo (Solar Burst)", [("crit_damage_pct", [], 3.0)]),
                    ("Nhiệt Liệt (Fierce Heat)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Thái Dương Bộc Phát (Solar Prominence)", "Solar Prominence", "major",
                             "Crits against Blinded or Heat Haze foes deal +24% crit damage."),
                "minors": [
                    eff("Tia Nắng Gắt (Sunspot Spark)", "Sunspot Spark", "minor", "+4% crit chance."),
                    eff("Ánh Nắng Thiêu (Blinding Glare)", "Blinding Glare", "minor", "Crits apply Heat Haze for 3 s (once per 1.5 s)."),
                ],
            },
            {
                "id": "pha_am", "name": "Phá Ám", "gloss": "Shadow-Piercing",
                "small_name": "Phá Khí", "small": [("resist_pen_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Xuyên Màn Đêm (Pierce the Dark)", [("resist_pen_pct", [], 2.5)]),
                    ("Thương Nắng (Sun-Lance)", [("pierce_pct", [], 2.5)]),
                    ("Chính Ngọ (High Noon)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Chính Ngọ Phá Ảnh (Noon-Day Truth)", "Noon-Day Truth", "major",
                             "Against Veiled foes, your hits cannot be evaded and gain +15% resist penetration."),
                "minors": [
                    eff("Thiêu Màn Sương (Burn the Veil)", "Burn the Veil", "minor", "When you fire an art against a Heat Haze foe, strip 1 buff (once per 2.5 s)."),
                    eff("Mũi Thương Nắng (Sunburst Lance)", "Sunburst Lance", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "nhat_tam", "name": "Nhật Tâm", "gloss": "Solar Core",
                "small_name": "Tâm Khí", "small": [("art_speed_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Nhịp Thái Dương (Solar Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Thuần Dương (Pure Yang)", [("element_affinity_pct", [], 2.5)]),
                    ("Quang Tốc (Light Speed)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhật Mạch Tuần Hoàn (Solar Pulse)", "Solar Pulse", "major",
                             "Every 3 pulses, gain +12% art speed and +10% fire damage for 3 s."),
                "minors": [
                    eff("Vòng Quay Nhật (Solar Rhythm)", "Solar Rhythm", "minor", "+8% art speed."),
                    eff("Phơi Nắng Dược Thảo (Sun-Dried Herbs)", "Sun-Dried Herbs", "minor", "+10% herb growth yield."),
                ],
            },
            {
                "id": "viem_giap", "name": "Viêm Giáp", "gloss": "Corona Mantle",
                "small_name": "Giáp Khí", "small": [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Áo Lửa (Flame Cloak)", [("resist_pen_pct", [], 2.5)]),
                    ("Nắng Cháy (Scorching Aura)", [("attack_pct", [], 2.5)]),
                    ("Dương Khí (Yang Surge)", [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Viêm Quang Hộ Thân (Radiant Mantle)", "Radiant Mantle", "major",
                             "When hit, apply Heat Haze to the attacker for 3 s and deal 25% return damage (once per 1.5 s)."),
                "minors": [
                    eff("Không Khí Nóng (Seared Air)", "Seared Air", "minor", "+10% resist penetration."),
                    eff("Dương Hồi (Warm Surge)", "Warm Surge", "minor", "When you fire an art, restore 2% max linh lực (once per 2 s)."),
                ],
            },
        ],
        "capstones": [
            cap("quang_hoan", "Chính Ngọ Chiếu Diệu (Blazing Zenith)", "Blazing Zenith", "keystone",
                "Blinded foes cannot evade your attacks and take +20% fire damage.",
                "Your max health is reduced by 10%"),
            cap("thieu_quang", "Siêu Tân Tinh Viêm (Supernova Corona)", "Supernova Corona", "keystone",
                "Every 5th hit against a Heat Haze foe triggers a free fire flare (c_trig 0.45, once per 2 s).",
                "Your evade is reduced by 15%"),
            cap("pha_am", "Thái Dương Phá Huyễn (All-Seeing Solar Eye)", "All-Seeing Solar Eye", "keystone",
                "Your hits bypass 30% of ward shields and your crits strip 1 buff (once per 2 s).",
                "Your healing taken is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 209. Dung Nham Đạo — Way of Molten Magma (element)
    # ------------------------------------------------------------------
    {
        "id": "dung_nham",
        "name": "Dung Nham Đạo",
        "title": "Địa Hỏa Dung Nham",
        "gloss": "Way of Molten Magma",
        "summary": "Crusted volcanic armor radiating heat haze, molten sunder, and heavy caldera eruptions.",
        "category": "element",
        "accent": "#FF6B35",
        "req": {"elements_any": {"hoa": 30, "tho": 30}},
        "silhouette": "sil_dung_nham",
        "road_name": "Địa Tâm Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Dung Nham (First Glimpse of Molten Magma)",
        "theme_stats": [
            "defense_pct", "khi_huyet_pct", "attack_pct", "block_rating",
            "body_shield_pct", "resist_pct", "pierce_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "nham_giap", "name": "Nham Giáp", "gloss": "Basalt Crust",
                "small_name": "Nham Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Vỏ Đá Đen (Obsidian Shell)", [("defense_pct", [], 2.5)]),
                    ("Thân Nham (Basalt Body)", [("body_shield_pct", [], 2.5)]),
                    ("Lũy Đá Nóng (Hot Rampart)", [("defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Huyền Nham Hộ Giáp (Volcanic Crust)", "Volcanic Crust", "major",
                             "At fight start and every 6 s, gain an 8% max HP shield; while shielded, take 12% less damage."),
                "minors": [
                    eff("Phiến Đá Hắc Diện (Obsidian Plate)", "Obsidian Plate", "minor", "+10% body shield."),
                    eff("Tường Xỉ (Slag Wall)", "Slag Wall", "minor", "+8 block rating."),
                ],
            },
            {
                "id": "nong_chay", "name": "Nóng Chảy", "gloss": "Molten Core",
                "small_name": "Chảy Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Sức Nặng Dung Nham (Magma Weight)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Đá (Stone-Melt)", [("pierce_pct", [], 2.5)]),
                    ("Lõi Địa Hỏa (Core Heat)", [("attack_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Dung Nham Phá Giáp (Magma Sunder)", "Magma Sunder", "major",
                             "Your hits apply Sundered and Heat Haze for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nham Thạch Nặng (Molten Weight)", "Molten Weight", "minor", "+8% attack."),
                    eff("Khe Nứt Nóng (Scorched Seam)", "Scorched Seam", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "phun_trao", "name": "Phun Trào", "gloss": "Eruption",
                "small_name": "Trào Khí", "small": [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Mạch Khí Sâu (Deep Pressure)", [("khi_huyet_pct", [], 2.5)]),
                    ("Bùng Nổ (Volcanic Burst)", [("attack_pct", [], 2.5)]),
                    ("Hỏa Sơn (Volcano Heart)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Địa Tâm Phun Trào (Caldera Rupture)", "Caldera Rupture", "major",
                             "When your shield breaks, erupt for a free fire hit (c_trig 0.5) and apply Sundered (once per 3 s)."),
                "minors": [
                    eff("Áp Lực Lòng Đất (Underground Pressure)", "Underground Pressure", "minor", "Take 6% less damage."),
                    eff("Than Hồng Phản Chấn (Cinder Vent)", "Cinder Vent", "minor", "When you block, deal 30% return damage (once per 1.5 s)."),
                ],
            },
            {
                "id": "dia_mach", "name": "Địa Mạch", "gloss": "Tectonic Vein",
                "small_name": "Mạch Khí", "small": [("resist_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Bền Bỉ Địa Tâm (Earth Endurance)", [("resist_pct", [], 2.5)]),
                    ("Nguội Chậm (Slow Cooling)", [("status_duration_pct", [], 2.5)]),
                    ("Vững Như Núi (Mountain Anchor)", [("resist_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Địa Mạch Bất Động (Tectonic Steadiness)", "Tectonic Steadiness", "major",
                             "While above 50% HP, gain +15% resist and immovable poise."),
                "minors": [
                    eff("Nhiệt Tàn Dai Dẳng (Lingering Magma)", "Lingering Magma", "minor", "+10% status duration."),
                    eff("Lò Rèn Địa Hỏa (Forge Hearth)", "Forge Hearth", "minor", "+10% artifact refining success."),
                ],
            },
            {
                "id": "tro_tan", "name": "Tro Tàn", "gloss": "Volcanic Ash",
                "small_name": "Tro Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Lớp Tro Dày (Ash Mantle)", [("defense_pct", [], 2.5)]),
                    ("Khí Tro Bền (Ash Reserve)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tro Ấm (Warm Cinder)", [("resist_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Tro Tàn Ăn Mòn (Smoldering Ash)", "Smoldering Ash", "major",
                             "When hit, apply Eroded to the attacker for 4 s (once per 2 s)."),
                "minors": [
                    eff("Phủ Tro (Ash Blanket)", "Ash Blanket", "minor", "+10% resist."),
                    eff("Than Ủ (Ember Reserve)", "Ember Reserve", "minor", "On pulse while below 40% HP, heal 2% max HP (once per 2 s)."),
                ],
            },
        ],
        "capstones": [
            cap("nham_giap", "Dung Nham Hộ Thể (Living Magma Mantle)", "Living Magma Mantle", "keystone",
                "While you have a shield, attackers take 45% return damage when they hit you (once per 0.8 s).",
                "Your basic speed is reduced by 15%"),
            cap("nong_chay", "Lò Luyện Địa Tâm (Tectonic Crucible)", "Tectonic Crucible", "keystone",
                "Against Sundered foes, your arts deal +25% damage and bypass 20% shield.",
                "Your evade is reduced to 0%"),
            cap("phun_trao", "Khai Thiên Phun Trào (World-Cracking Eruption)", "World-Cracking Eruption", "keystone",
                "Every 5th art fired triggers a molten eruption (c_trig 0.6) applying Sundered and Heat Haze.",
                "Your art linh lực cost is increased by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 210. Chướng Khí Đạo — Way of Miasma & Blight (element)
    # ------------------------------------------------------------------
    {
        "id": "chuong_khi",
        "name": "Chướng Khí Đạo",
        "title": "U Minh Chướng Lệ",
        "gloss": "Way of Miasma & Blight",
        "summary": "Toxic fogged mist choking enemy healing and stamina while spreading withering rot.",
        "category": "element",
        "accent": "#7FB069",
        "req": {"elements": {"moc": 30}},
        "silhouette": "sil_chuong_khi",
        "road_name": "Độc Chướng Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Ngộ Chướng Khí (First Glimpse of Miasma & Blight)",
        "theme_stats": [
            "status_duration_pct", "stack_effect_pct", "dan_doc_resist_pct", "evade_pct",
            "resist_pen_pct", "accuracy_pct", "healing_taken_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "suong_doc", "name": "Sương Độc", "gloss": "Toxic Fog",
                "small_name": "Chướng Khí", "small": [("status_duration_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Khói Độc Lâu Tan (Lingering Vapor)", [("status_duration_pct", [], 2.5)]),
                    ("Ẩn Thân Đầm Lầy (Swamp Step)", [("evade_pct", [], 2.0)]),
                    ("Sương Mù Đặc (Thick Fog)", [("status_duration_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Màn Chướng Độc (Miasma Shroud)", "Miasma Shroud", "major",
                             "At fight start and every 5 s, apply Fogged for 3 s; gain +10% evade against Fogged foes."),
                "minors": [
                    eff("Hơi Độc Vấn Vương (Persistent Vapor)", "Persistent Vapor", "minor", "+12% status duration."),
                    eff("Bước Đầm Lầy (Marsh Footing)", "Marsh Footing", "minor", "+6% evade."),
                ],
            },
            {
                "id": "an_mon", "name": "Ăn Mòn", "gloss": "Blighted Rot",
                "small_name": "Mòn Khí", "small": [("stack_effect_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Độc Tính Sâu (Venom Potency)", [("stack_effect_pct", [], 2.5)]),
                    ("Thấm Mòn (Corrosive Seam)", [("resist_pen_pct", [], 2.5)]),
                    ("Mục Nát (Rotting Touch)", [("stack_effect_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Chướng Lệ Mục Nát (Festering Blight)", "Festering Blight", "major",
                             "Hits against Fogged or Withering foes apply Corpse Rot for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nọc Độc Đậm (Concentrated Venom)", "Concentrated Venom", "minor", "+10% stack effect."),
                    eff("Mòn Giáp (Rotting Seam)", "Rotting Seam", "minor", "+10% resist penetration."),
                ],
            },
            {
                "id": "ngat_khi", "name": "Ngạt Khí", "gloss": "Choking Mist",
                "small_name": "Ngạt Khí", "small": [("accuracy_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Hơi Ngạt (Stifling Air)", [("status_duration_pct", [], 2.5)]),
                    ("Nhắm Trong Sương (Mist Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Khó Thở (Tight Chest)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Chướng Khí Ngạt Thở (Choking Haze)", "Choking Haze", "major",
                             "On pulse, if foe has Fogged, apply Heavy Breath for 3 s and burn 2% foe max linh lực (once per 2.5 s)."),
                "minors": [
                    eff("Héo Mòn Sinh Cơ (Stifled Recovery)", "Stifled Recovery", "minor", "Your hits apply Withering for 4 s (once per 2 s)."),
                    eff("Hít Phải Độc (Noxious Breath)", "Noxious Breath", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "doc_than", "name": "Độc Thân", "gloss": "Blighted Immunity",
                "small_name": "Độc Khí", "small": [("dan_doc_resist_pct", [], 2.0), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Kháng Độc Tố (Toxin Immunity)", [("dan_doc_resist_pct", [], 3.0)]),
                    ("Tĩnh Tâm Trước Độc (Plague Calm)", [("status_resist_pct", [], 2.5)]),
                    ("Thân Bách Độc (Blight Body)", [("dan_doc_resist_pct", [], 2.0), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Bách Độc Bất Xâm (Plague-Tempered)", "Plague-Tempered", "major",
                             "+15% status resist; whenever you cleanse a debuff, gain +8% stack effect for 4 s."),
                "minors": [
                    eff("Mật Đắng (Bitter Bile)", "Bitter Bile", "minor", "+15% poison resist."),
                    eff("Hái Độc Luyện Đan (Marsh Forager)", "Marsh Forager", "minor", "+8% alchemy success."),
                ],
            },
            {
                "id": "tan_phai", "name": "Tàn Phai", "gloss": "Withering Decay",
                "small_name": "Tàn Khí", "small": [("healing_taken_pct", [], 1.5), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Hút Sinh Lực (Rot Absorption)", [("healing_taken_pct", [], 2.5)]),
                    ("Độc Héo (Withering Bite)", [("stack_effect_pct", [], 2.5)]),
                    ("Tàn Lụi (Decay Echo)", [("status_duration_pct", [], 1.5), ("stack_effect_pct", [], 1.5)]),
                ],
                "major": eff("Hút Khí Chướng Độc (Leeching Miasma)", "Leeching Miasma", "major",
                             "When you deal tick damage, heal 1.5% max HP (once per 2 s)."),
                "minors": [
                    eff("Dưỡng Từ Độc (Rot-Fed)", "Rot-Fed", "minor", "+8% healing taken."),
                    eff("Dư Âm Tàn Phai (Dying Echo)", "Dying Echo", "minor", "Deal +12% damage against foes affected by Withering."),
                ],
            },
        ],
        "capstones": [
            cap("suong_doc", "Vạn Độc Mê Chướng (Endless Bog Miasma)", "Endless Bog Miasma", "keystone",
                "Fogged lasts 50% longer on foes and reduces their accuracy by 15%.",
                "Your direct hit damage is reduced by 12%"),
            cap("an_mon", "Ôn Dịch Sinh Hoa (Plague-Bearer's Bloom)", "Plague-Bearer's Bloom", "keystone",
                "Corpse Rot and Withering deal +25% tick damage.",
                "Your max shield capacity is reduced by 20%"),
            cap("ngat_khi", "Đầm Lầy Ngạt Thở (Suffocating Mire)", "Suffocating Mire", "keystone",
                "Foes with Heavy Breath suffer -30% healing taken and -15% linh lực regen.",
                "Your crit damage is reduced by 25%"),
        ],
    },

    # ------------------------------------------------------------------
    # 211. Minh Hỏa Đạo — Way of Ghostfire (element)
    # ------------------------------------------------------------------
    {
        "id": "luyen_nguc",
        "name": "Minh Hỏa Đạo",
        "title": "U Minh Quỷ Hỏa",
        "gloss": "Way of Ghostfire",
        "summary": "Spectral ghostfire flames searing enemy linh lực and eroding soul resistance.",
        "category": "element",
        "accent": "#72EFDD",
        "req": {"variants": {"am": 30}},
        "silhouette": "sil_luyen_nguc",
        "road_name": "Minh Hỏa Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ Minh Hỏa (First Glimpse of Ghostfire)",
        "theme_stats": [
            "x_soul", "resist_pen_pct", "crit_chance_pct", "art_speed_pct",
            "soul_res_pct", "than_thuc_pct", "status_duration_pct", "linh_luc_pct",
        ],
        "facets": [
            {
                "id": "quy_diem", "name": "Quỷ Diễm", "gloss": "Spectral Flame",
                "small_name": "Quỷ Khí", "small": [("x_soul", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Lửa U Minh (Nether Spark)", [("x_soul", [], 2.5)]),
                    ("Xuyên Hồn (Soul Breach)", [("resist_pen_pct", [], 2.5)]),
                    ("Quỷ Hỏa Lạnh (Cold Wisp)", [("x_soul", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("U Minh Quỷ Hỏa (Will-o'-the-Wisp)", "Will-o'-the-Wisp", "major",
                             "Your arts apply Ghost Fire for 4 s (once per 1.5 s), searing soul and linh lực."),
                "minors": [
                    eff("Tro Hồn Lạnh (Pale Ember)", "Pale Ember", "minor", "+10% soul damage."),
                    eff("Than Rỗng (Hollow Ash)", "Hollow Ash", "minor", "+10% resist penetration."),
                ],
            },
            {
                "id": "thieu_linh", "name": "Thiêu Linh", "gloss": "Qi-Searing",
                "small_name": "Thiêu Khí", "small": [("linh_luc_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Ngọn Bấc Hồn (Soul Wick)", [("linh_luc_pct", [], 2.5)]),
                    ("Lửa Xanh Nhanh (Blue Flare)", [("art_speed_pct", [], 2.5)]),
                    ("Đốt Linh Lực (Qi Searing)", [("art_speed_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Quỷ Hỏa Thiêu Linh (Soul-Wick Burn)", "Soul-Wick Burn", "major",
                             "Hits against Ghost Fire foes burn 3% foe max linh lực and apply Qi Disruption for 3 s (once per 2 s)."),
                "minors": [
                    eff("Lửa Lạnh Tốc Biến (Cold Blue Flame)", "Cold Blue Flame", "minor", "+8% art speed."),
                    eff("Đốm Lửa Mượn (Borrowed Spark)", "Borrowed Spark", "minor", "When you drain foe linh lực, restore 2% max linh lực (once per 1.5 s)."),
                ],
            },
            {
                "id": "diet_hon", "name": "Diệt Hồn", "gloss": "Soul-Severing",
                "small_name": "Diệt Khí", "small": [("x_soul", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Đèn Âm Phủ (Nether Glow)", [("x_soul", [], 2.5)]),
                    ("Tia Quỷ (Wisp Crit)", [("crit_chance_pct", [], 2.5)]),
                    ("Chém Thần Hồn (Soul Cleave)", [("x_soul", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("U Minh Đèn Hồn (Nether Lantern)", "Nether Lantern", "major",
                             "Your crits apply Slackened Soul for 3 s (once per 2 s), lowering foe soul resistance."),
                "minors": [
                    eff("Mũi Lửa Ma (Ghostlight Edge)", "Ghostlight Edge", "minor", "+4% crit chance."),
                    eff("Hồn Lạnh (Spirit Chill)", "Spirit Chill", "minor", "+12% soul damage."),
                ],
            },
            {
                "id": "minh_tam", "name": "Minh Tâm", "gloss": "Nether Poise",
                "small_name": "Minh Khí", "small": [("soul_res_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Hộ Hồn U Minh (Nether Ward)", [("soul_res_pct", [], 2.5)]),
                    ("Thần Thức Sáng (Lucid Wisp)", [("than_thuc_pct", [], 2.5)]),
                    ("Tâm Bất Nhiễm (Untroubled)", [("soul_res_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Đèn Dẫn Hồn (Lantern of the Dead)", "Lantern of the Dead", "major",
                             "+15% soul resist; when hit by a soul attack, apply Ghost Fire to the attacker (once per 1.5 s)."),
                "minors": [
                    eff("An Hồn (Calm Spirit)", "Calm Spirit", "minor", "+10% soul resist."),
                    eff("Minh Thức Trấn Ma (Seance Whisper)", "Seance Whisper", "minor", "+10% tâm ma resist."),
                ],
            },
            {
                "id": "linh_hoan", "name": "Linh Hoán", "gloss": "Spectral Flicker",
                "small_name": "Hoán Khí", "small": [("status_duration_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Đốm Lửa Dai (Lingering Flame)", [("status_duration_pct", [], 2.5)]),
                    ("Chớp Ma (Spectral Flash)", [("crit_chance_pct", [], 2.0)]),
                    ("Bóng Lửa (Flicker Step)", [("art_speed_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Quỷ Hỏa Lập Lòe (Flickering Pyre)", "Flickering Pyre", "major",
                             "Every 3rd soul hit refreshes Ghost Fire and deals +18% soul damage."),
                "minors": [
                    eff("Bóng Ma Vấn Vương (Lingering Wisp)", "Lingering Wisp", "minor", "+10% status duration."),
                    eff("Bước Tro (Ashen Step)", "Ashen Step", "minor", "+6% evade against foes affected by Ghost Fire."),
                ],
            },
        ],
        "capstones": [
            cap("quy_diem", "Vạn Cổ Minh Hỏa (Eternal Nether Pyre)", "Eternal Nether Pyre", "keystone",
                "Against Ghost Fire foes, your arts deal +22% soul damage.",
                "Your max health is reduced by 12%"),
            cap("thieu_linh", "Đèn Hút Linh Hỏa (Lantern of Siphoned Qi)", "Lantern of Siphoned Qi", "keystone",
                "Whenever you drain foe linh lực, restore 3% max linh lực (once per 1 s).",
                "Your healing from pills is reduced by 50%"),
            cap("diet_hon", "Bạch Diễm Phá Hồn (Soul-Rending Pale Flame)", "Soul-Rending Pale Flame", "keystone",
                "Slackened Soul lowers foe soul resist by an extra 15% and your soul hits bypass 20% shield.",
                "Your physical basic attack damage is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 212. Hồng Thủy Đạo — Way of the Deluge (element)
    # ------------------------------------------------------------------
    {
        "id": "hong_thuy",
        "name": "Hồng Thủy Đạo",
        "title": "Hồng Thủy Thao Thiên",
        "gloss": "Way of the Deluge",
        "summary": "Sweeping floodwater drowning enemy haste, washing off buffs, and surging with relentless tides.",
        "category": "element",
        "accent": "#3A86FF",
        "req": {"elements": {"thuy": 30}},
        "silhouette": "sil_hong_thuy",
        "road_name": "Hồng Lưu Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Ngộ Hồng Thủy (First Glimpse of the Deluge)",
        "theme_stats": [
            "healing_pct", "linh_luc_regen_pct", "status_duration_pct", "defense_pct",
            "pierce_pct", "khi_huyet_pct", "status_resist_pct", "art_cost_pct",
        ],
        "facets": [
            {
                "id": "cuong_luu", "name": "Cuồng Lưu", "gloss": "Surging Current",
                "small_name": "Lưu Khí", "small": [("pierce_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Sóng Xô (Rushing Wave)", [("pierce_pct", [], 2.5)]),
                    ("Dòng Chảy Sâu (Deep Current)", [("status_duration_pct", [], 2.5)]),
                    ("Thủy Thế (Tidal Force)", [("pierce_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hồng Thủy Nhấn Chìm (Tidal Undertow)", "Tidal Undertow", "major",
                             "Every 4 hits apply Drowned for 3 s, slowing enemy haste."),
                "minors": [
                    eff("Đầu Sóng (Wave Crest)", "Wave Crest", "minor", "+10% pierce."),
                    eff("Nước Sâu (Abyssal Flow)", "Abyssal Flow", "minor", "+10% status duration."),
                ],
            },
            {
                "id": "tay_tran", "name": "Tẩy Trần", "gloss": "Cleansing Flood",
                "small_name": "Tẩy Khí", "small": [("status_resist_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Suối Trong (Pure Spring)", [("status_resist_pct", [], 2.5)]),
                    ("Nước Rửa Sạch (Cleansing Tide)", [("healing_pct", [], 2.5)]),
                    ("Tâm Như Nước (Water Calm)", [("status_resist_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Hồng Lưu Tẩy Trược (Wash Away)", "Wash Away", "major",
                             "When you fire an art, strip 1 buff from the foe and cleanse 1 debuff from yourself (once per 2.5 s)."),
                "minors": [
                    eff("Tuyền Thủy (Clear Spring)", "Clear Spring", "minor", "+10% status resist."),
                    eff("Nước Ngọt Dịu (Flooded Calm)", "Flooded Calm", "minor", "+10% healing."),
                ],
            },
            {
                "id": "ngap_lut", "name": "Ngập Lụt", "gloss": "Drowning Depth",
                "small_name": "Ngập Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Sức Nặng Biển Sâu (Sunken Weight)", [("defense_pct", [], 2.5)]),
                    ("Hồ Chứa Khí (Tidal Reservoir)", [("khi_huyet_pct", [], 2.5)]),
                    ("Biển Lặng (Deep Sea)", [("defense_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Uyên Hải Áp Đảo (Abyssal Swell)", "Abyssal Swell", "major",
                             "Against Drowned foes, your hits apply Heavy Breath for 3 s (once per 2 s) and you take 10% less damage."),
                "minors": [
                    eff("Đáy Biển (Ocean Floor)", "Ocean Floor", "minor", "Take 6% less damage."),
                    eff("Hải Lượng (Oceanic Volume)", "Oceanic Volume", "minor", "+8% resist."),
                ],
            },
            {
                "id": "trien_mien", "name": "Triền Miên", "gloss": "Endless Tide",
                "small_name": "Triền Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("art_cost_pct", [], 1.5)],
                "notables": [
                    ("Dòng Suối Bất Tận (Steady Brook)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tiết Thủy (Fluid Cost)", [("art_cost_pct", [], 2.5)]),
                    ("Thủy Triều Lên (Rising Tide)", [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Triều Bất Tận (Ebb and Flow)", "Ebb and Flow", "major",
                             "+15% linh lực regen; every 5 s gain a 6% max HP tidal shield."),
                "minors": [
                    eff("Mạch Nước Ngầm (Underground Stream)", "Underground Stream", "minor", "+10% linh lực regen."),
                    eff("Thuận Dòng (River Navigation)", "River Navigation", "minor", "+10% travel speed."),
                ],
            },
            {
                "id": "vo_bo", "name": "Vỡ Bờ", "gloss": "Breaking the Levee",
                "small_name": "Vỡ Khí", "small": [("healing_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Đợt Sóng Dâng (Crest Surge)", [("healing_pct", [], 2.5)]),
                    ("Thủy Đao (Water-Cut)", [("pierce_pct", [], 2.5)]),
                    ("Phá Đê (Breach Wave)", [("pierce_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hồng Thủy Phá Đê (Levee Breach)", "Levee Breach", "major",
                             "Whenever you strip a foe buff, unleash a free water surge hit (c_trig 0.4, once per 2 s)."),
                "minors": [
                    eff("Sóng Bạc Đầu (Whitecap)", "Whitecap", "minor", "+8% healing."),
                    eff("Sóng Cắt Đá (Tidal Shear)", "Tidal Shear", "minor", "+8% armor penetration."),
                ],
            },
        ],
        "capstones": [
            cap("cuong_luu", "Thao Thiên Hồng Thủy (World-Drowning Deluge)", "World-Drowning Deluge", "keystone",
                "Drowned foes deal 12% less damage and take +15% water damage from your arts.",
                "Your crit chance cannot exceed 25%"),
            cap("tay_tran", "Đại Giang Tẩy Tịnh (Grand River Purification)", "Grand River Purification", "keystone",
                "Every 6 s, automatically strip 1 buff from the foe and cleanse 1 debuff from yourself.",
                "Your single-hit damage is reduced by 15%"),
            cap("ngap_lut", "Bất Diệt Hải Triều (Undying Sea-Tide)", "Undying Sea-Tide", "keystone",
                "When reduced below 35% HP, gain an 18% max HP shield and apply Drowned for 4 s (once per fight).",
                "Cannot use fire-element arts"),
        ],
    },

    # ------------------------------------------------------------------
    # 213. Cuồng Phong Đạo — Way of the Tempest (element)
    # ------------------------------------------------------------------
    {
        "id": "cuong_phong",
        "name": "Cuồng Phong Đạo",
        "title": "Cửu Tiêu Cuồng Phong",
        "gloss": "Way of the Tempest",
        "summary": "Howling wind-shear crits disrupting slow heavy casts with blinding speed and gale evasion.",
        "category": "element",
        "accent": "#A8DADC",
        "req": {"variants": {"phong": 30}},
        "silhouette": "sil_cuong_phong",
        "road_name": "Cuồng Phong Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Cuồng Phong (First Glimpse of the Tempest)",
        "theme_stats": [
            "basic_speed_pct", "art_speed_pct", "crit_chance_pct", "crit_damage_pct",
            "evade_pct", "accuracy_pct", "escape_pct", "pierce_pct",
        ],
        "facets": [
            {
                "id": "phong_nhan", "name": "Phong Nhận", "gloss": "Wind-Shear",
                "small_name": "Nhận Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Gió Bén (Razor Gust)", [("crit_chance_pct", [], 2.5)]),
                    ("Lốc Xoáy Sắc (Keen Squall)", [("crit_damage_pct", [], 3.0)]),
                    ("Phong Thiết (Wind Cleave)", [("crit_chance_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Cuồng Phong Xé Gió (Gale Shear)", "Gale Shear", "major",
                             "Your crits apply Rift for 3 s (once per 1.5 s) and deal +18% crit damage."),
                "minors": [
                    eff("Lưỡi Gió Mỏng (Thin Gust)", "Thin Gust", "minor", "+4% crit chance."),
                    eff("Gió Giật Mạnh (Sharp Squall)", "Sharp Squall", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "cuong_bao", "name": "Cuồng Bão", "gloss": "Tempest Disruption",
                "small_name": "Bão Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Nhịp Gió Gầm (Howling Tempo)", [("basic_speed_pct", [], 2.5)]),
                    ("Cơn Giông Bất Ngờ (Sudden Squall)", [("art_speed_pct", [], 2.5)]),
                    ("Phong Tốc (Gale Speed)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Bão Tố Đoạn Ngâm (Eye-Wall Silence)", "Eye-Wall Silence", "major",
                             "When the foe fires an art, your next hit applies Silence for 1.5 s (once per 4 s)."),
                "minors": [
                    eff("Tiếng Gió Rít (Howling Wind)", "Howling Wind", "minor", "+10% basic speed."),
                    eff("Bão Cuốn (Squall Surge)", "Squall Surge", "minor", "+10% art speed."),
                ],
            },
            {
                "id": "nhe_gio", "name": "Nhẹ Gió", "gloss": "Gale Step",
                "small_name": "Khinh Khí", "small": [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Nương Gió (Wind-Borne)", [("evade_pct", [], 2.5)]),
                    ("Thoát Thân Như Gió (Gale Escape)", [("escape_pct", [], 2.5)]),
                    ("Lướt Gió (Wind Glide)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Ngự Phong Bất Định (Ride the Whirlwind)", "Ride the Whirlwind", "major",
                             "At fight start gain +20% opening haste; evading grants +10% crit chance for 3 s."),
                "minors": [
                    eff("Cánh Gió (Wind Wing)", "Wind Wing", "minor", "+6% evade."),
                    eff("Thuận Phong Hành (Swift Gale)", "Swift Gale", "minor", "+10% travel speed."),
                ],
            },
            {
                "id": "xuyen_van", "name": "Xuyên Vân", "gloss": "Cloud-Splitting",
                "small_name": "Vân Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Trời Quang (Clear Sky)", [("accuracy_pct", [], 2.5)]),
                    ("Lưỡi Gió Xuyên Mây (Wind-Blade)", [("pierce_pct", [], 2.5)]),
                    ("Nhắm Theo Gió (Wind-Guided)", [("accuracy_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Luồng Khí Xuyên Mây (Jetstream Pierce)", "Jetstream Pierce", "major",
                             "Gain +15% pierce and +12% accuracy."),
                "minors": [
                    eff("Mắt Bão (Storm Eye)", "Storm Eye", "minor", "+10% accuracy."),
                    eff("Xé Mây (Cloud Tear)", "Cloud Tear", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "hoi_phong", "name": "Hồi Phong", "gloss": "Cyclonic Return",
                "small_name": "Hồi Khí", "small": [("basic_speed_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Gió Thuận (Tailwind)", [("basic_speed_pct", [], 2.5)]),
                    ("Xoáy Tròn (Vortex Turn)", [("evade_pct", [], 2.0)]),
                    ("Gió Hồi (Draft Return)", [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vòng Xoáy Hồi Phong (Cyclone Echo)", "Cyclone Echo", "major",
                             "Every 5th hit triggers a wind-shear micro-hit (c_trig 0.35)."),
                "minors": [
                    eff("Sức Gió Đẩy (Gale Tailwind)", "Gale Tailwind", "minor", "+8% basic speed."),
                    eff("Hút Gió Hồi Khí (Draft Recovery)", "Draft Recovery", "minor", "Your crits restore 1.5% max linh lực (once per 1.2 s)."),
                ],
            },
        ],
        "capstones": [
            cap("phong_nhan", "Cửu Tiêu Phong Nhận (Nine-Heavens Wind-Shear)", "Nine-Heavens Wind-Shear", "keystone",
                "Against Rift foes, your crits deal +25% crit damage.",
                "Your max health is reduced by 12%"),
            cap("cuong_bao", "Bão Tố Phá Pháp (Stormfront Rupture)", "Stormfront Rupture", "keystone",
                "When you apply Silence or hit a Silenced foe, strip 1 buff (once per 3 s).",
                "Your defense and block rating are reduced by 20%"),
            cap("nhe_gio", "Vô Ảnh Cuồng Phong (Untouchable Sky-Gale)", "Untouchable Sky-Gale", "keystone",
                "After evading an attack, your next hit is a guaranteed crit (once per 2.5 s).",
                "Cannot gain shields from arts or gear"),
        ],
    },

    # ------------------------------------------------------------------
    # 214. Tinh Vân Đạo — Way of Stardust (element)
    # ------------------------------------------------------------------
    {
        "id": "tinh_van",
        "name": "Tinh Vân Đạo",
        "title": "Ngân Hà Tinh Vân",
        "gloss": "Way of Stardust",
        "summary": "Luminous astral shimmer scattering micro-hits, serene regeneration, and starlight poise.",
        "category": "element",
        "accent": "#E0AAFF",
        "req": {},
        "silhouette": "sil_tinh_van",
        "road_name": "Tinh Vân Lộ",
        "road_spec": [("linh_luc_regen_pct", [], 2.0)],
        "start_name": "Ngộ Tinh Vân (First Glimpse of Stardust)",
        "theme_stats": [
            "linh_luc_regen_pct", "health_regen_pct", "evade_pct", "status_resist_pct",
            "art_speed_pct", "cultivation_speed_pct", "dao_tam", "co_duyen_pct",
        ],
        "facets": [
            {
                "id": "tinh_quang", "name": "Tinh Quang", "gloss": "Starlight Shimmer",
                "small_name": "Quang Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Màn Tinh Vân (Nebula Veil)", [("evade_pct", [], 2.0)]),
                    ("Nhịp Ánh Sao (Starlight Cadence)", [("art_speed_pct", [], 2.5)]),
                    ("Lấp Lánh (Star Glint)", [("evade_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Quang Tán Ảnh (Astral Scatter)", "Astral Scatter", "major",
                             "When you evade an attack, scatter a starlight micro-hit (c_trig 0.28, once per 1.2 s)."),
                "minors": [
                    eff("Sương Sao Mờ (Starry Mist)", "Starry Mist", "minor", "+6% evade."),
                    eff("Ánh Sao Nhẹ (Starlight Pace)", "Starlight Pace", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "ngan_ha", "name": "Ngân Hà", "gloss": "Serene Milky Way",
                "small_name": "Hà Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Sương Sao Dưỡng Thân (Dew of Stars)", [("health_regen_pct", [], 2.5)]),
                    ("Mạch Ngân Hà (Astral Wellspring)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tĩnh Thủy Tinh Hà (Starry River)", [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Ngân Hà Dưỡng Tĩnh (Stardust Tide)", "Stardust Tide", "major",
                             "+15% HP regen and +15% linh lực regen; every 4 s cleanse 1 debuff while above 50% linh lực."),
                "minors": [
                    eff("Giọt Sao Mai (Morning Star Dew)", "Morning Star Dew", "minor", "+10% HP regen."),
                    eff("Suối Tinh Tú (Star Spring)", "Star Spring", "minor", "+10% linh lực regen."),
                ],
            },
            {
                "id": "tinh_tran", "name": "Tinh Trần", "gloss": "Stardust Motes",
                "small_name": "Trần Khí", "small": [("status_resist_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tâm Tĩnh Như Sao (Serene Mind)", [("status_resist_pct", [], 2.5)]),
                    ("Đạo Tâm Tinh Tú (Astral Poise)", [("dao_tam", [], 2.5)]),
                    ("Ngắm Sao Tĩnh Tu (Star-Gazing)", [("cultivation_speed_pct", [], 2.0)]),
                ],
                "major": eff("Tinh Trần Tụ Hội (Luminous Dust)", "Luminous Dust", "major",
                             "Each art fired grants 1 Stardust stack (cap 5); at 5 stacks, consume to heal 6% max HP and gain a 6% max HP shield."),
                "minors": [
                    eff("Bụi Sao Tĩnh Lặng (Quiet Dust)", "Quiet Dust", "minor", "+10% status resist."),
                    eff("Quán Tinh Tu Luyện (Astral Meditation)", "Astral Meditation", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "huyen_tinh", "name": "Huyền Tinh", "gloss": "Astral Mirage",
                "small_name": "Huyền Khí", "small": [("evade_pct", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Sao Định Mệnh (Fated Star)", [("co_duyen_pct", [], 2.5)]),
                    ("Bước Ánh Sao (Shimmering Step)", [("evade_pct", [], 2.0)]),
                    ("Ảo Ảnh Tinh Tú (Mirage Poise)", [("status_resist_pct", [], 1.5), ("co_duyen_pct", [], 1.5)]),
                ],
                "major": eff("Huyễn Tinh Hóa Ảnh (Star-Veil Mirage)", "Star-Veil Mirage", "major",
                             "At fight start summon 1 decoy; evading restores 2% max HP (once per 2 s)."),
                "minors": [
                    eff("Duyên Tinh Tú (Starlit Fortune)", "Starlit Fortune", "minor", "+8% cơ duyên."),
                    eff("Ánh Mờ Né Đòn (Nebula Dodge)", "Nebula Dodge", "minor", "+6% evade."),
                ],
            },
            {
                "id": "tinh_van_hoi", "name": "Tinh Vân Hội", "gloss": "Nebula Convergence",
                "small_name": "Hội Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Quỹ Đạo Tĩnh (Quiet Orbit)", [("art_speed_pct", [], 2.5)]),
                    ("Tinh Lực Dồi Dào (Starry Reserve)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hội Tụ Ánh Sao (Star Convergence)", [("art_speed_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Vân Cộng Hưởng (Nebula Resonance)", "Nebula Resonance", "major",
                             "Every 3rd art fires an extra astral mote (c_trig 0.35) and restores 3% max linh lực."),
                "minors": [
                    eff("Vòng Xoay Sao (Orbit Cadence)", "Orbit Cadence", "minor", "+8% art speed."),
                    eff("Phúc Tinh Dưỡng Mạch (Star-Blessed)", "Star-Blessed", "minor", "+10% healing."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_quang", "Mưa Sao Băng Lấp Lánh (Meteor-Shower Shimmer)", "Meteor-Shower Shimmer", "keystone",
                "Your astral micro-hits apply Blinded for 1.5 s (once per 2.5 s) and deal +20% damage.",
                "Your physical basic attack damage is reduced by 15%"),
            cap("ngan_ha", "Bất Tử Tinh Hà Điện (Immortal Nebula Sanctuary)", "Immortal Nebula Sanctuary", "keystone",
                "While above 70% HP, gain +25% HP regen, +25% linh lực regen, and +15% status resist.",
                "Your crit damage is reduced by 15%"),
            cap("tinh_tran", "Vũ Trụ Tinh Trần Hội (Cosmic Dust Convergence)", "Cosmic Dust Convergence", "keystone",
                "Consuming 5 Stardust stacks also triggers 2 rapid astral micro-hits (c_trig 0.30 each).",
                "Your max shield cannot exceed 25% of max HP"),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("suong", "Hoarfrost Shatter-Seal"), ("nhat_duong", "Blazing Zenith")),
    (("dung_nham", "Living Magma Mantle"), ("hong_thuy", "World-Drowning Deluge")),
    (("chuong_khi", "Endless Bog Miasma"), ("tinh_van", "Immortal Nebula Sanctuary")),
    (("luyen_nguc", "Eternal Nether Pyre"), ("cuong_phong", "Nine-Heavens Wind-Shear")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("suong", "Eternal Rime Bastion"): (["block"], ["evade"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 207. suong ===
    "Hoarfrost Veil": _dao_eff(
        "suong",
        "When hit, apply Stagnation for 3 s (once per 1.5 s) and slow the attacker's speed.",
        [{"id": "eff:Hoarfrost Veil", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}}]}],
    ),
    "Frostbitten Edge": _dao_eff(
        "suong",
        "Your hits apply 1 Stagnation stack for 3 s (once per 2 s).",
        [{"id": "eff:Frostbitten Edge", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}}]}],
    ),
    "Rime Endurance": _dao_eff(
        "suong",
        "+10% status duration.",
        [{"id": "eff:Rime Endurance", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Brittle Shatter": _dao_eff(
        "suong",
        "Hits against Stagnation or Slowed Time foes apply Exposed for 3 s (once per 3 s) and gain +18% crit damage.",
        [
            {"id": "eff:Brittle Shatter expose", "on": "hit_landed", "limit": {"cooldown": 3.0},
             "if": [{"read": "foe.status.stagnation", "op": ">=", "value": 1}],
             "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Brittle Shatter crit", "on": "always",
             "if": [{"read": "foe.status.stagnation", "op": ">=", "value": 1}],
             "do": [{"mod": {"crit_mult": 18}}]},
        ],
    ),
    "Crystalline Fracture": _dao_eff(
        "suong",
        "+10% pierce.",
        [{"id": "eff:Crystalline Fracture", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Ice-Shard Cleave": _dao_eff(
        "suong",
        "Your crits apply 1 Sundered stack for 4 s (once per 1.5 s).",
        [{"id": "eff:Ice-Shard Cleave", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Rime Carapace": _dao_eff(
        "suong",
        "At fight start gain a 12% max HP shield for 5 s; while shielded, take 12% less damage.",
        [
            {"id": "eff:Rime Carapace start", "on": "fight_start",
             "do": [{"shield": {"share": 0.12, "for": 5}}]},
            {"id": "eff:Rime Carapace def", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"dampen_taken": 12}}]},
        ],
    ),
    "Frozen Guard": _dao_eff(
        "suong",
        "+8 block rating.",
        [{"id": "eff:Frozen Guard", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Rime Seclusion": _world_eff(
        "suong",
        "+10% seclusion calm efficiency.",
        "seclusion",
    ),
    "Whiteout Gust": _dao_eff(
        "suong",
        "Every 3rd hit inflicts Slowed Time for 2 s and grants +12% accuracy.",
        [
            {"id": "eff:Whiteout Gust cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "suong_gust_cnt", "add": 1}}]},
            {"id": "eff:Whiteout Gust proc", "on": "hit_landed",
             "if": [{"read": "own.counter.suong_gust_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "suong_gust_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Whiteout Gust acc", "on": "always",
             "do": [{"mod": {"acc": 12}}]},
        ],
        counters=[{"id": "suong_gust_cnt", "cap": 3}],
    ),
    "Snow Sight": _dao_eff(
        "suong",
        "+10% accuracy.",
        [{"id": "eff:Snow Sight", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Chill the Pulse": _dao_eff(
        "suong",
        "Hits against Exposed foes burn 2% of their max linh lực (once per 2 s).",
        [{"id": "eff:Chill the Pulse", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
          "do": [{"burn_qi": {"of": "qi_max", "share": 0.02}}]}],
    ),
    "Permafrost Poise": _dao_eff(
        "suong",
        "+15% status resist; whenever you cleanse a debuff, gain a 4% max HP shield (once per 2 s).",
        [
            {"id": "eff:Permafrost Poise res", "on": "always", "do": [{"mod": {"status_resist": 15}}]},
            {"id": "eff:Permafrost Poise shd", "on": "cleansed", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"share": 0.04, "for": 4}}]},
        ],
    ),
    "Hoarfrost Clarity": _dao_eff(
        "suong",
        "+10% resist.",
        [{"id": "eff:Hoarfrost Clarity", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Quiet Thaw": _dao_eff(
        "suong",
        "When your shield breaks, deal 40% return damage to the attacker (once per 3 s).",
        [{"id": "eff:Quiet Thaw", "on": "shield_broken", "limit": {"cooldown": 3.0},
          "do": [{"return_damage": {"share": 0.4}}]}],
    ),
    "Hoarfrost Shatter-Seal": _dao_eff(
        "suong",
        "Hits against Exposed foes trigger a free ice shard micro-hit (c_trig 0.35, once per 1.2 s).",
        [{"id": "eff:Hoarfrost Shatter-Seal", "on": "hit_landed", "limit": {"cooldown": 1.2},
          "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
          "do": [{"free_hit": {"c_trig": 0.35, "tags": ["ice"]}}]}],
    ),
    "Absolute Zero Stillness": _dao_eff(
        "suong",
        "Foes affected by Stagnation deal 18% less damage to you.",
        [{"id": "eff:Absolute Zero Stillness", "on": "always",
          "if": [{"read": "foe.status.stagnation", "op": ">=", "value": 1}],
          "do": [{"mod": {"dampen_taken": 18}}]}],
    ),
    "Eternal Rime Bastion": _dao_eff(
        "suong",
        "Blocking an attack inflicts Stagnation and Sundered for 3 s (once per 1.5 s) and grants a 3% max HP shield.",
        [{"id": "eff:Eternal Rime Bastion", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}},
                 {"shield": {"share": 0.03, "for": 4}}]}],
    ),

    # === 208. nhat_duong ===
    "Corona Flare": _dao_eff(
        "nhat_duong",
        "Every 4 hits apply Blinded for 2 s and Heat Haze for 4 s.",
        [
            {"id": "eff:Corona Flare cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "nhat_duong_flare_cnt", "add": 1}}]},
            {"id": "eff:Corona Flare proc", "on": "hit_landed",
             "if": [{"read": "own.counter.nhat_duong_flare_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "nhat_duong_flare_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}},
                    {"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "nhat_duong_flare_cnt", "cap": 4}],
    ),
    "Unblinking Sun": _dao_eff(
        "nhat_duong",
        "+12% accuracy.",
        [{"id": "eff:Unblinking Sun", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Radiant Edge": _dao_eff(
        "nhat_duong",
        "+8% attack.",
        [{"id": "eff:Radiant Edge", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Solar Prominence": _dao_eff(
        "nhat_duong",
        "Crits against Blinded or Heat Haze foes deal +24% crit damage.",
        [{"id": "eff:Solar Prominence", "on": "always",
          "if": [{"read": "foe.status.heat_haze", "op": ">=", "value": 1}],
          "do": [{"mod": {"crit_mult": 24}}]}],
    ),
    "Sunspot Spark": _dao_eff(
        "nhat_duong",
        "+4% crit chance.",
        [{"id": "eff:Sunspot Spark", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Blinding Glare": _dao_eff(
        "nhat_duong",
        "Crits apply Heat Haze for 3 s (once per 1.5 s).",
        [{"id": "eff:Blinding Glare", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 3}}]}],
    ),
    "Noon-Day Truth": _dao_eff(
        "nhat_duong",
        "Against Veiled foes, your hits cannot be evaded and gain +15% resist penetration.",
        [{"id": "eff:Noon-Day Truth", "on": "always",
          "if": [{"read": "foe.status.veiled", "op": ">=", "value": 1}],
          "do": [{"mod": {"no_evade": 1, "pen": 15}}]}],
    ),
    "Burn the Veil": _dao_eff(
        "nhat_duong",
        "When you fire an art against a Heat Haze foe, strip 1 buff (once per 2.5 s).",
        [{"id": "eff:Burn the Veil", "on": "art_fired", "limit": {"cooldown": 2.5},
          "if": [{"read": "foe.status.heat_haze", "op": ">=", "value": 1}],
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}}]}],
    ),
    "Sunburst Lance": _dao_eff(
        "nhat_duong",
        "+10% pierce.",
        [{"id": "eff:Sunburst Lance", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Solar Pulse": _dao_eff(
        "nhat_duong",
        "Every 3 pulses, gain +12% art speed and +10% fire damage for 3 s.",
        [
            {"id": "eff:Solar Pulse cnt", "on": "pulse",
             "do": [{"counter": {"id": "nhat_duong_pulse_cnt", "add": 1}}]},
            {"id": "eff:Solar Pulse mod", "on": "always",
             "if": [{"read": "own.counter.nhat_duong_pulse_cnt", "op": ">=", "value": 3}],
             "do": [{"mod": {"art_speed": 12, "dmg_more": 10, "element": "fire"}}]},
        ],
        counters=[{"id": "nhat_duong_pulse_cnt", "cap": 3}],
    ),
    "Solar Rhythm": _dao_eff(
        "nhat_duong",
        "+8% art speed.",
        [{"id": "eff:Solar Rhythm", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Sun-Dried Herbs": _world_eff(
        "nhat_duong",
        "+10% herb growth yield.",
        "herb_field",
    ),
    "Radiant Mantle": _dao_eff(
        "nhat_duong",
        "When hit, apply Heat Haze to the attacker for 3 s and deal 25% return damage (once per 1.5 s).",
        [{"id": "eff:Radiant Mantle", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 3}},
                 {"return_damage": {"share": 0.25}}]}],
    ),
    "Seared Air": _dao_eff(
        "nhat_duong",
        "+10% resist penetration.",
        [{"id": "eff:Seared Air", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Warm Surge": _dao_eff(
        "nhat_duong",
        "When you fire an art, restore 2% max linh lực (once per 2 s).",
        [{"id": "eff:Warm Surge", "on": "art_fired", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Blazing Zenith": _dao_eff(
        "nhat_duong",
        "Blinded foes cannot evade your attacks and take +20% fire damage.",
        [{"id": "eff:Blazing Zenith", "on": "always",
          "if": [{"read": "foe.status.blinded", "op": ">=", "value": 1}],
          "do": [{"mod": {"no_evade": 1, "dmg_more": 20, "element": "fire"}}]}],
    ),
    "Supernova Corona": _dao_eff(
        "nhat_duong",
        "Every 5th hit against a Heat Haze foe triggers a free fire flare (c_trig 0.45, once per 2 s).",
        [
            {"id": "eff:Supernova Corona cnt", "on": "hit_landed",
             "if": [{"read": "foe.status.heat_haze", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "nhat_duong_nova_cnt", "add": 1}}]},
            {"id": "eff:Supernova Corona fire", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.nhat_duong_nova_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "nhat_duong_nova_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.45, "tags": ["fire"]}}]},
        ],
        counters=[{"id": "nhat_duong_nova_cnt", "cap": 5}],
    ),
    "All-Seeing Solar Eye": _dao_eff(
        "nhat_duong",
        "Your hits bypass 30% of ward shields and your crits strip 1 buff (once per 2 s).",
        [
            {"id": "eff:All-Seeing Solar Eye bypass", "on": "always", "do": [{"mod": {"bypass": 30}}]},
            {"id": "eff:All-Seeing Solar Eye strip", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}}]},
        ],
    ),

    # === 209. dung_nham ===
    "Volcanic Crust": _dao_eff(
        "dung_nham",
        "At fight start and every 6 s, gain an 8% max HP shield; while shielded, take 12% less damage.",
        [
            {"id": "eff:Volcanic Crust start", "on": "fight_start",
             "do": [{"shield": {"share": 0.08, "for": 5}}]},
            {"id": "eff:Volcanic Crust pulse", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"share": 0.08, "for": 5}}]},
            {"id": "eff:Volcanic Crust def", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
             "do": [{"mod": {"dampen_taken": 12}}]},
        ],
    ),
    "Obsidian Plate": _dao_eff(
        "dung_nham",
        "+10% body shield.",
        [{"id": "eff:Obsidian Plate", "on": "always", "do": [{"mod": {"body_stops_chaos": 1}}]}],
    ),
    "Slag Wall": _dao_eff(
        "dung_nham",
        "+8 block rating.",
        [{"id": "eff:Slag Wall", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Magma Sunder": _dao_eff(
        "dung_nham",
        "Your hits apply Sundered and Heat Haze for 4 s (once per 2 s).",
        [{"id": "eff:Magma Sunder", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                 {"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]}],
    ),
    "Molten Weight": _dao_eff(
        "dung_nham",
        "+8% attack.",
        [{"id": "eff:Molten Weight", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Scorched Seam": _dao_eff(
        "dung_nham",
        "+10% pierce.",
        [{"id": "eff:Scorched Seam", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Caldera Rupture": _dao_eff(
        "dung_nham",
        "When your shield breaks, erupt for a free fire hit (c_trig 0.5) and apply Sundered (once per 3 s).",
        [{"id": "eff:Caldera Rupture", "on": "shield_broken", "limit": {"cooldown": 3.0},
          "do": [{"free_hit": {"c_trig": 0.5, "tags": ["fire"]}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Underground Pressure": _dao_eff(
        "dung_nham",
        "Take 6% less damage.",
        [{"id": "eff:Underground Pressure", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Cinder Vent": _dao_eff(
        "dung_nham",
        "When you block, deal 30% return damage (once per 1.5 s).",
        [{"id": "eff:Cinder Vent", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"share": 0.3}}]}],
    ),
    "Tectonic Steadiness": _dao_eff(
        "dung_nham",
        "While above 50% HP, gain +15% resist and immovable poise.",
        [{"id": "eff:Tectonic Steadiness", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"resist": 15, "unmoved": 1}}]}],
    ),
    "Lingering Magma": _dao_eff(
        "dung_nham",
        "+10% status duration.",
        [{"id": "eff:Lingering Magma", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Forge Hearth": _world_eff(
        "dung_nham",
        "+10% artifact refining success.",
        "refining",
    ),
    "Smoldering Ash": _dao_eff(
        "dung_nham",
        "When hit, apply Eroded to the attacker for 4 s (once per 2 s).",
        [{"id": "eff:Smoldering Ash", "on": "was_hit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]}],
    ),
    "Ash Blanket": _dao_eff(
        "dung_nham",
        "+10% resist.",
        [{"id": "eff:Ash Blanket", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Ember Reserve": _dao_eff(
        "dung_nham",
        "On pulse while below 40% HP, heal 2% max HP (once per 2 s).",
        [{"id": "eff:Ember Reserve", "on": "pulse", "limit": {"cooldown": 2.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
          "do": [{"heal": {"share": 0.02}}]}],
    ),
    "Living Magma Mantle": _dao_eff(
        "dung_nham",
        "While you have a shield, attackers take 45% return damage when they hit you (once per 0.8 s).",
        [{"id": "eff:Living Magma Mantle", "on": "was_hit", "limit": {"cooldown": 0.8},
          "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
          "do": [{"return_damage": {"share": 0.45}}]}],
    ),
    "Tectonic Crucible": _dao_eff(
        "dung_nham",
        "Against Sundered foes, your arts deal +25% damage and bypass 20% shield.",
        [{"id": "eff:Tectonic Crucible", "on": "always",
          "if": [{"read": "foe.status.sundered", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 25, "bypass": 20, "for": "art"}}]}],
    ),
    "World-Cracking Eruption": _dao_eff(
        "dung_nham",
        "Every 5th art fired triggers a molten eruption (c_trig 0.6) applying Sundered and Heat Haze.",
        [
            {"id": "eff:World-Cracking Eruption cnt", "on": "art_fired",
             "do": [{"counter": {"id": "dung_nham_erupt_cnt", "add": 1}}]},
            {"id": "eff:World-Cracking Eruption fire", "on": "art_fired",
             "if": [{"read": "own.counter.dung_nham_erupt_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "dung_nham_erupt_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.6, "tags": ["fire"]}},
                    {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}},
                    {"status": {"target": "foe", "id": "heat_haze", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "dung_nham_erupt_cnt", "cap": 5}],
    ),

    # === 210. chuong_khi ===
    "Miasma Shroud": _dao_eff(
        "chuong_khi",
        "At fight start and every 5 s, apply Fogged for 3 s; gain +10% evade against Fogged foes.",
        [
            {"id": "eff:Miasma Shroud start", "on": "fight_start",
             "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Miasma Shroud pulse", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Miasma Shroud evade", "on": "always",
             "if": [{"read": "foe.status.fogged", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 10}}]},
        ],
    ),
    "Persistent Vapor": _dao_eff(
        "chuong_khi",
        "+12% status duration.",
        [{"id": "eff:Persistent Vapor", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Marsh Footing": _dao_eff(
        "chuong_khi",
        "+6% evade.",
        [{"id": "eff:Marsh Footing", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Festering Blight": _dao_eff(
        "chuong_khi",
        "Hits against Fogged or Withering foes apply Corpse Rot for 4 s (once per 2 s).",
        [{"id": "eff:Festering Blight", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.fogged", "op": ">=", "value": 1}],
          "do": [{"status": {"target": "foe", "id": "corpse_rot", "stacks": 1, "dur": 4}}]}],
    ),
    "Concentrated Venom": _dao_eff(
        "chuong_khi",
        "+10% stack effect.",
        [{"id": "eff:Concentrated Venom", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Rotting Seam": _dao_eff(
        "chuong_khi",
        "+10% resist penetration.",
        [{"id": "eff:Rotting Seam", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Choking Haze": _dao_eff(
        "chuong_khi",
        "On pulse, if foe has Fogged, apply Heavy Breath for 3 s and burn 2% foe max linh lực (once per 2.5 s).",
        [{"id": "eff:Choking Haze", "on": "pulse", "limit": {"cooldown": 2.5},
          "if": [{"read": "foe.status.fogged", "op": ">=", "value": 1}],
          "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "dur": 3}},
                 {"burn_qi": {"of": "qi_max", "share": 0.02}}]}],
    ),
    "Stifled Recovery": _dao_eff(
        "chuong_khi",
        "Your hits apply Withering for 4 s (once per 2 s).",
        [{"id": "eff:Stifled Recovery", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 4}}]}],
    ),
    "Noxious Breath": _dao_eff(
        "chuong_khi",
        "+10% accuracy.",
        [{"id": "eff:Noxious Breath", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Plague-Tempered": _dao_eff(
        "chuong_khi",
        "+15% status resist; whenever you cleanse a debuff, gain +8% stack effect for 4 s.",
        [
            {"id": "eff:Plague-Tempered res", "on": "always", "do": [{"mod": {"status_resist": 15}}]},
            {"id": "eff:Plague-Tempered cnt", "on": "cleansed",
             "do": [{"counter": {"id": "chuong_khi_cleanse_cnt", "add": 1}}]},
            {"id": "eff:Plague-Tempered mod", "on": "always",
             "if": [{"read": "own.counter.chuong_khi_cleanse_cnt", "op": ">=", "value": 1}],
             "do": [{"mod": {"stack_more": 8}}]},
        ],
        counters=[{"id": "chuong_khi_cleanse_cnt", "cap": 1}],
    ),
    "Bitter Bile": _dao_eff(
        "chuong_khi",
        "+15% status resist.",
        [{"id": "eff:Bitter Bile", "on": "always", "do": [{"mod": {"status_resist": 15}}]}],
    ),
    "Marsh Forager": _world_eff(
        "chuong_khi",
        "+8% alchemy success.",
        "alchemy",
    ),
    "Leeching Miasma": _dao_eff(
        "chuong_khi",
        "When you deal tick damage, heal 1.5% max HP (once per 2 s).",
        [{"id": "eff:Leeching Miasma", "on": "tick_dealt", "limit": {"cooldown": 2.0},
          "do": [{"heal": {"share": 0.015}}]}],
    ),
    "Rot-Fed": _dao_eff(
        "chuong_khi",
        "+8% healing taken.",
        [{"id": "eff:Rot-Fed", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}],
    ),
    "Dying Echo": _dao_eff(
        "chuong_khi",
        "Deal +12% damage against foes affected by Withering.",
        [{"id": "eff:Dying Echo", "on": "always",
          "if": [{"read": "foe.status.withering", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Endless Bog Miasma": _dao_eff(
        "chuong_khi",
        "Fogged lasts 50% longer on foes and reduces their accuracy by 15%.",
        [{"id": "eff:Endless Bog Miasma", "on": "always", "do": [{"mod": {"status_dur": 50}}]}],
    ),
    "Plague-Bearer's Bloom": _dao_eff(
        "chuong_khi",
        "Corpse Rot and Withering deal +25% tick damage.",
        [{"id": "eff:Plague-Bearer's Bloom", "on": "always",
          "if": [{"read": "foe.status.corpse_rot", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 25}}]}],
    ),
    "Suffocating Mire": _dao_eff(
        "chuong_khi",
        "Foes with Heavy Breath suffer -30% healing taken and -15% linh lực regen.",
        [{"id": "eff:Suffocating Mire", "on": "always",
          "if": [{"read": "foe.status.heavy_breath", "op": ">=", "value": 1}],
          "do": [{"mod": {"heal_taken": -30}}]}],
    ),

    # === 211. luyen_nguc ===
    "Will-o'-the-Wisp": _dao_eff(
        "luyen_nguc",
        "Your arts apply Ghost Fire for 4 s (once per 1.5 s), searing soul and linh lực.",
        [{"id": "eff:Will-o'-the-Wisp", "on": "art_fired", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 4}}]}],
    ),
    "Pale Ember": _dao_eff(
        "luyen_nguc",
        "+10% soul damage.",
        [{"id": "eff:Pale Ember", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Hollow Ash": _dao_eff(
        "luyen_nguc",
        "+10% resist penetration.",
        [{"id": "eff:Hollow Ash", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Soul-Wick Burn": _dao_eff(
        "luyen_nguc",
        "Hits against Ghost Fire foes burn 3% foe max linh lực and apply Qi Disruption for 3 s (once per 2 s).",
        [{"id": "eff:Soul-Wick Burn", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.ghost_fire", "op": ">=", "value": 1}],
          "do": [{"burn_qi": {"of": "qi_max", "share": 0.03}},
                 {"status": {"target": "foe", "id": "qi_disruption", "stacks": 1, "dur": 3}}]}],
    ),
    "Cold Blue Flame": _dao_eff(
        "luyen_nguc",
        "+8% art speed.",
        [{"id": "eff:Cold Blue Flame", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Borrowed Spark": _dao_eff(
        "luyen_nguc",
        "When you drain foe linh lực, restore 2% max linh lực (once per 1.5 s).",
        [{"id": "eff:Borrowed Spark", "on": "qi_drained", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Nether Lantern": _dao_eff(
        "luyen_nguc",
        "Your crits apply Slackened Soul for 3 s (once per 2 s), lowering foe soul resistance.",
        [{"id": "eff:Nether Lantern", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "slackened_soul", "stacks": 1, "dur": 3}}]}],
    ),
    "Ghostlight Edge": _dao_eff(
        "luyen_nguc",
        "+4% crit chance.",
        [{"id": "eff:Ghostlight Edge", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Spirit Chill": _dao_eff(
        "luyen_nguc",
        "+12% soul damage.",
        [{"id": "eff:Spirit Chill", "on": "always", "do": [{"mod": {"x_soul": 12}}]}],
    ),
    "Lantern of the Dead": _dao_eff(
        "luyen_nguc",
        "+15% soul resist; when hit by a soul attack, apply Ghost Fire to the attacker (once per 1.5 s).",
        [
            {"id": "eff:Lantern of the Dead res", "on": "always", "do": [{"mod": {"soul_res": 15}}]},
            {"id": "eff:Lantern of the Dead ret", "on": "soul_taken", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Calm Spirit": _dao_eff(
        "luyen_nguc",
        "+10% soul resist.",
        [{"id": "eff:Calm Spirit", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Seance Whisper": _world_eff(
        "luyen_nguc",
        "+10% tâm ma resist.",
        "tam_ma",
    ),
    "Flickering Pyre": _dao_eff(
        "luyen_nguc",
        "Every 3rd soul hit refreshes Ghost Fire and deals +18% soul damage.",
        [
            {"id": "eff:Flickering Pyre cnt", "on": "soul_hit",
             "do": [{"counter": {"id": "luyen_nguc_soul_cnt", "add": 1}}]},
            {"id": "eff:Flickering Pyre proc", "on": "soul_hit",
             "if": [{"read": "own.counter.luyen_nguc_soul_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "luyen_nguc_soul_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "ghost_fire", "stacks": 1, "dur": 4}},
                    {"mod": {"x_soul": 18, "for": 1}}]},
        ],
        counters=[{"id": "luyen_nguc_soul_cnt", "cap": 3}],
    ),
    "Lingering Wisp": _dao_eff(
        "luyen_nguc",
        "+10% status duration.",
        [{"id": "eff:Lingering Wisp", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Ashen Step": _dao_eff(
        "luyen_nguc",
        "+6% evade against foes affected by Ghost Fire.",
        [{"id": "eff:Ashen Step", "on": "always",
          "if": [{"read": "foe.status.ghost_fire", "op": ">=", "value": 1}],
          "do": [{"mod": {"evade": 6}}]}],
    ),
    "Eternal Nether Pyre": _dao_eff(
        "luyen_nguc",
        "Against Ghost Fire foes, your arts deal +22% soul damage.",
        [{"id": "eff:Eternal Nether Pyre", "on": "always",
          "if": [{"read": "foe.status.ghost_fire", "op": ">=", "value": 1}],
          "do": [{"mod": {"x_soul": 22, "for": "art"}}]}],
    ),
    "Lantern of Siphoned Qi": _dao_eff(
        "luyen_nguc",
        "Whenever you drain foe linh lực, restore 3% max linh lực (once per 1 s).",
        [{"id": "eff:Lantern of Siphoned Qi", "on": "qi_drained", "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"share": 0.03}}]}],
    ),
    "Soul-Rending Pale Flame": _dao_eff(
        "luyen_nguc",
        "Slackened Soul lowers foe soul resist by an extra 15% and your soul hits bypass 20% shield.",
        [{"id": "eff:Soul-Rending Pale Flame", "on": "always",
          "if": [{"read": "foe.status.slackened_soul", "op": ">=", "value": 1}],
          "do": [{"mod": {"foe_soul_res": -15, "bypass": 20}}]}],
    ),

    # === 212. hong_thuy ===
    "Tidal Undertow": _dao_eff(
        "hong_thuy",
        "Every 4 hits apply Drowned for 3 s, slowing enemy haste.",
        [
            {"id": "eff:Tidal Undertow cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "hong_thuy_hit_cnt", "add": 1}}]},
            {"id": "eff:Tidal Undertow proc", "on": "hit_landed",
             "if": [{"read": "own.counter.hong_thuy_hit_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "hong_thuy_hit_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "hong_thuy_hit_cnt", "cap": 4}],
    ),
    "Wave Crest": _dao_eff(
        "hong_thuy",
        "+10% pierce.",
        [{"id": "eff:Wave Crest", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Abyssal Flow": _dao_eff(
        "hong_thuy",
        "+10% status duration.",
        [{"id": "eff:Abyssal Flow", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Wash Away": _dao_eff(
        "hong_thuy",
        "When you fire an art, strip 1 buff from the foe and cleanse 1 debuff from yourself (once per 2.5 s).",
        [{"id": "eff:Wash Away", "on": "art_fired", "limit": {"cooldown": 2.5},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]}],
    ),
    "Clear Spring": _dao_eff(
        "hong_thuy",
        "+10% status resist.",
        [{"id": "eff:Clear Spring", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Flooded Calm": _dao_eff(
        "hong_thuy",
        "+10% healing.",
        [{"id": "eff:Flooded Calm", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Abyssal Swell": _dao_eff(
        "hong_thuy",
        "Against Drowned foes, your hits apply Heavy Breath for 3 s (once per 2 s) and you take 10% less damage.",
        [
            {"id": "eff:Abyssal Swell hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "foe.status.drowned", "op": ">=", "value": 1}],
             "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Abyssal Swell def", "on": "always",
             "if": [{"read": "foe.status.drowned", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 10}}]},
        ],
    ),
    "Ocean Floor": _dao_eff(
        "hong_thuy",
        "Take 6% less damage.",
        [{"id": "eff:Ocean Floor", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Oceanic Volume": _dao_eff(
        "hong_thuy",
        "+8% resist.",
        [{"id": "eff:Oceanic Volume", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Ebb and Flow": _dao_eff(
        "hong_thuy",
        "+15% linh lực regen; every 5 s gain a 6% max HP tidal shield.",
        [
            {"id": "eff:Ebb and Flow regen", "on": "always", "do": [{"mod": {"regen": 15}}]},
            {"id": "eff:Ebb and Flow shd", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"shield": {"share": 0.06, "for": 4}}]},
        ],
    ),
    "Underground Stream": _dao_eff(
        "hong_thuy",
        "+10% linh lực regen.",
        [{"id": "eff:Underground Stream", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "River Navigation": _world_eff(
        "hong_thuy",
        "+10% travel speed.",
        "travel",
    ),
    "Levee Breach": _dao_eff(
        "hong_thuy",
        "Whenever you strip a foe buff, unleash a free water surge hit (c_trig 0.4, once per 2 s).",
        [{"id": "eff:Levee Breach", "on": "art_fired", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.drowned", "op": ">=", "value": 1}],
          "do": [{"free_hit": {"c_trig": 0.4, "tags": ["water"]}}]}],
    ),
    "Whitecap": _dao_eff(
        "hong_thuy",
        "+8% healing.",
        [{"id": "eff:Whitecap", "on": "always", "do": [{"mod": {"healing": 8}}]}],
    ),
    "Tidal Shear": _dao_eff(
        "hong_thuy",
        "+8% armor penetration.",
        [{"id": "eff:Tidal Shear", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "World-Drowning Deluge": _dao_eff(
        "hong_thuy",
        "Drowned foes deal 12% less damage and take +15% water damage from your arts.",
        [{"id": "eff:World-Drowning Deluge", "on": "always",
          "if": [{"read": "foe.status.drowned", "op": ">=", "value": 1}],
          "do": [{"mod": {"dampen_taken": 12, "dmg_more": 15, "element": "water"}}]}],
    ),
    "Grand River Purification": _dao_eff(
        "hong_thuy",
        "Every 6 s, automatically strip 1 buff from the foe and cleanse 1 debuff from yourself.",
        [{"id": "eff:Grand River Purification", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]}],
    ),
    "Undying Sea-Tide": _dao_eff(
        "hong_thuy",
        "When reduced below 35% HP, gain an 18% max HP shield and apply Drowned for 4 s (once per fight).",
        [{"id": "eff:Undying Sea-Tide", "on": "was_hit", "limit": {"per_fight": 1},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.35}],
          "do": [{"shield": {"share": 0.18, "for": 5}},
                 {"status": {"target": "foe", "id": "drowned", "stacks": 1, "dur": 4}}]}],
    ),

    # === 213. cuong_phong ===
    "Gale Shear": _dao_eff(
        "cuong_phong",
        "Your crits apply Rift for 3 s (once per 1.5 s) and deal +18% crit damage.",
        [
            {"id": "eff:Gale Shear rift", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"status": {"target": "foe", "id": "rift", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Gale Shear crit", "on": "always",
             "do": [{"mod": {"crit_mult": 18}}]},
        ],
    ),
    "Thin Gust": _dao_eff(
        "cuong_phong",
        "+4% crit chance.",
        [{"id": "eff:Thin Gust", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Sharp Squall": _dao_eff(
        "cuong_phong",
        "+12% crit damage.",
        [{"id": "eff:Sharp Squall", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Eye-Wall Silence": _dao_eff(
        "cuong_phong",
        "When the foe fires an art, your next hit applies Silence for 1.5 s (once per 4 s).",
        [{"id": "eff:Eye-Wall Silence", "on": "foe_art_fired", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}}]}],
    ),
    "Howling Wind": _dao_eff(
        "cuong_phong",
        "+10% basic speed.",
        [{"id": "eff:Howling Wind", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Squall Surge": _dao_eff(
        "cuong_phong",
        "+10% art speed.",
        [{"id": "eff:Squall Surge", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Ride the Whirlwind": _dao_eff(
        "cuong_phong",
        "At fight start gain +20% opening haste; evading grants +10% crit chance for 3 s.",
        [
            {"id": "eff:Ride the Whirlwind start", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 20}}]},
            {"id": "eff:Ride the Whirlwind evade", "on": "evaded",
             "do": [{"mod": {"crit": 10, "for": 2}}]},
        ],
    ),
    "Wind Wing": _dao_eff(
        "cuong_phong",
        "+6% evade.",
        [{"id": "eff:Wind Wing", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Swift Gale": _world_eff(
        "cuong_phong",
        "+10% travel speed.",
        "travel",
    ),
    "Jetstream Pierce": _dao_eff(
        "cuong_phong",
        "Gain +15% pierce and +12% accuracy.",
        [{"id": "eff:Jetstream Pierce", "on": "always", "do": [{"mod": {"pierce": 15, "acc": 12}}]}],
    ),
    "Storm Eye": _dao_eff(
        "cuong_phong",
        "+10% accuracy.",
        [{"id": "eff:Storm Eye", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Cloud Tear": _dao_eff(
        "cuong_phong",
        "+10% pierce.",
        [{"id": "eff:Cloud Tear", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Cyclone Echo": _dao_eff(
        "cuong_phong",
        "Every 5th hit triggers a wind-shear micro-hit (c_trig 0.35).",
        [
            {"id": "eff:Cyclone Echo cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "cuong_phong_echo_cnt", "add": 1}}]},
            {"id": "eff:Cyclone Echo fire", "on": "hit_landed",
             "if": [{"read": "own.counter.cuong_phong_echo_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "cuong_phong_echo_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.35, "tags": ["wind"]}}]},
        ],
        counters=[{"id": "cuong_phong_echo_cnt", "cap": 5}],
    ),
    "Gale Tailwind": _dao_eff(
        "cuong_phong",
        "+8% basic speed.",
        [{"id": "eff:Gale Tailwind", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Draft Recovery": _dao_eff(
        "cuong_phong",
        "Your crits restore 1.5% max linh lực (once per 1.2 s).",
        [{"id": "eff:Draft Recovery", "on": "crit", "limit": {"cooldown": 1.2},
          "do": [{"gain_qi": {"share": 0.015}}]}],
    ),
    "Nine-Heavens Wind-Shear": _dao_eff(
        "cuong_phong",
        "Against Rift foes, your crits deal +25% crit damage.",
        [{"id": "eff:Nine-Heavens Wind-Shear", "on": "always",
          "if": [{"read": "foe.status.rift", "op": ">=", "value": 1}],
          "do": [{"mod": {"crit_mult": 25}}]}],
    ),
    "Stormfront Rupture": _dao_eff(
        "cuong_phong",
        "When you apply Silence or hit a Silenced foe, strip 1 buff (once per 3 s).",
        [{"id": "eff:Stormfront Rupture", "on": "hit_landed", "limit": {"cooldown": 3.0},
          "if": [{"read": "foe.status.silence", "op": ">=", "value": 1}],
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}}]}],
    ),
    "Untouchable Sky-Gale": _dao_eff(
        "cuong_phong",
        "After evading an attack, your next hit is a guaranteed crit (once per 2.5 s).",
        [{"id": "eff:Untouchable Sky-Gale", "on": "evaded", "limit": {"cooldown": 2.5},
          "do": [{"mod": {"sure_crit": 1, "for": 1}}]}],
    ),

    # === 214. tinh_van ===
    "Astral Scatter": _dao_eff(
        "tinh_van",
        "When you evade an attack, scatter a starlight micro-hit (c_trig 0.28, once per 1.2 s).",
        [{"id": "eff:Astral Scatter", "on": "evaded", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c_trig": 0.28, "tags": ["light"]}}]}],
    ),
    "Starry Mist": _dao_eff(
        "tinh_van",
        "+6% evade.",
        [{"id": "eff:Starry Mist", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Starlight Pace": _dao_eff(
        "tinh_van",
        "+8% art speed.",
        [{"id": "eff:Starlight Pace", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Stardust Tide": _dao_eff(
        "tinh_van",
        "+15% HP regen and +15% linh lực regen; every 4 s cleanse 1 debuff while above 50% linh lực.",
        [
            {"id": "eff:Stardust Tide regen", "on": "always", "do": [{"mod": {"hregen": 15, "regen": 15}}]},
            {"id": "eff:Stardust Tide cleanse", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),
    "Morning Star Dew": _dao_eff(
        "tinh_van",
        "+10% HP regen.",
        [{"id": "eff:Morning Star Dew", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Star Spring": _dao_eff(
        "tinh_van",
        "+10% linh lực regen.",
        [{"id": "eff:Star Spring", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Luminous Dust": _dao_eff(
        "tinh_van",
        "Each art fired grants 1 Stardust stack (cap 5); at 5 stacks, consume to heal 6% max HP and gain a 6% max HP shield.",
        [
            {"id": "eff:Luminous Dust add", "on": "art_fired",
             "do": [{"counter": {"id": "tinh_van_dust_cnt", "add": 1}}]},
            {"id": "eff:Luminous Dust burst", "on": "art_fired",
             "if": [{"read": "own.counter.tinh_van_dust_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tinh_van_dust_cnt", "set": 0}},
                    {"heal": {"share": 0.06}},
                    {"shield": {"share": 0.06, "for": 5}}]},
        ],
        counters=[{"id": "tinh_van_dust_cnt", "cap": 5}],
    ),
    "Quiet Dust": _dao_eff(
        "tinh_van",
        "+10% status resist.",
        [{"id": "eff:Quiet Dust", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Astral Meditation": _world_eff(
        "tinh_van",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Star-Veil Mirage": _dao_eff(
        "tinh_van",
        "At fight start summon 1 decoy; evading restores 2% max HP (once per 2 s).",
        [
            {"id": "eff:Star-Veil Mirage start", "on": "fight_start", "do": [{"decoy": {"n": 1}}]},
            {"id": "eff:Star-Veil Mirage heal", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.02}}]},
        ],
    ),
    "Starlit Fortune": _world_eff(
        "tinh_van",
        "+8% cơ duyên.",
        "world",
    ),
    "Nebula Dodge": _dao_eff(
        "tinh_van",
        "+6% evade.",
        [{"id": "eff:Nebula Dodge", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Nebula Resonance": _dao_eff(
        "tinh_van",
        "Every 3rd art fires an extra astral mote (c_trig 0.35) and restores 3% max linh lực.",
        [
            {"id": "eff:Nebula Resonance cnt", "on": "art_fired",
             "do": [{"counter": {"id": "tinh_van_res_cnt", "add": 1}}]},
            {"id": "eff:Nebula Resonance fire", "on": "art_fired",
             "if": [{"read": "own.counter.tinh_van_res_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tinh_van_res_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.35, "tags": ["light"]}},
                    {"gain_qi": {"share": 0.03}}]},
        ],
        counters=[{"id": "tinh_van_res_cnt", "cap": 3}],
    ),
    "Orbit Cadence": _dao_eff(
        "tinh_van",
        "+8% art speed.",
        [{"id": "eff:Orbit Cadence", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Star-Blessed": _dao_eff(
        "tinh_van",
        "+10% healing.",
        [{"id": "eff:Star-Blessed", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Meteor-Shower Shimmer": _dao_eff(
        "tinh_van",
        "Your astral micro-hits apply Blinded for 1.5 s (once per 2.5 s) and deal +20% damage.",
        [{"id": "eff:Meteor-Shower Shimmer", "on": "hit_landed", "limit": {"cooldown": 2.5},
          "if": [{"read": "foe.status.blinded", "op": "==", "value": 0}],
          "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 1.5}},
                 {"mod": {"dmg_more": 20, "element": "light"}}]}],
    ),
    "Immortal Nebula Sanctuary": _dao_eff(
        "tinh_van",
        "While above 70% HP, gain +25% HP regen, +25% linh lực regen, and +15% status resist.",
        [{"id": "eff:Immortal Nebula Sanctuary", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.7}],
          "do": [{"mod": {"hregen": 25, "regen": 25, "status_resist": 15}}]}],
    ),
    "Cosmic Dust Convergence": _dao_eff(
        "tinh_van",
        "Consuming 5 Stardust stacks also triggers 2 rapid astral micro-hits (c_trig 0.30 each).",
        [{"id": "eff:Cosmic Dust Convergence", "on": "art_fired", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.counter.tinh_van_dust_cnt", "op": ">=", "value": 4}],
          "do": [{"free_hit": {"c_trig": 0.3, "tags": ["light"]}},
                 {"free_hit": {"c_trig": 0.3, "tags": ["light"]}}]}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "suong": {
        "name": "Sương Đạo",
        "title": "Ngân Sương Ngưng Cốt",
        "gloss": "Đạo của Sương Giá",
        "summary": "Hàn sương làm chậm đòn đánh nhanh, phá tan thế sơ hở giòn vỡ và ngưng kết giáp băng.",
    },
    "nhat_duong": {
        "name": "Dương Viêm Đạo",
        "title": "Thái Dương Viêm Quang",
        "gloss": "Đạo của Nhật Viêm",
        "summary": "Quang hoàn chói lòa gây chói mắt và nóng bức, xuyên thủng ẩn thân và bóng tối.",
    },
    "dung_nham": {
        "name": "Dung Nham Đạo",
        "title": "Địa Hỏa Dung Nham",
        "gloss": "Đạo của Dung Nham",
        "summary": "Lớp giáp đá núi lửa tỏa nhiệt nóng bức, phá giáp và phun trào dữ dội khi vỡ thuẫn.",
    },
    "chuong_khi": {
        "name": "Chướng Khí Đạo",
        "title": "U Minh Chướng Lệ",
        "gloss": "Đạo của Chướng Khí",
        "summary": "Màn sương độc mù mịt bóp nghẹt hồi phục và linh lực địch, lan truyền héo mòn.",
    },
    "luyen_nguc": {
        "name": "Minh Hỏa Đạo",
        "title": "U Minh Quỷ Hỏa",
        "gloss": "Đạo của Minh Hỏa",
        "summary": "Ngọn lửa quỷ u minh thiêu đốt linh lực và bào mòn kháng thần hồn của đối thủ.",
    },
    "hong_thuy": {
        "name": "Hồng Thủy Đạo",
        "title": "Hồng Thủy Thao Thiên",
        "gloss": "Đạo của Hồng Thủy",
        "summary": "Dòng lũ cuồn cuộn nhấn chìm tốc độ, gột rửa tầng tăng cường và dâng trào hộ thuẫn.",
    },
    "cuong_phong": {
        "name": "Cuồng Phong Đạo",
        "title": "Cửu Tiêu Cuồng Phong",
        "gloss": "Đạo của Cuồng Phong",
        "summary": "Phong nhận bạo kích cắt gió phá pháp quyết chậm chạp bằng tốc độ và né tránh.",
    },
    "tinh_van": {
        "name": "Tinh Vân Đạo",
        "title": "Ngân Hà Tinh Vân",
        "gloss": "Đạo của Tinh Vân",
        "summary": "Ánh sao lấp lánh tán xạ đòn phụ, hồi phục tĩnh tại và giữ đạo tâm thanh minh.",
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
    # suong
    "Hoarfrost Veil": {"name": "Hàn Sương Trệ Tốc", "summary": "Khi bị đánh trúng, gây 1 tầng Ngưng Trệ trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Frostbitten Edge": {"name": "Lưỡi Sương Lạnh", "summary": "Đòn đánh gây 1 tầng Ngưng Trệ trong 3 giây (tối đa mỗi 2 giây)."},
    "Rime Endurance": {"name": "Băng Tuyết Kéo Dài", "summary": "Tăng 10% thời gian hiệu lực trạng thái."},
    "Brittle Shatter": {"name": "Toái Băng Phá Sơ Hở", "summary": "Đánh vào địch đang Ngưng Trệ gây Sơ Hở trong 3 giây (tối đa mỗi 3 giây) và tăng 18% sát thương bạo kích."},
    "Crystalline Fracture": {"name": "Vết Nứt Băng", "summary": "Tăng 10% xuyên thủng."},
    "Ice-Shard Cleave": {"name": "Chém Vỡ Băng", "summary": "Bạo kích gây 1 tầng Phá Giáp trong 4 giây (tối đa mỗi 1,5 giây)."},
    "Rime Carapace": {"name": "Băng Giáp Ngưng Sương", "summary": "Đầu trận nhận hộ thuẫn bằng 12% sinh lực tối đa trong 5 giây; khi có hộ thuẫn giảm 12% sát thương gánh chịu."},
    "Frozen Guard": {"name": "Hộ Vệ Băng", "summary": "Tăng 8 điểm đỡ gạt."},
    "Rime Seclusion": {"name": "Đông Tĩnh", "summary": "Tăng 10% hiệu quả bế quan tĩnh tâm."},
    "Whiteout Gust": {"name": "Bạch Sương Trì Hoãn", "summary": "Mỗi đòn thứ 3 gây Trì Hoãn trong 2 giây và tăng 12% độ chính xác."},
    "Snow Sight": {"name": "Nhìn Xuyên Tuyết", "summary": "Tăng 10% độ chính xác."},
    "Chill the Pulse": {"name": "Đông Lạnh Linh Mạch", "summary": "Đánh vào địch đang Sơ Hở đốt 2% linh lực tối đa của địch (tối đa mỗi 2 giây)."},
    "Permafrost Poise": {"name": "Vĩnh Sương Định Tâm", "summary": "Tăng 15% kháng trạng thái; khi thanh tẩy bất lợi nhận hộ thuẫn 4% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Hoarfrost Clarity": {"name": "Sương Lành", "summary": "Tăng 10% kháng."},
    "Quiet Thaw": {"name": "Băng Tan Phản Kích", "summary": "Khi hộ thuẫn vỡ, phản lại 40% sát thương cho kẻ tấn công (tối đa mỗi 3 giây)."},
    "Hoarfrost Shatter-Seal": {"name": "Sương Toái Phá Phong", "summary": "Đánh vào địch đang Sơ Hở phóng thêm một mảnh băng phụ (tối đa mỗi 1,2 giây)."},
    "Absolute Zero Stillness": {"name": "Tuyệt Đối Hàn Tĩnh", "summary": "Địch đang bị Ngưng Trệ gây ít hơn 18% sát thương lên ngươi."},
    "Eternal Rime Bastion": {"name": "Vĩnh Băng Hộ Lũy", "summary": "Đỡ gạt thành công gây Ngưng Trệ và Phá Giáp 3 giây (tối đa mỗi 1,5 giây), đồng thời nhận hộ thuẫn 3% sinh lực."},
    # nhat_duong
    "Corona Flare": {"name": "Nhật Viêm Chói Lòa", "summary": "Mỗi 4 đòn trúng gây Chói Mắt 2 giây và Nóng Bức 4 giây."},
    "Unblinking Sun": {"name": "Mắt Mặt Trời", "summary": "Tăng 12% độ chính xác."},
    "Radiant Edge": {"name": "Lưỡi Quang Viêm", "summary": "Tăng 8% công kích."},
    "Solar Prominence": {"name": "Thái Dương Bộc Phát", "summary": "Bạo kích lên địch đang Nóng Bức gây thêm 24% sát thương bạo kích."},
    "Sunspot Spark": {"name": "Tia Nắng Gắt", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Blinding Glare": {"name": "Ánh Nắng Thiêu", "summary": "Bạo kích gây Nóng Bức trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Noon-Day Truth": {"name": "Chính Ngọ Phá Ảnh", "summary": "Đòn đánh lên địch đang Ẩn Thân không thể bị né tránh và tăng 15% xuyên kháng."},
    "Burn the Veil": {"name": "Thiêu Màn Sương", "summary": "Khi thi triển pháp quyết lên địch đang Nóng Bức, tước 1 tầng tăng cường (tối đa mỗi 2,5 giây)."},
    "Sunburst Lance": {"name": "Mũi Thương Nắng", "summary": "Tăng 10% xuyên thủng."},
    "Solar Pulse": {"name": "Nhật Mạch Tuần Hoàn", "summary": "Sau 3 nhịp, tăng 12% tốc độ thi triển và 10% sát thương hỏa."},
    "Solar Rhythm": {"name": "Vòng Quay Nhật", "summary": "Tăng 8% tốc độ thi triển."},
    "Sun-Dried Herbs": {"name": "Phơi Nắng Dược Thảo", "summary": "Tăng 10% sản lượng sinh trưởng linh thảo."},
    "Radiant Mantle": {"name": "Viêm Quang Hộ Thân", "summary": "Khi bị đánh trúng, gây Nóng Bức 3 giây và phản lại 25% sát thương (tối đa mỗi 1,5 giây)."},
    "Seared Air": {"name": "Không Khí Nóng", "summary": "Tăng 10% xuyên kháng."},
    "Warm Surge": {"name": "Dương Hồi", "summary": "Khi thi triển pháp quyết, hồi phục 2% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Blazing Zenith": {"name": "Chính Ngọ Chiếu Diệu", "summary": "Địch bị Chói Mắt không thể né đòn của ngươi và chịu thêm 20% sát thương hỏa."},
    "Supernova Corona": {"name": "Siêu Tân Tinh Viêm", "summary": "Mỗi 5 đòn trúng địch đang Nóng Bức kích hoạt một tia lửa phụ (tối đa mỗi 2 giây)."},
    "All-Seeing Solar Eye": {"name": "Thái Dương Phá Huyễn", "summary": "Đòn đánh bỏ qua 30% hộ tráo và bạo kích tước 1 tầng tăng cường (tối đa mỗi 2 giây)."},
    # dung_nham
    "Volcanic Crust": {"name": "Huyền Nham Hộ Giáp", "summary": "Đầu trận và mỗi 6 giây nhận hộ thuẫn 8% sinh lực tối đa; khi có hộ thuẫn giảm 12% sát thương gánh chịu."},
    "Obsidian Plate": {"name": "Phiến Đá Hắc Diện", "summary": "Thân thể cản được đòn hỗn độn."},
    "Slag Wall": {"name": "Tường Xỉ", "summary": "Tăng 8 điểm đỡ gạt."},
    "Magma Sunder": {"name": "Dung Nham Phá Giáp", "summary": "Đòn đánh gây Phá Giáp và Nóng Bức trong 4 giây (tối đa mỗi 2 giây)."},
    "Molten Weight": {"name": "Nham Thạch Nặng", "summary": "Tăng 8% công kích."},
    "Scorched Seam": {"name": "Khe Nứt Nóng", "summary": "Tăng 10% xuyên thủng."},
    "Caldera Rupture": {"name": "Địa Tâm Phun Trào", "summary": "Khi hộ thuẫn vỡ, phun trào một đòn hỏa phụ và gây Phá Giáp (tối đa mỗi 3 giây)."},
    "Underground Pressure": {"name": "Áp Lực Lòng Đất", "summary": "Giảm 6% sát thương gánh chịu."},
    "Cinder Vent": {"name": "Than Hồng Phản Chấn", "summary": "Khi đỡ gạt, phản lại 30% sát thương (tối đa mỗi 1,5 giây)."},
    "Tectonic Steadiness": {"name": "Địa Mạch Bất Động", "summary": "Khi trên 50% sinh lực, tăng 15% kháng và giữ thế đứng bất động."},
    "Lingering Magma": {"name": "Nhiệt Tàn Dai Dẳng", "summary": "Tăng 10% thời gian hiệu lực trạng thái."},
    "Forge Hearth": {"name": "Lò Rèn Địa Hỏa", "summary": "Tăng 10% tỷ lệ luyện khí thành công."},
    "Smoldering Ash": {"name": "Tro Tàn Ăn Mòn", "summary": "Khi bị đánh trúng, gây Xói Mòn cho kẻ tấn công trong 4 giây (tối đa mỗi 2 giây)."},
    "Ash Blanket": {"name": "Phủ Tro", "summary": "Tăng 10% kháng."},
    "Ember Reserve": {"name": "Than Ủ", "summary": "Mỗi nhịp khi dưới 40% sinh lực, hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Living Magma Mantle": {"name": "Dung Nham Hộ Thể", "summary": "Khi có hộ thuẫn, kẻ tấn công chịu 45% sát thương phản lại (tối đa mỗi 0,8 giây)."},
    "Tectonic Crucible": {"name": "Lò Luyện Địa Tâm", "summary": "Pháp quyết lên địch đang Phá Giáp gây thêm 25% sát thương và bỏ qua 20% hộ thuẫn."},
    "World-Cracking Eruption": {"name": "Khai Thiên Phun Trào", "summary": "Mỗi pháp quyết thứ 5 kích hoạt một đợt phun trào hỏa phụ gây Phá Giáp và Nóng Bức."},
    # chuong_khi
    "Miasma Shroud": {"name": "Màn Chướng Độc", "summary": "Đầu trận và mỗi 5 giây gây Mù Sương 3 giây; tăng 10% né tránh trước địch bị Mù Sương."},
    "Persistent Vapor": {"name": "Hơi Độc Vấn Vương", "summary": "Tăng 12% thời gian hiệu lực trạng thái."},
    "Marsh Footing": {"name": "Bước Đầm Lầy", "summary": "Tăng 6% né tránh."},
    "Festering Blight": {"name": "Chướng Lệ Mục Nát", "summary": "Đánh vào địch đang Mù Sương gây Thi Hủ trong 4 giây (tối đa mỗi 2 giây)."},
    "Concentrated Venom": {"name": "Nọc Độc Đậm", "summary": "Tăng 10% hiệu quả tầng trạng thái."},
    "Rotting Seam": {"name": "Mòn Giáp", "summary": "Tăng 10% xuyên kháng."},
    "Choking Haze": {"name": "Chướng Khí Ngạt Thở", "summary": "Mỗi nhịp nếu địch bị Mù Sương, gây Khó Thở 3 giây và đốt 2% linh lực tối đa của địch (tối đa mỗi 2,5 giây)."},
    "Stifled Recovery": {"name": "Héo Mòn Sinh Cơ", "summary": "Đòn đánh gây Héo Mòn trong 4 giây (tối đa mỗi 2 giây)."},
    "Noxious Breath": {"name": "Hít Phải Độc", "summary": "Tăng 10% độ chính xác."},
    "Plague-Tempered": {"name": "Bách Độc Bất Xâm", "summary": "Tăng 15% kháng trạng thái; khi thanh tẩy bất lợi tăng 8% hiệu quả tầng."},
    "Bitter Bile": {"name": "Mật Đắng", "summary": "Tăng 15% kháng trạng thái."},
    "Marsh Forager": {"name": "Hái Độc Luyện Đan", "summary": "Tăng 8% tỷ lệ luyện đan thành công."},
    "Leeching Miasma": {"name": "Hút Khí Chướng Độc", "summary": "Khi gây sát thương theo thời gian, hồi 1,5% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Rot-Fed": {"name": "Dưỡng Từ Độc", "summary": "Tăng 8% lượng hồi phục nhận vào."},
    "Dying Echo": {"name": "Dư Âm Tàn Phai", "summary": "Gây thêm 12% sát thương lên địch đang bị Héo Mòn."},
    "Endless Bog Miasma": {"name": "Vạn Độc Mê Chướng", "summary": "Tăng 50% thời gian hiệu lực trạng thái."},
    "Plague-Bearer's Bloom": {"name": "Ôn Dịch Sinh Hoa", "summary": "Gây thêm 25% sát thương lên địch đang chịu Thi Hủ."},
    "Suffocating Mire": {"name": "Đầm Lầy Ngạt Thở", "summary": "Địch đang Khó Thở bị giảm 30% lượng hồi phục nhận vào."},
    # luyen_nguc
    "Will-o'-the-Wisp": {"name": "U Minh Quỷ Hỏa", "summary": "Pháp quyết gây Quỷ Hỏa trong 4 giây (tối đa mỗi 1,5 giây)."},
    "Pale Ember": {"name": "Tro Hồn Lạnh", "summary": "Tăng 10% sát thương thần hồn."},
    "Hollow Ash": {"name": "Than Rỗng", "summary": "Tăng 10% xuyên kháng."},
    "Soul-Wick Burn": {"name": "Quỷ Hỏa Thiêu Linh", "summary": "Đánh vào địch có Quỷ Hỏa đốt 3% linh lực tối đa và gây Loạn Khí 3 giây (tối đa mỗi 2 giây)."},
    "Cold Blue Flame": {"name": "Lửa Lạnh Tốc Biến", "summary": "Tăng 8% tốc độ thi triển."},
    "Borrowed Spark": {"name": "Đốm Lửa Mượn", "summary": "Khi hút hoặc đốt linh lực địch, hồi 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Nether Lantern": {"name": "U Minh Đèn Hồn", "summary": "Bạo kích gây Hồn Lỏng trong 3 giây (tối đa mỗi 2 giây)."},
    "Ghostlight Edge": {"name": "Mũi Lửa Ma", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Spirit Chill": {"name": "Hồn Lạnh", "summary": "Tăng 12% sát thương thần hồn."},
    "Lantern of the Dead": {"name": "Đèn Dẫn Hồn", "summary": "Tăng 15% kháng thần hồn; khi trúng đòn thần hồn gây Quỷ Hỏa lên kẻ địch (tối đa mỗi 1,5 giây)."},
    "Calm Spirit": {"name": "An Hồn", "summary": "Tăng 10% kháng thần hồn."},
    "Seance Whisper": {"name": "Minh Thức Trấn Ma", "summary": "Tăng 10% kháng tâm ma."},
    "Flickering Pyre": {"name": "Quỷ Hỏa Lập Lòe", "summary": "Mỗi đòn thần hồn thứ 3 làm mới Quỷ Hỏa và tăng 18% sát thương thần hồn."},
    "Lingering Wisp": {"name": "Bóng Ma Vấn Vương", "summary": "Tăng 10% thời gian hiệu lực trạng thái."},
    "Ashen Step": {"name": "Bước Tro", "summary": "Tăng 6% né tránh trước địch đang bị Quỷ Hỏa."},
    "Eternal Nether Pyre": {"name": "Vạn Cổ Minh Hỏa", "summary": "Pháp quyết lên địch có Quỷ Hỏa tăng 22% sát thương thần hồn."},
    "Lantern of Siphoned Qi": {"name": "Đèn Hút Linh Hỏa", "summary": "Mỗi khi đốt linh lực địch, hồi 3% linh lực tối đa (tối đa mỗi 1 giây)."},
    "Soul-Rending Pale Flame": {"name": "Bạch Diễm Phá Hồn", "summary": "Hồn Lỏng giảm thêm 15% kháng thần hồn địch và đòn đánh bỏ qua 20% hộ thuẫn."},
    # hong_thuy
    "Tidal Undertow": {"name": "Hồng Thủy Nhấn Chìm", "summary": "Mỗi 4 đòn trúng gây Chết Đuối trong 3 giây."},
    "Wave Crest": {"name": "Đầu Sóng", "summary": "Tăng 10% xuyên thủng."},
    "Abyssal Flow": {"name": "Nước Sâu", "summary": "Tăng 10% thời gian hiệu lực trạng thái."},
    "Wash Away": {"name": "Hồng Lưu Tẩy Trược", "summary": "Khi thi triển pháp quyết, tước 1 tầng tăng cường của địch và thanh tẩy 1 bất lợi cho bản thân (tối đa mỗi 2,5 giây)."},
    "Clear Spring": {"name": "Tuyền Thủy", "summary": "Tăng 10% kháng trạng thái."},
    "Flooded Calm": {"name": "Nước Ngọt Dịu", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Abyssal Swell": {"name": "Uyên Hải Áp Đảo", "summary": "Đánh vào địch đang Chết Đuối gây Khó Thở 3 giây (tối đa mỗi 2 giây) và giảm 10% sát thương gánh chịu."},
    "Ocean Floor": {"name": "Đáy Biển", "summary": "Giảm 6% sát thương gánh chịu."},
    "Oceanic Volume": {"name": "Hải Lượng", "summary": "Tăng 8% kháng."},
    "Ebb and Flow": {"name": "Thủy Triều Bất Tận", "summary": "Tăng 15% hồi phục linh lực; mỗi 5 giây nhận hộ thuẫn 6% sinh lực tối đa."},
    "Underground Stream": {"name": "Mạch Nước Ngầm", "summary": "Tăng 10% hồi phục linh lực."},
    "River Navigation": {"name": "Thuận Dòng", "summary": "Tăng 10% tốc độ di chuyển."},
    "Levee Breach": {"name": "Hồng Thủy Phá Đê", "summary": "Khi thi triển pháp quyết lên địch đang Chết Đuối, kích hoạt thêm một đợt sóng phụ (tối đa mỗi 2 giây)."},
    "Whitecap": {"name": "Sóng Bạc Đầu", "summary": "Tăng 8% hiệu quả hồi phục."},
    "Tidal Shear": {"name": "Sóng Cắt Đá", "summary": "Tăng 8% xuyên giáp."},
    "World-Drowning Deluge": {"name": "Thao Thiên Hồng Thủy", "summary": "Địch bị Chết Đuối gây ít hơn 12% sát thương và chịu thêm 15% sát thương thủy."},
    "Grand River Purification": {"name": "Đại Giang Tẩy Tịnh", "summary": "Mỗi 6 giây tự động tước 1 tầng tăng cường của địch và thanh tẩy 1 bất lợi."},
    "Undying Sea-Tide": {"name": "Bất Diệt Hải Triều", "summary": "Khi sinh lực xuống dưới 35%, nhận hộ thuẫn 18% sinh lực tối đa và gây Chết Đuối 4 giây (mỗi trận 1 lần)."},
    # cuong_phong
    "Gale Shear": {"name": "Cuồng Phong Xé Gió", "summary": "Bạo kích gây Rách Giáp 3 giây (tối đa mỗi 1,5 giây) và tăng 18% sát thương bạo kích."},
    "Thin Gust": {"name": "Lưỡi Gió Mỏng", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Sharp Squall": {"name": "Gió Giật Mạnh", "summary": "Tăng 12% sát thương bạo kích."},
    "Eye-Wall Silence": {"name": "Bão Tố Đoạn Ngâm", "summary": "Khi địch thi triển pháp quyết, đòn tiếp theo gây Câm Lặng 1,5 giây (tối đa mỗi 4 giây)."},
    "Howling Wind": {"name": "Tiếng Gió Rít", "summary": "Tăng 10% tốc độ đánh thường."},
    "Squall Surge": {"name": "Bão Cuốn", "summary": "Tăng 10% tốc độ thi triển."},
    "Ride the Whirlwind": {"name": "Ngự Phong Bất Định", "summary": "Đầu trận tăng 20% tốc độ mở màn; khi né tránh tăng 10% tỷ lệ bạo kích trong 2 đòn."},
    "Wind Wing": {"name": "Cánh Gió", "summary": "Tăng 6% né tránh."},
    "Swift Gale": {"name": "Thuận Phong Hành", "summary": "Tăng 10% tốc độ di chuyển."},
    "Jetstream Pierce": {"name": "Luồng Khí Xuyên Mây", "summary": "Tăng 15% xuyên thủng và 12% độ chính xác."},
    "Storm Eye": {"name": "Mắt Bão", "summary": "Tăng 10% độ chính xác."},
    "Cloud Tear": {"name": "Xé Mây", "summary": "Tăng 10% xuyên thủng."},
    "Cyclone Echo": {"name": "Vòng Xoáy Hồi Phong", "summary": "Mỗi đòn thứ 5 kích hoạt một lưỡi gió phụ."},
    "Gale Tailwind": {"name": "Sức Gió Đẩy", "summary": "Tăng 8% tốc độ đánh thường."},
    "Draft Recovery": {"name": "Hút Gió Hồi Khí", "summary": "Bạo kích hồi phục 1,5% linh lực tối đa (tối đa mỗi 1,2 giây)."},
    "Nine-Heavens Wind-Shear": {"name": "Cửu Tiêu Phong Nhận", "summary": "Bạo kích lên địch đang chịu Rách Giáp tăng thêm 25% sát thương bạo kích."},
    "Stormfront Rupture": {"name": "Bão Tố Phá Pháp", "summary": "Đánh vào địch đang Câm Lặng sẽ tước 1 tầng tăng cường (tối đa mỗi 3 giây)."},
    "Untouchable Sky-Gale": {"name": "Vô Ảnh Cuồng Phong", "summary": "Sau khi né tránh thành công, đòn tiếp theo chắc chắn bạo kích (tối đa mỗi 2,5 giây)."},
    # tinh_van
    "Astral Scatter": {"name": "Tinh Quang Tán Ảnh", "summary": "Khi né tránh thành công, phóng một tia sao phụ (tối đa mỗi 1,2 giây)."},
    "Starry Mist": {"name": "Sương Sao Mờ", "summary": "Tăng 6% né tránh."},
    "Starlight Pace": {"name": "Ánh Sao Nhẹ", "summary": "Tăng 8% tốc độ thi triển."},
    "Stardust Tide": {"name": "Ngân Hà Dưỡng Tĩnh", "summary": "Tăng 15% hồi sinh lực và 15% hồi linh lực; mỗi 4 giây thanh tẩy 1 bất lợi khi linh lực trên 50%."},
    "Morning Star Dew": {"name": "Giọt Sao Mai", "summary": "Tăng 10% hồi sinh lực."},
    "Star Spring": {"name": "Suối Tinh Tú", "summary": "Tăng 10% hồi linh lực."},
    "Luminous Dust": {"name": "Tinh Trần Tụ Hội", "summary": "Mỗi pháp quyết tích 1 tầng Tinh Trần (tối đa 5); đủ 5 tầng hồi 6% sinh lực và nhận hộ thuẫn 6% sinh lực."},
    "Quiet Dust": {"name": "Bụi Sao Tĩnh Lặng", "summary": "Tăng 10% kháng trạng thái."},
    "Astral Meditation": {"name": "Quán Tinh Tu Luyện", "summary": "Tăng 4% tốc độ tu luyện."},
    "Star-Veil Mirage": {"name": "Huyễn Tinh Hóa Ảnh", "summary": "Đầu trận gọi 1 phân thân đỡ đòn; khi né tránh hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Starlit Fortune": {"name": "Duyên Tinh Tú", "summary": "Tăng 8% cơ duyên."},
    "Nebula Dodge": {"name": "Ánh Mờ Né Đòn", "summary": "Tăng 6% né tránh."},
    "Nebula Resonance": {"name": "Tinh Vân Cộng Hưởng", "summary": "Mỗi pháp quyết thứ 3 bắn thêm một đốm sao phụ và hồi 3% linh lực tối đa."},
    "Orbit Cadence": {"name": "Vòng Xoay Sao", "summary": "Tăng 8% tốc độ thi triển."},
    "Star-Blessed": {"name": "Phúc Tinh Dưỡng Mạch", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Meteor-Shower Shimmer": {"name": "Mưa Sao Băng Lấp Lánh", "summary": "Đòn đánh gây Chói Mắt 1,5 giây (tối đa mỗi 2,5 giây) và tăng 20% sát thương quang."},
    "Immortal Nebula Sanctuary": {"name": "Bất Tử Tinh Hà Điện", "summary": "Khi trên 70% sinh lực, tăng 25% hồi sinh lực, 25% hồi linh lực và 15% kháng trạng thái."},
    "Cosmic Dust Convergence": {"name": "Vũ Trụ Tinh Trần Hội", "summary": "Khi tích đủ Tinh Trần, kích hoạt thêm 2 tia sao phụ."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
