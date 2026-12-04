#!/usr/bin/env python3
"""Wave 8b modular Dao Way definitions (8 Open Ways: 8 Companion Daos, Docs 119-126).

Ways:
  119. trung_swarm — Trùng Đạo (Way of Spirit Insects) [companion]
  120. phuong      — Phượng Đạo (Way of the Vermilion Phoenix) [companion]
  121. hac         — Hạc Đạo (Way of the Immortal Crane) [companion]
  122. ho_fox      — Hồ Đạo (Way of the Nine-Tailed Fox) [companion]
  123. bach_ho     — Bạch Hổ Đạo (Way of the White Tiger) [companion]
  124. cong_sinh   — Cộng Sinh Đạo (Way of Symbiosis) [companion]
  125. con_bang    — Côn Bằng Đạo (Way of the Kun-Peng) [companion]
  126. huyen_thu   — Huyền Thú Đạo (Way of Primordial Beasts) [companion]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave8b import SILHOUETTES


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
    # 119. Trùng Đạo — Way of Spirit Insects (companion)
    # ------------------------------------------------------------------
    {
        "id": "trung_swarm",
        "name": "Trùng Đạo",
        "title": "Vạn Trùng Thực Cốt",
        "gloss": "Way of Spirit Insects",
        "summary": "Relentless swarm ticks, corrosive chitin attrition, and high-tempo companion pressure.",
        "category": "companion",
        "accent": "#8BC34A",
        "req": {},
        "silhouette": "sil_trung_swarm",
        "road_name": "Bách Trùng Lộ",
        "road_spec": [("companion_speed_pct", [], 2.0)],
        "start_name": "Ngộ Trùng (First Glimpse of Spirit Insects)",
        "theme_stats": [
            "companion_speed_pct", "companion_power_pct", "stack_duration_pct",
            "taming_chance", "pierce_pct", "evade_pct", "resist_pen_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "nghi_trung", "name": "Nghĩ Trùng", "gloss": "Swarming Brood",
                "small_name": "Trùng Khí", "small": [("companion_speed_pct", [], 1.5), ("taming_chance", [], 1.5)],
                "notables": [
                    ("Khai Sào (Open the Hive)", [("companion_speed_pct", [], 2.5)]),
                    ("Dẫn Bầy (Call the Swarm)", [("companion_speed_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                    ("Ngự Trùng Sách (Insect Taming Scroll)", [("taming_chance", [], 3.0)]),
                ],
                "major": eff("Vạn Trùng Tề Phi (Myriad Insects Take Flight)", "Myriad Insects Take Flight", "major",
                             "Your companion gains +14% companion speed and +8% companion power for the first 10 s of each fight."),
                "minors": [
                    eff("Đàn Trùng Xao Động (Restless Brood)", "Restless Brood", "minor", "+10% companion speed."),
                    eff("Thuần Hóa Kỳ Trùng (Tame Rare Broods)", "Tame Rare Broods", "minor", "Beast and insect taming attempts gain +15% success chance."),
                ],
            },
            {
                "id": "thuc_giap", "name": "Thực Giáp", "gloss": "Chitin Corrosion",
                "small_name": "Thực Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Gặm Giáp (Gnaw the Plate)", [("pierce_pct", [], 2.5)]),
                    ("Xuyên Xác (Bore the Shell)", [("resist_pen_pct", [], 2.5)]),
                    ("Toan Dịch (Acidic Ichor)", [("pierce_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                ],
                "major": eff("Phệ Giáp Độc Nha (Armor-Gnawing Mandibles)", "Armor-Gnawing Mandibles", "major",
                             "Every 3 hits you or your swarm land inflict 1 Eroded stack for 5 s (once per 1.5 s)."),
                "minors": [
                    eff("Răng Cưa Mảnh (Serrated Mandible)", "Serrated Mandible", "minor", "+10% armor penetration."),
                    eff("Phá Xác Tầng (Split Chitin)", "Split Chitin", "minor", "Hits against Eroded foes deal L5 +10."),
                ],
            },
            {
                "id": "co_doc", "name": "Cổ Độc", "gloss": "Venomous Hive",
                "small_name": "Cổ Khí", "small": [("stack_duration_pct", [], 2.0), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Nuôi Cổ (Breed the Gu)", [("stack_duration_pct", [], 3.0)]),
                    ("Độc Ti (Venom Thread)", [("companion_power_pct", [], 2.0), ("stack_duration_pct", [], 1.5)]),
                    ("Kháng Độc Mạch (Venom-Hardened Vein)", [("status_resist_pct", [], 2.5)]),
                ],
                "major": eff("Bách Độc Quấn Thân (Hundred-Venom Swarm)", "Hundred-Venom Swarm", "major",
                             "Every 2 s in combat, your swarm inflicts 1 Wood debuff stack for 4 s and extends active debuffs by +10%."),
                "minors": [
                    eff("Tàn Độc Lưu Lại (Lingering Sting)", "Lingering Sting", "minor", "+15% elemental stack duration."),
                    eff("Hút Huyết Nuôi Bầy (Blood-Fed Brood)", "Blood-Fed Brood", "minor", "Gain +2% leech on periodic damage ticks."),
                ],
            },
            {
                "id": "giap_xac", "name": "Giáp Xác", "gloss": "Living Carapace",
                "small_name": "Xác Khí", "small": [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Lột Xác (Molt the Shell)", [("evade_pct", [], 2.5)]),
                    ("Giáp Trùng Hộ Thể (Chitin Ward)", [("status_resist_pct", [], 2.5)]),
                    ("Phi Dực (Fluttering Wing)", [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Kim Thiền Thoát Xác (Golden Cicada Molt)", "Golden Cicada Molt", "major",
                             "Once per 12 s when you take a hit, gain a 10% max-health shield for 4 s and +8% evade for 3 s."),
                "minors": [
                    eff("Vỏ Cứng Kháng Độc (Hardened Carapace)", "Hardened Carapace", "minor", "+10% status resistance."),
                    eff("Ẩn Mình Dưới Lá (Leaf-Mantle Camouflage)", "Leaf-Mantle Camouflage", "minor", "In herb valleys and forests, gather +12% more spirit herbs."),
                ],
            },
            {
                "id": "trich_huyet", "name": "Trích Huyết", "gloss": "Leeching Sting",
                "small_name": "Trích Khí", "small": [("companion_power_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Hút Tinh (Siphon Essence)", [("companion_power_pct", [], 2.5)]),
                    ("Châm Hút Khí (Qi-Siphoning Proboscis)", [("resist_pen_pct", [], 2.0), ("pierce_pct", [], 1.0)]),
                    ("Bầy Đói Khát (Ravenous Cloud)", [("companion_speed_pct", [], 2.0)]),
                ],
                "major": eff("Phi Trùng Phản Kích (Swarm Counter-Sting)", "Swarm Counter-Sting", "major",
                             "When you evade an attack, your swarm immediately delivers a free Wood hit (c 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Nọc Thấm Nhanh (Fast-Acting Ichor)", "Fast-Acting Ichor", "minor", "Your hits against foes with Wood debuffs restore 1% max health (once per 2 s)."),
                    eff("Đàn Dày Đặc (Dense Cloud)", "Dense Cloud", "minor", "+6% evade."),
                ],
            },
        ],
        "capstones": [
            cap("thuc_giap", "Trăm Ngàn Mũi Gặm (Thousand-Mandible Attrition)", "Thousand-Mandible Attrition", 'keystone',
                "Each Eroded stack on the foe grants your swarm +6% companion power and +4% companion speed (up to 5 stacks).",
                "Your direct basic attacks deal 20% less damage (L2 -20)."),
            cap("co_doc", "Vạn Cổ Phệ Hồn (Myriad-Gu Soul Devour)", "Myriad-Gu Soul Devour", 'keystone',
                "Whenever a periodic tick damages the foe, inflict 1 Wood debuff stack (once per 1 s) and drain 1% of their max linh lực.",
                "Your own healing taken is reduced by 20%."),
            cap("nghi_trung", "Thiên Trùng Bất Tận (Endless Sky-Swarm)", "Endless Sky-Swarm", 'keystone',
                "Gain +25% companion speed and +15% companion power; every 5th hit triggers a bonus Wood swarm strike (c 0.45).",
                "Your max health is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 120. Phượng Đạo — Way of the Vermilion Phoenix (companion)
    # ------------------------------------------------------------------
    {
        "id": "phuong",
        "name": "Phượng Đạo",
        "title": "Niết Bàn Tái Sinh",
        "gloss": "Way of the Vermilion Phoenix",
        "summary": "Ash-rebirth survival once per fight, radiant fire plumage, and purifying phoenix flame.",
        "category": "companion",
        "accent": "#FF5722",
        "req": {},
        "silhouette": "sil_phuong",
        "road_name": "Chu Tước Lộ",
        "road_spec": [("element_affinity_pct", ["hoa"], 2.5)],
        "start_name": "Ngộ Phượng (First Glimpse of the Vermilion Phoenix)",
        "theme_stats": [
            "companion_power_pct", "companion_health_pct", "element_affinity_pct",
            "healing_pct", "crit_chance_pct", "crit_damage_pct", "status_resist_pct", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "hoa_vu", "name": "Hỏa Vũ", "gloss": "Radiant Fire Plumage",
                "small_name": "Vũ Khí", "small": [("element_affinity_pct", ["hoa"], 2.0), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Lông Phượng Đỏ (Crimson Plume)", [("element_affinity_pct", ["hoa"], 2.5)]),
                    ("Hỏa Dực (Blazing Wing)", [("companion_power_pct", [], 2.5)]),
                    ("Ánh Lửa Thiêng (Sacred Ember)", [("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Chu Tước Liệt Dực (Vermilion Blazing Wings)", "Vermilion Blazing Wings", "major",
                             "Every 2nd art you fire grants 2 Fire buff stacks and inflicts 2 Fire debuff stacks on the foe."),
                "minors": [
                    eff("Lửa Lông Vũ (Feather Spark)", "Feather Spark", "minor", "+10% Fire elemental affinity."),
                    eff("Cánh Lửa Vút Cao (Soaring Ember)", "Soaring Ember", "minor", "+8% companion power."),
                ],
            },
            {
                "id": "niet_ban", "name": "Niết Bàn", "gloss": "Ash Rebirth",
                "small_name": "Bàn Khí", "small": [("khi_huyet_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Tro Tàn Ấm (Warm Ashes)", [("khi_huyet_pct", [], 2.5)]),
                    ("Dưỡng Hồn Hỏa (Soul-Kindling Flame)", [("healing_pct", [], 2.5)]),
                    ("Sinh Mệnh Bất Tắt (Unquenched Vitality)", [("companion_health_pct", [], 2.5)]),
                ],
                "major": eff("Tro Tàn Tái Sinh (Rebirth from the Ashes)", "Rebirth from the Ashes", "major",
                             "Once per fight, refuse Down at 1 health, heal 25% of your max health, and cleanse 2 debuffs."),
                "minors": [
                    eff("Ngọn Lửa Hộ Mệnh (Lifesaving Spark)", "Lifesaving Spark", "minor", "+12% healing power."),
                    eff("Khói Ấm Tụ Khí (Kindled Recovery)", "Kindled Recovery", "minor", "When your health drops below 40%, restore 6% max health (once per fight)."),
                ],
            },
            {
                "id": "tinh_hoa", "name": "Tịnh Hỏa", "gloss": "Purifying Flame",
                "small_name": "Tịnh Khí", "small": [("status_resist_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Thiêu Tà (Burn the Impure)", [("status_resist_pct", [], 2.5)]),
                    ("Hỏa Tịnh Tâm (Flame-Cleared Mind)", [("status_resist_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                    ("Thái Dương Chân Hỏa (Solar True Flame)", [("element_affinity_pct", ["hoa"], 2.0)]),
                ],
                "major": eff("Phượng Hỏa Tịnh Thân (Phoenix Flame Purification)", "Phoenix Flame Purification", "major",
                             "Every 5 s in combat, cleanse 1 debuff from yourself and gain 1 Fire buff stack for 5 s."),
                "minors": [
                    eff("Lửa Thiêu Độc (Cauterizing Flame)", "Cauterizing Flame", "minor", "+12% status resistance."),
                    eff("Lò Đan Phượng Hỏa (Phoenix-Flame Furnace)", "Phoenix-Flame Furnace", "minor", "Alchemy refining gains +8% success chance."),
                ],
            },
            {
                "id": "phuong_minh", "name": "Phượng Minh", "gloss": "Phoenix Cry",
                "small_name": "Minh Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Tiếng Gáy Phượng (Phoenix Cry)", [("crit_chance_pct", [], 2.0)]),
                    ("Hỏa Bạo (Radiant Burst)", [("crit_damage_pct", [], 2.5)]),
                    ("Uy Nghiêm Bách Điểu (Sovereign of Birds)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": eff("Cửu Thiên Phượng Minh (Nine-Heavens Phoenix Cry)", "Nine-Heavens Phoenix Cry", "major",
                             "At fight start and every 10 s, unleash a sonic Fire wave (c 0.45) that applies 2 Fire debuff stacks."),
                "minors": [
                    eff("Ánh Mắt Phượng Hoàng (Phoenix Gaze)", "Phoenix Gaze", "minor", "+6% crit chance."),
                    eff("Lửa Gắt (Scorching Crest)", "Scorching Crest", "minor", "+15% crit damage."),
                ],
            },
            {
                "id": "nhat_duong", "name": "Nhật Dương", "gloss": "Solar Crown",
                "small_name": "Dương Khí", "small": [("companion_health_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Mặt Trời Mọc (Rising Sun)", [("khi_huyet_pct", [], 2.0), ("companion_health_pct", [], 1.5)]),
                    ("Quang Huy Phượng Vũ (Luminous Plume)", [("companion_power_pct", [], 2.0)]),
                    ("Bất Diệt Chi Quang (Undying Radiance)", [("healing_pct", [], 2.0)]),
                ],
                "major": eff("Thái Dương Phượng Quán (Solar Phoenix Crown)", "Solar Phoenix Crown", "major",
                             "While above 60% health, your Fire hits deal L5 +18 and your companion gains +12% companion power."),
                "minors": [
                    eff("Hơi Ấm Ban Mai (Dawn Warmth)", "Dawn Warmth", "minor", "+1% health regen per pulse."),
                    eff("Thần Hỏa Dung Hợp (Flame Resonance)", "Flame Resonance", "minor", "Your Fire crits restore 2% max health (once per 2 s)."),
                ],
            },
        ],
        "capstones": [
            cap("niet_ban", "Bất Tử Phượng Hoàng Thân (Immortal Phoenix Rebirth)", "Immortal Phoenix Rebirth", 'keystone',
                "Your ash-rebirth heals 45% of max health instead of 25%, cleanses all debuffs, and unleashes a Fire burst (c 0.85).",
                "Your base block rating is reduced by 20."),
            cap("hoa_vu", "Cửu Vĩ Phượng Hỏa Trận (Nine-Plume Conflagration)", "Nine-Plume Conflagration", 'keystone',
                "Each Fire buff stack you hold grants +3% companion power and +4% Fire damage (L5 +4 per stack, cap +24).",
                "You cannot inflict Ice or Water debuff stacks."),
            cap("phuong_minh", "Bách Điểu Triều Phượng (All Birds Bow to the Phoenix)", "All Birds Bow to the Phoenix", 'keystone',
                "Your companion gains +25% companion power and every companion-tempo pulse triggers a 0.35 Fire plumage strike.",
                "Your art linh lực costs are 15% higher."),
        ],
    },

    # ------------------------------------------------------------------
    # 121. Hạc Đạo — Way of the Immortal Crane (companion)
    # ------------------------------------------------------------------
    {
        "id": "hac",
        "name": "Hạc Đạo",
        "title": "Tiên Hạc Vân Du",
        "gloss": "Way of the Immortal Crane",
        "summary": "Cloud-soaring evasion, swooping beak pierce, and serene immortal lifespan grace.",
        "category": "companion",
        "accent": "#E0F7FA",
        "req": {},
        "silhouette": "sil_hac",
        "road_name": "Tiên Hạc Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Hạc (First Glimpse of the Immortal Crane)",
        "theme_stats": [
            "evade_pct", "pierce_pct", "companion_speed_pct", "lifespan_pct",
            "accuracy_pct", "crit_chance_pct", "tam_ma_resist_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "van_du", "name": "Vân Du", "gloss": "Cloud-Soaring Flight",
                "small_name": "Vân Khí", "small": [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Đạp Mây (Tread the Clouds)", [("evade_pct", [], 2.5)]),
                    ("Cánh Hạc Khinh Thân (Featherlight Wing)", [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                    ("Ngự Hạc Du Phương (Crane-Borne Travel)", [("travel_speed_pct", [], 5.0)]),
                ],
                "major": eff("Bạch Hạc Lướt Mây (White Crane Skims the Clouds)", "White Crane Skims the Clouds", "major",
                             "When you evade an attack, gain 1 Wind buff stack for 5 s and +10% companion speed for 4 s."),
                "minors": [
                    eff("Bước Chân Không Vết (Crane Traceless Step)", "Crane Traceless Step", "minor", "+6% evade."),
                    eff("Cưỡi Hạc Ngao Du (Soaring Journey)", "Soaring Journey", "minor", "World travel speed increases by +12%."),
                ],
            },
            {
                "id": "hac_trao", "name": "Hạc Trảo", "gloss": "Swooping Beak & Talon",
                "small_name": "Trảo Khí", "small": [("pierce_pct", [], 2.0), ("accuracy_pct", [], 2.0)],
                "notables": [
                    ("Mỏ Hạc Nhọn (Keen Beak)", [("pierce_pct", [], 3.0)]),
                    ("Mắt Hạc Tinh (Crane-Eye Focus)", [("accuracy_pct", [], 2.5)]),
                    ("Bổ Nhào Xuyên Gió (Diving Talon)", [("pierce_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Hạc Đoạt Ảnh (Immortal Crane Swoop)", "Immortal Crane Swoop", "major",
                             "Every 3rd hit you land gains +25% armor penetration and inflicts 1 Exposed stack for 4 s."),
                "minors": [
                    eff("Đâm Xuyên Tầng Mây (Cloud-Piercing Strike)", "Cloud-Piercing Strike", "minor", "+10% pierce."),
                    eff("Nhãn Lực Thanh Cao (Clear Horizon Sight)", "Clear Horizon Sight", "minor", "+12% accuracy."),
                ],
            },
            {
                "id": "truong_sinh", "name": "Trường Sinh", "gloss": "Immortal Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 3.0), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Tùng Hạc Diên Niên (Pine and Crane Longevity)", [("lifespan_pct", [], 4.0)]),
                    ("Thanh Tâm Tĩnh Khí (Serene Crane Heart)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Điều Tức Đan Điền (Measured Crane Breath)", [("lifespan_pct", [], 2.0), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tùng Hạc Tĩnh Tâm (Pine-and-Crane Serenity)", "Pine-and-Crane Serenity", "major",
                             "Every 6 s in combat, restore 3% max health and 3% max linh lực if you have not been hit in the last 2 s."),
                "minors": [
                    eff("Thọ Nguyên Bền Vững (Crane Enduring Lifespan)", "Crane Enduring Lifespan", "minor", "+12% maximum lifespan."),
                    eff("Tâm Tĩnh Như Hạc (Untroubled Crane Spirit)", "Untroubled Crane Spirit", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "thanh_minh", "name": "Thanh Minh", "gloss": "Clarion Crane Call",
                "small_name": "Thanh Khí", "small": [("companion_speed_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Tiếng Hạc Vang Xa (Distant Crane Cry)", [("companion_speed_pct", [], 2.5)]),
                    ("Linh Thanh Tấn Công (Clarion Strike)", [("crit_chance_pct", [], 2.0)]),
                    ("Song Hạc Họa Hưởng (Twin-Crane Resonance)", [("companion_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Hạc Lệ Thanh Thiên (Crane Cry Clears the Sky)", "Crane Cry Clears the Sky", "major",
                             "When you fire an art, gain +12% accuracy and +8% crit chance for 4 s."),
                "minors": [
                    eff("Đôi Cánh Nhịp Nhàng (Graceful Wingbeat)", "Graceful Wingbeat", "minor", "+10% companion speed."),
                    eff("Đòn Chuẩn Xác (Poised Beak)", "Poised Beak", "minor", "+6% crit chance."),
                ],
            },
            {
                "id": "bach_vu", "name": "Bạch Vũ", "gloss": "Snow-White Plume",
                "small_name": "Bạch Khí", "small": [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Lông Trắng Không Bụi (Spotless Plume)", [("evade_pct", [], 2.5)]),
                    ("Phong Khinh Vũ (Wind-Borne Feather)", [("pierce_pct", [], 2.0)]),
                    ("Thân Pháp Tiên Hạc (Immortal Crane Footwork)", [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Vũ Y Tán Phong (Feather-Cloak Wind Counter)", "Feather-Cloak Wind Counter", "major",
                             "When you evade an attack, deliver a free Wind counter-strike (c 0.40, once per 1.5 s)."),
                "minors": [
                    eff("Né Tránh Nhẹ Nhàng (Effortless Dodge)", "Effortless Dodge", "minor", "Gain +10% evade against periodic ticks."),
                    eff("Linh Vũ Hộ Thân (Feather Guard)", "Feather Guard", "minor", "Gain +8% evade for the first 6 s of combat."),
                ],
            },
        ],
        "capstones": [
            cap("van_du", "Cửu Tiêu Vân Hạc (Nine-Cloud Immortal Crane)", "Nine-Cloud Immortal Crane", 'keystone',
                "Each Wind buff stack grants +3% evade and +5% companion speed; evading restores 2% max linh lực.",
                "Your base block rating is reduced by 20."),
            cap("hac_trao", "Nhất Kích Xuyên Vân (Single Swoop Pierces the Clouds)", "Single Swoop Pierces the Clouds", 'keystone',
                "Your hits ignore block and deal L5 +22 whenever your evade exceeds 35%.",
                "Your max health is reduced by 12%."),
            cap("truong_sinh", "Tiên Hạc Trường Xuân (Evergreen Crane Longevity)", "Evergreen Crane Longevity", 'keystone',
                "Double the healing and linh lực restoration of Pine-and-Crane Serenity and gain +20% status resistance.",
                "Your direct basic attack speed is 12% slower."),
        ],
    },

    # ------------------------------------------------------------------
    # 122. Hồ Đạo — Way of the Nine-Tailed Fox (companion)
    # ------------------------------------------------------------------
    {
        "id": "ho_fox",
        "name": "Hồ Đạo",
        "title": "Cửu Vĩ Huyễn Mị",
        "gloss": "Way of the Nine-Tailed Fox",
        "summary": "Charmed and veiled illusions, nine-tail decoy saves, and enchanting critical strikes.",
        "category": "companion",
        "accent": "#F48FB1",
        "req": {},
        "silhouette": "sil_ho_fox",
        "road_name": "Cửu Vĩ Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Hồ (First Glimpse of the Nine-Tailed Fox)",
        "theme_stats": [
            "evade_pct", "crit_chance_pct", "crit_damage_pct", "stealth",
            "companion_speed_pct", "status_resist_pct", "co_duyen_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "me_hoac", "name": "Mê Hoặc", "gloss": "Bewitching Gaze",
                "small_name": "Mị Khí", "small": [("crit_chance_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Ánh Mắt Hồ Ly (Fox-Eye Glance)", [("crit_chance_pct", [], 2.0)]),
                    ("Huyễn Ảnh Mê Tâm (Bewitching Mirage)", [("evade_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Duyên Phận Hấp Dẫn (Alluring Fate)", [("co_duyen_pct", [], 2.5)]),
                ],
                "major": eff("Thiên Hồ Mị Ảnh (Heavenly Fox Bewitchment)", "Heavenly Fox Bewitchment", "major",
                             "Your critical hits inflict 1 Charmed stack on the foe for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nụ Cười Mê Hồn (Soul-Teasing Smile)", "Soul-Teasing Smile", "minor", "+6% crit chance."),
                    eff("Đánh Lén Bất Ngờ (Sly Ambush)", "Sly Ambush", "minor", "Deal L5 +12 to Charmed foes."),
                ],
            },
            {
                "id": "cuu_vi", "name": "Cửu Vĩ", "gloss": "Nine-Tail Decoys",
                "small_name": "Vĩ Khí", "small": [("evade_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Một Đuôi Thế Thân (First Tail Substitute)", [("evade_pct", [], 2.5)]),
                    ("Đuôi Hồ Đan Xen (Weaving Tails)", [("companion_speed_pct", [], 2.0), ("evade_pct", [], 1.0)]),
                    ("Ảo Ảnh Vô Hình (Phantom Tail)", [("stealth", [], 3.0)]),
                ],
                "major": eff("Cửu Vĩ Thế Mệnh (Nine-Tail Substitute)", "Nine-Tail Substitute", "major",
                             "Start each fight with 2 Decoys; whenever a Decoy absorbs a hit, gain +10% evade for 3 s."),
                "minors": [
                    eff("Đuôi Mềm Né Đòn (Silken Tail-Slip)", "Silken Tail-Slip", "minor", "+6% evade."),
                    eff("Tàn Ảnh Lập Lòe (Flickering Afterimage)", "Flickering Afterimage", "minor", "Every 10 s in combat, gain 1 Decoy (cap 3)."),
                ],
            },
            {
                "id": "huyen_suong", "name": "Huyễn Sương", "gloss": "Veiled Mist",
                "small_name": "Sương Khí", "small": [("stealth", [], 2.0), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Màn Sương Hồ Sơn (Fox-Mountain Mist)", [("stealth", [], 3.0)]),
                    ("Che Dấu Khí Tức (Veiled Presence)", [("evade_pct", [], 2.0)]),
                    ("Linh Hồn Ẩn Mình (Shrouded Spirit)", [("soul_res_pct", [], 2.5)]),
                ],
                "major": eff("Huyễn Vụ Tàng Hình (Veiled Mist Shroud)", "Veiled Mist Shroud", "major",
                             "Every 8 s in combat, gain 1 Veiled stack for 4 s and inflict 1 Fogged stack on the foe for 3 s."),
                "minors": [
                    eff("Ẩn Thân Giữa Sương (Mist Stealth)", "Mist Stealth", "minor", "+15% escape chance when fleeing danger."),
                    eff("Bước Nhẹ Vô Thanh (Silent Fox-Trot)", "Silent Fox-Trot", "minor", "+8% status resistance."),
                ],
            },
            {
                "id": "ho_hoa", "name": "Hồ Hỏa", "gloss": "Fox-Fire Spark",
                "small_name": "Hỏa Khí", "small": [("crit_damage_pct", [], 2.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Lửa Hồ Ly Xanh (Azure Fox-Fire)", [("crit_damage_pct", [], 2.5)]),
                    ("Bùng Cháy Bất Ngờ (Sudden Spark)", [("crit_chance_pct", [], 2.0)]),
                    ("Đuôi Lửa Quất Ngang (Fire-Tail Lash)", [("companion_speed_pct", [], 2.0)]),
                ],
                "major": eff("U Minh Hồ Hỏa (Ghostly Fox-Fire)", "Ghostly Fox-Fire", "major",
                             "When a Decoy breaks or you land a crit, fire a free Chaos fox-fire spark (c 0.35, once per 1.5 s)."),
                "minors": [
                    eff("Tia Lửa Ma Mị (Wisp Spark)", "Wisp Spark", "minor", "+15% crit damage."),
                    eff("Bạo Kích Hồi Khí (Enchanted Surge)", "Enchanted Surge", "minor", "Crits restore 2% max linh lực (once per 1.5 s)."),
                ],
            },
            {
                "id": "linh_tri", "name": "Linh Trí", "gloss": "Cunning Spirit",
                "small_name": "Trí Khí", "small": [("soul_res_pct", [], 1.5), ("co_duyen_pct", [], 1.5)],
                "notables": [
                    ("Tâm Trí Linh Hoạt (Nimble Fox Mind)", [("soul_res_pct", [], 2.5)]),
                    ("Duyên Khí Khéo Léo (Silver-Tongued Fortune)", [("co_duyen_pct", [], 2.5)]),
                    ("Chín Đuôi Thông Tuệ (Ninefold Wit)", [("crit_chance_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Khiếu Linh Tâm (Nine-Aperture Fox Mind)", "Nine-Aperture Fox Mind", "major",
                             "Gain +15% soul resistance and +12% crit damage against foes afflicted by Charmed or Fogged."),
                "minors": [
                    eff("Tránh Họa Cầu May (Lucky Sidestep)", "Lucky Sidestep", "minor", "+10% soul resistance."),
                    eff("Khéo Léo Giao Thiệp (Fox-Charm Fortune)", "Fox-Charm Fortune", "minor", "Gain +10% encounter fortune (cơ duyên) in world events."),
                ],
            },
        ],
        "capstones": [
            cap("cuu_vi", "Cửu Vĩ Huyễn Thế (Nine-Tail Illusion World)", "Nine-Tail Illusion World", 'keystone',
                "Decoys cap at 4; each active Decoy grants +5% evade and +6% crit damage.",
                "Your max health is reduced by 18%."),
            cap("me_hoac", "Thiên Hạ Khuynh Đảo (World-Turning Enchantment)", "World-Turning Enchantment", 'keystone',
                "Charmed foes deal 15% less damage to you and take +20% crit damage from all your hits.",
                "Your base block rating is reduced by 25."),
            cap("ho_hoa", "Cửu Vĩ Thiên Hỏa (Nine-Tail Celestial Fox-Fire)", "Nine-Tail Celestial Fox-Fire", 'keystone',
                "Every critical hit triggers a bonus Fox-Fire burst (c 0.45, once per 1.5 s) and adds 1 Dark buff stack.",
                "You deal 15% less non-crit basic damage (L2 -15)."),
        ],
    },

    # ------------------------------------------------------------------
    # 123. Bạch Hổ Đạo — Way of the White Tiger (companion)
    # ------------------------------------------------------------------
    {
        "id": "bach_ho",
        "name": "Bạch Hổ Đạo",
        "title": "Bạch Hổ Sát Phạt",
        "gloss": "Way of the White Tiger",
        "summary": "Metal apex predator, wound-scenting bleed frenzy, and ferocious companion power.",
        "category": "companion",
        "accent": "#ECEFF1",
        "req": {},
        "silhouette": "sil_bach_ho",
        "road_name": "Bạch Hổ Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Ngộ Bạch Hổ (First Glimpse of the White Tiger)",
        "theme_stats": [
            "companion_power_pct", "attack_pct", "element_affinity_pct", "pierce_pct",
            "crit_chance_pct", "crit_damage_pct", "companion_speed_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "kim_sat", "name": "Kim Sát", "gloss": "Metal Slaughter",
                "small_name": "Sát Khí", "small": [("element_affinity_pct", ["kim"], 2.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Canh Kim Chi Khí (Geng-Metal Edge)", [("element_affinity_pct", ["kim"], 2.5)]),
                    ("Sát Phạt Quyết Đoán (Decisive Fang)", [("attack_pct", [], 2.5)]),
                    ("Kim Hổ Gầm (Metal Tiger Roar)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": eff("Canh Kim Bạch Hổ Trảo (Geng-Metal Tiger Claw)", "Geng-Metal Tiger Claw", "major",
                             "Every 3rd hit you land deals +15% Metal damage (L5 +15) and grants 1 Metal buff stack for 5 s."),
                "minors": [
                    eff("Sắc Bén Canh Kim (Geng-Metal Keenness)", "Geng-Metal Keenness", "minor", "+10% Metal elemental affinity."),
                    eff("Vuốt Thép (Steel-Clad Claw)", "Steel-Clad Claw", "minor", "+8% attack."),
                ],
            },
            {
                "id": "khuu_huyet", "name": "Khứu Huyết", "gloss": "Wound-Scenting Bleed",
                "small_name": "Huyết Khí", "small": [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Đánh Hơi Máu (Scent of Blood)", [("pierce_pct", [], 2.5)]),
                    ("Xé Vết Thương (Rend the Wound)", [("crit_chance_pct", [], 2.0)]),
                    ("Móng Vuốt Xé Toạc (Tearing Talons)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Bạch Hổ Phệ Huyết (White Tiger Blood-Rend)", "White Tiger Blood-Rend", "major",
                             "Your critical hits and every 4th hit inflict 1 Bleed stack for 5 s (once per 1.5 s)."),
                "minors": [
                    eff("Mùi Máu Kích Thích (Blood-Scent Frenzy)", "Blood-Scent Frenzy", "minor", "Deal L5 +12 against Bleeding foes."),
                    eff("Xuyên Thịt (Flesh-Piercing Fang)", "Flesh-Piercing Fang", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "ho_khieu", "name": "Hổ Khiếu", "gloss": "Apex Tiger Roar",
                "small_name": "Khiếu Khí", "small": [("companion_power_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Sơn Lâm Chấn Động (Mountain-Shaking Roar)", [("companion_power_pct", [], 2.5)]),
                    ("Lao Tới Như Chớp (Pouncing Gale)", [("companion_speed_pct", [], 2.5)]),
                    ("Oai Linh Thú Vương (Beast-King Dread)", [("companion_power_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Bạch Hổ Chấn Sơn Khiếu (Mountain-Shaking Tiger Roar)", "Mountain-Shaking Tiger Roar", "major",
                             "At fight start and every 10 s, inflict 1 Afraid stack on the foe for 3 s and grant +15% companion power for 4 s."),
                "minors": [
                    eff("Tiếng Gầm Áp Đảo (Overwhelming Roar)", "Overwhelming Roar", "minor", "+10% companion power."),
                    eff("Nhịp Vồ Dữ Dội (Fierce Pounce)", "Fierce Pounce", "minor", "+8% companion speed."),
                ],
            },
            {
                "id": "cuong_bo", "name": "Cuồng Bạo", "gloss": "Apex Frenzy",
                "small_name": "Cuồng Khí", "small": [("crit_damage_pct", [], 2.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Nanh Vuốt Điên Cuồng (Frenzied Fang)", [("crit_damage_pct", [], 2.5)]),
                    ("Đòn Kết Liễu (Apex Finisher)", [("attack_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Sát Khí Ngút Trời (Sky-Piercing Ferocity)", [("crit_damage_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Hung Hổ Phản Phệ (Frenzied Tiger Counter)", "Frenzied Tiger Counter", "major",
                             "When the foe is below 50% health, gain +20% crit damage and +12% companion speed."),
                "minors": [
                    eff("Mạnh Mẽ Tuyệt Đối (Raw Apex Might)", "Raw Apex Might", "minor", "+15% crit damage."),
                    eff("Săn Bắt Lão Luyện (Apex Hunter)", "Apex Hunter", "minor", "Hunting expeditions yield +15% more beast materials."),
                ],
            },
            {
                "id": "huyen_kim_cot", "name": "Huyền Kim Cốt", "gloss": "Iron-Boned Frame",
                "small_name": "Cốt Khí", "small": [("defense_pct", [], 1.5), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Xương Sắt Bạch Hổ (Iron Tiger Bone)", [("defense_pct", [], 2.5)]),
                    ("Da Dày Chịu Đòn (Thick Pelt)", [("defense_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                    ("Bất Khuất Thú Vương (Unyielding Predator)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": eff("Bạch Hổ Thiết Cốt (Iron-Bone Tiger Frame)", "Iron-Bone Tiger Frame", "major",
                             "When you take a hit, gain 1 Metal buff stack for 4 s (once per 2 s) and reduce incoming damage by 6%."),
                "minors": [
                    eff("Thân Thể Cương Cứng (Steeled Frame)", "Steeled Frame", "minor", "+8% defense."),
                    eff("Hổ Phách Lực (Tiger Sinew)", "Tiger Sinew", "minor", "Your companion ignores 10% of enemy block."),
                ],
            },
        ],
        "capstones": [
            cap("khuu_huyet", "Vạn Thú Phục Tùng (Apex Blood-Frenzy)", "Apex Blood-Frenzy", 'keystone',
                "Each Bleed stack on the foe grants +8% companion power and +4% crit chance (up to 5 stacks).",
                "Your healing from all sources is reduced by 25%."),
            cap("kim_sat", "Tây Phương Canh Kim Sát Chủ (Western Metal Slaughter Sovereign)", "Western Metal Slaughter Sovereign", 'keystone',
                "Your Metal hits and companion strikes gain +25% armor penetration and deal L5 +25 to foes below 50% health.",
                "Your evade is reduced by 10 percentage points."),
            cap("ho_khieu", "Bạch Hổ Thôn Thiên (Sky-Devouring White Tiger)", "Sky-Devouring White Tiger", 'keystone',
                "Your companion gains +30% companion power and +15% companion speed; every 4th hit triggers a free Physical maul (c 0.50).",
                "Your art cooldowns are 15% slower."),
        ],
    },

    # ------------------------------------------------------------------
    # 124. Cộng Sinh Đạo — Way of Symbiosis (companion)
    # ------------------------------------------------------------------
    {
        "id": "cong_sinh",
        "name": "Cộng Sinh Đạo",
        "title": "Đồng Tâm Cộng Mệnh",
        "gloss": "Way of Symbiosis",
        "summary": "Shared healing and buff circulation between cultivator and companion, building bonded endurance.",
        "category": "companion",
        "accent": "#4DB6AC",
        "req": {},
        "silhouette": "sil_cong_sinh",
        "road_name": "Cộng Mệnh Lộ",
        "road_spec": [("companion_health_pct", [], 2.0)],
        "start_name": "Ngộ Cộng Sinh (First Glimpse of Symbiosis)",
        "theme_stats": [
            "companion_health_pct", "companion_power_pct", "healing_pct", "healing_taken_pct",
            "khi_huyet_pct", "health_regen_pct", "linh_luc_regen_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "dong_sinh", "name": "Đồng Sinh", "gloss": "Shared Vitality",
                "small_name": "Sinh Khí", "small": [("khi_huyet_pct", [], 1.5), ("companion_health_pct", [], 1.5)],
                "notables": [
                    ("Chung Nhịp Tim (Shared Heartbeat)", [("khi_huyet_pct", [], 2.5)]),
                    ("Huyết Mạch Liên Thông (Linked Meridians)", [("companion_health_pct", [], 2.5)]),
                    ("Sinh Khí Tuần Hoàn (Circulating Vitality)", [("health_regen_pct", [], 2.5)]),
                ],
                "major": eff("Đồng Sinh Cộng Mệnh (Shared Life-Pulse)", "Shared Life-Pulse", "major",
                             "Whenever you restore health, gain +8% defense and +8% companion power for 4 s (once per 2 s)."),
                "minors": [
                    eff("Dưỡng Sinh Song Hành (Dual Nourishment)", "Dual Nourishment", "minor", "+10% healing power."),
                    eff("Mạch Máu Chung (Shared Pulse)", "Shared Pulse", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "ho_chuyen", "name": "Hỗ Chuyển", "gloss": "Mutual Buff Flow",
                "small_name": "Chuyển Khí", "small": [("linh_luc_regen_pct", [], 2.0), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Linh Khí Giao Hòa (Harmonized Qi)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Truyền Lực Cho Bạn (Share Strength)", [("companion_power_pct", [], 2.5)]),
                    ("Vòng Tuần Hoàn Khí (Qi Circulation)", [("linh_luc_regen_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Linh Tê Nhất Thể (One-Heart Qi Transfer)", "One-Heart Qi Transfer", "major",
                             "Whenever you gain a buff stack, restore 1.5% max linh lực and grant +6% companion speed for 4 s (once per 2 s)."),
                "minors": [
                    eff("Chia Sẻ Linh Lực (Shared Spirit Flow)", "Shared Spirit Flow", "minor", "+10% linh lực regeneration."),
                    eff("Hòa Quyện Khí Tức (Synchronized Breath)", "Synchronized Breath", "minor", "+8% companion power."),
                ],
            },
            {
                "id": "tinh_than_lien_ket", "name": "Liên Kết", "gloss": "Bonded Endurance",
                "small_name": "Kết Khí", "small": [("defense_pct", [], 1.5), ("companion_health_pct", [], 1.5)],
                "notables": [
                    ("Khiên Chung Một Lòng (Bonded Bulwark)", [("defense_pct", [], 2.5)]),
                    ("Bền Bỉ Song Hành (Joint Endurance)", [("companion_health_pct", [], 2.0), ("defense_pct", [], 1.0)]),
                    ("Khế Ước Bất Phá (Unbroken Pact)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Khế Ước Song Thủ (Bonded Guard Pact)", "Bonded Guard Pact", "major",
                             "Every 6 s in combat, gain a 10% max-health shield for 4 s and 1 Earth buff stack."),
                "minors": [
                    eff("Hộ Thuẫn Cộng Hưởng (Resonant Ward)", "Resonant Ward", "minor", "+8% defense."),
                    eff("Chăm Sóc Linh Thú (Harmonious Care)", "Harmonious Care", "minor", "Spirit beast feeding and bonding in your abode grants +15% affinity."),
                ],
            },
            {
                "id": "nhat_the_tinh_hoa", "name": "Hòa Hợp", "gloss": "Harmonic Cleansing",
                "small_name": "Hòa Khí", "small": [("healing_taken_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Lọc Độc Cùng Nhau (Mutual Purge)", [("healing_taken_pct", [], 2.5)]),
                    ("Hồi Phục Êm Dịu (Gentle Mending)", [("health_regen_pct", [], 2.5)]),
                    ("Tâm Giao Thanh Tịnh (Pure Bond)", [("healing_pct", [], 2.0)]),
                ],
                "major": eff("Song Tâm Tịnh Hóa (Twin-Heart Purification)", "Twin-Heart Purification", "major",
                             "Every 8 s in combat, cleanse 1 debuff from yourself and restore 4% max health."),
                "minors": [
                    eff("Nhựa Sống Liên Kết (Linked Sap)", "Linked Sap", "minor", "+12% health regeneration."),
                    eff("Dược Lực Cộng Hưởng (Shared Elixir)", "Shared Elixir", "minor", "Healing pills restore +10% more health."),
                ],
            },
            {
                "id": "dong_cong", "name": "Đồng Công", "gloss": "Synchronized Strike",
                "small_name": "Công Khí", "small": [("companion_power_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Đánh Cùng Một Nhịp (Strike in Unison)", [("companion_power_pct", [], 2.5)]),
                    ("Hiệp Lực Phá Địch (Combined Assault)", [("companion_power_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                    ("Sức Mạnh Gắn Kết (Bonded Might)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Song Kiếm Hợp Bích (Synchronized Companion Strike)", "Synchronized Companion Strike", "major",
                             "When you fire an art, trigger a free companion-assisted Physical hit (c 0.35, once per 3 s)."),
                "minors": [
                    eff("Hô Ứng Tức Thì (Instant Answer)", "Instant Answer", "minor", "+8% companion speed."),
                    eff("Tựa Lưng Chiến Đấu (Back-to-Back)", "Back-to-Back", "minor", "While above 70% health, deal L5 +10."),
                ],
            },
        ],
        "capstones": [
            cap("dong_sinh", "Đồng Mệnh Bất Tử (Shared-Fate Immortality)", "Shared-Fate Immortality", 'keystone',
                "Heal overflow grants a 6% max-health shield (once per 2 s), and every heal grants 1 Wood and 1 Earth buff stack.",
                "Your direct critical damage is reduced by 25%."),
            cap("ho_chuyen", "Vạn Pháp Quy Nhất Thể (All Arts Harmonized as One)", "All Arts Harmonized as One", 'keystone',
                "Every 4 s while you hold at least 2 buff stacks, restore 3% max health, 3% max linh lực, and gain +15% companion power.",
                "Your base attack is reduced by 12% (L2 -12)."),
            cap("dong_cong", "Cộng Sinh Vô Song (Unrivaled Symbiosis)", "Unrivaled Symbiosis", 'keystone',
                "Gain +25% companion power and +20% healing power; every 3rd art triggers a 0.45 synchronized strike that heals 3% max health.",
                "You cannot benefit from solitude bonuses (must fight with a companion)."),
        ],
    },

    # ------------------------------------------------------------------
    # 125. Côn Bằng Đạo — Way of the Kun-Peng (companion)
    # ------------------------------------------------------------------
    {
        "id": "con_bang",
        "name": "Côn Bằng Đạo",
        "title": "Bắc Minh Hóa Bằng",
        "gloss": "Way of the Kun-Peng",
        "summary": "Abyssal leviathan endurance that flips into sky-cleaving burst speed.",
        "category": "companion",
        "accent": "#29B6F6",
        "req": {},
        "silhouette": "sil_con_bang",
        "road_name": "Bắc Minh Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Ngộ Côn Bằng (First Glimpse of the Kun-Peng)",
        "theme_stats": [
            "khi_huyet_pct", "defense_pct", "companion_speed_pct", "companion_power_pct",
            "art_speed_pct", "element_affinity_pct", "evade_pct", "linh_luc_pct",
        ],
        "facets": [
            {
                "id": "bac_minh", "name": "Bắc Minh", "gloss": "Abyssal Leviathan",
                "small_name": "Côn Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Biển Sâu Thăm Thẳm (Abyssal Depth)", [("khi_huyet_pct", [], 2.5)]),
                    ("Vảy Côn Nặng Nề (Leviathan Scale)", [("defense_pct", [], 2.5)]),
                    ("Thủy Triều Tĩnh Lặng (Still Abyssal Tide)", [("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Bắc Minh Thâm Uyên (Northern Abyssal Endurance)", "Northern Abyssal Endurance", "major",
                             "During the first 8 s of combat, enter Abyssal State: reduce all incoming damage by 18% and gain 1 Water buff stack every 2 s."),
                "minors": [
                    eff("Thân Côn Khổng Lồ (Colossal Frame)", "Colossal Frame", "minor", "+10% max health."),
                    eff("Da Dày Chịu Sóng (Tide-Hardened Hide)", "Tide-Hardened Hide", "minor", "+8% defense."),
                ],
            },
            {
                "id": "hoa_bang", "name": "Hóa Bằng", "gloss": "Sky-Cleaving Transformation",
                "small_name": "Bằng Khí", "small": [("companion_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Cánh Bằng Chín Vạn Dặm (Ninety-Thousand-Li Wing)", [("companion_speed_pct", [], 2.5)]),
                    ("Vút Bay Lên Trời (Skyward Surge)", [("art_speed_pct", [], 2.5)]),
                    ("Chuyển Thế Côn Bằng (Kun-to-Peng Shift)", [("companion_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Hóa Bằng Kích Thiên (Peng Transformation Sky-Burst)", "Peng Transformation Sky-Burst", "major",
                             "After 8 s in combat, flip into Sky-Peng State: gain +25% companion speed, +15% art speed, and +10% evade for 8 s."),
                "minors": [
                    eff("Gió Nâng Cánh Lớn (Gale-Borne Wing)", "Gale-Borne Wing", "minor", "+10% companion speed."),
                    eff("Nhịp Chuyển Linh Hoạt (Swift Transformation)", "Swift Transformation", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "cuong_phong", "name": "Cuồng Phong", "gloss": "Gale-Borne Burst",
                "small_name": "Phong Khí", "small": [("evade_pct", [], 1.5), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Cuồng Phong Cuốn Sóng (Gale Churns the Sea)", [("evade_pct", [], 2.5)]),
                    ("Sức Mạnh Cánh Bằng (Peng-Wing Strike)", [("companion_power_pct", [], 2.5)]),
                    ("Linh Phong Hộ Thể (Gale Mantle)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Phù Dao Trực Thượng (Soaring Gale Ascent)", "Soaring Gale Ascent", "major",
                             "When you fire an art in Sky-Peng State, gain 1 Wind buff stack and fire a free Wind gust (c 0.35, once per 2 s)."),
                "minors": [
                    eff("Cánh Gió Lướt Nhanh (Wind-Gliding Plume)", "Wind-Gliding Plume", "minor", "+6% evade."),
                    eff("Vượt Biển Băng Trời (Cross Seas and Skies)", "Cross Seas and Skies", "minor", "Long-distance world travel costs 15% less time."),
                ],
            },
            {
                "id": "hai_trieu", "name": "Hải Triều", "gloss": "Tidal Reservoir",
                "small_name": "Triều Khí", "small": [("linh_luc_pct", [], 1.5), ("element_affinity_pct", ["thuy"], 1.5)],
                "notables": [
                    ("Biển Chứa Trăm Sông (Ocean Holds All Rivers)", [("linh_luc_pct", [], 2.5)]),
                    ("Thủy Nguyên Bắc Minh (Northern Water Essence)", [("element_affinity_pct", ["thuy"], 2.5)]),
                    ("Sóng Ngầm Cuồn Cuộn (Abyssal Undertow)", [("khi_huyet_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Kích Tam Thiên (Three-Thousand-Li Tidal Surge)", "Three-Thousand-Li Tidal Surge", "major",
                             "While above 60% linh lực, your hits inflict 1 Water debuff stack (once per 2 s) and deal L5 +12."),
                "minors": [
                    eff("Dung Lượng Hải Uyên (Abyssal Reservoir)", "Abyssal Reservoir", "minor", "+10% max linh lực."),
                    eff("Nước Biển Mát Lạnh (Deep-Sea Chill)", "Deep-Sea Chill", "minor", "+10% Water elemental affinity."),
                ],
            },
            {
                "id": "thien_du", "name": "Thiên Dực", "gloss": "Celestial Wing",
                "small_name": "Dực Khí", "small": [("companion_power_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Bóng Cánh Che Trời (Sky-Shadowing Wing)", [("companion_power_pct", [], 2.5)]),
                    ("Gió Lốc Phá Trận (Whirlwind Break)", [("art_speed_pct", [], 2.0), ("companion_speed_pct", [], 1.0)]),
                    ("Cân Bằng Âm Dương Biển Trời (Sea-Sky Balance)", [("defense_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Côn Bằng Hoán Thể (Kun-Peng Cycle)", "Kun-Peng Cycle", "major",
                             "Every 12 s in combat, restore 6% max health and 6% max linh lực as you shift between Abyssal and Sky states."),
                "minors": [
                    eff("Đôi Cánh Khổng Lồ (Titan Wingspan)", "Titan Wingspan", "minor", "+10% companion power."),
                    eff("Tránh Sóng Dữ (Ride the Swell)", "Ride the Swell", "minor", "Reduce incoming periodic damage by 15%."),
                ],
            },
        ],
        "capstones": [
            cap("bac_minh", "Bắc Minh Bất Hoại (Indestructible Northern Abyss)", "Indestructible Northern Abyss", 'keystone',
                "While in Abyssal State, reduce incoming damage by 30% and gain a 12% max-health shield at fight start.",
                "Your evade is reduced by 12 percentage points during Abyssal State."),
            cap("hoa_bang", "Cửu Vạn Lý Phong Bằng (Ninety-Thousand-Li Sky-Peng)", "Ninety-Thousand-Li Sky-Peng", 'keystone',
                "Sky-Peng State lasts the rest of the fight after 8 s, granting +35% companion speed and +20% Wind/Water damage (L5 +20).",
                "Your base defense is reduced by 15% after transforming."),
            cap("hai_trieu", "Hải Thiên Nhất Sắc (Sea and Sky as One)", "Sea and Sky as One", 'keystone',
                "Hold both Water and Wind benefits together: each Water stack grants +3% defense and each Wind stack grants +5% companion speed.",
                "Your art linh lực costs are 15% higher."),
        ],
    },

    # ------------------------------------------------------------------
    # 126. Huyền Thú Đạo — Way of Primordial Beasts (companion)
    # ------------------------------------------------------------------
    {
        "id": "huyen_thu",
        "name": "Huyền Thú Đạo",
        "title": "Thái Cổ Thú Hồn",
        "gloss": "Way of Primordial Beasts",
        "summary": "Ancestral bloodline awakening, raw physique surge, and supreme spirit-beast taming mastery.",
        "category": "companion",
        "accent": "#A1887F",
        "req": {},
        "silhouette": "sil_huyen_thu",
        "road_name": "Thái Cổ Lộ",
        "road_spec": [("taming_chance", [], 2.5)],
        "start_name": "Ngộ Huyền Thú (First Glimpse of Primordial Beasts)",
        "theme_stats": [
            "taming_chance", "companion_power_pct", "companion_health_pct", "companion_speed_pct",
            "khi_huyet_pct", "attack_pct", "defense_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "co_huyet", "name": "Cổ Huyết", "gloss": "Ancestral Bloodline",
                "small_name": "Huyết Khí", "small": [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Máu Thú Cổ Đại (Ancient Beast Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Gân Cốt Hồng Hoang (Primordial Sinew)", [("attack_pct", [], 2.5)]),
                    ("Thức Tỉnh Huyết Mạch (Awakened Vein)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": eff("Thái Cổ Huyết Mạch (Primordial Bloodline Surge)", "Primordial Bloodline Surge", "major",
                             "At fight start, awaken your ancestral beast bloodline: gain +15% max health, +10% attack, and +12% companion power for 12 s."),
                "minors": [
                    eff("Huyết Khí Dồi Dào (Vigorous Bloodline)", "Vigorous Bloodline", "minor", "+10% max health."),
                    eff("Sức Vóc Hồng Hoang (Primordial Brawn)", "Primordial Brawn", "minor", "+8% attack."),
                ],
            },
            {
                "id": "nguy_ap", "name": "Uy Áp", "gloss": "Primal Dominance",
                "small_name": "Uy Khí", "small": [("companion_power_pct", [], 1.5), ("taming_chance", [], 1.5)],
                "notables": [
                    ("Thú Hoàng Uy Nghi (Beast-Sovereign Aura)", [("companion_power_pct", [], 2.5)]),
                    ("Nhiếp Phục Linh Thú (Subdue Spirit Beasts)", [("taming_chance", [], 3.0)]),
                    ("Áp Chế Bầy Đàn (Primal Command)", [("companion_speed_pct", [], 2.0)]),
                ],
                "major": eff("Hồng Hoang Thú Uy (Primordial Beast Dominance)", "Primordial Beast Dominance", "major",
                             "Your companion gains +18% companion power against beasts and non-human foes, and inflicts 1 Pressed stack every 4 s."),
                "minors": [
                    eff("Bắt Giữ Dễ Dàng (Dominion Taming)", "Dominion Taming", "minor", "+18% spirit-beast taming chance."),
                    eff("Đòn Nặng Trấn Áp (Beast Crushing Presence)", "Beast Crushing Presence", "minor", "+10% companion power."),
                ],
            },
            {
                "id": "cuong_the", "name": "Cương Thể", "gloss": "Indomitable Beast-Hide",
                "small_name": "Thể Khí", "small": [("defense_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Da Thú Cổ (Ancient Hide)", [("defense_pct", [], 2.5)]),
                    ("Kháng Độc Hồng Hoang (Primal Immunity)", [("status_resist_pct", [], 2.5)]),
                    ("Sức Chịu Đựng Hoang Dã (Feral Toughness)", [("companion_health_pct", [], 2.0), ("defense_pct", [], 1.0)]),
                ],
                "major": eff("Thái Cổ Kim Cang Bì (Primordial Diamond-Hide)", "Primordial Diamond-Hide", "major",
                             "Reduce incoming Physical damage by 12% and gain 1 Earth buff stack whenever you are hit (once per 2 s)."),
                "minors": [
                    eff("Thịt Chắc Da Dày (Iron-Clad Pelt)", "Iron-Clad Pelt", "minor", "+10% defense."),
                    eff("Không Sợ Tà Khí (Untamed Resilience)", "Untamed Resilience", "minor", "+12% status resistance."),
                ],
            },
            {
                "id": "thu_hon", "name": "Thú Hồn", "gloss": "Beast-Soul Awakening",
                "small_name": "Hồn Khí", "small": [("companion_health_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Hồn Thú Nhập Thể (Beast-Soul Infusion)", [("companion_health_pct", [], 2.5)]),
                    ("Nhanh Nhẹn Hoang Dã (Feral Agility)", [("companion_speed_pct", [], 2.5)]),
                    ("Hiệp Lực Hung Thú (Savage Synergy)", [("companion_power_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Thú Hồn Khế (Primordial Beast-Soul Pact)", "Primordial Beast-Soul Pact", "major",
                             "Every 4th hit you land triggers a free Physical beast-soul strike (c 0.40) and grants +10% companion speed for 3 s."),
                "minors": [
                    eff("Thú Hồn Bền Bỉ (Enduring Beast-Soul)", "Enduring Beast-Soul", "minor", "+12% companion health."),
                    eff("Nhịp Thú Cuồng Nhiệt (Feral Tempo)", "Feral Tempo", "minor", "+8% companion speed."),
                ],
            },
            {
                "id": "hoang_da", "name": "Hoang Dã", "gloss": "Untamed Wilds",
                "small_name": "Dã Khí", "small": [("taming_chance", [], 2.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Bản Năng Săn Mồi (Hunting Instinct)", [("attack_pct", [], 2.0), ("companion_speed_pct", [], 1.0)]),
                    ("Thuần Phục Dã Thú (Wilderness Tamer)", [("taming_chance", [], 3.0)]),
                    ("Sức Mạnh Nguyên Thủy (Raw Primal Might)", [("companion_power_pct", [], 2.0)]),
                ],
                "major": eff("Bản Năng Thú Vương (Beast-King Instinct)", "Beast-King Instinct", "major",
                             "When your health falls below 50%, gain +20% attack and +20% companion power for the rest of the fight."),
                "minors": [
                    eff("Nghe Tiếng Gọi Rừng Sâu (Call of the Deep Wilds)", "Call of the Deep Wilds", "minor", "Spirit-beast encounters in the wild are 20% easier to pacify or tame."),
                    eff("Hồi Sức Hoang Dã (Feral Second Wind)", "Feral Second Wind", "minor", "Restore 2% max health every 5 s while below 60% health."),
                ],
            },
        ],
        "capstones": [
            cap("co_huyet", "Thái Cổ Huyết Tôn (Primordial Bloodline Sovereign)", "Primordial Bloodline Sovereign", 'keystone',
                "Primordial Bloodline Surge lasts the entire fight and grants +25% max health and +20% Physical damage (L5 +20).",
                "Your elemental art damage is reduced by 25% (L2 -25)."),
            cap("nguy_ap", "Vạn Thú Triều Tông (Ten-Thousand Beasts Pay Homage)", "Ten-Thousand Beasts Pay Homage", 'keystone',
                "Your companion gains +35% companion power and +20% companion speed; taming chance rises by +25%.",
                "Your own art speed is 15% slower."),
            cap("cuong_the", "Hồng Hoang Bất Bại Thể (Untamed Primordial Body)", "Untamed Primordial Body", 'keystone',
                "Gain +20% defense, +25% status resistance, and ignore Stagger/Pressed while you hold any Earth buff stack.",
                "Your evade is reduced by 12 percentage points."),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("trung_swarm", "Endless Sky-Swarm"), ("phuong", "Nine-Plume Conflagration")),
    (("hac", "Nine-Cloud Immortal Crane"), ("bach_ho", "Apex Blood-Frenzy")),
    (("ho_fox", "Nine-Tail Illusion World"), ("huyen_thu", "Primordial Bloodline Sovereign")),
    (("cong_sinh", "Shared-Fate Immortality"), ("con_bang", "Ninety-Thousand-Li Sky-Peng")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 119. trung_swarm ===
    "Myriad Insects Take Flight": _dao_eff(
        "trung_swarm",
        "Your companion gains +14% companion speed and +8% companion power for the first 10 s of each fight.",
        [
            {"id": "eff:Myriad Insects Take Flight", "on": "always",
             "if": [{"read": "time", "op": "<=", "value": 10.0}],
             "do": [{"mod": {"companion_speed": 14, "companion_power": 8}}]},
        ],
    ),
    "Restless Brood": _dao_eff(
        "trung_swarm",
        "+10% companion speed.",
        [{"id": "eff:Restless Brood", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Tame Rare Broods": _world_eff(
        "trung_swarm",
        "Beast and insect taming attempts gain +15% success chance.",
        "spirit_beast",
    ),
    "Armor-Gnawing Mandibles": _dao_eff(
        "trung_swarm",
        "Every 3 hits you or your swarm land inflict 1 Eroded stack for 5 s (once per 1.5 s).",
        [
            {"id": "eff:Armor-Gnawing Mandibles cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "trung_swarm_gnaw_cnt", "add": 1}}]},
            {"id": "eff:Armor-Gnawing Mandibles proc", "on": "hit_landed",
             "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.trung_swarm_gnaw_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "trung_swarm_gnaw_cnt", "set": 0}},
                    {"status": {"id": "eroded", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
        counters=[{"id": "trung_swarm_gnaw_cnt", "cap": 3}],
    ),
    "Serrated Mandible": _dao_eff(
        "trung_swarm",
        "+10% armor penetration.",
        [{"id": "eff:Serrated Mandible", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Split Chitin": _dao_eff(
        "trung_swarm",
        "Hits against Eroded foes deal L5 +10.",
        [{"id": "eff:Split Chitin", "on": "always",
          "if": [{"read": "foe.status.eroded", "op": ">=", "value": 1}],
          "do": [{"mod": {"L5": 10}}]}],
    ),
    "Hundred-Venom Swarm": _dao_eff(
        "trung_swarm",
        "Every 2 s in combat, your swarm inflicts 1 Wood debuff stack for 4 s and extends active debuffs by +10%.",
        [
            {"id": "eff:Hundred-Venom Swarm tick", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "wood", "n": 1, "for": 4, "side": "foe"}}]},
            {"id": "eff:Hundred-Venom Swarm dur", "on": "always",
             "do": [{"mod": {"stack_dur": 10}}]},
        ],
    ),
    "Lingering Sting": _dao_eff(
        "trung_swarm",
        "+15% elemental stack duration.",
        [{"id": "eff:Lingering Sting", "on": "always", "do": [{"mod": {"stack_dur": 15}}]}],
    ),
    "Blood-Fed Brood": _dao_eff(
        "trung_swarm",
        "Gain +2% leech on periodic damage ticks.",
        [{"id": "eff:Blood-Fed Brood", "on": "always", "do": [{"mod": {"leech_on_ticks": 2}}]}],
    ),
    "Golden Cicada Molt": _dao_eff(
        "trung_swarm",
        "Once per 12 s when you take a hit, gain a 10% max-health shield for 4 s and +8% evade for 3 s.",
        [
            {"id": "eff:Golden Cicada Molt hit", "on": "was_hit", "limit": {"cooldown": 12.0},
             "do": [{"shield": {"share": 0.10, "for": 4}},
                    {"counter": {"id": "trung_swarm_molt_ev", "set": 1}}]},
            {"id": "eff:Golden Cicada Molt ev", "on": "always",
             "if": [{"read": "own.counter.trung_swarm_molt_ev", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 8}}]},
        ],
        counters=[{"id": "trung_swarm_molt_ev", "cap": 1, "each_for": 3.0}],
    ),
    "Hardened Carapace": _dao_eff(
        "trung_swarm",
        "+10% status resistance.",
        [{"id": "eff:Hardened Carapace", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Leaf-Mantle Camouflage": _world_eff(
        "trung_swarm",
        "In herb valleys and forests, gather +12% more spirit herbs.",
        "herb_field",
    ),
    "Swarm Counter-Sting": _dao_eff(
        "trung_swarm",
        "When you evade an attack, your swarm immediately delivers a free Wood hit (c 0.35, once per 1.5 s).",
        [
            {"id": "eff:Swarm Counter-Sting", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.35, "dtype": "elem"}}]},
        ],
    ),
    "Fast-Acting Ichor": _dao_eff(
        "trung_swarm",
        "Your hits against foes with Wood debuffs restore 1% max health (once per 2 s).",
        [
            {"id": "eff:Fast-Acting Ichor", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "foe.debuff.wood", "op": ">=", "value": 1}],
             "do": [{"heal": {"share": 0.01}}]},
        ],
    ),
    "Dense Cloud": _dao_eff(
        "trung_swarm",
        "+6% evade.",
        [{"id": "eff:Dense Cloud", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Thousand-Mandible Attrition": _dao_eff(
        "trung_swarm",
        "Each Eroded stack on the foe grants your swarm +6% companion power and +4% companion speed (up to 5 stacks). Closes: Your direct basic attacks deal 20% less damage (L2 -20).",
        [
            {"id": "eff:Thousand-Mandible Attrition", "on": "always",
             "scale": {"read": "foe.status.eroded", "per": 1, "cap": 5},
             "do": [{"mod": {"companion_power": 6, "companion_speed": 4}}]},
            {"id": "eff:Thousand-Mandible Attrition closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -20, "kind": "basic"}}]},
        ],
    ),
    "Myriad-Gu Soul Devour": _dao_eff(
        "trung_swarm",
        "Whenever a periodic tick damages the foe, inflict 1 Wood debuff stack (once per 1 s) and drain 1% of their max linh lực. Closes: Your own healing taken is reduced by 20%.",
        [
            {"id": "eff:Myriad-Gu Soul Devour", "on": "tick_dealt", "limit": {"cooldown": 1.0},
             "do": [{"stacks": {"el": "wood", "n": 1, "for": 4, "side": "foe"}},
                    {"burn_qi": {"of": "qi_max", "share": 0.01}}]},
            {"id": "eff:Myriad-Gu Soul Devour closes", "on": "always", "fixed": True,
             "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),
    "Endless Sky-Swarm": _dao_eff(
        "trung_swarm",
        "Gain +25% companion speed and +15% companion power; every 5th hit triggers a bonus Wood swarm strike (c 0.45). Closes: Your max health is reduced by 15%.",
        [
            {"id": "eff:Endless Sky-Swarm mod", "on": "always",
             "do": [{"mod": {"companion_speed": 25, "companion_power": 15}}]},
            {"id": "eff:Endless Sky-Swarm cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "trung_swarm_endless_cnt", "add": 1}}]},
            {"id": "eff:Endless Sky-Swarm hit", "on": "hit_landed",
             "if": [{"read": "own.counter.trung_swarm_endless_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "trung_swarm_endless_cnt", "set": 0}},
                    {"free_hit": {"c": 0.45, "dtype": "elem"}}]},
        ],
        counters=[{"id": "trung_swarm_endless_cnt", "cap": 5}],
        pool_more={"n_body": 0.85},
    ),

    # === 120. phuong ===
    "Vermilion Blazing Wings": _dao_eff(
        "phuong",
        "Every 2nd art you fire grants 2 Fire buff stacks and inflicts 2 Fire debuff stacks on the foe.",
        [
            {"id": "eff:Vermilion Blazing Wings cnt", "on": "art_fired",
             "do": [{"counter": {"id": "phuong_wing_cnt", "add": 1}}]},
            {"id": "eff:Vermilion Blazing Wings proc", "on": "art_fired",
             "if": [{"read": "own.counter.phuong_wing_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "phuong_wing_cnt", "set": 0}},
                    {"stacks": {"el": "fire", "n": 2, "for": 5, "side": "own"}},
                    {"stacks": {"el": "fire", "n": 2, "for": 5, "side": "foe"}}]},
        ],
        counters=[{"id": "phuong_wing_cnt", "cap": 2}],
    ),
    "Feather Spark": _dao_eff(
        "phuong",
        "+10% Fire elemental affinity.",
        [{"id": "eff:Feather Spark", "on": "always", "do": [{"mod": {"L4": 10, "dtype": "fire"}}]}],
    ),
    "Soaring Ember": _dao_eff(
        "phuong",
        "+8% companion power.",
        [{"id": "eff:Soaring Ember", "on": "always", "do": [{"mod": {"companion_power": 8}}]}],
    ),
    "Rebirth from the Ashes": _dao_eff(
        "phuong",
        "Once per fight, refuse Down at 1 health, heal 25% of your max health, and cleanse 2 debuffs.",
        [
            {"id": "eff:Rebirth from the Ashes", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.001}},
                    {"heal": {"share": 0.25}},
                    {"cleanse": {"n": 2}},
                    {"counter": {"id": "phuong_reborn", "set": 1}}]},
        ],
        counters=[{"id": "phuong_reborn", "cap": 2}],
    ),
    "Lifesaving Spark": _dao_eff(
        "phuong",
        "+12% healing power.",
        [{"id": "eff:Lifesaving Spark", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Kindled Recovery": _dao_eff(
        "phuong",
        "When your health drops below 40%, restore 6% max health (once per fight).",
        [
            {"id": "eff:Kindled Recovery", "on": "pulse", "limit": {"per_fight": 1},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.40}],
             "do": [{"heal": {"share": 0.06}}]},
        ],
    ),
    "Phoenix Flame Purification": _dao_eff(
        "phuong",
        "Every 5 s in combat, cleanse 1 debuff from yourself and gain 1 Fire buff stack for 5 s.",
        [
            {"id": "eff:Phoenix Flame Purification", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"n": 1}},
                    {"stacks": {"el": "fire", "n": 1, "for": 5, "side": "own"}}]},
        ],
    ),
    "Cauterizing Flame": _dao_eff(
        "phuong",
        "+12% status resistance.",
        [{"id": "eff:Cauterizing Flame", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Phoenix-Flame Furnace": _world_eff(
        "phuong",
        "Alchemy refining gains +8% success chance.",
        "alchemy",
    ),
    "Nine-Heavens Phoenix Cry": _dao_eff(
        "phuong",
        "At fight start and every 10 s, unleash a sonic Fire wave (c 0.45) that applies 2 Fire debuff stacks.",
        [
            {"id": "eff:Nine-Heavens Phoenix Cry start", "on": "fight_start",
             "do": [{"free_hit": {"c": 0.45, "dtype": "fire"}},
                    {"stacks": {"el": "fire", "n": 2, "for": 5, "side": "foe"}}]},
            {"id": "eff:Nine-Heavens Phoenix Cry pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"free_hit": {"c": 0.45, "dtype": "fire"}},
                    {"stacks": {"el": "fire", "n": 2, "for": 5, "side": "foe"}}]},
        ],
    ),
    "Phoenix Gaze": _dao_eff(
        "phuong",
        "+6% crit chance.",
        [{"id": "eff:Phoenix Gaze", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Scorching Crest": _dao_eff(
        "phuong",
        "+15% crit damage.",
        [{"id": "eff:Scorching Crest", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Solar Phoenix Crown": _dao_eff(
        "phuong",
        "While above 60% health, your Fire hits deal L5 +18 and your companion gains +12% companion power.",
        [
            {"id": "eff:Solar Phoenix Crown fire", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.60}],
             "do": [{"mod": {"L5": 18, "dtype": "fire"}}]},
            {"id": "eff:Solar Phoenix Crown comp", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.60}],
             "do": [{"mod": {"companion_power": 12}}]},
        ],
    ),
    "Dawn Warmth": _dao_eff(
        "phuong",
        "+1% health regen per pulse.",
        [{"id": "eff:Dawn Warmth", "on": "always", "do": [{"mod": {"hregen": 1}}]}],
    ),
    "Flame Resonance": _dao_eff(
        "phuong",
        "Your Fire crits restore 2% max health (once per 2 s).",
        [
            {"id": "eff:Flame Resonance", "on": "crit", "filter": {"dtype": "fire"}, "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.02}}]},
        ],
    ),
    "Immortal Phoenix Rebirth": _dao_eff(
        "phuong",
        "Your ash-rebirth heals 45% of max health instead of 25%, cleanses all debuffs, and unleashes a Fire burst (c 0.85). Closes: Your base block rating is reduced by 20.",
        [
            {"id": "eff:Immortal Phoenix Rebirth", "on": "refused", "limit": {"per_fight": 1},
             "if": [{"read": "own.counter.phuong_reborn", "op": ">=", "value": 1}],
             "do": [{"heal": {"share": 0.20}},
                    {"cleanse": {"n": 10}},
                    {"free_hit": {"c": 0.85, "dtype": "fire"}}]},
            {"id": "eff:Immortal Phoenix Rebirth closes", "on": "always", "fixed": True,
             "do": [{"mod": {"block": -20}}]},
        ],
    ),
    "Nine-Plume Conflagration": _dao_eff(
        "phuong",
        "Each Fire buff stack you hold grants +3% companion power and +4% Fire damage (L5 +4 per stack, cap +24). Closes: You cannot inflict Ice or Water debuff stacks.",
        [
            {"id": "eff:Nine-Plume Conflagration", "on": "always",
             "scale": {"read": "own.buff.fire", "per": 1, "cap": 6},
             "do": [{"mod": {"companion_power": 3, "L5": 4}}]},
        ],
    ),
    "All Birds Bow to the Phoenix": _dao_eff(
        "phuong",
        "Your companion gains +25% companion power and every companion-tempo pulse triggers a 0.35 Fire plumage strike. Closes: Your art linh lực costs are 15% higher.",
        [
            {"id": "eff:All Birds Bow mod", "on": "always",
             "do": [{"mod": {"companion_power": 25, "cost_red": -0.15}}]},
            {"id": "eff:All Birds Bow pulse", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c": 0.35, "dtype": "fire"}}]},
        ],
    ),

    # === 121. hac ===
    "White Crane Skims the Clouds": _dao_eff(
        "hac",
        "When you evade an attack, gain 1 Wind buff stack for 5 s and +10% companion speed for 4 s.",
        [
            {"id": "eff:White Crane Skims the Clouds", "on": "evaded",
             "do": [{"stacks": {"el": "wind", "n": 1, "for": 5, "side": "own"}},
                    {"counter": {"id": "hac_skim_spd", "set": 1}}]},
            {"id": "eff:White Crane Skims the Clouds mod", "on": "always",
             "if": [{"read": "own.counter.hac_skim_spd", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_speed": 10}}]},
        ],
        counters=[{"id": "hac_skim_spd", "cap": 1, "each_for": 4.0}],
    ),
    "Crane Traceless Step": _dao_eff(
        "hac",
        "+6% evade.",
        [{"id": "eff:Crane Traceless Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Soaring Journey": _world_eff(
        "hac",
        "World travel speed increases by +12%.",
        "travel",
    ),
    "Immortal Crane Swoop": _dao_eff(
        "hac",
        "Every 3rd hit you land gains +25% armor penetration and inflicts 1 Exposed stack for 4 s.",
        [
            {"id": "eff:Immortal Crane Swoop cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "hac_swoop_cnt", "add": 1}}]},
            {"id": "eff:Immortal Crane Swoop proc", "on": "hit_landed",
             "if": [{"read": "own.counter.hac_swoop_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "hac_swoop_cnt", "set": 0}},
                    {"mod": {"pen": 25}},
                    {"status": {"id": "exposed", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
        counters=[{"id": "hac_swoop_cnt", "cap": 3}],
    ),
    "Cloud-Piercing Strike": _dao_eff(
        "hac",
        "+10% pierce.",
        [{"id": "eff:Cloud-Piercing Strike", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Clear Horizon Sight": _dao_eff(
        "hac",
        "+12% accuracy.",
        [{"id": "eff:Clear Horizon Sight", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Pine-and-Crane Serenity": _dao_eff(
        "hac",
        "Every 6 s in combat, restore 3% max health and 3% max linh lực if you have not been hit in the last 2 s.",
        [
            {"id": "eff:Pine-and-Crane Serenity hit", "on": "was_hit",
             "do": [{"counter": {"id": "hac_recent_hit", "set": 1}}]},
            {"id": "eff:Pine-and-Crane Serenity tick", "on": "pulse", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.counter.hac_recent_hit", "op": "==", "value": 0}],
             "do": [{"heal": {"share": 0.03}},
                    {"gain_qi": {"share": 0.03}}]},
        ],
        counters=[{"id": "hac_recent_hit", "cap": 1, "each_for": 2.0}],
    ),
    "Crane Enduring Lifespan": _world_eff(
        "hac",
        "+12% maximum lifespan.",
        "lifespan",
    ),
    "Untroubled Crane Spirit": _world_eff(
        "hac",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Crane Cry Clears the Sky": _dao_eff(
        "hac",
        "When you fire an art, gain +12% accuracy and +8% crit chance for 4 s.",
        [
            {"id": "eff:Crane Cry Clears the Sky art", "on": "art_fired",
             "do": [{"counter": {"id": "hac_cry_buff", "set": 1}}]},
            {"id": "eff:Crane Cry Clears the Sky mod", "on": "always",
             "if": [{"read": "own.counter.hac_cry_buff", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 12, "crit": 8}}]},
        ],
        counters=[{"id": "hac_cry_buff", "cap": 1, "each_for": 4.0}],
    ),
    "Graceful Wingbeat": _dao_eff(
        "hac",
        "+10% companion speed.",
        [{"id": "eff:Graceful Wingbeat", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Poised Beak": _dao_eff(
        "hac",
        "+6% crit chance.",
        [{"id": "eff:Poised Beak", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Feather-Cloak Wind Counter": _dao_eff(
        "hac",
        "When you evade an attack, deliver a free Wind counter-strike (c 0.40, once per 1.5 s).",
        [
            {"id": "eff:Feather-Cloak Wind Counter", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.40, "dtype": "force"}}]},
        ],
    ),
    "Effortless Dodge": _dao_eff(
        "hac",
        "Gain +10% evade against periodic ticks.",
        [{"id": "eff:Effortless Dodge", "on": "always", "do": [{"mod": {"tick_evade": 10}}]}],
    ),
    "Feather Guard": _dao_eff(
        "hac",
        "Gain +8% evade for the first 6 s of combat.",
        [
            {"id": "eff:Feather Guard", "on": "always",
             "if": [{"read": "time", "op": "<=", "value": 6.0}],
             "do": [{"mod": {"evade": 8}}]},
        ],
    ),
    "Nine-Cloud Immortal Crane": _dao_eff(
        "hac",
        "Each Wind buff stack grants +3% evade and +5% companion speed; evading restores 2% max linh lực. Closes: Your base block rating is reduced by 20.",
        [
            {"id": "eff:Nine-Cloud Immortal Crane scale", "on": "always",
             "scale": {"read": "own.buff.wind", "per": 1, "cap": 6},
             "do": [{"mod": {"evade": 3, "companion_speed": 5}}]},
            {"id": "eff:Nine-Cloud Immortal Crane ev", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"share": 0.02}}]},
            {"id": "eff:Nine-Cloud Immortal Crane closes", "on": "always", "fixed": True,
             "do": [{"mod": {"block": -20}}]},
        ],
    ),
    "Single Swoop Pierces the Clouds": _dao_eff(
        "hac",
        "Your hits ignore block and deal L5 +22 whenever your evade exceeds 35%. Closes: Your max health is reduced by 12%.",
        [
            {"id": "eff:Single Swoop Pierces", "on": "always",
             "do": [{"mod": {"ignore_block": 1}}]},
            {"id": "eff:Single Swoop Pierces dmg", "on": "always",
             "if": [{"read": "own.evade", "op": ">=", "value": 35}],
             "do": [{"mod": {"L5": 22}}]},
        ],
        pool_more={"n_body": 0.88},
    ),
    "Evergreen Crane Longevity": _dao_eff(
        "hac",
        "Double the healing and linh lực restoration of Pine-and-Crane Serenity and gain +20% status resistance. Closes: Your direct basic attack speed is 12% slower.",
        [
            {"id": "eff:Evergreen Crane mod", "on": "always",
             "do": [{"mod": {"status_resist": 20, "basic_speed": -12}}]},
            {"id": "eff:Evergreen Crane pulse", "on": "pulse", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.counter.hac_recent_hit", "op": "==", "value": 0}],
             "do": [{"heal": {"share": 0.03}},
                    {"gain_qi": {"share": 0.03}}]},
        ],
    ),

    # === 122. ho_fox ===
    "Heavenly Fox Bewitchment": _dao_eff(
        "ho_fox",
        "Your critical hits inflict 1 Charmed stack on the foe for 4 s (once per 2 s).",
        [
            {"id": "eff:Heavenly Fox Bewitchment", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"id": "charmed", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Soul-Teasing Smile": _dao_eff(
        "ho_fox",
        "+6% crit chance.",
        [{"id": "eff:Soul-Teasing Smile", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Sly Ambush": _dao_eff(
        "ho_fox",
        "Deal L5 +12 to Charmed foes.",
        [{"id": "eff:Sly Ambush", "on": "always",
          "if": [{"read": "foe.status.charmed", "op": ">=", "value": 1}],
          "do": [{"mod": {"L5": 12}}]}],
    ),
    "Nine-Tail Substitute": _dao_eff(
        "ho_fox",
        "Start each fight with 2 Decoys; whenever a Decoy absorbs a hit, gain +10% evade for 3 s.",
        [
            {"id": "eff:Nine-Tail Substitute start", "on": "fight_start",
             "do": [{"decoy": {"n": 2, "cap": 3}}]},
            {"id": "eff:Nine-Tail Substitute hit", "on": "decoy_struck",
             "do": [{"counter": {"id": "ho_fox_decoy_ev", "set": 1}}]},
            {"id": "eff:Nine-Tail Substitute mod", "on": "always",
             "if": [{"read": "own.counter.ho_fox_decoy_ev", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 10}}]},
        ],
        counters=[{"id": "ho_fox_decoy_ev", "cap": 1, "each_for": 3.0}],
    ),
    "Silken Tail-Slip": _dao_eff(
        "ho_fox",
        "+6% evade.",
        [{"id": "eff:Silken Tail-Slip", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Flickering Afterimage": _dao_eff(
        "ho_fox",
        "Every 10 s in combat, gain 1 Decoy (cap 3).",
        [
            {"id": "eff:Flickering Afterimage", "on": "pulse", "limit": {"cooldown": 10.0},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"decoy": {"n": 1, "cap": 3}}]},
        ],
    ),
    "Veiled Mist Shroud": _dao_eff(
        "ho_fox",
        "Every 8 s in combat, gain 1 Veiled stack for 4 s and inflict 1 Fogged stack on the foe for 3 s.",
        [
            {"id": "eff:Veiled Mist Shroud", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"status": {"id": "veiled", "stacks": 1, "dur": 4, "side": "own"}},
                    {"status": {"id": "fogged", "stacks": 1, "dur": 3, "side": "foe"}}]},
        ],
    ),
    "Mist Stealth": _dao_eff(
        "ho_fox",
        "+15% escape chance when fleeing danger.",
        [{"id": "eff:Mist Stealth", "on": "always", "do": [{"mod": {"escape": 15}}]}],
    ),
    "Silent Fox-Trot": _dao_eff(
        "ho_fox",
        "+8% status resistance.",
        [{"id": "eff:Silent Fox-Trot", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Ghostly Fox-Fire": _dao_eff(
        "ho_fox",
        "When a Decoy breaks or you land a crit, fire a free Chaos fox-fire spark (c 0.35, once per 1.5 s).",
        [
            {"id": "eff:Ghostly Fox-Fire decoy", "on": "decoy_struck", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.35, "dtype": "chaos"}}]},
            {"id": "eff:Ghostly Fox-Fire crit", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.35, "dtype": "chaos"}}]},
        ],
    ),
    "Wisp Spark": _dao_eff(
        "ho_fox",
        "+15% crit damage.",
        [{"id": "eff:Wisp Spark", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Enchanted Surge": _dao_eff(
        "ho_fox",
        "Crits restore 2% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Enchanted Surge", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"share": 0.02}}]},
        ],
    ),
    "Nine-Aperture Fox Mind": _dao_eff(
        "ho_fox",
        "Gain +15% soul resistance and +12% crit damage against foes afflicted by Charmed or Fogged.",
        [
            {"id": "eff:Nine-Aperture Fox Mind res", "on": "always",
             "do": [{"mod": {"soul_res": 15}}]},
            {"id": "eff:Nine-Aperture Fox Mind crit", "on": "always",
             "if": [{"any": [{"read": "foe.status.charmed", "op": ">=", "value": 1},
                             {"read": "foe.status.fogged", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"crit_mult": 12}}]},
        ],
    ),
    "Lucky Sidestep": _dao_eff(
        "ho_fox",
        "+10% soul resistance.",
        [{"id": "eff:Lucky Sidestep", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Fox-Charm Fortune": _world_eff(
        "ho_fox",
        "Gain +10% encounter fortune (cơ duyên) in world events.",
        "world_events",
    ),
    "Nine-Tail Illusion World": _dao_eff(
        "ho_fox",
        "Decoys cap at 4; each active Decoy grants +5% evade and +6% crit damage. Closes: Your max health is reduced by 18%.",
        [
            {"id": "eff:Nine-Tail Illusion World start", "on": "fight_start",
             "do": [{"decoy": {"n": 1, "cap": 4}},
                    {"counter": {"id": "ho_fox_decoy_cnt", "set": 1}}]},
            {"id": "eff:Nine-Tail Illusion World struck", "on": "decoy_struck",
             "do": [{"counter": {"id": "ho_fox_decoy_cnt", "add": -1}}]},
            {"id": "eff:Nine-Tail Illusion World scale", "on": "always",
             "scale": {"read": "own.counter.ho_fox_decoy_cnt", "per": 1, "cap": 4},
             "do": [{"mod": {"evade": 5, "crit_mult": 6}}]},
        ],
        counters=[{"id": "ho_fox_decoy_cnt", "cap": 4}],
        pool_more={"n_body": 0.82},
    ),
    "World-Turning Enchantment": _dao_eff(
        "ho_fox",
        "Charmed foes deal 15% less damage to you and take +20% crit damage from all your hits. Closes: Your base block rating is reduced by 25.",
        [
            {"id": "eff:World-Turning Enchantment charm", "on": "always",
             "if": [{"read": "foe.status.charmed", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 15, "crit_mult": 20}}]},
            {"id": "eff:World-Turning Enchantment closes", "on": "always", "fixed": True,
             "do": [{"mod": {"block": -25}}]},
        ],
    ),
    "Nine-Tail Celestial Fox-Fire": _dao_eff(
        "ho_fox",
        "Every critical hit triggers a bonus Fox-Fire burst (c 0.45, once per 1.5 s) and adds 1 Dark buff stack. Closes: You deal 15% less non-crit basic damage (L2 -15).",
        [
            {"id": "eff:Nine-Tail Celestial Fox-Fire", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c": 0.45, "dtype": "chaos"}},
                    {"stacks": {"el": "dark", "n": 1, "for": 5, "side": "own"}}]},
            {"id": "eff:Nine-Tail Celestial Fox-Fire closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -15, "kind": "basic"}}]},
        ],
    ),

    # === 123. bach_ho ===
    "Geng-Metal Tiger Claw": _dao_eff(
        "bach_ho",
        "Every 3rd hit you land deals +15% Metal damage (L5 +15) and grants 1 Metal buff stack for 5 s.",
        [
            {"id": "eff:Geng-Metal Tiger Claw cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "bach_ho_claw_cnt", "add": 1}}]},
            {"id": "eff:Geng-Metal Tiger Claw proc", "on": "hit_landed",
             "if": [{"read": "own.counter.bach_ho_claw_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "bach_ho_claw_cnt", "set": 0}},
                    {"mod": {"L5": 15, "dtype": "phys"}},
                    {"stacks": {"el": "metal", "n": 1, "for": 5, "side": "own"}}]},
        ],
        counters=[{"id": "bach_ho_claw_cnt", "cap": 3}],
    ),
    "Geng-Metal Keenness": _dao_eff(
        "bach_ho",
        "+10% Metal elemental affinity.",
        [{"id": "eff:Geng-Metal Keenness", "on": "always", "do": [{"mod": {"L4": 10, "dtype": "phys"}}]}],
    ),
    "Steel-Clad Claw": _dao_eff(
        "bach_ho",
        "+8% attack.",
        [{"id": "eff:Steel-Clad Claw", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "White Tiger Blood-Rend": _dao_eff(
        "bach_ho",
        "Your critical hits and every 4th hit inflict 1 Bleed stack for 5 s (once per 1.5 s).",
        [
            {"id": "eff:White Tiger Blood-Rend crit", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"status": {"id": "bleed", "stacks": 1, "dur": 5, "side": "foe"}}]},
            {"id": "eff:White Tiger Blood-Rend cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "bach_ho_bleed_cnt", "add": 1}}]},
            {"id": "eff:White Tiger Blood-Rend hit", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "own.counter.bach_ho_bleed_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "bach_ho_bleed_cnt", "set": 0}},
                    {"status": {"id": "bleed", "stacks": 1, "dur": 5, "side": "foe"}}]},
        ],
        counters=[{"id": "bach_ho_bleed_cnt", "cap": 4}],
    ),
    "Blood-Scent Frenzy": _dao_eff(
        "bach_ho",
        "Deal L5 +12 against Bleeding foes.",
        [{"id": "eff:Blood-Scent Frenzy", "on": "always",
          "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
          "do": [{"mod": {"L5": 12}}]}],
    ),
    "Flesh-Piercing Fang": _dao_eff(
        "bach_ho",
        "+8% pierce.",
        [{"id": "eff:Flesh-Piercing Fang", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Mountain-Shaking Tiger Roar": _dao_eff(
        "bach_ho",
        "At fight start and every 10 s, inflict 1 Afraid stack on the foe for 3 s and grant +15% companion power for 4 s.",
        [
            {"id": "eff:Mountain-Shaking Tiger Roar start", "on": "fight_start",
             "do": [{"status": {"id": "afraid", "stacks": 1, "dur": 3, "side": "foe"}},
                    {"counter": {"id": "bach_ho_roar_pow", "set": 1}}]},
            {"id": "eff:Mountain-Shaking Tiger Roar pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "if": [{"read": "time", "op": ">=", "value": 10.0}],
             "do": [{"status": {"id": "afraid", "stacks": 1, "dur": 3, "side": "foe"}},
                    {"counter": {"id": "bach_ho_roar_pow", "set": 1}}]},
            {"id": "eff:Mountain-Shaking Tiger Roar mod", "on": "always",
             "if": [{"read": "own.counter.bach_ho_roar_pow", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_power": 15}}]},
        ],
        counters=[{"id": "bach_ho_roar_pow", "cap": 1, "each_for": 4.0}],
    ),
    "Overwhelming Roar": _dao_eff(
        "bach_ho",
        "+10% companion power.",
        [{"id": "eff:Overwhelming Roar", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Fierce Pounce": _dao_eff(
        "bach_ho",
        "+8% companion speed.",
        [{"id": "eff:Fierce Pounce", "on": "always", "do": [{"mod": {"companion_speed": 8}}]}],
    ),
    "Frenzied Tiger Counter": _dao_eff(
        "bach_ho",
        "When the foe is below 50% health, gain +20% crit damage and +12% companion speed.",
        [
            {"id": "eff:Frenzied Tiger Counter", "on": "always",
             "if": [{"read": "foe.hp_share", "op": "<", "value": 0.50}],
             "do": [{"mod": {"crit_mult": 20, "companion_speed": 12}}]},
        ],
    ),
    "Raw Apex Might": _dao_eff(
        "bach_ho",
        "+15% crit damage.",
        [{"id": "eff:Raw Apex Might", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Apex Hunter": _world_eff(
        "bach_ho",
        "Hunting expeditions yield +15% more beast materials.",
        "hunting",
    ),
    "Iron-Bone Tiger Frame": _dao_eff(
        "bach_ho",
        "When you take a hit, gain 1 Metal buff stack for 4 s (once per 2 s) and reduce incoming damage by 6%.",
        [
            {"id": "eff:Iron-Bone Tiger Frame hit", "on": "was_hit", "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "metal", "n": 1, "for": 4, "side": "own"}}]},
            {"id": "eff:Iron-Bone Tiger Frame def", "on": "always",
             "do": [{"mod": {"dampen_taken": 6}}]},
        ],
    ),
    "Steeled Frame": _dao_eff(
        "bach_ho",
        "+8% defense.",
        [{"id": "eff:Steeled Frame", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Tiger Sinew": _dao_eff(
        "bach_ho",
        "Your companion ignores 10% of enemy block.",
        [{"id": "eff:Tiger Sinew", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Apex Blood-Frenzy": _dao_eff(
        "bach_ho",
        "Each Bleed stack on the foe grants +8% companion power and +4% crit chance (up to 5 stacks). Closes: Your healing from all sources is reduced by 25%.",
        [
            {"id": "eff:Apex Blood-Frenzy", "on": "always",
             "scale": {"read": "foe.status.bleed", "per": 1, "cap": 5},
             "do": [{"mod": {"companion_power": 8, "crit": 4}}]},
            {"id": "eff:Apex Blood-Frenzy closes", "on": "always", "fixed": True,
             "do": [{"mod": {"heal_taken": -25}}]},
        ],
    ),
    "Western Metal Slaughter Sovereign": _dao_eff(
        "bach_ho",
        "Your Metal hits and companion strikes gain +25% armor penetration and deal L5 +25 to foes below 50% health. Closes: Your evade is reduced by 10 percentage points.",
        [
            {"id": "eff:Western Metal Slaughter pen", "on": "always",
             "do": [{"mod": {"pen": 25}}]},
            {"id": "eff:Western Metal Slaughter exec", "on": "always",
             "if": [{"read": "foe.hp_share", "op": "<", "value": 0.50}],
             "do": [{"mod": {"L5": 25}}]},
            {"id": "eff:Western Metal Slaughter closes", "on": "always", "fixed": True,
             "do": [{"mod": {"evade": -10}}]},
        ],
    ),
    "Sky-Devouring White Tiger": _dao_eff(
        "bach_ho",
        "Your companion gains +30% companion power and +15% companion speed; every 4th hit triggers a free Physical maul (c 0.50). Closes: Your art cooldowns are 15% slower.",
        [
            {"id": "eff:Sky-Devouring White Tiger mod", "on": "always",
             "do": [{"mod": {"companion_power": 30, "companion_speed": 15, "art_speed": -15}}]},
            {"id": "eff:Sky-Devouring White Tiger cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "bach_ho_maul_cnt", "add": 1}}]},
            {"id": "eff:Sky-Devouring White Tiger proc", "on": "hit_landed",
             "if": [{"read": "own.counter.bach_ho_maul_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "bach_ho_maul_cnt", "set": 0}},
                    {"free_hit": {"c": 0.50, "dtype": "phys"}}]},
        ],
        counters=[{"id": "bach_ho_maul_cnt", "cap": 4}],
    ),

    # === 124. cong_sinh ===
    "Shared Life-Pulse": _dao_eff(
        "cong_sinh",
        "Whenever you restore health, gain +8% defense and +8% companion power for 4 s (once per 2 s).",
        [
            {"id": "eff:Shared Life-Pulse heal", "on": "heal_restored", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "cong_sinh_pulse_buff", "set": 1}}]},
            {"id": "eff:Shared Life-Pulse mod", "on": "always",
             "if": [{"read": "own.counter.cong_sinh_pulse_buff", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 8, "companion_power": 8}}]},
        ],
        counters=[{"id": "cong_sinh_pulse_buff", "cap": 1, "each_for": 4.0}],
    ),
    "Dual Nourishment": _dao_eff(
        "cong_sinh",
        "+10% healing power.",
        [{"id": "eff:Dual Nourishment", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Shared Pulse": _dao_eff(
        "cong_sinh",
        "+10% healing received.",
        [{"id": "eff:Shared Pulse", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "One-Heart Qi Transfer": _dao_eff(
        "cong_sinh",
        "Whenever you gain a buff stack, restore 1.5% max linh lực and grant +6% companion speed for 4 s (once per 2 s).",
        [
            {"id": "eff:One-Heart Qi Transfer gain", "on": "buff_gained", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"share": 0.015}},
                    {"counter": {"id": "cong_sinh_qi_spd", "set": 1}}]},
            {"id": "eff:One-Heart Qi Transfer mod", "on": "always",
             "if": [{"read": "own.counter.cong_sinh_qi_spd", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_speed": 6}}]},
        ],
        counters=[{"id": "cong_sinh_qi_spd", "cap": 1, "each_for": 4.0}],
    ),
    "Shared Spirit Flow": _dao_eff(
        "cong_sinh",
        "+10% linh lực regeneration.",
        [{"id": "eff:Shared Spirit Flow", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Synchronized Breath": _dao_eff(
        "cong_sinh",
        "+8% companion power.",
        [{"id": "eff:Synchronized Breath", "on": "always", "do": [{"mod": {"companion_power": 8}}]}],
    ),
    "Bonded Guard Pact": _dao_eff(
        "cong_sinh",
        "Every 6 s in combat, gain a 10% max-health shield for 4 s and 1 Earth buff stack.",
        [
            {"id": "eff:Bonded Guard Pact", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"share": 0.10, "for": 4}},
                    {"stacks": {"el": "earth", "n": 1, "for": 5, "side": "own"}}]},
        ],
    ),
    "Resonant Ward": _dao_eff(
        "cong_sinh",
        "+8% defense.",
        [{"id": "eff:Resonant Ward", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Harmonious Care": _world_eff(
        "cong_sinh",
        "Spirit beast feeding and bonding in your abode grants +15% affinity.",
        "spirit_beast",
    ),
    "Twin-Heart Purification": _dao_eff(
        "cong_sinh",
        "Every 8 s in combat, cleanse 1 debuff from yourself and restore 4% max health.",
        [
            {"id": "eff:Twin-Heart Purification", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"cleanse": {"n": 1}},
                    {"heal": {"share": 0.04}}]},
        ],
    ),
    "Linked Sap": _dao_eff(
        "cong_sinh",
        "+12% health regeneration.",
        [{"id": "eff:Linked Sap", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Shared Elixir": _dao_eff(
        "cong_sinh",
        "Healing pills restore +10% more health.",
        [{"id": "eff:Shared Elixir", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Synchronized Companion Strike": _dao_eff(
        "cong_sinh",
        "When you fire an art, trigger a free companion-assisted Physical hit (c 0.35, once per 3 s).",
        [
            {"id": "eff:Synchronized Companion Strike", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c": 0.35, "dtype": "phys"}}]},
        ],
    ),
    "Instant Answer": _dao_eff(
        "cong_sinh",
        "+8% companion speed.",
        [{"id": "eff:Instant Answer", "on": "always", "do": [{"mod": {"companion_speed": 8}}]}],
    ),
    "Back-to-Back": _dao_eff(
        "cong_sinh",
        "While above 70% health, deal L5 +10.",
        [{"id": "eff:Back-to-Back", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.70}],
          "do": [{"mod": {"L5": 10}}]}],
    ),
    "Shared-Fate Immortality": _dao_eff(
        "cong_sinh",
        "Heal overflow grants a 6% max-health shield (once per 2 s), and every heal grants 1 Wood and 1 Earth buff stack. Closes: Your direct critical damage is reduced by 25%.",
        [
            {"id": "eff:Shared-Fate Immortality ovf", "on": "heal_overflow", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"share": 0.06, "for": 5}}]},
            {"id": "eff:Shared-Fate Immortality heal", "on": "heal_restored", "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "wood", "n": 1, "for": 5, "side": "own"}},
                    {"stacks": {"el": "earth", "n": 1, "for": 5, "side": "own"}}]},
            {"id": "eff:Shared-Fate Immortality closes", "on": "always", "fixed": True,
             "do": [{"mod": {"crit_mult": -25}}]},
        ],
    ),
    "All Arts Harmonized as One": _dao_eff(
        "cong_sinh",
        "Every 4 s while you hold at least 2 buff stacks, restore 3% max health, 3% max linh lực, and gain +15% companion power. Closes: Your base attack is reduced by 12% (L2 -12).",
        [
            {"id": "eff:All Arts Harmonized pulse", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.buff_elements", "op": ">=", "value": 2}],
             "do": [{"heal": {"share": 0.03}},
                    {"gain_qi": {"share": 0.03}}]},
            {"id": "eff:All Arts Harmonized mod", "on": "always",
             "if": [{"read": "own.buff_elements", "op": ">=", "value": 2}],
             "do": [{"mod": {"companion_power": 15}}]},
            {"id": "eff:All Arts Harmonized closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -12}}]},
        ],
    ),
    "Unrivaled Symbiosis": _dao_eff(
        "cong_sinh",
        "Gain +25% companion power and +20% healing power; every 3rd art triggers a 0.45 synchronized strike that heals 3% max health. Closes: You cannot benefit from solitude bonuses (must fight with a companion).",
        [
            {"id": "eff:Unrivaled Symbiosis mod", "on": "always",
             "do": [{"mod": {"companion_power": 25, "healing": 20}}]},
            {"id": "eff:Unrivaled Symbiosis cnt", "on": "art_fired",
             "do": [{"counter": {"id": "cong_sinh_art_cnt", "add": 1}}]},
            {"id": "eff:Unrivaled Symbiosis proc", "on": "art_fired",
             "if": [{"read": "own.counter.cong_sinh_art_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "cong_sinh_art_cnt", "set": 0}},
                    {"free_hit": {"c": 0.45, "dtype": "phys"}},
                    {"heal": {"share": 0.03}}]},
        ],
        counters=[{"id": "cong_sinh_art_cnt", "cap": 3}],
    ),

    # === 125. con_bang ===
    "Northern Abyssal Endurance": _dao_eff(
        "con_bang",
        "During the first 8 s of combat, enter Abyssal State: reduce all incoming damage by 18% and gain 1 Water buff stack every 2 s.",
        [
            {"id": "eff:Northern Abyssal Endurance def", "on": "always",
             "if": [{"read": "time", "op": "<=", "value": 8.0}],
             "do": [{"mod": {"dampen_taken": 18}}]},
            {"id": "eff:Northern Abyssal Endurance water", "on": "pulse", "limit": {"cooldown": 2.0},
             "if": [{"read": "time", "op": "<=", "value": 8.0}],
             "do": [{"stacks": {"el": "water", "n": 1, "for": 6, "side": "own"}}]},
        ],
    ),
    "Colossal Frame": _dao_eff(
        "con_bang",
        "+10% max health.",
        [{"id": "eff:Colossal Frame", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Tide-Hardened Hide": _dao_eff(
        "con_bang",
        "+8% defense.",
        [{"id": "eff:Tide-Hardened Hide", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Peng Transformation Sky-Burst": _dao_eff(
        "con_bang",
        "After 8 s in combat, flip into Sky-Peng State: gain +25% companion speed, +15% art speed, and +10% evade for 8 s.",
        [
            {"id": "eff:Peng Transformation Sky-Burst", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 8.0}, {"read": "time", "op": "<=", "value": 16.0}],
             "do": [{"mod": {"companion_speed": 25, "art_speed": 15, "evade": 10}}]},
        ],
    ),
    "Gale-Borne Wing": _dao_eff(
        "con_bang",
        "+10% companion speed.",
        [{"id": "eff:Gale-Borne Wing", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Swift Transformation": _dao_eff(
        "con_bang",
        "+8% art speed.",
        [{"id": "eff:Swift Transformation", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Soaring Gale Ascent": _dao_eff(
        "con_bang",
        "When you fire an art in Sky-Peng State, gain 1 Wind buff stack and fire a free Wind gust (c 0.35, once per 2 s).",
        [
            {"id": "eff:Soaring Gale Ascent", "on": "art_fired", "limit": {"cooldown": 2.0},
             "if": [{"read": "time", "op": ">=", "value": 8.0}],
             "do": [{"stacks": {"el": "wind", "n": 1, "for": 5, "side": "own"}},
                    {"free_hit": {"c": 0.35, "dtype": "force"}}]},
        ],
    ),
    "Wind-Gliding Plume": _dao_eff(
        "con_bang",
        "+6% evade.",
        [{"id": "eff:Wind-Gliding Plume", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Cross Seas and Skies": _world_eff(
        "con_bang",
        "Long-distance world travel costs 15% less time.",
        "travel",
    ),
    "Three-Thousand-Li Tidal Surge": _dao_eff(
        "con_bang",
        "While above 60% linh lực, your hits inflict 1 Water debuff stack (once per 2 s) and deal L5 +12.",
        [
            {"id": "eff:Three-Thousand-Li Tidal Surge hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.60}],
             "do": [{"stacks": {"el": "water", "n": 1, "for": 5, "side": "foe"}}]},
            {"id": "eff:Three-Thousand-Li Tidal Surge dmg", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.60}],
             "do": [{"mod": {"L5": 12}}]},
        ],
    ),
    "Abyssal Reservoir": _dao_eff(
        "con_bang",
        "+10% max linh lực.",
        [{"id": "eff:Abyssal Reservoir", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Deep-Sea Chill": _dao_eff(
        "con_bang",
        "+10% Water elemental affinity.",
        [{"id": "eff:Deep-Sea Chill", "on": "always", "do": [{"mod": {"L4": 10, "dtype": "cold"}}]}],
    ),
    "Kun-Peng Cycle": _dao_eff(
        "con_bang",
        "Every 12 s in combat, restore 6% max health and 6% max linh lực as you shift between Abyssal and Sky states.",
        [
            {"id": "eff:Kun-Peng Cycle", "on": "pulse", "limit": {"cooldown": 12.0},
             "if": [{"read": "time", "op": ">=", "value": 12.0}],
             "do": [{"heal": {"share": 0.06}},
                    {"gain_qi": {"share": 0.06}}]},
        ],
    ),
    "Titan Wingspan": _dao_eff(
        "con_bang",
        "+10% companion power.",
        [{"id": "eff:Titan Wingspan", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Ride the Swell": _dao_eff(
        "con_bang",
        "Reduce incoming periodic damage by 15%.",
        [{"id": "eff:Ride the Swell", "on": "always", "do": [{"mod": {"tick_block": 15}}]}],
    ),
    "Indestructible Northern Abyss": _dao_eff(
        "con_bang",
        "While in Abyssal State, reduce incoming damage by 30% and gain a 12% max-health shield at fight start. Closes: Your evade is reduced by 12 percentage points during Abyssal State.",
        [
            {"id": "eff:Indestructible Northern Abyss start", "on": "fight_start",
             "do": [{"shield": {"share": 0.12, "for": 8}}]},
            {"id": "eff:Indestructible Northern Abyss state", "on": "always",
             "if": [{"read": "time", "op": "<=", "value": 8.0}],
             "do": [{"mod": {"dampen_taken": 30, "evade": -12}}]},
        ],
    ),
    "Ninety-Thousand-Li Sky-Peng": _dao_eff(
        "con_bang",
        "Sky-Peng State lasts the rest of the fight after 8 s, granting +35% companion speed and +20% Wind/Water damage (L5 +20). Closes: Your base defense is reduced by 15% after transforming.",
        [
            {"id": "eff:Ninety-Thousand-Li Sky-Peng", "on": "always",
             "if": [{"read": "time", "op": ">=", "value": 8.0}],
             "do": [{"mod": {"companion_speed": 35, "L5": 20, "dampen_taken": -15}}]},
        ],
    ),
    "Sea and Sky as One": _dao_eff(
        "con_bang",
        "Hold both Water and Wind benefits together: each Water stack grants +3% defense and each Wind stack grants +5% companion speed. Closes: Your art linh lực costs are 15% higher.",
        [
            {"id": "eff:Sea and Sky water", "on": "always",
             "scale": {"read": "own.buff.water", "per": 1, "cap": 6},
             "do": [{"mod": {"dampen_taken": 3}}]},
            {"id": "eff:Sea and Sky wind", "on": "always",
             "scale": {"read": "own.buff.wind", "per": 1, "cap": 6},
             "do": [{"mod": {"companion_speed": 5}}]},
            {"id": "eff:Sea and Sky closes", "on": "always", "fixed": True,
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),

    # === 126. huyen_thu ===
    "Primordial Bloodline Surge": _dao_eff(
        "huyen_thu",
        "At fight start, awaken your ancestral beast bloodline: gain +15% max health, +10% attack, and +12% companion power for 12 s.",
        [
            {"id": "eff:Primordial Bloodline Surge", "on": "always",
             "if": [{"read": "time", "op": "<=", "value": 12.0}],
             "do": [{"mod": {"L2": 10, "companion_power": 12}}]},
        ],
        pool_more={"n_body": 1.15},
    ),
    "Vigorous Bloodline": _dao_eff(
        "huyen_thu",
        "+10% max health.",
        [{"id": "eff:Vigorous Bloodline", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Primordial Brawn": _dao_eff(
        "huyen_thu",
        "+8% attack.",
        [{"id": "eff:Primordial Brawn", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Primordial Beast Dominance": _dao_eff(
        "huyen_thu",
        "Your companion gains +18% companion power against beasts and non-human foes, and inflicts 1 Pressed stack every 4 s.",
        [
            {"id": "eff:Primordial Beast Dominance pow", "on": "always",
             "if": [{"read": "foe.has_tag.creature", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_power": 18}}]},
            {"id": "eff:Primordial Beast Dominance press", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"status": {"id": "pressed", "stacks": 1, "dur": 4, "side": "foe"}}]},
        ],
    ),
    "Dominion Taming": _world_eff(
        "huyen_thu",
        "+18% spirit-beast taming chance.",
        "spirit_beast",
    ),
    "Beast Crushing Presence": _dao_eff(
        "huyen_thu",
        "+10% companion power.",
        [{"id": "eff:Beast Crushing Presence", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Primordial Diamond-Hide": _dao_eff(
        "huyen_thu",
        "Reduce incoming Physical damage by 12% and gain 1 Earth buff stack whenever you are hit (once per 2 s).",
        [
            {"id": "eff:Primordial Diamond-Hide def", "on": "always",
             "do": [{"mod": {"dampen_taken": 12}}]},
            {"id": "eff:Primordial Diamond-Hide stack", "on": "was_hit", "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"el": "earth", "n": 1, "for": 5, "side": "own"}}]},
        ],
    ),
    "Iron-Clad Pelt": _dao_eff(
        "huyen_thu",
        "+10% defense.",
        [{"id": "eff:Iron-Clad Pelt", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Untamed Resilience": _dao_eff(
        "huyen_thu",
        "+12% status resistance.",
        [{"id": "eff:Untamed Resilience", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Primordial Beast-Soul Pact": _dao_eff(
        "huyen_thu",
        "Every 4th hit you land triggers a free Physical beast-soul strike (c 0.40) and grants +10% companion speed for 3 s.",
        [
            {"id": "eff:Primordial Beast-Soul Pact cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "huyen_thu_pact_cnt", "add": 1}}]},
            {"id": "eff:Primordial Beast-Soul Pact proc", "on": "hit_landed",
             "if": [{"read": "own.counter.huyen_thu_pact_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "huyen_thu_pact_cnt", "set": 0}},
                    {"free_hit": {"c": 0.40, "dtype": "phys"}},
                    {"counter": {"id": "huyen_thu_pact_spd", "set": 1}}]},
            {"id": "eff:Primordial Beast-Soul Pact mod", "on": "always",
             "if": [{"read": "own.counter.huyen_thu_pact_spd", "op": ">=", "value": 1}],
             "do": [{"mod": {"companion_speed": 10}}]},
        ],
        counters=[{"id": "huyen_thu_pact_cnt", "cap": 4}, {"id": "huyen_thu_pact_spd", "cap": 1, "each_for": 3.0}],
    ),
    "Enduring Beast-Soul": _dao_eff(
        "huyen_thu",
        "+12% companion health.",
        [{"id": "eff:Enduring Beast-Soul", "on": "always", "do": [{"mod": {"companion_power": 6, "dampen_taken": 4}}]}],
    ),
    "Feral Tempo": _dao_eff(
        "huyen_thu",
        "+8% companion speed.",
        [{"id": "eff:Feral Tempo", "on": "always", "do": [{"mod": {"companion_speed": 8}}]}],
    ),
    "Beast-King Instinct": _dao_eff(
        "huyen_thu",
        "When your health falls below 50%, gain +20% attack and +20% companion power for the rest of the fight.",
        [
            {"id": "eff:Beast-King Instinct", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
             "do": [{"mod": {"L2": 20, "companion_power": 20}}]},
        ],
    ),
    "Call of the Deep Wilds": _world_eff(
        "huyen_thu",
        "Spirit-beast encounters in the wild are 20% easier to pacify or tame.",
        "spirit_beast",
    ),
    "Feral Second Wind": _dao_eff(
        "huyen_thu",
        "Restore 2% max health every 5 s while below 60% health.",
        [
            {"id": "eff:Feral Second Wind", "on": "pulse", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
             "do": [{"heal": {"share": 0.02}}]},
        ],
    ),
    "Primordial Bloodline Sovereign": _dao_eff(
        "huyen_thu",
        "Primordial Bloodline Surge lasts the entire fight and grants +25% max health and +20% Physical damage (L5 +20). Closes: Your elemental art damage is reduced by 25% (L2 -25).",
        [
            {"id": "eff:Primordial Bloodline Sovereign mod", "on": "always",
             "do": [{"mod": {"L5": 20, "dtype": "phys"}}]},
            {"id": "eff:Primordial Bloodline Sovereign closes", "on": "always", "fixed": True,
             "do": [{"mod": {"L2": -25, "kind": "art"}}]},
        ],
        pool_more={"n_body": 1.25},
    ),
    "Ten-Thousand Beasts Pay Homage": _dao_eff(
        "huyen_thu",
        "Your companion gains +35% companion power and +20% companion speed; taming chance rises by +25%. Closes: Your own art speed is 15% slower.",
        [
            {"id": "eff:Ten-Thousand Beasts Pay Homage", "on": "always",
             "do": [{"mod": {"companion_power": 35, "companion_speed": 20, "art_speed": -15}}]},
        ],
    ),
    "Untamed Primordial Body": _dao_eff(
        "huyen_thu",
        "Gain +20% defense, +25% status resistance, and ignore Stagger/Pressed while you hold any Earth buff stack. Closes: Your evade is reduced by 12 percentage points.",
        [
            {"id": "eff:Untamed Primordial Body mod", "on": "always",
             "do": [{"mod": {"dampen_taken": 20, "status_resist": 25, "evade": -12}}]},
            {"id": "eff:Untamed Primordial Body unmoved", "on": "always",
             "if": [{"read": "own.buff.earth", "op": ">=", "value": 1}],
             "do": [{"mod": {"unmoved": 1}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI / EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "trung_swarm": {
        "name": "Trùng Đạo",
        "title": "Vạn Trùng Thực Cốt",
        "gloss": "Đạo của Linh Trùng",
        "summary": "Bầy linh trùng rỉa giáp liên miên, gây mòn giáp và áp đảo đối thủ bằng tốc độ linh thú.",
    },
    "phuong": {
        "name": "Phượng Đạo",
        "title": "Niết Bàn Tái Sinh",
        "gloss": "Đạo của Chu Tước Phượng Hoàng",
        "summary": "Hồi sinh từ tro tàn một lần mỗi trận, lông vũ rực cháy và ngọn lửa tịnh hóa mọi tà khí.",
    },
    "hac": {
        "name": "Hạc Đạo",
        "title": "Tiên Hạc Vân Du",
        "gloss": "Đạo của Tiên Hạc",
        "summary": "Lướt mây né tránh nhẹ nhàng, mỏ hạc bổ nhào xuyên giáp và khí chất trường thọ thanh cao.",
    },
    "ho_fox": {
        "name": "Hồ Đạo",
        "title": "Cửu Vĩ Huyễn Mị",
        "gloss": "Đạo của Cửu Vĩ Hồ",
        "summary": "Ảo ảnh mê hoặc phủ màn sương, chín đuôi thế thân né đòn và bạo kích hồ hỏa ma mị.",
    },
    "bach_ho": {
        "name": "Bạch Hổ Đạo",
        "title": "Bạch Hổ Sát Phạt",
        "gloss": "Đạo của Bạch Hổ",
        "summary": "Chúa sơn lâm hệ Kim, đánh hơi máu xé vết thương và uy lực linh thú áp đảo tuyệt đối.",
    },
    "cong_sinh": {
        "name": "Cộng Sinh Đạo",
        "title": "Đồng Tâm Cộng Mệnh",
        "gloss": "Đạo của Cộng Sinh",
        "summary": "Hồi phục và tăng cường luân chuyển giữa tu sĩ và linh thú, gắn kết sinh mệnh bền bỉ.",
    },
    "con_bang": {
        "name": "Côn Bằng Đạo",
        "title": "Bắc Minh Hóa Bằng",
        "gloss": "Đạo của Côn Bằng",
        "summary": "Thế Côn biển sâu bền bỉ chuyển hóa thành thế Bằng vút trời tốc chiến bùng nổ.",
    },
    "huyen_thu": {
        "name": "Huyền Thú Đạo",
        "title": "Thái Cổ Thú Hồn",
        "gloss": "Đạo của Huyền Thú",
        "summary": "Thức tỉnh huyết mạch thái cổ, thể phách cương cường và bí thuật thuần phục bách thú.",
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
    # trung_swarm
    "Myriad Insects Take Flight": {"name": "Vạn Trùng Tề Phi", "summary": "Trong 10 giây đầu trận, linh thú tăng 14% tốc độ và 8% uy lực."},
    "Restless Brood": {"name": "Đàn Trùng Xao Động", "summary": "Tăng 10% tốc độ linh thú."},
    "Tame Rare Broods": {"name": "Thuần Hóa Kỳ Trùng", "summary": "Tăng 15% tỉ lệ thuần phục linh thú và kỳ trùng."},
    "Armor-Gnawing Mandibles": {"name": "Phệ Giáp Độc Nha", "summary": "Mỗi 3 đòn đánh trúng gây 1 tầng Mòn Giáp trong 5 giây (tối đa mỗi 1,5 giây)."},
    "Serrated Mandible": {"name": "Răng Cưa Mảnh", "summary": "Tăng 10% xuyên giáp."},
    "Split Chitin": {"name": "Phá Xác Tầng", "summary": "Đòn đánh lên kẻ đang Mòn Giáp gây thêm 10% sát thương."},
    "Hundred-Venom Swarm": {"name": "Bách Độc Quấn Thân", "summary": "Mỗi 2 giây gây 1 tầng bất lợi Mộc trong 4 giây và kéo dài thời gian bất lợi thêm 10%."},
    "Lingering Sting": {"name": "Tàn Độc Lưu Lại", "summary": "Tăng 15% thời gian duy trì các tầng ngũ hành."},
    "Blood-Fed Brood": {"name": "Hút Huyết Nuôi Bầy", "summary": "Hút 2% sinh lực từ sát thương theo nhịp."},
    "Golden Cicada Molt": {"name": "Kim Thiền Thoát Xác", "summary": "Mỗi 12 giây khi trúng đòn, nhận hộ thuẫn bằng 10% sinh lực tối đa trong 4 giây và tăng 8% né tránh trong 3 giây."},
    "Hardened Carapace": {"name": "Vỏ Cứng Kháng Độc", "summary": "Tăng 10% kháng trạng thái."},
    "Leaf-Mantle Camouflage": {"name": "Ẩn Mình Dưới Lá", "summary": "Tại thung lũng dược liệu và rừng sâu, thu hái thêm 12% linh thảo."},
    "Swarm Counter-Sting": {"name": "Phi Trùng Phản Kích", "summary": "Khi né tránh thành công, bầy trùng phản kích một đòn Mộc phụ (tối đa mỗi 1,5 giây)."},
    "Fast-Acting Ichor": {"name": "Nọc Thấm Nhanh", "summary": "Đánh trúng kẻ đang chịu bất lợi Mộc hồi 1% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Dense Cloud": {"name": "Đàn Dày Đặc", "summary": "Tăng 6% né tránh."},
    "Thousand-Mandible Attrition": {"name": "Trăm Ngàn Mũi Gặm", "summary": "Mỗi tầng Mòn Giáp trên địch tăng 6% uy lực và 4% tốc độ linh thú (tối đa 5 tầng). Đóng: Đòn đánh thường yếu đi 20%."},
    "Myriad-Gu Soul Devour": {"name": "Vạn Cổ Phệ Hồn", "summary": "Mỗi lần sát thương theo nhịp nổ, gây 1 tầng bất lợi Mộc và hút 1% linh lực tối đa của địch. Đóng: Giảm 20% lượng hồi máu nhận vào."},
    "Endless Sky-Swarm": {"name": "Thiên Trùng Bất Tận", "summary": "Tăng 25% tốc độ và 15% uy lực linh thú; mỗi 5 đòn kích hoạt thêm một đòn Mộc phụ. Đóng: Sinh lực tối đa giảm 15%."},

    # phuong
    "Vermilion Blazing Wings": {"name": "Chu Tước Liệt Dực", "summary": "Mỗi 2 pháp quyết thi triển nhận 2 tầng Hỏa và gây 2 tầng bất lợi Hỏa lên địch."},
    "Feather Spark": {"name": "Lửa Lông Vũ", "summary": "Tăng 10% tương tính Hỏa."},
    "Soaring Ember": {"name": "Cánh Lửa Vút Cao", "summary": "Tăng 8% uy lực linh thú."},
    "Rebirth from the Ashes": {"name": "Tro Tàn Tái Sinh", "summary": "Một lần mỗi trận từ chối gục ngã ở 1 sinh lực, hồi 25% sinh lực tối đa và thanh tẩy 2 bất lợi."},
    "Lifesaving Spark": {"name": "Ngọn Lửa Hộ Mệnh", "summary": "Tăng 12% hiệu quả trị thương."},
    "Kindled Recovery": {"name": "Khói Ấm Tụ Khí", "summary": "Khi sinh lực xuống dưới 40%, hồi 6% sinh lực tối đa (mỗi trận một lần)."},
    "Phoenix Flame Purification": {"name": "Phượng Hỏa Tịnh Thân", "summary": "Mỗi 5 giây thanh tẩy 1 bất lợi trên bản thân và nhận 1 tầng Hỏa trong 5 giây."},
    "Cauterizing Flame": {"name": "Lửa Thiêu Độc", "summary": "Tăng 12% kháng trạng thái."},
    "Phoenix-Flame Furnace": {"name": "Lò Đan Phượng Hỏa", "summary": "Tăng 8% tỉ lệ thành công khi luyện đan."},
    "Nine-Heavens Phoenix Cry": {"name": "Cửu Thiên Phượng Minh", "summary": "Đầu trận và mỗi 10 giây tung sóng Hỏa gây sát thương và 2 tầng bất lợi Hỏa."},
    "Phoenix Gaze": {"name": "Ánh Mắt Phượng Hoàng", "summary": "Tăng 6% tỉ lệ bạo kích."},
    "Scorching Crest": {"name": "Lửa Gắt", "summary": "Tăng 15% sát thương bạo kích."},
    "Solar Phoenix Crown": {"name": "Thái Dương Phượng Quán", "summary": "Khi sinh lực trên 60%, đòn Hỏa gây thêm 18% sát thương và linh thú tăng 12% uy lực."},
    "Dawn Warmth": {"name": "Hơi Ấm Ban Mai", "summary": "Tăng 1% hồi phục sinh lực mỗi nhịp."},
    "Flame Resonance": {"name": "Thần Hỏa Dung Hợp", "summary": "Bạo kích hệ Hỏa hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Immortal Phoenix Rebirth": {"name": "Bất Tử Phượng Hoàng Thân", "summary": "Tái sinh từ tro tàn hồi 45% sinh lực, thanh tẩy toàn bộ bất lợi và nổ lửa lớn. Đóng: Giảm 20 điểm chống đỡ."},
    "Nine-Plume Conflagration": {"name": "Cửu Vĩ Phượng Hỏa Trận", "summary": "Mỗi tầng Hỏa đang giữ tăng 3% uy lực linh thú và 4% sát thương Hỏa (tối đa 24%). Đóng: Không thể gây bất lợi Băng hoặc Thủy."},
    "All Birds Bow to the Phoenix": {"name": "Bách Điểu Triều Phượng", "summary": "Linh thú tăng 25% uy lực và phóng đòn lửa mỗi 3 giây. Đóng: Pháp quyết tốn thêm 15% linh lực."},

    # hac
    "White Crane Skims the Clouds": {"name": "Bạch Hạc Lướt Mây", "summary": "Khi né tránh thành công, nhận 1 tầng Phong trong 5 giây và tăng 10% tốc độ linh thú trong 4 giây."},
    "Crane Traceless Step": {"name": "Bước Chân Không Vết", "summary": "Tăng 6% né tránh."},
    "Soaring Journey": {"name": "Cưỡi Hạc Ngao Du", "summary": "Tăng 12% tốc độ di chuyển trên thế giới."},
    "Immortal Crane Swoop": {"name": "Tiên Hạc Đoạt Ảnh", "summary": "Mỗi đòn thứ 3 tăng 25% xuyên giáp và gây 1 tầng Sơ Hở trong 4 giây."},
    "Cloud-Piercing Strike": {"name": "Đâm Xuyên Tầng Mây", "summary": "Tăng 10% xuyên thủng."},
    "Clear Horizon Sight": {"name": "Nhãn Lực Thanh Cao", "summary": "Tăng 12% độ chính xác."},
    "Pine-and-Crane Serenity": {"name": "Tùng Hạc Tĩnh Tâm", "summary": "Mỗi 6 giây nếu không bị đánh trúng trong 2 giây, hồi 3% sinh lực và 3% linh lực tối đa."},
    "Crane Enduring Lifespan": {"name": "Thọ Nguyên Bền Vững", "summary": "Tăng 12% tuổi thọ tối đa."},
    "Untroubled Crane Spirit": {"name": "Tâm Tĩnh Như Hạc", "summary": "Tăng 12% kháng tâm ma."},
    "Crane Cry Clears the Sky": {"name": "Hạc Lệ Thanh Thiên", "summary": "Khi thi triển pháp quyết, tăng 12% chính xác và 8% tỉ lệ bạo kích trong 4 giây."},
    "Graceful Wingbeat": {"name": "Đôi Cánh Nhịp Nhàng", "summary": "Tăng 10% tốc độ linh thú."},
    "Poised Beak": {"name": "Đòn Chuẩn Xác", "summary": "Tăng 6% tỉ lệ bạo kích."},
    "Feather-Cloak Wind Counter": {"name": "Vũ Y Tán Phong", "summary": "Khi né tránh thành công, tung ngay một đòn Phong phản kích (tối đa mỗi 1,5 giây)."},
    "Effortless Dodge": {"name": "Né Tránh Nhẹ Nhàng", "summary": "Tăng 10% né tránh trước sát thương theo nhịp."},
    "Feather Guard": {"name": "Linh Vũ Hộ Thân", "summary": "Tăng 8% né tránh trong 6 giây đầu trận."},
    "Nine-Cloud Immortal Crane": {"name": "Cửu Tiêu Vân Hạc", "summary": "Mỗi tầng Phong tăng 3% né tránh và 5% tốc độ linh thú; né tránh hồi 2% linh lực tối đa. Đóng: Giảm 20 điểm chống đỡ."},
    "Single Swoop Pierces the Clouds": {"name": "Nhất Kích Xuyên Vân", "summary": "Đòn đánh bỏ qua chống đỡ và gây thêm 22% sát thương khi né tránh vượt 35%. Đóng: Sinh lực tối đa giảm 12%."},
    "Evergreen Crane Longevity": {"name": "Tiên Hạc Trường Xuân", "summary": "Nhân đôi hồi phục của Tùng Hạc Tĩnh Tâm và tăng 20% kháng trạng thái. Đóng: Tốc độ đánh thường chậm đi 12%."},

    # ho_fox
    "Heavenly Fox Bewitchment": {"name": "Thiên Hồ Mị Ảnh", "summary": "Đòn bạo kích gây 1 tầng Mê Hoặc lên địch trong 4 giây (tối đa mỗi 2 giây)."},
    "Soul-Teasing Smile": {"name": "Nụ Cười Mê Hồn", "summary": "Tăng 6% tỉ lệ bạo kích."},
    "Sly Ambush": {"name": "Đánh Lén Bất Ngờ", "summary": "Gây thêm 12% sát thương lên kẻ đang bị Mê Hoặc."},
    "Nine-Tail Substitute": {"name": "Cửu Vĩ Thế Mệnh", "summary": "Vào trận có 2 Thân Ảnh thế mạng; mỗi khi Thân Ảnh đỡ đòn, tăng 10% né tránh trong 3 giây."},
    "Silken Tail-Slip": {"name": "Đuôi Mềm Né Đòn", "summary": "Tăng 6% né tránh."},
    "Flickering Afterimage": {"name": "Tàn Ảnh Lập Lòe", "summary": "Mỗi 10 giây nhận thêm 1 Thân Ảnh thế mạng (tối đa 3)."},
    "Veiled Mist Shroud": {"name": "Huyễn Vụ Tàng Hình", "summary": "Mỗi 8 giây nhận 1 tầng Ẩn Thân trong 4 giây và gây 1 tầng Mù Sương lên địch trong 3 giây."},
    "Mist Stealth": {"name": "Ẩn Thân Giữa Sương", "summary": "Tăng 15% tỉ lệ thoát thân khi rút lui."},
    "Silent Fox-Trot": {"name": "Bước Nhẹ Vô Thanh", "summary": "Tăng 8% kháng trạng thái."},
    "Ghostly Fox-Fire": {"name": "U Minh Hồ Hỏa", "summary": "Khi Thân Ảnh vỡ hoặc khi bạo kích, phóng tia Hồ Hỏa Hỗn Độn (tối đa mỗi 1,5 giây)."},
    "Wisp Spark": {"name": "Tia Lửa Ma Mị", "summary": "Tăng 15% sát thương bạo kích."},
    "Enchanted Surge": {"name": "Bạo Kích Hồi Khí", "summary": "Bạo kích hồi 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Nine-Aperture Fox Mind": {"name": "Cửu Khiếu Linh Tâm", "summary": "Tăng 15% kháng thần hồn và tăng 12% sát thương bạo kích lên kẻ bị Mê Hoặc hoặc Mù Sương."},
    "Lucky Sidestep": {"name": "Tránh Họa Cầu May", "summary": "Tăng 10% kháng thần hồn."},
    "Fox-Charm Fortune": {"name": "Khéo Léo Giao Thiệp", "summary": "Tăng 10% cơ duyên trong các sự kiện giang hồ."},
    "Nine-Tail Illusion World": {"name": "Cửu Vĩ Huyễn Thế", "summary": "Thân Ảnh tối đa lên 4; mỗi Thân Ảnh đang giữ tăng 5% né tránh và 6% sát thương bạo kích. Đóng: Sinh lực tối đa giảm 18%."},
    "World-Turning Enchantment": {"name": "Thiên Hạ Khuynh Đảo", "summary": "Kẻ bị Mê Hoặc gây ít hơn 15% sát thương và chịu thêm 20% sát thương bạo kích. Đóng: Giảm 25 điểm chống đỡ."},
    "Nine-Tail Celestial Fox-Fire": {"name": "Cửu Vĩ Thiên Hỏa", "summary": "Mỗi đòn bạo kích kích hoạt thêm tia Hồ Hỏa và nhận 1 tầng Ám. Đóng: Đòn đánh thường không bạo kích yếu đi 15%."},

    # bach_ho
    "Geng-Metal Tiger Claw": {"name": "Canh Kim Bạch Hổ Trảo", "summary": "Mỗi đòn thứ 3 gây thêm 15% sát thương hệ Kim và nhận 1 tầng Kim trong 5 giây."},
    "Geng-Metal Keenness": {"name": "Sắc Bén Canh Kim", "summary": "Tăng 10% tương tính Kim."},
    "Steel-Clad Claw": {"name": "Vuốt Thép", "summary": "Tăng 8% công kích."},
    "White Tiger Blood-Rend": {"name": "Bạch Hổ Phệ Huyết", "summary": "Đòn bạo kích và mỗi đòn thứ 4 gây 1 tầng Chảy Máu trong 5 giây (tối đa mỗi 1,5 giây)."},
    "Blood-Scent Frenzy": {"name": "Mùi Máu Kích Thích", "summary": "Gây thêm 12% sát thương lên kẻ đang Chảy Máu."},
    "Flesh-Piercing Fang": {"name": "Xuyên Thịt", "summary": "Tăng 8% xuyên thủng."},
    "Mountain-Shaking Tiger Roar": {"name": "Bạch Hổ Chấn Sơn Khiếu", "summary": "Đầu trận và mỗi 10 giây gây 1 tầng Khiếp Sợ trong 3 giây và tăng 15% uy lực linh thú trong 4 giây."},
    "Overwhelming Roar": {"name": "Tiếng Gầm Áp Đảo", "summary": "Tăng 10% uy lực linh thú."},
    "Fierce Pounce": {"name": "Nhịp Vồ Dữ Dội", "summary": "Tăng 8% tốc độ linh thú."},
    "Frenzied Tiger Counter": {"name": "Hung Hổ Phản Phệ", "summary": "Khi địch dưới 50% sinh lực, tăng 20% sát thương bạo kích và 12% tốc độ linh thú."},
    "Raw Apex Might": {"name": "Mạnh Mẽ Tuyệt Đối", "summary": "Tăng 15% sát thương bạo kích."},
    "Apex Hunter": {"name": "Săn Bắt Lão Luyện", "summary": "Săn bắt thu được thêm 15% nguyên liệu yêu thú."},
    "Iron-Bone Tiger Frame": {"name": "Bạch Hổ Thiết Cốt", "summary": "Khi trúng đòn, nhận 1 tầng Kim trong 4 giây (tối đa mỗi 2 giây) và giảm 6% sát thương nhận vào."},
    "Steeled Frame": {"name": "Thân Thể Cương Cứng", "summary": "Tăng 8% phòng ngự."},
    "Tiger Sinew": {"name": "Hổ Phách Lực", "summary": "Linh thú bỏ qua 10% chống đỡ của địch."},
    "Apex Blood-Frenzy": {"name": "Vạn Thú Phục Tùng", "summary": "Mỗi tầng Chảy Máu trên địch tăng 8% uy lực linh thú và 4% tỉ lệ bạo kích (tối đa 5 tầng). Đóng: Giảm 25% lượng hồi máu nhận vào."},
    "Western Metal Slaughter Sovereign": {"name": "Tây Phương Canh Kim Sát Chủ", "summary": "Đòn hệ Kim và linh thú tăng 25% xuyên giáp, gây thêm 25% sát thương lên kẻ dưới 50% sinh lực. Đóng: Giảm 10% né tránh."},
    "Sky-Devouring White Tiger": {"name": "Bạch Hổ Thôn Thiên", "summary": "Linh thú tăng 30% uy lực và 15% tốc độ; mỗi 4 đòn tung một cú vồ Vật Lý phụ. Đóng: Thời gian hồi pháp quyết chậm đi 15%."},

    # cong_sinh
    "Shared Life-Pulse": {"name": "Đồng Sinh Cộng Mệnh", "summary": "Mỗi khi hồi máu, tăng 8% phòng ngự và 8% uy lực linh thú trong 4 giây (tối đa mỗi 2 giây)."},
    "Dual Nourishment": {"name": "Dưỡng Sinh Song Hành", "summary": "Tăng 10% hiệu quả trị thương."},
    "Shared Pulse": {"name": "Mạch Máu Chung", "summary": "Tăng 10% lượng hồi máu nhận vào."},
    "One-Heart Qi Transfer": {"name": "Linh Tê Nhất Thể", "summary": "Mỗi khi nhận tầng tăng cường, hồi 1,5% linh lực tối đa và tăng 6% tốc độ linh thú trong 4 giây."},
    "Shared Spirit Flow": {"name": "Chia Sẻ Linh Lực", "summary": "Tăng 10% tốc độ hồi phục linh lực."},
    "Synchronized Breath": {"name": "Hòa Quyện Khí Tức", "summary": "Tăng 8% uy lực linh thú."},
    "Bonded Guard Pact": {"name": "Khế Ước Song Thủ", "summary": "Mỗi 6 giây nhận hộ thuẫn bằng 10% sinh lực tối đa trong 4 giây và 1 tầng Thổ."},
    "Resonant Ward": {"name": "Hộ Thuẫn Cộng Hưởng", "summary": "Tăng 8% phòng ngự."},
    "Harmonious Care": {"name": "Chăm Sóc Linh Thú", "summary": "Nuôi dưỡng và kết giao linh thú tại động phủ tăng 15% thiện cảm."},
    "Twin-Heart Purification": {"name": "Song Tâm Tịnh Hóa", "summary": "Mỗi 8 giây thanh tẩy 1 bất lợi và hồi 4% sinh lực tối đa."},
    "Linked Sap": {"name": "Nhựa Sống Liên Kết", "summary": "Tăng 12% tốc độ hồi phục sinh lực."},
    "Shared Elixir": {"name": "Dược Lực Cộng Hưởng", "summary": "Đan dược trị thương hồi thêm 10% sinh lực."},
    "Synchronized Companion Strike": {"name": "Song Kiếm Hợp Bích", "summary": "Khi thi triển pháp quyết, phối hợp cùng linh thú tung một đòn Vật Lý phụ (tối đa mỗi 3 giây)."},
    "Instant Answer": {"name": "Hô Ứng Tức Thì", "summary": "Tăng 8% tốc độ linh thú."},
    "Back-to-Back": {"name": "Tựa Lưng Chiến Đấu", "summary": "Khi sinh lực trên 70%, gây thêm 10% sát thương."},
    "Shared-Fate Immortality": {"name": "Đồng Mệnh Bất Tử", "summary": "Hồi máu tràn tạo hộ thuẫn 6% sinh lực tối đa; mỗi lần hồi máu nhận 1 tầng Mộc và 1 tầng Thổ. Đóng: Giảm 25% sát thương bạo kích."},
    "All Arts Harmonized as One": {"name": "Vạn Pháp Quy Nhất Thể", "summary": "Mỗi 4 giây khi có ít nhất 2 tầng tăng cường, hồi 3% sinh lực, 3% linh lực và tăng 15% uy lực linh thú. Đóng: Công kích cơ bản giảm 12%."},
    "Unrivaled Symbiosis": {"name": "Cộng Sinh Vô Song", "summary": "Tăng 25% uy lực linh thú và 20% hiệu quả trị thương; mỗi 3 pháp quyết tung đòn phối hợp và hồi 3% sinh lực. Đóng: Không thể hưởng lợi thế độc hành."},

    # con_bang
    "Northern Abyssal Endurance": {"name": "Bắc Minh Thâm Uyên", "summary": "Trong 8 giây đầu trận vào Thế Côn: giảm 18% sát thương nhận vào và nhận 1 tầng Thủy mỗi 2 giây."},
    "Colossal Frame": {"name": "Thân Côn Khổng Lồ", "summary": "Tăng 10% sinh lực tối đa."},
    "Tide-Hardened Hide": {"name": "Da Dày Chịu Sóng", "summary": "Tăng 8% phòng ngự."},
    "Peng Transformation Sky-Burst": {"name": "Hóa Bằng Kích Thiên", "summary": "Từ giây thứ 8 đến giây 16 vào Thế Bằng: tăng 25% tốc độ linh thú, 15% tốc độ thi triển và 10% né tránh."},
    "Gale-Borne Wing": {"name": "Gió Nâng Cánh Lớn", "summary": "Tăng 10% tốc độ linh thú."},
    "Swift Transformation": {"name": "Nhịp Chuyển Linh Hoạt", "summary": "Tăng 8% tốc độ thi triển."},
    "Soaring Gale Ascent": {"name": "Phù Dao Trực Thượng", "summary": "Khi thi triển pháp quyết trong Thế Bằng, nhận 1 tầng Phong và phóng một luồng gió phụ (tối đa mỗi 2 giây)."},
    "Wind-Gliding Plume": {"name": "Cánh Gió Lướt Nhanh", "summary": "Tăng 6% né tránh."},
    "Cross Seas and Skies": {"name": "Vượt Biển Băng Trời", "summary": "Di chuyển đường dài trên thế giới tốn ít hơn 15% thời gian."},
    "Three-Thousand-Li Tidal Surge": {"name": "Thủy Kích Tam Thiên", "summary": "Khi linh lực trên 60%, đòn đánh gây 1 tầng bất lợi Thủy (tối đa mỗi 2 giây) và tăng 12% sát thương."},
    "Abyssal Reservoir": {"name": "Dung Lượng Hải Uyên", "summary": "Tăng 10% linh lực tối đa."},
    "Deep-Sea Chill": {"name": "Nước Biển Mát Lạnh", "summary": "Tăng 10% tương tính Thủy."},
    "Kun-Peng Cycle": {"name": "Côn Bằng Hoán Thể", "summary": "Mỗi 12 giây luân chuyển Thế Côn và Thế Bằng, hồi 6% sinh lực và 6% linh lực tối đa."},
    "Titan Wingspan": {"name": "Bóng Cánh Che Trời", "summary": "Tăng 10% uy lực linh thú."},
    "Ride the Swell": {"name": "Tránh Sóng Dữ", "summary": "Giảm 15% sát thương theo nhịp nhận vào."},
    "Indestructible Northern Abyss": {"name": "Bắc Minh Bất Hoại", "summary": "Trong Thế Côn giảm 30% sát thương nhận vào và nhận hộ thuẫn 12% sinh lực đầu trận. Đóng: Giảm 12% né tránh khi ở Thế Côn."},
    "Ninety-Thousand-Li Sky-Peng": {"name": "Cửu Vạn Lý Phong Bằng", "summary": "Thế Bằng duy trì suốt trận sau giây thứ 8, tăng 35% tốc độ linh thú và 20% sát thương. Đóng: Phòng ngự giảm 15% sau khi hóa Bằng."},
    "Sea and Sky as One": {"name": "Hải Thiên Nhất Sắc", "summary": "Mỗi tầng Thủy tăng 3% phòng ngự và mỗi tầng Phong tăng 5% tốc độ linh thú. Đóng: Pháp quyết tốn thêm 15% linh lực."},

    # huyen_thu
    "Primordial Bloodline Surge": {"name": "Thái Cổ Huyết Mạch", "summary": "Đầu trận thức tỉnh huyết mạch thái cổ: trong 12 giây đầu tăng 15% sinh lực tối đa, 10% công kích và 12% uy lực linh thú."},
    "Vigorous Bloodline": {"name": "Huyết Khí Dồi Dào", "summary": "Tăng 10% sinh lực tối đa."},
    "Primordial Brawn": {"name": "Sức Vóc Hồng Hoang", "summary": "Tăng 8% công kích."},
    "Primordial Beast Dominance": {"name": "Hồng Hoang Thú Uy", "summary": "Linh thú tăng 18% uy lực trước yêu thú và gây 1 tầng Áp Chế mỗi 4 giây."},
    "Dominion Taming": {"name": "Bắt Giữ Dễ Dàng", "summary": "Tăng 18% tỉ lệ thuần phục linh thú."},
    "Beast Crushing Presence": {"name": "Đòn Nặng Trấn Áp", "summary": "Tăng 10% uy lực linh thú."},
    "Primordial Diamond-Hide": {"name": "Thái Cổ Kim Cang Bì", "summary": "Giảm 12% sát thương Vật Lý nhận vào và nhận 1 tầng Thổ mỗi khi trúng đòn (tối đa mỗi 2 giây)."},
    "Iron-Clad Pelt": {"name": "Thịt Chắc Da Dày", "summary": "Tăng 10% phòng ngự."},
    "Untamed Resilience": {"name": "Không Sợ Tà Khí", "summary": "Tăng 12% kháng trạng thái."},
    "Primordial Beast-Soul Pact": {"name": "Huyền Thú Hồn Khế", "summary": "Mỗi 4 đòn đánh trúng tung thêm đòn Thú Hồn Vật Lý và tăng 10% tốc độ linh thú trong 3 giây."},
    "Enduring Beast-Soul": {"name": "Thú Hồn Bền Bỉ", "summary": "Tăng 12% sức bền linh thú."},
    "Feral Tempo": {"name": "Nhịp Thú Cuồng Nhiệt", "summary": "Tăng 8% tốc độ linh thú."},
    "Beast-King Instinct": {"name": "Bản Năng Thú Vương", "summary": "Khi sinh lực xuống dưới 50%, tăng 20% công kích và 20% uy lực linh thú đến hết trận."},
    "Call of the Deep Wilds": {"name": "Nghe Tiếng Gọi Rừng Sâu", "summary": "Gặp gỡ yêu thú ngoài hoang dã dễ thuần phục hơn 20%."},
    "Feral Second Wind": {"name": "Hồi Sức Hoang Dã", "summary": "Khi sinh lực dưới 60%, hồi 2% sinh lực tối đa mỗi 5 giây."},
    "Primordial Bloodline Sovereign": {"name": "Thái Cổ Huyết Tôn", "summary": "Huyết mạch thái cổ duy trì suốt trận, tăng 25% sinh lực tối đa và 20% sát thương Vật Lý. Đóng: Sát thương pháp quyết nguyên tố giảm 25%."},
    "Ten-Thousand Beasts Pay Homage": {"name": "Vạn Thú Triều Tông", "summary": "Linh thú tăng 35% uy lực và 20% tốc độ; tỉ lệ thuần phục tăng 25%. Đóng: Tốc độ thi triển chậm đi 15%."},
    "Untamed Primordial Body": {"name": "Hồng Hoang Bất Bại Thể", "summary": "Tăng 20% phòng ngự, 25% kháng trạng thái và miễn nhiễm choáng/áp chế khi đang giữ tầng Thổ. Đóng: Giảm 12% né tránh."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
