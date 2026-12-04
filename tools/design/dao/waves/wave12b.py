#!/usr/bin/env python3
"""Wave 12b modular Dao Way definitions (8 Open Ways: Rules, Docs 183-190).

Ways:
  183. cuc_canh   — Cực Cảnh Đạo (Way of the Extreme Limit) [rules]
  184. khai_khi   — Khai Khí Đạo (Way of Primal Breath) [rules]
  185. kinh_mach  — Kinh Mạch Đạo (Way of Meridian Architecture) [rules]
  186. ngu_tang   — Ngũ Tạng Đạo (Way of the Five Viscera) [rules]
  187. than_thong — Thần Thông Đạo (Way of Miraculous Arts) [rules]
  188. van_phap   — Vạn Pháp Đạo (Way of Myriad Methods) [rules]
  189. chan_gia   — Chân Giả Đạo (Way of Truth & Falsehood) [rules]
  190. thai_so    — Thái Sơ Đạo (Way of the First Origin) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave12b import SILHOUETTES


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
    # 183. Cực Cảnh Đạo — Way of the Extreme Limit (rules)
    # ------------------------------------------------------------------
    {
        "id": "cuc_canh",
        "name": "Cực Cảnh Đạo",
        "title": "Cực Hạn Bộc Phát",
        "gloss": "Way of the Extreme Limit",
        "summary": "High-heat overdrive trading thin defensive margin for explosive crit and damage windows.",
        "category": "rules",
        "accent": "#FF5A36",
        "req": {},
        "silhouette": "sil_cuc_canh",
        "road_name": "Cực Hạn Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Cực Cảnh (First Glimpse of the Extreme Limit)",
        "theme_stats": [
            "crit_chance_pct", "crit_damage_pct", "attack_pct", "art_speed_pct",
            "basic_speed_pct", "pierce_pct", "resist_pen_pct", "linh_luc_on_crit_pct",
        ],
        "facets": [
            {
                "id": "cuong_nhiet", "name": "Cuồng Nhiệt", "gloss": "Blazing Overdrive",
                "small_name": "Nhiệt Khí", "small": [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Sôi Huyết (Boiling Blood)", [("crit_chance_pct", [], 2.0)]),
                    ("Bùng Cháy (Combustion)", [("attack_pct", [], 2.5)]),
                    ("Hỏa Nhãn (Blazing Eye)", [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Thiêu Thân Nhập Cực (Limit-Break Overdrive)", "Limit-Break Overdrive", "major",
                             "Each art fired builds 1 Limit Heat stack (cap 6, +4% damage and +3% crit chance each) for 6 s."),
                "minors": [
                    eff("Mũi Nhọn Cực Điểm (Apex Edge)", "Apex Edge", "minor", "+8% crit chance."),
                    eff("Lửa Giận Bất Tắt (Unquenched Heat)", "Unquenched Heat", "minor", "+10% attack."),
                ],
            },
            {
                "id": "mong_manh", "name": "Mỏng Manh", "gloss": "Razor Margin",
                "small_name": "Hiểm Khí", "small": [("crit_damage_pct", [], 2.0), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Cận Tử (Brink of Ruin)", [("crit_damage_pct", [], 3.0)]),
                    ("Bước Trên Lưỡi Đao (Blade-Edge Step)", [("art_speed_pct", [], 2.5)]),
                    ("Bỏ Thủ Công Kích (Forsake Guard)", [("attack_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Tử Nhất Tuyến (Razor Margin Surge)", "Razor Margin Surge", "major",
                             "While below 55% health, gain +22% damage and +12% art speed."),
                "minors": [
                    eff("Thế Hiểm (Desperate Stance)", "Desperate Stance", "minor", "+15% crit damage while below 60% health."),
                    eff("Chí Mạng Đột Phá (Breakthrough Brink)", "Breakthrough Brink", "minor", "+8% breakthrough focus (world insight)."),
                ],
            },
            {
                "id": "cuc_han", "name": "Cực Hạn", "gloss": "Limit Shatter",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Xuyên Cực (Limit Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Phá Ngưỡng (Threshold Shatter)", [("resist_pen_pct", [], 2.5)]),
                    ("Bạo Phá (Crit Shatter)", [("crit_damage_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Phá Hạn Xuyên Giáp (Threshold Armor Shatter)", "Threshold Armor Shatter", "major",
                             "Your crits gain +15% armor penetration and +15% resistance penetration."),
                "minors": [
                    eff("Đánh Vào Kẽ Nứt (Strike the Fracture)", "Strike the Fracture", "minor", "+10% pierce."),
                    eff("Sức Nén Cực Đại (Compressed Force)", "Compressed Force", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "thien_hoa", "name": "Thiêu Hỏa", "gloss": "Scorched Pulse",
                "small_name": "Chước Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Nhịp Gấp (Rapid Pulse)", [("art_speed_pct", [], 2.5)]),
                    ("Liên Kích (Flurry Tempo)", [("basic_speed_pct", [], 2.5)]),
                    ("Thiêu Mạch (Scorched Conduit)", [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Nhiên Huyết Đổi Tốc (Blood-Fueled Overclock)", "Blood-Fueled Overclock", "major",
                             "When you fire an art, burn 2% current health to gain +18% art speed for 3 s (once per 3 s)."),
                "minors": [
                    eff("Tăng Nhịp (Quickened Pulse)", "Quickened Pulse", "minor", "+8% basic speed."),
                    eff("Hơi Nóng Tỏa Ra (Radiant Heat)", "Radiant Heat", "minor", "Your crits apply 1 Exposed stack for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "tuyet_canh", "name": "Tuyệt Cảnh", "gloss": "Apex Brink",
                "small_name": "Tuyệt Khí", "small": [("linh_luc_on_crit_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Hồi Hơi Bạo Kích (Crit Breath)", [("linh_luc_on_crit_pct", [], 3.0)]),
                    ("Chí Tuyệt (Apex Strike)", [("crit_damage_pct", [], 2.5)]),
                    ("Đoạt Mệnh (Vital Snatch)", [("crit_chance_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Cảnh Đoạt Hồn (Apex Brink Finisher)", "Apex Brink Finisher", "major",
                             "Hits against foes below 35% health deal +25% more damage and restore 2% max linh lực on crit (once per 1.5 s)."),
                "minors": [
                    eff("Hút Khí Bạo Kích (Siphon on Crit)", "Siphon on Crit", "minor", "+10% linh lực on crit."),
                    eff("Áp Đảo Tuyệt Đối (Overwhelming Edge)", "Overwhelming Edge", "minor", "+10% resistance penetration."),
                ],
            },
        ],
        "capstones": [
            cap("cuong_nhiet", "Cực Cảnh Bộc Phát (Overdrive Apex)", "Overdrive Apex", "keystone",
                "At 4+ Limit Heat stacks, gain +35% crit damage and +20% art speed.",
                "Max health is reduced by 15%."),
            cap("mong_manh", "Nhất Tuyến Sinh Tử (Thin-Line Ascension)", "Thin-Line Ascension", "keystone",
                "While below 45% health, gain +38% damage and +22% crit chance.",
                "Cannot gain body shields and healing taken is reduced by 20%."),
            cap("tuyet_canh", "Phá Hạn Nhất Kích (Limit-Break Verdict)", "Limit-Break Verdict", "keystone",
                "Every 4th crit is a guaranteed crit dealing +30% more damage.",
                "Take +15% more damage while above 75% linh lực."),
        ],
    },

    # ------------------------------------------------------------------
    # 184. Khai Khí Đạo — Way of Primal Breath (rules)
    # ------------------------------------------------------------------
    {
        "id": "khai_khi",
        "name": "Khai Khí Đạo",
        "title": "Khí Hải Sinh Sinh",
        "gloss": "Way of Primal Breath",
        "summary": "Boundless linh lực reserves, breathing back spent qi after every burst.",
        "category": "rules",
        "accent": "#5CE6B8",
        "req": {},
        "silhouette": "sil_khai_khi",
        "road_name": "Khai Khí Lộ",
        "road_spec": [("linh_luc_pct", [], 2.5)],
        "start_name": "Ngộ Khai Khí (First Glimpse of Primal Breath)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct", "art_cost_pct",
            "linh_luc_on_crit_pct", "art_speed_pct", "attack_pct", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "hai_khi", "name": "Hải Khí", "gloss": "Sea of Qi",
                "small_name": "Hải Khí", "small": [("linh_luc_pct", [], 2.0), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Biển Rộng (Vast Reservoir)", [("linh_luc_pct", [], 3.0)]),
                    ("Sóng Trào (Tidal Surge)", [("attack_pct", [], 2.5)]),
                    ("Khí Sung (Full Vessel)", [("linh_luc_pct", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Khí Hải Áp Đỉnh (Tidal Qi Pressure)", "Tidal Qi Pressure", "major",
                             "While above 65% linh lực, gain +18% damage and +10% art speed."),
                "minors": [
                    eff("Mở Rộng Đan Điền (Expanded Dantian)", "Expanded Dantian", "minor", "+12% max linh lực."),
                    eff("Khí Thế Sung Mãn (Full-Breath Might)", "Full-Breath Might", "minor", "+8% attack."),
                ],
            },
            {
                "id": "ho_hap", "name": "Hô Hấp", "gloss": "Deep Inhalation",
                "small_name": "Tức Khí", "small": [("linh_luc_regen_pct", [], 2.0), ("linh_luc_regen_inc_pct", [], 2.0)],
                "notables": [
                    ("Hít Sâu (Deep Draw)", [("linh_luc_regen_pct", [], 3.0)]),
                    ("Thở Dài (Long Exhale)", [("linh_luc_regen_inc_pct", [], 3.0)]),
                    ("Nhịp Thở Đều (Steady Cadence)", [("linh_luc_regen_pct", [], 2.0), ("linh_luc_pct", [], 2.0)]),
                ],
                "major": eff("Quy Tức Sinh Khí (Rhythmic Qi Inhalation)", "Rhythmic Qi Inhalation", "major",
                             "Every 4 s, restore 4% max linh lực and gain +20% linh lực regeneration for 2 s."),
                "minors": [
                    eff("Hơi Thở Sâu (Deep Breath)", "Deep Breath", "minor", "+15% linh lực regeneration."),
                    eff("Điều Tức Tu Luyện (Breath Cultivation)", "Breath Cultivation", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "tuc_phuc", "name": "Tức Phục", "gloss": "Breath Return",
                "small_name": "Phục Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_on_crit_pct", [], 2.0)],
                "notables": [
                    ("Tiết Khí (Conserve Breath)", [("art_cost_pct", [], 2.5)]),
                    ("Bạo Hồi (Crit Refill)", [("linh_luc_on_crit_pct", [], 3.0)]),
                    ("Thu Khí (Reclaim Qi)", [("art_cost_pct", [], 1.5), ("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff("Thu Tức Hoàn Nguyên (Post-Burst Qi Return)", "Post-Burst Qi Return", "major",
                             "Whenever you fire an art, restore 3% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Giảm Hao Tán (Trimmed Cost)", "Trimmed Cost", "minor", "-8% art linh lực cost."),
                    eff("Hồi Khí Khi Đánh (Strike Recovery)", "Strike Recovery", "minor", "+10% linh lực on crit."),
                ],
            },
            {
                "id": "dan_dien", "name": "Đan Điền", "gloss": "Dantian Reservoir",
                "small_name": "Đan Khí", "small": [("linh_luc_pct", [], 2.0), ("linh_luc_regen_inc_pct", [], 2.0)],
                "notables": [
                    ("Khí Tụ Đạo Nguyên (Dantian Core)", [("linh_luc_pct", [], 3.0)]),
                    ("Linh Tuyền (Spirit Spring)", [("linh_luc_regen_inc_pct", [], 3.0)]),
                    ("Trào Dâng (Wellspring)", [("linh_luc_pct", [], 2.5), ("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff("Khí Tràn Hộ Thể (Overflowing Qi Ward)", "Overflowing Qi Ward", "major",
                             "When your linh lực overflows, gain a 5% max-health ward shield for 4 s (once per 4 s)."),
                "minors": [
                    eff("Đan Điền Vững Vàng (Steady Reservoir)", "Steady Reservoir", "minor", "+10% ward efficiency."),
                    eff("Tụ Linh Tĩnh Thất (Quiet Gathering)", "Quiet Gathering", "minor", "+10% seclusion cultivation gain."),
                ],
            },
            {
                "id": "van_tuc", "name": "Vạn Tức", "gloss": "Ten-Thousand Breaths",
                "small_name": "Vạn Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 2.0)],
                "notables": [
                    ("Liên Tức (Continuous Breath)", [("art_speed_pct", [], 2.5)]),
                    ("Dưỡng Khí (Nurtured Breath)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Tuần Hoàn (Endless Cycle)", [("art_speed_pct", [], 1.5), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Tức Bất Tuyệt (Unbroken Breath Cycle)", "Unbroken Breath Cycle", "major",
                             "Every 3 arts fired grant 1 Primal Breath stack (cap 5, +6% linh lực regeneration and +4% damage each)."),
                "minors": [
                    eff("Nhẹ Nhàng Xuất Chiêu (Effortless Release)", "Effortless Release", "minor", "+8% art speed."),
                    eff("Khí Lưu Thông (Clear Breath)", "Clear Breath", "minor", "+10% status resistance while above 50% linh lực."),
                ],
            },
        ],
        "capstones": [
            cap("hai_khi", "Khí Hải Vô Biên (Boundless Dantian Sea)", "Boundless Dantian Sea", "keystone",
                "Gain +20% max linh lực and +25% damage while above 70% linh lực.",
                "Basic attack speed is reduced by 15%."),
            cap("tuc_phuc", "Hồi Tức Quy Nguyên (Tidal Breath Return)", "Tidal Breath Return", "keystone",
                "Firing an art refunds 18% of its linh lực cost (once per 2 s).",
                "Health regeneration is reduced by 15%."),
            cap("dan_dien", "Khai Khí Quán Đỉnh (Overflowing Qi Crown)", "Overflowing Qi Crown", "keystone",
                "When linh lực overflows, convert the surge into an 8% max-health shield for 5 s and +15% damage for 3 s (once per 4 s).",
                "Evade chance is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 185. Kinh Mạch Đạo — Way of Meridian Architecture (rules)
    # ------------------------------------------------------------------
    {
        "id": "kinh_mach",
        "name": "Kinh Mạch Đạo",
        "title": "Bát Mạch Thông Thiên",
        "gloss": "Way of Meridian Architecture",
        "summary": "Unstoppable qi conduits immune to sealed meridians, driving smooth art cycling.",
        "category": "rules",
        "accent": "#7AB8FF",
        "req": {},
        "silhouette": "sil_kinh_mach",
        "road_name": "Kinh Lạc Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Kinh Mạch (First Glimpse of Meridian Architecture)",
        "theme_stats": [
            "art_speed_pct", "basic_speed_pct", "status_resist_pct", "timer_resist_pct",
            "linh_luc_regen_pct", "art_cost_pct", "pierce_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "chinh_mach", "name": "Chính Mạch", "gloss": "Main Channels",
                "small_name": "Chính Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Thập Nhị Kinh (Twelve Channels)", [("art_speed_pct", [], 2.5)]),
                    ("Thông Suốt (Clear Conduit)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Chuyển Nhịp (Smooth Shift)", [("art_speed_pct", [], 1.5), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Thập Nhị Chính Mạch (Twelve-Channel Flow)", "Twelve-Channel Flow", "major",
                             "Gain +15% art speed and +10% linh lực regeneration."),
                "minors": [
                    eff("Mở Đường Khí (Open Channel)", "Open Channel", "minor", "+8% art speed."),
                    eff("Dẫn Khí Êm (Smooth Conduction)", "Smooth Conduction", "minor", "-6% art linh lực cost."),
                ],
            },
            {
                "id": "ky_kinh", "name": "Kỳ Kinh", "gloss": "Extraordinary Vessels",
                "small_name": "Kỳ Khí", "small": [("status_resist_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Nhâm Đốc Nhị Mạch (Ren-Du Vessels)", [("status_resist_pct", [], 2.5)]),
                    ("Hộ Mạch (Vessel Guard)", [("resist_pct", [], 2.5)]),
                    ("Bất Bại Chi Mạch (Unbroken Vessel)", [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Xung Đới Hộ Mạch (Extraordinary Vessel Guard)", "Extraordinary Vessel Guard", "major",
                             "+18% status resistance and +15% timer resistance."),
                "minors": [
                    eff("Chống Phong Bế (Anti-Seal)", "Anti-Seal", "minor", "+12% status resistance."),
                    eff("Mạch Vững (Steady Vessel)", "Steady Vessel", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "lac_huyet", "name": "Lạc Huyệt", "gloss": "Collaterals & Nodes",
                "small_name": "Lạc Khí", "small": [("basic_speed_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Nhánh Mạch (Collateral Branch)", [("basic_speed_pct", [], 2.5)]),
                    ("Xuyên Huyệt (Node Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Liên Lạc (Interlinked Nodes)", [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Lạc Mạch Tương Sinh (Collateral Relay)", "Collateral Relay", "major",
                             "Every 4 basic hits grant +12% art speed for 3 s (once per 3 s)."),
                "minors": [
                    eff("Phát Kình Nhanh (Quick Impulse)", "Quick Impulse", "minor", "+8% basic speed."),
                    eff("Đâm Thấu Huyệt (Pierce Node)", "Pierce Node", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "chu_thien", "name": "Chu Thiên", "gloss": "Microcosmic Orbit",
                "small_name": "Chu Khí", "small": [("art_speed_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Tiểu Chu Thiên (Small Orbit)", [("art_speed_pct", [], 2.5)]),
                    ("Tuần Hoàn Nội Mạch (Inner Loop)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Khí Tẩy Kinh Lạc (Meridian Wash)", [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tiểu Chu Thiên Tuần Hoàn (Microcosmic Orbit)", "Microcosmic Orbit", "major",
                             "When an art batch ends, restore 2.5% max linh lực and gain +8% all resistances for 3 s."),
                "minors": [
                    eff("Vòng Khí Kín (Closed Loop)", "Closed Loop", "minor", "+10% linh lực regeneration."),
                    eff("Đả Thông Kỳ Mạch (Meridian Clearance)", "Meridian Clearance", "minor", "+8% cultivation speed in seclusion."),
                ],
            },
            {
                "id": "thong_thuan", "name": "Thông Thuận", "gloss": "Unblocked Flow",
                "small_name": "Thuận Khí", "small": [("timer_resist_pct", [], 1.5), ("art_cost_pct", [], 1.5)],
                "notables": [
                    ("Bất Trì (Unstalled)", [("timer_resist_pct", [], 2.5)]),
                    ("Lưu Loát (Fluid Cast)", [("art_cost_pct", [], 2.5)]),
                    ("Thông Thiên Mạch (Sky Conduit)", [("art_speed_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Kinh Mạch Thông Sướng (Unblocked Conduit)", "Unblocked Conduit", "major",
                             "Every 6 s, cleanse 1 debuff and gain +10% art speed for 3 s."),
                "minors": [
                    eff("Kháng Trì Trệ (Delay Resistance)", "Delay Resistance", "minor", "+12% timer resistance."),
                    eff("Xuất Chiêu Thuận Tay (Fluid Release)", "Fluid Release", "minor", "-8% art linh lực cost."),
                ],
            },
        ],
        "capstones": [
            cap("ky_kinh", "Bát Mạch Bất Phong (Unsealed Eight Vessels)", "Unsealed Eight Vessels", "keystone",
                "Immune to Sealed Meridian and Qi Disruption; gain +18% status resistance.",
                "Crit damage is reduced by 12%."),
            cap("chu_thien", "Đại Chu Thiên Vận Chuyển (Great Microcosmic Orbit)", "Great Microcosmic Orbit", "keystone",
                "Every time an art batch ends, cleanse 1 debuff and restore 4% max linh lực.",
                "Block rating is reduced by 12."),
            cap("thong_thuan", "Thông Kinh Đoạn Tắc (Lightning Meridian Conduit)", "Lightning Meridian Conduit", "keystone",
                "Gain +25% art speed and +30% timer resistance.",
                "Max health is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 186. Ngũ Tạng Đạo — Way of the Five Viscera (rules)
    # ------------------------------------------------------------------
    {
        "id": "ngu_tang",
        "name": "Ngũ Tạng Đạo",
        "title": "Ngũ Phủ Kim Chung",
        "gloss": "Way of the Five Viscera",
        "summary": "Internal five-organ temple harmony hardening vitality and internal injury resilience.",
        "category": "rules",
        "accent": "#D4A359",
        "req": {},
        "silhouette": "sil_ngu_tang",
        "road_name": "Ngũ Tạng Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.5)],
        "start_name": "Ngộ Ngũ Tạng (First Glimpse of the Five Viscera)",
        "theme_stats": [
            "khi_huyet_pct", "health_regen_pct", "health_regen_inc_pct", "defense_pct",
            "dan_doc_resist_pct", "status_resist_pct", "healing_taken_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "tam_than", "name": "Tâm Thần", "gloss": "Heart Spirit",
                "small_name": "Tâm Khí", "small": [("khi_huyet_pct", [], 2.0), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Tâm Mạch Vững (Steady Heart)", [("khi_huyet_pct", [], 3.0)]),
                    ("Huyết Dưỡng (Nourished Blood)", [("healing_taken_pct", [], 2.5)]),
                    ("An Thần (Calm Spirit)", [("khi_huyet_pct", [], 2.0), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Hỏa An Định (Steady Heart Temple)", "Steady Heart Temple", "major",
                             "Gain +12% max health and +12% healing taken."),
                "minors": [
                    eff("Tráng Huyết (Robust Blood)", "Robust Blood", "minor", "+8% max health."),
                    eff("Tĩnh Tâm (Calm Pulse)", "Calm Pulse", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "can_ty", "name": "Can Tỳ", "gloss": "Liver & Spleen",
                "small_name": "Can Khí", "small": [("dan_doc_resist_pct", [], 2.0), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Can Giải Độc (Liver Detox)", [("dan_doc_resist_pct", [], 3.0)]),
                    ("Tỳ Vận Hóa (Spleen Vitalization)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Kiện Tỳ (Fortified Spleen)", [("status_resist_pct", [], 2.0), ("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Can Tỳ Tương Trợ (Liver-Spleen Purification)", "Liver-Spleen Purification", "major",
                             "Every 6 s, cleanse 1 debuff and restore 2% max health."),
                "minors": [
                    eff("Kháng Độc Tạng (Visceral Antitoxin)", "Visceral Antitoxin", "minor", "+15% dan toxicity resistance."),
                    eff("Dưỡng Tỳ Vị (Nurtured Spleen)", "Nurtured Spleen", "minor", "+12% health regeneration."),
                ],
            },
            {
                "id": "phe_than", "name": "Phế Thận", "gloss": "Lung & Kidney",
                "small_name": "Thận Khí", "small": [("health_regen_pct", [], 2.0), ("health_regen_inc_pct", [], 2.0)],
                "notables": [
                    ("Thận Tinh (Kidney Essence)", [("health_regen_pct", [], 3.0)]),
                    ("Phế Khí (Lung Breath)", [("health_regen_inc_pct", [], 3.0)]),
                    ("Sinh Tinh (Vital Spring)", [("health_regen_pct", [], 2.0), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Phế Thận Song Bổ (Lung-Kidney Wellspring)", "Lung-Kidney Wellspring", "major",
                             "While below 60% health, gain +40% health regeneration and +12% all resistances."),
                "minors": [
                    eff("Bồi Nguyên (Replenish Origin)", "Replenish Origin", "minor", "+15% health regeneration."),
                    eff("Thọ Nguyên Bền Bỉ (Enduring Longevity)", "Enduring Longevity", "minor", "+8% healing taken."),
                ],
            },
            {
                "id": "noi_giap", "name": "Nội Giáp", "gloss": "Visceral Armor",
                "small_name": "Tạng Giáp", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Hộ Tạng (Organ Ward)", [("defense_pct", [], 2.5)]),
                    ("Kiên Cố (Internal Bastion)", [("resist_pct", [], 2.5)]),
                    ("Chịu Đòn (Heavy Endurance)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Nội Tạng Kiên Cố (Hardened Viscera)", "Hardened Viscera", "major",
                             "+10% damage dampening and +18% tick damage reduction."),
                "minors": [
                    eff("Da Dày Xương Chắc (Dense Frame)", "Dense Frame", "minor", "+10% defense."),
                    eff("Kháng Ngoại Thương (Injury Guard)", "Injury Guard", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "ngu_hanh_hoa", "name": "Ngũ Hành Hòa", "gloss": "Five-Organ Harmony",
                "small_name": "Hòa Khí", "small": [("khi_huyet_pct", [], 2.0), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Ngũ Khí Triều Nguyên (Five Breaths Converge)", [("resist_pct", [], 2.5)]),
                    ("Điều Hòa (Harmonize)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Cân Bằng Tạng Phủ (Balanced Temple)", [("khi_huyet_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Tạng Tuần Hoàn (Five-Organ Circulation)", "Five-Organ Circulation", "major",
                             "Every 3 pulses build 1 Harmony stack (cap 5); at 5 stacks, consume them to heal 5% max health and gain a 5% max-health shield for 4 s."),
                "minors": [
                    eff("Điều Dưỡng (Gentle Care)", "Gentle Care", "minor", "+10% pill effect."),
                    eff("An Dưỡng Nội Thân (Inner Rest)", "Inner Rest", "minor", "+10% post-fight vitality recovery."),
                ],
            },
        ],
        "capstones": [
            cap("noi_giap", "Ngũ Tạng Kim Chung (Five-Temple Iron Viscera)", "Five-Temple Iron Viscera", "keystone",
                "Tick damage taken is reduced by 30% and no single hit can exceed 28% of your max health.",
                "Evade chance is reduced by 15%."),
            cap("can_ty", "Thanh Tạng Giải Độc (Pure Visceral Detoxification)", "Pure Visceral Detoxification", "keystone",
                "Every 4 s, cleanse 1 debuff and heal 2.5% max health.",
                "Attack damage is reduced by 15%."),
            cap("ngu_hanh_hoa", "Ngũ Tạng Cộng Hưởng (Five-Organ Resonance)", "Five-Organ Resonance", "keystone",
                "Every 5 pulses, heal 5% max health, restore 5% max linh lực, and gain +12% all resistances for 4 s.",
                "Art speed is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 187. Thần Thông Đạo — Way of Miraculous Arts (rules)
    # ------------------------------------------------------------------
    {
        "id": "than_thong",
        "name": "Thần Thông Đạo",
        "title": "Thần Thông Quảng Đại",
        "gloss": "Way of Miraculous Arts",
        "summary": "Supercharging expensive signature arts with devastating secondary discharges.",
        "category": "rules",
        "accent": "#B87DFF",
        "req": {},
        "silhouette": "sil_than_thong",
        "road_name": "Thần Thông Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Thần Thông (First Glimpse of Miraculous Arts)",
        "theme_stats": [
            "attack_pct", "element_affinity_pct", "pierce_pct", "resist_pen_pct",
            "crit_damage_pct", "linh_luc_pct", "cast_ward_duration_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "dai_luc", "name": "Đại Lực", "gloss": "Grand Artistry",
                "small_name": "Đại Khí", "small": [("attack_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Oai Lực (Grand Might)", [("attack_pct", [], 2.5)]),
                    ("Ngũ Hành Tinh Thông (Elemental Mastery)", [("element_affinity_pct", [], 2.5)]),
                    ("Chưởng Pháp (Grand Palm)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Đại Thần Thông Ấn (Grand Artistry Seal)", "Grand Artistry Seal", "major",
                             "Your arts deal +18% more damage."),
                "minors": [
                    eff("Tụ Lực Xuất Chiêu (Charged Release)", "Charged Release", "minor", "+10% attack."),
                    eff("Linh Tính Thuần Khiết (Pure Affinity)", "Pure Affinity", "minor", "+10% element affinity."),
                ],
            },
            {
                "id": "du_ba", "name": "Dư Ba", "gloss": "Aftershock Discharge",
                "small_name": "Ba Khí", "small": [("pierce_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Chấn Động (Shockwave)", [("pierce_pct", [], 2.5)]),
                    ("Dư Âm Bạo Liệt (Explosive Echo)", [("crit_damage_pct", [], 3.0)]),
                    ("Lan Tỏa (Ripple Force)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Thần Thông Dư Chấn (Miraculous Aftershock)", "Miraculous Aftershock", "major",
                             "When you fire an art, unleash a secondary aftershock hit (c_trig 0.35, once per 3 s)."),
                "minors": [
                    eff("Sóng Xung Kích (Concussive Wave)", "Concussive Wave", "minor", "+8% pierce."),
                    eff("Dư Lực Kéo Dài (Lingering Force)", "Lingering Force", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "linh_an", "name": "Linh Ấn", "gloss": "Spirit Seal",
                "small_name": "Ấn Khí", "small": [("cast_ward_duration_pct", [], 2.0), ("linh_luc_pct", [], 2.0)],
                "notables": [
                    ("Tráo Ấn (Seal Ward)", [("cast_ward_duration_pct", [], 3.0)]),
                    ("Khí Tích Ấn (Seal Reserve)", [("linh_luc_pct", [], 3.0)]),
                    ("Hộ Ấn (Guarded Cast)", [("cast_ward_duration_pct", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Linh Ấn Hộ Thân (Cast-Ward Bastion)", "Cast-Ward Bastion", "major",
                             "When you fire an art, gain a 4% max-health ward shield for 3 s (once per 4 s)."),
                "minors": [
                    eff("Kéo Dài Hộ Tráo (Extended Cast Ward)", "Extended Cast Ward", "minor", "+15% cast ward duration."),
                    eff("Đế Khí Thần Thông (Deep Qi Reserve)", "Deep Qi Reserve", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "bien_hoa", "name": "Biến Hóa", "gloss": "Transmutation",
                "small_name": "Biến Khí", "small": [("resist_pen_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Xuyên Kháng (Resistance Breach)", [("resist_pen_pct", [], 2.5)]),
                    ("Chuyển Tính (Phase Shift)", [("element_affinity_pct", [], 2.5)]),
                    ("Phá Trận Ấn (Ward Breaker)", [("resist_pen_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Khí Phá Kháng (Prismatic Penetration)", "Prismatic Penetration", "major",
                             "+14% resistance penetration and +10% ward bypass."),
                "minors": [
                    eff("Linh Biến (Fluid Aspect)", "Fluid Aspect", "minor", "+10% resistance penetration."),
                    eff("Thông Ngộ Pháp Tắc (Law Comprehension)", "Law Comprehension", "minor", "+8% technique mastery gain."),
                ],
            },
            {
                "id": "thien_uy", "name": "Thiên Uy", "gloss": "Heavenly Might",
                "small_name": "Uy Khí", "small": [("art_speed_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Uy Áp (Overbearing Might)", [("attack_pct", [], 2.5)]),
                    ("Thiên Phạt (Heavenly Strike)", [("crit_damage_pct", [], 3.0)]),
                    ("Nhanh Nhẹn Xuất Ấn (Swift Seal)", [("art_speed_pct", [], 2.0), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Uy Áp Đảo (Heavenly Might Shock)", "Heavenly Might Shock", "major",
                             "Your arts apply 1 Pressed stack for 3 s (once per 3 s) and gain +10% art speed."),
                "minors": [
                    eff("Thúc Ấn (Quickened Seal)", "Quickened Seal", "minor", "+8% art speed."),
                    eff("Chí Mạng Uy Nghiêm (Majestic Crit)", "Majestic Crit", "minor", "+12% crit damage."),
                ],
            },
        ],
        "capstones": [
            cap("dai_luc", "Thần Thông Độc Tôn (Sovereign Miraculous Seal)", "Sovereign Miraculous Seal", "keystone",
                "Your arts deal +30% more damage and gain +15% resistance penetration.",
                "Arts cost +20% more linh lực."),
            cap("du_ba", "Dư Ba Thần Phạt (Twin-Echo Heavenly Discharge)", "Twin-Echo Heavenly Discharge", "keystone",
                "Firing an art unleashes a secondary shockwave hit (c_trig 0.55, once per 3 s).",
                "Basic hits deal 25% less damage."),
            cap("bien_hoa", "Cửu Tiêu Biến Hóa (Nine-Heavens Transmutation)", "Nine-Heavens Transmutation", "keystone",
                "Your damage automatically converts to the foe's least resisted element.",
                "Defense is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 188. Vạn Pháp Đạo — Way of Myriad Methods (rules)
    # ------------------------------------------------------------------
    {
        "id": "van_phap",
        "name": "Vạn Pháp Đạo",
        "title": "Vạn Pháp Quy Nhất",
        "gloss": "Way of Myriad Methods",
        "summary": "Rewarding varied elemental and physical art alternation with rising multi-layer mastery.",
        "category": "rules",
        "accent": "#4FD1C5",
        "req": {},
        "silhouette": "sil_van_phap",
        "road_name": "Vạn Pháp Lộ",
        "road_spec": [("element_affinity_pct", [], 2.0)],
        "start_name": "Ngộ Vạn Pháp (First Glimpse of Myriad Methods)",
        "theme_stats": [
            "element_affinity_pct", "art_speed_pct", "accuracy_pct", "stack_effect_pct",
            "stack_duration_pct", "resist_pen_pct", "attack_pct", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "da_nghe", "name": "Đa Nghệ", "gloss": "Versatility",
                "small_name": "Nghệ Khí", "small": [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Chuyển Chiêu Nhanh (Quick Switch)", [("art_speed_pct", [], 2.5)]),
                    ("Bách Phát Bách Trúng (Unerring Method)", [("accuracy_pct", [], 2.5)]),
                    ("Linh Hoạt (Nimble Hand)", [("art_speed_pct", [], 1.5), ("element_affinity_pct", [], 1.5)]),
                ],
                "major": eff("Bách Biến Xuất Chiêu (Versatile Cadence)", "Versatile Cadence", "major",
                             "+12% art speed and +12% accuracy."),
                "minors": [
                    eff("Thuần Thục Nhiều Môn (Broad Familiarity)", "Broad Familiarity", "minor", "+8% art speed."),
                    eff("Chuẩn Xác (Precise Execution)", "Precise Execution", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "chuyen_hoa", "name": "Chuyển Hóa", "gloss": "Elemental Shift",
                "small_name": "Chuyển Khí", "small": [("element_affinity_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Ngũ Hành Giao Thoa (Five-Phase Weave)", [("element_affinity_pct", [], 2.5)]),
                    ("Xuyên Kháng Biến Hóa (Shifting Pierce)", [("resist_pen_pct", [], 2.5)]),
                    ("Hòa Hợp Âm Dương (Balanced Shift)", [("element_affinity_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Ngũ Hành Tương Sinh (Elemental Alternation)", "Elemental Alternation", "major",
                             "Every 2 arts fired, gain 1 random elemental buff stack (Fire, Water, or Wood) for 5 s."),
                "minors": [
                    eff("Thấu Hiểu Ngũ Hành (Phase Insight)", "Phase Insight", "minor", "+10% element affinity."),
                    eff("Đổi Thế (Change Stance)", "Change Stance", "minor", "+8% resistance penetration."),
                ],
            },
            {
                "id": "tich_luy", "name": "Tích Lũy", "gloss": "Layered Mastery",
                "small_name": "Tích Khí", "small": [("stack_effect_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Tầng Lớp Sâu (Deep Layers)", [("stack_effect_pct", [], 2.5)]),
                    ("Dư Âm Dài (Long Layers)", [("stack_duration_pct", [], 2.5)]),
                    ("Tích Tụ Pháp Tắc (Law Accumulation)", [("stack_effect_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tích Tầng Nhập Đạo (Layered Method Mastery)", "Layered Method Mastery", "major",
                             "+15% stack effect and +15% stack duration."),
                "minors": [
                    eff("Gia Cố Tầng Khí (Reinforced Stacks)", "Reinforced Stacks", "minor", "+10% stack effect."),
                    eff("Kéo Dài Tầng Khí (Sustained Stacks)", "Sustained Stacks", "minor", "+12% stack duration."),
                ],
            },
            {
                "id": "pha_chieu", "name": "Phá Chiêu", "gloss": "Counter-Method",
                "small_name": "Phá Khí", "small": [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Đọc Chiêu (Read the Form)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Giải (Dispel Method)", [("resist_pen_pct", [], 2.5)]),
                    ("Ứng Biến (Adapt)", [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Kiến Chiêu Phá Chiêu (Read and Counter)", "Read and Counter", "major",
                             "When the foe fires an art, gain +12% damage and +10% accuracy for 3 s (once per 3 s)."),
                "minors": [
                    eff("Nhìn Thấu Sơ Hở (Expose the Gap)", "Expose the Gap", "minor", "+8% pierce."),
                    eff("Ngộ Tính Thông Minh (Quick Comprehension)", "Quick Comprehension", "minor", "+3 comprehension (ngộ tính)."),
                ],
            },
            {
                "id": "quy_nhat", "name": "Quy Nhất", "gloss": "Myriad into One",
                "small_name": "Quy Khí", "small": [("attack_pct", [], 1.5), ("element_affinity_pct", [], 1.5)],
                "notables": [
                    ("Hội Tụ (Convergence)", [("attack_pct", [], 2.5)]),
                    ("Tinh Hoa (Distilled Essence)", [("element_affinity_pct", [], 2.5)]),
                    ("Độc Nhất (Singular Focus)", [("attack_pct", [], 1.5), ("stack_effect_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Lưu Quy Hải (Ten-Thousand Streams Converge)", "Ten-Thousand Streams Converge", "major",
                             "Each art fired grants 1 Convergence stack (cap 5, +3% damage each); at 5 stacks, consume them to deal +25% damage on your next art."),
                "minors": [
                    eff("Hợp Lưu (Merged Current)", "Merged Current", "minor", "+8% attack."),
                    eff("Học Nhanh Hiểu Rộng (Broad Study)", "Broad Study", "minor", "+10% technique learning speed."),
                ],
            },
        ],
        "capstones": [
            cap("tich_luy", "Vạn Pháp Quy Tông (Myriad-Layer Mastery)", "Myriad-Layer Mastery", "keystone",
                "Each art fired grants 1 Myriad stack (cap 8, +4% damage and +3% resistance penetration each).",
                "Basic attack speed is reduced by 15%."),
            cap("chuyen_hoa", "Ngũ Hành Luân Chuyển (Five-Phase Alternation)", "Five-Phase Alternation", "keystone",
                "Every 3 arts fired, gain 1 stack each of Fire, Water, and Wood buffs for 6 s.",
                "Block rating is reduced by 15."),
            cap("pha_chieu", "Chiếu Kiến Vạn Pháp (Mirror of Ten Thousand Arts)", "Mirror of Ten Thousand Arts", "keystone",
                "When the foe fires an art, gain +20% evade and +15% art speed for 3 s (once per 4 s).",
                "Max health is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 189. Chân Giả Đạo — Way of Truth & Falsehood (rules)
    # ------------------------------------------------------------------
    {
        "id": "chan_gia",
        "name": "Chân Giả Đạo",
        "title": "Chân Giả Tương Hoán",
        "gloss": "Way of Truth & Falsehood",
        "summary": "Spawning shattering decoys and turning missed or evaded hits real.",
        "category": "rules",
        "accent": "#C4B5FD",
        "req": {},
        "silhouette": "sil_chan_gia",
        "road_name": "Chân Giả Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Chân Giả (First Glimpse of Truth & Falsehood)",
        "theme_stats": [
            "evade_pct", "accuracy_pct", "crit_chance_pct", "crit_damage_pct",
            "stealth", "resist_pen_pct", "attack_pct", "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "huyet_anh", "name": "Huyễn Ảnh", "gloss": "Phantom Decoy",
                "small_name": "Ảnh Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.5)],
                "notables": [
                    ("Phân Thân (Split Shadow)", [("evade_pct", [], 2.5)]),
                    ("Ẩn Hình (Veiled Form)", [("stealth", [], 2.5)]),
                    ("Ảo Ảnh (Mirage Step)", [("evade_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thủy Nguyệt Phân Thân (Water-Moon Decoy)", "Water-Moon Decoy", "major",
                             "At fight start and every 14 s, spawn 1 Phantom Decoy (up to 1)."),
                "minors": [
                    eff("Thân Pháp Hư Ảo (Elusive Step)", "Elusive Step", "minor", "+6% evade."),
                    eff("Ẩn Mình Trong Sương (Mirage Shroud)", "Mirage Shroud", "minor", "+3 stealth."),
                ],
            },
            {
                "id": "hoan_chan", "name": "Hoán Chân", "gloss": "Turning False Real",
                "small_name": "Hoán Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Giả Thành Thật (False Made True)", [("attack_pct", [], 2.5)]),
                    ("Đánh Lệch Thành Trúng (True Follow-Up)", [("accuracy_pct", [], 2.5)]),
                    ("Hoán Ảnh (Swap Shadow)", [("crit_chance_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Ảnh Toái Phản Kích (Shattered-Decoy Counter)", "Shattered-Decoy Counter", "major",
                             "Whenever a decoy is struck, fire a free counter hit (c_trig 0.35, once per 2 s)."),
                "minors": [
                    eff("Chiêu Giả Đòn Thật (Feint Strike)", "Feint Strike", "minor", "+8% attack."),
                    eff("Bắt Hụt Thành Trúng (Second Wind Strike)", "Second Wind Strike", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "that_hu", "name": "Thật Hư", "gloss": "Truth & Void",
                "small_name": "Thật Khí", "small": [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Nhãn Lực Chân Thật (True Sight)", [("accuracy_pct", [], 2.5)]),
                    ("Xuyên Huyễn (Pierce Illusion)", [("resist_pen_pct", [], 2.5)]),
                    ("Phá Giả (Shatter Falsehood)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Chân Nhãn Phá Vọng (True Sight Pierce)", "True Sight Pierce", "major",
                             "+15% accuracy and +12% resistance penetration."),
                "minors": [
                    eff("Nhìn Thấu Hư Ảnh (See Through Mirage)", "See Through Mirage", "minor", "+12% accuracy."),
                    eff("Thẩm Vấn Chân Giả (Discernment)", "Discernment", "minor", "+10% resistance penetration."),
                ],
            },
            {
                "id": "me_hoac", "name": "Mê Hoặc", "gloss": "Bewilderment",
                "small_name": "Mê Khí", "small": [("evade_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Hoa Mắt (Dazzling Mirage)", [("evade_pct", [], 2.5)]),
                    ("Thoát Khỏi Ràng Buộc (Slip the Snare)", [("timer_resist_pct", [], 2.5)]),
                    ("Mê Ảnh (Confusing Step)", [("evade_pct", [], 1.5), ("stealth", [], 1.5)]),
                ],
                "major": eff("Mê Tung Huyễn Bộ (Bewildering Mirage)", "Bewildering Mirage", "major",
                             "When you evade an attack, apply 1 Blinded stack to the attacker for 3 s (once per 2 s)."),
                "minors": [
                    eff("Sương Mù Che Mắt (Veiling Mist)", "Veiling Mist", "minor", "Your crits apply 1 Off-Guard stack for 3 s (once per 3 s)."),
                    eff("Lẩn Tránh Khéo Léo (Slippery Shadow)", "Slippery Shadow", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "ban_nguyen", "name": "Bản Nguyên", "gloss": "True Origin",
                "small_name": "Chân Nguyên", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Chí Mạng Chân Thật (True Crit)", [("crit_chance_pct", [], 2.0)]),
                    ("Bạo Kích Phá Vọng (Shattering Crit)", [("crit_damage_pct", [], 3.0)]),
                    ("Chân Thân Hiện Lộ (True Form Revealed)", [("crit_damage_pct", [], 2.0), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Chân Thân Nhất Kích (True-Form Ambush)", "True-Form Ambush", "major",
                             "Deal +18% more damage against Blinded or Off-Guard foes."),
                "minors": [
                    eff("Đòn Thật Sắc Bén (True Edge)", "True Edge", "minor", "+12% crit damage."),
                    eff("Ẩn Thân Hành Tẩu (Shadow Travel)", "Shadow Travel", "minor", "+10% escape chance."),
                ],
            },
        ],
        "capstones": [
            cap("huyet_anh", "Kính Hoa Thủy Nguyệt (Shattering Mirror Decoy)", "Shattering Mirror Decoy", "keystone",
                "Start each fight with 2 Phantom Decoys; whenever a decoy is struck, fire a free counter hit (c_trig 0.50).",
                "Max health is reduced by 15%."),
            cap("hoan_chan", "Giả Tác Chân Thân (Falsehood Made Real)", "Falsehood Made Real", "keystone",
                "When your attack is evaded, immediately land a guaranteed true-strike follow-up (c_trig 0.45, once per 2 s).",
                "Block rating is reduced by 15."),
            cap("ban_nguyen", "Chân Nguyên Phá Huyễn (Truth Pierces Illusion)", "Truth Pierces Illusion", "keystone",
                "Hits against Blinded or Off-Guard foes gain +30% crit damage and ignore block.",
                "Damage dampening is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 190. Thái Sơ Đạo — Way of the First Origin (rules)
    # ------------------------------------------------------------------
    {
        "id": "thai_so",
        "name": "Thái Sơ Đạo",
        "title": "Thái Sơ Khai Nguyên",
        "gloss": "Way of the First Origin",
        "summary": "Nascent dawn opening where the first art cycle runs accelerated and cost-reduced.",
        "category": "rules",
        "accent": "#FFE08A",
        "req": {},
        "silhouette": "sil_thai_so",
        "road_name": "Thái Sơ Lộ",
        "road_spec": [("art_speed_pct", [], 3.0)],
        "start_name": "Ngộ Thái Sơ (First Glimpse of the First Origin)",
        "theme_stats": [
            "art_speed_pct", "basic_speed_pct", "art_cost_pct", "crit_chance_pct",
            "linh_luc_pct", "attack_pct", "crit_damage_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "so_khai", "name": "Sơ Khai", "gloss": "First Dawn",
                "small_name": "Sơ Khí", "small": [("art_speed_pct", [], 2.0), ("basic_speed_pct", [], 2.0)],
                "notables": [
                    ("Tiên Cơ (First Initiative)", [("art_speed_pct", [], 4.0)]),
                    ("Khởi Thủ Nhanh (Swift Opening)", [("basic_speed_pct", [], 4.0), ("attack_pct", [], 1.5)]),
                    ("Bình Minh (Dawn Surge)", [("art_speed_pct", [], 2.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thái Sơ Tiên Phát (Primordial Opening Haste)", "Primordial Opening Haste", "major",
                             "Gain +25% opening haste at the start of combat."),
                "minors": [
                    eff("Ánh Sáng Đầu Tiên (Dawn's First Ray)", "Dawn's First Ray", "minor", "+8% art speed."),
                    eff("Bước Khởi Đầu (Opening Step)", "Opening Step", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "tien_thien", "name": "Tiên Thiên", "gloss": "Pre-Heaven Purity",
                "small_name": "Tiên Khí", "small": [("art_cost_pct", [], 2.0), ("linh_luc_pct", [], 2.5)],
                "notables": [
                    ("Vô Lậu (Unleaking)", [("art_cost_pct", [], 3.0)]),
                    ("Tiên Thiên Khí (Pre-Heaven Qi)", [("linh_luc_pct", [], 3.5)]),
                    ("Thuần Nhất (Pure Origin)", [("art_cost_pct", [], 2.0), ("art_speed_pct", [], 2.0)]),
                ],
                "major": eff("Tiên Thiên Tiết Khí (Pre-Heaven Cost Reduction)", "Pre-Heaven Cost Reduction", "major",
                             "Your first 2 arts in each fight cost 25% less linh lực."),
                "minors": [
                    eff("Khí Thuần (Pure Qi)", "Pure Qi", "minor", "-8% art linh lực cost."),
                    eff("Tiên Thiên Đan Điền (Origin Vessel)", "Origin Vessel", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "nguyen_diem", "name": "Nguyên Điểm", "gloss": "Origin Point",
                "small_name": "Nguyên Khí", "small": [("crit_chance_pct", [], 2.0), ("attack_pct", [], 2.0)],
                "notables": [
                    ("Nhất Điểm (Single Point)", [("crit_chance_pct", [], 2.5)]),
                    ("Khởi Nguyên Chi Lực (Origin Force)", [("attack_pct", [], 3.0)]),
                    ("Tiên Kích (First Strike)", [("attack_pct", [], 2.0), ("crit_chance_pct", [], 2.0)]),
                ],
                "major": eff("Nguyên Điểm Tiên Kích (Origin Point First Strike)", "Origin Point First Strike", "major",
                             "At fight start, gain +20% crit chance and +15% damage for 8 s."),
                "minors": [
                    eff("Mũi Nhọn Khởi Đầu (Opening Edge)", "Opening Edge", "minor", "+8% crit chance."),
                    eff("Lực Khởi Nguyên (Dawn Might)", "Dawn Might", "minor", "+8% attack."),
                ],
            },
            {
                "id": "nhat_khi", "name": "Nhất Khí", "gloss": "Primordial One Breath",
                "small_name": "Nhất Khí", "small": [("linh_luc_pct", [], 2.5), ("attack_pct", [], 2.0)],
                "notables": [
                    ("Nhất Khí Hóa Thanh (One Breath Clears)", [("linh_luc_pct", [], 3.5)]),
                    ("Hộ Nguyên (Origin Guard)", [("attack_pct", [], 3.0)]),
                    ("Khí Tượng Sơ Khai (Nascent Aura)", [("art_speed_pct", [], 2.0), ("linh_luc_pct", [], 2.5)]),
                ],
                "major": eff("Nhất Khí Hộ Nguyên (Primordial Opening Ward)", "Primordial Opening Ward", "major",
                             "At fight start, gain a 7% max-health ward shield for 6 s."),
                "minors": [
                    eff("Hào Quang Sơ Khai (Dawn Halo)", "Dawn Halo", "minor", "+10% ward efficiency."),
                    eff("Khí Tức Tinh Thuần (Pure Breath)", "Pure Breath", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "thien_co", "name": "Thiên Cơ", "gloss": "Dawn Providence",
                "small_name": "Cơ Khí", "small": [("attack_pct", [], 2.0), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Thiên Duyên (Heavenly Affinity)", [("crit_damage_pct", [], 3.0), ("attack_pct", [], 1.5)]),
                    ("Sơ Ngộ (Dawn Insight)", [("crit_chance_pct", [], 2.5)]),
                    ("Vận Khai (Opening Fortune)", [("linh_luc_pct", [], 2.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thái Sơ Kế Nhịp (Dawn Momentum)", "Dawn Momentum", "major",
                             "Your first 3 arts in combat each grant +10% art speed for 4 s."),
                "minors": [
                    eff("Cơ Duyên Sơ Khai (Dawn Providence)", "Dawn Providence", "minor", "+12% co duyên."),
                    eff("Tâm Tĩnh Bình Minh (Dawn Stillness)", "Dawn Stillness", "minor", "+4% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("so_khai", "Thái Sơ Sơ Khai (Primordial Dawn Acceleration)", "Primordial Dawn Acceleration", "keystone",
                "Gain +45% opening haste and +30% art speed during the first 10 s of combat.",
                "After 15 s of combat, take +12% more damage."),
            cap("tien_thien", "Tiên Thiên Vô Lậu (Pre-Heaven Costless Cycle)", "Pre-Heaven Costless Cycle", "keystone",
                "Your first 3 arts in each fight cost 40% less linh lực and grant a 6% max-health shield for 4 s.",
                "Max linh lực is reduced by 12%."),
            cap("nguyen_diem", "Nguyên Điểm Nhất Kích (First-Strike Origin Seal)", "First-Strike Origin Seal", "keystone",
                "Your first art fired in combat deals +50% more damage and is a guaranteed crit.",
                "Health regeneration is reduced by 15%."),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("cuc_canh", "Overdrive Apex"), ("khai_khi", "Boundless Dantian Sea")),
    (("cuc_canh", "Thin-Line Ascension"), ("khai_khi", "Overflowing Qi Crown")),
    (("cuc_canh", "Thin-Line Ascension"), ("ngu_tang", "Five-Temple Iron Viscera")),
    (("than_thong", "Sovereign Miraculous Seal"), ("van_phap", "Myriad-Layer Mastery")),
    (("chan_gia", "Shattering Mirror Decoy"), ("thai_so", "First-Strike Origin Seal")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("cuc_canh", "Thin-Line Ascension"): ([], ["body_shield"]),
}

EFFECTS: dict[str, dict[str, Any]] = {
    # === 183. cuc_canh ===
    "Limit-Break Overdrive": _dao_eff(
        "cuc_canh",
        "Each art fired builds 1 Limit Heat stack (cap 6, +4% damage and +3% crit chance each) for 6 s.",
        [
            {"id": "eff:Limit-Break Overdrive add", "on": "art_fired",
             "do": [{"counter": {"id": "cuc_canh_heat", "add": 1, "for": 6}}]},
            {"id": "eff:Limit-Break Overdrive mod", "on": "always",
             "scale": {"read": "own.counter.cuc_canh_heat", "per": 1, "cap": 6},
             "do": [{"mod": {"dmg_more": 4, "crit": 3}}]},
        ],
        counters=[{"id": "cuc_canh_heat", "cap": 6}],
    ),
    "Apex Edge": _dao_eff(
        "cuc_canh",
        "+8% crit chance.",
        [{"id": "eff:Apex Edge", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Unquenched Heat": _dao_eff(
        "cuc_canh",
        "+10% attack.",
        [{"id": "eff:Unquenched Heat", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Razor Margin Surge": _dao_eff(
        "cuc_canh",
        "While below 55% health, gain +22% damage and +12% art speed.",
        [{"id": "eff:Razor Margin Surge", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.55}],
          "do": [{"mod": {"dmg_more": 22, "art_speed": 12}}]}],
    ),
    "Desperate Stance": _dao_eff(
        "cuc_canh",
        "+15% crit damage while below 60% health.",
        [{"id": "eff:Desperate Stance", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
          "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Breakthrough Brink": _world_eff(
        "cuc_canh",
        "+8% breakthrough success focus.",
        "breakthrough",
    ),
    "Threshold Armor Shatter": _dao_eff(
        "cuc_canh",
        "Your crits gain +15% armor penetration and +15% resistance penetration.",
        [{"id": "eff:Threshold Armor Shatter", "on": "always",
          "filter": {"is_crit": True},
          "do": [{"mod": {"pierce": 15, "pen": 15}}]}],
    ),
    "Strike the Fracture": _dao_eff(
        "cuc_canh",
        "+10% pierce.",
        [{"id": "eff:Strike the Fracture", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Compressed Force": _dao_eff(
        "cuc_canh",
        "+12% crit damage.",
        [{"id": "eff:Compressed Force", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Blood-Fueled Overclock": _dao_eff(
        "cuc_canh",
        "When you fire an art, burn 2% current health to gain +18% art speed for 3 s (once per 3 s).",
        [{"id": "eff:Blood-Fueled Overclock", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"burn_life": {"share": 0.02}},
                 {"mod": {"art_speed": 18, "for": 3}}]}],
    ),
    "Quickened Pulse": _dao_eff(
        "cuc_canh",
        "+8% basic speed.",
        [{"id": "eff:Quickened Pulse", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Radiant Heat": _dao_eff(
        "cuc_canh",
        "Your crits apply 1 Exposed stack for 3 s (once per 2 s).",
        [{"id": "eff:Radiant Heat", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]}],
    ),
    "Apex Brink Finisher": _dao_eff(
        "cuc_canh",
        "Hits against foes below 35% health deal +25% more damage and restore 2% max linh lực on crit (once per 1.5 s).",
        [
            {"id": "eff:Apex Brink Finisher dmg", "on": "always",
             "if": [{"read": "foe.hp_share", "op": "<", "value": 0.35}],
             "do": [{"mod": {"dmg_more": 25}}]},
            {"id": "eff:Apex Brink Finisher qi", "on": "crit", "limit": {"cooldown": 1.5},
             "if": [{"read": "foe.hp_share", "op": "<", "value": 0.35}],
             "do": [{"gain_qi": {"share": 0.02}}]},
        ],
    ),
    "Siphon on Crit": _dao_eff(
        "cuc_canh",
        "+10% linh lực on crit.",
        [{"id": "eff:Siphon on Crit", "on": "always", "do": [{"mod": {"qi_on_crit": 10}}]}],
    ),
    "Overwhelming Edge": _dao_eff(
        "cuc_canh",
        "+10% resistance penetration.",
        [{"id": "eff:Overwhelming Edge", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Overdrive Apex": _dao_eff(
        "cuc_canh",
        "At 4+ Limit Heat stacks, gain +35% crit damage and +20% art speed; max health is reduced by 15%.",
        [
            {"id": "eff:Overdrive Apex boon", "on": "always",
             "if": [{"read": "own.counter.cuc_canh_heat", "op": ">=", "value": 4}],
             "do": [{"mod": {"crit_mult": 35, "art_speed": 20}}]},
            {"id": "eff:Overdrive Apex cost", "on": "always",
             "do": [{"mod": {"L3": -15}}]},
        ],
    ),
    "Thin-Line Ascension": _dao_eff(
        "cuc_canh",
        "While below 45% health, gain +38% damage and +22% crit chance; cannot gain body shields and healing taken is reduced by 20%.",
        [
            {"id": "eff:Thin-Line Ascension boon", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
             "do": [{"mod": {"dmg_more": 38, "crit": 22}}]},
            {"id": "eff:Thin-Line Ascension cost", "on": "always",
             "do": [{"mod": {"no_body_shield": True, "heal_taken": -20}}]},
        ],
    ),
    "Limit-Break Verdict": _dao_eff(
        "cuc_canh",
        "Every 4th crit is a guaranteed crit dealing +30% more damage; take +15% more damage while above 75% linh lực.",
        [
            {"id": "eff:Limit-Break Verdict cnt", "on": "crit",
             "do": [{"counter": {"id": "cuc_canh_verdict", "add": 1}}]},
            {"id": "eff:Limit-Break Verdict proc", "on": "always",
             "if": [{"read": "own.counter.cuc_canh_verdict", "op": ">=", "value": 3}],
             "do": [{"mod": {"sure_crit": True, "dmg_more": 30}}]},
            {"id": "eff:Limit-Break Verdict reset", "on": "crit",
             "if": [{"read": "own.counter.cuc_canh_verdict", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "cuc_canh_verdict", "set": 0}}]},
            {"id": "eff:Limit-Break Verdict cost", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">", "value": 0.75}],
             "do": [{"mod": {"dampen_taken": -15}}]},
        ],
        counters=[{"id": "cuc_canh_verdict", "cap": 4}],
    ),

    # === 184. khai_khi ===
    "Tidal Qi Pressure": _dao_eff(
        "khai_khi",
        "While above 65% linh lực, gain +18% damage and +10% art speed.",
        [{"id": "eff:Tidal Qi Pressure", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">", "value": 0.65}],
          "do": [{"mod": {"dmg_more": 18, "art_speed": 10}}]}],
    ),
    "Expanded Dantian": _dao_eff(
        "khai_khi",
        "+12% max linh lực.",
        [{"id": "eff:Expanded Dantian", "on": "always", "do": [{"mod": {"L4": 12}}]}],
    ),
    "Full-Breath Might": _dao_eff(
        "khai_khi",
        "+8% attack.",
        [{"id": "eff:Full-Breath Might", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Rhythmic Qi Inhalation": _dao_eff(
        "khai_khi",
        "Every 4 s, restore 4% max linh lực and gain +20% linh lực regeneration for 2 s.",
        [{"id": "eff:Rhythmic Qi Inhalation", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"gain_qi": {"share": 0.04}},
                 {"mod": {"regen": 20, "for": 2}}]}],
    ),
    "Deep Breath": _dao_eff(
        "khai_khi",
        "+15% linh lực regeneration.",
        [{"id": "eff:Deep Breath", "on": "always", "do": [{"mod": {"regen": 15}}]}],
    ),
    "Breath Cultivation": _world_eff(
        "khai_khi",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Post-Burst Qi Return": _dao_eff(
        "khai_khi",
        "Whenever you fire an art, restore 3% max linh lực (once per 2 s).",
        [{"id": "eff:Post-Burst Qi Return", "on": "art_fired", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share": 0.03}}]}],
    ),
    "Trimmed Cost": _dao_eff(
        "khai_khi",
        "-8% art linh lực cost.",
        [{"id": "eff:Trimmed Cost", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Strike Recovery": _dao_eff(
        "khai_khi",
        "+10% linh lực on crit.",
        [{"id": "eff:Strike Recovery", "on": "always", "do": [{"mod": {"qi_on_crit": 10}}]}],
    ),
    "Overflowing Qi Ward": _dao_eff(
        "khai_khi",
        "When your linh lực overflows, gain a 5% max-health ward shield for 4 s (once per 4 s).",
        [{"id": "eff:Overflowing Qi Ward", "on": "overflow", "limit": {"cooldown": 4.0},
          "do": [{"shield": {"share": 0.05, "for": 4}}]}],
    ),
    "Steady Reservoir": _dao_eff(
        "khai_khi",
        "+10% ward efficiency.",
        [{"id": "eff:Steady Reservoir", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Quiet Gathering": _world_eff(
        "khai_khi",
        "+10% seclusion cultivation gain.",
        "seclusion",
    ),
    "Unbroken Breath Cycle": _dao_eff(
        "khai_khi",
        "Every 3 arts fired grant 1 Primal Breath stack (cap 5, +6% linh lực regeneration and +4% damage each).",
        [
            {"id": "eff:Unbroken Breath Cycle cnt", "on": "art_fired",
             "do": [{"counter": {"id": "khai_khi_cycle", "add": 1}}]},
            {"id": "eff:Unbroken Breath Cycle proc", "on": "art_fired",
             "if": [{"read": "own.counter.khai_khi_cycle", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "khai_khi_cycle", "set": 0}},
                    {"counter": {"id": "khai_khi_breath", "add": 1}}]},
            {"id": "eff:Unbroken Breath Cycle mod", "on": "always",
             "scale": {"read": "own.counter.khai_khi_breath", "per": 1, "cap": 5},
             "do": [{"mod": {"regen": 6, "dmg_more": 4}}]},
        ],
        counters=[{"id": "khai_khi_cycle", "cap": 3}, {"id": "khai_khi_breath", "cap": 5, "growing": True}],
    ),
    "Effortless Release": _dao_eff(
        "khai_khi",
        "+8% art speed.",
        [{"id": "eff:Effortless Release", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Clear Breath": _dao_eff(
        "khai_khi",
        "+10% status resistance while above 50% linh lực.",
        [{"id": "eff:Clear Breath", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">", "value": 0.50}],
          "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Boundless Dantian Sea": _dao_eff(
        "khai_khi",
        "Gain +20% max linh lực and +25% damage while above 70% linh lực; basic attack speed is reduced by 15%.",
        [
            {"id": "eff:Boundless Dantian Sea base", "on": "always",
             "do": [{"mod": {"L4": 20, "basic_speed": -15}}]},
            {"id": "eff:Boundless Dantian Sea boon", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">", "value": 0.70}],
             "do": [{"mod": {"dmg_more": 25}}]},
        ],
    ),
    "Tidal Breath Return": _dao_eff(
        "khai_khi",
        "Firing an art refunds 18% of its linh lực cost (once per 2 s); health regeneration is reduced by 15%.",
        [
            {"id": "eff:Tidal Breath Return boon", "on": "art_fired", "limit": {"cooldown": 2.0},
             "do": [{"refund": {"share": 0.18}}]},
            {"id": "eff:Tidal Breath Return cost", "on": "always",
             "do": [{"mod": {"hregen_inc": -15}}]},
        ],
    ),
    "Overflowing Qi Crown": _dao_eff(
        "khai_khi",
        "When linh lực overflows, convert the surge into an 8% max-health shield for 5 s and +15% damage for 3 s (once per 4 s); evade chance is reduced by 15%.",
        [
            {"id": "eff:Overflowing Qi Crown boon", "on": "overflow", "limit": {"cooldown": 4.0},
             "do": [{"shield": {"share": 0.08, "for": 5}},
                    {"mod": {"dmg_more": 15, "for": 3}}]},
            {"id": "eff:Overflowing Qi Crown cost", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),

    # === 185. kinh_mach ===
    "Twelve-Channel Flow": _dao_eff(
        "kinh_mach",
        "Gain +15% art speed and +10% linh lực regeneration.",
        [{"id": "eff:Twelve-Channel Flow", "on": "always", "do": [{"mod": {"art_speed": 15, "regen": 10}}]}],
    ),
    "Open Channel": _dao_eff(
        "kinh_mach",
        "+8% art speed.",
        [{"id": "eff:Open Channel", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Smooth Conduction": _dao_eff(
        "kinh_mach",
        "-6% art linh lực cost.",
        [{"id": "eff:Smooth Conduction", "on": "always", "do": [{"mod": {"cost_red": 0.06}}]}],
    ),
    "Extraordinary Vessel Guard": _dao_eff(
        "kinh_mach",
        "+18% status resistance and +15% timer resistance.",
        [{"id": "eff:Extraordinary Vessel Guard", "on": "always", "do": [{"mod": {"status_resist": 18, "timer_resist": 15}}]}],
    ),
    "Anti-Seal": _dao_eff(
        "kinh_mach",
        "+12% status resistance.",
        [{"id": "eff:Anti-Seal", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Steady Vessel": _dao_eff(
        "kinh_mach",
        "+8% all resistances.",
        [{"id": "eff:Steady Vessel", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Collateral Relay": _dao_eff(
        "kinh_mach",
        "Every 4 basic hits grant +12% art speed for 3 s (once per 3 s).",
        [
            {"id": "eff:Collateral Relay cnt", "on": "hit_landed", "filter": {"kind": "basic"},
             "do": [{"counter": {"id": "kinh_mach_relay", "add": 1}}]},
            {"id": "eff:Collateral Relay proc", "on": "hit_landed", "limit": {"cooldown": 3.0},
             "if": [{"read": "own.counter.kinh_mach_relay", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "kinh_mach_relay", "set": 0}},
                    {"mod": {"art_speed": 12, "for": 3}}]},
        ],
        counters=[{"id": "kinh_mach_relay", "cap": 4}],
    ),
    "Quick Impulse": _dao_eff(
        "kinh_mach",
        "+8% basic speed.",
        [{"id": "eff:Quick Impulse", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Pierce Node": _dao_eff(
        "kinh_mach",
        "+8% pierce.",
        [{"id": "eff:Pierce Node", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Microcosmic Orbit": _dao_eff(
        "kinh_mach",
        "When an art batch ends, restore 2.5% max linh lực and gain +8% all resistances for 3 s.",
        [{"id": "eff:Microcosmic Orbit", "on": "batch_ended",
          "do": [{"gain_qi": {"share": 0.025}},
                 {"mod": {"resist": 8, "for": 3}}]}],
    ),
    "Closed Loop": _dao_eff(
        "kinh_mach",
        "+10% linh lực regeneration.",
        [{"id": "eff:Closed Loop", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Meridian Clearance": _world_eff(
        "kinh_mach",
        "+8% cultivation speed in seclusion.",
        "seclusion",
    ),
    "Unblocked Conduit": _dao_eff(
        "kinh_mach",
        "Every 6 s, cleanse 1 debuff and gain +10% art speed for 3 s.",
        [{"id": "eff:Unblocked Conduit", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"mod": {"art_speed": 10, "for": 3}}]}],
    ),
    "Delay Resistance": _dao_eff(
        "kinh_mach",
        "+12% timer resistance.",
        [{"id": "eff:Delay Resistance", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Fluid Release": _dao_eff(
        "kinh_mach",
        "-8% art linh lực cost.",
        [{"id": "eff:Fluid Release", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Unsealed Eight Vessels": _dao_eff(
        "kinh_mach",
        "Immune to Sealed Meridian and Qi Disruption; gain +18% status resistance; crit damage is reduced by 12%.",
        [{"id": "eff:Unsealed Eight Vessels", "on": "always",
          "do": [{"mod": {"status_resist": 18, "crit_mult": -12}}]}],
    ),
    "Great Microcosmic Orbit": _dao_eff(
        "kinh_mach",
        "Every time an art batch ends, cleanse 1 debuff and restore 4% max linh lực; block rating is reduced by 12.",
        [
            {"id": "eff:Great Microcosmic Orbit boon", "on": "batch_ended",
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                    {"gain_qi": {"share": 0.04}}]},
            {"id": "eff:Great Microcosmic Orbit cost", "on": "always",
             "do": [{"mod": {"block": -12}}]},
        ],
    ),
    "Lightning Meridian Conduit": _dao_eff(
        "kinh_mach",
        "Gain +25% art speed and +30% timer resistance; max health is reduced by 12%.",
        [{"id": "eff:Lightning Meridian Conduit", "on": "always",
          "do": [{"mod": {"art_speed": 25, "timer_resist": 30, "L3": -12}}]}],
    ),

    # === 186. ngu_tang ===
    "Steady Heart Temple": _dao_eff(
        "ngu_tang",
        "Gain +12% max health and +12% healing taken.",
        [{"id": "eff:Steady Heart Temple", "on": "always", "do": [{"mod": {"L3": 12, "heal_taken": 12}}]}],
    ),
    "Robust Blood": _dao_eff(
        "ngu_tang",
        "+8% max health.",
        [{"id": "eff:Robust Blood", "on": "always", "do": [{"mod": {"L3": 8}}]}],
    ),
    "Calm Pulse": _dao_eff(
        "ngu_tang",
        "+10% status resistance.",
        [{"id": "eff:Calm Pulse", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Liver-Spleen Purification": _dao_eff(
        "ngu_tang",
        "Every 6 s, cleanse 1 debuff and restore 2% max health.",
        [{"id": "eff:Liver-Spleen Purification", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"heal": {"share": 0.02}}]}],
    ),
    "Visceral Antitoxin": _world_eff(
        "ngu_tang",
        "+15% dan toxicity resistance.",
        "alchemy",
    ),
    "Nurtured Spleen": _dao_eff(
        "ngu_tang",
        "+12% health regeneration.",
        [{"id": "eff:Nurtured Spleen", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Lung-Kidney Wellspring": _dao_eff(
        "ngu_tang",
        "While below 60% health, gain +40% health regeneration and +12% all resistances.",
        [{"id": "eff:Lung-Kidney Wellspring", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
          "do": [{"mod": {"hregen_inc": 40, "resist": 12}}]}],
    ),
    "Replenish Origin": _dao_eff(
        "ngu_tang",
        "+15% health regeneration.",
        [{"id": "eff:Replenish Origin", "on": "always", "do": [{"mod": {"hregen_inc": 15}}]}],
    ),
    "Enduring Longevity": _dao_eff(
        "ngu_tang",
        "+8% healing taken.",
        [{"id": "eff:Enduring Longevity", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}],
    ),
    "Hardened Viscera": _dao_eff(
        "ngu_tang",
        "+10% damage dampening and +18% tick damage reduction.",
        [{"id": "eff:Hardened Viscera", "on": "always", "do": [{"mod": {"dampen_taken": 10, "tick_block": 18}}]}],
    ),
    "Dense Frame": _dao_eff(
        "ngu_tang",
        "+10% defense.",
        [{"id": "eff:Dense Frame", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Injury Guard": _dao_eff(
        "ngu_tang",
        "+8% all resistances.",
        [{"id": "eff:Injury Guard", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Five-Organ Circulation": _dao_eff(
        "ngu_tang",
        "Every 3 pulses build 1 Harmony stack (cap 5); at 5 stacks, consume them to heal 5% max health and gain a 5% max-health shield for 4 s.",
        [
            {"id": "eff:Five-Organ Circulation cnt", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "ngu_tang_harmony", "add": 1}}]},
            {"id": "eff:Five-Organ Circulation proc", "on": "pulse",
             "if": [{"read": "own.counter.ngu_tang_harmony", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "ngu_tang_harmony", "set": 0}},
                    {"heal": {"share": 0.05}},
                    {"shield": {"share": 0.05, "for": 4}}]},
        ],
        counters=[{"id": "ngu_tang_harmony", "cap": 5}],
    ),
    "Gentle Care": _world_eff(
        "ngu_tang",
        "+10% pill effect.",
        "alchemy",
    ),
    "Inner Rest": _world_eff(
        "ngu_tang",
        "+10% post-fight vitality recovery.",
        "post_fight",
    ),
    "Five-Temple Iron Viscera": _dao_eff(
        "ngu_tang",
        "Tick damage taken is reduced by 30% and no single hit can exceed 28% of your max health; evade chance is reduced by 15%.",
        [{"id": "eff:Five-Temple Iron Viscera", "on": "always",
          "do": [{"mod": {"tick_block": 30, "max_hit_hp_share": 0.28, "evade": -15}}]}],
    ),
    "Pure Visceral Detoxification": _dao_eff(
        "ngu_tang",
        "Every 4 s, cleanse 1 debuff and heal 2.5% max health; attack damage is reduced by 15%.",
        [
            {"id": "eff:Pure Visceral Detoxification boon", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                    {"heal": {"share": 0.025}}]},
            {"id": "eff:Pure Visceral Detoxification cost", "on": "always",
             "do": [{"mod": {"L1": -15}}]},
        ],
    ),
    "Five-Organ Resonance": _dao_eff(
        "ngu_tang",
        "Every 5 pulses, heal 5% max health, restore 5% max linh lực, and gain +12% all resistances for 4 s; art speed is reduced by 12%.",
        [
            {"id": "eff:Five-Organ Resonance boon", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"heal": {"share": 0.05}},
                    {"gain_qi": {"share": 0.05}},
                    {"mod": {"resist": 12, "for": 4}}]},
            {"id": "eff:Five-Organ Resonance cost", "on": "always",
             "do": [{"mod": {"art_speed": -12}}]},
        ],
    ),

    # === 187. than_thong ===
    "Grand Artistry Seal": _dao_eff(
        "than_thong",
        "Your arts deal +18% more damage.",
        [{"id": "eff:Grand Artistry Seal", "on": "always", "filter": {"kind": "art"},
          "do": [{"mod": {"dmg_more": 18}}]}],
    ),
    "Charged Release": _dao_eff(
        "than_thong",
        "+10% attack.",
        [{"id": "eff:Charged Release", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Pure Affinity": _dao_eff(
        "than_thong",
        "+10% element affinity.",
        [{"id": "eff:Pure Affinity", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Miraculous Aftershock": _dao_eff(
        "than_thong",
        "When you fire an art, unleash a secondary aftershock hit (c_trig 0.35, once per 3 s).",
        [{"id": "eff:Miraculous Aftershock", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Concussive Wave": _dao_eff(
        "than_thong",
        "+8% pierce.",
        [{"id": "eff:Concussive Wave", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Lingering Force": _dao_eff(
        "than_thong",
        "+12% crit damage.",
        [{"id": "eff:Lingering Force", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Cast-Ward Bastion": _dao_eff(
        "than_thong",
        "When you fire an art, gain a 4% max-health ward shield for 3 s (once per 4 s).",
        [{"id": "eff:Cast-Ward Bastion", "on": "art_fired", "limit": {"cooldown": 4.0},
          "do": [{"shield": {"share": 0.04, "for": 3}}]}],
    ),
    "Extended Cast Ward": _dao_eff(
        "than_thong",
        "+15% cast ward duration.",
        [{"id": "eff:Extended Cast Ward", "on": "always", "do": [{"mod": {"cast_ward_dur": 15}}]}],
    ),
    "Deep Qi Reserve": _dao_eff(
        "than_thong",
        "+10% max linh lực.",
        [{"id": "eff:Deep Qi Reserve", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Prismatic Penetration": _dao_eff(
        "than_thong",
        "+14% resistance penetration and +10% ward bypass.",
        [{"id": "eff:Prismatic Penetration", "on": "always", "do": [{"mod": {"pen": 14, "bypass": 10}}]}],
    ),
    "Fluid Aspect": _dao_eff(
        "than_thong",
        "+10% resistance penetration.",
        [{"id": "eff:Fluid Aspect", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Law Comprehension": _world_eff(
        "than_thong",
        "+8% technique mastery gain.",
        "technique_mastery",
    ),
    "Heavenly Might Shock": _dao_eff(
        "than_thong",
        "Your arts apply 1 Pressed stack for 3 s (once per 3 s) and gain +10% art speed.",
        [
            {"id": "eff:Heavenly Might Shock spd", "on": "always", "do": [{"mod": {"art_speed": 10}}]},
            {"id": "eff:Heavenly Might Shock deb", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Quickened Seal": _dao_eff(
        "than_thong",
        "+8% art speed.",
        [{"id": "eff:Quickened Seal", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Majestic Crit": _dao_eff(
        "than_thong",
        "+12% crit damage.",
        [{"id": "eff:Majestic Crit", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Sovereign Miraculous Seal": _dao_eff(
        "than_thong",
        "Your arts deal +30% more damage and gain +15% resistance penetration; arts cost +20% more linh lực.",
        [
            {"id": "eff:Sovereign Miraculous Seal art", "on": "always", "filter": {"kind": "art"},
             "do": [{"mod": {"dmg_more": 30, "pen": 15}}]},
            {"id": "eff:Sovereign Miraculous Seal cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.20}}]},
        ],
    ),
    "Twin-Echo Heavenly Discharge": _dao_eff(
        "than_thong",
        "Firing an art unleashes a secondary shockwave hit (c_trig 0.55, once per 3 s); basic hits deal 25% less damage.",
        [
            {"id": "eff:Twin-Echo Heavenly Discharge boon", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c_trig": 0.55}}]},
            {"id": "eff:Twin-Echo Heavenly Discharge cost", "on": "always", "filter": {"kind": "basic"},
             "do": [{"mod": {"dmg_more": -25}}]},
        ],
    ),
    "Nine-Heavens Transmutation": _dao_eff(
        "than_thong",
        "Your damage automatically converts to the foe's least resisted element; defense is reduced by 15%.",
        [{"id": "eff:Nine-Heavens Transmutation", "on": "always",
          "do": [{"mod": {"convert_least_resisted": True, "L2": -15}}]}],
    ),

    # === 188. van_phap ===
    "Versatile Cadence": _dao_eff(
        "van_phap",
        "+12% art speed and +12% accuracy.",
        [{"id": "eff:Versatile Cadence", "on": "always", "do": [{"mod": {"art_speed": 12, "acc": 12}}]}],
    ),
    "Broad Familiarity": _dao_eff(
        "van_phap",
        "+8% art speed.",
        [{"id": "eff:Broad Familiarity", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Precise Execution": _dao_eff(
        "van_phap",
        "+10% accuracy.",
        [{"id": "eff:Precise Execution", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Elemental Alternation": _dao_eff(
        "van_phap",
        "Every 2 arts fired, gain 1 random elemental buff stack (Fire, Water, or Wood) for 5 s.",
        [
            {"id": "eff:Elemental Alternation cnt", "on": "art_fired",
             "do": [{"counter": {"id": "van_phap_alt", "add": 1}}]},
            {"id": "eff:Elemental Alternation proc", "on": "art_fired",
             "if": [{"read": "own.counter.van_phap_alt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "van_phap_alt", "set": 0}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}}]},
        ],
        counters=[{"id": "van_phap_alt", "cap": 2}],
    ),
    "Phase Insight": _dao_eff(
        "van_phap",
        "+10% element affinity.",
        [{"id": "eff:Phase Insight", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Change Stance": _dao_eff(
        "van_phap",
        "+8% resistance penetration.",
        [{"id": "eff:Change Stance", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "Layered Method Mastery": _dao_eff(
        "van_phap",
        "+15% stack effect and +15% stack duration.",
        [{"id": "eff:Layered Method Mastery", "on": "always", "do": [{"mod": {"stack_more": 15, "stack_dur": 15}}]}],
    ),
    "Reinforced Stacks": _dao_eff(
        "van_phap",
        "+10% stack effect.",
        [{"id": "eff:Reinforced Stacks", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Sustained Stacks": _dao_eff(
        "van_phap",
        "+12% stack duration.",
        [{"id": "eff:Sustained Stacks", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Read and Counter": _dao_eff(
        "van_phap",
        "When the foe fires an art, gain +12% damage and +10% accuracy for 3 s (once per 3 s).",
        [{"id": "eff:Read and Counter", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"dmg_more": 12, "acc": 10, "for": 3}}]}],
    ),
    "Expose the Gap": _dao_eff(
        "van_phap",
        "+8% pierce.",
        [{"id": "eff:Expose the Gap", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Quick Comprehension": _world_eff(
        "van_phap",
        "+3 comprehension (ngộ tính).",
        "character_sheet",
    ),
    "Ten-Thousand Streams Converge": _dao_eff(
        "van_phap",
        "Each art fired grants 1 Convergence stack (cap 5, +3% damage each); at 5 stacks, consume them to deal +25% damage on your next art.",
        [
            {"id": "eff:Ten-Thousand Streams Converge add", "on": "art_fired",
             "do": [{"counter": {"id": "van_phap_conv", "add": 1}}]},
            {"id": "eff:Ten-Thousand Streams Converge mod", "on": "always",
             "scale": {"read": "own.counter.van_phap_conv", "per": 1, "cap": 5},
             "do": [{"mod": {"dmg_more": 3}}]},
            {"id": "eff:Ten-Thousand Streams Converge burst", "on": "art_fired",
             "if": [{"read": "own.counter.van_phap_conv", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "van_phap_conv", "set": 0}},
                    {"mod": {"dmg_more": 25, "for": 2}}]},
        ],
        counters=[{"id": "van_phap_conv", "cap": 5}],
    ),
    "Merged Current": _dao_eff(
        "van_phap",
        "+8% attack.",
        [{"id": "eff:Merged Current", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Broad Study": _world_eff(
        "van_phap",
        "+10% technique learning speed.",
        "technique_learn",
    ),
    "Myriad-Layer Mastery": _dao_eff(
        "van_phap",
        "Each art fired grants 1 Myriad stack (cap 8, +4% damage and +3% resistance penetration each); basic attack speed is reduced by 15%.",
        [
            {"id": "eff:Myriad-Layer Mastery add", "on": "art_fired",
             "do": [{"counter": {"id": "van_phap_myriad", "add": 1}}]},
            {"id": "eff:Myriad-Layer Mastery mod", "on": "always",
             "scale": {"read": "own.counter.van_phap_myriad", "per": 1, "cap": 8},
             "do": [{"mod": {"dmg_more": 4, "pen": 3}}]},
            {"id": "eff:Myriad-Layer Mastery cost", "on": "always",
             "do": [{"mod": {"basic_speed": -15}}]},
        ],
        counters=[{"id": "van_phap_myriad", "cap": 8, "growing": True}],
    ),
    "Five-Phase Alternation": _dao_eff(
        "van_phap",
        "Every 3 arts fired, gain 1 stack each of Fire, Water, and Wood buffs for 6 s; block rating is reduced by 15.",
        [
            {"id": "eff:Five-Phase Alternation cnt", "on": "art_fired",
             "do": [{"counter": {"id": "van_phap_five", "add": 1}}]},
            {"id": "eff:Five-Phase Alternation proc", "on": "art_fired",
             "if": [{"read": "own.counter.van_phap_five", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "van_phap_five", "set": 0}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "fire", "n": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]},
            {"id": "eff:Five-Phase Alternation cost", "on": "always",
             "do": [{"mod": {"block": -15}}]},
        ],
        counters=[{"id": "van_phap_five", "cap": 3}],
    ),
    "Mirror of Ten Thousand Arts": _dao_eff(
        "van_phap",
        "When the foe fires an art, gain +20% evade and +15% art speed for 3 s (once per 4 s); max health is reduced by 12%.",
        [
            {"id": "eff:Mirror of Ten Thousand Arts boon", "on": "foe_art_fired", "limit": {"cooldown": 4.0},
             "do": [{"mod": {"evade": 20, "art_speed": 15, "for": 3}}]},
            {"id": "eff:Mirror of Ten Thousand Arts cost", "on": "always",
             "do": [{"mod": {"L3": -12}}]},
        ],
    ),

    # === 189. chan_gia ===
    "Water-Moon Decoy": _dao_eff(
        "chan_gia",
        "At fight start and every 14 s, spawn 1 Phantom Decoy (up to 1).",
        [
            {"id": "eff:Water-Moon Decoy start", "on": "fight_start",
             "do": [{"decoy": {"n": 1, "cap": 1}}]},
            {"id": "eff:Water-Moon Decoy pulse", "on": "pulse", "limit": {"cooldown": 14.0},
             "do": [{"decoy": {"n": 1, "cap": 1}}]},
        ],
    ),
    "Elusive Step": _dao_eff(
        "chan_gia",
        "+6% evade.",
        [{"id": "eff:Elusive Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Mirage Shroud": _world_eff(
        "chan_gia",
        "+3 stealth.",
        "character_sheet",
    ),
    "Shattered-Decoy Counter": _dao_eff(
        "chan_gia",
        "Whenever a decoy is struck, fire a free counter hit (c_trig 0.35, once per 2 s).",
        [{"id": "eff:Shattered-Decoy Counter", "on": "decoy_struck", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c_trig": 0.35}}]}],
    ),
    "Feint Strike": _dao_eff(
        "chan_gia",
        "+8% attack.",
        [{"id": "eff:Feint Strike", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Second Wind Strike": _dao_eff(
        "chan_gia",
        "+10% accuracy.",
        [{"id": "eff:Second Wind Strike", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "True Sight Pierce": _dao_eff(
        "chan_gia",
        "+15% accuracy and +12% resistance penetration.",
        [{"id": "eff:True Sight Pierce", "on": "always", "do": [{"mod": {"acc": 15, "pen": 12}}]}],
    ),
    "See Through Mirage": _dao_eff(
        "chan_gia",
        "+12% accuracy.",
        [{"id": "eff:See Through Mirage", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Discernment": _dao_eff(
        "chan_gia",
        "+10% resistance penetration.",
        [{"id": "eff:Discernment", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Bewildering Mirage": _dao_eff(
        "chan_gia",
        "When you evade an attack, apply 1 Blinded stack to the attacker for 3 s (once per 2 s).",
        [{"id": "eff:Bewildering Mirage", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]}],
    ),
    "Veiling Mist": _dao_eff(
        "chan_gia",
        "Your crits apply 1 Off-Guard stack for 3 s (once per 3 s).",
        [{"id": "eff:Veiling Mist", "on": "crit", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Slippery Shadow": _dao_eff(
        "chan_gia",
        "+10% timer resistance.",
        [{"id": "eff:Slippery Shadow", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "True-Form Ambush": _dao_eff(
        "chan_gia",
        "Deal +18% more damage against Blinded or Off-Guard foes.",
        [{"id": "eff:True-Form Ambush", "on": "always",
          "filter": {"status": ["blinded", "off_guard"]},
          "do": [{"mod": {"dmg_more": 18}}]}],
    ),
    "True Edge": _dao_eff(
        "chan_gia",
        "+12% crit damage.",
        [{"id": "eff:True Edge", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Shadow Travel": _world_eff(
        "chan_gia",
        "+10% escape chance.",
        "travel",
    ),
    "Shattering Mirror Decoy": _dao_eff(
        "chan_gia",
        "Start each fight with 2 Phantom Decoys; whenever a decoy is struck, fire a free counter hit (c_trig 0.50); max health is reduced by 15%.",
        [
            {"id": "eff:Shattering Mirror Decoy start", "on": "fight_start",
             "do": [{"decoy": {"n": 2, "cap": 2}}]},
            {"id": "eff:Shattering Mirror Decoy counter", "on": "decoy_struck",
             "do": [{"free_hit": {"c_trig": 0.50}}]},
            {"id": "eff:Shattering Mirror Decoy cost", "on": "always",
             "do": [{"mod": {"L3": -15}}]},
        ],
    ),
    "Falsehood Made Real": _dao_eff(
        "chan_gia",
        "When your attack is evaded, immediately land a guaranteed true-strike follow-up (c_trig 0.45, once per 2 s); block rating is reduced by 15.",
        [
            {"id": "eff:Falsehood Made Real boon", "on": "was_evaded", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.45}}]},
            {"id": "eff:Falsehood Made Real cost", "on": "always",
             "do": [{"mod": {"block": -15}}]},
        ],
    ),
    "Truth Pierces Illusion": _dao_eff(
        "chan_gia",
        "Hits against Blinded or Off-Guard foes gain +30% crit damage and ignore block; damage dampening is reduced by 15%.",
        [
            {"id": "eff:Truth Pierces Illusion boon", "on": "always",
             "filter": {"status": ["blinded", "off_guard"]},
             "do": [{"mod": {"crit_mult": 30, "ignore_block": True}}]},
            {"id": "eff:Truth Pierces Illusion cost", "on": "always",
             "do": [{"mod": {"dampen_taken": -15}}]},
        ],
    ),

    # === 190. thai_so ===
    "Primordial Opening Haste": _dao_eff(
        "thai_so",
        "Gain +25% opening haste at the start of combat.",
        [{"id": "eff:Primordial Opening Haste", "on": "always", "do": [{"mod": {"opening_haste": 25}}]}],
    ),
    "Dawn's First Ray": _dao_eff(
        "thai_so",
        "+8% art speed.",
        [{"id": "eff:Dawn's First Ray", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Opening Step": _dao_eff(
        "thai_so",
        "+8% basic speed.",
        [{"id": "eff:Opening Step", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Pre-Heaven Cost Reduction": _dao_eff(
        "thai_so",
        "Your first 2 arts in each fight cost 25% less linh lực.",
        [
            {"id": "eff:Pre-Heaven Cost Reduction cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thai_so_cost2", "add": 1}}]},
            {"id": "eff:Pre-Heaven Cost Reduction mod", "on": "always",
             "if": [{"read": "own.counter.thai_so_cost2", "op": "<", "value": 2}],
             "do": [{"mod": {"cost_red": 0.25}}]},
        ],
        counters=[{"id": "thai_so_cost2", "cap": 2}],
    ),
    "Pure Qi": _dao_eff(
        "thai_so",
        "-8% art linh lực cost.",
        [{"id": "eff:Pure Qi", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Origin Vessel": _dao_eff(
        "thai_so",
        "+10% max linh lực.",
        [{"id": "eff:Origin Vessel", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Origin Point First Strike": _dao_eff(
        "thai_so",
        "At fight start, gain +20% crit chance and +15% damage for 8 s.",
        [{"id": "eff:Origin Point First Strike", "on": "fight_start",
          "do": [{"mod": {"crit": 20, "dmg_more": 15, "for": 8}}]}],
    ),
    "Opening Edge": _dao_eff(
        "thai_so",
        "+8% crit chance.",
        [{"id": "eff:Opening Edge", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Dawn Might": _dao_eff(
        "thai_so",
        "+8% attack.",
        [{"id": "eff:Dawn Might", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Primordial Opening Ward": _dao_eff(
        "thai_so",
        "At fight start, gain a 7% max-health ward shield for 6 s.",
        [{"id": "eff:Primordial Opening Ward", "on": "fight_start",
          "do": [{"shield": {"share": 0.07, "for": 6}}]}],
    ),
    "Dawn Halo": _dao_eff(
        "thai_so",
        "+10% ward efficiency.",
        [{"id": "eff:Dawn Halo", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Pure Breath": _dao_eff(
        "thai_so",
        "+10% linh lực regeneration.",
        [{"id": "eff:Pure Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Dawn Momentum": _dao_eff(
        "thai_so",
        "Your first 3 arts in combat each grant +10% art speed for 4 s.",
        [
            {"id": "eff:Dawn Momentum cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thai_so_mom3", "add": 1}}]},
            {"id": "eff:Dawn Momentum proc", "on": "art_fired",
             "if": [{"read": "own.counter.thai_so_mom3", "op": "<=", "value": 3}],
             "do": [{"mod": {"art_speed": 10, "for": 4}}]},
        ],
        counters=[{"id": "thai_so_mom3", "cap": 4}],
    ),
    "Dawn Providence": _world_eff(
        "thai_so",
        "+12% co duyên.",
        "events",
    ),
    "Dawn Stillness": _world_eff(
        "thai_so",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Primordial Dawn Acceleration": _dao_eff(
        "thai_so",
        "Gain +45% opening haste and +30% art speed during the first 10 s of combat; after 15 s of combat, take +12% more damage.",
        [
            {"id": "eff:Primordial Dawn Acceleration haste", "on": "always",
             "do": [{"mod": {"opening_haste": 45}}]},
            {"id": "eff:Primordial Dawn Acceleration start", "on": "fight_start",
             "do": [{"mod": {"art_speed": 30, "for": 10}}]},
            {"id": "eff:Primordial Dawn Acceleration late", "on": "pulse", "limit": {"cooldown": 15.0},
             "do": [{"counter": {"id": "thai_so_late", "set": 1}}]},
            {"id": "eff:Primordial Dawn Acceleration cost", "on": "always",
             "if": [{"read": "own.counter.thai_so_late", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": -12}}]},
        ],
        counters=[{"id": "thai_so_late", "cap": 1}],
    ),
    "Pre-Heaven Costless Cycle": _dao_eff(
        "thai_so",
        "Your first 3 arts in each fight cost 40% less linh lực and grant a 6% max-health shield for 4 s; max linh lực is reduced by 12%.",
        [
            {"id": "eff:Pre-Heaven Costless Cycle cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thai_so_cycle3", "add": 1}}]},
            {"id": "eff:Pre-Heaven Costless Cycle red", "on": "always",
             "if": [{"read": "own.counter.thai_so_cycle3", "op": "<", "value": 3}],
             "do": [{"mod": {"cost_red": 0.40}}]},
            {"id": "eff:Pre-Heaven Costless Cycle shd", "on": "art_fired",
             "if": [{"read": "own.counter.thai_so_cycle3", "op": "<=", "value": 3}],
             "do": [{"shield": {"share": 0.06, "for": 4}}]},
            {"id": "eff:Pre-Heaven Costless Cycle cost", "on": "always",
             "do": [{"mod": {"L4": -12}}]},
        ],
        counters=[{"id": "thai_so_cycle3", "cap": 4}],
    ),
    "First-Strike Origin Seal": _dao_eff(
        "thai_so",
        "Your first art fired in combat deals +50% more damage and is a guaranteed crit; health regeneration is reduced by 15%.",
        [
            {"id": "eff:First-Strike Origin Seal cnt", "on": "art_fired",
             "do": [{"counter": {"id": "thai_so_first1", "add": 1}}]},
            {"id": "eff:First-Strike Origin Seal mod", "on": "always",
             "if": [{"read": "own.counter.thai_so_first1", "op": "==", "value": 0}],
             "do": [{"mod": {"dmg_more": 50, "sure_crit": True}}]},
            {"id": "eff:First-Strike Origin Seal cost", "on": "always",
             "do": [{"mod": {"hregen_inc": -15}}]},
        ],
        counters=[{"id": "thai_so_first1", "cap": 1}],
    ),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "cuc_canh": {
        "name": "Cực Cảnh Đạo",
        "title": "Cực Hạn Bộc Phát",
        "gloss": "Đạo của Cực Cảnh",
        "summary": "Vượt ngưỡng nhiệt huyết, đánh đổi phòng ngự mỏng manh lấy bạo kích và sát thương bùng nổ.",
    },
    "khai_khi": {
        "name": "Khai Khí Đạo",
        "title": "Khí Hải Sinh Sinh",
        "gloss": "Đạo của Khai Khí",
        "summary": "Mở rộng biển linh lực vô biên, hít thở thu hồi khí tức sau mỗi đợt bộc phát.",
    },
    "kinh_mach": {
        "name": "Kinh Mạch Đạo",
        "title": "Bát Mạch Thông Thiên",
        "gloss": "Đạo của Kinh Mạch",
        "summary": "Kinh lạc thông suốt không thể phong bế, giúp luân chuyển chiêu thức mượt mà liên tục.",
    },
    "ngu_tang": {
        "name": "Ngũ Tạng Đạo",
        "title": "Ngũ Phủ Kim Chung",
        "gloss": "Đạo của Ngũ Tạng",
        "summary": "Điều hòa năm tạng nội thân như điện thờ kiên cố, tăng cường sinh lực và kháng nội thương.",
    },
    "than_thong": {
        "name": "Thần Thông Đạo",
        "title": "Thần Thông Quảng Đại",
        "gloss": "Đạo của Thần Thông",
        "summary": "Gia cường những tuyệt kỹ tiêu hao lớn với dư chấn hủy diệt sau mỗi lần thi triển.",
    },
    "van_phap": {
        "name": "Vạn Pháp Đạo",
        "title": "Vạn Pháp Quy Nhất",
        "gloss": "Đạo của Vạn Pháp",
        "summary": "Tôn vinh việc luân chuyển đa dạng chiêu thức ngũ hành và võ kỹ để tích lũy tinh thông.",
    },
    "chan_gia": {
        "name": "Chân Giả Đạo",
        "title": "Chân Giả Tương Hoán",
        "gloss": "Đạo của Chân Giả",
        "summary": "Phân thân huyễn ảnh vỡ vụn phản kích và biến đòn đánh hụt thành chân kích.",
    },
    "thai_so": {
        "name": "Thái Sơ Đạo",
        "title": "Thái Sơ Khai Nguyên",
        "gloss": "Đạo của Thái Sơ",
        "summary": "Khởi đầu bình minh thái sơ nơi vòng chiêu thức đầu tiên vận hành thần tốc và tiết kiệm linh lực.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "cuc_canh": {
        "name": "Cực Cảnh Đạo",
        "title": "Extreme Limit Overdrive",
        "gloss": "Way of the Extreme Limit",
        "summary": "High-heat overdrive trading thin defensive margin for explosive crit and damage windows.",
    },
    "khai_khi": {
        "name": "Khai Khí Đạo",
        "title": "Boundless Qi Sea",
        "gloss": "Way of Primal Breath",
        "summary": "Boundless linh lực reserves, breathing back spent qi after every burst.",
    },
    "kinh_mach": {
        "name": "Kinh Mạch Đạo",
        "title": "Eight Vessels Unsealed",
        "gloss": "Way of Meridian Architecture",
        "summary": "Unstoppable qi conduits immune to sealed meridians, driving smooth art cycling.",
    },
    "ngu_tang": {
        "name": "Ngũ Tạng Đạo",
        "title": "Five-Temple Golden Bell",
        "gloss": "Way of the Five Viscera",
        "summary": "Internal five-organ temple harmony hardening vitality and internal injury resilience.",
    },
    "than_thong": {
        "name": "Thần Thông Đạo",
        "title": "Grand Miraculous Arts",
        "gloss": "Way of Miraculous Arts",
        "summary": "Supercharging expensive signature arts with devastating secondary discharges.",
    },
    "van_phap": {
        "name": "Vạn Pháp Đạo",
        "title": "Myriad Methods as One",
        "gloss": "Way of Myriad Methods",
        "summary": "Rewarding varied elemental and physical art alternation with rising multi-layer mastery.",
    },
    "chan_gia": {
        "name": "Chân Giả Đạo",
        "title": "Truth & Falsehood Swapped",
        "gloss": "Way of Truth & Falsehood",
        "summary": "Spawning shattering decoys and turning missed or evaded hits real.",
    },
    "thai_so": {
        "name": "Thái Sơ Đạo",
        "title": "Nascent Dawn Opening",
        "gloss": "Way of the First Origin",
        "summary": "Nascent dawn opening where the first art cycle runs accelerated and cost-reduced.",
    },
}

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # cuc_canh
    "Limit-Break Overdrive": {
        "name": "Thiêu Thân Nhập Cực",
        "summary": "Mỗi chiêu thức xuất ra tích 1 tầng Nhiệt Cực (tối đa 6, mỗi tầng +4% sát thương và +3% tỷ lệ bạo kích) trong 6 giây.",
    },
    "Apex Edge": {
        "name": "Mũi Nhọn Cực Điểm",
        "summary": "+8% tỷ lệ bạo kích.",
    },
    "Unquenched Heat": {
        "name": "Lửa Giận Bất Tắt",
        "summary": "+10% công kích.",
    },
    "Razor Margin Surge": {
        "name": "Sinh Tử Nhất Tuyến",
        "summary": "Khi sinh lực dưới 55%, nhận +22% sát thương và +12% tốc độ chiêu thức.",
    },
    "Desperate Stance": {
        "name": "Thế Hiểm",
        "summary": "+15% sát thương bạo kích khi sinh lực dưới 60%.",
    },
    "Breakthrough Brink": {
        "name": "Chí Mạng Đột Phá",
        "summary": "+8% tập trung khi đột phá.",
    },
    "Threshold Armor Shatter": {
        "name": "Phá Hạn Xuyên Giáp",
        "summary": "Đòn bạo kích nhận +15% xuyên giáp và +15% xuyên kháng.",
    },
    "Strike the Fracture": {
        "name": "Đánh Vào Kẽ Nứt",
        "summary": "+10% xuyên giáp.",
    },
    "Compressed Force": {
        "name": "Sức Nén Cực Đại",
        "summary": "+12% sát thương bạo kích.",
    },
    "Blood-Fueled Overclock": {
        "name": "Nhiên Huyết Đổi Tốc",
        "summary": "Khi thi triển chiêu thức, đốt 2% sinh lực hiện tại để nhận +18% tốc độ chiêu thức trong 3 giây (tối đa 1 lần mỗi 3 giây).",
    },
    "Quickened Pulse": {
        "name": "Tăng Nhịp",
        "summary": "+8% tốc độ đòn thường.",
    },
    "Radiant Heat": {
        "name": "Hơi Nóng Tỏa Ra",
        "summary": "Đòn bạo kích gây 1 tầng Phơi Bày trong 3 giây (tối đa 1 lần mỗi 2 giây).",
    },
    "Apex Brink Finisher": {
        "name": "Tuyệt Cảnh Đoạt Hồn",
        "summary": "Đánh trúng kẻ địch dưới 35% sinh lực gây thêm +25% sát thương và hồi 2% linh lực tối đa khi bạo kích (tối đa 1 lần mỗi 1,5 giây).",
    },
    "Siphon on Crit": {
        "name": "Hút Khí Bạo Kích",
        "summary": "+10% linh lực khi bạo kích.",
    },
    "Overwhelming Edge": {
        "name": "Áp Đảo Tuyệt Đối",
        "summary": "+10% xuyên kháng.",
    },
    "Overdrive Apex": {
        "name": "Cực Cảnh Bộc Phát",
        "summary": "Khi có từ 4 tầng Nhiệt Cực trở lên, nhận +35% sát thương bạo kích và +20% tốc độ chiêu thức; sinh lực tối đa giảm 15%.",
    },
    "Thin-Line Ascension": {
        "name": "Nhất Tuyến Sinh Tử",
        "summary": "Khi sinh lực dưới 45%, nhận +38% sát thương và +22% tỷ lệ bạo kích; không thể nhận hộ thể và hồi phục nhận vào giảm 20%.",
    },
    "Limit-Break Verdict": {
        "name": "Phá Hạn Nhất Kích",
        "summary": "Mỗi đòn bạo kích thứ 4 chắc chắn bạo kích và gây thêm +30% sát thương; chịu thêm 15% sát thương khi linh lực trên 75%.",
    },
    # khai_khi
    "Tidal Qi Pressure": {
        "name": "Khí Hải Áp Đỉnh",
        "summary": "Khi linh lực trên 65%, nhận +18% sát thương và +10% tốc độ chiêu thức.",
    },
    "Expanded Dantian": {
        "name": "Mở Rộng Đạo Nguyên",
        "summary": "+12% linh lực tối đa.",
    },
    "Full-Breath Might": {
        "name": "Khí Thế Sung Mãn",
        "summary": "+8% công kích.",
    },
    "Rhythmic Qi Inhalation": {
        "name": "Quy Tức Sinh Khí",
        "summary": "Mỗi 4 giây, hồi 4% linh lực tối đa và nhận +20% hồi phục linh lực trong 2 giây.",
    },
    "Deep Breath": {
        "name": "Hơi Thở Sâu",
        "summary": "+15% hồi phục linh lực.",
    },
    "Breath Cultivation": {
        "name": "Điều Tức Tu Luyện",
        "summary": "+4% tốc độ tu luyện.",
    },
    "Post-Burst Qi Return": {
        "name": "Thu Tức Hoàn Nguyên",
        "summary": "Mỗi khi thi triển chiêu thức, hồi 3% linh lực tối đa (tối đa 1 lần mỗi 2 giây).",
    },
    "Trimmed Cost": {
        "name": "Giảm Hao Tán",
        "summary": "-8% tiêu hao linh lực chiêu thức.",
    },
    "Strike Recovery": {
        "name": "Hồi Khí Khi Đánh",
        "summary": "+10% linh lực khi bạo kích.",
    },
    "Overflowing Qi Ward": {
        "name": "Khí Tràn Hộ Thể",
        "summary": "Khi linh lực tràn, nhận hộ thuẫn bằng 5% sinh lực tối đa trong 4 giây (tối đa 1 lần mỗi 4 giây).",
    },
    "Steady Reservoir": {
        "name": "Đạo Nguyên Vững Vàng",
        "summary": "+10% hiệu quả hộ tráo.",
    },
    "Quiet Gathering": {
        "name": "Tụ Linh Tĩnh Thất",
        "summary": "+10% thu hoạch tu vi khi bế quan.",
    },
    "Unbroken Breath Cycle": {
        "name": "Vạn Tức Bất Tuyệt",
        "summary": "Mỗi 3 chiêu thức xuất ra tích 1 tầng Khai Tức (tối đa 5, mỗi tầng +6% hồi phục linh lực và +4% sát thương).",
    },
    "Effortless Release": {
        "name": "Nhẹ Nhàng Xuất Chiêu",
        "summary": "+8% tốc độ chiêu thức.",
    },
    "Clear Breath": {
        "name": "Khí Lưu Thông",
        "summary": "+10% kháng trạng thái khi linh lực trên 50%.",
    },
    "Boundless Dantian Sea": {
        "name": "Khí Hải Vô Biên",
        "summary": "Nhận +20% linh lực tối đa và +25% sát thương khi linh lực trên 70%; tốc độ đòn thường giảm 15%.",
    },
    "Tidal Breath Return": {
        "name": "Hồi Tức Quy Nguyên",
        "summary": "Thi triển chiêu thức hoàn trả 18% lượng linh lực tiêu hao (tối đa 1 lần mỗi 2 giây); hồi phục sinh lực giảm 15%.",
    },
    "Overflowing Qi Crown": {
        "name": "Khai Khí Quán Đỉnh",
        "summary": "Khi linh lực tràn, chuyển hóa thành hộ thuẫn 8% sinh lực tối đa trong 5 giây và +15% sát thương trong 3 giây (tối đa 1 lần mỗi 4 giây); tỷ lệ né tránh giảm 15%.",
    },
    # kinh_mach
    "Twelve-Channel Flow": {
        "name": "Thập Nhị Chính Mạch",
        "summary": "Nhận +15% tốc độ chiêu thức và +10% hồi phục linh lực.",
    },
    "Open Channel": {
        "name": "Mở Đường Khí",
        "summary": "+8% tốc độ chiêu thức.",
    },
    "Smooth Conduction": {
        "name": "Dẫn Khí Êm",
        "summary": "-6% tiêu hao linh lực chiêu thức.",
    },
    "Extraordinary Vessel Guard": {
        "name": "Xung Đới Hộ Mạch",
        "summary": "+18% kháng trạng thái và +15% kháng trì trệ thời gian.",
    },
    "Anti-Seal": {
        "name": "Chống Phong Bế",
        "summary": "+12% kháng trạng thái.",
    },
    "Steady Vessel": {
        "name": "Mạch Vững",
        "summary": "+8% toàn bộ kháng tính.",
    },
    "Collateral Relay": {
        "name": "Lạc Mạch Tương Sinh",
        "summary": "Mỗi 4 đòn thường nhận +12% tốc độ chiêu thức trong 3 giây (tối đa 1 lần mỗi 3 giây).",
    },
    "Quick Impulse": {
        "name": "Phát Kình Nhanh",
        "summary": "+8% tốc độ đòn thường.",
    },
    "Pierce Node": {
        "name": "Đâm Thấu Huyệt",
        "summary": "+8% xuyên giáp.",
    },
    "Microcosmic Orbit": {
        "name": "Tiểu Chu Thiên Tuần Hoàn",
        "summary": "Khi kết thúc một lượt chiêu thức, hồi 2,5% linh lực tối đa và nhận +8% toàn bộ kháng tính trong 3 giây.",
    },
    "Closed Loop": {
        "name": "Vòng Khí Kín",
        "summary": "+10% hồi phục linh lực.",
    },
    "Meridian Clearance": {
        "name": "Đả Thông Kỳ Mạch",
        "summary": "+8% tốc độ tu luyện khi bế quan.",
    },
    "Unblocked Conduit": {
        "name": "Kinh Mạch Thông Sướng",
        "summary": "Mỗi 6 giây, thanh tẩy 1 bất lợi và nhận +10% tốc độ chiêu thức trong 3 giây.",
    },
    "Delay Resistance": {
        "name": "Kháng Trì Trệ",
        "summary": "+12% kháng trì trệ thời gian.",
    },
    "Fluid Release": {
        "name": "Xuất Chiêu Thuận Tay",
        "summary": "-8% tiêu hao linh lực chiêu thức.",
    },
    "Unsealed Eight Vessels": {
        "name": "Bát Mạch Bất Phong",
        "summary": "Miễn nhiễm Phong Bế Kinh Mạch và Loạn Khí; nhận +18% kháng trạng thái; sát thương bạo kích giảm 12%.",
    },
    "Great Microcosmic Orbit": {
        "name": "Đại Chu Thiên Vận Chuyển",
        "summary": "Mỗi khi kết thúc một lượt chiêu thức, thanh tẩy 1 bất lợi và hồi 4% linh lực tối đa; chỉ số đỡ đòn giảm 12.",
    },
    "Lightning Meridian Conduit": {
        "name": "Thông Kinh Đoạn Tắc",
        "summary": "Nhận +25% tốc độ chiêu thức và +30% kháng trì trệ thời gian; sinh lực tối đa giảm 12%.",
    },
    # ngu_tang
    "Steady Heart Temple": {
        "name": "Tâm Hỏa An Định",
        "summary": "Nhận +12% sinh lực tối đa và +12% hồi phục nhận vào.",
    },
    "Robust Blood": {
        "name": "Tráng Huyết",
        "summary": "+8% sinh lực tối đa.",
    },
    "Calm Pulse": {
        "name": "Tĩnh Tâm",
        "summary": "+10% kháng trạng thái.",
    },
    "Liver-Spleen Purification": {
        "name": "Can Tỳ Tương Trợ",
        "summary": "Mỗi 6 giây, thanh tẩy 1 bất lợi và hồi 2% sinh lực tối đa.",
    },
    "Visceral Antitoxin": {
        "name": "Kháng Độc Tạng",
        "summary": "+15% kháng đan độc.",
    },
    "Nurtured Spleen": {
        "name": "Dưỡng Tỳ Vị",
        "summary": "+12% hồi phục sinh lực.",
    },
    "Lung-Kidney Wellspring": {
        "name": "Phế Thận Song Bổ",
        "summary": "Khi sinh lực dưới 60%, nhận +40% hồi phục sinh lực và +12% toàn bộ kháng tính.",
    },
    "Replenish Origin": {
        "name": "Bồi Nguyên",
        "summary": "+15% hồi phục sinh lực.",
    },
    "Enduring Longevity": {
        "name": "Thọ Nguyên Bền Bỉ",
        "summary": "+8% hồi phục nhận vào.",
    },
    "Hardened Viscera": {
        "name": "Nội Tạng Kiên Cố",
        "summary": "+10% giảm sát thương nhận vào và +18% giảm sát thương theo nhịp.",
    },
    "Dense Frame": {
        "name": "Da Dày Xương Chắc",
        "summary": "+10% phòng ngự.",
    },
    "Injury Guard": {
        "name": "Kháng Ngoại Thương",
        "summary": "+8% toàn bộ kháng tính.",
    },
    "Five-Organ Circulation": {
        "name": "Ngũ Tạng Tuần Hoàn",
        "summary": "Mỗi 3 nhịp tích 1 tầng Hòa Khí (tối đa 5); đủ 5 tầng sẽ tiêu hao để hồi 5% sinh lực tối đa và nhận hộ thuẫn 5% sinh lực tối đa trong 4 giây.",
    },
    "Gentle Care": {
        "name": "Điều Dưỡng",
        "summary": "+10% hiệu quả đan dược.",
    },
    "Inner Rest": {
        "name": "An Dưỡng Nội Thân",
        "summary": "+10% hồi phục sinh lực sau giao chiến.",
    },
    "Five-Temple Iron Viscera": {
        "name": "Ngũ Tạng Kim Chung",
        "summary": "Sát thương theo nhịp nhận vào giảm 30% và không đòn đơn nào vượt quá 28% sinh lực tối đa; tỷ lệ né tránh giảm 15%.",
    },
    "Pure Visceral Detoxification": {
        "name": "Thanh Tạng Giải Độc",
        "summary": "Mỗi 4 giây, thanh tẩy 1 bất lợi và hồi 2,5% sinh lực tối đa; công kích giảm 15%.",
    },
    "Five-Organ Resonance": {
        "name": "Ngũ Tạng Cộng Hưởng",
        "summary": "Mỗi 5 nhịp, hồi 5% sinh lực tối đa, hồi 5% linh lực tối đa và nhận +12% toàn bộ kháng tính trong 4 giây; tốc độ chiêu thức giảm 12%.",
    },
    # than_thong
    "Grand Artistry Seal": {
        "name": "Đại Thần Thông Ấn",
        "summary": "Chiêu thức của ngươi gây thêm +18% sát thương.",
    },
    "Charged Release": {
        "name": "Tụ Lực Xuất Chiêu",
        "summary": "+10% công kích.",
    },
    "Pure Affinity": {
        "name": "Linh Tính Thuần Khiết",
        "summary": "+10% tương hợp ngũ hành.",
    },
    "Miraculous Aftershock": {
        "name": "Thần Thông Dư Chấn",
        "summary": "Khi thi triển chiêu thức, phóng ra một đòn dư chấn phụ (hệ số 0,35, tối đa 1 lần mỗi 3 giây).",
    },
    "Concussive Wave": {
        "name": "Sóng Xung Kích",
        "summary": "+8% xuyên giáp.",
    },
    "Lingering Force": {
        "name": "Dư Lực Kéo Dài",
        "summary": "+12% sát thương bạo kích.",
    },
    "Cast-Ward Bastion": {
        "name": "Linh Ấn Hộ Thân",
        "summary": "Khi thi triển chiêu thức, nhận hộ thuẫn bằng 4% sinh lực tối đa trong 3 giây (tối đa 1 lần mỗi 4 giây).",
    },
    "Extended Cast Ward": {
        "name": "Kéo Dài Hộ Tráo",
        "summary": "+15% thời gian hộ tráo khi xuất chiêu.",
    },
    "Deep Qi Reserve": {
        "name": "Đế Khí Thần Thông",
        "summary": "+10% linh lực tối đa.",
    },
    "Prismatic Penetration": {
        "name": "Ngũ Khí Phá Kháng",
        "summary": "+14% xuyên kháng và +10% xuyên hộ tráo.",
    },
    "Fluid Aspect": {
        "name": "Linh Biến",
        "summary": "+10% xuyên kháng.",
    },
    "Law Comprehension": {
        "name": "Thông Ngộ Pháp Tắc",
        "summary": "+8% tốc độ tinh thông công pháp.",
    },
    "Heavenly Might Shock": {
        "name": "Thiên Uy Áp Đảo",
        "summary": "Chiêu thức gây 1 tầng Áp Bức trong 3 giây (tối đa 1 lần mỗi 3 giây) và nhận +10% tốc độ chiêu thức.",
    },
    "Quickened Seal": {
        "name": "Thúc Ấn",
        "summary": "+8% tốc độ chiêu thức.",
    },
    "Majestic Crit": {
        "name": "Chí Mạng Uy Nghiêm",
        "summary": "+12% sát thương bạo kích.",
    },
    "Sovereign Miraculous Seal": {
        "name": "Thần Thông Độc Tôn",
        "summary": "Chiêu thức gây thêm +30% sát thương và nhận +15% xuyên kháng; chiêu thức tiêu hao thêm 20% linh lực.",
    },
    "Twin-Echo Heavenly Discharge": {
        "name": "Dư Ba Thần Phạt",
        "summary": "Thi triển chiêu thức phóng ra một đòn dư chấn phụ (hệ số 0,55, tối đa 1 lần mỗi 3 giây); đòn thường gây ít hơn 25% sát thương.",
    },
    "Nine-Heavens Transmutation": {
        "name": "Cửu Tiêu Biến Hóa",
        "summary": "Sát thương tự động chuyển hóa sang thuộc tính mà địch kháng thấp nhất; phòng ngự giảm 15%.",
    },
    # van_phap
    "Versatile Cadence": {
        "name": "Bách Biến Xuất Chiêu",
        "summary": "+12% tốc độ chiêu thức và +12% độ chính xác.",
    },
    "Broad Familiarity": {
        "name": "Thuần Thục Nhiều Môn",
        "summary": "+8% tốc độ chiêu thức.",
    },
    "Precise Execution": {
        "name": "Chuẩn Xác",
        "summary": "+10% độ chính xác.",
    },
    "Elemental Alternation": {
        "name": "Ngũ Hành Tương Sinh",
        "summary": "Mỗi 2 chiêu thức xuất ra, nhận 1 tầng tăng ích ngũ hành trong 5 giây.",
    },
    "Phase Insight": {
        "name": "Thấu Hiểu Ngũ Hành",
        "summary": "+10% tương hợp ngũ hành.",
    },
    "Change Stance": {
        "name": "Đổi Thế",
        "summary": "+8% xuyên kháng.",
    },
    "Layered Method Mastery": {
        "name": "Tích Tầng Nhập Đạo",
        "summary": "+15% hiệu lực tầng và +15% thời gian duy trì tầng.",
    },
    "Reinforced Stacks": {
        "name": "Gia Cố Tầng Khí",
        "summary": "+10% hiệu lực tầng.",
    },
    "Sustained Stacks": {
        "name": "Kéo Dài Tầng Khí",
        "summary": "+12% thời gian duy trì tầng.",
    },
    "Read and Counter": {
        "name": "Kiến Chiêu Phá Chiêu",
        "summary": "Khi địch thi triển chiêu thức, nhận +12% sát thương và +10% độ chính xác trong 3 giây (tối đa 1 lần mỗi 3 giây).",
    },
    "Expose the Gap": {
        "name": "Nhìn Thấu Sơ Hở",
        "summary": "+8% xuyên giáp.",
    },
    "Quick Comprehension": {
        "name": "Ngộ Tính Thông Minh",
        "summary": "+3 ngộ tính.",
    },
    "Ten-Thousand Streams Converge": {
        "name": "Vạn Lưu Quy Hải",
        "summary": "Mỗi chiêu thức tích 1 tầng Hội Tụ (tối đa 5, mỗi tầng +3% sát thương); đủ 5 tầng sẽ tiêu hao để chiêu tiếp theo gây thêm +25% sát thương.",
    },
    "Merged Current": {
        "name": "Hợp Lưu",
        "summary": "+8% công kích.",
    },
    "Broad Study": {
        "name": "Học Nhanh Hiểu Rộng",
        "summary": "+10% tốc độ lĩnh ngộ công pháp.",
    },
    "Myriad-Layer Mastery": {
        "name": "Vạn Pháp Quy Tông",
        "summary": "Mỗi chiêu thức xuất ra tích 1 tầng Vạn Pháp (tối đa 8, mỗi tầng +4% sát thương và +3% xuyên kháng); tốc độ đòn thường giảm 15%.",
    },
    "Five-Phase Alternation": {
        "name": "Ngũ Hành Luân Chuyển",
        "summary": "Mỗi 3 chiêu thức xuất ra, nhận 1 tầng tăng ích Hỏa, Thủy và Mộc trong 6 giây; chỉ số đỡ đòn giảm 15.",
    },
    "Mirror of Ten Thousand Arts": {
        "name": "Chiếu Kiến Vạn Pháp",
        "summary": "Khi địch thi triển chiêu thức, nhận +20% né tránh và +15% tốc độ chiêu thức trong 3 giây (tối đa 1 lần mỗi 4 giây); sinh lực tối đa giảm 12%.",
    },
    # chan_gia
    "Water-Moon Decoy": {
        "name": "Thủy Nguyệt Phân Thân",
        "summary": "Khi mở đầu trận và mỗi 14 giây, tạo 1 Huyễn Ảnh thế thân (tối đa 1).",
    },
    "Elusive Step": {
        "name": "Thân Pháp Hư Ảo",
        "summary": "+6% né tránh.",
    },
    "Mirage Shroud": {
        "name": "Ẩn Mình Trong Sương",
        "summary": "+3 ẩn nấp.",
    },
    "Shattered-Decoy Counter": {
        "name": "Ảnh Toái Phản Kích",
        "summary": "Mỗi khi huyễn ảnh bị đánh trúng, tung một đòn phản kích miễn phí (hệ số 0,35, tối đa 1 lần mỗi 2 giây).",
    },
    "Feint Strike": {
        "name": "Chiêu Giả Đòn Thật",
        "summary": "+8% công kích.",
    },
    "Second Wind Strike": {
        "name": "Bắt Hụt Thành Trúng",
        "summary": "+10% độ chính xác.",
    },
    "True Sight Pierce": {
        "name": "Chân Nhãn Phá Vọng",
        "summary": "+15% độ chính xác và +12% xuyên kháng.",
    },
    "See Through Mirage": {
        "name": "Nhìn Thấu Hư Ảnh",
        "summary": "+12% độ chính xác.",
    },
    "Discernment": {
        "name": "Thẩm Vấn Chân Giả",
        "summary": "+10% xuyên kháng.",
    },
    "Bewildering Mirage": {
        "name": "Mê Tung Huyễn Bộ",
        "summary": "Khi né tránh đòn đánh, gây 1 tầng Mù Lòa lên kẻ tấn công trong 3 giây (tối đa 1 lần mỗi 2 giây).",
    },
    "Veiling Mist": {
        "name": "Sương Mù Che Mắt",
        "summary": "Đòn bạo kích gây 1 tầng Thất Thế trong 3 giây (tối đa 1 lần mỗi 3 giây).",
    },
    "Slippery Shadow": {
        "name": "Lẩn Tránh Khéo Léo",
        "summary": "+10% kháng trì trệ thời gian.",
    },
    "True-Form Ambush": {
        "name": "Chân Thân Nhất Kích",
        "summary": "Gây thêm +18% sát thương lên mục tiêu đang chịu Mù Lòa hoặc Thất Thế.",
    },
    "True Edge": {
        "name": "Đòn Thật Sắc Bén",
        "summary": "+12% sát thương bạo kích.",
    },
    "Shadow Travel": {
        "name": "Ẩn Thân Hành Tẩu",
        "summary": "+10% tỷ lệ đào thoát.",
    },
    "Shattering Mirror Decoy": {
        "name": "Kính Hoa Thủy Nguyệt",
        "summary": "Mở đầu trận với 2 Huyễn Ảnh thế thân; mỗi khi huyễn ảnh bị đánh trúng, tung đòn phản kích miễn phí (hệ số 0,50); sinh lực tối đa giảm 15%.",
    },
    "Falsehood Made Real": {
        "name": "Giả Tác Chân Thân",
        "summary": "Khi đòn đánh của ngươi bị né tránh, lập tức tung một đòn chân kích chắc trúng (hệ số 0,45, tối đa 1 lần mỗi 2 giây); chỉ số đỡ đòn giảm 15.",
    },
    "Truth Pierces Illusion": {
        "name": "Chân Nguyên Phá Huyễn",
        "summary": "Đòn đánh vào mục tiêu đang chịu Mù Lòa hoặc Thất Thế nhận +30% sát thương bạo kích và bỏ qua đỡ đòn; giảm sát thương nhận vào giảm 15%.",
    },
    # thai_so
    "Primordial Opening Haste": {
        "name": "Thái Sơ Tiên Phát",
        "summary": "Nhận +25% tốc độ khởi đầu khi mở màn giao chiến.",
    },
    "Dawn's First Ray": {
        "name": "Ánh Sáng Đầu Tiên",
        "summary": "+8% tốc độ chiêu thức.",
    },
    "Opening Step": {
        "name": "Bước Khởi Đầu",
        "summary": "+8% tốc độ đòn thường.",
    },
    "Pre-Heaven Cost Reduction": {
        "name": "Tiên Thiên Tiết Khí",
        "summary": "2 chiêu thức đầu tiên trong mỗi trận giảm 25% tiêu hao linh lực.",
    },
    "Pure Qi": {
        "name": "Khí Thuần",
        "summary": "-8% tiêu hao linh lực chiêu thức.",
    },
    "Origin Vessel": {
        "name": "Tiên Thiên Đạo Nguyên",
        "summary": "+10% linh lực tối đa.",
    },
    "Origin Point First Strike": {
        "name": "Nguyên Điểm Tiên Kích",
        "summary": "Khi mở đầu trận, nhận +20% tỷ lệ bạo kích và +15% sát thương trong 8 giây.",
    },
    "Opening Edge": {
        "name": "Mũi Nhọn Khởi Đầu",
        "summary": "+8% tỷ lệ bạo kích.",
    },
    "Dawn Might": {
        "name": "Lực Thái Sơ",
        "summary": "+8% công kích.",
    },
    "Primordial Opening Ward": {
        "name": "Nhất Khí Hộ Nguyên",
        "summary": "Khi mở đầu trận, nhận hộ thuẫn bằng 7% sinh lực tối đa trong 6 giây.",
    },
    "Dawn Halo": {
        "name": "Hào Quang Sơ Khai",
        "summary": "+10% hiệu quả hộ tráo.",
    },
    "Pure Breath": {
        "name": "Khí Tức Tinh Thuần",
        "summary": "+10% hồi phục linh lực.",
    },
    "Dawn Momentum": {
        "name": "Thái Sơ Kế Nhịp",
        "summary": "3 chiêu thức đầu tiên trong trận mỗi chiêu ban +10% tốc độ chiêu thức trong 4 giây.",
    },
    "Dawn Providence": {
        "name": "Cơ Duyên Sơ Khai",
        "summary": "+12% cơ duyên.",
    },
    "Dawn Stillness": {
        "name": "Tâm Tĩnh Bình Minh",
        "summary": "+4% tốc độ tu luyện.",
    },
    "Primordial Dawn Acceleration": {
        "name": "Thái Sơ Sơ Khai",
        "summary": "Nhận +45% tốc độ khởi đầu và +30% tốc độ chiêu thức trong 10 giây đầu; sau 15 giây giao chiến, chịu thêm 12% sát thương.",
    },
    "Pre-Heaven Costless Cycle": {
        "name": "Tiên Thiên Vô Lậu",
        "summary": "3 chiêu thức đầu tiên trong mỗi trận giảm 40% tiêu hao linh lực và tạo hộ thuẫn 6% sinh lực tối đa trong 4 giây; linh lực tối đa giảm 12%.",
    },
    "First-Strike Origin Seal": {
        "name": "Nguyên Điểm Nhất Kích",
        "summary": "Chiêu thức đầu tiên xuất ra trong trận gây thêm +50% sát thương và chắc chắn bạo kích; hồi phục sinh lực giảm 15%.",
    },
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
