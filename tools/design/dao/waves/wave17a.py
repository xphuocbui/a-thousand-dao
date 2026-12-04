#!/usr/bin/env python3
"""Wave 17a modular Dao Way definitions (8 Life Ways, Docs 255-262).

Ways:
  255. nhan_tinh   — Nhân Tình Đạo (Way of Mortal Warmth) [life]
  256. tu_do       — Tự Do Đạo (Way of Unfettered Liberty) [life]
  257. nhuoc_thuy  — Nhược Thủy Đạo (Way of Soft Water) [life]
  258. dai_dung    — Đại Dũng Đạo (Way of Great Valor) [life]
  259. kien_nhan   — Kiên Nhẫn Đạo (Way of Unyielding Patience) [life]
  260. tu_tinh     — Tự Tỉnh Đạo (Way of Self-Reflection) [life]
  261. an_oai      — Ân Oán Đạo (Way of Debt & Grudge) [life]
  262. truong_sinh — Trường Sinh Đạo (Way of Longevity) [life]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave17a import SILHOUETTES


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
    # 255. Nhân Tình Đạo — Way of Mortal Warmth (life)
    # ------------------------------------------------------------------
    {
        "id": "nhan_tinh",
        "name": "Nhân Tình Đạo",
        "title": "Hồng Trần Tụ Ấm",
        "gloss": "Way of Mortal Warmth",
        "summary": "Drawing quiet composure, heart-demon resistance, and steady survival from mortal ties and shared warmth.",
        "category": "life",
        "accent": "#E6A972",
        "req": {},
        "silhouette": "sil_nhan_tinh",
        "road_name": "Hồng Trần Lộ",
        "road_spec": [("khi_van", [], 2.0)],
        "start_name": "Ngộ Tình (First Glimpse of Mortal Warmth)",
        "theme_stats": [
            "khi_van", "dao_tam", "co_duyen_pct", "healing_pct",
            "healing_taken_pct", "tam_ma_resist_pct", "status_resist_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "huong_khoi", "name": "Hương Khói", "gloss": "Hearth & Incense",
                "small_name": "Hương Khí", "small": [("khi_van", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Lửa Bếp Ấm (Warm Hearth)", [("khi_van", [], 2.5)]),
                    ("Định Tâm Hương (Steady Incense)", [("dao_tam", [], 2.5)]),
                    ("Khói Nhà (Home Smoke)", [("khi_van", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Lửa Bếp An Tâm (Hearth-Fire Composure)", "Hearth-Fire Composure", "major",
                             "On fight start, gain +12% status resistance and +10% healing taken for 8 s."),
                "minors": [
                    eff("Đèn Ấm (Warm Lantern)", "Warm Lantern", "minor", "+8% healing taken."),
                    eff("Khói Hương (Ancestral Incense)", "Ancestral Incense", "minor", "+10% heart-demon resistance."),
                ],
            },
            {
                "id": "duyen_khoi", "name": "Duyên Khởi", "gloss": "Mortal Ties",
                "small_name": "Duyên Khí", "small": [("co_duyen_pct", [], 1.5), ("khi_van", [], 1.5)],
                "notables": [
                    ("Gặp Gỡ (Chance Meeting)", [("co_duyen_pct", [], 2.5)]),
                    ("Phúc Duyên (Fortunate Bond)", [("khi_van", [], 2.5)]),
                    ("Tri Kỷ (Kindred Bond)", [("co_duyen_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Tơ Duyên Nhân Thế (Thread of Mortal Ties)", "Thread of Mortal Ties", "major",
                             "Every 5 s, restore 2% max health and 2% max linh lực."),
                "minors": [
                    eff("Tri Âm (Kindred Spirit)", "Kindred Spirit", "minor", "+12% fortunate encounter chance in mortal ties."),
                    eff("Sẻ Cơm (Shared Bread)", "Shared Bread", "minor", "+8% healing."),
                ],
            },
            {
                "id": "an_tinh", "name": "An Tĩnh", "gloss": "Quiet Composure",
                "small_name": "Tĩnh Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Lòng Bình (Level Heart)", [("dao_tam", [], 2.5)]),
                    ("Trừ Tâm Ma (Clear the Shadows)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Tâm Hòa (Calm Spirit)", [("status_resist_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Tâm Bình Khí Hòa (Unshaken Mortal Heart)", "Unshaken Mortal Heart", "major",
                             "When hit while below 50% health, gain a 5% max-health shield for 4 s (once per 6 s)."),
                "minors": [
                    eff("Mạch Tĩnh (Hearthside Pulse)", "Hearthside Pulse", "minor", "+10% timer resistance."),
                    eff("Lòng Ngay (Clear Conscience)", "Clear Conscience", "minor", "+8% soul resistance."),
                ],
            },
            {
                "id": "ho_niem", "name": "Hộ Niệm", "gloss": "Protective Care",
                "small_name": "Niệm Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Thuốc Ấm (Warm Decoction)", [("healing_pct", [], 2.5)]),
                    ("Thụ Dưỡng (Grateful Recovery)", [("healing_taken_pct", [], 2.5)]),
                    ("Chăm Sóc (Gentle Care)", [("healing_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Dưỡng Sinh Hồi Khí (Gentle Restoration)", "Gentle Restoration", "major",
                             "Whenever you heal, gain +8% damage dampening for 3 s (once per 4 s)."),
                "minors": [
                    eff("Thuốc Lành (Tender Balm)", "Tender Balm", "minor", "+10% healing."),
                    eff("Ấm Thân (Warm Guard)", "Warm Guard", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "tu_tinh_tam", "name": "Tụ Tình Tâm", "gloss": "Gathered Warmth",
                "small_name": "Tụ Khí", "small": [("status_resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Che Chở (Shelter)", [("defense_pct", [], 2.5)]),
                    ("Vững Tâm (Firm Footing)", [("status_resist_pct", [], 2.5)]),
                    ("Ấm Áp (Hearth Glow)", [("defense_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Đèn Trong Bão (Lantern in the Storm)", "Lantern in the Storm", "major",
                             "While shielded, gain +12% all resistances and +10% evade."),
                "minors": [
                    eff("Bền Bỉ (Humble Grit)", "Humble Grit", "minor", "+10% damage dampening."),
                    eff("Phúc Duyên Thế Tục (Mortal Fortune)", "Mortal Fortune", "minor", "+10% mission income."),
                ],
            },
        ],
        "capstones": [
            cap("huong_khoi", "Bếp Lửa Bất Tắt (Ever-Lit Hearth)", "Ever-Lit Hearth", "keystone",
                "On fight start and every 8 s, gain a 7% max-health shield for 5 s and heal 2.5% max health.",
                "Reduces critical damage by 15%"),
            cap("duyen_khoi", "Nhân Duyên Bất Đoạn (Mortal Ties Unbroken)", "Mortal Ties Unbroken", "keystone",
                "Once per fight, refuse down with 12% max health and gain +20% damage dampening for 4 s.",
                "Reduces attack by 10%"),
            cap("an_tinh", "Vạn Gia An Thái (Calm of Ten Thousand Homes)", "Calm of Ten Thousand Homes", "keystone",
                "Gain +18% status resistance, +15% timer resistance, and +15% healing taken while above 40% linh lực.",
                "Reduces basic speed by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 256. Tự Do Đạo — Way of Unfettered Liberty (life)
    # ------------------------------------------------------------------
    {
        "id": "tu_do",
        "name": "Tự Do Đạo",
        "title": "Tiêu Dao Vô Câu",
        "gloss": "Way of Unfettered Liberty",
        "summary": "Shrugging off bind, snared, and slowed restraints with crisp cleanse bursts, escape mastery, and flowing agility.",
        "category": "life",
        "accent": "#7EE8FA",
        "req": {},
        "silhouette": "sil_tu_do",
        "road_name": "Tiêu Dao Lộ",
        "road_spec": [("escape_pct", [], 2.5)],
        "start_name": "Ngộ Tự Do (First Glimpse of Unfettered Liberty)",
        "theme_stats": [
            "escape_pct", "evade_pct", "status_resist_pct", "timer_resist_pct",
            "travel_speed_pct", "art_speed_pct", "basic_speed_pct", "khi_van",
        ],
        "facets": [
            {
                "id": "thoat_troi", "name": "Thoát Trói", "gloss": "Shedding Restraints",
                "small_name": "Thoát Khí", "small": [("status_resist_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Cởi Trói (Untie the Knot)", [("status_resist_pct", [], 2.5)]),
                    ("Lách Mình (Slip Free)", [("escape_pct", [], 2.5)]),
                    ("Không Ràng Buộc (Unbound)", [("status_resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Phá Tỏa Thoát Thân (Break the Snare)", "Break the Snare", "major",
                             "When a status is applied to you, cleanse 1 debuff and gain +15% evade for 3 s (once per 5 s)."),
                "minors": [
                    eff("Tuột Dây (Slip the Knot)", "Slip the Knot", "minor", "+12% status resistance."),
                    eff("Rút Lui Gọn (Untethered Withdrawal)", "Untethered Withdrawal", "minor", "+15% escape chance."),
                ],
            },
            {
                "id": "nguu_phong", "name": "Ngự Phong", "gloss": "Wind-Riding Ease",
                "small_name": "Phong Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Lướt Gió (Skim the Breeze)", [("evade_pct", [], 2.5)]),
                    ("Nhẹ Như Lông (Feather Weight)", [("art_speed_pct", [], 2.5)]),
                    ("Tự Tại (Effortless Drift)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Gió Lộng Tự Tại (Unfettered Gale)", "Unfettered Gale", "major",
                             "Whenever you evade, gain +12% art speed and +10% basic speed for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nhẹ Bước Tự Do (Light Step Free)", "Light Step Free", "minor", "+6% evade."),
                    eff("Trời Cao Rộng (Boundless Sky)", "Boundless Sky", "minor", "+10% art speed."),
                ],
            },
            {
                "id": "vo_cu", "name": "Vô Câu", "gloss": "Unbound Rhythm",
                "small_name": "Vô Khí", "small": [("timer_resist_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Không Chậm Nhịp (Never Delayed)", [("timer_resist_pct", [], 2.5)]),
                    ("Tay Nhanh (Free Hand)", [("basic_speed_pct", [], 2.5)]),
                    ("Nhịp Thoáng (Open Cadence)", [("timer_resist_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Nhịp Tự Do (Untamed Cadence)", "Untamed Cadence", "major",
                             "Gain +18% timer resistance; every 6 s, gain 1 Wind buff stack."),
                "minors": [
                    eff("Mạch Thoáng (Free Pulse)", "Free Pulse", "minor", "+12% timer resistance."),
                    eff("Cổ Tay Linh (Nimble Wrist)", "Nimble Wrist", "minor", "+10% basic speed."),
                ],
            },
            {
                "id": "du_phuong", "name": "Du Phương", "gloss": "Wandering Horizon",
                "small_name": "Du Khí", "small": [("travel_speed_pct", [], 1.5), ("khi_van", [], 1.5)],
                "notables": [
                    ("Vạn Dặm (Ten Thousand Li)", [("travel_speed_pct", [], 2.5)]),
                    ("Gió Thuận (Fair Wind)", [("khi_van", [], 2.5)]),
                    ("Chân Không Mỏi (Tireless Stride)", [("travel_speed_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Lý Tiêu Dao (Horizon Stride)", "Horizon Stride", "major",
                             "For the first 6 s of combat, gain +18% evade and +20% escape chance."),
                "minors": [
                    eff("Hài Mây (Cloud Boots)", "Cloud Boots", "minor", "+15% world travel speed."),
                    eff("Duyên Lữ Khách (Drifting Luck)", "Drifting Luck", "minor", "+10% fortunate encounter chance while travelling."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Untamed Spirit",
                "small_name": "Khuất Khí", "small": [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Gió Trong (Clean Breeze)", [("status_resist_pct", [], 2.5)]),
                    ("Tránh Mũi Nhọn (Sidestep)", [("evade_pct", [], 2.5)]),
                    ("Tâm Tự Tại (Untamed Mind)", [("evade_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Phong Tẩy Trần (Cleanse the Wind)", "Cleanse the Wind", "major",
                             "Whenever you cleanse a status, restore 3% max linh lực and gain +10% damage dampening for 3 s (once per 3 s)."),
                "minors": [
                    eff("Lau Sậy Mềm (Unbent Reed)", "Unbent Reed", "minor", "+10% cleanse resistance."),
                    eff("Khí Thoáng (Clear Air)", "Clear Air", "minor", "+8% all resistances."),
                ],
            },
        ],
        "capstones": [
            cap("thoat_troi", "Phong Vô Thằng Phược (No Chain Can Hold the Wind)", "No Chain Can Hold the Wind", "keystone",
                "Gain +25% status resistance and +25% timer resistance; whenever you evade, cleanse 1 debuff (once per 3 s).",
                "Reduces block rating by 15"),
            cap("nguu_phong", "Đạp Vân Tiêu Dao (Cloud-Treading Liberty)", "Cloud-Treading Liberty", "keystone",
                "Gain +14% evade and +15% art speed; when you fire an art, gain 1 Wind buff stack (once per 3 s).",
                "Reduces max health by 10%"),
            cap("vo_cu", "Thoát Xác Tiêu Dao (Unfettered Escape)", "Unfettered Escape", "keystone",
                "Gain +30% escape chance and +15% damage dampening for the first 8 s of combat.",
                "Reduces armor penetration by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 257. Nhược Thủy Đạo — Way of Soft Water (life)
    # ------------------------------------------------------------------
    {
        "id": "nhuoc_thuy",
        "name": "Nhược Thủy Đạo",
        "title": "Chí Nhu Dưỡng Sinh",
        "gloss": "Way of Soft Water",
        "summary": "Non-resisting yielding that softens incoming heavy bursts into gentle vitality restoration and flowing linh lực.",
        "category": "life",
        "accent": "#88C9D4",
        "req": {},
        "silhouette": "sil_nhuoc_thuy",
        "road_name": "Nhược Thủy Lộ",
        "road_spec": [("healing_pct", [], 2.5)],
        "start_name": "Ngộ Nhược Thủy (First Glimpse of Soft Water)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "health_regen_pct", "health_regen_inc_pct",
            "evade_pct", "ward_efficiency_pct", "linh_luc_regen_inc_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "chi_nhu", "name": "Chí Nhu", "gloss": "Supreme Yielding",
                "small_name": "Nhu Khí", "small": [("healing_taken_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Lấy Nhu Thắng Cương (Yielding Flow)", [("healing_taken_pct", [], 2.5)]),
                    ("Nước Êm (Gentle Current)", [("resist_pct", [], 2.5)]),
                    ("Mềm Mại (Supple Form)", [("healing_taken_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Nhu Thủy Hóa Kình (Yield to Soften)", "Yield to Soften", "major",
                             "When hit, gain +12% damage dampening and +10% healing taken for 3 s (once per 4 s)."),
                "minors": [
                    eff("Dòng Mềm (Soft Current)", "Soft Current", "minor", "+10% damage dampening."),
                    eff("Đệm Nước (Water Cushion)", "Water Cushion", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "duong_mach", "name": "Dưỡng Mạch", "gloss": "Nourishing Stream",
                "small_name": "Mạch Khí", "small": [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Suối Nguồn (Spring Head)", [("healing_pct", [], 2.5)]),
                    ("Dòng Chảy Êm (Steady Flow)", [("health_regen_pct", [], 2.5)]),
                    ("Tưới Mát (Cool Irrigation)", [("healing_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Suối Mát Dưỡng Thân (Gentle Spring Heal)", "Gentle Spring Heal", "major",
                             "When hit, restore 2.5% max health (once per 3.5 s)."),
                "minors": [
                    eff("Sương Trong (Clear Dew)", "Clear Dew", "minor", "+12% healing."),
                    eff("Suối Chảy (Steady Brook)", "Steady Brook", "minor", "+15% health regeneration."),
                ],
            },
            {
                "id": "thuy_kinh", "name": "Thủy Kính", "gloss": "Water-Mirror Reflection",
                "small_name": "Kính Khí", "small": [("evade_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Tráo Nước (Water Veil)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Sóng Lượn (Ripple Dodge)", [("evade_pct", [], 2.5)]),
                    ("Mặt Hồ (Still Lake)", [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Sóng Gợn Hộ Thân (Ripple Ward)", "Ripple Ward", "major",
                             "Whenever your ward absorbs damage, restore 2% max health and 2% max linh lực (once per 3 s)."),
                "minors": [
                    eff("Mặt Gương (Mirror Surface)", "Mirror Surface", "minor", "+10% ward efficiency."),
                    eff("Nước Trơn (Slippery Flow)", "Slippery Flow", "minor", "+6% evade."),
                ],
            },
            {
                "id": "tich_tieu", "name": "Tích Tiểu", "gloss": "Gathering Drops",
                "small_name": "Tích Khí", "small": [("health_regen_inc_pct", [], 1.5), ("linh_luc_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Hợp Lưu (Converging Streams)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Mạch Sâu (Deep Spring)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Nước Đầy (Full Basin)", [("health_regen_inc_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Tích Thủy Thành Giang (Drops Become a River)", "Drops Become a River", "major",
                             "Every 4 s, gain 1 Water buff stack and restore 2% max health."),
                "minors": [
                    eff("Giếng Sâu (Deep Well)", "Deep Well", "minor", "+12% linh lực regeneration rate."),
                    eff("Giọt Sương (Dewdrop)", "Dewdrop", "minor", "+12% health regeneration rate."),
                ],
            },
            {
                "id": "hoa_giai", "name": "Hóa Giải", "gloss": "Dissolving Force",
                "small_name": "Hóa Khí", "small": [("healing_taken_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Lặng Sóng (Calm the Wave)", [("healing_taken_pct", [], 2.5)]),
                    ("Lướt Nước (Water Glide)", [("evade_pct", [], 2.5)]),
                    ("Hòa Dòng (Merge with Flow)", [("healing_taken_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Hóa Kình Quy Thủy (Dissolve the Surge)", "Dissolve the Surge", "major",
                             "When hit while below 70% health, gain a 5% max-health shield for 4 s (once per 5 s)."),
                "minors": [
                    eff("Ao Tĩnh (Calm Pool)", "Calm Pool", "minor", "+10% healing taken."),
                    eff("Sương Mờ (Quiet Mist)", "Quiet Mist", "minor", "+10% herb growth in your herb field."),
                ],
            },
        ],
        "capstones": [
            cap("chi_nhu", "Nhu Thắng Cương (Softness Overcomes Hardness)", "Softness Overcomes Hardness", "keystone",
                "Single hits cannot deal more than 18% of your max health; when hit, restore 3% max health (once per 4 s).",
                "Reduces critical chance by 10%"),
            cap("duong_mach", "Nhược Thủy Trường Lưu (Endless Spring of Soft Water)", "Endless Spring of Soft Water", "keystone",
                "Gain +25% healing and +25% healing taken; every 5 s, heal 3% max health and gain 1 Water buff stack.",
                "Reduces basic attack damage by 12%"),
            cap("thuy_kinh", "Thủy Kính Thanh Lưu (Water-Mirror Sanctuary)", "Water-Mirror Sanctuary", "keystone",
                "Gain +20% ward efficiency; when your ward absorbs damage, gain +12% damage dampening for 3 s (once per 3 s).",
                "Reduces armor penetration by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 258. Đại Dũng Đạo — Way of Great Valor (life)
    # ------------------------------------------------------------------
    {
        "id": "dai_dung",
        "name": "Đại Dũng Đạo",
        "title": "Hùng Tâm Vô Úy",
        "gloss": "Way of Great Valor",
        "summary": "Fearless frontline grit that gains bonus power against higher-health or shielded foes and stands firm under pressure.",
        "category": "life",
        "accent": "#E06D53",
        "req": {},
        "silhouette": "sil_dai_dung",
        "road_name": "Đại Dũng Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Dũng (First Glimpse of Great Valor)",
        "theme_stats": [
            "attack_pct", "khi_huyet_pct", "defense_pct", "block_rating",
            "crit_chance_pct", "tam_ma_resist_pct", "dao_tam", "pierce_pct",
        ],
        "facets": [
            {
                "id": "vo_uy", "name": "Vô Úy", "gloss": "Fearless Heart",
                "small_name": "Úy Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Gan Lớn (Great Courage)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Chí Hùng (Heroic Will)", [("dao_tam", [], 2.5)]),
                    ("Không Lùi Bước (No Retreat)", [("dao_tam", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Nhìn Thẳng Địch Thủ (Unflinching Gaze)", "Unflinching Gaze", "major",
                             "Deal +14% damage against foes whose health share is higher than yours."),
                "minors": [
                    eff("Gan Sư Tử (Lion Heart)", "Lion Heart", "minor", "+12% heart-demon resistance."),
                    eff("Chí Cứng (Firm Will)", "Firm Will", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "xung_phong", "name": "Xung Phong", "gloss": "Vanguard Charge",
                "small_name": "Xung Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Phá Trận (Break the Line)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Giáp (Charge Through)", [("pierce_pct", [], 2.5)]),
                    ("Mũi Nhọn (Spearhead)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Phá Tráo Xung Phong (Shield-Breaker Valor)", "Shield-Breaker Valor", "major",
                             "Gain +16% damage and +12% pierce against shielded foes."),
                "minors": [
                    eff("Mũi Tiên Phong (Vanguard Edge)", "Vanguard Edge", "minor", "+8% attack."),
                    eff("Vai Sắt (Iron Shoulder)", "Iron Shoulder", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "kien_cuong", "name": "Kiên Cường", "gloss": "Stalwart Grit",
                "small_name": "Cường Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Thân Tráng Kiện (Stalwart Frame)", [("khi_huyet_pct", [], 2.5)]),
                    ("Thành Đồng (Bronze Wall)", [("defense_pct", [], 2.5)]),
                    ("Cứng Cỏi (Tough Grit)", [("khi_huyet_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Giữ Vững Tuyến Đầu (Stand the Line)", "Stand the Line", "major",
                             "While below 60% health, gain +12% damage dampening and +12% attack."),
                "minors": [
                    eff("Ngực Rộng (Broad Chest)", "Broad Chest", "minor", "+10% max health."),
                    eff("Thế Thủ Vững (Dauntless Guard)", "Dauntless Guard", "minor", "+10% damage dampening."),
                ],
            },
            {
                "id": "quyet_chien", "name": "Quyết Chiến", "gloss": "Decisive Clash",
                "small_name": "Chiến Khí", "small": [("crit_chance_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Đỡ Gạt Cứng (Firm Parry)", [("block_rating", [], 2.5)]),
                    ("Đánh Thẳng (Bold Blow)", [("crit_chance_pct", [], 2.5)]),
                    ("Giao Phong (Clash of Arms)", [("block_rating", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Dũng Khí Giao Phong (Valor in the Clash)", "Valor in the Clash", "major",
                             "When you block or are hit, gain +10% critical chance and +8% attack for 4 s (once per 3 s)."),
                "minors": [
                    eff("Đỡ Mạnh (Heavy Parry)", "Heavy Parry", "minor", "+12 block rating."),
                    eff("Đòn Táo Bạo (Bold Strike)", "Bold Strike", "minor", "+5% critical chance."),
                ],
            },
            {
                "id": "hao_khi", "name": "Hào Khí", "gloss": "Heroic Spirit",
                "small_name": "Hào Khí", "small": [("dao_tam", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Khí Phách (Heroic Bearing)", [("dao_tam", [], 2.5)]),
                    ("Hùng Lực (Mighty Strike)", [("attack_pct", [], 2.5)]),
                    ("Tiến Công (Press Forward)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hào Khí Xung Thiên (Roar of Great Valor)", "Roar of Great Valor", "major",
                             "On fight start, gain +15% attack and +10 block rating for 6 s."),
                "minors": [
                    eff("Tiến Bước (Fearless March)", "Fearless March", "minor", "+10% mission income."),
                    eff("Khí Phách Anh Hùng (Unbroken Morale)", "Unbroken Morale", "minor", "+8% soul resistance."),
                ],
            },
        ],
        "capstones": [
            cap("vo_uy", "Đối Cường Bất Úy (Fearless Against Giants)", "Fearless Against Giants", "keystone",
                "Deal +22% more damage against foes with higher health share than you or active shields, and gain immunity to knockback.",
                "Reduces evade by 12%"),
            cap("xung_phong", "Tiên Phong Phá Trận (Vanguard Shatters All Wards)", "Vanguard Shatters All Wards", "keystone",
                "Your hits gain +25% ward bypass and +15% pierce; when you land a crit on a shielded foe, restore 2% max health (once per 2 s).",
                "Reduces escape chance by 20%"),
            cap("kien_cuong", "Bất Khuất Hùng Tâm (Undying Valor)", "Undying Valor", "keystone",
                "While below 50% health, gain +18% damage dampening, +18% attack, and +15 block rating.",
                "Reduces art speed by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 259. Kiên Nhẫn Đạo — Way of Unyielding Patience (life)
    # ------------------------------------------------------------------
    {
        "id": "kien_nhan",
        "name": "Kiên Nhẫn Đạo",
        "title": "Thủy Tích Thạch Xuyên",
        "gloss": "Way of Unyielding Patience",
        "summary": "Slow-boil endurance that stacks permanent resilience and steady composure across elapsed combat pulses.",
        "category": "life",
        "accent": "#A69076",
        "req": {},
        "silhouette": "sil_kien_nhan",
        "road_name": "Kiên Nhẫn Lộ",
        "road_spec": [("defense_pct", [], 2.5)],
        "start_name": "Ngộ Kiên Nhẫn (First Glimpse of Unyielding Patience)",
        "theme_stats": [
            "defense_pct", "khi_huyet_pct", "resist_pct", "status_resist_pct",
            "timer_resist_pct", "health_regen_inc_pct", "dao_tam", "cultivation_speed_pct",
        ],
        "facets": [
            {
                "id": "tich_luy", "name": "Tích Lũy", "gloss": "Steady Accumulation",
                "small_name": "Tích Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Đá Mòn (Worn Stone)", [("defense_pct", [], 2.5)]),
                    ("Lớp Đá (Stone Layer)", [("resist_pct", [], 2.5)]),
                    ("Bền Chặt (Firmly Set)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Nước Chảy Đá Mòn (Stone-Drop Patience)", "Stone-Drop Patience", "major",
                             "Every 3 s, gain 1 Patience stack (cap 10); each stack grants +1.5% all resistances and +1% damage dampening."),
                "minors": [
                    eff("Đá Dày (Thick Stone)", "Thick Stone", "minor", "+8% all resistances."),
                    eff("Nhẫn Nại (Quiet Endurance)", "Quiet Endurance", "minor", "+8% damage dampening."),
                ],
            },
            {
                "id": "ben_chi", "name": "Bền Chí", "gloss": "Enduring Will",
                "small_name": "Chí Khí", "small": [("dao_tam", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Tâm Bền (Steadfast Heart)", [("dao_tam", [], 2.5)]),
                    ("Chịu Đựng (Bear the Weight)", [("status_resist_pct", [], 2.5)]),
                    ("Chờ Sóng Lặng (Wait the Tide)", [("dao_tam", [], 1.5), ("cultivation_speed_pct", [], 1.5)]),
                ],
                "major": eff("Chờ Qua Cơn Bão (Wait Out the Storm)", "Wait Out the Storm", "major",
                             "After 12 s of combat, gain +15% status resistance and +15% timer resistance."),
                "minors": [
                    eff("Tâm Bất Động (Stone-Carved Mind)", "Stone-Carved Mind", "minor", "+10% status resistance."),
                    eff("Thở Sâu (Patient Respiration)", "Patient Respiration", "minor", "+6% cultivation speed."),
                ],
            },
            {
                "id": "truong_cuu", "name": "Trường Cửu", "gloss": "Long-Haul Stamina",
                "small_name": "Cửu Khí", "small": [("khi_huyet_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Khí Bền (Enduring Qi)", [("khi_huyet_pct", [], 2.5)]),
                    ("Hồi Bền (Steady Recovery)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Sức Dài (Long Breath)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hầm Lửa Nhỏ (Slow-Boil Vitality)", "Slow-Boil Vitality", "major",
                             "Every 5 s, restore 2% max health and 2% max linh lực."),
                "minors": [
                    eff("Thân Vững (Stout Frame)", "Stout Frame", "minor", "+10% max health."),
                    eff("Lửa Bền (Steady Hearth)", "Steady Hearth", "minor", "+12% health regeneration rate."),
                ],
            },
            {
                "id": "thu_vung", "name": "Thủ Vững", "gloss": "Patient Guard",
                "small_name": "Thủ Khí", "small": [("timer_resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Kháng Nhịp (Resist Delay)", [("timer_resist_pct", [], 2.5)]),
                    ("Giữ Thế (Hold Ground)", [("defense_pct", [], 2.5)]),
                    ("Vững Vàng (Grounded)", [("timer_resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thủ Chậm Mà Chắc (Measured Guard)", "Measured Guard", "major",
                             "When hit, gain +10% all resistances for 4 s (once per 4 s)."),
                "minors": [
                    eff("Thế Chờ (Patient Stance)", "Patient Stance", "minor", "+10% timer resistance."),
                    eff("Chân Vững (Solid Footing)", "Solid Footing", "minor", "+10 block rating."),
                ],
            },
            {
                "id": "hau_phat", "name": "Hậu Phát", "gloss": "Late-Stage Bloom",
                "small_name": "Hậu Khí", "small": [("khi_huyet_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Dồn Sức (Stored Force)", [("khi_huyet_pct", [], 2.5)]),
                    ("Đợi Thời (Bide the Hour)", [("resist_pct", [], 2.5)]),
                    ("Trầm Tĩnh (Deep Calm)", [("cultivation_speed_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Hậu Phát Chế Nhân (Late-Bloom Strike)", "Late-Bloom Strike", "major",
                             "After 15 s of combat, gain +18% attack and +10% pierce."),
                "minors": [
                    eff("Chờ Thời (Bide Time)", "Bide Time", "minor", "+8% healing taken."),
                    eff("Tĩnh Tu (Calm Seclusion)", "Calm Seclusion", "minor", "+8% heart-demon resistance during seclusion."),
                ],
            },
        ],
        "capstones": [
            cap("tich_luy", "Vạn Niên Bàn Thạch (Ten-Thousand-Year Granite)", "Ten-Thousand-Year Granite", "keystone",
                "Every 3 s, gain 1 Granite stack (cap 12); each stack grants +2% all resistances, +1.5% damage dampening, and +1% attack.",
                "Reduces basic speed by 12%"),
            cap("ben_chi", "Nhẫn Đợi Thiên Thời (Patience Outlasts Heaven)", "Patience Outlasts Heaven", "keystone",
                "After 10 s of combat, gain +20% damage dampening, +20% status resistance, and cannot be knocked back.",
                "Reduces critical chance by 10%"),
            cap("truong_cuu", "Văn Hỏa Luyện Thân (Slow-Burn Furnace)", "Slow-Burn Furnace", "keystone",
                "Gain +20% health regeneration rate and +20% healing taken; every 6 s, gain a 6% max-health shield for 4 s.",
                "Reduces evade by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 260. Tự Tỉnh Đạo — Way of Self-Reflection (life)
    # ------------------------------------------------------------------
    {
        "id": "tu_tinh",
        "name": "Tự Tỉnh Đạo",
        "title": "Phản Cầu Chư Kỷ",
        "gloss": "Way of Self-Reflection",
        "summary": "Converting own misses, evaded strikes, or blocked blows immediately into sharp next-hit accuracy, insight, and poise.",
        "category": "life",
        "accent": "#B8C5E8",
        "req": {},
        "silhouette": "sil_tu_tinh",
        "road_name": "Tự Tỉnh Lộ",
        "road_spec": [("accuracy_pct", [], 2.5)],
        "start_name": "Ngộ Tự Tỉnh (First Glimpse of Self-Reflection)",
        "theme_stats": [
            "accuracy_pct", "crit_chance_pct", "ngo_tinh", "dao_tam",
            "pierce_pct", "evade_pct", "tam_ma_resist_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "kiem_diem", "name": "Kiểm Điểm", "gloss": "Examining the Miss",
                "small_name": "Kiểm Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Soi Lỗi (Spot the Flaw)", [("accuracy_pct", [], 2.5)]),
                    ("Đâm Thẳng (True Aim)", [("pierce_pct", [], 2.5)]),
                    ("Chỉnh Thế (Adjust Stance)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thất Thủ Tự Tỉnh (Learn from the Miss)", "Learn from the Miss", "major",
                             "Whenever your attack is evaded or blocked, gain +25% accuracy and +15% critical chance for 4 s."),
                "minors": [
                    eff("Mắt Sáng (Clear Sight)", "Clear Sight", "minor", "+12% accuracy."),
                    eff("Soi Kẽ Hở (Find the Flaw)", "Find the Flaw", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "minh_tam", "name": "Minh Tâm", "gloss": "Lucid Mirror",
                "small_name": "Minh Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Tâm Sáng (Clear Mind)", [("dao_tam", [], 2.5)]),
                    ("Không Mê Hoặc (Unclouded)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Gương Trong (Still Mirror)", [("dao_tam", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Minh Kính Chiếu Tâm (Mirror of Clarity)", "Mirror of Clarity", "major",
                             "On fight start, gain +15% accuracy and +12% status resistance."),
                "minors": [
                    eff("Tự Vấn (Quiet Inquiry)", "Quiet Inquiry", "minor", "+12% heart-demon resistance."),
                    eff("Thần Sáng (Lucid Spirit)", "Lucid Spirit", "minor", "+8% soul resistance."),
                ],
            },
            {
                "id": "sua_sai", "name": "Sửa Sai", "gloss": "Correcting the Form",
                "small_name": "Sửa Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Sửa Chiêu (Mend the Form)", [("accuracy_pct", [], 2.5)]),
                    ("Đánh Chuẩn (Exact Strike)", [("crit_chance_pct", [], 2.5)]),
                    ("Đổi Thế (Shift Grip)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Đổi Thế Đánh Đúng (Refined Second Stroke)", "Refined Second Stroke", "major",
                             "Whenever your attack is evaded, gain +20% attack and +12% pierce for 4 s (once per 2 s)."),
                "minors": [
                    eff("Chắc Tay (True-Form Grip)", "True-Form Grip", "minor", "+5% critical chance."),
                    eff("Tập Trung (Corrected Focus)", "Corrected Focus", "minor", "+8% attack."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Inward Reflection",
                "small_name": "Chiếu Khí", "small": [("evade_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Soi Bóng (Watch the Shadow)", [("evade_pct", [], 2.5)]),
                    ("Thần Thức Sáng (Clear Sense)", [("than_thuc_pct", [], 2.5)]),
                    ("Phản Chiếu (Mirror Step)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Đọc Thế Đối Phương (Read the Mirror)", "Read the Mirror", "major",
                             "When hit, gain +12% evade and +12% accuracy for 3 s (once per 3 s)."),
                "minors": [
                    eff("Lùi Một Bước (Step Back)", "Step Back", "minor", "+6% evade."),
                    eff("Nội Thị (Inner Eye)", "Inner Eye", "minor", "+10% enlightenment insight during cultivation."),
                ],
            },
            {
                "id": "tinh_ngo", "name": "Tỉnh Ngộ", "gloss": "Sudden Awakening",
                "small_name": "Tỉnh Khí", "small": [("ngo_tinh", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Ngộ Ý (Grasp the Point)", [("ngo_tinh", [], 2.5)]),
                    ("Điểm Yếu (Weak Spot)", [("crit_chance_pct", [], 2.5)]),
                    ("Thông Suốt (Lucid Insight)", [("ngo_tinh", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Ngộ Đạo Nhất Kích (Awakened Strike)", "Awakened Strike", "major",
                             "Every 4 hits you land, gain +20% critical chance for 3 s and restore 2% max linh lực."),
                "minors": [
                    eff("Đo Lường (True Measure)", "True Measure", "minor", "+10% armor penetration."),
                    eff("Ghi Chép Rõ Ràng (Clear Bestiary Record)", "Clear Bestiary Record", "minor", "+10% fortunate encounter chance while studying bestiary."),
                ],
            },
        ],
        "capstones": [
            cap("kiem_diem", "Nhất Thất Bất Tái (Never Miss Twice)", "Never Miss Twice", "keystone",
                "Whenever your attack is evaded or blocked, gain +40% accuracy, ignore block, and deal +25% damage for 4 s (once per 3 s).",
                "Reduces max health by 10%"),
            cap("minh_tam", "Tâm Như Minh Kính (Heart Like a Still Mirror)", "Heart Like a Still Mirror", "keystone",
                "Gain +20% accuracy, +20% status resistance, and +15% evade; when you evade, gain +15% critical chance for 3 s.",
                "Reduces critical damage by 15%"),
            cap("sua_sai", "Tri Quá Thành Phong (Error Forged into Edge)", "Error Forged into Edge", "keystone",
                "Each time your attack is evaded or blocked, gain 1 Insight stack (cap 6); each stack grants +6% accuracy and +5% critical damage.",
                "Reduces defense by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 261. Ân Oán Đạo — Way of Debt & Grudge (life)
    # ------------------------------------------------------------------
    {
        "id": "an_oai",
        "name": "Ân Oán Đạo",
        "title": "Hữu Ân Tất Báo",
        "gloss": "Way of Debt & Grudge",
        "summary": "Tracking received hits as grudge stacks to repay amplified retribution, while restoring vitality from fair clashes.",
        "category": "life",
        "accent": "#C94A5A",
        "req": {},
        "silhouette": "sil_an_oai",
        "road_name": "Ân Oán Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Ân Oán (First Glimpse of Debt & Grudge)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "healing_pct", "khi_huyet_pct",
            "pierce_pct", "khi_van", "defense_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "ghi_oan", "name": "Ghi Oán", "gloss": "Ledger of Grudges",
                "small_name": "Oán Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Sổ Đỏ (Red Ledger)", [("attack_pct", [], 2.5)]),
                    ("Khắc Hận (Carved Grudge)", [("crit_damage_pct", [], 2.5)]),
                    ("Ghi Nhớ Đòn (Tally the Blow)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Khắc Cốt Ghi Tâm (Keep the Tally)", "Keep the Tally", "major",
                             "Each time you are hit, gain 1 Grudge stack (cap 8); each stack grants +4% attack."),
                "minors": [
                    eff("Mực Đỏ (Red Ink)", "Red Ink", "minor", "+8% attack."),
                    eff("Mũi Hận (Bitter Edge)", "Bitter Edge", "minor", "+12% critical damage."),
                ],
            },
            {
                "id": "tra_oan", "name": "Trả Oán", "gloss": "Repaying the Debt",
                "small_name": "Báo Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Trả Đủ (Pay in Full)", [("pierce_pct", [], 2.5)]),
                    ("Nhắm Đúng (Unerring Claim)", [("accuracy_pct", [], 2.5)]),
                    ("Đáp Trả (Sharp Reprisal)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Hữu Oán Tất Báo (Settle the Grudge)", "Settle the Grudge", "major",
                             "When hit, reflect 22% of incoming damage and gain +10% pierce for 4 s (once per 2 s)."),
                "minors": [
                    eff("Đòi Nợ (Sharp Claim)", "Sharp Claim", "minor", "+10% pierce."),
                    eff("Nhớ Mặt (Unerring Eye)", "Unerring Eye", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "bao_an", "name": "Báo Ân", "gloss": "Returning Grace",
                "small_name": "Ân Khí", "small": [("healing_pct", [], 1.5), ("khi_van", [], 1.5)],
                "notables": [
                    ("Đáp Ân (Return Kindness)", [("healing_pct", [], 2.5)]),
                    ("Duyên Lành (Good Turn)", [("khi_van", [], 2.5)]),
                    ("Nghĩa Tình (Warm Debt)", [("healing_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hữu Ân Tất Đáp (Grace in the Clash)", "Grace in the Clash", "major",
                             "Whenever you heal, gain +10% attack for 4 s (once per 4 s)."),
                "minors": [
                    eff("Đáp Nghĩa (Warm Return)", "Warm Return", "minor", "+10% healing."),
                    eff("Thiện Duyên (Goodwill)", "Goodwill", "minor", "+12% fortunate encounter chance in mortal ties."),
                ],
            },
            {
                "id": "can_bang", "name": "Cân Bằng", "gloss": "Fair Scales",
                "small_name": "Bình Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Cán Cân (Balanced Beam)", [("khi_huyet_pct", [], 2.5)]),
                    ("Chịu Đòn (Take the Measure)", [("defense_pct", [], 2.5)]),
                    ("Công Bình (Even Hand)", [("defense_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Bình Ân Oán (Balanced Scales)", "Balanced Scales", "major",
                             "Whenever you land a hit, restore 1.5% max health (once per 2.5 s)."),
                "minors": [
                    eff("Sổ Phẳng (Even Ledger)", "Even Ledger", "minor", "+10% max health."),
                    eff("Giữ Nhịp (Even-Scaled Breath)", "Even-Scaled Breath", "minor", "+8% damage dampening."),
                ],
            },
            {
                "id": "thanh_toan", "name": "Thanh Toán", "gloss": "Final Reckoning",
                "small_name": "Toán Khí", "small": [("crit_damage_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Tính Sổ (Close the Book)", [("crit_damage_pct", [], 2.5)]),
                    ("Đòn Quyết (Final Claim)", [("attack_pct", [], 2.5)]),
                    ("Sòng Phẳng (Square the Debt)", [("crit_damage_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Toán Sòng Phẳng (Reckoning Counter)", "Reckoning Counter", "major",
                             "When hit while below 70% health, unleash a counter strike (c_trig 0.45, once per 3 s)."),
                "minors": [
                    eff("Lãi Nặng (Heavy Interest)", "Heavy Interest", "minor", "+15% critical damage."),
                    eff("Chốt Sổ (Final Entry)", "Final Entry", "minor", "+8% armor penetration."),
                ],
            },
        ],
        "capstones": [
            cap("ghi_oan", "Huyết Trái Thập Bội (Blood Debt Paid Tenfold)", "Blood Debt Paid Tenfold", "keystone",
                "Gain 1 Grudge stack whenever hit (cap 10); at 5+ stacks, your hits deal +25% damage and +20% critical damage.",
                "Reduces evade by 12%"),
            cap("tra_oan", "Nhất Kích Tất Hoàn (Not One Blow Unpaid)", "Not One Blow Unpaid", "keystone",
                "Whenever you are hit, reflect 35% of incoming damage and unleash a counter strike (c_trig 0.40, once per 1.8 s).",
                "Reduces max linh lực by 12%"),
            cap("bao_an", "Ân Oán Phân Minh (Grace and Grudge Balanced)", "Grace and Grudge Balanced", "keystone",
                "Whenever you hit a foe, restore 1.5% max health (once per 2 s); whenever you are hit, gain +12% damage dampening for 3 s (once per 4 s).",
                "Reduces basic speed by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 262. Trường Sinh Đạo — Way of Longevity (life)
    # ------------------------------------------------------------------
    {
        "id": "truong_sinh",
        "name": "Trường Sinh Đạo",
        "title": "Vạn Cổ Trường Thanh",
        "gloss": "Way of Longevity",
        "summary": "Deep lifespan preservation, steady vitality regeneration, and calm endurance that outlasts frantic duels.",
        "category": "life",
        "accent": "#6BBF7B",
        "req": {},
        "silhouette": "sil_truong_sinh",
        "road_name": "Trường Sinh Lộ",
        "road_spec": [("lifespan_pct", [], 2.0)],
        "start_name": "Ngộ Trường Sinh (First Glimpse of Longevity)",
        "theme_stats": [
            "lifespan_pct", "health_regen_pct", "health_regen_inc_pct", "khi_huyet_pct",
            "healing_pct", "healing_taken_pct", "linh_luc_regen_inc_pct", "dan_doc_resist_pct",
        ],
        "facets": [
            {
                "id": "duong_tho", "name": "Dưỡng Thọ", "gloss": "Preserving Lifespan",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Thọ Nguyên (Long Years)", [("lifespan_pct", [], 2.5)]),
                    ("Khí Huyết Dồi Dào (Full Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Gốc Rễ Bền (Deep Roots)", [("lifespan_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Thọ Nguyên Thâm Hậu (Deep-Rooted Vitality)", "Deep-Rooted Vitality", "major",
                             "Gain +12% max health and +10% healing taken."),
                "minors": [
                    eff("Tùng Hạc Dưỡng Sinh (Pine-Crane Breath)", "Pine-Crane Breath", "minor", "+10% lifespan."),
                    eff("Tủy Đầy (Deep Marrow)", "Deep Marrow", "minor", "+8% max health."),
                ],
            },
            {
                "id": "hoi_xuan", "name": "Hồi Xuân", "gloss": "Returning Spring",
                "small_name": "Xuân Khí", "small": [("health_regen_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Xuân Sinh (Spring Growth)", [("health_regen_pct", [], 2.5)]),
                    ("Sinh Khí Miên Man (Endless Sap)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Cành Xanh (Green Bough)", [("health_regen_inc_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Cổ Hồi Xuân (Evergreen Pulse)", "Evergreen Pulse", "major",
                             "Every 4 s, restore 2.5% max health and gain 1 Wood buff stack."),
                "minors": [
                    eff("Nhựa Xuân (Spring Sap)", "Spring Sap", "minor", "+15% health regeneration."),
                    eff("Vỏ Sống (Living Bark)", "Living Bark", "minor", "+12% health regeneration rate."),
                ],
            },
            {
                "id": "thanh_doc", "name": "Thanh Độc", "gloss": "Pure Vessels",
                "small_name": "Thanh Khí", "small": [("dan_doc_resist_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Trừ Độc (Clear Toxicity)", [("dan_doc_resist_pct", [], 2.5)]),
                    ("Mạch Sạch (Clean Vessels)", [("healing_taken_pct", [], 2.5)]),
                    ("Lọc Khí (Pure Breath)", [("dan_doc_resist_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Độc Dưỡng Mạch (Purify the Meridians)", "Purify the Meridians", "major",
                             "Every 6 s, cleanse 1 debuff and restore 2% max health."),
                "minors": [
                    eff("Hòa Dược (Pure Pill Absorption)", "Pure Pill Absorption", "minor", "+10% pill toxicity resistance."),
                    eff("Khí Hòa (Evergreen Mend)", "Evergreen Mend", "minor", "+10% healing taken."),
                ],
            },
            {
                "id": "tuc_khi", "name": "Túc Khí", "gloss": "Abundant Qi",
                "small_name": "Túc Khí", "small": [("linh_luc_regen_inc_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Hơi Dài (Deep Inhalation)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Dưỡng Khí (Nourish Qi)", [("healing_pct", [], 2.5)]),
                    ("Miên Trường (Unbroken Stream)", [("linh_luc_regen_inc_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Khí Tức Miên Trường (Unending Breath)", "Unending Breath", "major",
                             "Every 5 s, restore 3% max linh lực and gain +8% healing for 4 s."),
                "minors": [
                    eff("Hơi Dài Miên Trường (Long Exhale)", "Long Exhale", "minor", "+12% linh lực regeneration rate."),
                    eff("Cam Lộ (Nourishing Dew)", "Nourishing Dew", "minor", "+10% healing."),
                ],
            },
            {
                "id": "bat_lao", "name": "Bất Lão", "gloss": "Ageless Poise",
                "small_name": "Lão Khí", "small": [("lifespan_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Tùng Bách (Evergreen Pine)", [("lifespan_pct", [], 2.5)]),
                    ("Bất Suy (Unfading)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Trường Cửu (Long-Lasting)", [("khi_huyet_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Trường Cửu Bất Suy (Outlast the Duel)", "Outlast the Duel", "major",
                             "After 10 s of combat, gain +12% damage dampening and +15% health regeneration rate."),
                "minors": [
                    eff("Lá Thông Xanh (Evergreen Needle)", "Evergreen Needle", "minor", "+10% status resistance."),
                    eff("Trường Thọ (Quiet Longevity)", "Quiet Longevity", "minor", "+10% pill effect during cultivation."),
                ],
            },
        ],
        "capstones": [
            cap("duong_tho", "Tùng Bách Trường Thanh (Immortal Pine Longevity)", "Immortal Pine Longevity", "keystone",
                "Gain +25% health regeneration rate and +20% healing taken; every 4 s restore 3% max health.",
                "Reduces critical damage by 15%"),
            cap("hoi_xuan", "Khô Mộc Phùng Xuân (Second Spring of Life)", "Second Spring of Life", "keystone",
                "Once per fight, refuse down with 18% max health and heal 4% max health every 3 s for 9 s.",
                "Reduces attack by 10%"),
            cap("thanh_doc", "Vô Cấu Trường Sinh (Untainted Vessel of Longevity)", "Untainted Vessel of Longevity", "keystone",
                "Gain +20% status resistance and +15% all resistances; every 5 s cleanse 1 debuff and gain 1 Wood buff stack.",
                "Reduces basic speed by 10%"),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("nhan_tinh", "Mortal Ties Unbroken"), ("truong_sinh", "Second Spring of Life")),
    (("tu_do", "No Chain Can Hold the Wind"), ("kien_nhan", "Patience Outlasts Heaven")),
    (("nhuoc_thuy", "Softness Overcomes Hardness"), ("dai_dung", "Fearless Against Giants")),
    (("tu_tinh", "Never Miss Twice"), ("an_oai", "Blood Debt Paid Tenfold")),
    (("dai_dung", "Undying Valor"), ("kien_nhan", "Ten-Thousand-Year Granite")),
    (("an_oai", "Blood Debt Paid Tenfold"), ("tu_do", "No Chain Can Hold the Wind")),
    (("dai_dung", "Fearless Against Giants"), ("tu_do", "No Chain Can Hold the Wind")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("tu_do", "No Chain Can Hold the Wind"): (["evade"], []),
}

EFFECTS: dict[str, dict[str, Any]] = {
    # === 255. nhan_tinh ===
    "Hearth-Fire Composure": _dao_eff(
        "nhan_tinh",
        "On fight start, gain +12% status resistance and +10% healing taken for 8 s.",
        [{"id": "eff:Hearth-Fire Composure", "on": "fight_start",
          "do": [{"mod": {"status_resist": 12, "heal_taken": 10, "for": 8}}]}],
    ),
    "Warm Lantern": _dao_eff(
        "nhan_tinh",
        "+8% healing taken.",
        [{"id": "eff:Warm Lantern", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}],
    ),
    "Ancestral Incense": _world_eff(
        "nhan_tinh",
        "+10% heart-demon resistance.",
        "tam_ma",
    ),
    "Thread of Mortal Ties": _dao_eff(
        "nhan_tinh",
        "Every 5 s, restore 2% max health and 2% max linh lực.",
        [{"id": "eff:Thread of Mortal Ties", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"share": 0.02}}, {"gain_qi": {"share": 0.02}}]}],
    ),
    "Kindred Spirit": _world_eff(
        "nhan_tinh",
        "+12% fortunate encounter chance in mortal ties.",
        "npc_ties",
    ),
    "Shared Bread": _dao_eff(
        "nhan_tinh",
        "+8% healing.",
        [{"id": "eff:Shared Bread", "on": "always", "do": [{"mod": {"healing": 8}}]}],
    ),
    "Unshaken Mortal Heart": _dao_eff(
        "nhan_tinh",
        "When hit while below 50% health, gain a 5% max-health shield for 4 s (once per 6 s).",
        [{"id": "eff:Unshaken Mortal Heart", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.50}],
          "limit": {"cooldown": 6.0},
          "do": [{"shield": {"share": 0.05, "for": 4}}]}],
    ),
    "Hearthside Pulse": _dao_eff(
        "nhan_tinh",
        "+10% timer resistance.",
        [{"id": "eff:Hearthside Pulse", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Clear Conscience": _dao_eff(
        "nhan_tinh",
        "+8% soul resistance.",
        [{"id": "eff:Clear Conscience", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Gentle Restoration": _dao_eff(
        "nhan_tinh",
        "Whenever you heal, gain +8% damage dampening for 3 s (once per 4 s).",
        [{"id": "eff:Gentle Restoration", "on": "heal_restored", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"dampen_taken": 8, "for": 3}}]}],
    ),
    "Tender Balm": _dao_eff(
        "nhan_tinh",
        "+10% healing.",
        [{"id": "eff:Tender Balm", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Warm Guard": _dao_eff(
        "nhan_tinh",
        "+8% all resistances.",
        [{"id": "eff:Warm Guard", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Lantern in the Storm": _dao_eff(
        "nhan_tinh",
        "While shielded, gain +12% all resistances and +10% evade.",
        [{"id": "eff:Lantern in the Storm", "on": "always",
          "if": [{"any": [{"read": "own.body_shield_share", "op": ">", "value": 0}, {"read": "own.ward_share", "op": ">", "value": 0}]}],
          "do": [{"mod": {"resist": 12, "evade": 10}}]}],
    ),
    "Humble Grit": _dao_eff(
        "nhan_tinh",
        "+10% damage dampening.",
        [{"id": "eff:Humble Grit", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Mortal Fortune": _world_eff(
        "nhan_tinh",
        "+10% mission income.",
        "missions",
    ),
    "Ever-Lit Hearth": _dao_eff(
        "nhan_tinh",
        "On fight start and every 8 s, gain a 7% max-health shield for 5 s and heal 2.5% max health.",
        [
            {"id": "eff:Ever-Lit Hearth start", "on": "fight_start",
             "do": [{"shield": {"share": 0.07, "for": 5}}, {"heal": {"share": 0.025}}]},
            {"id": "eff:Ever-Lit Hearth pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"shield": {"share": 0.07, "for": 5}}, {"heal": {"share": 0.025}}]},
        ],
    ),
    "Mortal Ties Unbroken": _dao_eff(
        "nhan_tinh",
        "Once per fight, refuse down with 12% max health and gain +20% damage dampening for 4 s.",
        [{"id": "eff:Mortal Ties Unbroken", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.12}},
                 {"mod": {"dampen_taken": 20, "for": 4}}]}],
    ),
    "Calm of Ten Thousand Homes": _dao_eff(
        "nhan_tinh",
        "Gain +18% status resistance, +15% timer resistance, and +15% healing taken while above 40% linh lực.",
        [{"id": "eff:Calm of Ten Thousand Homes", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.40}],
          "do": [{"mod": {"status_resist": 18, "timer_resist": 15, "heal_taken": 15}}]}],
    ),

    # === 256. tu_do ===
    "Break the Snare": _dao_eff(
        "tu_do",
        "When a status is applied to you, cleanse 1 debuff and gain +15% evade for 3 s (once per 5 s).",
        [{"id": "eff:Break the Snare", "on": "status_applied", "limit": {"cooldown": 5.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"mod": {"evade": 15, "for": 3}}]}],
    ),
    "Slip the Knot": _dao_eff(
        "tu_do",
        "+12% status resistance.",
        [{"id": "eff:Slip the Knot", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Untethered Withdrawal": _dao_eff(
        "tu_do",
        "+15% escape chance.",
        [{"id": "eff:Untethered Withdrawal", "on": "always", "do": [{"mod": {"escape": 15}}]}],
    ),
    "Unfettered Gale": _dao_eff(
        "tu_do",
        "Whenever you evade, gain +12% art speed and +10% basic speed for 4 s (once per 2 s).",
        [{"id": "eff:Unfettered Gale", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"art_speed": 12, "basic_speed": 10, "for": 4}}]}],
    ),
    "Light Step Free": _dao_eff(
        "tu_do",
        "+6% evade.",
        [{"id": "eff:Light Step Free", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Boundless Sky": _dao_eff(
        "tu_do",
        "+10% art speed.",
        [{"id": "eff:Boundless Sky", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Untamed Cadence": _dao_eff(
        "tu_do",
        "Gain +18% timer resistance; every 6 s, gain 1 Wind buff stack.",
        [
            {"id": "eff:Untamed Cadence mod", "on": "always", "do": [{"mod": {"timer_resist": 18}}]},
            {"id": "eff:Untamed Cadence wind", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]},
        ],
    ),
    "Free Pulse": _dao_eff(
        "tu_do",
        "+12% timer resistance.",
        [{"id": "eff:Free Pulse", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Nimble Wrist": _dao_eff(
        "tu_do",
        "+10% basic speed.",
        [{"id": "eff:Nimble Wrist", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Horizon Stride": _dao_eff(
        "tu_do",
        "For the first 6 s of combat, gain +18% evade and +20% escape chance.",
        [{"id": "eff:Horizon Stride", "on": "fight_start",
          "do": [{"mod": {"evade": 18, "escape": 20, "for": 6}}]}],
    ),
    "Cloud Boots": _world_eff(
        "tu_do",
        "+15% world travel speed.",
        "travel",
    ),
    "Drifting Luck": _world_eff(
        "tu_do",
        "+10% fortunate encounter chance while travelling.",
        "world_events",
    ),
    "Cleanse the Wind": _dao_eff(
        "tu_do",
        "Whenever you cleanse a status, restore 3% max linh lực and gain +10% damage dampening for 3 s (once per 3 s).",
        [{"id": "eff:Cleanse the Wind", "on": "cleansed", "limit": {"cooldown": 3.0},
          "do": [{"gain_qi": {"share": 0.03}}, {"mod": {"dampen_taken": 10, "for": 3}}]}],
    ),
    "Unbent Reed": _dao_eff(
        "tu_do",
        "+10% cleanse resistance.",
        [{"id": "eff:Unbent Reed", "on": "always", "do": [{"mod": {"cleanse_resist": 10}}]}],
    ),
    "Clear Air": _dao_eff(
        "tu_do",
        "+8% all resistances.",
        [{"id": "eff:Clear Air", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "No Chain Can Hold the Wind": _dao_eff(
        "tu_do",
        "Gain +25% status resistance and +25% timer resistance; whenever you evade, cleanse 1 debuff (once per 3 s).",
        [
            {"id": "eff:No Chain Can Hold the Wind mod", "on": "always",
             "do": [{"mod": {"status_resist": 25, "timer_resist": 25}}]},
            {"id": "eff:No Chain Can Hold the Wind cln", "on": "evaded", "limit": {"cooldown": 3.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),
    "Cloud-Treading Liberty": _dao_eff(
        "tu_do",
        "Gain +14% evade and +15% art speed; when you fire an art, gain 1 Wind buff stack (once per 3 s).",
        [
            {"id": "eff:Cloud-Treading Liberty mod", "on": "always",
             "do": [{"mod": {"evade": 14, "art_speed": 15}}]},
            {"id": "eff:Cloud-Treading Liberty wind", "on": "art_fired", "limit": {"cooldown": 3.0},
             "do": [{"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]},
        ],
    ),
    "Unfettered Escape": _dao_eff(
        "tu_do",
        "Gain +30% escape chance and +15% damage dampening for the first 8 s of combat.",
        [
            {"id": "eff:Unfettered Escape esc", "on": "always", "do": [{"mod": {"escape": 30}}]},
            {"id": "eff:Unfettered Escape damp", "on": "fight_start",
             "do": [{"mod": {"dampen_taken": 15, "for": 8}}]},
        ],
    ),

    # === 257. nhuoc_thuy ===
    "Yield to Soften": _dao_eff(
        "nhuoc_thuy",
        "When hit, gain +12% damage dampening and +10% healing taken for 3 s (once per 4 s).",
        [{"id": "eff:Yield to Soften", "on": "was_hit", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"dampen_taken": 12, "heal_taken": 10, "for": 3}}]}],
    ),
    "Soft Current": _dao_eff(
        "nhuoc_thuy",
        "+10% damage dampening.",
        [{"id": "eff:Soft Current", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Water Cushion": _dao_eff(
        "nhuoc_thuy",
        "+8% all resistances.",
        [{"id": "eff:Water Cushion", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Gentle Spring Heal": _dao_eff(
        "nhuoc_thuy",
        "When hit, restore 2.5% max health (once per 3.5 s).",
        [{"id": "eff:Gentle Spring Heal", "on": "was_hit", "limit": {"cooldown": 3.5},
          "do": [{"heal": {"share": 0.025}}]}],
    ),
    "Clear Dew": _dao_eff(
        "nhuoc_thuy",
        "+12% healing.",
        [{"id": "eff:Clear Dew", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Steady Brook": _dao_eff(
        "nhuoc_thuy",
        "+15% health regeneration.",
        [{"id": "eff:Steady Brook", "on": "always", "do": [{"mod": {"hregen": 15}}]}],
    ),
    "Ripple Ward": _dao_eff(
        "nhuoc_thuy",
        "Whenever your ward absorbs damage, restore 2% max health and 2% max linh lực (once per 3 s).",
        [{"id": "eff:Ripple Ward", "on": "ward_absorbed", "limit": {"cooldown": 3.0},
          "do": [{"heal": {"share": 0.02}}, {"gain_qi": {"share": 0.02}}]}],
    ),
    "Mirror Surface": _dao_eff(
        "nhuoc_thuy",
        "+10% ward efficiency.",
        [{"id": "eff:Mirror Surface", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Slippery Flow": _dao_eff(
        "nhuoc_thuy",
        "+6% evade.",
        [{"id": "eff:Slippery Flow", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Drops Become a River": _dao_eff(
        "nhuoc_thuy",
        "Every 4 s, gain 1 Water buff stack and restore 2% max health.",
        [{"id": "eff:Drops Become a River", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}},
                 {"heal": {"share": 0.02}}]}],
    ),
    "Deep Well": _dao_eff(
        "nhuoc_thuy",
        "+12% linh lực regeneration rate.",
        [{"id": "eff:Deep Well", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Dewdrop": _dao_eff(
        "nhuoc_thuy",
        "+12% health regeneration rate.",
        [{"id": "eff:Dewdrop", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Dissolve the Surge": _dao_eff(
        "nhuoc_thuy",
        "When hit while below 70% health, gain a 5% max-health shield for 4 s (once per 5 s).",
        [{"id": "eff:Dissolve the Surge", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.70}],
          "limit": {"cooldown": 5.0},
          "do": [{"shield": {"share": 0.05, "for": 4}}]}],
    ),
    "Calm Pool": _dao_eff(
        "nhuoc_thuy",
        "+10% healing taken.",
        [{"id": "eff:Calm Pool", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Quiet Mist": _world_eff(
        "nhuoc_thuy",
        "+10% herb growth in your herb field.",
        "herb_field",
    ),
    "Softness Overcomes Hardness": _dao_eff(
        "nhuoc_thuy",
        "Single hits cannot deal more than 18% of your max health; when hit, restore 3% max health (once per 4 s).",
        [
            {"id": "eff:Softness Overcomes Hardness cap", "on": "always",
             "do": [{"mod": {"max_hit_hp_share": 0.18}}]},
            {"id": "eff:Softness Overcomes Hardness heal", "on": "was_hit", "limit": {"cooldown": 4.0},
             "do": [{"heal": {"share": 0.03}}]},
        ],
    ),
    "Endless Spring of Soft Water": _dao_eff(
        "nhuoc_thuy",
        "Gain +25% healing and +25% healing taken; every 5 s, heal 3% max health and gain 1 Water buff stack.",
        [
            {"id": "eff:Endless Spring of Soft Water mod", "on": "always",
             "do": [{"mod": {"healing": 25, "heal_taken": 25}}]},
            {"id": "eff:Endless Spring of Soft Water pulse", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"heal": {"share": 0.03}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
        ],
    ),
    "Water-Mirror Sanctuary": _dao_eff(
        "nhuoc_thuy",
        "Gain +20% ward efficiency; when your ward absorbs damage, gain +12% damage dampening for 3 s (once per 3 s).",
        [
            {"id": "eff:Water-Mirror Sanctuary mod", "on": "always", "do": [{"mod": {"ward_pct": 20}}]},
            {"id": "eff:Water-Mirror Sanctuary damp", "on": "ward_absorbed", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"dampen_taken": 12, "for": 3}}]},
        ],
    ),

    # === 258. dai_dung ===
    "Unflinching Gaze": _dao_eff(
        "dai_dung",
        "Deal +14% damage against foes whose health share is higher than yours.",
        [{"id": "eff:Unflinching Gaze", "on": "always",
          "if": [{"read": "foe.hp_share", "op": ">", "value": 0.60}],
          "do": [{"mod": {"dmg_more": 14}}]}],
    ),
    "Lion Heart": _world_eff(
        "dai_dung",
        "+12% heart-demon resistance.",
        "tam_ma",
    ),
    "Firm Will": _dao_eff(
        "dai_dung",
        "+10% status resistance.",
        [{"id": "eff:Firm Will", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Shield-Breaker Valor": _dao_eff(
        "dai_dung",
        "Gain +16% damage and +12% pierce against shielded foes.",
        [{"id": "eff:Shield-Breaker Valor", "on": "always",
          "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}],
          "do": [{"mod": {"dmg_more": 16, "pierce": 12}}]}],
    ),
    "Vanguard Edge": _dao_eff(
        "dai_dung",
        "+8% attack.",
        [{"id": "eff:Vanguard Edge", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Iron Shoulder": _dao_eff(
        "dai_dung",
        "+10% pierce.",
        [{"id": "eff:Iron Shoulder", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Stand the Line": _dao_eff(
        "dai_dung",
        "While below 60% health, gain +12% damage dampening and +12% attack.",
        [{"id": "eff:Stand the Line", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.60}],
          "do": [{"mod": {"dampen_taken": 12, "dmg_more": 12}}]}],
    ),
    "Broad Chest": _dao_eff(
        "dai_dung",
        "+10% max health.",
        [{"id": "eff:Broad Chest", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Dauntless Guard": _dao_eff(
        "dai_dung",
        "+10% damage dampening.",
        [{"id": "eff:Dauntless Guard", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Valor in the Clash": _dao_eff(
        "dai_dung",
        "When you block or are hit, gain +10% critical chance and +8% attack for 4 s (once per 3 s).",
        [
            {"id": "eff:Valor in the Clash hit", "on": "was_hit", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"crit": 10, "dmg_more": 8, "for": 4}}]},
            {"id": "eff:Valor in the Clash blk", "on": "blocked", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"crit": 10, "dmg_more": 8, "for": 4}}]},
        ],
    ),
    "Heavy Parry": _dao_eff(
        "dai_dung",
        "+12 block rating.",
        [{"id": "eff:Heavy Parry", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Bold Strike": _dao_eff(
        "dai_dung",
        "+5% critical chance.",
        [{"id": "eff:Bold Strike", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Roar of Great Valor": _dao_eff(
        "dai_dung",
        "On fight start, gain +15% attack and +10 block rating for 6 s.",
        [{"id": "eff:Roar of Great Valor", "on": "fight_start",
          "do": [{"mod": {"dmg_more": 15, "block": 10, "for": 6}}]}],
    ),
    "Fearless March": _world_eff(
        "dai_dung",
        "+10% mission income.",
        "missions",
    ),
    "Unbroken Morale": _dao_eff(
        "dai_dung",
        "+8% soul resistance.",
        [{"id": "eff:Unbroken Morale", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Fearless Against Giants": _dao_eff(
        "dai_dung",
        "Deal +22% more damage against foes with higher health share than you or active shields, and gain immunity to knockback.",
        [
            {"id": "eff:Fearless Against Giants unmoved", "on": "always",
             "do": [{"mod": {"unmoved": True}}]},
            {"id": "eff:Fearless Against Giants dmg", "on": "always",
             "if": [{"any": [
                 {"read": "foe.hp_share", "op": ">=", "value": 0.65},
                 {"read": "foe.body_shield_share", "op": ">", "value": 0},
                 {"read": "foe.ward_share", "op": ">", "value": 0},
             ]}],
             "do": [{"mod": {"dmg_more": 22}}]},
        ],
    ),
    "Vanguard Shatters All Wards": _dao_eff(
        "dai_dung",
        "Your hits gain +25% ward bypass and +15% pierce; when you land a crit on a shielded foe, restore 2% max health (once per 2 s).",
        [
            {"id": "eff:Vanguard Shatters All Wards mod", "on": "always",
             "do": [{"mod": {"bypass": 25, "pierce": 15}}]},
            {"id": "eff:Vanguard Shatters All Wards crit", "on": "crit",
             "if": [{"any": [{"read": "foe.body_shield_share", "op": ">", "value": 0}, {"read": "foe.ward_share", "op": ">", "value": 0}]}],
             "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.02}}]},
        ],
    ),
    "Undying Valor": _dao_eff(
        "dai_dung",
        "While below 50% health, gain +18% damage dampening, +18% attack, and +15 block rating.",
        [{"id": "eff:Undying Valor", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.50}],
          "do": [{"mod": {"dampen_taken": 18, "dmg_more": 18, "block": 15}}]}],
    ),

    # === 259. kien_nhan ===
    "Stone-Drop Patience": _dao_eff(
        "kien_nhan",
        "Every 3 s, gain 1 Patience stack (cap 10); each stack grants +1.5% all resistances and +1% damage dampening.",
        [
            {"id": "eff:Stone-Drop Patience tick", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "kien_nhan_patience_stk", "add": 1}}]},
            {"id": "eff:Stone-Drop Patience mod", "on": "always",
             "scale": {"read": "own.counter.kien_nhan_patience_stk", "per": 1, "cap": 10},
             "do": [{"mod": {"resist": 1.5, "dampen_taken": 1.0}}]},
        ],
        counters=[{"id": "kien_nhan_patience_stk", "cap": 10}],
    ),
    "Thick Stone": _dao_eff(
        "kien_nhan",
        "+8% all resistances.",
        [{"id": "eff:Thick Stone", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Quiet Endurance": _dao_eff(
        "kien_nhan",
        "+8% damage dampening.",
        [{"id": "eff:Quiet Endurance", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Wait Out the Storm": _dao_eff(
        "kien_nhan",
        "After 12 s of combat, gain +15% status resistance and +15% timer resistance.",
        [{"id": "eff:Wait Out the Storm", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 12}],
          "do": [{"mod": {"status_resist": 15, "timer_resist": 15}}]}],
    ),
    "Stone-Carved Mind": _dao_eff(
        "kien_nhan",
        "+10% status resistance.",
        [{"id": "eff:Stone-Carved Mind", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Patient Respiration": _world_eff(
        "kien_nhan",
        "+6% cultivation speed.",
        "cultivation",
    ),
    "Slow-Boil Vitality": _dao_eff(
        "kien_nhan",
        "Every 5 s, restore 2% max health and 2% max linh lực.",
        [{"id": "eff:Slow-Boil Vitality", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"share": 0.02}}, {"gain_qi": {"share": 0.02}}]}],
    ),
    "Stout Frame": _dao_eff(
        "kien_nhan",
        "+10% max health.",
        [{"id": "eff:Stout Frame", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Steady Hearth": _dao_eff(
        "kien_nhan",
        "+12% health regeneration rate.",
        [{"id": "eff:Steady Hearth", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Measured Guard": _dao_eff(
        "kien_nhan",
        "When hit, gain +10% all resistances for 4 s (once per 4 s).",
        [{"id": "eff:Measured Guard", "on": "was_hit", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"resist": 10, "for": 4}}]}],
    ),
    "Patient Stance": _dao_eff(
        "kien_nhan",
        "+10% timer resistance.",
        [{"id": "eff:Patient Stance", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Solid Footing": _dao_eff(
        "kien_nhan",
        "+10 block rating.",
        [{"id": "eff:Solid Footing", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Late-Bloom Strike": _dao_eff(
        "kien_nhan",
        "After 15 s of combat, gain +18% attack and +10% pierce.",
        [{"id": "eff:Late-Bloom Strike", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 15}],
          "do": [{"mod": {"dmg_more": 18, "pierce": 10}}]}],
    ),
    "Bide Time": _dao_eff(
        "kien_nhan",
        "+8% healing taken.",
        [{"id": "eff:Bide Time", "on": "always", "do": [{"mod": {"heal_taken": 8}}]}],
    ),
    "Calm Seclusion": _world_eff(
        "kien_nhan",
        "+8% heart-demon resistance during seclusion.",
        "seclusion",
    ),
    "Ten-Thousand-Year Granite": _dao_eff(
        "kien_nhan",
        "Every 3 s, gain 1 Granite stack (cap 12); each stack grants +2% all resistances, +1.5% damage dampening, and +1% attack.",
        [
            {"id": "eff:Ten-Thousand-Year Granite tick", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"counter": {"id": "kien_nhan_granite_stk", "add": 1}}]},
            {"id": "eff:Ten-Thousand-Year Granite mod", "on": "always",
             "scale": {"read": "own.counter.kien_nhan_granite_stk", "per": 1, "cap": 12},
             "do": [{"mod": {"resist": 2.0, "dampen_taken": 1.5, "dmg_more": 1.0}}]},
        ],
        counters=[{"id": "kien_nhan_granite_stk", "cap": 12}],
    ),
    "Patience Outlasts Heaven": _dao_eff(
        "kien_nhan",
        "After 10 s of combat, gain +20% damage dampening, +20% status resistance, and cannot be knocked back.",
        [{"id": "eff:Patience Outlasts Heaven", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 10}],
          "do": [{"mod": {"dampen_taken": 20, "status_resist": 20, "unmoved": True}}]}],
    ),
    "Slow-Burn Furnace": _dao_eff(
        "kien_nhan",
        "Gain +20% health regeneration rate and +20% healing taken; every 6 s, gain a 6% max-health shield for 4 s.",
        [
            {"id": "eff:Slow-Burn Furnace mod", "on": "always",
             "do": [{"mod": {"hregen_inc": 20, "heal_taken": 20}}]},
            {"id": "eff:Slow-Burn Furnace shd", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"share": 0.06, "for": 4}}]},
        ],
    ),

    # === 260. tu_tinh ===
    "Learn from the Miss": _dao_eff(
        "tu_tinh",
        "Whenever your attack is evaded or blocked, gain +25% accuracy and +15% critical chance for 4 s.",
        [
            {"id": "eff:Learn from the Miss ev", "on": "was_evaded",
             "do": [{"mod": {"acc": 25, "crit": 15, "for": 4}}]},
            {"id": "eff:Learn from the Miss blk", "on": "hit_stopped",
             "do": [{"mod": {"acc": 25, "crit": 15, "for": 4}}]},
        ],
    ),
    "Clear Sight": _dao_eff(
        "tu_tinh",
        "+12% accuracy.",
        [{"id": "eff:Clear Sight", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Find the Flaw": _dao_eff(
        "tu_tinh",
        "+8% pierce.",
        [{"id": "eff:Find the Flaw", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Mirror of Clarity": _dao_eff(
        "tu_tinh",
        "On fight start, gain +15% accuracy and +12% status resistance.",
        [{"id": "eff:Mirror of Clarity", "on": "fight_start",
          "do": [{"mod": {"acc": 15, "status_resist": 12}}]}],
    ),
    "Quiet Inquiry": _world_eff(
        "tu_tinh",
        "+12% heart-demon resistance.",
        "tam_ma",
    ),
    "Lucid Spirit": _dao_eff(
        "tu_tinh",
        "+8% soul resistance.",
        [{"id": "eff:Lucid Spirit", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Refined Second Stroke": _dao_eff(
        "tu_tinh",
        "Whenever your attack is evaded, gain +20% attack and +12% pierce for 4 s (once per 2 s).",
        [{"id": "eff:Refined Second Stroke", "on": "was_evaded", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"dmg_more": 20, "pierce": 12, "for": 4}}]}],
    ),
    "True-Form Grip": _dao_eff(
        "tu_tinh",
        "+5% critical chance.",
        [{"id": "eff:True-Form Grip", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Corrected Focus": _dao_eff(
        "tu_tinh",
        "+8% attack.",
        [{"id": "eff:Corrected Focus", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Read the Mirror": _dao_eff(
        "tu_tinh",
        "When hit, gain +12% evade and +12% accuracy for 3 s (once per 3 s).",
        [{"id": "eff:Read the Mirror", "on": "was_hit", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"evade": 12, "acc": 12, "for": 3}}]}],
    ),
    "Step Back": _dao_eff(
        "tu_tinh",
        "+6% evade.",
        [{"id": "eff:Step Back", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Inner Eye": _world_eff(
        "tu_tinh",
        "+10% enlightenment insight during cultivation.",
        "cultivation",
    ),
    "Awakened Strike": _dao_eff(
        "tu_tinh",
        "Every 4 hits you land, gain +20% critical chance for 3 s and restore 2% max linh lực.",
        [{"id": "eff:Awakened Strike", "on": "hit_landed", "limit": {"every_n": 4},
          "do": [{"mod": {"crit": 20, "for": 3}}, {"gain_qi": {"share": 0.02}}]}],
    ),
    "True Measure": _dao_eff(
        "tu_tinh",
        "+10% armor penetration.",
        [{"id": "eff:True Measure", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Clear Bestiary Record": _world_eff(
        "tu_tinh",
        "+10% fortunate encounter chance while studying bestiary.",
        "bestiary",
    ),
    "Never Miss Twice": _dao_eff(
        "tu_tinh",
        "Whenever your attack is evaded or blocked, gain +40% accuracy, ignore block, and deal +25% damage for 4 s (once per 3 s).",
        [
            {"id": "eff:Never Miss Twice ev", "on": "was_evaded", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"acc": 40, "ignore_block": True, "dmg_more": 25, "for": 4}}]},
            {"id": "eff:Never Miss Twice blk", "on": "hit_stopped", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"acc": 40, "ignore_block": True, "dmg_more": 25, "for": 4}}]},
        ],
    ),
    "Heart Like a Still Mirror": _dao_eff(
        "tu_tinh",
        "Gain +20% accuracy, +20% status resistance, and +15% evade; when you evade, gain +15% critical chance for 3 s.",
        [
            {"id": "eff:Heart Like a Still Mirror mod", "on": "always",
             "do": [{"mod": {"acc": 20, "status_resist": 20, "evade": 15}}]},
            {"id": "eff:Heart Like a Still Mirror ev", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"mod": {"crit": 15, "for": 3}}]},
        ],
    ),
    "Error Forged into Edge": _dao_eff(
        "tu_tinh",
        "Each time your attack is evaded or blocked, gain 1 Insight stack (cap 6); each stack grants +6% accuracy and +5% critical damage.",
        [
            {"id": "eff:Error Forged into Edge ev", "on": "was_evaded",
             "do": [{"counter": {"id": "tu_tinh_insight_stk", "add": 1}}]},
            {"id": "eff:Error Forged into Edge blk", "on": "hit_stopped",
             "do": [{"counter": {"id": "tu_tinh_insight_stk", "add": 1}}]},
            {"id": "eff:Error Forged into Edge mod", "on": "always",
             "scale": {"read": "own.counter.tu_tinh_insight_stk", "per": 1, "cap": 6},
             "do": [{"mod": {"acc": 6, "crit_mult": 5}}]},
        ],
        counters=[{"id": "tu_tinh_insight_stk", "cap": 6}],
    ),

    # === 261. an_oai ===
    "Keep the Tally": _dao_eff(
        "an_oai",
        "Each time you are hit, gain 1 Grudge stack (cap 8); each stack grants +4% attack.",
        [
            {"id": "eff:Keep the Tally proc", "on": "was_hit",
             "do": [{"counter": {"id": "an_oai_grudge_stk", "add": 1}}]},
            {"id": "eff:Keep the Tally mod", "on": "always",
             "scale": {"read": "own.counter.an_oai_grudge_stk", "per": 1, "cap": 8},
             "do": [{"mod": {"dmg_more": 4}}]},
        ],
        counters=[{"id": "an_oai_grudge_stk", "cap": 8}],
    ),
    "Red Ink": _dao_eff(
        "an_oai",
        "+8% attack.",
        [{"id": "eff:Red Ink", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Bitter Edge": _dao_eff(
        "an_oai",
        "+12% critical damage.",
        [{"id": "eff:Bitter Edge", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Settle the Grudge": _dao_eff(
        "an_oai",
        "When hit, reflect 22% of incoming damage and gain +10% pierce for 4 s (once per 2 s).",
        [{"id": "eff:Settle the Grudge", "on": "was_hit", "limit": {"cooldown": 2.0},
          "do": [{"return_damage": {"share": 0.22}}, {"mod": {"pierce": 10, "for": 4}}]}],
    ),
    "Sharp Claim": _dao_eff(
        "an_oai",
        "+10% pierce.",
        [{"id": "eff:Sharp Claim", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Unerring Eye": _dao_eff(
        "an_oai",
        "+10% accuracy.",
        [{"id": "eff:Unerring Eye", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Grace in the Clash": _dao_eff(
        "an_oai",
        "Whenever you heal, gain +10% attack for 4 s (once per 4 s).",
        [{"id": "eff:Grace in the Clash", "on": "heal_restored", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"dmg_more": 10, "for": 4}}]}],
    ),
    "Warm Return": _dao_eff(
        "an_oai",
        "+10% healing.",
        [{"id": "eff:Warm Return", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Goodwill": _world_eff(
        "an_oai",
        "+12% fortunate encounter chance in mortal ties.",
        "npc_ties",
    ),
    "Balanced Scales": _dao_eff(
        "an_oai",
        "Whenever you land a hit, restore 1.5% max health (once per 2.5 s).",
        [{"id": "eff:Balanced Scales", "on": "hit_landed", "limit": {"cooldown": 2.5},
          "do": [{"heal": {"share": 0.015}}]}],
    ),
    "Even Ledger": _dao_eff(
        "an_oai",
        "+10% max health.",
        [{"id": "eff:Even Ledger", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Even-Scaled Breath": _dao_eff(
        "an_oai",
        "+8% damage dampening.",
        [{"id": "eff:Even-Scaled Breath", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Reckoning Counter": _dao_eff(
        "an_oai",
        "When hit while below 70% health, unleash a counter strike (c_trig 0.45, once per 3 s).",
        [{"id": "eff:Reckoning Counter", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.70}],
          "limit": {"cooldown": 3.0},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["physical"]}}]}],
    ),
    "Heavy Interest": _dao_eff(
        "an_oai",
        "+15% critical damage.",
        [{"id": "eff:Heavy Interest", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Final Entry": _dao_eff(
        "an_oai",
        "+8% armor penetration.",
        [{"id": "eff:Final Entry", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "Blood Debt Paid Tenfold": _dao_eff(
        "an_oai",
        "Gain 1 Grudge stack whenever hit (cap 10); at 5+ stacks, your hits deal +25% damage and +20% critical damage.",
        [
            {"id": "eff:Blood Debt Paid Tenfold proc", "on": "was_hit",
             "do": [{"counter": {"id": "an_oai_blood_debt_stk", "add": 1}}]},
            {"id": "eff:Blood Debt Paid Tenfold mod", "on": "always",
             "if": [{"read": "own.counter.an_oai_blood_debt_stk", "op": ">=", "value": 5}],
             "do": [{"mod": {"dmg_more": 25, "crit_mult": 20}}]},
        ],
        counters=[{"id": "an_oai_blood_debt_stk", "cap": 10}],
    ),
    "Not One Blow Unpaid": _dao_eff(
        "an_oai",
        "Whenever you are hit, reflect 35% of incoming damage and unleash a counter strike (c_trig 0.40, once per 1.8 s).",
        [{"id": "eff:Not One Blow Unpaid", "on": "was_hit", "limit": {"cooldown": 1.8},
          "do": [{"return_damage": {"share": 0.35}},
                 {"free_hit": {"c_trig": 0.40, "tags": ["physical"]}}]}],
    ),
    "Grace and Grudge Balanced": _dao_eff(
        "an_oai",
        "Whenever you hit a foe, restore 1.5% max health (once per 2 s); whenever you are hit, gain +12% damage dampening for 3 s (once per 4 s).",
        [
            {"id": "eff:Grace and Grudge Balanced hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.015}}]},
            {"id": "eff:Grace and Grudge Balanced damp", "on": "was_hit", "limit": {"cooldown": 4.0},
             "do": [{"mod": {"dampen_taken": 12, "for": 3}}]},
        ],
    ),

    # === 262. truong_sinh ===
    "Deep-Rooted Vitality": _dao_eff(
        "truong_sinh",
        "Gain +12% max health and +10% healing taken.",
        [{"id": "eff:Deep-Rooted Vitality", "on": "always",
          "do": [{"mod": {"L1": 12, "heal_taken": 10}}]}],
    ),
    "Pine-Crane Breath": _world_eff(
        "truong_sinh",
        "+10% lifespan.",
        "lifespan",
    ),
    "Deep Marrow": _dao_eff(
        "truong_sinh",
        "+8% max health.",
        [{"id": "eff:Deep Marrow", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Evergreen Pulse": _dao_eff(
        "truong_sinh",
        "Every 4 s, restore 2.5% max health and gain 1 Wood buff stack.",
        [{"id": "eff:Evergreen Pulse", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"heal": {"share": 0.025}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]}],
    ),
    "Spring Sap": _dao_eff(
        "truong_sinh",
        "+15% health regeneration.",
        [{"id": "eff:Spring Sap", "on": "always", "do": [{"mod": {"hregen": 15}}]}],
    ),
    "Living Bark": _dao_eff(
        "truong_sinh",
        "+12% health regeneration rate.",
        [{"id": "eff:Living Bark", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Purify the Meridians": _dao_eff(
        "truong_sinh",
        "Every 6 s, cleanse 1 debuff and restore 2% max health.",
        [{"id": "eff:Purify the Meridians", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"heal": {"share": 0.02}}]}],
    ),
    "Pure Pill Absorption": _world_eff(
        "truong_sinh",
        "+10% pill toxicity resistance.",
        "alchemy",
    ),
    "Evergreen Mend": _dao_eff(
        "truong_sinh",
        "+10% healing taken.",
        [{"id": "eff:Evergreen Mend", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Unending Breath": _dao_eff(
        "truong_sinh",
        "Every 5 s, restore 3% max linh lực and gain +8% healing for 4 s.",
        [{"id": "eff:Unending Breath", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"gain_qi": {"share": 0.03}}, {"mod": {"healing": 8, "for": 4}}]}],
    ),
    "Long Exhale": _dao_eff(
        "truong_sinh",
        "+12% linh lực regeneration rate.",
        [{"id": "eff:Long Exhale", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Nourishing Dew": _dao_eff(
        "truong_sinh",
        "+10% healing.",
        [{"id": "eff:Nourishing Dew", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Outlast the Duel": _dao_eff(
        "truong_sinh",
        "After 10 s of combat, gain +12% damage dampening and +15% health regeneration rate.",
        [{"id": "eff:Outlast the Duel", "on": "always",
          "if": [{"read": "time", "op": ">=", "value": 10}],
          "do": [{"mod": {"dampen_taken": 12, "hregen_inc": 15}}]}],
    ),
    "Evergreen Needle": _dao_eff(
        "truong_sinh",
        "+10% status resistance.",
        [{"id": "eff:Evergreen Needle", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Quiet Longevity": _world_eff(
        "truong_sinh",
        "+10% pill effect during cultivation.",
        "cultivation",
    ),
    "Immortal Pine Longevity": _dao_eff(
        "truong_sinh",
        "Gain +25% health regeneration rate and +20% healing taken; every 4 s restore 3% max health.",
        [
            {"id": "eff:Immortal Pine Longevity mod", "on": "always",
             "do": [{"mod": {"hregen_inc": 25, "heal_taken": 20}}]},
            {"id": "eff:Immortal Pine Longevity heal", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"heal": {"share": 0.03}}]},
        ],
    ),
    "Second Spring of Life": _dao_eff(
        "truong_sinh",
        "Once per fight, refuse down with 18% max health and heal 4% max health every 3 s for 9 s.",
        [{"id": "eff:Second Spring of Life", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.18}},
                 {"heal": {"share": 0.04, "every": 3, "for": 9}}]}],
    ),
    "Untainted Vessel of Longevity": _dao_eff(
        "truong_sinh",
        "Gain +20% status resistance and +15% all resistances; every 5 s cleanse 1 debuff and gain 1 Wood buff stack.",
        [
            {"id": "eff:Untainted Vessel of Longevity mod", "on": "always",
             "do": [{"mod": {"status_resist": 20, "resist": 15}}]},
            {"id": "eff:Untainted Vessel of Longevity cln", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "wood", "n": 1}}]},
        ],
    ),
}

L10N_VI_DAO: dict[str, dict[str, str]] = {
    "nhan_tinh": {
        "name": "Nhân Tình Đạo",
        "title": "Hồng Trần Tụ Ấm",
        "gloss": "Đạo của Tình Người",
        "summary": "Gom nhặt sự điềm tĩnh, sức kháng tâm ma và sinh tồn bền bỉ từ nhân duyên hồng trần.",
    },
    "tu_do": {
        "name": "Tự Do Đạo",
        "title": "Tiêu Dao Vô Câu",
        "gloss": "Đạo của Tự Do",
        "summary": "Rũ bỏ mọi trói buộc và làm chậm bằng thanh tẩy dứt khoát, thân pháp linh hoạt và khả năng thoát thân.",
    },
    "nhuoc_thuy": {
        "name": "Nhược Thủy Đạo",
        "title": "Chí Nhu Dưỡng Sinh",
        "gloss": "Đạo của Nước Mềm",
        "summary": "Lấy nhu hóa cương, làm dịu sát thương dồn dập thành dòng hồi phục sinh lực và linh lực êm ái.",
    },
    "dai_dung": {
        "name": "Đại Dũng Đạo",
        "title": "Hùng Tâm Vô Úy",
        "gloss": "Đạo của Đại Dũng",
        "summary": "Khí phách tiên phong không lùi bước, càng gặp kẻ địch mạnh hay có hộ thuẫn càng tăng uy lực.",
    },
    "kien_nhan": {
        "name": "Kiên Nhẫn Đạo",
        "title": "Thủy Tích Thạch Xuyên",
        "gloss": "Đạo của Kiên Nhẫn",
        "summary": "Sức bền âm ỉ tích lũy phòng ngự và định lực vững vàng qua từng nhịp giao chiến kéo dài.",
    },
    "tu_tinh": {
        "name": "Tự Tỉnh Đạo",
        "title": "Phản Cầu Chư Kỷ",
        "gloss": "Đạo của Tự Tỉnh",
        "summary": "Chuyển hóa ngay đòn đánh hụt hoặc bị đỡ thành độ chính xác sắc bén và sát thương chí mạng.",
    },
    "an_oai": {
        "name": "Ân Oán Đạo",
        "title": "Hữu Ân Tất Báo",
        "gloss": "Đạo của Ân Oán",
        "summary": "Ghi sổ từng đòn phải nhận để hoàn trả gấp bội, đồng thời dưỡng thân qua những lần giao phong sòng phẳng.",
    },
    "truong_sinh": {
        "name": "Trường Sinh Đạo",
        "title": "Vạn Cổ Trường Thanh",
        "gloss": "Đạo của Trường Sinh",
        "summary": "Giữ gìn thọ nguyên thâm hậu và mạch hồi phục liên tục để thắng những trận chiến tiêu hao dài lâu.",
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
    # nhan_tinh
    "Hearth-Fire Composure": {"name": "Lửa Bếp An Tâm", "summary": "Đầu trận, tăng 12% kháng trạng thái và 10% lượng hồi phục nhận vào trong 8 giây."},
    "Warm Lantern": {"name": "Đèn Ấm", "summary": "Tăng 8% lượng hồi phục nhận vào."},
    "Ancestral Incense": {"name": "Khói Hương", "summary": "Tăng 10% kháng tâm ma."},
    "Thread of Mortal Ties": {"name": "Tơ Duyên Nhân Thế", "summary": "Mỗi 5 giây, hồi 2% sinh lực tối đa và 2% linh lực tối đa."},
    "Kindred Spirit": {"name": "Tri Âm", "summary": "Tăng 12% cơ hội gặp cơ duyên trong các mối nhân duyên."},
    "Shared Bread": {"name": "Sẻ Cơm", "summary": "Tăng 8% hiệu quả hồi phục."},
    "Unshaken Mortal Heart": {"name": "Tâm Bình Khí Hòa", "summary": "Khi chịu đòn lúc sinh lực dưới 50%, nhận hộ thuẫn bằng 5% sinh lực tối đa trong 4 giây (tối đa mỗi 6 giây)."},
    "Hearthside Pulse": {"name": "Mạch Tĩnh", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Clear Conscience": {"name": "Lòng Ngay", "summary": "Tăng 8% kháng thần hồn."},
    "Gentle Restoration": {"name": "Dưỡng Sinh Hồi Khí", "summary": "Mỗi khi được hồi phục sinh lực, giảm 8% sát thương nhận vào trong 3 giây (tối đa mỗi 4 giây)."},
    "Tender Balm": {"name": "Thuốc Lành", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Warm Guard": {"name": "Ấm Thân", "summary": "Tăng 8% mọi kháng tính."},
    "Lantern in the Storm": {"name": "Đèn Trong Bão", "summary": "Khi đang có hộ thuẫn, tăng 12% mọi kháng tính và 10% né tránh."},
    "Humble Grit": {"name": "Bền Bỉ", "summary": "Giảm 10% sát thương nhận vào."},
    "Mortal Fortune": {"name": "Phúc Duyên Thế Tục", "summary": "Tăng 10% thu nhập từ nhiệm vụ."},
    "Ever-Lit Hearth": {"name": "Bếp Lửa Bất Tắt", "summary": "Đầu trận và mỗi 8 giây, nhận hộ thuẫn bằng 7% sinh lực tối đa trong 5 giây và hồi 2,5% sinh lực tối đa."},
    "Mortal Ties Unbroken": {"name": "Nhân Duyên Bất Đoạn", "summary": "Mỗi trận một lần, từ chối gục ngã với 12% sinh lực tối đa và giảm 20% sát thương nhận vào trong 4 giây."},
    "Calm of Ten Thousand Homes": {"name": "Vạn Gia An Thái", "summary": "Khi linh lực trên 40%, tăng 18% kháng trạng thái, 15% kháng khống chế thời gian và 15% lượng hồi phục nhận vào."},
    # tu_do
    "Break the Snare": {"name": "Phá Tỏa Thoát Thân", "summary": "Khi bị áp đặt trạng thái, thanh tẩy 1 trạng thái bất lợi và tăng 15% né tránh trong 3 giây (tối đa mỗi 5 giây)."},
    "Slip the Knot": {"name": "Tuột Dây", "summary": "Tăng 12% kháng trạng thái."},
    "Untethered Withdrawal": {"name": "Rút Lui Gọn", "summary": "Tăng 15% cơ hội thoát thân."},
    "Unfettered Gale": {"name": "Gió Lộng Tự Tại", "summary": "Mỗi khi né tránh thành công, tăng 12% tốc độ thi triển và 10% tốc độ đánh thường trong 4 giây (tối đa mỗi 2 giây)."},
    "Light Step Free": {"name": "Nhẹ Bước Tự Do", "summary": "Tăng 6% né tránh."},
    "Boundless Sky": {"name": "Trời Cao Rộng", "summary": "Tăng 10% tốc độ thi triển."},
    "Untamed Cadence": {"name": "Nhịp Tự Do", "summary": "Tăng 18% kháng khống chế thời gian; mỗi 6 giây nhận 1 tầng Phong."},
    "Free Pulse": {"name": "Mạch Thoáng", "summary": "Tăng 12% kháng khống chế thời gian."},
    "Nimble Wrist": {"name": "Cổ Tay Linh", "summary": "Tăng 10% tốc độ đánh thường."},
    "Horizon Stride": {"name": "Vạn Lý Tiêu Dao", "summary": "Trong 6 giây đầu trận, tăng 18% né tránh và 20% cơ hội thoát thân."},
    "Cloud Boots": {"name": "Hài Mây", "summary": "Tăng 15% tốc độ du hành."},
    "Drifting Luck": {"name": "Duyên Lữ Khách", "summary": "Tăng 10% cơ hội gặp cơ duyên khi du hành."},
    "Cleanse the Wind": {"name": "Thanh Phong Tẩy Trần", "summary": "Mỗi khi thanh tẩy trạng thái, hồi 3% linh lực tối đa và giảm 10% sát thương nhận vào trong 3 giây (tối đa mỗi 3 giây)."},
    "Unbent Reed": {"name": "Lau Sậy Mềm", "summary": "Tăng 10% kháng tước tầng."},
    "Clear Air": {"name": "Khí Thoáng", "summary": "Tăng 8% mọi kháng tính."},
    "No Chain Can Hold the Wind": {"name": "Phong Vô Thằng Phược", "summary": "Tăng 25% kháng trạng thái và 25% kháng khống chế thời gian; khi né tránh, thanh tẩy 1 trạng thái bất lợi (tối đa mỗi 3 giây)."},
    "Cloud-Treading Liberty": {"name": "Đạp Vân Tiêu Dao", "summary": "Tăng 14% né tránh và 15% tốc độ thi triển; khi thi triển chiêu thức, nhận 1 tầng Phong (tối đa mỗi 3 giây)."},
    "Unfettered Escape": {"name": "Thoát Xác Tiêu Dao", "summary": "Tăng 30% cơ hội thoát thân và giảm 15% sát thương nhận vào trong 8 giây đầu trận."},
    # nhuoc_thuy
    "Yield to Soften": {"name": "Nhu Thủy Hóa Kình", "summary": "Khi chịu đòn, giảm 12% sát thương nhận vào và tăng 10% lượng hồi phục nhận vào trong 3 giây (tối đa mỗi 4 giây)."},
    "Soft Current": {"name": "Dòng Mềm", "summary": "Giảm 10% sát thương nhận vào."},
    "Water Cushion": {"name": "Đệm Nước", "summary": "Tăng 8% mọi kháng tính."},
    "Gentle Spring Heal": {"name": "Suối Mát Dưỡng Thân", "summary": "Khi chịu đòn, hồi 2,5% sinh lực tối đa (tối đa mỗi 3,5 giây)."},
    "Clear Dew": {"name": "Sương Trong", "summary": "Tăng 12% hiệu quả hồi phục."},
    "Steady Brook": {"name": "Suối Chảy", "summary": "Tăng 15% hồi phục sinh lực."},
    "Ripple Ward": {"name": "Sóng Gợn Hộ Thân", "summary": "Khi hộ tráo hấp thụ sát thương, hồi 2% sinh lực tối đa và 2% linh lực tối đa (tối đa mỗi 3 giây)."},
    "Mirror Surface": {"name": "Mặt Gương", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Slippery Flow": {"name": "Nước Trơn", "summary": "Tăng 6% né tránh."},
    "Drops Become a River": {"name": "Tích Thủy Thành Giang", "summary": "Mỗi 4 giây, nhận 1 tầng Thủy và hồi 2% sinh lực tối đa."},
    "Deep Well": {"name": "Giếng Sâu", "summary": "Tăng 12% tốc độ hồi linh lực."},
    "Dewdrop": {"name": "Giọt Sương", "summary": "Tăng 12% tốc độ hồi phục sinh lực."},
    "Dissolve the Surge": {"name": "Hóa Kình Quy Thủy", "summary": "Khi chịu đòn lúc sinh lực dưới 70%, nhận hộ thuẫn bằng 5% sinh lực tối đa trong 4 giây (tối đa mỗi 5 giây)."},
    "Calm Pool": {"name": "Ao Tĩnh", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Quiet Mist": {"name": "Sương Mờ", "summary": "Tăng 10% tốc độ sinh trưởng dược thảo trong linh điền."},
    "Softness Overcomes Hardness": {"name": "Nhu Thắng Cương", "summary": "Một đòn đánh không thể gây quá 18% sinh lực tối đa; khi chịu đòn, hồi 3% sinh lực tối đa (tối đa mỗi 4 giây)."},
    "Endless Spring of Soft Water": {"name": "Nhược Thủy Trường Lưu", "summary": "Tăng 25% hiệu quả hồi phục và 25% lượng hồi phục nhận vào; mỗi 5 giây hồi 3% sinh lực tối đa và nhận 1 tầng Thủy."},
    "Water-Mirror Sanctuary": {"name": "Thủy Kính Thanh Lưu", "summary": "Tăng 20% hiệu quả hộ tráo; khi hộ tráo hấp thụ sát thương, giảm 12% sát thương nhận vào trong 3 giây (tối đa mỗi 3 giây)."},
    # dai_dung
    "Unflinching Gaze": {"name": "Nhìn Thẳng Địch Thủ", "summary": "Gây thêm 14% sát thương lên kẻ địch có tỷ lệ sinh lực cao hơn."},
    "Lion Heart": {"name": "Gan Sư Tử", "summary": "Tăng 12% kháng tâm ma."},
    "Firm Will": {"name": "Chí Cứng", "summary": "Tăng 10% kháng trạng thái."},
    "Shield-Breaker Valor": {"name": "Phá Tráo Xung Phong", "summary": "Tăng 16% sát thương và 12% xuyên giáp trước kẻ địch đang có hộ thuẫn."},
    "Vanguard Edge": {"name": "Mũi Tiên Phong", "summary": "Tăng 8% sát thương."},
    "Iron Shoulder": {"name": "Vai Sắt", "summary": "Tăng 10% xuyên giáp."},
    "Stand the Line": {"name": "Giữ Vững Tuyến Đầu", "summary": "Khi sinh lực dưới 60%, giảm 12% sát thương nhận vào và tăng 12% sát thương."},
    "Broad Chest": {"name": "Ngực Rộng", "summary": "Tăng 10% sinh lực tối đa."},
    "Dauntless Guard": {"name": "Thế Thủ Vững", "summary": "Giảm 10% sát thương nhận vào."},
    "Valor in the Clash": {"name": "Dũng Khí Giao Phong", "summary": "Khi đỡ gạt hoặc chịu đòn, tăng 10% tỷ lệ bạo kích và 8% sát thương trong 4 giây (tối đa mỗi 3 giây)."},
    "Heavy Parry": {"name": "Đỡ Mạnh", "summary": "Tăng 12 điểm đỡ gạt."},
    "Bold Strike": {"name": "Đòn Táo Bạo", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Roar of Great Valor": {"name": "Hào Khí Xung Thiên", "summary": "Đầu trận, tăng 15% sát thương và 10 điểm đỡ gạt trong 6 giây."},
    "Fearless March": {"name": "Tiến Bước", "summary": "Tăng 10% thu nhập từ nhiệm vụ."},
    "Unbroken Morale": {"name": "Khí Phách Anh Hùng", "summary": "Tăng 8% kháng thần hồn."},
    "Fearless Against Giants": {"name": "Đối Cường Bất Úy", "summary": "Gây thêm 22% sát thương lên kẻ địch có tỷ lệ sinh lực cao hoặc đang có hộ thuẫn, đồng thời miễn nhiễm đẩy lùi."},
    "Vanguard Shatters All Wards": {"name": "Tiên Phong Phá Trận", "summary": "Đòn đánh bỏ qua 25% hộ tráo và tăng 15% xuyên giáp; khi bạo kích trúng mục tiêu có hộ thuẫn, hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Undying Valor": {"name": "Bất Khuất Hùng Tâm", "summary": "Khi sinh lực dưới 50%, giảm 18% sát thương nhận vào, tăng 18% sát thương và 15 điểm đỡ gạt."},
    # kien_nhan
    "Stone-Drop Patience": {"name": "Nước Chảy Đá Mòn", "summary": "Mỗi 3 giây nhận 1 tầng Kiên Nhẫn (tối đa 10); mỗi tầng tăng 1,5% mọi kháng tính và giảm 1% sát thương nhận vào."},
    "Thick Stone": {"name": "Đá Dày", "summary": "Tăng 8% mọi kháng tính."},
    "Quiet Endurance": {"name": "Nhẫn Nại", "summary": "Giảm 8% sát thương nhận vào."},
    "Wait Out the Storm": {"name": "Chờ Qua Cơn Bão", "summary": "Sau 12 giây giao chiến, tăng 15% kháng trạng thái và 15% kháng khống chế thời gian."},
    "Stone-Carved Mind": {"name": "Tâm Bất Động", "summary": "Tăng 10% kháng trạng thái."},
    "Patient Respiration": {"name": "Thở Sâu", "summary": "Tăng 6% tốc độ tu luyện."},
    "Slow-Boil Vitality": {"name": "Hầm Lửa Nhỏ", "summary": "Mỗi 5 giây, hồi 2% sinh lực tối đa và 2% linh lực tối đa."},
    "Stout Frame": {"name": "Thân Vững", "summary": "Tăng 10% sinh lực tối đa."},
    "Steady Hearth": {"name": "Lửa Bền", "summary": "Tăng 12% tốc độ hồi phục sinh lực."},
    "Measured Guard": {"name": "Thủ Chậm Mà Chắc", "summary": "Khi chịu đòn, tăng 10% mọi kháng tính trong 4 giây (tối đa mỗi 4 giây)."},
    "Patient Stance": {"name": "Thế Chờ", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Solid Footing": {"name": "Chân Vững", "summary": "Tăng 10 điểm đỡ gạt."},
    "Late-Bloom Strike": {"name": "Hậu Phát Chế Nhân", "summary": "Sau 15 giây giao chiến, tăng 18% sát thương và 10% xuyên giáp."},
    "Bide Time": {"name": "Chờ Thời", "summary": "Tăng 8% lượng hồi phục nhận vào."},
    "Calm Seclusion": {"name": "Tĩnh Tu", "summary": "Tăng 8% kháng tâm ma khi bế quan."},
    "Ten-Thousand-Year Granite": {"name": "Vạn Niên Bàn Thạch", "summary": "Mỗi 3 giây nhận 1 tầng Bàn Thạch (tối đa 12); mỗi tầng tăng 2% mọi kháng tính, giảm 1,5% sát thương nhận vào và tăng 1% sát thương."},
    "Patience Outlasts Heaven": {"name": "Nhẫn Đợi Thiên Thời", "summary": "Sau 10 giây giao chiến, giảm 20% sát thương nhận vào, tăng 20% kháng trạng thái và miễn nhiễm đẩy lùi."},
    "Slow-Burn Furnace": {"name": "Văn Hỏa Luyện Thân", "summary": "Tăng 20% tốc độ hồi phục sinh lực và 20% lượng hồi phục nhận vào; mỗi 6 giây nhận hộ thuẫn bằng 6% sinh lực tối đa trong 4 giây."},
    # tu_tinh
    "Learn from the Miss": {"name": "Thất Thủ Tự Tỉnh", "summary": "Mỗi khi đòn đánh bị né tránh hoặc bị đỡ, tăng 25% độ chính xác và 15% tỷ lệ bạo kích trong 4 giây."},
    "Clear Sight": {"name": "Mắt Sáng", "summary": "Tăng 12% độ chính xác."},
    "Find the Flaw": {"name": "Soi Kẽ Hở", "summary": "Tăng 8% xuyên giáp."},
    "Mirror of Clarity": {"name": "Minh Kính Chiếu Tâm", "summary": "Đầu trận, tăng 15% độ chính xác và 12% kháng trạng thái."},
    "Quiet Inquiry": {"name": "Tự Vấn", "summary": "Tăng 12% kháng tâm ma."},
    "Lucid Spirit": {"name": "Thần Sáng", "summary": "Tăng 8% kháng thần hồn."},
    "Refined Second Stroke": {"name": "Đổi Thế Đánh Đúng", "summary": "Mỗi khi đòn đánh bị né tránh, tăng 20% sát thương và 12% xuyên giáp trong 4 giây (tối đa mỗi 2 giây)."},
    "True-Form Grip": {"name": "Chắc Tay", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Corrected Focus": {"name": "Tập Trung", "summary": "Tăng 8% sát thương."},
    "Read the Mirror": {"name": "Đọc Thế Đối Phương", "summary": "Khi chịu đòn, tăng 12% né tránh và 12% độ chính xác trong 3 giây (tối đa mỗi 3 giây)."},
    "Step Back": {"name": "Lùi Một Bước", "summary": "Tăng 6% né tránh."},
    "Inner Eye": {"name": "Nội Thị", "summary": "Tăng 10% ngộ đạo khi tu luyện."},
    "Awakened Strike": {"name": "Ngộ Đạo Nhất Kích", "summary": "Mỗi 4 đòn đánh trúng, tăng 20% tỷ lệ bạo kích trong 3 giây và hồi 2% linh lực tối đa."},
    "True Measure": {"name": "Đo Lường", "summary": "Tăng 10% xuyên kháng."},
    "Clear Bestiary Record": {"name": "Ghi Chép Rõ Ràng", "summary": "Tăng 10% cơ hội gặp cơ duyên khi nghiên cứu dị thú chí."},
    "Never Miss Twice": {"name": "Nhất Thất Bất Tái", "summary": "Mỗi khi đòn đánh bị né tránh hoặc bị đỡ, tăng 40% độ chính xác, bỏ qua đỡ gạt và tăng 25% sát thương trong 4 giây (tối đa mỗi 3 giây)."},
    "Heart Like a Still Mirror": {"name": "Tâm Như Minh Kính", "summary": "Tăng 20% độ chính xác, 20% kháng trạng thái và 15% né tránh; khi né tránh, tăng 15% tỷ lệ bạo kích trong 3 giây."},
    "Error Forged into Edge": {"name": "Tri Quá Thành Phong", "summary": "Mỗi khi đòn đánh bị né tránh hoặc bị đỡ, nhận 1 tầng Tỉnh Ngộ (tối đa 6); mỗi tầng tăng 6% độ chính xác và 5% sát thương bạo kích."},
    # an_oai
    "Keep the Tally": {"name": "Khắc Cốt Ghi Tâm", "summary": "Mỗi khi chịu đòn, nhận 1 tầng Oán Khí (tối đa 8); mỗi tầng tăng 4% sát thương."},
    "Red Ink": {"name": "Mực Đỏ", "summary": "Tăng 8% sát thương."},
    "Bitter Edge": {"name": "Mũi Hận", "summary": "Tăng 12% sát thương bạo kích."},
    "Settle the Grudge": {"name": "Hữu Oán Tất Báo", "summary": "Khi chịu đòn, phản lại 22% sát thương và tăng 10% xuyên giáp trong 4 giây (tối đa mỗi 2 giây)."},
    "Sharp Claim": {"name": "Đòi Nợ", "summary": "Tăng 10% xuyên giáp."},
    "Unerring Eye": {"name": "Nhớ Mặt", "summary": "Tăng 10% độ chính xác."},
    "Grace in the Clash": {"name": "Hữu Ân Tất Đáp", "summary": "Mỗi khi được hồi phục sinh lực, tăng 10% sát thương trong 4 giây (tối đa mỗi 4 giây)."},
    "Warm Return": {"name": "Đáp Nghĩa", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Goodwill": {"name": "Thiện Duyên", "summary": "Tăng 12% cơ hội gặp cơ duyên trong các mối nhân duyên."},
    "Balanced Scales": {"name": "Thiên Bình Ân Oán", "summary": "Mỗi khi đánh trúng mục tiêu, hồi 1,5% sinh lực tối đa (tối đa mỗi 2,5 giây)."},
    "Even Ledger": {"name": "Sổ Phẳng", "summary": "Tăng 10% sinh lực tối đa."},
    "Even-Scaled Breath": {"name": "Giữ Nhịp", "summary": "Giảm 8% sát thương nhận vào."},
    "Reckoning Counter": {"name": "Thanh Toán Sòng Phẳng", "summary": "Khi chịu đòn lúc sinh lực dưới 70%, tung đòn phản kích (tối đa mỗi 3 giây)."},
    "Heavy Interest": {"name": "Lãi Nặng", "summary": "Tăng 15% sát thương bạo kích."},
    "Final Entry": {"name": "Chốt Sổ", "summary": "Tăng 8% xuyên kháng."},
    "Blood Debt Paid Tenfold": {"name": "Huyết Trái Thập Bội", "summary": "Mỗi khi chịu đòn nhận 1 tầng Huyết Trái (tối đa 10); khi có từ 5 tầng trở lên, đòn đánh tăng 25% sát thương và 20% sát thương bạo kích."},
    "Not One Blow Unpaid": {"name": "Nhất Kích Tất Hoàn", "summary": "Mỗi khi chịu đòn, phản lại 35% sát thương và tung đòn phản kích (tối đa mỗi 1,8 giây)."},
    "Grace and Grudge Balanced": {"name": "Ân Oán Phân Minh", "summary": "Mỗi khi đánh trúng, hồi 1,5% sinh lực tối đa (tối đa mỗi 2 giây); khi chịu đòn, giảm 12% sát thương nhận vào trong 3 giây (tối đa mỗi 4 giây)."},
    # truong_sinh
    "Deep-Rooted Vitality": {"name": "Thọ Nguyên Thâm Hậu", "summary": "Tăng 12% sinh lực tối đa và 10% lượng hồi phục nhận vào."},
    "Pine-Crane Breath": {"name": "Tùng Hạc Dưỡng Sinh", "summary": "Tăng 10% thọ nguyên."},
    "Deep Marrow": {"name": "Tủy Đầy", "summary": "Tăng 8% sinh lực tối đa."},
    "Evergreen Pulse": {"name": "Vạn Cổ Hồi Xuân", "summary": "Mỗi 4 giây, hồi 2,5% sinh lực tối đa và nhận 1 tầng Mộc."},
    "Spring Sap": {"name": "Nhựa Xuân", "summary": "Tăng 15% hồi phục sinh lực."},
    "Living Bark": {"name": "Vỏ Sống", "summary": "Tăng 12% tốc độ hồi phục sinh lực."},
    "Purify the Meridians": {"name": "Thanh Độc Dưỡng Mạch", "summary": "Mỗi 6 giây, thanh tẩy 1 trạng thái bất lợi và hồi 2% sinh lực tối đa."},
    "Pure Pill Absorption": {"name": "Hòa Dược", "summary": "Tăng 10% kháng đan độc."},
    "Evergreen Mend": {"name": "Khí Hòa", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Unending Breath": {"name": "Khí Tức Miên Trường", "summary": "Mỗi 5 giây, hồi 3% linh lực tối đa và tăng 8% hiệu quả hồi phục trong 4 giây."},
    "Long Exhale": {"name": "Hơi Dài Miên Trường", "summary": "Tăng 12% tốc độ hồi linh lực."},
    "Nourishing Dew": {"name": "Cam Lộ", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Outlast the Duel": {"name": "Trường Cửu Bất Suy", "summary": "Sau 10 giây giao chiến, giảm 12% sát thương nhận vào và tăng 15% tốc độ hồi phục sinh lực."},
    "Evergreen Needle": {"name": "Lá Thông Xanh", "summary": "Tăng 10% kháng trạng thái."},
    "Quiet Longevity": {"name": "Trường Thọ", "summary": "Tăng 10% dược hiệu khi tu luyện."},
    "Immortal Pine Longevity": {"name": "Tùng Bách Trường Thanh", "summary": "Tăng 25% tốc độ hồi phục sinh lực và 20% lượng hồi phục nhận vào; mỗi 4 giây hồi 3% sinh lực tối đa."},
    "Second Spring of Life": {"name": "Khô Mộc Phùng Xuân", "summary": "Mỗi trận một lần, từ chối gục ngã với 18% sinh lực tối đa và hồi 4% sinh lực tối đa mỗi 3 giây trong 9 giây."},
    "Untainted Vessel of Longevity": {"name": "Vô Cấu Trường Sinh", "summary": "Tăng 20% kháng trạng thái và 15% mọi kháng tính; mỗi 5 giây thanh tẩy 1 trạng thái bất lợi và nhận 1 tầng Mộc."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    ek: {"name": ek, "summary": ev["rule"]}
    for ek, ev in EFFECTS.items()
}
