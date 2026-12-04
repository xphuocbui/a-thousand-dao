#!/usr/bin/env python3
"""Wave 13b modular Dao Way definitions (8 Mixed Ways, Docs 199-206).

Ways:
  199. doan_tuyet  — Đoạn Tuyệt Đạo (Way of Desperate Extremity) [rules]
  200. lien_hoan   — Liên Hoàn Đạo (Way of Unbroken Chains) [arts]
  201. tich_luy    — Tích Lũy Đạo (Way of Patient Accumulation) [life]
  202. chuyen_hoa  — Chuyển Hóa Đạo (Way of Elemental Transmutation) [element]
  203. song_hanh   — Song Hành Đạo (Way of the Twin Path) [companion]
  204. luu_truyen  — Lưu Truyền Đạo (Way of Eternal Transmission) [life]
  205. thien_co    — Thiên Cơ Đạo (Way of Celestial Mechanisms) [heaven]
  206. huyen_mon   — Huyền Môn Đạo (Way of the Arcane Gate) [arts]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave13b import SILHOUETTES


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
    # 199. Đoạn Tuyệt Đạo — Way of Desperate Extremity (rules)
    # ------------------------------------------------------------------
    {
        "id": "doan_tuyet",
        "name": "Đoạn Tuyệt Đạo",
        "title": "Tuyệt Cảnh Phản Sinh",
        "gloss": "Way of Desperate Extremity",
        "summary": "Last-stand clutch reversals at critical health thresholds, refusing defeat and turning near-death into overwhelming power.",
        "category": "rules",
        "accent": "#E05A47",
        "req": {},
        "silhouette": "sil_doan_tuyet",
        "road_name": "Tuyệt Cảnh Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Tuyệt (First Glimpse of Desperate Extremity)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "defense_pct",
            "healing_taken_pct", "evade_pct", "dao_tam", "resist_pct",
        ],
        "facets": [
            {
                "id": "tuyet_canh", "name": "Tuyệt Cảnh", "gloss": "Brink of Ruin",
                "small_name": "Tuyệt Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Sát Niệm Bộc Phát (Edge of Ruin)", [("attack_pct", [], 2.5)]),
                    ("Huyết Nhãn (Crimson Focus)", [("crit_chance_pct", [], 2.0)]),
                    ("Liều Mệnh (All-In Strike)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Cảnh Cuồng Lan (Brink-of-Ruin Surge)", "Brink-of-Ruin Surge", "major",
                             "While below 35% health, deal +28% more damage and gain +15% crit chance."),
                "minors": [
                    eff("Áp Sát Tử Địa (Cornered Fang)", "Cornered Fang", "minor", "+12% attack while below 50% health."),
                    eff("Đoạn Hậu Lộ (Burn the Bridges)", "Burn the Bridges", "minor", "+8% crit damage."),
                ],
            },
            {
                "id": "phan_kich", "name": "Phản Kích", "gloss": "Desperate Reversal",
                "small_name": "Phản Khí", "small": [("crit_damage_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Hồi Mã Thương (Parting Thrust)", [("crit_damage_pct", [], 2.5)]),
                    ("Lách Cửa Tử (Slip the Blade)", [("evade_pct", [], 2.0)]),
                    ("Phản Sát (Counter-Edge)", [("attack_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tử Địa Phản Đòn (Death-Ground Counter)", "Death-Ground Counter", "major",
                             "When wounded below 40% health, unleash a free counter hit (c_trig 0.55) and gain +20% evade for 3 s (once per 5 s)."),
                "minors": [
                    eff("Quật Cường (Fierce Rebound)", "Fierce Rebound", "minor", "When hit below 45% health, gain +8% crit chance for 3 s (once per 3 s)."),
                    eff("Mắt Sắc (Hawk Eye)", "Hawk Eye", "minor", "+8% accuracy."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unyielding Will",
                "small_name": "Khuất Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Thiết Cốt (Iron Bone)", [("defense_pct", [], 2.5)]),
                    ("Bất Động Tâm (Unshaken Heart)", [("dao_tam", [], 2.0)]),
                    ("Kiên Thủ (Last Stand)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Bất Khuất Chiến Hồn (Unyielding Battle Spirit)", "Unyielding Battle Spirit", "major",
                             "Once per fight, refuse defeat and recover 15% max health plus a 10% max health shield for 4 s."),
                "minors": [
                    eff("Cứng Cỏi (Iron Grit)", "Iron Grit", "minor", "+10% damage dampening while below 40% health."),
                    eff("Định Tâm (Steady Mind)", "Steady Mind", "minor", "+10% heart demon resistance."),
                ],
            },
            {
                "id": "thieu_menh", "name": "Thiêu Mệnh", "gloss": "Life-Burning Surge",
                "small_name": "Thiêu Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Huyết Hỏa (Blood Flame)", [("attack_pct", [], 2.5)]),
                    ("Phá Phủ (Shatter the Cauldron)", [("crit_damage_pct", [], 2.5)]),
                    ("Liệt Diễm (Blazing Vow)", [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Nhiên Huyết Đoạt Thắng (Blood-Burn Gamble)", "Blood-Burn Gamble", "major",
                             "When you fire an art above 25% health, burn 4% current health to empower that art with +24% more damage."),
                "minors": [
                    eff("Huyết Lực (Blood Might)", "Blood Might", "minor", "+8% armor penetration while below 50% health."),
                    eff("Liều Thân (Daring Heart)", "Daring Heart", "minor", "+10% resistance against fear and control."),
                ],
            },
            {
                "id": "hoan_hon", "name": "Hoàn Hồn", "gloss": "Back from the Abyss",
                "small_name": "Hoàn Khí", "small": [("healing_taken_pct", [], 1.5), ("dao_tam", [], 1.0)],
                "notables": [
                    ("Hồi Sinh (Second Wind)", [("healing_taken_pct", [], 2.5)]),
                    ("Tâm Cảnh (Calm Abyss)", [("dao_tam", [], 2.0)]),
                    ("Dưỡng Thương (Mend the Scar)", [("healing_taken_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hoàn Hồn Tái Khởi (Abyssal Revival)", "Abyssal Revival", "major",
                             "When you refuse defeat or drop below 20% health, gain +25% healing received and 15% life leech for 5 s (once per 12 s)."),
                "minors": [
                    eff("Hút Huyết (Vital Siphon)", "Vital Siphon", "minor", "Your crits below 40% health heal 2% max health (once per 2 s)."),
                    eff("Sống Sót (Survivor's Instinct)", "Survivor's Instinct", "minor", "+12% escape chance when severely wounded."),
                ],
            },
        ],
        "capstones": [
            cap("tuyet_canh", "Tuyệt Địa Phản Sát (Desperate Ground Reversal)", "Desperate Ground Reversal", "keystone",
                "Below 30% health, every hit is a guaranteed crit and deals +35% more damage.",
                "Healing received above 50% health is halved"),
            cap("bat_khuat", "Bất Tử Tuyệt Ý (Undying Extremity)", "Undying Extremity", "keystone",
                "When you refuse defeat, reset art cooldowns and become untargetable for 1.5 s.",
                "Maximum health is reduced by 15%"),
            cap("thieu_menh", "Nhiên Mệnh Phá Thiên (Soul-Burn Shatters Heaven)", "Soul-Burn Shatters Heaven", "keystone",
                "All arts cost 6% current health instead of half their linh lực cost and deal +30% more damage.",
                "Natural health regeneration is disabled"),
        ],
    },

    # ------------------------------------------------------------------
    # 200. Liên Hoàn Đạo — Way of Unbroken Chains (arts)
    # ------------------------------------------------------------------
    {
        "id": "lien_hoan",
        "name": "Liên Hoàn Đạo",
        "title": "Liên Chiêu Bất Tuyệt",
        "gloss": "Way of Unbroken Chains",
        "summary": "Chaining back-to-back arts without pause, escalating combo cadence, and seamless linh lực flow between casts.",
        "category": "arts",
        "accent": "#FF9F43",
        "req": {},
        "silhouette": "sil_lien_hoan",
        "road_name": "Liên Hoàn Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Liên (First Glimpse of Unbroken Chains)",
        "theme_stats": [
            "art_speed_pct", "art_cost_pct", "basic_speed_pct", "attack_pct",
            "crit_chance_pct", "linh_luc_regen_pct", "accuracy_pct", "linh_luc_on_crit_pct",
        ],
        "facets": [
            {
                "id": "lien_chieu", "name": "Liên Chiêu", "gloss": "Back-to-Back Arts",
                "small_name": "Liên Khí", "small": [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Khởi Chiêu Nhanh (Quick Draw)", [("art_speed_pct", [], 2.5)]),
                    ("Nối Nhịp (Bridge the Beat)", [("basic_speed_pct", [], 2.5)]),
                    ("Song Liên (Twin Cadence)", [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Bất Đoạn (Endless Art Chain)", "Endless Art Chain", "major",
                             "Each art you fire grants +7% art speed for 5 s (stacks up to 4 times)."),
                "minors": [
                    eff("Nhanh Tay (Swift Hand)", "Swift Hand", "minor", "+8% art speed."),
                    eff("Mũi Nối Đuôi (Tail-to-Tip)", "Tail-to-Tip", "minor", "Basic hits reduce active art wait slightly (+6% art speed for 2 s)."),
                ],
            },
            {
                "id": "thua_the", "name": "Thừa Thế", "gloss": "Riding Momentum",
                "small_name": "Thế Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Thừa Thắng (Press the Edge)", [("attack_pct", [], 2.5)]),
                    ("Điểm Sát (Chain Crit)", [("crit_chance_pct", [], 2.0)]),
                    ("Đà Công (Rising Tempo)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thế Như Chẻ Tre (Unstoppable Momentum)", "Unstoppable Momentum", "major",
                             "Every 3rd art fired deals +25% more damage and triggers a free follow-up strike (c_trig 0.4)."),
                "minors": [
                    eff("Đòn Nối (Follow-Through)", "Follow-Through", "minor", "+10% basic attack coefficient."),
                    eff("Nhắm Chuẩn (Locked Rhythm)", "Locked Rhythm", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "chuyen_khi", "name": "Chuyển Khí", "gloss": "Seamless Qi Flow",
                "small_name": "Chuyển Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Tiết Khí (Trim the Cost)", [("art_cost_pct", [], 2.5)]),
                    ("Hồi Mạch (Swift Well)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Lưu Thông (Smooth Flow)", [("linh_luc_on_crit_pct", [], 2.0)]),
                ],
                "major": eff("Khí Tức Tương Liên (Circular Qi Flow)", "Circular Qi Flow", "major",
                             "Firing an art refunds 12% of its linh lực cost and grants +10% linh lực regen for 4 s."),
                "minors": [
                    eff("Nhẹ Linh Lực (Light Cast)", "Light Cast", "minor", "-8% art linh lực cost."),
                    eff("Tụ Khí Nhanh (Quick Breath)", "Quick Breath", "minor", "+8% linh lực on crit."),
                ],
            },
            {
                "id": "trung_diep", "name": "Trùng Điệp", "gloss": "Overlapping Cadence",
                "small_name": "Điệp Khí", "small": [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Trùng Ảnh (Overlapping Shadow)", [("crit_chance_pct", [], 2.0)]),
                    ("Điệp Chiêu (Layered Form)", [("art_speed_pct", [], 2.5)]),
                    ("Liên Kích (Combo Strike)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.0)]),
                ],
                "major": eff("Trùng Điệp Liên Ảnh (Echoing Art Cadence)", "Echoing Art Cadence", "major",
                             "When an art crits, gain +12% basic speed and +10% crit chance for 3 s."),
                "minors": [
                    eff("Vượt Nhịp (Beat Skip)", "Beat Skip", "minor", "+5% crit chance."),
                    eff("Luyện Chiêu Thuần Thục (Drilled Sequences)", "Drilled Sequences", "minor", "+10% technique mastery speed."),
                ],
            },
            {
                "id": "vo_gian", "name": "Vô Gián", "gloss": "Unbroken Continuity",
                "small_name": "Gián Khí", "small": [("accuracy_pct", [], 1.5), ("art_cost_pct", [], 1.0)],
                "notables": [
                    ("Không Khe Hở (No Opening)", [("accuracy_pct", [], 2.5)]),
                    ("Liên Miên (Continuous Stream)", [("art_cost_pct", [], 2.0)]),
                    ("Bất Đình (Ceaseless Motion)", [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Vô Gián Chi Thế (Gapless Flow)", "Gapless Flow", "major",
                             "Immune to art delay effects; every 5th art fired cleanses 1 debuff."),
                "minors": [
                    eff("Chống Ngắt Nhịp (Steady Cadence)", "Steady Cadence", "minor", "+12% timer resistance."),
                    eff("Dẫn Khí (Lead the Flow)", "Lead the Flow", "minor", "+8% linh lực regeneration."),
                ],
            },
        ],
        "capstones": [
            cap("lien_chieu", "Cửu Chuyển Liên Hoàn (Nine-Turn Unbroken Chain)", "Nine-Turn Unbroken Chain", "keystone",
                "Art combo stacks up to 9 times; at 9 stacks, the next art deals +45% more damage and resets stacks.",
                "Cannot use arts with high cooldowns effectively (art cost +10% on first cast)"),
            cap("thua_the", "Thừa Thắng Truy Kích (Momentum Pursuing Strike)", "Momentum Pursuing Strike", "keystone",
                "Every art fired triggers a guaranteed free basic follow-up hit (c_trig 0.45, once per 1.2 s).",
                "Your evasion is reduced by 12%"),
            cap("vo_gian", "Vô Khích Chi Liên (Gapless Eternal Chain)", "Gapless Eternal Chain", "keystone",
                "Art cooldowns snap cleanly to pulses and art speed cannot be slowed below +0%.",
                "Your max ward shield capacity is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 201. Tích Lũy Đạo — Way of Patient Accumulation (life)
    # ------------------------------------------------------------------
    {
        "id": "tich_luy",
        "name": "Tích Lũy Đạo",
        "title": "Hậu Tích Bạc Phát",
        "gloss": "Way of Patient Accumulation",
        "summary": "Banking unused regeneration, overhealing, and pulse energy across time for a decisive, overwhelming release.",
        "category": "life",
        "accent": "#7ED6DF",
        "req": {},
        "silhouette": "sil_tich_luy",
        "road_name": "Tích Trữ Lộ",
        "road_spec": [("linh_luc_regen_pct", [], 2.0)],
        "start_name": "Ngộ Tích (First Glimpse of Patient Accumulation)",
        "theme_stats": [
            "health_regen_pct", "linh_luc_regen_pct", "khi_huyet_pct", "linh_luc_pct",
            "healing_pct", "defense_pct", "ward_efficiency_pct", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "tich_tu", "name": "Tích Tụ", "gloss": "Quiet Gathering",
                "small_name": "Tụ Khí", "small": [("ward_efficiency_pct", [], 1.5), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Tích Tiểu Thành Đại (Drops Make the Sea)", [("health_regen_pct", [], 2.5)]),
                    ("Tụ Khí Viên (Full Reservoir)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Ôn Dưỡng (Gentle Nourishment)", [("healing_pct", [], 2.5), ("defense_pct", [], 2.5)]),
                ],
                "major": eff("Tích Khí Thành Hải (Gathering Sea)", "Gathering Sea", "major",
                             "Every 2 s, gain 1 Reservoir stack (max 8); each stack grants +2% health regen and +2% linh lực regen."),
                "minors": [
                    eff("Dư Âm Hồi Phục (Lingering Mend)", "Lingering Mend", "minor", "+10% health regeneration."),
                    eff("Tích Linh (Stored Qi)", "Stored Qi", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "ham_suc", "name": "Hàm Súc", "gloss": "Coiled Potential",
                "small_name": "Hàm Khí", "small": [("linh_luc_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Huyết Hải Sâu (Deep Blood Sea)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Linh Trì Rộng (Broad Spirit Pool)", [("linh_luc_pct", [], 2.5)]),
                    ("Thâm Hậu (Deep Foundation)", [("defense_pct", [], 2.5), ("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Hàm Súc Đãi Phát (Coiled Reservoir)", "Coiled Reservoir", "major",
                             "Every 3 s without firing an art, store +8% damage on your next art (up to 4 stacks)."),
                "minors": [
                    eff("Trữ Thế (Hold the Stance)", "Hold the Stance", "minor", "+8% max health."),
                    eff("Dung Nạp (Deep Vessel)", "Deep Vessel", "minor", "+8% max linh lực."),
                ],
            },
            {
                "id": "trung_hau", "name": "Trùng Hậu", "gloss": "Deep Reservoir",
                "small_name": "Hậu Khí", "small": [("defense_pct", [], 1.5), ("healing_pct", [], 1.0)],
                "notables": [
                    ("Thành Tường Dày (Thick Bulwark)", [("defense_pct", [], 2.5)]),
                    ("Trữ Tráo (Stored Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Bền Bỉ (Enduring Core)", [("defense_pct", [], 2.0), ("healing_pct", [], 2.5)]),
                ],
                "major": eff("Dư Dược Hóa Thuẫn (Overflowing Ward)", "Overflowing Ward", "major",
                             "Whenever your healing overflows max health, convert 40% of the excess into a shield for 4 s (once per 2 s)."),
                "minors": [
                    eff("Tích Hộ (Layered Guard)", "Layered Guard", "minor", "+10% ward efficiency."),
                    eff("Trầm Tĩnh (Quiet Poise)", "Quiet Poise", "minor", "+8% damage dampening."),
                ],
            },
            {
                "id": "khai_phat", "name": "Khai Phát", "gloss": "Measured Release",
                "small_name": "Phát Khí", "small": [("ward_efficiency_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Xuất Thủy (Open the Floodgate)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Khai Mạch (Clear the Channel)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Phóng Thích (Measured Burst)", [("ward_efficiency_pct", [], 2.5), ("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Hậu Tích Nhất Kích (Decisive Release)", "Decisive Release", "major",
                             "At 8 Reservoir stacks, your next art consumes them to deal +32% more damage and heal 6% max health."),
                "minors": [
                    eff("Thông Suốt (Clean Release)", "Clean Release", "minor", "+10% healing power."),
                    eff("Thuận Dòng (With the Current)", "With the Current", "minor", "+10% pill effectiveness in world preparation."),
                ],
            },
            {
                "id": "tinh_duong", "name": "Tĩnh Dưỡng", "gloss": "Still Nourishment",
                "small_name": "Dưỡng Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Tĩnh Tu (Quiet Cultivation)", [("cultivation_speed_pct", [], 2.0)]),
                    ("Dưỡng Thần (Nourish Spirit)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Trường Dưỡng (Steady Growth)", [("health_regen_pct", [], 2.0), ("ward_efficiency_pct", [], 2.0)]),
                ],
                "major": eff("Tĩnh Tọa Tích Nguyên (Stillness Banks Origin)", "Stillness Banks Origin", "major",
                             "While above 75% health, gain +25% health regeneration and +15% all resistances."),
                "minors": [
                    eff("An Dưỡng (Restful Pulse)", "Restful Pulse", "minor", "+12% health regeneration increase."),
                    eff("Tích Lũy Tu Vi (Patient Study)", "Patient Study", "minor", "+8% cultivation speed during seclusion."),
                ],
            },
        ],
        "capstones": [
            cap("tich_tu", "Bách Xuyên Quy Hải (Hundred Streams Return to Sea)", "Hundred Streams Return to Sea", "keystone",
                "All overhealing and excess linh lực regen convert into a permanent growing shield up to 25% max health.",
                "Art speed is reduced by 12%"),
            cap("ham_suc", "Hậu Tích Bạc Phát (Deeply Stored, Swiftly Released)", "Deeply Stored, Swiftly Released", "keystone",
                "Every 10 s, automatically bank 15% of damage dealt and release it on your next art as bonus damage.",
                "Basic attack damage is reduced by 15%"),
            cap("khai_phat", "Vô Tận Bảo Bình (Endless Treasure Vessel)", "Endless Treasure Vessel", "keystone",
                "Reservoir stacks up to 12 and never decay; at 12 stacks, gain +20% all resistances and +20% healing.",
                "Your evasion is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 202. Chuyển Hóa Đạo — Way of Elemental Transmutation (element)
    # ------------------------------------------------------------------
    {
        "id": "chuyen_hoa",
        "name": "Chuyển Hóa Đạo",
        "title": "Ngũ Khí Tương Sinh",
        "gloss": "Way of Elemental Transmutation",
        "summary": "Converting elemental buff and debuff stacks across generating cycles, turning enemy elements into your own fuel.",
        "category": "element",
        "accent": "#A29BFE",
        "req": {},
        "silhouette": "sil_chuyen_hoa",
        "road_name": "Ngũ Hành Chuyển Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Hóa (First Glimpse of Elemental Transmutation)",
        "theme_stats": [
            "element_affinity_pct", "stack_effect_pct", "stack_duration_pct", "resist_pct",
            "resist_pen_pct", "status_duration_pct", "alchemy_success", "attack_pct",
        ],
        "facets": [
            {
                "id": "tuong_sinh", "name": "Tương Sinh", "gloss": "Generating Cycle",
                "small_name": "Sinh Khí", "small": [("element_affinity_pct", [], 1.5), ("stack_effect_pct", [], 1.5)],
                "notables": [
                    ("Mộc Sinh Hỏa (Wood Feeds Fire)", [("element_affinity_pct", [], 2.5)]),
                    ("Lưu Chuyển (Cycle Flow)", [("stack_effect_pct", [], 2.5)]),
                    ("Ngũ Hành Hòa (Five-Phase Harmony)", [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Hành Luân Chuyển (Five-Phase Generation)", "Five-Phase Generation", "major",
                             "Whenever you gain an elemental buff stack, gain a cycling next-phase buff stack (once per 2.5 s)."),
                "minors": [
                    eff("Cộng Hưởng Ngũ Hành (Elemental Echo)", "Elemental Echo", "minor", "+10% elemental affinity."),
                    eff("Tầng Khí Sâu (Deep Stack)", "Deep Stack", "minor", "+10% stack effect."),
                ],
            },
            {
                "id": "chuyen_linh", "name": "Chuyển Linh", "gloss": "Essence Shift",
                "small_name": "Chuyển Khí", "small": [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Xuyên Kháng (Pierce Resistance)", [("resist_pen_pct", [], 2.5)]),
                    ("Chuyển Thế (Shift the Edge)", [("attack_pct", [], 2.5)]),
                    ("Hòa Lực (Blended Force)", [("element_affinity_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Chuyển Khí Xuyên Hư (Least-Resisted Shift)", "Least-Resisted Shift", "major",
                             "Your elemental hits automatically adapt toward the foe's weakest resistance and gain +12% resistance penetration."),
                "minors": [
                    eff("Tìm Kẽ Hở (Find the Crack)", "Find the Crack", "minor", "+8% resistance penetration."),
                    eff("Linh Hoạt (Fluid Essence)", "Fluid Essence", "minor", "+8% attack."),
                ],
            },
            {
                "id": "hoa_giai", "name": "Hóa Giải", "gloss": "Elemental Dissolution",
                "small_name": "Hóa Khí", "small": [("resist_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Tiêu Tán (Disperse the Blow)", [("resist_pct", [], 2.5)]),
                    ("Giữ Tầng (Hold the Phase)", [("stack_duration_pct", [], 2.5)]),
                    ("Thu Khí (Absorb the Spark)", [("resist_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Hóa Địch Vi Kỷ (Turn Foe's Element)", "Turn Foe's Element", "major",
                             "When hit by an elemental attack, cleanse 1 debuff every 5 s and gain 1 matching elemental buff stack."),
                "minors": [
                    eff("Hấp Thu (Absorb Residue)", "Absorb Residue", "minor", "+10% all resistances."),
                    eff("Kéo Dài (Prolonged Phase)", "Prolonged Phase", "minor", "+10% stack duration."),
                ],
            },
            {
                "id": "luyen_nguyen", "name": "Luyện Nguyên", "gloss": "Primal Refinement",
                "small_name": "Luyện Khí", "small": [("alchemy_success", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Luyện Dược (Refine the Pill)", [("alchemy_success", [], 2.5)]),
                    ("Ngưng Độc (Condense Essence)", [("status_duration_pct", [], 2.5)]),
                    ("Thuần Hóa (Pure Distillation)", [("stack_effect_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Luyện Hư Hóa Thực (Refine Flux to Power)", "Refine Flux to Power", "major",
                             "Every 4 s, convert 1 own debuff into 1 Fire or Wood buff stack and deal +15% elemental damage for 3 s."),
                "minors": [
                    eff("Lò Đan Thuận (Steady Crucible)", "Steady Crucible", "minor", "+10% alchemy success rate."),
                    eff("Ươm Mầm (Seed the Flame)", "Seed the Flame", "minor", "+10% status duration."),
                ],
            },
            {
                "id": "ngung_hinh", "name": "Ngưng Hình", "gloss": "Crystallized Form",
                "small_name": "Ngưng Khí", "small": [("stack_duration_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Định Tầng (Anchor the Phase)", [("stack_duration_pct", [], 2.5)]),
                    ("Ngưng Giáp (Phase Armor)", [("resist_pct", [], 2.0)]),
                    ("Tụ Hình (Coalesce)", [("element_affinity_pct", [], 1.5), ("stack_duration_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Khí Ngưng Thân (Five-Phase Coalescence)", "Five-Phase Coalescence", "major",
                             "While holding 3+ elemental buff stacks, gain +15% all resistances and +12% damage."),
                "minors": [
                    eff("Bền Tầng (Enduring Phase)", "Enduring Phase", "minor", "+12% stack duration."),
                    eff("Kháng Tước (Anchor Stack)", "Anchor Stack", "minor", "+15% cleanse resistance on your buffs."),
                ],
            },
        ],
        "capstones": [
            cap("tuong_sinh", "Ngũ Khí Tương Sinh Ấn (Five-Qi Generating Seal)", "Five-Qi Generating Seal", "keystone",
                "Every elemental buff you gain grants +6% damage (up to 5 stacks) and extends all active buffs by 1 s.",
                "Physical non-elemental damage is reduced by 20%"),
            cap("chuyen_linh", "Vạn Pháp Quy Nguyên Chuyển (Ten-Thousand Arts Return to Origin)", "Ten-Thousand Arts Return to Origin", "keystone",
                "All your attacks convert to the foe's least-resisted element and ignore 20% of elemental resistances.",
                "Your own elemental resistances are reduced by 10%"),
            cap("hoa_giai", "Nghịch Chuyển Âm Dương (Reversing the Elemental Tide)", "Reversing the Elemental Tide", "keystone",
                "Whenever a status is applied to you, strip 1 buff from the foe and gain 1 Water or Metal buff stack (once per 2 s).",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 203. Song Hành Đạo — Way of the Twin Path (companion)
    # ------------------------------------------------------------------
    {
        "id": "song_hanh",
        "name": "Song Hành Đạo",
        "title": "Song Ảnh Đồng Hành",
        "gloss": "Way of the Twin Path",
        "summary": "Dual-actor choreography where cultivator and spirit companion alternate triggers, echo each other's strikes, and share shelter.",
        "category": "companion",
        "accent": "#55EFC4",
        "req": {},
        "silhouette": "sil_song_hanh",
        "road_name": "Song Hành Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Ngộ Song (First Glimpse of the Twin Path)",
        "theme_stats": [
            "companion_power_pct", "companion_speed_pct", "companion_health_pct", "taming_chance",
            "attack_pct", "defense_pct", "evade_pct", "co_duyen_pct",
        ],
        "facets": [
            {
                "id": "dong_bo", "name": "Đồng Bộ", "gloss": "Shared Stride",
                "small_name": "Đồng Khí", "small": [("companion_power_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Đồng Tốc (Matched Pace)", [("companion_speed_pct", [], 2.5)]),
                    ("Đồng Lực (Shared Might)", [("companion_power_pct", [], 2.5)]),
                    ("Song Dực (Twin Wings)", [("companion_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Song Hành Đồng Bộ (Synchronized Stride)", "Synchronized Stride", "major",
                             "When you fire an art, your companion gains +20% speed and +15% power for 4 s."),
                "minors": [
                    eff("Bước Đều (Even Step)", "Even Step", "minor", "+10% companion speed."),
                    eff("Sánh Vai (Shoulder to Shoulder)", "Shoulder to Shoulder", "minor", "+10% companion power."),
                ],
            },
            {
                "id": "ho_ung", "name": "Hô Ứng", "gloss": "Call and Response",
                "small_name": "Ứng Khí", "small": [("attack_pct", [], 1.5), ("companion_power_pct", [], 1.0)],
                "notables": [
                    ("Khởi Xướng (Lead Note)", [("attack_pct", [], 2.5)]),
                    ("Hòa Đáp (Echo Note)", [("companion_power_pct", [], 2.5)]),
                    ("Song Hưởng (Dual Resonance)", [("attack_pct", [], 1.5), ("companion_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Xướng Nhất Họa (Call and Echo)", "Call and Echo", "major",
                             "Every 3 hits you land empower your companion; every art you fire grants you +12% attack for 3 s."),
                "minors": [
                    eff("Đáp Nhịp (Answer the Beat)", "Answer the Beat", "minor", "+8% attack while companion is active."),
                    eff("Nhạy Ý (Quick Accord)", "Quick Accord", "minor", "+10% spirit beast taming chance."),
                ],
            },
            {
                "id": "che_cho", "name": "Che Chở", "gloss": "Mutual Shelter",
                "small_name": "Che Khí", "small": [("defense_pct", [], 1.5), ("companion_health_pct", [], 1.5)],
                "notables": [
                    ("Hộ Thú (Guard the Beast)", [("companion_health_pct", [], 2.5)]),
                    ("Hộ Chủ (Guard the Master)", [("defense_pct", [], 2.5)]),
                    ("Liên Giáp (Shared Scales)", [("defense_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tương Y Vi Mệnh (Mutual Shelter)", "Mutual Shelter", "major",
                             "When you are hit, gain a 4% max health shield (once per 4 s) and boost companion power by +15% for 3 s."),
                "minors": [
                    eff("Thân Thú Bền (Hardy Companion)", "Hardy Companion", "minor", "+12% companion health."),
                    eff("Lùi Bước Nhường Nhau (Yield the Step)", "Yield the Step", "minor", "+6% evade."),
                ],
            },
            {
                "id": "hop_kich", "name": "Hợp Kích", "gloss": "Synchronized Strike",
                "small_name": "Hợp Khí", "small": [("companion_power_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Song Kích (Twin Blow)", [("attack_pct", [], 2.5)]),
                    ("Thú Trảo (Beast Fang)", [("companion_power_pct", [], 2.5)]),
                    ("Kẹp Đánh (Pincer Strike)", [("companion_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Song Đao Hợp Bích (Twin-Blade Convergence)", "Twin-Blade Convergence", "major",
                             "On fight start and every 6 s, summon a synchronized spirit strike (c_trig 0.5) and apply 1 Exposed stack."),
                "minors": [
                    eff("Mở Thế (Set the Flank)", "Set the Flank", "minor", "Your crits apply 1 Off-Guard stack for 3 s (once per 3 s)."),
                    eff("Đồng Tâm Hiệp Lực (United Force)", "United Force", "minor", "+10% companion power."),
                ],
            },
            {
                "id": "tam_giao", "name": "Tâm Giao", "gloss": "Bonded Spirit",
                "small_name": "Giao Khí", "small": [("co_duyen_pct", [], 1.5), ("companion_health_pct", [], 1.0)],
                "notables": [
                    ("Linh Tê Nhất Điểm (Heart-to-Heart)", [("co_duyen_pct", [], 2.0)]),
                    ("Sinh Khí Tương Thông (Shared Vitality)", [("companion_health_pct", [], 2.5)]),
                    ("Đồng Duyên (Kindred Bond)", [("taming_chance", [], 2.0)]),
                ],
                "major": eff("Tâm Ý Tương Thông (Heart-Linked Vitality)", "Heart-Linked Vitality", "major",
                             "Every 5 s, heal yourself for 2.5% max health and grant +10% companion speed for 4 s."),
                "minors": [
                    eff("Cảm Ứng (Sympathy)", "Sympathy", "minor", "+10% healing received."),
                    eff("Duyên Lành (Lucky Encounter)", "Lucky Encounter", "minor", "+8% fortuitous encounter chance."),
                ],
            },
        ],
        "capstones": [
            cap("dong_bo", "Song Ảnh Đồng Quy (Twin Shadows, One Strike)", "Twin Shadows, One Strike", "keystone",
                "Every art you fire triggers an immediate free companion-assisted strike (c_trig 0.55, once per 1.5 s).",
                "Your solo attack without a companion is reduced by 15%"),
            cap("ho_ung", "Nhất Hô Bách Ứng (One Call, Immediate Echo)", "One Call, Immediate Echo", "keystone",
                "Companion speed and power both increase by +35% and alternating hits grant +4% stacking damage (cap 6).",
                "Your own art speed is reduced by 10%"),
            cap("hop_kich", "Sinh Tử Song Hành (Walking Life and Death Together)", "Walking Life and Death Together", "keystone",
                "Once per fight, your companion's bond shields you from defeat with 18% max health and 15% shield for 5 s.",
                "Your personal ward efficiency is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 204. Lưu Truyền Đạo — Way of Eternal Transmission (life)
    # ------------------------------------------------------------------
    {
        "id": "luu_truyen",
        "name": "Lưu Truyền Đạo",
        "title": "Vạn Cổ Lưu Phương",
        "gloss": "Way of Eternal Transmission",
        "summary": "Enduring seals and legacy bonuses preserved across bouts and tribulations, refusing erasure and carrying power forward.",
        "category": "life",
        "accent": "#F6E58D",
        "req": {},
        "silhouette": "sil_luu_truyen",
        "road_name": "Lưu Truyền Lộ",
        "road_spec": [("lifespan_pct", [], 2.0)],
        "start_name": "Ngộ Truyền (First Glimpse of Eternal Transmission)",
        "theme_stats": [
            "lifespan_pct", "stack_duration_pct", "dao_tam", "khi_van",
            "ngo_tinh", "resist_pct", "soul_res_pct", "health_regen_pct",
        ],
        "facets": [
            {
                "id": "di_huan", "name": "Di Huấn", "gloss": "Ancestral Precept",
                "small_name": "Huấn Khí", "small": [("ngo_tinh", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Cổ Huấn (Ancient Maxim)", [("ngo_tinh", [], 2.0)]),
                    ("Chính Tâm (Steadfast Heart)", [("dao_tam", [], 2.0)]),
                    ("Minh Ký (Inscribed Memory)", [("khi_van", [], 1.5), ("ngo_tinh", [], 1.5)]),
                ],
                "major": eff("Tiên Hiền Di Huấn (Precept of the Ancients)", "Precept of the Ancients", "major",
                             "On fight start, gain 2 enduring Legacy stacks (cap 6); each grants +3% all resistances and +3% soul resistance."),
                "minors": [
                    eff("Khắc Cốt (Carved in Bone)", "Carved in Bone", "minor", "+10% cleanse resistance on your buffs."),
                    eff("Thừa Chí (Inherit the Will)", "Inherit the Will", "minor", "+8% heart demon resistance."),
                ],
            },
            {
                "id": "bat_hu", "name": "Bất Hủ", "gloss": "Imperishable Seal",
                "small_name": "Hủ Khí", "small": [("stack_duration_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Bất Diệt Ấn (Undying Seal)", [("stack_duration_pct", [], 2.5)]),
                    ("Kim Thạch (Bronze and Stone)", [("resist_pct", [], 2.5)]),
                    ("Vĩnh Cố (Ageless Ward)", [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Kim Thạch Bất Hủ (Imperishable Bronze Seal)", "Imperishable Bronze Seal", "major",
                             "Your buffs last +30% longer and your shields do not decay over time."),
                "minors": [
                    eff("Giữ Ấn (Keep the Seal)", "Keep the Seal", "minor", "+12% stack duration."),
                    eff("Đá Cổ (Ancient Stone)", "Ancient Stone", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "truyen_thua", "name": "Truyền Thừa", "gloss": "Living Lineage",
                "small_name": "Truyền Khí", "small": [("lifespan_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Trường Thọ (Long Lineage)", [("lifespan_pct", [], 2.5)]),
                    ("Sinh Tức (Living Breath)", [("health_regen_pct", [], 2.5)]),
                    ("Huyết Mạch (Unbroken Bloodline)", [("lifespan_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Huyết Mạch Truyền Thừa (Living Heritage)", "Living Heritage", "major",
                             "Every 6 s, gain 1 Legacy stack and heal 3% max health."),
                "minors": [
                    eff("Nối Dòng (Carry the Torch)", "Carry the Torch", "minor", "+10% lifespan."),
                    eff("Dưỡng Mạch (Tend the Vein)", "Tend the Vein", "minor", "+10% health regeneration."),
                ],
            },
            {
                "id": "vinh_ton", "name": "Vĩnh Tồn", "gloss": "Enduring Vigil",
                "small_name": "Tồn Khí", "small": [("soul_res_pct", [], 1.5), ("khi_van", [], 1.0)],
                "notables": [
                    ("Hộ Hồn Ấn (Soul Anchor)", [("soul_res_pct", [], 2.5)]),
                    ("Vượng Khí (Enduring Fortune)", [("khi_van", [], 2.0)]),
                    ("Bất Phai (Unfading)", [("soul_res_pct", [], 1.5), ("stack_duration_pct", [], 1.5)]),
                ],
                "major": eff("Thần Hồn Vĩnh Tồn (Enduring Spirit Seal)", "Enduring Spirit Seal", "major",
                             "Gain +20% soul resistance and +15% status resistance; whenever you cleanse a debuff, gain 1 Legacy stack."),
                "minors": [
                    eff("Thủ Hồn (Guard the Spirit)", "Guard the Spirit", "minor", "+10% soul resistance."),
                    eff("Vững Vận (Steady Fate)", "Steady Fate", "minor", "+10% tribulation breakthrough bonus."),
                ],
            },
            {
                "id": "ket_an", "name": "Kết Ấn", "gloss": "Final Testament",
                "small_name": "Ấn Khí", "small": [("resist_pct", [], 1.5), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Phong Ấn (Seal the Gate)", [("resist_pct", [], 2.0)]),
                    ("Hồi Âm (Lasting Echo)", [("health_regen_pct", [], 2.0)]),
                    ("Khắc Danh (Inscribed Name)", [("lifespan_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Thế Kết Ấn (Seal of Ten Thousand Ages)", "Seal of Ten Thousand Ages", "major",
                             "Every 5 s, cleanse 1 debuff and grant a 5% max health shield for 4 s."),
                "minors": [
                    eff("Tẩy Trần Thế (Clear the Dust)", "Clear the Dust", "minor", "+10% status resistance."),
                    eff("Lưu Danh (Lasting Renown)", "Lasting Renown", "minor", "+8% mission income in world affairs."),
                ],
            },
        ],
        "capstones": [
            cap("bat_hu", "Vạn Cổ Lưu Phương (Fragrance Enduring Ten Thousand Ages)", "Fragrance Enduring Ten Thousand Ages", "keystone",
                "Your buffs cannot be stripped (+80% cleanse resistance) and Legacy stacks cap at 10.",
                "Your attack speed is reduced by 10%"),
            cap("truyen_thua", "Bất Diệt Truyền Thừa Ấn (Imperishable Lineage Seal)", "Imperishable Lineage Seal", "keystone",
                "On fight start, gain a 15% max health shield that never decays and +20% all resistances.",
                "Your evasion is reduced by 12%"),
            cap("vinh_ton", "Hậu Thế Trường Tồn (Everlasting Flame of Posterity)", "Everlasting Flame of Posterity", "keystone",
                "Once per fight, refuse defeat, heal 22% max health, and gain 4 Legacy stacks.",
                "Your crit damage is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 205. Thiên Cơ Đạo — Way of Celestial Mechanisms (heaven)
    # ------------------------------------------------------------------
    {
        "id": "thien_co",
        "name": "Thiên Cơ Đạo",
        "title": "Thiên Cơ Tinh Toán",
        "gloss": "Way of Celestial Mechanisms",
        "summary": "Foreseeing enemy cast timings, manipulating timers and clocks, and striking with astronomical precision.",
        "category": "heaven",
        "accent": "#74B9FF",
        "req": {},
        "silhouette": "sil_thien_co",
        "road_name": "Thiên Cơ Lộ",
        "road_spec": [("timer_resist_pct", [], 2.0)],
        "start_name": "Ngộ Cơ (First Glimpse of Celestial Mechanisms)",
        "theme_stats": [
            "timer_resist_pct", "accuracy_pct", "evade_pct", "ngo_tinh",
            "khi_van", "art_speed_pct", "crit_chance_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "tinh_toan", "name": "Tinh Toán", "gloss": "Celestial Reckoning",
                "small_name": "Toán Khí", "small": [("accuracy_pct", [], 1.5), ("ngo_tinh", [], 1.5)],
                "notables": [
                    ("Đo Lường (Measure the Arc)", [("accuracy_pct", [], 2.5)]),
                    ("Thần Toán (Divine Calculus)", [("ngo_tinh", [], 2.0)]),
                    ("Chuẩn Xác (Exact Bearing)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Bàn Suy Diễn (Astrolabe Reckoning)", "Astrolabe Reckoning", "major",
                             "Every 4 s, gain 1 Foresight stack (cap 5); each stack grants +5% accuracy and +3% crit chance."),
                "minors": [
                    eff("Đọc Thế (Read the Angle)", "Read the Angle", "minor", "+10% accuracy."),
                    eff("Thiên Nhãn (Starry Eye)", "Starry Eye", "minor", "+4% crit chance."),
                ],
            },
            {
                "id": "tien_tri", "name": "Tiên Tri", "gloss": "Foreseen Cast",
                "small_name": "Tri Khí", "small": [("evade_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Biết Trước (Foreknow)", [("evade_pct", [], 2.0)]),
                    ("Phá Nhịp (Break the Tempo)", [("timer_resist_pct", [], 2.5)]),
                    ("Né Thiên Cơ (Sidestep Fate)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tiên Tri Chiêu Thức (Foreseen Art Counter)", "Foreseen Art Counter", "major",
                             "Whenever the foe fires an art, gain +20% evade for 2.5 s and apply 1 Slowed Time stack to them (once per 3 s)."),
                "minors": [
                    eff("Lường Trước (Anticipate)", "Anticipate", "minor", "+6% evade."),
                    eff("Đọc Mệnh (Read the Pulse)", "Read the Pulse", "minor", "+10% fortuitous encounter chance."),
                ],
            },
            {
                "id": "ky_mon", "name": "Kỳ Môn", "gloss": "Astral Pivot",
                "small_name": "Môn Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Chuyển Bàn (Turn the Dial)", [("art_speed_pct", [], 2.5)]),
                    ("Xuyên Trận (Pierce the Array)", [("resist_pen_pct", [], 2.5)]),
                    ("Kỳ Thế (Odd Gambit)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Kỳ Môn Độn Giáp (Astral Pivot Shift)", "Astral Pivot Shift", "major",
                             "On fight start and every 8 s, gain +18% art speed and +15% resistance penetration for 3 s."),
                "minors": [
                    eff("Xoay Trục (Shift Axis)", "Shift Axis", "minor", "+8% art speed."),
                    eff("Tìm Mắt Trận (Spot the Pivot)", "Spot the Pivot", "minor", "+10% formation power."),
                ],
            },
            {
                "id": "dinh_thoi", "name": "Định Thời", "gloss": "Clockwork Stillness",
                "small_name": "Thời Khí", "small": [("timer_resist_pct", [], 1.5), ("khi_van", [], 1.0)],
                "notables": [
                    ("Kháng Thời (Resist Delay)", [("timer_resist_pct", [], 2.5)]),
                    ("Vận Trời (Heaven's Turn)", [("khi_van", [], 2.0)]),
                    ("Định Nhịp (Lock the Clock)", [("timer_resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Định Thời Khóa Nhịp (Clockwork Lock)", "Clockwork Lock", "major",
                             "Gain +25% timer resistance; your crits apply 1 Slowed Time stack to the foe for 3 s (once per 2.5 s)."),
                "minors": [
                    eff("Bền Nhịp (Steady Pendulum)", "Steady Pendulum", "minor", "+12% timer resistance."),
                    eff("Chậm Địch (Lag the Dial)", "Lag the Dial", "minor", "Your hits apply 1 Snared stack for 2 s (once per 3 s)."),
                ],
            },
            {
                "id": "thien_co_an", "name": "Thiên Cơ Ấn", "gloss": "Heaven's Cipher",
                "small_name": "Cơ Khí", "small": [("crit_chance_pct", [], 1.5), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Điểm Huyệt Trời (Astral Point)", [("crit_chance_pct", [], 2.0)]),
                    ("Xuyên Mệnh (Pierce Fate)", [("resist_pen_pct", [], 2.5)]),
                    ("Thiên Ý (Celestial Decree)", [("accuracy_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Cơ Nhất Điểm (Astral Cipher Strike)", "Astral Cipher Strike", "major",
                             "At 5 Foresight stacks, your next hit consumes them to strike with +30% more damage and apply Exposed for 3 s."),
                "minors": [
                    eff("Tinh Quang (Starlight)", "Starlight", "minor", "+8% armor penetration."),
                    eff("Thiên Sát (Astral Edge)", "Astral Edge", "minor", "+10% crit damage."),
                ],
            },
        ],
        "capstones": [
            cap("tien_tri", "Thiên Cơ Bất Khả Lậu (Heaven's Secret Unspoken)", "Heaven's Secret Unspoken", "keystone",
                "When the foe fires an art, immediately push their timer back and gain +25% evade for 3 s (once per 4 s).",
                "Your max health is reduced by 12%"),
            cap("dinh_thoi", "Tinh Đẩu Chuyển Di (Shifting the Astral Dipper)", "Shifting the Astral Dipper", "keystone",
                "You are immune to time-slow and art-delay effects, and every 10 s briefly stop the foe's clock for 1.2 s.",
                "Your physical defense is reduced by 15%"),
            cap("thien_co_an", "Thâu Thiên Hoán Nhật (Stealing Heaven's Clock)", "Stealing Heaven's Clock", "keystone",
                "Every 6th hit or art cast is a guaranteed crit with +25% bypass against wards.",
                "Your health regeneration is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 206. Huyền Môn Đạo — Way of the Arcane Gate (arts)
    # ------------------------------------------------------------------
    {
        "id": "huyen_mon",
        "name": "Huyền Môn Đạo",
        "title": "Huyền Môn Độn Ảnh",
        "gloss": "Way of the Arcane Gate",
        "summary": "Threshold portals granting blink-speed openings, untargetable veil steps, and impenetrable gatekeeper wards.",
        "category": "arts",
        "accent": "#D980FA",
        "req": {},
        "silhouette": "sil_huyen_mon",
        "road_name": "Huyền Môn Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Môn (First Glimpse of the Arcane Gate)",
        "theme_stats": [
            "art_speed_pct", "evade_pct", "ward_efficiency_pct", "cast_ward_duration_pct",
            "escape_pct", "basic_speed_pct", "stealth", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "khai_mon", "name": "Khai Môn", "gloss": "Opening the Gate",
                "small_name": "Khai Khí", "small": [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Mở Cổng (Open the Threshold)", [("art_speed_pct", [], 2.5)]),
                    ("Tiên Thủ (First Step)", [("basic_speed_pct", [], 2.5)]),
                    ("Đoạt Tiên (Seize the Opening)", [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Khai Môn Tiên Phát (Opening-Gate Haste)", "Opening-Gate Haste", "major",
                             "On fight start, gain +35% opening haste and +15% art speed for 5 s."),
                "minors": [
                    eff("Bước Đầu (First Stride)", "First Stride", "minor", "+10% art speed."),
                    eff("Nhanh Hơn Một Nhịp (Shadow-Step Cadence)", "Shadow-Step Cadence", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "don_anh", "name": "Độn Ảnh", "gloss": "Blinking Threshold",
                "small_name": "Độn Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.5)],
                "notables": [
                    ("Ảnh Môn (Shadow Threshold)", [("evade_pct", [], 2.0)]),
                    ("Ẩn Thân (Veiled Step)", [("stealth", [], 2.0)]),
                    ("Lướt Cổng (Portal Slip)", [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Môn Độn Ảnh (Arcane Gate Blink)", "Arcane Gate Blink", "major",
                             "When you evade an attack, become Veiled for 2 s and gain +15% art speed for 3 s (once per 3 s)."),
                "minors": [
                    eff("Thoắt Ẩn (Flicker)", "Flicker", "minor", "+6% evade."),
                    eff("Mờ Bóng (Dim Silhouette)", "Dim Silhouette", "minor", "+10% stealth in world travel."),
                ],
            },
            {
                "id": "ho_mon", "name": "Hộ Môn", "gloss": "Gatekeeper's Ward",
                "small_name": "Hộ Khí", "small": [("ward_efficiency_pct", [], 1.5), ("cast_ward_duration_pct", [], 1.5)],
                "notables": [
                    ("Ngưỡng Cửa (Threshold Ward)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Trụ Môn (Gate Pillar)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Kiên Môn (Locked Gate)", [("ward_efficiency_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Môn Hộ Tráo (Gatekeeper's Barrier)", "Gatekeeper's Barrier", "major",
                             "Every time you fire an art, gain a 5% max health ward shield for 3 s (once per 3 s)."),
                "minors": [
                    eff("Áo Tráo (Gate Cloak)", "Gate Cloak", "minor", "+10% ward efficiency."),
                    eff("Giữ Cửa (Hold the Sill)", "Hold the Sill", "minor", "+12% cast ward duration."),
                ],
            },
            {
                "id": "xuyen_gioi", "name": "Xuyên Giới", "gloss": "Crossing the Veil",
                "small_name": "Xuyên Khí", "small": [("than_thuc_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Thần Thức Môn (Mind's Gate)", [("than_thuc_pct", [], 2.5)]),
                    ("Thoát Thân (Slip Away)", [("escape_pct", [], 2.5)]),
                    ("Vượt Ngưỡng (Cross the Sill)", [("art_speed_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Xuyên Giới Vô Tung (Veil-Crossing Step)", "Veil-Crossing Step", "major",
                             "Every 7 s, gain 1.2 s of Untargetable and cleanse 1 debuff."),
                "minors": [
                    eff("Độn Tẩu (Gate Escape)", "Gate Escape", "minor", "+12% escape chance."),
                    eff("Mở Lối Tắt (Veiled Byway)", "Veiled Byway", "minor", "+10% travel speed on the world map."),
                ],
            },
            {
                "id": "bach_mon", "name": "Bách Môn", "gloss": "Hundred-Gate Maze",
                "small_name": "Bách Khí", "small": [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.0)],
                "notables": [
                    ("Mê Môn (Labyrinth Gate)", [("evade_pct", [], 2.0)]),
                    ("Trùng Môn (Nested Portals)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Loạn Ảnh (Mirage Door)", [("basic_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Bách Môn Mê Trận (Hundred-Gate Mirage)", "Hundred-Gate Mirage", "major",
                             "On fight start and every 9 s, summon a mirage decoy to absorb incoming strikes."),
                "minors": [
                    eff("Ảo Ảnh (Gate Mirage)", "Gate Mirage", "minor", "When your decoy is struck, gain +12% evade for 3 s."),
                    eff("Mê Tung (Lost Trail)", "Lost Trail", "minor", "+10% cast ward duration."),
                ],
            },
        ],
        "capstones": [
            cap("khai_mon", "Nhất Bộ Đăng Môn (One Step Through the Arcane Gate)", "One Step Through the Arcane Gate", "keystone",
                "Opening haste is doubled (+70% for first 5 s) and your first 2 arts cost 50% less linh lực.",
                "After 12 s in combat, your art speed is reduced by 10%"),
            cap("ho_mon", "Huyền Môn Bất Phá (Unbreachable Gate Threshold)", "Unbreachable Gate Threshold", "keystone",
                "While you have a ward shield, gain +20% evade and +15% all resistances.",
                "Your basic attack speed is reduced by 12%"),
            cap("xuyen_gioi", "Vạn Giới Độn Ảnh (Ten-Thousand-Realm Blink)", "Ten-Thousand-Realm Blink", "keystone",
                "Every time you evade or trigger Untargetable, unleash a free arcane gate bolt (c_trig 0.45, once per 1.5 s).",
                "Your max health is reduced by 12%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("doan_tuyet", "Desperate Ground Reversal"), ("tich_luy", "Hundred Streams Return to Sea")),
    (("lien_hoan", "Nine-Turn Unbroken Chain"), ("luu_truyen", "Fragrance Enduring Ten Thousand Ages")),
    (("thien_co", "Shifting the Astral Dipper"), ("huyen_mon", "One Step Through the Arcane Gate")),
    (("chuyen_hoa", "Five-Qi Generating Seal"), ("song_hanh", "Twin Shadows, One Strike")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 199. doan_tuyet ===
    "Brink-of-Ruin Surge": _dao_eff(
        "doan_tuyet",
        "While below 35% health, deal +28% more damage and gain +15% crit chance.",
        [{"id": "eff:Brink-of-Ruin Surge", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.35}],
          "do": [{"mod": {"dmg_more": 28, "crit": 15}}]}],
    ),
    "Cornered Fang": _dao_eff(
        "doan_tuyet",
        "+12% attack while below 50% health.",
        [{"id": "eff:Cornered Fang", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Burn the Bridges": _dao_eff(
        "doan_tuyet",
        "+8% crit damage.",
        [{"id": "eff:Burn the Bridges", "on": "always", "do": [{"mod": {"crit_mult": 8}}]}],
    ),
    "Death-Ground Counter": _dao_eff(
        "doan_tuyet",
        "When wounded below 40% health, unleash a free counter hit (c_trig 0.55) and gain +20% evade for 3 s (once per 5 s).",
        [{"id": "eff:Death-Ground Counter", "on": "was_hit", "limit": {"cooldown": 5.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
          "do": [{"free_hit": {"c_trig": 0.55, "tags": ["rules"]}},
                 {"mod": {"evade": 20, "for": 3}}]}],
    ),
    "Fierce Rebound": _dao_eff(
        "doan_tuyet",
        "When hit below 45% health, gain +8% crit chance for 3 s (once per 3 s).",
        [{"id": "eff:Fierce Rebound", "on": "was_hit", "limit": {"cooldown": 3.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
          "do": [{"mod": {"crit": 8, "for": 3}}]}],
    ),
    "Hawk Eye": _dao_eff(
        "doan_tuyet",
        "+8% accuracy.",
        [{"id": "eff:Hawk Eye", "on": "always", "do": [{"mod": {"acc": 8}}]}],
    ),
    "Unyielding Battle Spirit": _dao_eff(
        "doan_tuyet",
        "Once per fight, refuse defeat and recover 15% max health plus a 10% max health shield for 4 s.",
        [{"id": "eff:Unyielding Battle Spirit", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.15}},
                 {"shield": {"share": 0.10, "for": 4}}]}],
    ),
    "Iron Grit": _dao_eff(
        "doan_tuyet",
        "+10% damage dampening while below 40% health.",
        [{"id": "eff:Iron Grit", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
          "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Steady Mind": _world_eff(
        "doan_tuyet",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Blood-Burn Gamble": _dao_eff(
        "doan_tuyet",
        "When you fire an art above 25% health, burn 4% current health to empower that art with +24% more damage.",
        [{"id": "eff:Blood-Burn Gamble", "on": "art_fired",
          "if": [{"read": "own.hp_share", "op": ">", "value": 0.25}],
          "do": [{"burn_life": {"share": 0.04}},
                 {"mod": {"dmg_more": 24, "for": 1}}]}],
    ),
    "Blood Might": _dao_eff(
        "doan_tuyet",
        "+8% armor penetration while below 50% health.",
        [{"id": "eff:Blood Might", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"pen": 8}}]}],
    ),
    "Daring Heart": _dao_eff(
        "doan_tuyet",
        "+10% status resistance.",
        [{"id": "eff:Daring Heart", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Abyssal Revival": _dao_eff(
        "doan_tuyet",
        "When you refuse defeat or drop below 20% health, gain +25% healing received and 15% life leech for 5 s (once per 12 s).",
        [
            {"id": "eff:Abyssal Revival ref", "on": "refused", "limit": {"cooldown": 12.0},
             "do": [{"mod": {"heal_taken": 25, "leech_hp": 15, "for": 5}}]},
            {"id": "eff:Abyssal Revival low", "on": "was_hit", "limit": {"cooldown": 12.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.2}],
             "do": [{"mod": {"heal_taken": 25, "leech_hp": 15, "for": 5}}]},
        ],
    ),
    "Vital Siphon": _dao_eff(
        "doan_tuyet",
        "Your crits below 40% health heal 2% max health (once per 2 s).",
        [{"id": "eff:Vital Siphon", "on": "crit", "limit": {"cooldown": 2.0},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.4}],
          "do": [{"heal": {"share": 0.02}}]}],
    ),
    "Survivor's Instinct": _dao_eff(
        "doan_tuyet",
        "+12% escape chance when severely wounded.",
        [{"id": "eff:Survivor's Instinct", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.35}],
          "do": [{"mod": {"escape": 12}}]}],
    ),
    "Desperate Ground Reversal": _dao_eff(
        "doan_tuyet",
        "Below 30% health, every hit is a guaranteed crit and deals +35% more damage.",
        [
            {"id": "eff:Desperate Ground Reversal", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.3}],
             "do": [{"mod": {"sure_crit": True, "dmg_more": 35}}]},
            {"id": "eff:Desperate Ground Reversal pen", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"heal_taken": -50}}]},
        ],
    ),
    "Undying Extremity": _dao_eff(
        "doan_tuyet",
        "When you refuse defeat, become untargetable for 1.5 s and gain +40% art speed for 4 s.",
        [{"id": "eff:Undying Extremity", "on": "refused",
          "do": [{"mod": {"untargetable": True, "for": 1.5}},
                 {"mod": {"art_speed": 40, "for": 4}}]}],
    ),
    "Soul-Burn Shatters Heaven": _dao_eff(
        "doan_tuyet",
        "All arts burn 6% current health for +30% more damage; natural health regeneration is disabled.",
        [
            {"id": "eff:Soul-Burn Shatters Heaven cast", "on": "art_fired",
             "if": [{"read": "own.hp_share", "op": ">", "value": 0.1}],
             "do": [{"burn_life": {"share": 0.06}}, {"mod": {"dmg_more": 30, "for": 2}}]},
            {"id": "eff:Soul-Burn Shatters Heaven pen", "on": "always",
             "do": [{"mod": {"no_regen": True}}]},
        ],
    ),

    # === 200. lien_hoan ===
    "Endless Art Chain": _dao_eff(
        "lien_hoan",
        "Each art you fire grants +7% art speed for 5 s (stacks up to 4 times).",
        [
            {"id": "eff:Endless Art Chain stack", "on": "art_fired",
             "do": [{"counter": {"id": "lien_hoan_chain_spd", "add": 1}}]},
            {"id": "eff:Endless Art Chain mod", "on": "always",
             "scale": {"read": "own.counter.lien_hoan_chain_spd", "per": 1, "cap": 4},
             "do": [{"mod": {"art_speed": 7}}]},
        ],
        counters=[{"id": "lien_hoan_chain_spd", "cap": 4}],
    ),
    "Swift Hand": _dao_eff(
        "lien_hoan",
        "+8% art speed.",
        [{"id": "eff:Swift Hand", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Tail-to-Tip": _dao_eff(
        "lien_hoan",
        "Basic hits grant +6% art speed for 2 s.",
        [{"id": "eff:Tail-to-Tip", "on": "hit_landed",
          "do": [{"mod": {"art_speed": 6, "for": 2}}]}],
    ),
    "Unstoppable Momentum": _dao_eff(
        "lien_hoan",
        "Every 3rd art fired deals +25% more damage and triggers a free follow-up strike (c_trig 0.4).",
        [
            {"id": "eff:Unstoppable Momentum cnt", "on": "art_fired",
             "do": [{"counter": {"id": "lien_hoan_art_cnt", "add": 1}}]},
            {"id": "eff:Unstoppable Momentum proc", "on": "art_fired",
             "if": [{"read": "own.counter.lien_hoan_art_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "lien_hoan_art_cnt", "set": 0}},
                    {"mod": {"dmg_more": 25, "for": 1}},
                    {"free_hit": {"c_trig": 0.4, "tags": ["arts"]}}]},
        ],
        counters=[{"id": "lien_hoan_art_cnt", "cap": 3}],
    ),
    "Follow-Through": _dao_eff(
        "lien_hoan",
        "+10% basic attack coefficient.",
        [{"id": "eff:Follow-Through", "on": "always", "do": [{"mod": {"basic_coef": 10}}]}],
    ),
    "Locked Rhythm": _dao_eff(
        "lien_hoan",
        "+10% accuracy.",
        [{"id": "eff:Locked Rhythm", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Circular Qi Flow": _dao_eff(
        "lien_hoan",
        "Firing an art restores 2% max linh lực and grants +10% linh lực regen for 4 s.",
        [{"id": "eff:Circular Qi Flow", "on": "art_fired",
          "do": [{"gain_qi": {"share": 0.02}},
                 {"mod": {"regen": 10, "for": 4}}]}],
    ),
    "Light Cast": _dao_eff(
        "lien_hoan",
        "-8% art linh lực cost.",
        [{"id": "eff:Light Cast", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Quick Breath": _dao_eff(
        "lien_hoan",
        "+8% linh lực on crit.",
        [{"id": "eff:Quick Breath", "on": "always", "do": [{"mod": {"qi_on_crit": 8}}]}],
    ),
    "Echoing Art Cadence": _dao_eff(
        "lien_hoan",
        "When an art crits, gain +12% basic speed and +10% crit chance for 3 s.",
        [{"id": "eff:Echoing Art Cadence", "on": "crit",
          "do": [{"mod": {"basic_speed": 12, "crit": 10, "for": 3}}]}],
    ),
    "Beat Skip": _dao_eff(
        "lien_hoan",
        "+5% crit chance.",
        [{"id": "eff:Beat Skip", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Drilled Sequences": _world_eff(
        "lien_hoan",
        "+10% technique mastery speed.",
        "technique_mastery",
    ),
    "Gapless Flow": _dao_eff(
        "lien_hoan",
        "Immune to art delay effects; every 5th art fired cleanses 1 debuff.",
        [
            {"id": "eff:Gapless Flow imm", "on": "always", "do": [{"mod": {"delay_immune": True}}]},
            {"id": "eff:Gapless Flow cnt", "on": "art_fired",
             "do": [{"counter": {"id": "lien_hoan_cln_cnt", "add": 1}}]},
            {"id": "eff:Gapless Flow cln", "on": "art_fired",
             "if": [{"read": "own.counter.lien_hoan_cln_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "lien_hoan_cln_cnt", "set": 0}},
                    {"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
        counters=[{"id": "lien_hoan_cln_cnt", "cap": 5}],
    ),
    "Steady Cadence": _dao_eff(
        "lien_hoan",
        "+12% timer resistance.",
        [{"id": "eff:Steady Cadence", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Lead the Flow": _dao_eff(
        "lien_hoan",
        "+8% linh lực regeneration.",
        [{"id": "eff:Lead the Flow", "on": "always", "do": [{"mod": {"regen": 8}}]}],
    ),
    "Nine-Turn Unbroken Chain": _dao_eff(
        "lien_hoan",
        "Art combo stacks up to 9 times; at 9 stacks, the next art deals +45% more damage and resets stacks.",
        [
            {"id": "eff:Nine-Turn Unbroken Chain add", "on": "art_fired",
             "do": [{"counter": {"id": "lien_hoan_nine_cnt", "add": 1}}]},
            {"id": "eff:Nine-Turn Unbroken Chain burst", "on": "art_fired",
             "if": [{"read": "own.counter.lien_hoan_nine_cnt", "op": ">=", "value": 9}],
             "do": [{"counter": {"id": "lien_hoan_nine_cnt", "set": 0}},
                    {"mod": {"dmg_more": 45, "for": 1}}]},
        ],
        counters=[{"id": "lien_hoan_nine_cnt", "cap": 9, "growing": True}],
    ),
    "Momentum Pursuing Strike": _dao_eff(
        "lien_hoan",
        "Every art fired triggers a guaranteed free basic follow-up hit (c_trig 0.45, once per 1.2 s); -12% evade.",
        [
            {"id": "eff:Momentum Pursuing Strike hit", "on": "art_fired", "limit": {"cooldown": 1.2},
             "do": [{"free_hit": {"c_trig": 0.45, "tags": ["arts"]}}]},
            {"id": "eff:Momentum Pursuing Strike pen", "on": "always",
             "do": [{"mod": {"evade": -12}}]},
        ],
    ),
    "Gapless Eternal Chain": _dao_eff(
        "lien_hoan",
        "Art cooldowns snap cleanly to pulses and art speed cannot be slowed below +0%.",
        [{"id": "eff:Gapless Eternal Chain", "on": "always",
          "do": [{"mod": {"snap_cd_to_pulse": True, "delay_immune": True}}]}],
    ),

    # === 201. tich_luy ===
    "Gathering Sea": _dao_eff(
        "tich_luy",
        "Every 2 s, gain 1 Reservoir stack (max 8); each stack grants +2% health regen and +2% linh lực regen.",
        [
            {"id": "eff:Gathering Sea pulse", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "tich_luy_res_stk", "add": 1}}]},
            {"id": "eff:Gathering Sea mod", "on": "always",
             "scale": {"read": "own.counter.tich_luy_res_stk", "per": 1, "cap": 8},
             "do": [{"mod": {"hregen": 2, "regen": 2}}]},
        ],
        counters=[{"id": "tich_luy_res_stk", "cap": 8, "growing": True}],
    ),
    "Lingering Mend": _dao_eff(
        "tich_luy",
        "+10% health regeneration.",
        [{"id": "eff:Lingering Mend", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Stored Qi": _dao_eff(
        "tich_luy",
        "+10% linh lực regeneration.",
        [{"id": "eff:Stored Qi", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Coiled Reservoir": _dao_eff(
        "tich_luy",
        "Every 3 s, bank +8% damage on your next art (up to 4 stacks).",
        [
            {"id": "eff:Coiled Reservoir add", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "tich_luy_coil_stk", "add": 1}}]},
            {"id": "eff:Coiled Reservoir mod", "on": "always",
             "scale": {"read": "own.counter.tich_luy_coil_stk", "per": 1, "cap": 4},
             "do": [{"mod": {"dmg_more": 8}}]},
            {"id": "eff:Coiled Reservoir spend", "on": "art_fired",
             "do": [{"counter": {"id": "tich_luy_coil_stk", "set": 0}}]},
        ],
        counters=[{"id": "tich_luy_coil_stk", "cap": 4}],
    ),
    "Hold the Stance": _dao_eff(
        "tich_luy",
        "+10% healing power.",
        [{"id": "eff:Hold the Stance", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Deep Vessel": _dao_eff(
        "tich_luy",
        "+10% linh lực regeneration.",
        [{"id": "eff:Deep Vessel", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Overflowing Ward": _dao_eff(
        "tich_luy",
        "Whenever your healing overflows max health, gain a 4% max health shield for 4 s (once per 2 s).",
        [{"id": "eff:Overflowing Ward", "on": "heal_overflow", "limit": {"cooldown": 2.0},
          "do": [{"shield": {"share": 0.04, "for": 4}}]}],
    ),
    "Layered Guard": _dao_eff(
        "tich_luy",
        "+10% ward efficiency.",
        [{"id": "eff:Layered Guard", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Quiet Poise": _dao_eff(
        "tich_luy",
        "+8% damage dampening.",
        [{"id": "eff:Quiet Poise", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Decisive Release": _dao_eff(
        "tich_luy",
        "At 8 Reservoir stacks, your next art consumes them to deal +32% more damage and heal 6% max health.",
        [{"id": "eff:Decisive Release", "on": "art_fired",
          "if": [{"read": "own.counter.tich_luy_res_stk", "op": ">=", "value": 8}],
          "do": [{"counter": {"id": "tich_luy_res_stk", "set": 0}},
                 {"mod": {"dmg_more": 32, "for": 1}},
                 {"heal": {"share": 0.06}}]}],
        counters=[{"id": "tich_luy_res_stk", "cap": 8, "growing": True}],
    ),
    "Clean Release": _dao_eff(
        "tich_luy",
        "+10% healing power.",
        [{"id": "eff:Clean Release", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "With the Current": _world_eff(
        "tich_luy",
        "+10% pill effectiveness during preparation.",
        "preparation",
    ),
    "Stillness Banks Origin": _dao_eff(
        "tich_luy",
        "While above 75% health, gain +25% health regeneration and +15% all resistances.",
        [{"id": "eff:Stillness Banks Origin", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.75}],
          "do": [{"mod": {"hregen": 25, "resist": 15}}]}],
    ),
    "Restful Pulse": _dao_eff(
        "tich_luy",
        "+12% health regeneration increase.",
        [{"id": "eff:Restful Pulse", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Patient Study": _world_eff(
        "tich_luy",
        "+8% cultivation speed during seclusion.",
        "seclusion",
    ),
    "Hundred Streams Return to Sea": _dao_eff(
        "tich_luy",
        "Overhealing grants a 6% max health shield (once per 3 s) and shields do not decay; -12% art speed.",
        [
            {"id": "eff:Hundred Streams Return to Sea shd", "on": "heal_overflow", "limit": {"cooldown": 3.0},
             "do": [{"shield": {"share": 0.06, "for": 6}}]},
            {"id": "eff:Hundred Streams Return to Sea hold", "on": "always",
             "do": [{"mod": {"shield_no_wear": True, "art_speed": -12}}]},
        ],
    ),
    "Deeply Stored, Swiftly Released": _dao_eff(
        "tich_luy",
        "Every 10 s, bank 15% damage on your next art; basic attack coefficient -15%.",
        [
            {"id": "eff:Deeply Stored, Swiftly Released bank", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"mod": {"dmg_more": 15, "for": 4}}]},
            {"id": "eff:Deeply Stored, Swiftly Released pen", "on": "always",
             "do": [{"mod": {"basic_coef": -15}}]},
        ],
    ),
    "Endless Treasure Vessel": _dao_eff(
        "tich_luy",
        "Gain +20% all resistances and +20% healing while Reservoir stacks are at 6 or more; -10% evade.",
        [
            {"id": "eff:Endless Treasure Vessel mod", "on": "always",
             "if": [{"read": "own.counter.tich_luy_res_stk", "op": ">=", "value": 6}],
             "do": [{"mod": {"resist": 20, "healing": 20}}]},
            {"id": "eff:Endless Treasure Vessel pen", "on": "always",
             "do": [{"mod": {"evade": -10}}]},
        ],
    ),

    # === 202. chuyen_hoa ===
    "Five-Phase Generation": _dao_eff(
        "chuyen_hoa",
        "Whenever you gain an elemental buff stack, gain a cycling next-phase buff stack (once per 2.5 s).",
        [{"id": "eff:Five-Phase Generation", "on": "buff_gained", "limit": {"cooldown": 2.5},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}]}],
    ),
    "Elemental Echo": _dao_eff(
        "chuyen_hoa",
        "+10% elemental damage.",
        [{"id": "eff:Elemental Echo", "on": "always", "do": [{"mod": {"dmg_more": 10}}]}],
    ),
    "Deep Stack": _dao_eff(
        "chuyen_hoa",
        "+10% stack potency.",
        [{"id": "eff:Deep Stack", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Least-Resisted Shift": _dao_eff(
        "chuyen_hoa",
        "Your elemental hits adapt toward the foe's weakest resistance and gain +12% resistance penetration.",
        [{"id": "eff:Least-Resisted Shift", "on": "always",
          "do": [{"mod": {"convert_least_resisted": True, "pen": 12}}]}],
    ),
    "Find the Crack": _dao_eff(
        "chuyen_hoa",
        "+8% resistance penetration.",
        [{"id": "eff:Find the Crack", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "Fluid Essence": _dao_eff(
        "chuyen_hoa",
        "+8% attack.",
        [{"id": "eff:Fluid Essence", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Turn Foe's Element": _dao_eff(
        "chuyen_hoa",
        "Every 5 s, cleanse 1 debuff and gain 1 Water buff stack.",
        [{"id": "eff:Turn Foe's Element", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]}],
    ),
    "Absorb Residue": _dao_eff(
        "chuyen_hoa",
        "+10% all resistances.",
        [{"id": "eff:Absorb Residue", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Prolonged Phase": _dao_eff(
        "chuyen_hoa",
        "+10% stack duration.",
        [{"id": "eff:Prolonged Phase", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Refine Flux to Power": _dao_eff(
        "chuyen_hoa",
        "Every 4 s, cleanse 1 debuff to gain 1 Wood buff stack and +15% damage for 3 s.",
        [{"id": "eff:Refine Flux to Power", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}},
                 {"mod": {"dmg_more": 15, "for": 3}}]}],
    ),
    "Steady Crucible": _world_eff(
        "chuyen_hoa",
        "+10% alchemy success rate.",
        "alchemy",
    ),
    "Seed the Flame": _dao_eff(
        "chuyen_hoa",
        "+10% status duration.",
        [{"id": "eff:Seed the Flame", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Five-Phase Coalescence": _dao_eff(
        "chuyen_hoa",
        "Every 6 s, gain 1 Earth buff stack and +12% all resistances for 4 s.",
        [{"id": "eff:Five-Phase Coalescence", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}},
                 {"mod": {"resist": 12, "for": 4}}]}],
    ),
    "Enduring Phase": _dao_eff(
        "chuyen_hoa",
        "+12% stack duration.",
        [{"id": "eff:Enduring Phase", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Anchor Stack": _dao_eff(
        "chuyen_hoa",
        "+15% cleanse resistance on your buffs.",
        [{"id": "eff:Anchor Stack", "on": "always", "do": [{"mod": {"cleanse_resist": 15}}]}],
    ),
    "Five-Qi Generating Seal": _dao_eff(
        "chuyen_hoa",
        "Every elemental buff you gain grants +6% damage (up to 5 stacks); +25% stack duration.",
        [
            {"id": "eff:Five-Qi Generating Seal cnt", "on": "buff_gained",
             "do": [{"counter": {"id": "chuyen_hoa_seal_stk", "add": 1}}]},
            {"id": "eff:Five-Qi Generating Seal mod", "on": "always",
             "scale": {"read": "own.counter.chuyen_hoa_seal_stk", "per": 1, "cap": 5},
             "do": [{"mod": {"dmg_more": 6}}]},
            {"id": "eff:Five-Qi Generating Seal dur", "on": "always",
             "do": [{"mod": {"stack_dur": 25}}]},
        ],
        counters=[{"id": "chuyen_hoa_seal_stk", "cap": 5}],
    ),
    "Ten-Thousand Arts Return to Origin": _dao_eff(
        "chuyen_hoa",
        "All your attacks convert to the foe's least-resisted element and gain +20% resistance penetration; -10% own resistances.",
        [{"id": "eff:Ten-Thousand Arts Return to Origin", "on": "always",
          "do": [{"mod": {"convert_least_resisted": True, "pen": 20, "resist": -10}}]}],
    ),
    "Reversing the Elemental Tide": _dao_eff(
        "chuyen_hoa",
        "Whenever a status is applied to you, strip 1 buff from the foe and gain 1 Metal buff stack (once per 2 s); -10% max health.",
        [{"id": "eff:Reversing the Elemental Tide", "on": "status_applied", "limit": {"cooldown": 2.0},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "metal", "n": 1}}]}],
    ),

    # === 203. song_hanh ===
    "Synchronized Stride": _dao_eff(
        "song_hanh",
        "When you fire an art, your companion gains +20% speed and +15% power for 4 s.",
        [{"id": "eff:Synchronized Stride", "on": "art_fired",
          "do": [{"mod": {"companion_speed": 20, "companion_power": 15, "for": 4}}]}],
    ),
    "Even Step": _dao_eff(
        "song_hanh",
        "+10% companion speed.",
        [{"id": "eff:Even Step", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Shoulder to Shoulder": _dao_eff(
        "song_hanh",
        "+10% companion power.",
        [{"id": "eff:Shoulder to Shoulder", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Call and Echo": _dao_eff(
        "song_hanh",
        "Every 3 hits you land empower companion power by +15% for 4 s; firing an art grants you +12% damage for 3 s.",
        [
            {"id": "eff:Call and Echo cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "song_hanh_echo_cnt", "add": 1}}]},
            {"id": "eff:Call and Echo proc", "on": "hit_landed",
             "if": [{"read": "own.counter.song_hanh_echo_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "song_hanh_echo_cnt", "set": 0}},
                    {"mod": {"companion_power": 15, "for": 4}}]},
            {"id": "eff:Call and Echo art", "on": "art_fired",
             "do": [{"mod": {"dmg_more": 12, "for": 3}}]},
        ],
        counters=[{"id": "song_hanh_echo_cnt", "cap": 3}],
    ),
    "Answer the Beat": _dao_eff(
        "song_hanh",
        "+8% damage.",
        [{"id": "eff:Answer the Beat", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Quick Accord": _world_eff(
        "song_hanh",
        "+10% spirit beast taming chance.",
        "spirit_beast",
    ),
    "Mutual Shelter": _dao_eff(
        "song_hanh",
        "When you are hit, gain a 4% max health shield (once per 4 s) and +15% companion power for 3 s.",
        [{"id": "eff:Mutual Shelter", "on": "was_hit", "limit": {"cooldown": 4.0},
          "do": [{"shield": {"share": 0.04, "for": 3}},
                 {"mod": {"companion_power": 15, "for": 3}}]}],
    ),
    "Hardy Companion": _dao_eff(
        "song_hanh",
        "+12% companion power.",
        [{"id": "eff:Hardy Companion", "on": "always", "do": [{"mod": {"companion_power": 12}}]}],
    ),
    "Yield the Step": _dao_eff(
        "song_hanh",
        "+6% evade.",
        [{"id": "eff:Yield the Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Twin-Blade Convergence": _dao_eff(
        "song_hanh",
        "On fight start and every 6 s, summon a synchronized strike (c_trig 0.5) and apply 1 Exposed stack.",
        [
            {"id": "eff:Twin-Blade Convergence start", "on": "fight_start",
             "do": [{"free_hit": {"c_trig": 0.5, "tags": ["companion"]}},
                    {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Twin-Blade Convergence pulse", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"free_hit": {"c_trig": 0.5, "tags": ["companion"]}},
                    {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Set the Flank": _dao_eff(
        "song_hanh",
        "Your crits apply 1 Off-Guard stack for 3 s (once per 3 s).",
        [{"id": "eff:Set the Flank", "on": "crit", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "United Force": _dao_eff(
        "song_hanh",
        "+10% companion power.",
        [{"id": "eff:United Force", "on": "always", "do": [{"mod": {"companion_power": 10}}]}],
    ),
    "Heart-Linked Vitality": _dao_eff(
        "song_hanh",
        "Every 5 s, heal yourself for 2.5% max health and grant +10% companion speed for 4 s.",
        [{"id": "eff:Heart-Linked Vitality", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"share": 0.025}},
                 {"mod": {"companion_speed": 10, "for": 4}}]}],
    ),
    "Sympathy": _dao_eff(
        "song_hanh",
        "+10% healing received.",
        [{"id": "eff:Sympathy", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Lucky Encounter": _world_eff(
        "song_hanh",
        "+8% fortuitous encounter chance.",
        "world_events",
    ),
    "Twin Shadows, One Strike": _dao_eff(
        "song_hanh",
        "Every art you fire triggers an immediate free companion-assisted strike (c_trig 0.55, once per 1.5 s).",
        [{"id": "eff:Twin Shadows, One Strike", "on": "art_fired", "limit": {"cooldown": 1.5},
          "do": [{"free_hit": {"c_trig": 0.55, "tags": ["companion"]}}]}],
    ),
    "One Call, Immediate Echo": _dao_eff(
        "song_hanh",
        "Companion speed and power both increase by +35% and alternating hits grant +4% stacking damage (cap 6); -10% art speed.",
        [
            {"id": "eff:One Call, Immediate Echo mod", "on": "always",
             "do": [{"mod": {"companion_speed": 35, "companion_power": 35, "art_speed": -10}}]},
            {"id": "eff:One Call, Immediate Echo cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "song_hanh_alt_stk", "add": 1}}]},
            {"id": "eff:One Call, Immediate Echo dmg", "on": "always",
             "scale": {"read": "own.counter.song_hanh_alt_stk", "per": 1, "cap": 6},
             "do": [{"mod": {"dmg_more": 4}}]},
        ],
        counters=[{"id": "song_hanh_alt_stk", "cap": 6}],
    ),
    "Walking Life and Death Together": _dao_eff(
        "song_hanh",
        "Once per fight, your companion's bond shields you from defeat with 18% max health and a 15% shield for 5 s; -15% ward efficiency.",
        [
            {"id": "eff:Walking Life and Death Together ref", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"heal_share": 0.18}},
                    {"shield": {"share": 0.15, "for": 5}}]},
            {"id": "eff:Walking Life and Death Together pen", "on": "always",
             "do": [{"mod": {"ward_pct": -15}}]},
        ],
    ),

    # === 204. luu_truyen ===
    "Precept of the Ancients": _dao_eff(
        "luu_truyen",
        "On fight start, gain 2 Legacy stacks (cap 6); each grants +3% all resistances and +3% soul resistance.",
        [
            {"id": "eff:Precept of the Ancients start", "on": "fight_start",
             "do": [{"counter": {"id": "luu_truyen_leg_stk", "add": 2}}]},
            {"id": "eff:Precept of the Ancients mod", "on": "always",
             "scale": {"read": "own.counter.luu_truyen_leg_stk", "per": 1, "cap": 6},
             "do": [{"mod": {"resist": 3, "soul_res": 3}}]},
        ],
        counters=[{"id": "luu_truyen_leg_stk", "cap": 6, "growing": True}],
    ),
    "Carved in Bone": _dao_eff(
        "luu_truyen",
        "+10% cleanse resistance on your buffs.",
        [{"id": "eff:Carved in Bone", "on": "always", "do": [{"mod": {"cleanse_resist": 10}}]}],
    ),
    "Inherit the Will": _world_eff(
        "luu_truyen",
        "+8% heart demon resistance.",
        "tam_ma",
    ),
    "Imperishable Bronze Seal": _dao_eff(
        "luu_truyen",
        "Your buffs last +30% longer and your shields do not decay over time.",
        [{"id": "eff:Imperishable Bronze Seal", "on": "always",
          "do": [{"mod": {"stack_dur": 30, "shield_no_wear": True}}]}],
    ),
    "Keep the Seal": _dao_eff(
        "luu_truyen",
        "+12% stack duration.",
        [{"id": "eff:Keep the Seal", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Ancient Stone": _dao_eff(
        "luu_truyen",
        "+8% all resistances.",
        [{"id": "eff:Ancient Stone", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Living Heritage": _dao_eff(
        "luu_truyen",
        "Every 6 s, gain 1 Legacy stack and heal 3% max health.",
        [{"id": "eff:Living Heritage", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"counter": {"id": "luu_truyen_leg_stk", "add": 1}},
                 {"heal": {"share": 0.03}}]}],
        counters=[{"id": "luu_truyen_leg_stk", "cap": 6, "growing": True}],
    ),
    "Carry the Torch": _world_eff(
        "luu_truyen",
        "+10% lifespan.",
        "lifespan",
    ),
    "Tend the Vein": _dao_eff(
        "luu_truyen",
        "+10% health regeneration.",
        [{"id": "eff:Tend the Vein", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Enduring Spirit Seal": _dao_eff(
        "luu_truyen",
        "Gain +20% soul resistance and +15% status resistance; whenever you cleanse a debuff, gain 1 Legacy stack.",
        [
            {"id": "eff:Enduring Spirit Seal mod", "on": "always",
             "do": [{"mod": {"soul_res": 20, "status_resist": 15}}]},
            {"id": "eff:Enduring Spirit Seal cln", "on": "cleansed",
             "do": [{"counter": {"id": "luu_truyen_leg_stk", "add": 1}}]},
        ],
        counters=[{"id": "luu_truyen_leg_stk", "cap": 6, "growing": True}],
    ),
    "Guard the Spirit": _dao_eff(
        "luu_truyen",
        "+10% soul resistance.",
        [{"id": "eff:Guard the Spirit", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Steady Fate": _world_eff(
        "luu_truyen",
        "+10% tribulation breakthrough bonus.",
        "tribulation",
    ),
    "Seal of Ten Thousand Ages": _dao_eff(
        "luu_truyen",
        "Every 5 s, cleanse 1 debuff and grant a 5% max health shield for 4 s.",
        [{"id": "eff:Seal of Ten Thousand Ages", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"shield": {"share": 0.05, "for": 4}}]}],
    ),
    "Clear the Dust": _dao_eff(
        "luu_truyen",
        "+10% status resistance.",
        [{"id": "eff:Clear the Dust", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Lasting Renown": _world_eff(
        "luu_truyen",
        "+8% mission income in world affairs.",
        "missions",
    ),
    "Fragrance Enduring Ten Thousand Ages": _dao_eff(
        "luu_truyen",
        "Your buffs gain +80% cleanse resistance and +25% stack duration; -10% basic attack speed.",
        [{"id": "eff:Fragrance Enduring Ten Thousand Ages", "on": "always",
          "do": [{"mod": {"cleanse_resist": 80, "stack_dur": 25, "basic_speed": -10}}]}],
    ),
    "Imperishable Lineage Seal": _dao_eff(
        "luu_truyen",
        "On fight start, gain a 15% max health shield that never decays and +20% all resistances; -12% evade.",
        [
            {"id": "eff:Imperishable Lineage Seal start", "on": "fight_start",
             "do": [{"shield": {"share": 0.15, "for": 60}}]},
            {"id": "eff:Imperishable Lineage Seal mod", "on": "always",
             "do": [{"mod": {"shield_no_wear": True, "resist": 20, "evade": -12}}]},
        ],
    ),
    "Everlasting Flame of Posterity": _dao_eff(
        "luu_truyen",
        "Once per fight, refuse defeat, heal 22% max health, and gain 4 Legacy stacks; -20% crit damage.",
        [
            {"id": "eff:Everlasting Flame of Posterity ref", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"heal_share": 0.22}},
                    {"counter": {"id": "luu_truyen_leg_stk", "add": 4}}]},
            {"id": "eff:Everlasting Flame of Posterity pen", "on": "always",
             "do": [{"mod": {"crit_mult": -20}}]},
        ],
        counters=[{"id": "luu_truyen_leg_stk", "cap": 6, "growing": True}],
    ),

    # === 205. thien_co ===
    "Astrolabe Reckoning": _dao_eff(
        "thien_co",
        "Every 4 s, gain 1 Foresight stack (cap 5); each stack grants +5% accuracy and +3% crit chance.",
        [
            {"id": "eff:Astrolabe Reckoning pulse", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"counter": {"id": "thien_co_fore_stk", "add": 1}}]},
            {"id": "eff:Astrolabe Reckoning mod", "on": "always",
             "scale": {"read": "own.counter.thien_co_fore_stk", "per": 1, "cap": 5},
             "do": [{"mod": {"acc": 5, "crit": 3}}]},
        ],
        counters=[{"id": "thien_co_fore_stk", "cap": 5, "growing": True}],
    ),
    "Read the Angle": _dao_eff(
        "thien_co",
        "+10% accuracy.",
        [{"id": "eff:Read the Angle", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Starry Eye": _dao_eff(
        "thien_co",
        "+4% crit chance.",
        [{"id": "eff:Starry Eye", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Foreseen Art Counter": _dao_eff(
        "thien_co",
        "Whenever the foe fires an art, gain +20% evade for 2.5 s and apply 1 Slowed Time stack to them (once per 3 s).",
        [{"id": "eff:Foreseen Art Counter", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"evade": 20, "for": 2.5}},
                 {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]}],
    ),
    "Anticipate": _dao_eff(
        "thien_co",
        "+6% evade.",
        [{"id": "eff:Anticipate", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Read the Pulse": _world_eff(
        "thien_co",
        "+10% fortuitous encounter chance.",
        "world_events",
    ),
    "Astral Pivot Shift": _dao_eff(
        "thien_co",
        "On fight start and every 8 s, gain +18% art speed and +15% resistance penetration for 3 s.",
        [
            {"id": "eff:Astral Pivot Shift start", "on": "fight_start",
             "do": [{"mod": {"art_speed": 18, "pen": 15, "for": 3}}]},
            {"id": "eff:Astral Pivot Shift pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"mod": {"art_speed": 18, "pen": 15, "for": 3}}]},
        ],
    ),
    "Shift Axis": _dao_eff(
        "thien_co",
        "+8% art speed.",
        [{"id": "eff:Shift Axis", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Spot the Pivot": _world_eff(
        "thien_co",
        "+10% formation power.",
        "formation_prep",
    ),
    "Clockwork Lock": _dao_eff(
        "thien_co",
        "Gain +25% timer resistance; your crits apply 1 Slowed Time stack to the foe for 3 s (once per 2.5 s).",
        [
            {"id": "eff:Clockwork Lock res", "on": "always", "do": [{"mod": {"timer_resist": 25}}]},
            {"id": "eff:Clockwork Lock crit", "on": "crit", "limit": {"cooldown": 2.5},
             "do": [{"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Steady Pendulum": _dao_eff(
        "thien_co",
        "+12% timer resistance.",
        [{"id": "eff:Steady Pendulum", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Lag the Dial": _dao_eff(
        "thien_co",
        "Your hits apply 1 Snared stack for 2 s (once per 3 s).",
        [{"id": "eff:Lag the Dial", "on": "hit_landed", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 2}}]}],
    ),
    "Astral Cipher Strike": _dao_eff(
        "thien_co",
        "At 5 Foresight stacks, your next hit consumes them to deal +30% more damage and apply Exposed for 3 s.",
        [{"id": "eff:Astral Cipher Strike", "on": "hit_landed",
          "if": [{"read": "own.counter.thien_co_fore_stk", "op": ">=", "value": 5}],
          "do": [{"counter": {"id": "thien_co_fore_stk", "set": 0}},
                 {"mod": {"dmg_more": 30, "for": 1}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
        counters=[{"id": "thien_co_fore_stk", "cap": 5, "growing": True}],
    ),
    "Starlight": _dao_eff(
        "thien_co",
        "+8% armor penetration.",
        [{"id": "eff:Starlight", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "Astral Edge": _dao_eff(
        "thien_co",
        "+10% crit damage.",
        [{"id": "eff:Astral Edge", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Heaven's Secret Unspoken": _dao_eff(
        "thien_co",
        "When the foe fires an art, push their timer back and gain +25% evade for 3 s (once per 4 s).",
        [{"id": "eff:Heaven's Secret Unspoken", "on": "foe_art_fired", "limit": {"cooldown": 4.0},
          "do": [{"timer": {"target": "foe", "add": -0.5}},
                 {"mod": {"evade": 25, "for": 3}}]}],
    ),
    "Shifting the Astral Dipper": _dao_eff(
        "thien_co",
        "Immune to delay effects; every 10 s stop the foe's clock for 1.2 s.",
        [
            {"id": "eff:Shifting the Astral Dipper imm", "on": "always",
             "do": [{"mod": {"delay_immune": True}}]},
            {"id": "eff:Shifting the Astral Dipper stop", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"stop_clock": {"target": "foe", "for": 1.2}}]},
        ],
    ),
    "Stealing Heaven's Clock": _dao_eff(
        "thien_co",
        "Every 6th hit is a guaranteed crit with +25% bypass against wards; -20% health regeneration.",
        [
            {"id": "eff:Stealing Heaven's Clock mod", "on": "always",
             "do": [{"mod": {"counted_crit": 6, "bypass": 25, "hregen": -20}}]},
        ],
    ),

    # === 206. huyen_mon ===
    "Opening-Gate Haste": _dao_eff(
        "huyen_mon",
        "On fight start, gain +35% opening haste and +15% art speed for 5 s.",
        [{"id": "eff:Opening-Gate Haste", "on": "fight_start",
          "do": [{"mod": {"opening_haste": 35, "art_speed": 15, "for": 5}}]}],
    ),
    "First Stride": _dao_eff(
        "huyen_mon",
        "+10% art speed.",
        [{"id": "eff:First Stride", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Shadow-Step Cadence": _dao_eff(
        "huyen_mon",
        "+8% basic speed.",
        [{"id": "eff:Shadow-Step Cadence", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Arcane Gate Blink": _dao_eff(
        "huyen_mon",
        "When you evade an attack, become Veiled for 2 s and gain +15% art speed for 3 s (once per 3 s).",
        [{"id": "eff:Arcane Gate Blink", "on": "evaded", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2}},
                 {"mod": {"art_speed": 15, "for": 3}}]}],
    ),
    "Flicker": _dao_eff(
        "huyen_mon",
        "+6% evade.",
        [{"id": "eff:Flicker", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Dim Silhouette": _world_eff(
        "huyen_mon",
        "+10% stealth in world travel.",
        "travel",
    ),
    "Gatekeeper's Barrier": _dao_eff(
        "huyen_mon",
        "Every time you fire an art, gain a 5% max health ward shield for 3 s (once per 3 s).",
        [{"id": "eff:Gatekeeper's Barrier", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share": 0.05, "for": 3}}]}],
    ),
    "Gate Cloak": _dao_eff(
        "huyen_mon",
        "+10% ward efficiency.",
        [{"id": "eff:Gate Cloak", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Hold the Sill": _dao_eff(
        "huyen_mon",
        "+12% cast ward duration.",
        [{"id": "eff:Hold the Sill", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Veil-Crossing Step": _dao_eff(
        "huyen_mon",
        "Every 7 s, gain 1.2 s of Untargetable and cleanse 1 debuff.",
        [{"id": "eff:Veil-Crossing Step", "on": "pulse", "limit": {"cooldown": 7.0},
          "do": [{"mod": {"untargetable": True, "for": 1.2}},
                 {"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]}],
    ),
    "Gate Escape": _dao_eff(
        "huyen_mon",
        "+12% escape chance.",
        [{"id": "eff:Gate Escape", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Veiled Byway": _world_eff(
        "huyen_mon",
        "+10% travel speed on the world map.",
        "travel",
    ),
    "Hundred-Gate Mirage": _dao_eff(
        "huyen_mon",
        "On fight start and every 9 s, summon a mirage decoy to absorb incoming strikes.",
        [
            {"id": "eff:Hundred-Gate Mirage start", "on": "fight_start",
             "do": [{"decoy": {"hp_share": 0.08, "for": 5}}]},
            {"id": "eff:Hundred-Gate Mirage pulse", "on": "pulse", "limit": {"cooldown": 9.0},
             "do": [{"decoy": {"hp_share": 0.08, "for": 5}}]},
        ],
    ),
    "Gate Mirage": _dao_eff(
        "huyen_mon",
        "When your decoy is struck, gain +12% evade for 3 s.",
        [{"id": "eff:Gate Mirage", "on": "decoy_struck",
          "do": [{"mod": {"evade": 12, "for": 3}}]}],
    ),
    "Lost Trail": _dao_eff(
        "huyen_mon",
        "+10% cast ward duration.",
        [{"id": "eff:Lost Trail", "on": "always", "do": [{"mod": {"cast_ward_dur": 10}}]}],
    ),
    "One Step Through the Arcane Gate": _dao_eff(
        "huyen_mon",
        "Gain +70% opening haste and -50% art linh lực cost for the first 5 s of combat.",
        [{"id": "eff:One Step Through the Arcane Gate", "on": "fight_start",
          "do": [{"mod": {"opening_haste": 70, "cost_red": 0.50, "for": 5}}]}],
    ),
    "Unbreachable Gate Threshold": _dao_eff(
        "huyen_mon",
        "While you have a ward shield, gain +20% evade and +15% all resistances; -12% basic speed.",
        [
            {"id": "eff:Unbreachable Gate Threshold mod", "on": "always",
             "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
             "do": [{"mod": {"evade": 20, "resist": 15}}]},
            {"id": "eff:Unbreachable Gate Threshold pen", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),
    "Ten-Thousand-Realm Blink": _dao_eff(
        "huyen_mon",
        "Every time you evade, unleash a free arcane gate bolt (c_trig 0.45, once per 1.5 s).",
        [{"id": "eff:Ten-Thousand-Realm Blink", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["arts"]}}]}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "doan_tuyet": {
        "name": "Đoạn Tuyệt Đạo",
        "title": "Tuyệt Cảnh Phản Sinh",
        "gloss": "Đạo của Tuyệt Cảnh",
        "summary": "Lật ngược thế cờ ở ngưỡng sinh lực nguy kịch, từ chối gục ngã và hóa giải tử địa thành sát lực bùng nổ.",
    },
    "lien_hoan": {
        "name": "Liên Hoàn Đạo",
        "title": "Liên Chiêu Bất Tuyệt",
        "gloss": "Đạo của Liên Chiêu",
        "summary": "Tung pháp quyết liên hoàn không ngắt quãng, tích đà tăng tốc nhịp đánh và luân chuyển linh lực mượt mà.",
    },
    "tich_luy": {
        "name": "Tích Lũy Đạo",
        "title": "Hậu Tích Bạc Phát",
        "gloss": "Đạo của Tích Trữ",
        "summary": "Tích trữ hồi phục dư thừa và uy lực qua từng nhịp để tung ra đòn quyết định đầy uy thế.",
    },
    "chuyen_hoa": {
        "name": "Chuyển Hóa Đạo",
        "title": "Ngũ Khí Tương Sinh",
        "gloss": "Đạo của Chuyển Hóa",
        "summary": "Luân chuyển tầng tăng cường và bất lợi theo vòng tương sinh ngũ hành, biến nguyên khí địch thành lực của mình.",
    },
    "song_hanh": {
        "name": "Song Hành Đạo",
        "title": "Song Ảnh Đồng Hành",
        "gloss": "Đạo của Song Hành",
        "summary": "Tu sĩ và linh thú phối hợp nhịp nhàng, luân phiên hô ứng và che chở lẫn nhau giữa trận tiền.",
    },
    "luu_truyen": {
        "name": "Lưu Truyền Đạo",
        "title": "Vạn Cổ Lưu Phương",
        "gloss": "Đạo của Truyền Thừa",
        "summary": "Ấn ký trường tồn qua muôn kiếp và thiên kiếp, giữ vững tầng tăng cường và khí mạch bất hủ.",
    },
    "thien_co": {
        "name": "Thiên Cơ Đạo",
        "title": "Thiên Cơ Tinh Toán",
        "gloss": "Đạo của Thiên Cơ",
        "summary": "Tiên đoán thời điểm địch thi triển, thao túng nhịp thời gian và tung đòn chuẩn xác tựa tinh bàn.",
    },
    "huyen_mon": {
        "name": "Huyền Môn Đạo",
        "title": "Huyền Môn Độn Ảnh",
        "gloss": "Đạo của Huyền Môn",
        "summary": "Cánh cổng huyền bí ban tốc độ khai cuộc chớp nhoáng, bước ảnh ẩn thân và hộ tráo giữ cửa.",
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
    # doan_tuyet
    "Brink-of-Ruin Surge": {"name": "Tuyệt Cảnh Cuồng Lan", "summary": "Khi sinh lực dưới 35%, gây thêm 28% sát thương và tăng 15% xác suất bạo kích."},
    "Cornered Fang": {"name": "Áp Sát Tử Địa", "summary": "Tăng 12% sát thương khi sinh lực dưới 50%."},
    "Burn the Bridges": {"name": "Đoạn Hậu Lộ", "summary": "Tăng 8% sát thương bạo kích."},
    "Death-Ground Counter": {"name": "Tử Địa Phản Đòn", "summary": "Khi chịu đòn lúc sinh lực dưới 40%, tung đòn phản kích miễn phí và tăng 20% né tránh trong 3 giây (tối đa mỗi 5 giây)."},
    "Fierce Rebound": {"name": "Quật Cường", "summary": "Khi chịu đòn lúc sinh lực dưới 45%, tăng 8% bạo kích trong 3 giây (tối đa mỗi 3 giây)."},
    "Hawk Eye": {"name": "Mắt Sắc", "summary": "Tăng 8% độ chính xác."},
    "Unyielding Battle Spirit": {"name": "Bất Khuất Chiến Hồn", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 15% sinh lực tối đa và nhận hộ thuẫn 10% sinh lực tối đa trong 4 giây."},
    "Iron Grit": {"name": "Cứng Cỏi", "summary": "Giảm 10% sát thương nhận vào khi sinh lực dưới 40%."},
    "Steady Mind": {"name": "Định Tâm", "summary": "Tăng 10% kháng tâm ma."},
    "Blood-Burn Gamble": {"name": "Nhiên Huyết Đoạt Thắng", "summary": "Khi thi triển pháp quyết lúc trên 25% sinh lực, đốt 4% sinh lực hiện tại để tăng 24% sát thương cho chiêu đó."},
    "Blood Might": {"name": "Huyết Lực", "summary": "Tăng 8% xuyên giáp khi sinh lực dưới 50%."},
    "Daring Heart": {"name": "Liều Thân", "summary": "Tăng 10% kháng trạng thái."},
    "Abyssal Revival": {"name": "Hoàn Hồn Tái Khởi", "summary": "Khi từ chối gục ngã hoặc xuống dưới 20% sinh lực, tăng 25% hồi phục nhận vào và 15% hút sinh lực trong 5 giây (tối đa mỗi 12 giây)."},
    "Vital Siphon": {"name": "Hút Huyết", "summary": "Đòn bạo kích khi dưới 40% sinh lực hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Survivor's Instinct": {"name": "Sống Sót", "summary": "Tăng 12% xác suất thoát thân khi sinh lực dưới 35%."},
    "Desperate Ground Reversal": {"name": "Tuyệt Địa Phản Sát", "summary": "Dưới 30% sinh lực, mọi đòn đánh đều bạo kích và gây thêm 35% sát thương; hồi phục khi trên 50% sinh lực giảm một nửa."},
    "Undying Extremity": {"name": "Bất Tử Tuyệt Ý", "summary": "Khi từ chối gục ngã, ẩn thân không thể bị nhắm mục tiêu trong 1,5 giây và tăng 40% tốc độ pháp quyết trong 4 giây."},
    "Soul-Burn Shatters Heaven": {"name": "Nhiên Mệnh Phá Thiên", "summary": "Mọi pháp quyết đốt 6% sinh lực hiện tại để tăng 30% sát thương; vô hiệu hóa hồi phục sinh lực tự nhiên."},
    # lien_hoan
    "Endless Art Chain": {"name": "Liên Hoàn Bất Đoạn", "summary": "Mỗi pháp quyết thi triển tăng 7% tốc độ pháp quyết (tối đa 4 tầng)."},
    "Swift Hand": {"name": "Nhanh Tay", "summary": "Tăng 8% tốc độ pháp quyết."},
    "Tail-to-Tip": {"name": "Mũi Nối Đuôi", "summary": "Đòn đánh thường trúng đích tăng 6% tốc độ pháp quyết trong 2 giây."},
    "Unstoppable Momentum": {"name": "Thế Như Chẻ Tre", "summary": "Mỗi pháp quyết thứ 3 gây thêm 25% sát thương và tung thêm một đòn nối miễn phí."},
    "Follow-Through": {"name": "Đòn Nối", "summary": "Tăng 10% hệ số đòn đánh thường."},
    "Locked Rhythm": {"name": "Nhắm Chuẩn", "summary": "Tăng 10% độ chính xác."},
    "Circular Qi Flow": {"name": "Khí Tức Tương Liên", "summary": "Thi triển pháp quyết hồi 2% linh lực tối đa và tăng 10% hồi linh lực trong 4 giây."},
    "Light Cast": {"name": "Nhẹ Linh Lực", "summary": "Giảm 8% tiêu hao linh lực của pháp quyết."},
    "Quick Breath": {"name": "Tụ Khí Nhanh", "summary": "Tăng 8% linh lực nhận được khi bạo kích."},
    "Echoing Art Cadence": {"name": "Trùng Điệp Liên Ảnh", "summary": "Khi bạo kích, tăng 12% tốc độ đánh thường và 10% bạo kích trong 3 giây."},
    "Beat Skip": {"name": "Vượt Nhịp", "summary": "Tăng 5% xác suất bạo kích."},
    "Drilled Sequences": {"name": "Luyện Chiêu Thuần Thục", "summary": "Tăng 10% tốc độ lĩnh hội công pháp."},
    "Gapless Flow": {"name": "Vô Gián Chi Thế", "summary": "Miễn nhiễm hiệu ứng trễ nhịp; mỗi 5 pháp quyết sẽ thanh tẩy 1 trạng thái bất lợi."},
    "Steady Cadence": {"name": "Chống Ngắt Nhịp", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Lead the Flow": {"name": "Dẫn Khí", "summary": "Tăng 8% hồi phục linh lực."},
    "Nine-Turn Unbroken Chain": {"name": "Cửu Chuyển Liên Hoàn", "summary": "Tích tối đa 9 tầng liên chiêu; đủ 9 tầng giúp pháp quyết kế tiếp gây thêm 45% sát thương."},
    "Momentum Pursuing Strike": {"name": "Thừa Thắng Truy Kích", "summary": "Mỗi pháp quyết kích hoạt một đòn đánh thường miễn phí (tối đa mỗi 1,2 giây); giảm 12% né tránh."},
    "Gapless Eternal Chain": {"name": "Vô Khích Chi Liên", "summary": "Hồi chiêu pháp quyết khớp nhịp và miễn nhiễm hoàn toàn hiệu ứng làm chậm nhịp."},
    # tich_luy
    "Gathering Sea": {"name": "Tích Khí Thành Hải", "summary": "Mỗi 2 giây tích 1 tầng Tích Tụ (tối đa 8), mỗi tầng tăng 2% hồi sinh lực và 2% hồi linh lực."},
    "Lingering Mend": {"name": "Dư Âm Hồi Phục", "summary": "Tăng 10% hồi phục sinh lực."},
    "Stored Qi": {"name": "Tích Linh", "summary": "Tăng 10% hồi phục linh lực."},
    "Coiled Reservoir": {"name": "Hàm Súc Đãi Phát", "summary": "Mỗi 3 giây tích 8% sát thương cho pháp quyết kế tiếp (tối đa 4 tầng)."},
    "Hold the Stance": {"name": "Trữ Thế", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Deep Vessel": {"name": "Dung Nạp", "summary": "Tăng 10% hồi phục linh lực."},
    "Overflowing Ward": {"name": "Dư Dược Hóa Thuẫn", "summary": "Khi hồi máu vượt mức tối đa, nhận hộ thuẫn 4% sinh lực tối đa trong 4 giây (tối đa mỗi 2 giây)."},
    "Layered Guard": {"name": "Tích Hộ", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Quiet Poise": {"name": "Trầm Tĩnh", "summary": "Giảm 8% sát thương nhận vào."},
    "Decisive Release": {"name": "Hậu Tích Nhất Kích", "summary": "Khi đủ 8 tầng Tích Tụ, pháp quyết kế tiếp tiêu hao toàn bộ để gây thêm 32% sát thương và hồi 6% sinh lực tối đa."},
    "Clean Release": {"name": "Thông Suốt", "summary": "Tăng 10% hiệu quả hồi phục."},
    "With the Current": {"name": "Thuận Dòng", "summary": "Tăng 10% hiệu quả đan dược khi chuẩn bị chiến đấu."},
    "Stillness Banks Origin": {"name": "Tĩnh Tọa Tích Nguyên", "summary": "Khi sinh lực trên 75%, tăng 25% hồi phục sinh lực và 15% mọi kháng tính."},
    "Restful Pulse": {"name": "An Dưỡng", "summary": "Tăng 12% lượng hồi phục sinh lực."},
    "Patient Study": {"name": "Tích Lũy Tu Vi", "summary": "Tăng 8% tốc độ tu luyện khi bế quan."},
    "Hundred Streams Return to Sea": {"name": "Bách Xuyên Quy Hải", "summary": "Hồi phục tràn hóa hộ thuẫn 6% sinh lực tối đa và hộ thuẫn không suy giảm; giảm 12% tốc độ pháp quyết."},
    "Deeply Stored, Swiftly Released": {"name": "Hậu Tích Bạc Phát", "summary": "Mỗi 10 giây tích 15% sát thương trong 4 giây; giảm 15% hệ số đánh thường."},
    "Endless Treasure Vessel": {"name": "Vô Tận Bảo Bình", "summary": "Khi có từ 6 tầng Tích Tụ trở lên, tăng 20% mọi kháng tính và 20% hồi phục; giảm 10% né tránh."},
    # chuyen_hoa
    "Five-Phase Generation": {"name": "Ngũ Hành Luân Chuyển", "summary": "Mỗi khi nhận tầng tăng cường nguyên tố, nhận thêm 1 tầng Hỏa (tối đa mỗi 2,5 giây)."},
    "Elemental Echo": {"name": "Cộng Hưởng Ngũ Hành", "summary": "Tăng 10% sát thương gây ra."},
    "Deep Stack": {"name": "Tầng Khí Sâu", "summary": "Tăng 10% uy lực các tầng hiệu ứng."},
    "Least-Resisted Shift": {"name": "Chuyển Khí Xuyên Hư", "summary": "Đòn đánh tự chuyển sang nguyên tố địch kháng kém nhất và tăng 12% xuyên kháng."},
    "Find the Crack": {"name": "Tìm Kẽ Hở", "summary": "Tăng 8% xuyên kháng."},
    "Fluid Essence": {"name": "Linh Hoạt", "summary": "Tăng 8% sát thương gây ra."},
    "Turn Foe's Element": {"name": "Hóa Địch Vi Kỷ", "summary": "Mỗi 5 giây thanh tẩy 1 trạng thái bất lợi và nhận 1 tầng Thủy."},
    "Absorb Residue": {"name": "Hấp Thu", "summary": "Tăng 10% mọi kháng tính."},
    "Prolonged Phase": {"name": "Kéo Dài", "summary": "Tăng 10% thời gian duy trì tầng hiệu ứng."},
    "Refine Flux to Power": {"name": "Luyện Hư Hóa Thực", "summary": "Mỗi 4 giây thanh tẩy 1 trạng thái bất lợi để nhận 1 tầng Mộc và tăng 15% sát thương trong 3 giây."},
    "Steady Crucible": {"name": "Lò Đan Thuận", "summary": "Tăng 10% tỉ lệ thành công luyện đan."},
    "Seed the Flame": {"name": "Ươm Mầm", "summary": "Tăng 10% thời gian duy trì trạng thái."},
    "Five-Phase Coalescence": {"name": "Ngũ Khí Ngưng Thân", "summary": "Mỗi 6 giây nhận 1 tầng Thổ và tăng 12% mọi kháng tính trong 4 giây."},
    "Enduring Phase": {"name": "Bền Tầng", "summary": "Tăng 12% thời gian duy trì tầng hiệu ứng."},
    "Anchor Stack": {"name": "Kháng Tước", "summary": "Tăng 15% kháng tước bỏ tầng tăng cường."},
    "Five-Qi Generating Seal": {"name": "Ngũ Khí Tương Sinh Ấn", "summary": "Mỗi tầng tăng cường nhận được tăng 6% sát thương (tối đa 5 tầng) và kéo dài thời gian tầng thêm 25%."},
    "Ten-Thousand Arts Return to Origin": {"name": "Vạn Pháp Quy Nguyên Chuyển", "summary": "Chuyển toàn bộ đòn đánh sang hệ địch yếu nhất và tăng 20% xuyên kháng; giảm 10% kháng tính bản thân."},
    "Reversing the Elemental Tide": {"name": "Nghịch Chuyển Âm Dương", "summary": "Khi chịu trạng thái bất lợi, tước 1 tầng tăng cường của địch và nhận 1 tầng Kim (tối đa mỗi 2 giây)."},
    # song_hanh
    "Synchronized Stride": {"name": "Song Hành Đồng Bộ", "summary": "Khi thi triển pháp quyết, linh thú tăng 20% tốc độ và 15% uy lực trong 4 giây."},
    "Even Step": {"name": "Bước Đều", "summary": "Tăng 10% tốc độ linh thú."},
    "Shoulder to Shoulder": {"name": "Sánh Vai", "summary": "Tăng 10% uy lực linh thú."},
    "Call and Echo": {"name": "Nhất Xướng Nhất Họa", "summary": "Mỗi 3 đòn đánh giúp linh thú tăng 15% uy lực; thi triển pháp quyết giúp bản thân tăng 12% sát thương trong 3 giây."},
    "Answer the Beat": {"name": "Đáp Nhịp", "summary": "Tăng 8% sát thương gây ra."},
    "Quick Accord": {"name": "Nhạy Ý", "summary": "Tăng 10% tỉ lệ thu phục linh thú."},
    "Mutual Shelter": {"name": "Tương Y Vi Mệnh", "summary": "Khi chịu đòn, nhận hộ thuẫn 4% sinh lực tối đa (tối đa mỗi 4 giây) và tăng 15% uy lực linh thú trong 3 giây."},
    "Hardy Companion": {"name": "Thân Thú Bền", "summary": "Tăng 12% uy lực linh thú."},
    "Yield the Step": {"name": "Lùi Bước Nhường Nhau", "summary": "Tăng 6% né tránh."},
    "Twin-Blade Convergence": {"name": "Song Đao Hợp Bích", "summary": "Đầu trận và mỗi 6 giây, tung đòn hợp kích miễn phí và gây 1 tầng Phơi Bày."},
    "Set the Flank": {"name": "Mở Thế", "summary": "Đòn bạo kích gây 1 tầng Mất Thế trong 3 giây (tối đa mỗi 3 giây)."},
    "United Force": {"name": "Đồng Tâm Hiệp Lực", "summary": "Tăng 10% uy lực linh thú."},
    "Heart-Linked Vitality": {"name": "Tâm Ý Tương Thông", "summary": "Mỗi 5 giây hồi 2,5% sinh lực tối đa và tăng 10% tốc độ linh thú trong 4 giây."},
    "Sympathy": {"name": "Cảm Ứng", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Lucky Encounter": {"name": "Duyên Lành", "summary": "Tăng 8% cơ duyên gặp kỳ ngộ."},
    "Twin Shadows, One Strike": {"name": "Song Ảnh Đồng Quy", "summary": "Mỗi pháp quyết kích hoạt một đòn hợp kích miễn phí từ linh thú (tối đa mỗi 1,5 giây)."},
    "One Call, Immediate Echo": {"name": "Nhất Hô Bách Ứng", "summary": "Tăng 35% tốc độ và uy lực linh thú, đòn đánh tích 4% sát thương (tối đa 6 tầng); giảm 10% tốc độ pháp quyết."},
    "Walking Life and Death Together": {"name": "Sinh Tử Song Hành", "summary": "Mỗi trận một lần, linh thú hộ chủ giúp từ chối gục ngã với 18% sinh lực và hộ thuẫn 15% trong 5 giây; giảm 15% hiệu quả hộ tráo."},
    # luu_truyen
    "Precept of the Ancients": {"name": "Tiên Hiền Di Huấn", "summary": "Đầu trận nhận 2 tầng Truyền Thừa (tối đa 6), mỗi tầng tăng 3% mọi kháng tính và 3% kháng thần hồn."},
    "Carved in Bone": {"name": "Khắc Cốt", "summary": "Tăng 10% kháng tước bỏ tầng tăng cường."},
    "Inherit the Will": {"name": "Thừa Chí", "summary": "Tăng 8% kháng tâm ma."},
    "Imperishable Bronze Seal": {"name": "Kim Thạch Bất Hủ", "summary": "Tầng tăng cường duy trì lâu hơn 30% và hộ thuẫn không bị suy giảm theo thời gian."},
    "Keep the Seal": {"name": "Giữ Ấn", "summary": "Tăng 12% thời gian duy trì tầng hiệu ứng."},
    "Ancient Stone": {"name": "Đá Cổ", "summary": "Tăng 8% mọi kháng tính."},
    "Living Heritage": {"name": "Huyết Mạch Truyền Thừa", "summary": "Mỗi 6 giây nhận 1 tầng Truyền Thừa và hồi 3% sinh lực tối đa."},
    "Carry the Torch": {"name": "Nối Dòng", "summary": "Tăng 10% thọ nguyên."},
    "Tend the Vein": {"name": "Dưỡng Mạch", "summary": "Tăng 10% hồi phục sinh lực."},
    "Enduring Spirit Seal": {"name": "Thần Hồn Vĩnh Tồn", "summary": "Tăng 20% kháng thần hồn và 15% kháng trạng thái; mỗi khi thanh tẩy nhận 1 tầng Truyền Thừa."},
    "Guard the Spirit": {"name": "Thủ Hồn", "summary": "Tăng 10% kháng thần hồn."},
    "Steady Fate": {"name": "Vững Vận", "summary": "Tăng 10% lợi thế khi độ kiếp."},
    "Seal of Ten Thousand Ages": {"name": "Vạn Thế Kết Ấn", "summary": "Mỗi 5 giây thanh tẩy 1 trạng thái bất lợi và nhận hộ thuẫn 5% sinh lực tối đa trong 4 giây."},
    "Clear the Dust": {"name": "Tẩy Trần Thế", "summary": "Tăng 10% kháng trạng thái."},
    "Lasting Renown": {"name": "Lưu Danh", "summary": "Tăng 8% thu nhập từ nhiệm vụ tông môn."},
    "Fragrance Enduring Ten Thousand Ages": {"name": "Vạn Cổ Lưu Phương", "summary": "Tăng 80% kháng tước tầng và 25% thời gian tầng; giảm 10% tốc độ đánh thường."},
    "Imperishable Lineage Seal": {"name": "Bất Diệt Truyền Thừa Ấn", "summary": "Đầu trận nhận hộ thuẫn 15% sinh lực tối đa không suy giảm và tăng 20% mọi kháng tính; giảm 12% né tránh."},
    "Everlasting Flame of Posterity": {"name": "Hậu Thế Trường Tồn", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 22% sinh lực và nhận 4 tầng Truyền Thừa; giảm 20% sát thương bạo kích."},
    # thien_co
    "Astrolabe Reckoning": {"name": "Tinh Bàn Suy Diễn", "summary": "Mỗi 4 giây nhận 1 tầng Tiên Tri (tối đa 5), mỗi tầng tăng 5% chính xác và 3% bạo kích."},
    "Read the Angle": {"name": "Đọc Thế", "summary": "Tăng 10% độ chính xác."},
    "Starry Eye": {"name": "Thiên Nhãn", "summary": "Tăng 4% xác suất bạo kích."},
    "Foreseen Art Counter": {"name": "Tiên Tri Chiêu Thức", "summary": "Khi địch thi triển pháp quyết, tăng 20% né tránh trong 2,5 giây và gây 1 tầng Chậm Thời Gian (tối đa mỗi 3 giây)."},
    "Anticipate": {"name": "Lường Trước", "summary": "Tăng 6% né tránh."},
    "Read the Pulse": {"name": "Đọc Mệnh", "summary": "Tăng 10% cơ duyên gặp kỳ ngộ."},
    "Astral Pivot Shift": {"name": "Kỳ Môn Độn Giáp", "summary": "Đầu trận và mỗi 8 giây, tăng 18% tốc độ pháp quyết và 15% xuyên kháng trong 3 giây."},
    "Shift Axis": {"name": "Xoay Trục", "summary": "Tăng 8% tốc độ pháp quyết."},
    "Spot the Pivot": {"name": "Tìm Mắt Trận", "summary": "Tăng 10% uy lực trận pháp."},
    "Clockwork Lock": {"name": "Định Thời Khóa Nhịp", "summary": "Tăng 25% kháng khống chế thời gian; đòn bạo kích gây 1 tầng Chậm Thời Gian (tối đa mỗi 2,5 giây)."},
    "Steady Pendulum": {"name": "Bền Nhịp", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Lag the Dial": {"name": "Chậm Địch", "summary": "Đòn đánh gây 1 tầng Trói Chân trong 2 giây (tối đa mỗi 3 giây)."},
    "Astral Cipher Strike": {"name": "Thiên Cơ Nhất Điểm", "summary": "Đủ 5 tầng Tiên Tri giúp đòn kế tiếp gây thêm 30% sát thương và 1 tầng Phơi Bày."},
    "Starlight": {"name": "Tinh Quang", "summary": "Tăng 8% xuyên giáp."},
    "Astral Edge": {"name": "Thiên Sát", "summary": "Tăng 10% sát thương bạo kích."},
    "Heaven's Secret Unspoken": {"name": "Thiên Cơ Bất Khả Lậu", "summary": "Khi địch tung pháp quyết, đẩy lùi thanh thời gian của chúng và tăng 25% né tránh trong 3 giây (tối đa mỗi 4 giây)."},
    "Shifting the Astral Dipper": {"name": "Tinh Đẩu Chuyển Di", "summary": "Miễn nhiễm làm chậm nhịp; mỗi 10 giây ngưng đọng thời gian của địch trong 1,2 giây."},
    "Stealing Heaven's Clock": {"name": "Thâu Thiên Hoán Nhật", "summary": "Mỗi đòn đánh thứ 6 chắc chắn bạo kích và xuyên 25% hộ tráo; giảm 20% hồi phục sinh lực."},
    # huyen_mon
    "Opening-Gate Haste": {"name": "Khai Môn Tiên Phát", "summary": "Đầu trận tăng 35% tốc độ khai cuộc và 15% tốc độ pháp quyết trong 5 giây."},
    "First Stride": {"name": "Bước Đầu", "summary": "Tăng 10% tốc độ pháp quyết."},
    "Shadow-Step Cadence": {"name": "Nhanh Hơn Một Nhịp", "summary": "Tăng 8% tốc độ đánh thường."},
    "Arcane Gate Blink": {"name": "Huyền Môn Độn Ảnh", "summary": "Khi né tránh thành công, nhận trạng thái Ẩn Bóng trong 2 giây và tăng 15% tốc độ pháp quyết trong 3 giây (tối đa mỗi 3 giây)."},
    "Flicker": {"name": "Thoắt Ẩn", "summary": "Tăng 6% né tránh."},
    "Dim Silhouette": {"name": "Mờ Bóng", "summary": "Tăng 10% ẩn thân khi du hành."},
    "Gatekeeper's Barrier": {"name": "Huyền Môn Hộ Tráo", "summary": "Mỗi khi thi triển pháp quyết, nhận hộ thuẫn 5% sinh lực tối đa trong 3 giây (tối đa mỗi 3 giây)."},
    "Gate Cloak": {"name": "Áo Tráo", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Hold the Sill": {"name": "Giữ Cửa", "summary": "Tăng 12% thời gian duy trì hộ tráo."},
    "Veil-Crossing Step": {"name": "Xuyên Giới Vô Tung", "summary": "Mỗi 7 giây ẩn thân không thể bị nhắm mục tiêu trong 1,2 giây và thanh tẩy 1 trạng thái bất lợi."},
    "Gate Escape": {"name": "Độn Tẩu", "summary": "Tăng 12% xác suất thoát thân."},
    "Veiled Byway": {"name": "Mở Lối Tắt", "summary": "Tăng 10% tốc độ di chuyển trên bản đồ thế giới."},
    "Hundred-Gate Mirage": {"name": "Bách Môn Mê Trận", "summary": "Đầu trận và mỗi 9 giây, tạo một phân thân ảo ảnh hấp thụ đòn đánh."},
    "Gate Mirage": {"name": "Ảo Ảnh", "summary": "Khi phân thân chịu đòn, tăng 12% né tránh trong 3 giây."},
    "Lost Trail": {"name": "Mê Tung", "summary": "Tăng 10% thời gian duy trì hộ tráo."},
    "One Step Through the Arcane Gate": {"name": "Nhất Bộ Đăng Môn", "summary": "Tăng 70% tốc độ khai cuộc và giảm 50% tiêu hao linh lực pháp quyết trong 5 giây đầu trận."},
    "Unbreachable Gate Threshold": {"name": "Huyền Môn Bất Phá", "summary": "Khi đang có hộ thuẫn, tăng 20% né tránh và 15% mọi kháng tính; giảm 12% tốc độ đánh thường."},
    "Ten-Thousand-Realm Blink": {"name": "Vạn Giới Độn Ảnh", "summary": "Mỗi khi né tránh thành công, phóng ra tia năng lượng cổng huyền miễn phí (tối đa mỗi 1,5 giây)."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
