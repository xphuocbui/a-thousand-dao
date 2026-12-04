#!/usr/bin/env python3
"""Wave 12a modular Dao Way definitions (8 Open Rules Ways, Docs 175-182).

Ways:
  175. chinh        — Chính Đạo (Way of Righteous Orthodoxy) [rules]
  176. ta_heterodox — Tà Đạo (Way of Heterodox Guile) [rules]
  177. tham         — Tham Đạo (Way of Bottomless Avarice) [rules]
  178. xa_renounce  — Xả Đạo (Way of Great Renunciation) [rules]
  179. cam_che      — Cấm Chế Đạo (Way of Forbidden Restrictions) [rules]
  180. khe_pact     — Khế Ước Đạo (Way of Binding Pacts) [rules]
  181. luc          — Lực Đạo (Way of Absolute Force) [rules]
  182. mac_diet     — Mặc Diệt Đạo (Way of Quiet Obliteration) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave12a import SILHOUETTES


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
    # 175. Chính Đạo — Way of Righteous Orthodoxy (rules)
    # ------------------------------------------------------------------
    {
        "id": "chinh",
        "name": "Chính Đạo",
        "title": "Quang Minh Chính Đại",
        "gloss": "Way of Righteous Orthodoxy",
        "summary": "Broad-daylight pressure stripping enemy veil and guile, steadfast accuracy, and upright power.",
        "category": "rules",
        "accent": "#FFE082",
        "req": {},
        "silhouette": "sil_chinh",
        "road_name": "Chính Khí Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Chính (First Glimpse of Righteous Orthodoxy)",
        "theme_stats": [
            "attack_pct", "accuracy_pct", "pierce_pct", "resist_pct",
            "tam_ma_resist_pct", "soul_res_pct", "dao_tam", "block_rating",
        ],
        "facets": [
            {
                "id": "quang_minh", "name": "Quang Minh", "gloss": "Broad Daylight",
                "small_name": "Minh Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Nhật Chiếu (Sunlit Gaze)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Mê (Dispel Mist)", [("pierce_pct", [], 2.5)]),
                    ("Quang Chính (Radiant Precision)", [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Quang Minh Phá Tà (Daylight Disperses Guile)", "Daylight Disperses Guile", "major",
                             "Your hits strip 1 Dark buff stack from the foe (once per 2 s) and deal +15% damage against veiled or fogged foes."),
                "minors": [
                    eff("Chính Nhãn (True Sight)", "True Sight", "minor", "+12% accuracy."),
                    eff("Hành Sự Quang Minh (Open Conduct)", "Open Conduct", "minor", "Gain +10% sect reputation from missions and upright deeds."),
                ],
            },
            {
                "id": "chinh_khi", "name": "Chính Khí", "gloss": "Upright Vitality",
                "small_name": "Chính Khí", "small": [("resist_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Khí Hạo Nhiên (Vast Upright Qi)", [("resist_pct", [], 2.5)]),
                    ("Thân Đoan (Steady Posture)", [("block_rating", [], 2.5)]),
                    ("Bất Khuất Tâm (Unbent Spirit)", [("resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Hạo Nhiên Chính Khí (Vast Upright Aura)", "Vast Upright Aura", "major",
                             "Every 6 s, cleanse 1 debuff and gain +10% all resistances for 4 s."),
                "minors": [
                    eff("Đoạn Tà (Ward Off Malice)", "Ward Off Malice", "minor", "+8% all resistances."),
                    eff("Vững Như Bàn Thạch (Steadfast Guard)", "Steadfast Guard", "minor", "+10 block rating."),
                ],
            },
            {
                "id": "trung_dung", "name": "Trung Dung", "gloss": "Unwavering Balance",
                "small_name": "Trung Khí", "small": [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Thủ Trung (Hold the Center)", [("attack_pct", [], 2.5)]),
                    ("Bất Thiên (Unbiased Strike)", [("accuracy_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                    ("Chuẩn Mực (Measured Edge)", [("attack_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Trung Chính Bất Dịch (Unwavering Center)", "Unwavering Center", "major",
                             "When your hit is evaded, gain +18% accuracy and +12% damage for 4 s."),
                "minors": [
                    eff("Chân Đứng Vững (Grounded Stance)", "Grounded Stance", "minor", "+8% attack."),
                    eff("Không Dao Động (Steady Hand)", "Steady Hand", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "luyen_tam", "name": "Luyện Tâm", "gloss": "Tempered Heart",
                "small_name": "Tâm Khí", "small": [("tam_ma_resist_pct", [], 2.0), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Tâm Như Gương (Mirror Heart)", [("tam_ma_resist_pct", [], 3.0)]),
                    ("Định Thần (Settled Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Đạo Tâm Kiên (Firm Dao Heart)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff("Minh Tâm Kiến Tính (Clear Heart Sees True)", "Clear Heart Sees True", "major",
                             "When a debuff is applied to you, gain +15% soul resistance and +12% status resistance for 4 s (once per 4 s)."),
                "minors": [
                    eff("Tịnh Tâm (Quiet Heart)", "Quiet Heart", "minor", "+12% heart demon resistance."),
                    eff("Thủ Hồn (Guard the Soul)", "Guard the Soul", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "thien_uy", "name": "Thiên Uy", "gloss": "Righteous Authority",
                "small_name": "Uy Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Chính Nghĩa (Righteous Might)", [("attack_pct", [], 2.5)]),
                    ("Phá Ngụy (Break Falsehood)", [("pierce_pct", [], 2.5)]),
                    ("Uy Nghiêm (Solemn Presence)", [("attack_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Chính Khí Lẫm Liệt (Awe-Inspiring Orthodoxy)", "Awe-Inspiring Orthodoxy", "major",
                             "While above 50% health, your hits apply 1 Exposed stack for 3 s (once per 2 s) and deal +10% damage."),
                "minors": [
                    eff("Áp Đảo (Upright Pressure)", "Upright Pressure", "minor", "+10% pierce."),
                    eff("Dương Khí (Solar Vitality)", "Solar Vitality", "minor", "+10% healing received while above 50% health."),
                ],
            },
        ],
        "capstones": [
            cap("quang_minh", "Quang Minh Phán Quyết (Broad-Daylight Judgment)", "Broad-Daylight Judgment", "keystone",
                "Your hits ignore enemy evasion bonuses from Veil or Fog and deal +22% damage against foes with Dark buffs.",
                "You cannot gain Veiled or stealth bonuses in combat"),
            cap("trung_dung", "Chính Khí Trụ Thiên (Unbending Upright Pillar)", "Unbending Upright Pillar", "keystone",
                "Every 4 s in combat, cleanse 1 debuff and gain a 6% max-health ward shield for 4 s.",
                "Your critical damage multiplier is reduced by 25%"),
            cap("thien_uy", "Liệt Nhật Tán Tà (Righteous Sun Disperses Shadow)", "Righteous Sun Disperses Shadow", "keystone",
                "Foes taking your hits have their status resistance reduced by 20% and lose 1 Dark buff stack every 3 s.",
                "You deal 12% less damage while below 40% health"),
        ],
    },

    # ------------------------------------------------------------------
    # 176. Tà Đạo — Way of Heterodox Guile (rules)
    # ------------------------------------------------------------------
    {
        "id": "ta_heterodox",
        "name": "Tà Đạo",
        "title": "Huyết Tế Tà Công",
        "gloss": "Way of Heterodox Guile",
        "summary": "Forbidden blood-life sacrifices, amplified curses, and ruthless low-HP execution.",
        "category": "rules",
        "accent": "#C62828",
        "req": {},
        "silhouette": "sil_ta_heterodox",
        "road_name": "Tà Huyết Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Tà (First Glimpse of Heterodox Guile)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "status_duration_pct",
            "resist_pen_pct", "khi_huyet_pct", "healing_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "huyet_te", "name": "Huyết Tế", "gloss": "Blood Sacrifice",
                "small_name": "Huyết Khí", "small": [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Hiến Huyết (Blood Offering)", [("attack_pct", [], 2.5)]),
                    ("Khí Huyết Dồi Dào (Surge of Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Lấy Máu Đổi Công (Crimson Exchange)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Huyết Tế Bạo Phát (Blood-Sacrifice Surge)", "Blood-Sacrifice Surge", "major",
                             "When you fire an art, sacrifice 3% current health to deal +22% damage for 3 s."),
                "minors": [
                    eff("Máu Nóng (Boiling Blood)", "Boiling Blood", "minor", "+10% attack while below 75% health."),
                    eff("Huyết Mạch Dài (Thick Veins)", "Thick Veins", "minor", "+8% max health."),
                ],
            },
            {
                "id": "doc_chu", "name": "Độc Chú", "gloss": "Malicious Curse",
                "small_name": "Chú Khí", "small": [("status_duration_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Khắc Chú (Carved Hex)", [("status_duration_pct", [], 2.5)]),
                    ("Thấu Kháng (Pierce Ward-Resist)", [("resist_pen_pct", [], 2.5)]),
                    ("Độc Ảnh (Venomous Whisper)", [("status_duration_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tà Chú Thực Cốt (Bone-Eating Hex)", "Bone-Eating Hex", "major",
                             "Your hits apply 1 Withering stack for 4 s (once per 2 s); your curses are 20% more potent."),
                "minors": [
                    eff("Dài Chú (Lingering Hex)", "Lingering Hex", "minor", "+12% status duration."),
                    eff("Xuyên Tâm (Pierce Resistance)", "Pierce Resistance", "minor", "+10% resist penetration."),
                ],
            },
            {
                "id": "doat_menh", "name": "Đoạt Mệnh", "gloss": "Ruthless Execution",
                "small_name": "Sát Khí", "small": [("crit_chance_pct", [], 1.0), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Nhìn Thấy Tử Huyệt (Spot the Fatal Seam)", [("crit_chance_pct", [], 2.0)]),
                    ("Đoạt Mệnh Đao (Execution Edge)", [("crit_damage_pct", [], 3.0)]),
                    ("Tàn Sát (Merciless Follow-Up)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thừa Thắng Đoạt Mệnh (Execute the Wounded)", "Execute the Wounded", "major",
                             "Deal +24% damage and gain +12% crit chance against foes below 40% health."),
                "minors": [
                    eff("Ám Kích (Cruel Strike)", "Cruel Strike", "minor", "+15% critical damage."),
                    eff("Mũi Nhọn Tà Đạo (Crooked Edge)", "Crooked Edge", "minor", "+6% crit chance."),
                ],
            },
            {
                "id": "ta_khieu", "name": "Tà Khiếu", "gloss": "Crooked Aperture",
                "small_name": "Khiếu Khí", "small": [("x_soul", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Khiếu Ngược (Reversed Aperture)", [("x_soul", [], 2.5)]),
                    ("Tà Hồn (Crooked Soul)", [("resist_pen_pct", [], 2.0), ("crit_damage_pct", [], 1.5)]),
                    ("Hút Tinh (Drain Essence)", [("healing_pct", [], 2.0)]),
                ],
                "major": eff("Huyết Khí Hồi Lưu (Crimson Leech)", "Crimson Leech", "major",
                             "Your crits leech 4% of damage dealt as health (once per 1 s)."),
                "minors": [
                    eff("Hấp Huyết (Blood Sip)", "Blood Sip", "minor", "+4% health leech on hits."),
                    eff("Tâm Ma Tụ Lực (Shadow Fuel)", "Shadow Fuel", "minor", "Heart demon builds 20% faster after fights, but grants +8% attack in combat."),
                ],
            },
            {
                "id": "nghich_thien", "name": "Nghịch Thiên", "gloss": "Defiant Heresy",
                "small_name": "Nghịch Khí", "small": [("attack_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Bất Tử Tà Ý (Defiant Will)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tuyệt Cảnh Cuồng Công (Desperate Frenzy)", [("attack_pct", [], 2.5)]),
                    ("Huyết Chiến (Blood Frenzy)", [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Cửu Tử Nhất Sinh (Nine Deaths, One Breath)", "Nine Deaths, One Breath", "major",
                             "While below 35% health, gain +20% attack and +15% basic speed."),
                "minors": [
                    eff("Liều Mạng (Reckless Rush)", "Reckless Rush", "minor", "+12% damage while below 50% health."),
                    eff("Tà Thân (Sinister Resilience)", "Sinister Resilience", "minor", "+10% healing power."),
                ],
            },
        ],
        "capstones": [
            cap("huyet_te", "Cấm Huyết Tà Ước (Forbidden Blood-Covenant)", "Forbidden Blood-Covenant", "keystone",
                "Your arts cost 4% current health instead of 30% of their linh lực cost, and grant +25% damage for 3 s on cast.",
                "Your passive health regeneration is reduced by 50%"),
            cap("doc_chu", "Vạn Chú Thực Cốt (Ten-Thousand-Curse Marrow)", "Ten-Thousand-Curse Marrow", "keystone",
                "Every 3rd hit applies 1 Corpse Rot stack for 5 s, and foes with 3+ debuff types take +20% more damage from you.",
                "Your all resistances are reduced by 12%"),
            cap("doat_menh", "Tà Phong Đoạn Mệnh (Merciless Heterodox Severance)", "Merciless Heterodox Severance", "keystone",
                "Once per fight, refuse going down, heal 15% max health, and gain +30% damage for 5 s.",
                "You receive 20% less healing from pills and allies"),
        ],
    },

    # ------------------------------------------------------------------
    # 177. Tham Đạo — Way of Bottomless Avarice (rules)
    # ------------------------------------------------------------------
    {
        "id": "tham",
        "name": "Tham Đạo",
        "title": "Thôn Thiên Đoạt Bảo",
        "gloss": "Way of Bottomless Avarice",
        "summary": "Siphoning enemy linh lực and stripping wards and buffs into your own coffers.",
        "category": "rules",
        "accent": "#FFB300",
        "req": {},
        "silhouette": "sil_tham",
        "road_name": "Tham Khố Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Ngộ Tham (First Glimpse of Bottomless Avarice)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_on_crit_pct", "pierce_pct", "resist_pen_pct",
            "attack_pct", "co_duyen_pct", "mission_income_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "hap_linh", "name": "Hấp Linh", "gloss": "Qi Siphon",
                "small_name": "Hấp Khí", "small": [("linh_luc_pct", [], 1.5), ("linh_luc_on_crit_pct", [], 1.5)],
                "notables": [
                    ("Hút Linh (Drain the Pool)", [("linh_luc_pct", [], 2.5)]),
                    ("Bạo Kích Tụ Khí (Crit Siphon)", [("linh_luc_on_crit_pct", [], 2.5)]),
                    ("Đoạt Mạch (Tap the Vein)", [("pierce_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Hấp Tinh Đoạt Khí (Siphon Star Qi)", "Siphon Star Qi", "major",
                             "Your hits burn 3% of the foe's linh lực and restore 2% of your max linh lực (once per 2 s)."),
                "minors": [
                    eff("Bể Linh Rộng (Deep Coffer)", "Deep Coffer", "minor", "+10% max linh lực."),
                    eff("Thu Khí Nhanh (Swift Qi Siphon)", "Swift Qi Siphon", "minor", "+5% linh lực leech on hits."),
                ],
            },
            {
                "id": "doat_bao", "name": "Đoạt Bảo", "gloss": "Strip & Seize",
                "small_name": "Đoạt Khí", "small": [("pierce_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Tước Tráo (Peel the Ward)", [("pierce_pct", [], 2.5)]),
                    ("Thu Phục (Pocket the Shield)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Cướp Thế (Steal Momentum)", [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Đoạt Tráo Nhập Khố (Plunder the Ward)", "Plunder the Ward", "major",
                             "Every 4 hits, strip 1 elemental buff from the foe and gain a 4% max-health ward shield for 4 s."),
                "minors": [
                    eff("Xé Hộ Thuẫn (Tear the Shield)", "Tear the Shield", "minor", "+12% ward bypass."),
                    eff("Giữ Của (Tight Grip)", "Tight Grip", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "tich_tu", "name": "Tích Tụ", "gloss": "Hoarded Reserves",
                "small_name": "Tụ Khí", "small": [("attack_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Khố Đầy (Full Vault)", [("attack_pct", [], 2.5)]),
                    ("Tích Kim (Hoarded Gold)", [("linh_luc_pct", [], 2.5)]),
                    ("Trọng Lượng Của Cải (Weight of Treasure)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Tích Khí Thành Uy (Full Coffer Might)", "Full Coffer Might", "major",
                             "While above 70% linh lực, gain +18% attack and +10% resist penetration."),
                "minors": [
                    eff("Tiết Kiệm (Miserly Cast)", "Miserly Cast", "minor", "Reduce art linh lực cost by 8%."),
                    eff("Cất Giữ (Stashed Reserve)", "Stashed Reserve", "minor", "+10% linh lực gained on crit."),
                ],
            },
            {
                "id": "tham_lam", "name": "Tham Lam", "gloss": "Insatiable Maw",
                "small_name": "Tham Khí", "small": [("co_duyen_pct", [], 1.5), ("mission_income_pct", [], 2.0)],
                "notables": [
                    ("Mắt Săn Bảo (Treasure Eye)", [("co_duyen_pct", [], 2.5)]),
                    ("Thu Hoạch Đậm (Rich Spoils)", [("mission_income_pct", [], 3.0)]),
                    ("Không Chừa Một Xu (Leave Nothing)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Khẩu Vị Vô Tận (Insatiable Appetite)", "Insatiable Appetite", "major",
                             "When you kill or wound a foe, restore 8% max health and 10% max linh lực."),
                "minors": [
                    eff("Tăng Bổng Lộc (Greed's Dividend)", "Greed's Dividend", "minor", "+15% mission and loot income."),
                    eff("Đánh Hơi Cơ Duyên (Scent of Fortune)", "Scent of Fortune", "minor", "+10% serendipity."),
                ],
            },
            {
                "id": "vo_day", "name": "Vô Đáy", "gloss": "Bottomless Coffer",
                "small_name": "Khố Khí", "small": [("resist_pen_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Hố Sâu (Deep Pit)", [("resist_pen_pct", [], 2.5)]),
                    ("Nuốt Chửng (Swallow Whole)", [("attack_pct", [], 2.5)]),
                    ("Tràn Bờ (Overflowing Rim)", [("ward_efficiency_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Linh Khố Tràn Đầy (Overflowing Vault)", "Overflowing Vault", "major",
                             "Whenever you gain linh lực while at or above 90% linh lực, gain a 3% max-health ward shield for 3 s (once per 2.5 s)."),
                "minors": [
                    eff("Thẩm Thấu (Greedy Penetration)", "Greedy Penetration", "minor", "+8% resist penetration."),
                    eff("Đáy Không Tới (No Bottom)", "No Bottom", "minor", "+10% pierce."),
                ],
            },
        ],
        "capstones": [
            cap("hap_linh", "Thôn Phệ Vô Đáy (Bottomless Siphon)", "Bottomless Siphon", "keystone",
                "Your hits burn 5% of the foe's linh lực and leech 8% linh lực; against foes below 20% linh lực, deal +25% damage.",
                "Your art linh lực costs are increased by 15%"),
            cap("doat_bao", "Đoạt Tráo Cướp Pháp (Seize Every Ward and Blessing)", "Seize Every Ward and Blessing", "keystone",
                "Every 3rd hit strips 1 buff from the foe; each successful strip grants you 1 random elemental buff stack (once per 2 s).",
                "Your own buff stacks expire 20% faster"),
            cap("vo_day", "Tụ Bảo Tràn Khố (Golden Coffer Overflow)", "Golden Coffer Overflow", "keystone",
                "Gain +1% damage for every 4% of your current linh lực share (up to +25% at full linh lực).",
                "While below 30% linh lực, you deal 15% less damage"),
        ],
    },

    # ------------------------------------------------------------------
    # 178. Xả Đạo — Way of Great Renunciation (rules)
    # ------------------------------------------------------------------
    {
        "id": "xa_renounce",
        "name": "Xả Đạo",
        "title": "Đại Xả Quy Chân",
        "gloss": "Way of Great Renunciation",
        "summary": "Consuming excess wards and attachments to unleash devastating burst damage and clarity.",
        "category": "rules",
        "accent": "#80DEEA",
        "req": {},
        "silhouette": "sil_xa_renounce",
        "road_name": "Xả Ly Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Xả (First Glimpse of Great Renunciation)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "ward_efficiency_pct", "body_shield_pct",
            "art_speed_pct", "pierce_pct", "dao_tam", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "xa_trao", "name": "Xả Tráo", "gloss": "Shatter the Ward",
                "small_name": "Xả Khí", "small": [("ward_efficiency_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Phá Tráo (Break the Shell)", [("attack_pct", [], 2.5)]),
                    ("Tích Rồi Xả (Fill to Release)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Bạo Kích Ly Thân (Shatter Edge)", [("crit_damage_pct", [], 2.5)]),
                ],
                "major": eff("Xả Tráo Phóng Kình (Release the Ward)", "Release the Ward", "major",
                             "When you fire an art while shielded, consume your ward shield to deal a bonus shockwave hit (c_trig 0.55, once per 3 s)."),
                "minors": [
                    eff("Vỏ Mỏng Sắc Bén (Sharp Shell)", "Sharp Shell", "minor", "+10% ward efficiency."),
                    eff("Lực Tích Tụ (Stored Force)", "Stored Force", "minor", "+12% critical damage."),
                ],
            },
            {
                "id": "buong_bo", "name": "Buông Bỏ", "gloss": "Shed Attachment",
                "small_name": "Ly Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Vô Chấp (No Clinging)", [("dao_tam", [], 2.5)]),
                    ("Ly Ma (Free of Demons)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Nhẹ Gánh (Unburdened)", [("art_speed_pct", [], 2.0)]),
                ],
                "major": eff("Xả Chấp Thanh Tâm (Shed to Cleanse)", "Shed to Cleanse", "major",
                             "When your shield breaks, immediately cleanse 1 debuff and gain +18% damage for 4 s."),
                "minors": [
                    eff("Tâm Nhẹ (Unburdened Heart)", "Unburdened Heart", "minor", "+12% heart demon resistance."),
                    eff("Đạo Tâm Thuần (Pure Dao Heart)", "Pure Dao Heart", "minor", "+2 Dao Heart."),
                ],
            },
            {
                "id": "khong_giu", "name": "Không Giữ", "gloss": "Empty-Handed Surge",
                "small_name": "Không Khí", "small": [("art_speed_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Tay Trắng (Empty Hands)", [("art_speed_pct", [], 2.5)]),
                    ("Xuyên Thấu (Unfettered Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Tốc Phát (Swift Release)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vô Thủ Tốc Công (Empty-Handed Speed)", "Empty-Handed Speed", "major",
                             "While you have no ward shield, gain +16% art speed and +14% attack."),
                "minors": [
                    eff("Nhẹ Thân (Unencumbered)", "Unencumbered", "minor", "+8% art speed."),
                    eff("Phá Chấp (Break Barriers)", "Break Barriers", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "tan_khi", "name": "Tán Khí", "gloss": "Dispersed Qi Blast",
                "small_name": "Tán Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Tán Linh (Scatter Qi)", [("attack_pct", [], 2.5)]),
                    ("Chấn Nổ (Burst Shock)", [("crit_damage_pct", [], 3.0)]),
                    ("Phóng Xuất (All-Out Cast)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tán Tầng Hóa Kình (Burn Buffs for Force)", "Burn Buffs for Force", "major",
                             "Every 3 arts you fire, consume 1 of your elemental buff stacks to deal +28% damage on that art."),
                "minors": [
                    eff("Hào Phóng (Open-Handed)", "Open-Handed", "minor", "+10% attack."),
                    eff("Hộ Thể Nhẹ (Light Body Ward)", "Light Body Ward", "minor", "+8% body shield."),
                ],
            },
            {
                "id": "thanh_tinh", "name": "Thanh Tĩnh", "gloss": "Serene Renunciation",
                "small_name": "Tĩnh Khí", "small": [("body_shield_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tâm Tĩnh (Still Mind)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Thân Tịnh (Clean Vessel)", [("body_shield_pct", [], 2.5)]),
                    ("Buông Mà Vững (Calm in Loss)", [("dao_tam", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Xả Hậu Hồi Xuân (Renewal After Release)", "Renewal After Release", "major",
                             "When your shield breaks, heal 5% max health (once per 5 s)."),
                "minors": [
                    eff("Thả Lỏng (Unclenched)", "Unclenched", "minor", "+10% status resistance."),
                    eff("Bế Quan Tĩnh (Detached Seclusion)", "Detached Seclusion", "minor", "Gain +5% breakthrough success chance after shedding heart demon."),
                ],
            },
        ],
        "capstones": [
            cap("xa_trao", "Đại Xả Bạo Phát (Great Renunciation Burst)", "Great Renunciation Burst", "keystone",
                "Every 8 s, gain a 10% max-health ward shield; when you fire an art, release the ward to deal a heavy burst hit (c_trig 0.85, once per 5 s).",
                "Your ward shields decay 50% faster"),
            cap("buong_bo", "Phá Khí Lưu Phong (Shatter the Vessel, Keep the Edge)", "Shatter the Vessel, Keep the Edge", "keystone",
                "Whenever you cleanse a debuff or lose a shield, gain +30% critical damage and +15% pierce for 5 s.",
                "Your maximum ward shield capacity is reduced by 20%"),
            cap("khong_giu", "Không Thủ Ngộ Đạo (Empty-Handed Enlightenment)", "Empty-Handed Enlightenment", "keystone",
                "While you have 0 ward shield and 0 elemental buff stacks, deal +28% more damage and gain +20% art speed.",
                "You cannot retain elemental buff stacks longer than 4 s"),
        ],
    },

    # ------------------------------------------------------------------
    # 179. Cấm Chế Đạo — Way of Forbidden Restrictions (rules)
    # ------------------------------------------------------------------
    {
        "id": "cam_che",
        "name": "Cấm Chế Đạo",
        "title": "Thập Cấm Trấn Pháp",
        "gloss": "Way of Forbidden Restrictions",
        "summary": "Xianxia law-seals silencing enemy casts, locking meridians, and stacking restriction glyphs.",
        "category": "rules",
        "accent": "#7E57C2",
        "req": {},
        "silhouette": "sil_cam_che",
        "road_name": "Cấm Văn Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Ngộ Cấm (First Glimpse of Forbidden Restrictions)",
        "theme_stats": [
            "status_duration_pct", "status_resist_pct", "accuracy_pct", "resist_pen_pct",
            "formation_power_pct", "timer_resist_pct", "defense_pct", "than_thuc_pct",
        ],
        "facets": [
            {
                "id": "cam_ngon", "name": "Cấm Ngôn", "gloss": "Silence Seal",
                "small_name": "Cấm Khí", "small": [("status_duration_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Khóa Khẩu (Seal the Lips)", [("status_duration_pct", [], 2.5)]),
                    ("Điểm Chuẩn (Pin the Seal)", [("accuracy_pct", [], 2.5)]),
                    ("Cấm Thuật (Halt the Chant)", [("resist_pen_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Cấm Ngôn Thiên Ấn (Heavenly Silence Seal)", "Heavenly Silence Seal", "major",
                             "When you fire an art, apply Silence to the foe for 1.5 s (once per 6 s)."),
                "minors": [
                    eff("Chữ Cấm (Prohibition Glyph)", "Prohibition Glyph", "minor", "+12% status duration."),
                    eff("Khóa Ấn (Locking Sigil)", "Locking Sigil", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "phong_mach", "name": "Phong Mạch", "gloss": "Meridian Lock",
                "small_name": "Phong Khí", "small": [("resist_pen_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Đóng Huyệt (Shut the Gate)", [("resist_pen_pct", [], 2.5)]),
                    ("Áp Thần Thức (Soul Pressure)", [("than_thuc_pct", [], 2.5)]),
                    ("Ngưng Trệ (Stagnant Flow)", [("status_duration_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Phong Mạch Trệ Khí (Seal Meridian and Flow)", "Seal Meridian and Flow", "major",
                             "Every 4 hits apply Sealed Meridian for 2 s and Stagnation for 3 s (once per 5 s)."),
                "minors": [
                    eff("Chặn Khí (Choke the Vein)", "Choke the Vein", "minor", "+10% resist penetration."),
                    eff("Định Thức (Focus Sense)", "Focus Sense", "minor", "+8% spirit sense."),
                ],
            },
            {
                "id": "khoa_than", "name": "Khóa Thân", "gloss": "Binding Glyph",
                "small_name": "Khóa Khí", "small": [("defense_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Xích Pháp (Law Shackles)", [("defense_pct", [], 2.5)]),
                    ("Kháng Chế (Resist Restraint)", [("timer_resist_pct", [], 2.5)]),
                    ("Trọng Ấn (Heavy Seal)", [("status_resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Khóa Thân Định Ảnh (Bind the Shadow)", "Bind the Shadow", "major",
                             "Your hits apply Bound for 2.5 s (once per 4 s) and reduce the foe's evade by 12%."),
                "minors": [
                    eff("Giữ Chặt (Hold Fast)", "Hold Fast", "minor", "+10% lock."),
                    eff("Thân Vững (Anchored)", "Anchored", "minor", "+10% defense."),
                ],
            },
            {
                "id": "tran_ap", "name": "Trấn Áp", "gloss": "Suppressing Decree",
                "small_name": "Trấn Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Bất Động Lệnh (Stillness Decree)", [("timer_resist_pct", [], 2.5)]),
                    ("Miễn Cấm (Counter-Seal)", [("status_resist_pct", [], 2.5)]),
                    ("Trấn Trận (Anchor Formation)", [("formation_power_pct", [], 2.5)]),
                ],
                "major": eff("Cấm Chế Phản Áp (Counter-Suppression)", "Counter-Suppression", "major",
                             "When the foe fires an art, slow their art speed by 15% for 3 s (once per 4 s)."),
                "minors": [
                    eff("Kháng Phong (Seal Resistance)", "Seal Resistance", "minor", "+10% timer resistance."),
                    eff("Cấm Trận (Restriction Array)", "Restriction Array", "minor", "+10% formation power."),
                ],
            },
            {
                "id": "phap_van", "name": "Pháp Văn", "gloss": "Restriction Script",
                "small_name": "Văn Khí", "small": [("formation_power_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Khắc Văn (Carve the Decree)", [("formation_power_pct", [], 2.5)]),
                    ("Liên Hoàn Ấn (Chained Seals)", [("status_duration_pct", [], 2.5)]),
                    ("Thấu Cấm (Piercing Decree)", [("resist_pen_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Cấm Văn Tích Tầng (Stacking Law-Script)", "Stacking Law-Script", "major",
                             "Each hit against a silenced, bound, or meridian-sealed foe deals +16% damage."),
                "minors": [
                    eff("Bút Pháp Tốc (Fleet Sigil)", "Fleet Sigil", "minor", "+10% status application chance."),
                    eff("Khắc Trận Đồ (Formation Etching)", "Formation Etching", "minor", "+10% formation power in world arrays."),
                ],
            },
        ],
        "capstones": [
            cap("cam_ngon", "Thập Cấm Thiên Ấn (Heavenly Seal of Ten Prohibitions)", "Heavenly Seal of Ten Prohibitions", "keystone",
                "Every 6 s, apply Silence (1.5 s) and Sealed Meridian (2 s) to the foe simultaneously.",
                "Your own art cooldowns are 12% slower"),
            cap("phong_mach", "Cửu Mạch Tuyệt Phong (Nine-Meridian Absolute Lock)", "Nine-Meridian Absolute Lock", "keystone",
                "Foes afflicted by Sealed Meridian or Bound take +24% more damage from your hits and cannot gain elemental buffs.",
                "Your direct basic attack speed is reduced by 15%"),
            cap("phap_van", "Pháp Văn Trấn Thế (Immutable Law-Script Suppression)", "Immutable Law-Script Suppression", "keystone",
                "Your restriction statuses last 35% longer and gain +25% timer resistance.",
                "You deal 15% less critical damage"),
        ],
    },

    # ------------------------------------------------------------------
    # 180. Khế Ước Đạo — Way of Binding Pacts (rules)
    # ------------------------------------------------------------------
    {
        "id": "khe_pact",
        "name": "Khế Ước Đạo",
        "title": "Song Phương Thiết Khế",
        "gloss": "Way of Binding Pacts",
        "summary": "Symmetric law covenants taxing both sides evenly while profiting from strict compliance.",
        "category": "rules",
        "accent": "#90A4AE",
        "req": {},
        "silhouette": "sil_khe_pact",
        "road_name": "Khế Ước Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Khế (First Glimpse of Binding Pacts)",
        "theme_stats": [
            "defense_pct", "accuracy_pct", "resist_pct", "status_resist_pct",
            "ward_efficiency_pct", "dao_tam", "health_regen_pct", "linh_luc_regen_pct",
        ],
        "facets": [
            {
                "id": "binh_dang", "name": "Bình Đẳng", "gloss": "Symmetric Clause",
                "small_name": "Bình Khí", "small": [("accuracy_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Cân Bằng (Balanced Scale)", [("accuracy_pct", [], 2.5)]),
                    ("Bất Thiên Lệch (No Favoritism)", [("defense_pct", [], 2.5)]),
                    ("Đồng Quy (Equal Footing)", [("resist_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Bình Đẳng Điều Khoản (Symmetric Law Clause)", "Symmetric Law Clause", "major",
                             "Gain +20% accuracy and +10% block rating; your attacks cannot miss against foes with evade below 25%."),
                "minors": [
                    eff("Định Chuẩn Khế (Measured Stroke)", "Measured Stroke", "minor", "+10% accuracy."),
                    eff("Giáp Đồng Đều (Even Guard)", "Even Guard", "minor", "+10% defense."),
                ],
            },
            {
                "id": "boi_uoc", "name": "Bồi Ước", "gloss": "Breach Penalty",
                "small_name": "Phạt Khí", "small": [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Phạt Kẻ Bội (Punish the Breaker)", [("resist_pct", [], 2.5)]),
                    ("Ký Kết Vững (Binding Ink)", [("status_resist_pct", [], 2.5)]),
                    ("Truy Đòi (Exact the Toll)", [("accuracy_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Bội Ước Phản Phạt (Breach Penalty)", "Breach Penalty", "major",
                             "Whenever the foe fires an art, deal 12% return damage and gain a 3% max-health ward shield for 3 s (once per 3 s)."),
                "minors": [
                    eff("Điều Khoản Nghiêm (Strict Clause)", "Strict Clause", "minor", "+10% all resistances."),
                    eff("Ấn Ký Khế (Notary Seal)", "Notary Seal", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "thu_khe", "name": "Thủ Khế", "gloss": "Strict Compliance",
                "small_name": "Thủ Khí", "small": [("ward_efficiency_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Giữ Trọn Lời (Keep the Word)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Hồi Phục Đúng Kỳ (Scheduled Renewal)", [("health_regen_pct", [], 2.5)]),
                    ("Đúng Nhịp Khế (Cadence of Law)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff("Thủ Khế Đắc Lộc (Reward of Compliance)", "Reward of Compliance", "major",
                             "Every 5 s, if you did not miss a hit since the last pulse, heal 3% max health and restore 3% max linh lực."),
                "minors": [
                    eff("Hộ Tráo Khế (Covenant Ward)", "Covenant Ward", "minor", "+10% ward efficiency."),
                    eff("Nhịp Điều Hòa (Steady Pulse)", "Steady Pulse", "minor", "+12% health regeneration."),
                ],
            },
            {
                "id": "thue_khoa", "name": "Thuế Khóa", "gloss": "Mutual Toll",
                "small_name": "Thuế Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Thuế Đều (Equal Tax)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Khấu Trừ (Balanced Ledger)", [("ward_efficiency_pct", [], 2.0), ("defense_pct", [], 1.5)]),
                    ("Hoàn Lại (Pact Rebate)", [("health_regen_pct", [], 2.0)]),
                ],
                "major": eff("Song Phương Nạp Thuế (Mutual Qi Toll)", "Mutual Qi Toll", "major",
                             "Every 4 s, burn 2% of both combatants' linh lực; you immediately refund 3% of your max linh lực."),
                "minors": [
                    eff("Lưu Thông Đều (Steady Flow)", "Steady Flow", "minor", "+12% linh lực regeneration."),
                    eff("Thủ Thuế (Toll Keeper)", "Toll Keeper", "minor", "Reduce art linh lực cost by 8%."),
                ],
            },
            {
                "id": "cong_chung", "name": "Công Chứng", "gloss": "Witnessed Seal",
                "small_name": "Chứng Khí", "small": [("dao_tam", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Lời Thề Không Đổi (Unbroken Oath)", [("dao_tam", [], 2.5)]),
                    ("Bất Xâm Phạm (Inviolable)", [("status_resist_pct", [], 2.5)]),
                    ("Tín Nghĩa (Trusted Word)", [("resist_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Khế Ước Minh Chứng (Witnessed Covenant)", "Witnessed Covenant", "major",
                             "Gain +10% damage dampening and +10% all resistances while you have a ward shield."),
                "minors": [
                    eff("Tín Nhiệm Tông Môn (Sect Trust)", "Sect Trust", "minor", "Gain +10% mission income and sect favor from completed contracts."),
                    eff("Tâm Vững Như Khế (Oath-Bound Heart)", "Oath-Bound Heart", "minor", "+2 Dao Heart."),
                ],
            },
        ],
        "capstones": [
            cap("binh_dang", "Song Phương Thiết Khế (Immutable Dual Covenant)", "Immutable Dual Covenant", "keystone",
                "Gain +30% accuracy and +15% damage dampening; your hits cannot be evaded by normal evade.",
                "You cannot evade enemy attacks (evade set to 0)"),
            cap("boi_uoc", "Bội Ước Thiên Phạt (Breach-of-Pact Retribution)", "Breach-of-Pact Retribution", "keystone",
                "Whenever the foe fires an art or gains a buff, burn 4% of their linh lực and deal 20% return damage (once per 2 s).",
                "Your own critical strike chance is reduced by 10%"),
            cap("thu_khe", "Thủ Khế Hoàn Nguyên (Ironclad Compliance Ledger)", "Ironclad Compliance Ledger", "keystone",
                "Every 4 s, gain a 5% max-health ward shield and heal 3% max health.",
                "Your basic attack speed is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 181. Lực Đạo — Way of Absolute Force (rules)
    # ------------------------------------------------------------------
    {
        "id": "luc",
        "name": "Lực Đạo",
        "title": "Nhất Lực Phá Vạn Pháp",
        "gloss": "Way of Absolute Force",
        "summary": "Raw overwhelming physical shockwaves that crush finesse shields and blocks without tricks.",
        "category": "rules",
        "accent": "#E65100",
        "req": {},
        "silhouette": "sil_luc",
        "road_name": "Bá Lực Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Lực (First Glimpse of Absolute Force)",
        "theme_stats": [
            "attack_pct", "khi_huyet_pct", "pierce_pct", "basic_speed_pct",
            "defense_pct", "body_shield_pct", "crit_damage_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "cuong_luc", "name": "Cường Lực", "gloss": "Brute Impact",
                "small_name": "Cường Khí", "small": [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Cân Lực Ngàn Cân (Thousand-Catty Might)", [("attack_pct", [], 2.5)]),
                    ("Gân Cốt Sắt (Iron Sinew)", [("khi_huyet_pct", [], 2.5)]),
                    ("Đánh Thẳng (Straight Blow)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Đại Lực Trầm Kình (Heavy Straight Impact)", "Heavy Straight Impact", "major",
                             "Your basic hits deal +18% more damage and gain +12% basic coefficient."),
                "minors": [
                    eff("Tay Nặng (Heavy Fist)", "Heavy Fist", "minor", "+10% attack."),
                    eff("Thân Cương (Iron Frame)", "Iron Frame", "minor", "+8% max health."),
                ],
            },
            {
                "id": "pha_xao", "name": "Phá Xảo", "gloss": "Crush All Tricks",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Xé Thuẫn (Tear the Guard)", [("pierce_pct", [], 2.5)]),
                    ("Không Ngại Né (Undeterred)", [("accuracy_pct", [], 2.5)]),
                    ("Đập Tan Xảo Thuật (Smash Trickery)", [("pierce_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Lực Phá Xảo Thuật (Force Crushes Finesse)", "Force Crushes Finesse", "major",
                             "Your hits gain +25% ward bypass and reduce the foe's block effectiveness."),
                "minors": [
                    eff("Đập Vỡ Khiên (Shield Breaker)", "Shield Breaker", "minor", "+12% pierce."),
                    eff("Đánh Không Chệch (Sure Blow)", "Sure Blow", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "chan_kinh", "name": "Chấn Kình", "gloss": "Shockwave Cleave",
                "small_name": "Chấn Khí", "small": [("basic_speed_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Kình Khí Trùng Điệp (Layered Shock)", [("attack_pct", [], 2.0), ("basic_speed_pct", [], 1.5)]),
                    ("Chấn Vang (Resonant Slam)", [("crit_damage_pct", [], 3.0)]),
                    ("Liên Chấn (Chain Impact)", [("basic_speed_pct", [], 2.0)]),
                ],
                "major": eff("Chấn Kình Phá Không (Air-Splitting Shockwave)", "Air-Splitting Shockwave", "major",
                             "Every 4 hits you land, unleash a raw shockwave hit (c_trig 0.55) that applies 1 Sundered stack for 4 s."),
                "minors": [
                    eff("Vung Nhanh (Swift Swing)", "Swift Swing", "minor", "+8% basic speed."),
                    eff("Nện Mạnh (Crushing Follow)", "Crushing Follow", "minor", "+15% critical damage."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unyielding Frame",
                "small_name": "Cương Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Cột Đá (Stone Pillar)", [("defense_pct", [], 2.5)]),
                    ("Hộ Thể Cứng (Hard Body Ward)", [("body_shield_pct", [], 2.5)]),
                    ("Đứng Vững (Unmoved Stance)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Bất Động Kim Cương Lực (Unmoved Titan Stance)", "Unmoved Titan Stance", "major",
                             "You cannot be pushed back (unmoved); gain +10% damage dampening and +12% body shield."),
                "minors": [
                    eff("Da Đồng (Bronze Skin)", "Bronze Skin", "minor", "+10% body shield."),
                    eff("Chịu Đòn (Tough Frame)", "Tough Frame", "minor", "+10% defense."),
                ],
            },
            {
                "id": "nhat_luc", "name": "Nhất Lực", "gloss": "One Force Breaks All",
                "small_name": "Bá Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Nhất Quyền Định Âm Dương (One Blow Decides)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Giáp Cứng (Through Heavy Plate)", [("pierce_pct", [], 2.5)]),
                    ("Thuần Lực (Pure Might)", [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Thuần Lực Bất Hồi (Pure Force Unchecked)", "Pure Force Unchecked", "major",
                             "Your hits ignore 20% of enemy damage dampening and deal +15% damage against shielded foes."),
                "minors": [
                    eff("Sức Vóc Trời Phú (Natural Might)", "Natural Might", "minor", "+10% attack."),
                    eff("Rèn Thể (Body Tempering)", "Body Tempering", "minor", "Gain +10% breakthrough and body-tempering efficiency."),
                ],
            },
        ],
        "capstones": [
            cap("pha_xao", "Nhất Lực Phá Vạn Pháp (Absolute Force Breaks All Tricks)", "Absolute Force Breaks All Tricks", "keystone",
                "Your hits ignore enemy block, ignore enemy damage dampening, and gain +30% ward bypass.",
                "Your evade chance is reduced by 15%"),
            cap("chan_kinh", "Khai Sơn Chấn Nhạc (Earth-Splitting Shockwave)", "Earth-Splitting Shockwave", "keystone",
                "Every 3rd hit triggers a heavy shockwave (c_trig 0.75) that deals +25% more damage against shielded foes.",
                "Your art casting speed is reduced by 15%"),
            cap("nhat_luc", "Bất Khả Cản Phá (Unstoppable Titan Frame)", "Unstoppable Titan Frame", "keystone",
                "Gain +25% attack, +15% max health, and immunity to movement-delaying slows.",
                "Your critical chance is capped at 25%"),
        ],
    },

    # ------------------------------------------------------------------
    # 182. Mặc Diệt Đạo — Way of Quiet Obliteration (rules)
    # ------------------------------------------------------------------
    {
        "id": "mac_diet",
        "name": "Mặc Diệt Đạo",
        "title": "Vô Thanh Tịch Diệt",
        "gloss": "Way of Quiet Obliteration",
        "summary": "Xianxia primordial erasure silently dissolving enemy wards, timers, and buffs into nothingness.",
        "category": "rules",
        "accent": "#455A64",
        "req": {},
        "silhouette": "sil_mac_diet",
        "road_name": "Tịch Diệt Lộ",
        "road_spec": [("resist_pen_pct", [], 2.0)],
        "start_name": "Ngộ Diệt (First Glimpse of Quiet Obliteration)",
        "theme_stats": [
            "resist_pen_pct", "pierce_pct", "status_duration_pct", "timer_resist_pct",
            "soul_res_pct", "stealth", "evade_pct", "x_soul",
        ],
        "facets": [
            {
                "id": "tieu_tan", "name": "Tiêu Tán", "gloss": "Silent Erasure",
                "small_name": "Tán Khí", "small": [("resist_pen_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Xóa Dấu (Erase the Trace)", [("resist_pen_pct", [], 2.5)]),
                    ("Rã Tráo (Dissolve the Ward)", [("pierce_pct", [], 2.5)]),
                    ("Không Lưu Vết (Traceless)", [("resist_pen_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Mặc Diệt Chi Thủ (Hand of Silent Erasure)", "Hand of Silent Erasure", "major",
                             "Every 4 hits, strip 1 buff from the foe and apply 1 Leaking Ward stack for 4 s."),
                "minors": [
                    eff("Rò Rỉ (Ward Leak)", "Ward Leak", "minor", "+10% ward bypass."),
                    eff("Xuyên Vô Thanh (Silent Penetration)", "Silent Penetration", "minor", "+10% resist penetration."),
                ],
            },
            {
                "id": "hu_vo", "name": "Hư Vô", "gloss": "Return to Nothing",
                "small_name": "Hư Khí", "small": [("status_duration_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Khô Héo (Quiet Wither)", [("status_duration_pct", [], 2.5)]),
                    ("Mòn Dần (Slow Erosion)", [("x_soul", [], 2.5)]),
                    ("Hư Hóa (Fade to Void)", [("resist_pen_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Vật Quy Hư (All Forms Fade)", "All Forms Fade", "major",
                             "Your hits apply 1 Eroded stack for 4 s (once per 2 s); foes with Eroded take +12% more damage."),
                "minors": [
                    eff("Kéo Dài Hư (Lingering Void)", "Lingering Void", "minor", "+12% status duration."),
                    eff("Mài Mòn (Steady Decay)", "Steady Decay", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "vo_thanh", "name": "Vô Thanh", "gloss": "Soundless Shadow",
                "small_name": "Âm Khí", "small": [("stealth", [], 2.0), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Bước Không Tiếng (Soundless Step)", [("stealth", [], 3.0)]),
                    ("Né Trong Bóng (Slip the Edge)", [("evade_pct", [], 2.5)]),
                    ("Tàng Hình (Veiled Presence)", [("stealth", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Vô Thanh Ảnh Tán (Soundless Veil)", "Soundless Veil", "major",
                             "At fight start and every 10 s, become Veiled for 3 s and gain +10% evade."),
                "minors": [
                    eff("Ẩn Tích (Hidden Trace)", "Hidden Trace", "minor", "+10 stealth."),
                    eff("Lách Đòn (Quiet Dodge)", "Quiet Dodge", "minor", "+5% evade."),
                ],
            },
            {
                "id": "diet_thoi", "name": "Diệt Thời", "gloss": "Erase Timers",
                "small_name": "Diệt Khí", "small": [("timer_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Ngắt Nhịp (Cut the Pulse)", [("timer_resist_pct", [], 2.5)]),
                    ("Tĩnh Hồn (Still Soul)", [("soul_res_pct", [], 2.5)]),
                    ("Tước Thời (Clip the Clock)", [("timer_resist_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Diệt Thời Tịch Tĩnh (Erase the Clock)", "Erase the Clock", "major",
                             "Gain +20% timer resistance; every 6 s, clip 1 s from enemy buff durations (once per 6 s)."),
                "minors": [
                    eff("Kháng Thời (Time-Immune)", "Time-Immune", "minor", "+10% timer resistance."),
                    eff("Hồn Tĩnh (Quiet Soul)", "Quiet Soul", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "ban_nguyen", "name": "Bản Nguyên", "gloss": "Primordial Void",
                "small_name": "Nguyên Khí", "small": [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Chạm Bản Nguyên (Touch the Origin)", [("x_soul", [], 2.5)]),
                    ("Bất Nhiễm (Untouched)", [("soul_res_pct", [], 2.5)]),
                    ("Quy Tịch (Return to Stillness)", [("x_soul", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Bản Nguyên Tịch Diệt (Primordial Stillness)", "Primordial Stillness", "major",
                             "Gain +15% soul damage bonus and +12% resist penetration while Veiled or when the foe has 0 wards."),
                "minors": [
                    eff("Thấu Nguyên (Origin Sight)", "Origin Sight", "minor", "+10% soul damage bonus."),
                    eff("Tâm Không Vết (Traceless Mind)", "Traceless Mind", "minor", "Reduce post-fight heart demon buildup by 15%."),
                ],
            },
        ],
        "capstones": [
            cap("tieu_tan", "Mặc Diệt Vạn Tượng (Quiet Obliteration of All Forms)", "Quiet Obliteration of All Forms", "keystone",
                "Your hits sweep enemy wards (+35% ward bypass) and strip 1 buff every 3rd hit (once per 2.5 s).",
                "Your own maximum ward shield is reduced by 25%"),
            cap("diet_thoi", "Vô Thời Tịch Diệt (Timeless Void Erasure)", "Timeless Void Erasure", "keystone",
                "You are immune to enemy time-slow effects (+40% timer resistance) and enemy buffs expire 25% faster.",
                "Your own buff stacks expire 20% faster"),
            cap("ban_nguyen", "Quy Tịch Bản Nguyên (Primordial Nothingness)", "Primordial Nothingness", "keystone",
                "Against foes with no ward shield and no elemental buffs, deal +28% more damage.",
                "You deal 12% less direct physical damage"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ----------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("chinh", "Broad-Daylight Judgment"), ("ta_heterodox", "Forbidden Blood-Covenant")),
    (("tham", "Bottomless Siphon"), ("xa_renounce", "Great Renunciation Burst")),
    (("cam_che", "Heavenly Seal of Ten Prohibitions"), ("luc", "Absolute Force Breaks All Tricks")),
    (("khe_pact", "Immutable Dual Covenant"), ("mac_diet", "Quiet Obliteration of All Forms")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("chinh", "Broad-Daylight Judgment"): ([], ["stealth"]),
    ("xa_renounce", "Great Renunciation Burst"): (["ward"], []),
    ("khe_pact", "Immutable Dual Covenant"): ([], ["evade"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 175. chinh ===
    "Daylight Disperses Guile": _dao_eff(
        "chinh",
        "Your hits strip 1 Dark buff stack from the foe (once per 2 s) and deal +15% damage against veiled or fogged foes.",
        [
            {"id": "eff:Daylight Disperses Guile strip", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"strip": {"target": "foe", "kind": "buff", "elem": "dark", "n": 1}}]},
            {"id": "eff:Daylight Disperses Guile dmg", "on": "always",
             "if": [{"read": "foe.status.veiled", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
    ),
    "True Sight": _dao_eff(
        "chinh",
        "+12% accuracy.",
        [{"id": "eff:True Sight", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Open Conduct": _world_eff(
        "chinh",
        "Gain +10% sect reputation from missions and upright deeds.",
        "sects",
    ),
    "Vast Upright Aura": _dao_eff(
        "chinh",
        "Every 6 s, cleanse 1 debuff and gain +10% all resistances for 4 s.",
        [{"id": "eff:Vast Upright Aura", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"mod": {"resist": 10, "for": 4}}]}],
    ),
    "Ward Off Malice": _dao_eff(
        "chinh",
        "+8% all resistances.",
        [{"id": "eff:Ward Off Malice", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Steadfast Guard": _dao_eff(
        "chinh",
        "+10 block rating.",
        [{"id": "eff:Steadfast Guard", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Unwavering Center": _dao_eff(
        "chinh",
        "When your hit is evaded, gain +18% accuracy and +12% damage for 4 s.",
        [{"id": "eff:Unwavering Center", "on": "was_evaded",
          "do": [{"mod": {"acc": 18, "dmg_more": 12, "for": 4}}]}],
    ),
    "Grounded Stance": _dao_eff(
        "chinh",
        "+8% attack.",
        [{"id": "eff:Grounded Stance", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Steady Hand": _dao_eff(
        "chinh",
        "+10% status resistance.",
        [{"id": "eff:Steady Hand", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Clear Heart Sees True": _dao_eff(
        "chinh",
        "When a debuff is applied to you, gain +15% soul resistance and +12% status resistance for 4 s (once per 4 s).",
        [{"id": "eff:Clear Heart Sees True", "on": "status_applied", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"soul_res": 15, "status_resist": 12, "for": 4}}]}],
    ),
    "Quiet Heart": _world_eff(
        "chinh",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Guard the Soul": _dao_eff(
        "chinh",
        "+10% soul resistance.",
        [{"id": "eff:Guard the Soul", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Awe-Inspiring Orthodoxy": _dao_eff(
        "chinh",
        "While above 50% health, your hits apply 1 Exposed stack for 3 s (once per 2 s) and deal +10% damage.",
        [
            {"id": "eff:Awe-Inspiring Orthodoxy exp", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Awe-Inspiring Orthodoxy dmg", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"dmg_more": 10}}]},
        ],
    ),
    "Upright Pressure": _dao_eff(
        "chinh",
        "+10% pierce.",
        [{"id": "eff:Upright Pressure", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Solar Vitality": _dao_eff(
        "chinh",
        "+10% healing received while above 50% health.",
        [{"id": "eff:Solar Vitality", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Broad-Daylight Judgment": _dao_eff(
        "chinh",
        "Your hits ignore enemy evasion bonuses from Veil or Fog and deal +22% damage against foes with Dark buffs.",
        [
            {"id": "eff:Broad-Daylight Judgment acc", "on": "always", "do": [{"mod": {"acc": 25}}]},
            {"id": "eff:Broad-Daylight Judgment dmg", "on": "always",
             "if": [{"read": "foe.buff.dark", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 22}}]},
        ],
    ),
    "Unbending Upright Pillar": _dao_eff(
        "chinh",
        "Every 4 s in combat, cleanse 1 debuff and gain a 6% max-health ward shield for 4 s.",
        [{"id": "eff:Unbending Upright Pillar", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"shield": {"target": "own", "hp_share": 0.06, "dur": 4}}]}],
    ),
    "Righteous Sun Disperses Shadow": _dao_eff(
        "chinh",
        "Foes taking your hits have their status resistance reduced by 20% and lose 1 Dark buff stack every 3 s.",
        [{"id": "eff:Righteous Sun Disperses Shadow", "on": "hit_landed", "limit": {"cooldown": 3.0},
          "do": [{"strip": {"target": "foe", "kind": "buff", "elem": "dark", "n": 1}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),

    # === 176. ta_heterodox ===
    "Blood-Sacrifice Surge": _dao_eff(
        "ta_heterodox",
        "When you fire an art, sacrifice 3% current health to deal +22% damage for 3 s.",
        [{"id": "eff:Blood-Sacrifice Surge", "on": "art_fired",
          "do": [{"burn_life": {"target": "own", "hp_share": 0.03}},
                 {"mod": {"dmg_more": 22, "for": 3}}]}],
    ),
    "Boiling Blood": _dao_eff(
        "ta_heterodox",
        "+10% attack while below 75% health.",
        [{"id": "eff:Boiling Blood", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.75}],
          "do": [{"mod": {"L1": 10}}]}],
    ),
    "Thick Veins": _dao_eff(
        "ta_heterodox",
        "+8% max health.",
        [{"id": "eff:Thick Veins", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Bone-Eating Hex": _dao_eff(
        "ta_heterodox",
        "Your hits apply 1 Withering stack for 4 s (once per 2 s); your curses are 20% more potent.",
        [
            {"id": "eff:Bone-Eating Hex hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Bone-Eating Hex pot", "on": "always", "do": [{"mod": {"curse_effect": 20}}]},
        ],
    ),
    "Lingering Hex": _dao_eff(
        "ta_heterodox",
        "+12% status duration.",
        [{"id": "eff:Lingering Hex", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Pierce Resistance": _dao_eff(
        "ta_heterodox",
        "+10% resist penetration.",
        [{"id": "eff:Pierce Resistance", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Execute the Wounded": _dao_eff(
        "ta_heterodox",
        "Deal +24% damage and gain +12% crit chance against foes below 40% health.",
        [{"id": "eff:Execute the Wounded", "on": "always",
          "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.4}],
          "do": [{"mod": {"dmg_more": 24, "crit": 12}}]}],
    ),
    "Cruel Strike": _dao_eff(
        "ta_heterodox",
        "+15% critical damage.",
        [{"id": "eff:Cruel Strike", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Crooked Edge": _dao_eff(
        "ta_heterodox",
        "+6% crit chance.",
        [{"id": "eff:Crooked Edge", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Crimson Leech": _dao_eff(
        "ta_heterodox",
        "Your crits leech 4% of damage dealt as health (once per 1 s).",
        [{"id": "eff:Crimson Leech", "on": "always", "do": [{"mod": {"leech_hp": 4}}]}],
    ),
    "Blood Sip": _dao_eff(
        "ta_heterodox",
        "+4% health leech on hits.",
        [{"id": "eff:Blood Sip", "on": "always", "do": [{"mod": {"leech_hp": 4}}]}],
    ),
    "Shadow Fuel": _world_eff(
        "ta_heterodox",
        "Heart demon builds 20% faster after fights, but grants +8% attack in combat.",
        "tam_ma",
    ),
    "Nine Deaths, One Breath": _dao_eff(
        "ta_heterodox",
        "While below 35% health, gain +20% attack and +15% basic speed.",
        [{"id": "eff:Nine Deaths, One Breath", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.35}],
          "do": [{"mod": {"L1": 20, "basic_speed": 15}}]}],
    ),
    "Reckless Rush": _dao_eff(
        "ta_heterodox",
        "+12% damage while below 50% health.",
        [{"id": "eff:Reckless Rush", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Sinister Resilience": _dao_eff(
        "ta_heterodox",
        "+10% healing power.",
        [{"id": "eff:Sinister Resilience", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Forbidden Blood-Covenant": _dao_eff(
        "ta_heterodox",
        "Your arts cost 4% current health instead of 30% of their linh lực cost, and grant +25% damage for 3 s on cast.",
        [
            {"id": "eff:Forbidden Blood-Covenant mod", "on": "always",
             "do": [{"mod": {"cost_red": 0.30, "hregen": -50}}]},
            {"id": "eff:Forbidden Blood-Covenant cast", "on": "art_fired",
             "do": [{"burn_life": {"target": "own", "hp_share": 0.04}},
                    {"mod": {"dmg_more": 25, "for": 3}}]},
        ],
    ),
    "Ten-Thousand-Curse Marrow": _dao_eff(
        "ta_heterodox",
        "Every 3rd hit applies 1 Corpse Rot stack for 5 s, and foes with 3+ debuff types take +20% more damage from you.",
        [
            {"id": "eff:Ten-Thousand-Curse Marrow cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "ta_heterodox_curse_cnt", "add": 1}}]},
            {"id": "eff:Ten-Thousand-Curse Marrow rot", "on": "hit_landed",
             "if": [{"read": "own.counter.ta_heterodox_curse_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "ta_heterodox_curse_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "corpse_rot", "stacks": 1, "dur": 5}}]},
            {"id": "eff:Ten-Thousand-Curse Marrow res", "on": "always",
             "do": [{"mod": {"resist": -12, "dmg_more": 15}}]},
        ],
        counters=[{"id": "ta_heterodox_curse_cnt", "cap": 3}],
    ),
    "Merciless Heterodox Severance": _dao_eff(
        "ta_heterodox",
        "Once per fight, refuse going down, heal 15% max health, and gain +30% damage for 5 s.",
        [{"id": "eff:Merciless Heterodox Severance", "on": "down", "limit": {"once_per_fight": True},
          "do": [{"refuse_down": {"heal_share": 0.15}},
                 {"mod": {"dmg_more": 30, "for": 5}}]}],
    ),

    # === 177. tham ===
    "Siphon Star Qi": _dao_eff(
        "tham",
        "Your hits burn 3% of the foe's linh lực and restore 2% of your max linh lực (once per 2 s).",
        [{"id": "eff:Siphon Star Qi", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"burn_qi": {"target": "foe", "qi_share": 0.03}},
                 {"gain_qi": {"target": "own", "qi_share": 0.02}}]}],
    ),
    "Deep Coffer": _dao_eff(
        "tham",
        "+10% max linh lực.",
        [{"id": "eff:Deep Coffer", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Swift Qi Siphon": _dao_eff(
        "tham",
        "+5% linh lực leech on hits.",
        [{"id": "eff:Swift Qi Siphon", "on": "always", "do": [{"mod": {"leech_qi": 5}}]}],
    ),
    "Plunder the Ward": _dao_eff(
        "tham",
        "Every 4 hits, strip 1 elemental buff from the foe and gain a 4% max-health ward shield for 4 s.",
        [
            {"id": "eff:Plunder the Ward cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tham_plunder_cnt", "add": 1}}]},
            {"id": "eff:Plunder the Ward proc", "on": "hit_landed",
             "if": [{"read": "own.counter.tham_plunder_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tham_plunder_cnt", "set": 0}},
                    {"strip": {"target": "foe", "kind": "buff", "n": 1}},
                    {"shield": {"target": "own", "hp_share": 0.04, "dur": 4}}]},
        ],
        counters=[{"id": "tham_plunder_cnt", "cap": 4}],
    ),
    "Tear the Shield": _dao_eff(
        "tham",
        "+12% ward bypass.",
        [{"id": "eff:Tear the Shield", "on": "always", "do": [{"mod": {"bypass": 12}}]}],
    ),
    "Tight Grip": _dao_eff(
        "tham",
        "+10% ward efficiency.",
        [{"id": "eff:Tight Grip", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Full Coffer Might": _dao_eff(
        "tham",
        "While above 70% linh lực, gain +18% attack and +10% resist penetration.",
        [{"id": "eff:Full Coffer Might", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.7}],
          "do": [{"mod": {"L1": 18, "pen": 10}}]}],
    ),
    "Miserly Cast": _dao_eff(
        "tham",
        "Reduce art linh lực cost by 8%.",
        [{"id": "eff:Miserly Cast", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Stashed Reserve": _dao_eff(
        "tham",
        "+10% linh lực gained on crit.",
        [{"id": "eff:Stashed Reserve", "on": "always", "do": [{"mod": {"qi_on_crit": 10}}]}],
    ),
    "Insatiable Appetite": _dao_eff(
        "tham",
        "When you kill or wound a foe, restore 8% max health and 10% max linh lực.",
        [{"id": "eff:Insatiable Appetite", "on": "kill",
          "do": [{"heal": {"target": "own", "hp_share": 0.08}},
                 {"gain_qi": {"target": "own", "qi_share": 0.10}}]}],
    ),
    "Greed's Dividend": _world_eff(
        "tham",
        "+15% mission and loot income.",
        "economy",
    ),
    "Scent of Fortune": _world_eff(
        "tham",
        "+10% serendipity.",
        "loot",
    ),
    "Overflowing Vault": _dao_eff(
        "tham",
        "Whenever you gain linh lực while at or above 90% linh lực, gain a 3% max-health ward shield for 3 s (once per 2.5 s).",
        [{"id": "eff:Overflowing Vault", "on": "pulse", "limit": {"cooldown": 2.5},
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.9}],
          "do": [{"shield": {"target": "own", "hp_share": 0.03, "dur": 3}}]}],
    ),
    "Greedy Penetration": _dao_eff(
        "tham",
        "+8% resist penetration.",
        [{"id": "eff:Greedy Penetration", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "No Bottom": _dao_eff(
        "tham",
        "+10% pierce.",
        [{"id": "eff:No Bottom", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Bottomless Siphon": _dao_eff(
        "tham",
        "Your hits burn 5% of the foe's linh lực and leech 8% linh lực; against foes below 20% linh lực, deal +25% damage.",
        [
            {"id": "eff:Bottomless Siphon burn", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "do": [{"burn_qi": {"target": "foe", "qi_share": 0.05}}]},
            {"id": "eff:Bottomless Siphon mod", "on": "always",
             "do": [{"mod": {"leech_qi": 8, "cost_red": -0.15}}]},
            {"id": "eff:Bottomless Siphon low", "on": "always",
             "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.2}],
             "do": [{"mod": {"dmg_more": 25}}]},
        ],
    ),
    "Seize Every Ward and Blessing": _dao_eff(
        "tham",
        "Every 3rd hit strips 1 buff from the foe; each successful strip grants you 1 random elemental buff stack (once per 2 s).",
        [
            {"id": "eff:Seize Every Ward cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tham_seize_cnt", "add": 1}}]},
            {"id": "eff:Seize Every Ward proc", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.counter.tham_seize_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tham_seize_cnt", "set": 0}},
                    {"strip": {"target": "foe", "kind": "buff", "n": 1}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "metal", "n": 1}}]},
        ],
        counters=[{"id": "tham_seize_cnt", "cap": 3}],
    ),
    "Golden Coffer Overflow": _dao_eff(
        "tham",
        "Gain +1% damage for every 4% of your current linh lực share (up to +25% at full linh lực).",
        [
            {"id": "eff:Golden Coffer Overflow high", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.8}],
             "do": [{"mod": {"dmg_more": 22}}]},
            {"id": "eff:Golden Coffer Overflow low", "on": "always",
             "if": [{"read": "own.qi_share", "op": "<", "value": 0.3}],
             "do": [{"mod": {"dmg_more": -15}}]},
        ],
    ),

    # === 178. xa_renounce ===
    "Release the Ward": _dao_eff(
        "xa_renounce",
        "When you fire an art while shielded, consume your ward shield to deal a bonus shockwave hit (c_trig 0.55, once per 3 s).",
        [{"id": "eff:Release the Ward", "on": "art_fired", "limit": {"cooldown": 3.0},
          "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
          "do": [{"release_ward": {"target": "own"}},
                 {"free_hit": {"c_trig": 0.55, "tags": ["force"]}}]}],
    ),
    "Sharp Shell": _dao_eff(
        "xa_renounce",
        "+10% ward efficiency.",
        [{"id": "eff:Sharp Shell", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Stored Force": _dao_eff(
        "xa_renounce",
        "+12% critical damage.",
        [{"id": "eff:Stored Force", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Shed to Cleanse": _dao_eff(
        "xa_renounce",
        "When your shield breaks, immediately cleanse 1 debuff and gain +18% damage for 4 s.",
        [{"id": "eff:Shed to Cleanse", "on": "shield_broken",
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"mod": {"dmg_more": 18, "for": 4}}]}],
    ),
    "Unburdened Heart": _world_eff(
        "xa_renounce",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Pure Dao Heart": _world_eff(
        "xa_renounce",
        "+2 Dao Heart.",
        "cultivation",
    ),
    "Empty-Handed Speed": _dao_eff(
        "xa_renounce",
        "While you have no ward shield, gain +16% art speed and +14% attack.",
        [{"id": "eff:Empty-Handed Speed", "on": "always",
          "if": [{"read": "own.ward_share", "op": "<=", "value": 0}],
          "do": [{"mod": {"art_speed": 16, "L1": 14}}]}],
    ),
    "Unencumbered": _dao_eff(
        "xa_renounce",
        "+8% art speed.",
        [{"id": "eff:Unencumbered", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Break Barriers": _dao_eff(
        "xa_renounce",
        "+10% pierce.",
        [{"id": "eff:Break Barriers", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Burn Buffs for Force": _dao_eff(
        "xa_renounce",
        "Every 3 arts you fire, consume 1 of your elemental buff stacks to deal +28% damage on that art.",
        [
            {"id": "eff:Burn Buffs for Force cnt", "on": "art_fired",
             "do": [{"counter": {"id": "xa_renounce_art_cnt", "add": 1}}]},
            {"id": "eff:Burn Buffs for Force burst", "on": "art_fired",
             "if": [{"read": "own.counter.xa_renounce_art_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "xa_renounce_art_cnt", "set": 0}},
                    {"consume": {"side": "own", "kind": "buff", "el": "fire", "n": 1}},
                    {"mod": {"dmg_more": 28, "for": 1}}]},
        ],
        counters=[{"id": "xa_renounce_art_cnt", "cap": 3}],
    ),
    "Open-Handed": _dao_eff(
        "xa_renounce",
        "+10% attack.",
        [{"id": "eff:Open-Handed", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Light Body Ward": _dao_eff(
        "xa_renounce",
        "+8% body shield.",
        [{"id": "eff:Light Body Ward", "on": "always", "do": [{"mod": {"L4": 8}}]}],
    ),
    "Renewal After Release": _dao_eff(
        "xa_renounce",
        "When your shield breaks, heal 5% max health (once per 5 s).",
        [{"id": "eff:Renewal After Release", "on": "shield_broken", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"target": "own", "hp_share": 0.05}}]}],
    ),
    "Unclenched": _dao_eff(
        "xa_renounce",
        "+10% status resistance.",
        [{"id": "eff:Unclenched", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Detached Seclusion": _world_eff(
        "xa_renounce",
        "Gain +5% breakthrough success chance after shedding heart demon.",
        "breakthrough",
    ),
    "Great Renunciation Burst": _dao_eff(
        "xa_renounce",
        "Every 8 s, gain a 10% max-health ward shield; when you fire an art, release the ward to deal a heavy burst hit (c_trig 0.85, once per 5 s).",
        [
            {"id": "eff:Great Renunciation Burst ward", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"shield": {"target": "own", "hp_share": 0.10, "dur": 5}}]},
            {"id": "eff:Great Renunciation Burst hit", "on": "art_fired", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
             "do": [{"release_ward": {"target": "own"}},
                    {"free_hit": {"c_trig": 0.85, "tags": ["force"]}}]},
        ],
    ),
    "Shatter the Vessel, Keep the Edge": _dao_eff(
        "xa_renounce",
        "Whenever you cleanse a debuff or lose a shield, gain +30% critical damage and +15% pierce for 5 s.",
        [
            {"id": "eff:Shatter Vessel cln", "on": "cleansed",
             "do": [{"mod": {"crit_mult": 30, "pierce": 15, "for": 5}}]},
            {"id": "eff:Shatter Vessel brk", "on": "shield_broken",
             "do": [{"mod": {"crit_mult": 30, "pierce": 15, "for": 5}}]},
            {"id": "eff:Shatter Vessel cap", "on": "always",
             "do": [{"mod": {"ward_pct": -20}}]},
        ],
    ),
    "Empty-Handed Enlightenment": _dao_eff(
        "xa_renounce",
        "While you have 0 ward shield and 0 elemental buff stacks, deal +28% more damage and gain +20% art speed.",
        [{"id": "eff:Empty-Handed Enlightenment", "on": "always",
          "if": [{"read": "own.ward_share", "op": "<=", "value": 0}],
          "do": [{"mod": {"dmg_more": 28, "art_speed": 20}}]}],
    ),

    # === 179. cam_che ===
    "Heavenly Silence Seal": _dao_eff(
        "cam_che",
        "When you fire an art, apply Silence to the foe for 1.5 s (once per 6 s).",
        [{"id": "eff:Heavenly Silence Seal", "on": "art_fired", "limit": {"cooldown": 6.0},
          "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}}]}],
    ),
    "Prohibition Glyph": _dao_eff(
        "cam_che",
        "+12% status duration.",
        [{"id": "eff:Prohibition Glyph", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Locking Sigil": _dao_eff(
        "cam_che",
        "+10% accuracy.",
        [{"id": "eff:Locking Sigil", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Seal Meridian and Flow": _dao_eff(
        "cam_che",
        "Every 4 hits apply Sealed Meridian for 2 s and Stagnation for 3 s (once per 5 s).",
        [
            {"id": "eff:Seal Meridian cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "cam_che_seal_cnt", "add": 1}}]},
            {"id": "eff:Seal Meridian proc", "on": "hit_landed", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.counter.cam_che_seal_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "cam_che_seal_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2}},
                    {"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}}]},
        ],
        counters=[{"id": "cam_che_seal_cnt", "cap": 4}],
    ),
    "Choke the Vein": _dao_eff(
        "cam_che",
        "+10% resist penetration.",
        [{"id": "eff:Choke the Vein", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Focus Sense": _dao_eff(
        "cam_che",
        "+8% spirit sense.",
        [{"id": "eff:Focus Sense", "on": "always", "do": [{"mod": {"L5": 8}}]}],
    ),
    "Bind the Shadow": _dao_eff(
        "cam_che",
        "Your hits apply Bound for 2.5 s (once per 4 s) and reduce the foe's evade by 12%.",
        [{"id": "eff:Bind the Shadow", "on": "hit_landed", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "bound", "stacks": 1, "dur": 2.5}},
                 {"mod": {"acc": 12, "for": 3}}]}],
    ),
    "Hold Fast": _dao_eff(
        "cam_che",
        "+10% lock.",
        [{"id": "eff:Hold Fast", "on": "always", "do": [{"mod": {"lock": 10}}]}],
    ),
    "Anchored": _dao_eff(
        "cam_che",
        "+10% defense.",
        [{"id": "eff:Anchored", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Counter-Suppression": _dao_eff(
        "cam_che",
        "When the foe fires an art, slow their art speed by 15% for 3 s (once per 4 s).",
        [{"id": "eff:Counter-Suppression", "on": "foe_art_fired", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "dur": 3}}]}],
    ),
    "Seal Resistance": _dao_eff(
        "cam_che",
        "+10% timer resistance.",
        [{"id": "eff:Seal Resistance", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Restriction Array": _world_eff(
        "cam_che",
        "+10% formation power.",
        "formation_prep",
    ),
    "Stacking Law-Script": _dao_eff(
        "cam_che",
        "Each hit against a silenced, bound, or meridian-sealed foe deals +16% damage.",
        [{"id": "eff:Stacking Law-Script", "on": "always",
          "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
          "do": [{"mod": {"dmg_more": 16}}]}],
    ),
    "Fleet Sigil": _dao_eff(
        "cam_che",
        "+10% status application chance.",
        [{"id": "eff:Fleet Sigil", "on": "always", "do": [{"mod": {"status_chance": 10}}]}],
    ),
    "Formation Etching": _world_eff(
        "cam_che",
        "+10% formation power in world arrays.",
        "formation_craft",
    ),
    "Heavenly Seal of Ten Prohibitions": _dao_eff(
        "cam_che",
        "Every 6 s, apply Silence (1.5 s) and Sealed Meridian (2 s) to the foe simultaneously.",
        [
            {"id": "eff:Heavenly Seal Ten Prohibitions proc", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}},
                    {"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Heavenly Seal Ten Prohibitions draw", "on": "always",
             "do": [{"mod": {"art_speed": -12}}]},
        ],
    ),
    "Nine-Meridian Absolute Lock": _dao_eff(
        "cam_che",
        "Foes afflicted by Sealed Meridian or Bound take +24% more damage from your hits and cannot gain elemental buffs.",
        [
            {"id": "eff:Nine-Meridian Absolute Lock dmg", "on": "always",
             "if": [{"read": "foe.status.bound", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 24}}]},
            {"id": "eff:Nine-Meridian Absolute Lock draw", "on": "always",
             "do": [{"mod": {"basic_speed": -15}}]},
        ],
    ),
    "Immutable Law-Script Suppression": _dao_eff(
        "cam_che",
        "Your restriction statuses last 35% longer and gain +25% timer resistance.",
        [{"id": "eff:Immutable Law-Script Suppression", "on": "always",
          "do": [{"mod": {"status_dur": 35, "timer_resist": 25, "crit_mult": -15}}]}],
    ),

    # === 180. khe_pact ===
    "Symmetric Law Clause": _dao_eff(
        "khe_pact",
        "Gain +20% accuracy and +10% block rating; your attacks cannot miss against foes with evade below 25%.",
        [{"id": "eff:Symmetric Law Clause", "on": "always", "do": [{"mod": {"acc": 20, "block": 10}}]}],
    ),
    "Measured Stroke": _dao_eff(
        "khe_pact",
        "+10% accuracy.",
        [{"id": "eff:Measured Stroke", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Even Guard": _dao_eff(
        "khe_pact",
        "+10% defense.",
        [{"id": "eff:Even Guard", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Breach Penalty": _dao_eff(
        "khe_pact",
        "Whenever the foe fires an art, deal 12% return damage and gain a 3% max-health ward shield for 3 s (once per 3 s).",
        [{"id": "eff:Breach Penalty", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"return_damage": {"pct": 12}},
                 {"shield": {"target": "own", "hp_share": 0.03, "dur": 3}}]}],
    ),
    "Strict Clause": _dao_eff(
        "khe_pact",
        "+10% all resistances.",
        [{"id": "eff:Strict Clause", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Notary Seal": _dao_eff(
        "khe_pact",
        "+10% status resistance.",
        [{"id": "eff:Notary Seal", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Reward of Compliance": _dao_eff(
        "khe_pact",
        "Every 5 s, if you did not miss a hit since the last pulse, heal 3% max health and restore 3% max linh lực.",
        [{"id": "eff:Reward of Compliance", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"target": "own", "hp_share": 0.03}},
                 {"gain_qi": {"target": "own", "qi_share": 0.03}}]}],
    ),
    "Covenant Ward": _dao_eff(
        "khe_pact",
        "+10% ward efficiency.",
        [{"id": "eff:Covenant Ward", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Steady Pulse": _dao_eff(
        "khe_pact",
        "+12% health regeneration.",
        [{"id": "eff:Steady Pulse", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Mutual Qi Toll": _dao_eff(
        "khe_pact",
        "Every 4 s, burn 2% of both combatants' linh lực; you immediately refund 3% of your max linh lực.",
        [{"id": "eff:Mutual Qi Toll", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"burn_qi": {"target": "foe", "qi_share": 0.02}},
                 {"gain_qi": {"target": "own", "qi_share": 0.01}}]}],
    ),
    "Steady Flow": _dao_eff(
        "khe_pact",
        "+12% linh lực regeneration.",
        [{"id": "eff:Steady Flow", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "Toll Keeper": _dao_eff(
        "khe_pact",
        "Reduce art linh lực cost by 8%.",
        [{"id": "eff:Toll Keeper", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Witnessed Covenant": _dao_eff(
        "khe_pact",
        "Gain +10% damage dampening and +10% all resistances while you have a ward shield.",
        [{"id": "eff:Witnessed Covenant", "on": "always",
          "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
          "do": [{"mod": {"dampen_taken": 10, "resist": 10}}]}],
    ),
    "Sect Trust": _world_eff(
        "khe_pact",
        "Gain +10% mission income and sect favor from completed contracts.",
        "missions",
    ),
    "Oath-Bound Heart": _world_eff(
        "khe_pact",
        "+2 Dao Heart.",
        "cultivation",
    ),
    "Immutable Dual Covenant": _dao_eff(
        "khe_pact",
        "Gain +30% accuracy and +15% damage dampening; your hits cannot be evaded by normal evade.",
        [{"id": "eff:Immutable Dual Covenant", "on": "always",
          "do": [{"mod": {"acc": 30, "dampen_taken": 15, "no_evade": 1}}]}],
    ),
    "Breach-of-Pact Retribution": _dao_eff(
        "khe_pact",
        "Whenever the foe fires an art or gains a buff, burn 4% of their linh lực and deal 20% return damage (once per 2 s).",
        [
            {"id": "eff:Breach-of-Pact Retribution proc", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
             "do": [{"burn_qi": {"target": "foe", "qi_share": 0.04}},
                    {"return_damage": {"pct": 20}}]},
            {"id": "eff:Breach-of-Pact Retribution draw", "on": "always",
             "do": [{"mod": {"crit": -10}}]},
        ],
    ),
    "Ironclad Compliance Ledger": _dao_eff(
        "khe_pact",
        "Every 4 s, gain a 5% max-health ward shield and heal 3% max health.",
        [
            {"id": "eff:Ironclad Compliance Ledger proc", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"shield": {"target": "own", "hp_share": 0.05, "dur": 4}},
                    {"heal": {"target": "own", "hp_share": 0.03}}]},
            {"id": "eff:Ironclad Compliance Ledger draw", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),

    # === 181. luc ===
    "Heavy Straight Impact": _dao_eff(
        "luc",
        "Your basic hits deal +18% more damage and gain +12% basic coefficient.",
        [{"id": "eff:Heavy Straight Impact", "on": "always",
          "do": [{"mod": {"dmg_more": 18, "basic_coef": 12}}]}],
    ),
    "Heavy Fist": _dao_eff(
        "luc",
        "+10% attack.",
        [{"id": "eff:Heavy Fist", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Iron Frame": _dao_eff(
        "luc",
        "+8% max health.",
        [{"id": "eff:Iron Frame", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Force Crushes Finesse": _dao_eff(
        "luc",
        "Your hits gain +25% ward bypass and reduce the foe's block effectiveness.",
        [{"id": "eff:Force Crushes Finesse", "on": "always",
          "do": [{"mod": {"bypass": 25, "pierce": 12}}]}],
    ),
    "Shield Breaker": _dao_eff(
        "luc",
        "+12% pierce.",
        [{"id": "eff:Shield Breaker", "on": "always", "do": [{"mod": {"pierce": 12}}]}],
    ),
    "Sure Blow": _dao_eff(
        "luc",
        "+10% accuracy.",
        [{"id": "eff:Sure Blow", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Air-Splitting Shockwave": _dao_eff(
        "luc",
        "Every 4 hits you land, unleash a raw shockwave hit (c_trig 0.55) that applies 1 Sundered stack for 4 s.",
        [
            {"id": "eff:Air-Splitting Shockwave cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "luc_shock_cnt", "add": 1}}]},
            {"id": "eff:Air-Splitting Shockwave proc", "on": "hit_landed",
             "if": [{"read": "own.counter.luc_shock_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "luc_shock_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.55, "tags": ["force"]}},
                    {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "luc_shock_cnt", "cap": 4}],
    ),
    "Swift Swing": _dao_eff(
        "luc",
        "+8% basic speed.",
        [{"id": "eff:Swift Swing", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Crushing Follow": _dao_eff(
        "luc",
        "+15% critical damage.",
        [{"id": "eff:Crushing Follow", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Unmoved Titan Stance": _dao_eff(
        "luc",
        "You cannot be pushed back (unmoved); gain +10% damage dampening and +12% body shield.",
        [{"id": "eff:Unmoved Titan Stance", "on": "always",
          "do": [{"mod": {"unmoved": 1, "dampen_taken": 10, "L4": 12}}]}],
    ),
    "Bronze Skin": _dao_eff(
        "luc",
        "+10% body shield.",
        [{"id": "eff:Bronze Skin", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Tough Frame": _dao_eff(
        "luc",
        "+10% defense.",
        [{"id": "eff:Tough Frame", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Pure Force Unchecked": _dao_eff(
        "luc",
        "Your hits ignore 20% of enemy damage dampening and deal +15% damage against shielded foes.",
        [{"id": "eff:Pure Force Unchecked", "on": "always",
          "do": [{"mod": {"ignore_dampen": 20, "pierce": 15}}]}],
    ),
    "Natural Might": _dao_eff(
        "luc",
        "+10% attack.",
        [{"id": "eff:Natural Might", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Body Tempering": _world_eff(
        "luc",
        "Gain +10% breakthrough and body-tempering efficiency.",
        "breakthrough",
    ),
    "Absolute Force Breaks All Tricks": _dao_eff(
        "luc",
        "Your hits ignore enemy block, ignore enemy damage dampening, and gain +30% ward bypass.",
        [{"id": "eff:Absolute Force Breaks All Tricks", "on": "always",
          "do": [{"mod": {"ignore_block": 1, "ignore_dampen": 100, "bypass": 30, "evade": -15}}]}],
    ),
    "Earth-Splitting Shockwave": _dao_eff(
        "luc",
        "Every 3rd hit triggers a heavy shockwave (c_trig 0.75) that deals +25% more damage against shielded foes.",
        [
            {"id": "eff:Earth-Splitting Shockwave cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "luc_quake_cnt", "add": 1}}]},
            {"id": "eff:Earth-Splitting Shockwave proc", "on": "hit_landed",
             "if": [{"read": "own.counter.luc_quake_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "luc_quake_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.75, "tags": ["force"]}}]},
            {"id": "eff:Earth-Splitting Shockwave draw", "on": "always",
             "do": [{"mod": {"art_speed": -15}}]},
        ],
        counters=[{"id": "luc_quake_cnt", "cap": 3}],
    ),
    "Unstoppable Titan Frame": _dao_eff(
        "luc",
        "Gain +25% attack, +15% max health, and immunity to movement-delaying slows.",
        [{"id": "eff:Unstoppable Titan Frame", "on": "always",
          "do": [{"mod": {"L1": 25, "L2": 15, "delay_immune": 1, "crit_cap_to": 25}}]}],
    ),

    # === 182. mac_diet ===
    "Hand of Silent Erasure": _dao_eff(
        "mac_diet",
        "Every 4 hits, strip 1 buff from the foe and apply 1 Leaking Ward stack for 4 s.",
        [
            {"id": "eff:Hand of Silent Erasure cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "mac_diet_erase_cnt", "add": 1}}]},
            {"id": "eff:Hand of Silent Erasure proc", "on": "hit_landed",
             "if": [{"read": "own.counter.mac_diet_erase_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "mac_diet_erase_cnt", "set": 0}},
                    {"strip": {"target": "foe", "kind": "buff", "n": 1}},
                    {"status": {"target": "foe", "id": "leaking_ward", "stacks": 1, "dur": 4}}]},
        ],
        counters=[{"id": "mac_diet_erase_cnt", "cap": 4}],
    ),
    "Ward Leak": _dao_eff(
        "mac_diet",
        "+10% ward bypass.",
        [{"id": "eff:Ward Leak", "on": "always", "do": [{"mod": {"bypass": 10}}]}],
    ),
    "Silent Penetration": _dao_eff(
        "mac_diet",
        "+10% resist penetration.",
        [{"id": "eff:Silent Penetration", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "All Forms Fade": _dao_eff(
        "mac_diet",
        "Your hits apply 1 Eroded stack for 4 s (once per 2 s); foes with Eroded take +12% more damage.",
        [
            {"id": "eff:All Forms Fade hit", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
            {"id": "eff:All Forms Fade dmg", "on": "always",
             "if": [{"read": "foe.status.eroded", "op": ">", "value": 0}],
             "do": [{"mod": {"dmg_more": 12}}]},
        ],
    ),
    "Lingering Void": _dao_eff(
        "mac_diet",
        "+12% status duration.",
        [{"id": "eff:Lingering Void", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Steady Decay": _dao_eff(
        "mac_diet",
        "+10% pierce.",
        [{"id": "eff:Steady Decay", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Soundless Veil": _dao_eff(
        "mac_diet",
        "At fight start and every 10 s, become Veiled for 3 s and gain +10% evade.",
        [
            {"id": "eff:Soundless Veil start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Soundless Veil pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}},
                    {"mod": {"evade": 10, "for": 3}}]},
        ],
    ),
    "Hidden Trace": _world_eff(
        "mac_diet",
        "+10 stealth.",
        "travel",
    ),
    "Quiet Dodge": _dao_eff(
        "mac_diet",
        "+5% evade.",
        [{"id": "eff:Quiet Dodge", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Erase the Clock": _dao_eff(
        "mac_diet",
        "Gain +20% timer resistance; every 6 s, clip 1 s from enemy buff durations (once per 6 s).",
        [
            {"id": "eff:Erase the Clock mod", "on": "always", "do": [{"mod": {"timer_resist": 20}}]},
            {"id": "eff:Erase the Clock clip", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"stop_clock": {"target": "foe", "dur": 1}}]},
        ],
    ),
    "Time-Immune": _dao_eff(
        "mac_diet",
        "+10% timer resistance.",
        [{"id": "eff:Time-Immune", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Quiet Soul": _dao_eff(
        "mac_diet",
        "+10% soul resistance.",
        [{"id": "eff:Quiet Soul", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Primordial Stillness": _dao_eff(
        "mac_diet",
        "Gain +15% soul damage bonus and +12% resist penetration while Veiled or when the foe has 0 wards.",
        [{"id": "eff:Primordial Stillness", "on": "always",
          "if": [{"read": "foe.ward_share", "op": "<=", "value": 0}],
          "do": [{"mod": {"x_soul": 15, "pen": 12}}]}],
    ),
    "Origin Sight": _dao_eff(
        "mac_diet",
        "+10% soul damage bonus.",
        [{"id": "eff:Origin Sight", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Traceless Mind": _world_eff(
        "mac_diet",
        "Reduce post-fight heart demon buildup by 15%.",
        "tam_ma",
    ),
    "Quiet Obliteration of All Forms": _dao_eff(
        "mac_diet",
        "Your hits sweep enemy wards (+35% ward bypass) and strip 1 buff every 3rd hit (once per 2.5 s).",
        [
            {"id": "eff:Quiet Obliteration cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "mac_diet_oblit_cnt", "add": 1}}]},
            {"id": "eff:Quiet Obliteration strip", "on": "hit_landed", "limit": {"cooldown": 2.5},
             "if": [{"read": "own.counter.mac_diet_oblit_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "mac_diet_oblit_cnt", "set": 0}},
                    {"strip": {"target": "foe", "kind": "buff", "n": 1}}]},
            {"id": "eff:Quiet Obliteration mod", "on": "always",
             "do": [{"mod": {"sweep_wards": 1, "bypass": 35, "ward_pct": -25}}]},
        ],
        counters=[{"id": "mac_diet_oblit_cnt", "cap": 3}],
    ),
    "Timeless Void Erasure": _dao_eff(
        "mac_diet",
        "You are immune to enemy time-slow effects (+40% timer resistance) and enemy buffs expire 25% faster.",
        [{"id": "eff:Timeless Void Erasure", "on": "always",
          "do": [{"mod": {"timer_resist": 40, "delay_immune": 1, "stack_dur": -20}}]}],
    ),
    "Primordial Nothingness": _dao_eff(
        "mac_diet",
        "Against foes with no ward shield and no elemental buffs, deal +28% more damage.",
        [
            {"id": "eff:Primordial Nothingness dmg", "on": "always",
             "if": [{"read": "foe.ward_share", "op": "<=", "value": 0}],
             "do": [{"mod": {"dmg_more": 28}}]},
            {"id": "eff:Primordial Nothingness draw", "on": "always",
             "do": [{"mod": {"L1": -12}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "chinh": {
        "name": "Chính Đạo",
        "title": "Quang Minh Chính Đại",
        "gloss": "Đạo của Chính Đạo",
        "summary": "Áp lực quang minh xua tan ẩn nấp và tà thuật, đánh chuẩn xác và giữ khí thế đường hoàng.",
    },
    "ta_heterodox": {
        "name": "Tà Đạo",
        "title": "Huyết Tế Tà Công",
        "gloss": "Đạo của Tà Đạo",
        "summary": "Hiến tế khí huyết đổi lấy uy lực cấm kỵ, khuếch đại nguyền chú và kết liễu kẻ địch suy yếu.",
    },
    "tham": {
        "name": "Tham Đạo",
        "title": "Thôn Thiên Đoạt Bảo",
        "gloss": "Đạo của Tham Đạo",
        "summary": "Hút cạn linh lực đối phương, tước bỏ hộ tráo cùng tầng tăng cường để thu vào túi riêng.",
    },
    "xa_renounce": {
        "name": "Xả Đạo",
        "title": "Đại Xả Quy Chân",
        "gloss": "Đạo của Xả Đạo",
        "summary": "Buông bỏ hộ thuẫn và tầng tích trữ dư thừa để bùng phát sát thương cực đại và thanh tẩy tâm trí.",
    },
    "cam_che": {
        "name": "Cấm Chế Đạo",
        "title": "Thập Cấm Trấn Pháp",
        "gloss": "Đạo của Cấm Chế",
        "summary": "Pháp tắc cấm ngôn, phong mạch và khắc ấn trói buộc khiến địch không thể thi triển trọn vẹn.",
    },
    "khe_pact": {
        "name": "Khế Ước Đạo",
        "title": "Song Phương Thiết Khế",
        "gloss": "Đạo của Khế Ước",
        "summary": "Lập khế ước đối xứng đánh thuế cả hai bên, thu lợi bền bỉ từ sự chuẩn xác và giữ đúng quy tắc.",
    },
    "luc": {
        "name": "Lực Đạo",
        "title": "Nhất Lực Phá Vạn Pháp",
        "gloss": "Đạo của Lực Đạo",
        "summary": "Sức mạnh thuần túy và chấn kình áp đảo, nghiền nát đỡ gạt cùng hộ thuẫn xảo thuật không cần hoa mỹ.",
    },
    "mac_diet": {
        "name": "Mặc Diệt Đạo",
        "title": "Vô Thanh Tịch Diệt",
        "gloss": "Đạo của Mặc Diệt",
        "summary": "Bản nguyên tịch diệt lặng lẽ xóa sổ hộ tráo, nhịp thời gian và tầng tăng cường của địch về hư vô.",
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
    # chinh
    "Daylight Disperses Guile": {"name": "Quang Minh Phá Tà", "summary": "Đòn đánh tước 1 tầng Âm của địch (mỗi 2 giây) và gây thêm 15% sát thương lên mục tiêu ẩn thân."},
    "True Sight": {"name": "Chính Nhãn", "summary": "Tăng 12% độ chính xác."},
    "Open Conduct": {"name": "Hành Sự Quang Minh", "summary": "Tăng 10% danh vọng tông môn từ nhiệm vụ và việc nghĩa."},
    "Vast Upright Aura": {"name": "Hạo Nhiên Chính Khí", "summary": "Mỗi 6 giây thanh tẩy 1 trạng thái bất lợi và tăng 10% mọi kháng tính trong 4 giây."},
    "Ward Off Malice": {"name": "Đoạn Tà", "summary": "Tăng 8% mọi kháng tính."},
    "Steadfast Guard": {"name": "Vững Như Bàn Thạch", "summary": "Tăng 10 điểm đỡ gạt."},
    "Unwavering Center": {"name": "Trung Chính Bất Dịch", "summary": "Khi đòn đánh bị né tránh, tăng 18% độ chính xác và 12% sát thương trong 4 giây."},
    "Grounded Stance": {"name": "Chân Đứng Vững", "summary": "Tăng 8% công kích."},
    "Steady Hand": {"name": "Không Dao Động", "summary": "Tăng 10% kháng trạng thái."},
    "Clear Heart Sees True": {"name": "Minh Tâm Kiến Tính", "summary": "Khi bị áp đặt trạng thái bất lợi, tăng 15% kháng thần hồn và 12% kháng trạng thái trong 4 giây (tối đa mỗi 4 giây)."},
    "Quiet Heart": {"name": "Tịnh Tâm", "summary": "Tăng 12% kháng tâm ma."},
    "Guard the Soul": {"name": "Thủ Hồn", "summary": "Tăng 10% kháng thần hồn."},
    "Awe-Inspiring Orthodoxy": {"name": "Chính Khí Lẫm Liệt", "summary": "Khi sinh lực trên 50%, đòn đánh gây 1 tầng Sơ Hở trong 3 giây (tối đa mỗi 2 giây) và tăng 10% sát thương."},
    "Upright Pressure": {"name": "Áp Đảo", "summary": "Tăng 10% xuyên giáp."},
    "Solar Vitality": {"name": "Dương Khí", "summary": "Tăng 10% lượng hồi phục nhận vào khi sinh lực trên 50%."},
    "Broad-Daylight Judgment": {"name": "Quang Minh Phán Quyết", "summary": "Đòn đánh bỏ qua né tránh từ sương mù hay ẩn thân và gây thêm 22% sát thương lên kẻ có tầng Âm."},
    "Unbending Upright Pillar": {"name": "Chính Khí Trụ Thiên", "summary": "Mỗi 4 giây trong chiến đấu, thanh tẩy 1 trạng thái bất lợi và nhận hộ thuẫn 6% sinh lực tối đa trong 4 giây."},
    "Righteous Sun Disperses Shadow": {"name": "Liệt Nhật Tán Tà", "summary": "Đòn đánh làm giảm 20% kháng trạng thái của địch và tước 1 tầng Âm mỗi 3 giây."},
    # ta_heterodox
    "Blood-Sacrifice Surge": {"name": "Huyết Tế Bạo Phát", "summary": "Khi thi triển pháp quyết, hiến tế 3% sinh lực hiện tại để gây thêm 22% sát thương trong 3 giây."},
    "Boiling Blood": {"name": "Máu Nóng", "summary": "Tăng 10% công kích khi sinh lực dưới 75%."},
    "Thick Veins": {"name": "Huyết Mạch Dài", "summary": "Tăng 8% sinh lực tối đa."},
    "Bone-Eating Hex": {"name": "Tà Chú Thực Cốt", "summary": "Đòn đánh gây 1 tầng Khô Héo trong 4 giây (mỗi 2 giây); lời nguyền mạnh hơn 20%."},
    "Lingering Hex": {"name": "Dài Chú", "summary": "Tăng 12% thời gian duy trì trạng thái bất lợi."},
    "Pierce Resistance": {"name": "Xuyên Tâm", "summary": "Tăng 10% xuyên kháng."},
    "Execute the Wounded": {"name": "Thừa Thắng Đoạt Mệnh", "summary": "Gây thêm 24% sát thương và tăng 12% tỷ lệ bạo kích lên kẻ địch dưới 40% sinh lực."},
    "Cruel Strike": {"name": "Ám Kích", "summary": "Tăng 15% sát thương bạo kích."},
    "Crooked Edge": {"name": "Mũi Nhọn Tà Đạo", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Crimson Leech": {"name": "Huyết Khí Hồi Lưu", "summary": "Đòn bạo kích hút 4% sát thương gây ra thành sinh lực."},
    "Blood Sip": {"name": "Hấp Huyết", "summary": "Tăng 4% hút sinh lực khi đánh trúng."},
    "Shadow Fuel": {"name": "Tâm Ma Tụ Lực", "summary": "Tâm ma tích tụ nhanh hơn 20% sau chiến đấu, nhưng tăng 8% công kích trong trận."},
    "Nine Deaths, One Breath": {"name": "Cửu Tử Nhất Sinh", "summary": "Khi sinh lực dưới 35%, tăng 20% công kích và 15% tốc độ đánh thường."},
    "Reckless Rush": {"name": "Liều Mạng", "summary": "Tăng 12% sát thương khi sinh lực dưới 50%."},
    "Sinister Resilience": {"name": "Tà Thân", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Forbidden Blood-Covenant": {"name": "Cấm Huyết Tà Ước", "summary": "Pháp quyết tiêu hao 4% sinh lực hiện tại thay cho 30% tiêu hao linh lực, và tăng 25% sát thương trong 3 giây."},
    "Ten-Thousand-Curse Marrow": {"name": "Vạn Chú Thực Cốt", "summary": "Mỗi 3 đòn gây 1 tầng Thi Độc trong 5 giây; kẻ địch có nhiều trạng thái bất lợi chịu thêm sát thương."},
    "Merciless Heterodox Severance": {"name": "Tà Phong Đoạn Mệnh", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 15% sinh lực tối đa và tăng 30% sát thương trong 5 giây."},
    # tham
    "Siphon Star Qi": {"name": "Hấp Tinh Đoạt Khí", "summary": "Đòn đánh đốt 3% linh lực của địch và hồi 2% linh lực tối đa cho bản thân (mỗi 2 giây)."},
    "Deep Coffer": {"name": "Bể Linh Rộng", "summary": "Tăng 10% linh lực tối đa."},
    "Swift Qi Siphon": {"name": "Thu Khí Nhanh", "summary": "Tăng 5% hút linh lực khi đánh trúng."},
    "Plunder the Ward": {"name": "Đoạt Tráo Nhập Khố", "summary": "Mỗi 4 đòn đánh, tước 1 tầng tăng cường của địch và nhận hộ thuẫn 4% sinh lực tối đa trong 4 giây."},
    "Tear the Shield": {"name": "Xé Hộ Thuẫn", "summary": "Tăng 12% xuyên hộ tráo."},
    "Tight Grip": {"name": "Giữ Của", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Full Coffer Might": {"name": "Tích Khí Thành Uy", "summary": "Khi linh lực trên 70%, tăng 18% công kích và 10% xuyên kháng."},
    "Miserly Cast": {"name": "Tiết Kiệm", "summary": "Giảm 8% tiêu hao linh lực khi thi triển pháp quyết."},
    "Stashed Reserve": {"name": "Cất Giữ", "summary": "Tăng 10% linh lực hồi phục khi bạo kích."},
    "Insatiable Appetite": {"name": "Khẩu Vị Vô Tận", "summary": "Khi hạ gục kẻ địch, hồi 8% sinh lực tối đa và 10% linh lực tối đa."},
    "Greed's Dividend": {"name": "Tăng Bổng Lộc", "summary": "Tăng 15% thu nhập từ nhiệm vụ và chiến lợi phẩm."},
    "Scent of Fortune": {"name": "Đánh Hơi Cơ Duyên", "summary": "Tăng 10% cơ duyên."},
    "Overflowing Vault": {"name": "Linh Khố Tràn Đầy", "summary": "Khi linh lực từ 90% trở lên, định kỳ nhận hộ thuẫn 3% sinh lực tối đa trong 3 giây (mỗi 2,5 giây)."},
    "Greedy Penetration": {"name": "Thẩm Thấu", "summary": "Tăng 8% xuyên kháng."},
    "No Bottom": {"name": "Đáy Không Tới", "summary": "Tăng 10% xuyên giáp."},
    "Bottomless Siphon": {"name": "Thôn Phệ Vô Đáy", "summary": "Đòn đánh đốt 5% linh lực địch và hút 8% linh lực; gây thêm 25% sát thương lên địch dưới 20% linh lực."},
    "Seize Every Ward and Blessing": {"name": "Đoạt Tráo Cướp Pháp", "summary": "Mỗi 3 đòn đánh tước 1 tầng tăng cường của địch và ban cho bản thân 1 tầng Kim (mỗi 2 giây)."},
    "Golden Coffer Overflow": {"name": "Tụ Bảo Tràn Khố", "summary": "Tăng đến 22% sát thương khi linh lực dồi dào, nhưng giảm 15% sát thương khi dưới 30% linh lực."},
    # xa_renounce
    "Release the Ward": {"name": "Xả Tráo Phóng Kình", "summary": "Khi thi triển pháp quyết lúc đang có hộ thuẫn, xả bỏ hộ thuẫn để tung đòn chấn kình phụ (mỗi 3 giây)."},
    "Sharp Shell": {"name": "Vỏ Mỏng Sắc Bén", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Stored Force": {"name": "Lực Tích Tụ", "summary": "Tăng 12% sát thương bạo kích."},
    "Shed to Cleanse": {"name": "Xả Chấp Thanh Tâm", "summary": "Khi hộ thuẫn bị phá vỡ, lập tức thanh tẩy 1 trạng thái bất lợi và tăng 18% sát thương trong 4 giây."},
    "Unburdened Heart": {"name": "Tâm Nhẹ", "summary": "Tăng 12% kháng tâm ma."},
    "Pure Dao Heart": {"name": "Đạo Tâm Thuần", "summary": "Tăng 2 điểm đạo tâm."},
    "Empty-Handed Speed": {"name": "Vô Thủ Tốc Công", "summary": "Khi không có hộ thuẫn, tăng 16% tốc độ thi triển và 14% công kích."},
    "Unencumbered": {"name": "Nhẹ Thân", "summary": "Tăng 8% tốc độ thi triển."},
    "Break Barriers": {"name": "Phá Chấp", "summary": "Tăng 10% xuyên giáp."},
    "Burn Buffs for Force": {"name": "Tán Tầng Hóa Kình", "summary": "Mỗi 3 lần thi triển pháp quyết, tiêu hao 1 tầng tăng cường của bản thân để gây thêm 28% sát thương."},
    "Open-Handed": {"name": "Hào Phóng", "summary": "Tăng 10% công kích."},
    "Light Body Ward": {"name": "Hộ Thể Nhẹ", "summary": "Tăng 8% hộ thể."},
    "Renewal After Release": {"name": "Xả Hậu Hồi Xuân", "summary": "Khi hộ thuẫn bị phá vỡ, hồi 5% sinh lực tối đa (tối đa mỗi 5 giây)."},
    "Unclenched": {"name": "Thả Lỏng", "summary": "Tăng 10% kháng trạng thái."},
    "Detached Seclusion": {"name": "Bế Quan Tĩnh", "summary": "Tăng 5% tỷ lệ đột phá sau khi thanh tẩy tâm ma."},
    "Great Renunciation Burst": {"name": "Đại Xả Bạo Phát", "summary": "Mỗi 8 giây nhận hộ thuẫn 10% sinh lực tối đa; khi thi triển pháp quyết sẽ xả bỏ hộ thuẫn để tung đòn bạo phát nặng (mỗi 5 giây)."},
    "Shatter the Vessel, Keep the Edge": {"name": "Phá Khí Lưu Phong", "summary": "Khi thanh tẩy hoặc vỡ hộ thuẫn, tăng 30% sát thương bạo kích và 15% xuyên giáp trong 5 giây."},
    "Empty-Handed Enlightenment": {"name": "Không Thủ Ngộ Đạo", "summary": "Khi không còn hộ thuẫn, gây thêm 28% sát thương và tăng 20% tốc độ thi triển."},
    # cam_che
    "Heavenly Silence Seal": {"name": "Cấm Ngôn Thiên Ấn", "summary": "Khi thi triển pháp quyết, gây Cấm Ngôn lên địch trong 1,5 giây (tối đa mỗi 6 giây)."},
    "Prohibition Glyph": {"name": "Chữ Cấm", "summary": "Tăng 12% thời gian duy trì trạng thái bất lợi."},
    "Locking Sigil": {"name": "Khóa Ấn", "summary": "Tăng 10% độ chính xác."},
    "Seal Meridian and Flow": {"name": "Phong Mạch Trệ Khí", "summary": "Mỗi 4 đòn đánh gây Phong Mạch trong 2 giây và Đình Trệ trong 3 giây (tối đa mỗi 5 giây)."},
    "Choke the Vein": {"name": "Chặn Khí", "summary": "Tăng 10% xuyên kháng."},
    "Focus Sense": {"name": "Định Thức", "summary": "Tăng 8% thần thức."},
    "Bind the Shadow": {"name": "Khóa Thân Định Ảnh", "summary": "Đòn đánh gây Trói Buộc trong 2,5 giây (mỗi 4 giây) và tăng 12% độ chính xác trong 3 giây."},
    "Hold Fast": {"name": "Giữ Chặt", "summary": "Tăng 10% khả năng khóa mục tiêu."},
    "Anchored": {"name": "Thân Vững", "summary": "Tăng 10% phòng ngự."},
    "Counter-Suppression": {"name": "Cấm Chế Phản Áp", "summary": "Khi địch thi triển pháp quyết, làm chậm nhịp của địch trong 3 giây (tối đa mỗi 4 giây)."},
    "Seal Resistance": {"name": "Kháng Phong", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Restriction Array": {"name": "Cấm Trận", "summary": "Tăng 10% uy lực trận pháp."},
    "Stacking Law-Script": {"name": "Cấm Văn Tích Tầng", "summary": "Gây thêm 16% sát thương lên mục tiêu đang bị Phong Mạch."},
    "Fleet Sigil": {"name": "Bút Pháp Tốc", "summary": "Tăng 10% tỷ lệ áp đặt trạng thái bất lợi."},
    "Formation Etching": {"name": "Khắc Trận Đồ", "summary": "Tăng 10% uy lực trận pháp khi bố trận."},
    "Heavenly Seal of Ten Prohibitions": {"name": "Thập Cấm Thiên Ấn", "summary": "Mỗi 6 giây đồng thời gây Cấm Ngôn (1,5 giây) và Phong Mạch (2 giây) lên địch."},
    "Nine-Meridian Absolute Lock": {"name": "Cửu Mạch Tuyệt Phong", "summary": "Mục tiêu đang bị Trói Buộc chịu thêm 24% sát thương từ đòn đánh của ngươi."},
    "Immutable Law-Script Suppression": {"name": "Pháp Văn Trấn Thế", "summary": "Trạng thái bất lợi kéo dài hơn 35% và tăng 25% kháng khống chế thời gian."},
    # khe_pact
    "Symmetric Law Clause": {"name": "Bình Đẳng Điều Khoản", "summary": "Tăng 20% độ chính xác và 10 điểm đỡ gạt."},
    "Measured Stroke": {"name": "Định Chuẩn Khế", "summary": "Tăng 10% độ chính xác."},
    "Even Guard": {"name": "Giáp Đồng Đều", "summary": "Tăng 10% phòng ngự."},
    "Breach Penalty": {"name": "Bội Ước Phản Phạt", "summary": "Mỗi khi địch thi triển pháp quyết, phản lại 12% sát thương và nhận hộ thuẫn 3% sinh lực tối đa trong 3 giây (mỗi 3 giây)."},
    "Strict Clause": {"name": "Điều Khoản Nghiêm", "summary": "Tăng 10% mọi kháng tính."},
    "Notary Seal": {"name": "Ấn Ký Khế", "summary": "Tăng 10% kháng trạng thái."},
    "Reward of Compliance": {"name": "Thủ Khế Đắc Lộc", "summary": "Mỗi 5 giây hồi 3% sinh lực tối đa và 3% linh lực tối đa."},
    "Covenant Ward": {"name": "Hộ Tráo Khế", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Steady Pulse": {"name": "Nhịp Điều Hòa", "summary": "Tăng 12% hồi phục sinh lực."},
    "Mutual Qi Toll": {"name": "Song Phương Nạp Thuế", "summary": "Mỗi 4 giây đốt 2% linh lực của địch và hồi lại 1% linh lực tối đa cho bản thân."},
    "Steady Flow": {"name": "Lưu Thông Đều", "summary": "Tăng 12% hồi phục linh lực."},
    "Toll Keeper": {"name": "Thủ Thuế", "summary": "Giảm 8% tiêu hao linh lực khi thi triển pháp quyết."},
    "Witnessed Covenant": {"name": "Khế Ước Minh Chứng", "summary": "Khi đang có hộ thuẫn, giảm 10% sát thương nhận vào và tăng 10% mọi kháng tính."},
    "Sect Trust": {"name": "Tín Nhiệm Tông Môn", "summary": "Tăng 10% thu nhập và cống hiến tông môn từ nhiệm vụ."},
    "Oath-Bound Heart": {"name": "Tâm Vững Như Khế", "summary": "Tăng 2 điểm đạo tâm."},
    "Immutable Dual Covenant": {"name": "Song Phương Thiết Khế", "summary": "Tăng 30% độ chính xác và giảm 15% sát thương nhận vào; đòn đánh không thể bị né tránh thông thường."},
    "Breach-of-Pact Retribution": {"name": "Bội Ước Thiên Phạt", "summary": "Khi địch thi triển pháp quyết, đốt 4% linh lực của địch và phản lại 20% sát thương (mỗi 2 giây)."},
    "Ironclad Compliance Ledger": {"name": "Thủ Khế Hoàn Nguyên", "summary": "Mỗi 4 giây nhận hộ thuẫn 5% sinh lực tối đa và hồi 3% sinh lực tối đa."},
    # luc
    "Heavy Straight Impact": {"name": "Đại Lực Trầm Kình", "summary": "Đòn đánh cơ bản gây thêm 18% sát thương và tăng 12% hệ số đánh thường."},
    "Heavy Fist": {"name": "Tay Nặng", "summary": "Tăng 10% công kích."},
    "Iron Frame": {"name": "Thân Cương", "summary": "Tăng 8% sinh lực tối đa."},
    "Force Crushes Finesse": {"name": "Lực Phá Xảo Thuật", "summary": "Tăng 25% xuyên hộ tráo và 12% xuyên giáp."},
    "Shield Breaker": {"name": "Đập Vỡ Khiên", "summary": "Tăng 12% xuyên giáp."},
    "Sure Blow": {"name": "Đánh Không Chệch", "summary": "Tăng 10% độ chính xác."},
    "Air-Splitting Shockwave": {"name": "Chấn Kình Phá Không", "summary": "Mỗi 4 đòn đánh trúng, tung chấn kình phụ và gây 1 tầng Phá Giáp trong 4 giây."},
    "Swift Swing": {"name": "Vung Nhanh", "summary": "Tăng 8% tốc độ đánh thường."},
    "Crushing Follow": {"name": "Nện Mạnh", "summary": "Tăng 15% sát thương bạo kích."},
    "Unmoved Titan Stance": {"name": "Bất Động Kim Cương Lực", "summary": "Không thể bị đẩy lùi; giảm 10% sát thương nhận vào và tăng 12% hộ thể."},
    "Bronze Skin": {"name": "Da Đồng", "summary": "Tăng 10% hộ thể."},
    "Tough Frame": {"name": "Chịu Đòn", "summary": "Tăng 10% phòng ngự."},
    "Pure Force Unchecked": {"name": "Thuần Lực Bất Hồi", "summary": "Bỏ qua 20% giảm thương của địch và tăng 15% xuyên giáp."},
    "Natural Might": {"name": "Sức Vóc Trời Phú", "summary": "Tăng 10% công kích."},
    "Body Tempering": {"name": "Rèn Thể", "summary": "Tăng 10% hiệu quả tôi luyện thân thể và đột phá."},
    "Absolute Force Breaks All Tricks": {"name": "Nhất Lực Phá Vạn Pháp", "summary": "Đòn đánh bỏ qua đỡ gạt, bỏ qua giảm thương của địch và tăng 30% xuyên hộ tráo."},
    "Earth-Splitting Shockwave": {"name": "Khai Sơn Chấn Nhạc", "summary": "Mỗi 3 đòn đánh kích hoạt chấn kình nặng lên mục tiêu."},
    "Unstoppable Titan Frame": {"name": "Bất Khả Cản Phá", "summary": "Tăng 25% công kích, 15% sinh lực tối đa và miễn nhiễm làm chậm."},
    # mac_diet
    "Hand of Silent Erasure": {"name": "Mặc Diệt Chi Thủ", "summary": "Mỗi 4 đòn đánh tước 1 tầng tăng cường của địch và gây 1 tầng Hộ Tráo Rò Rỉ trong 4 giây."},
    "Ward Leak": {"name": "Rò Rỉ", "summary": "Tăng 10% xuyên hộ tráo."},
    "Silent Penetration": {"name": "Xuyên Vô Thanh", "summary": "Tăng 10% xuyên kháng."},
    "All Forms Fade": {"name": "Vạn Vật Quy Hư", "summary": "Đòn đánh gây 1 tầng Ăn Mòn trong 4 giây (mỗi 2 giây); địch bị Ăn Mòn chịu thêm 12% sát thương."},
    "Lingering Void": {"name": "Kéo Dài Hư", "summary": "Tăng 12% thời gian duy trì trạng thái bất lợi."},
    "Steady Decay": {"name": "Mài Mòn", "summary": "Tăng 10% xuyên giáp."},
    "Soundless Veil": {"name": "Vô Thanh Ảnh Tán", "summary": "Đầu trận và mỗi 10 giây, vào trạng thái Ẩn Thân trong 3 giây và tăng 10% né tránh."},
    "Hidden Trace": {"name": "Ẩn Tích", "summary": "Tăng 10 điểm ẩn hành."},
    "Quiet Dodge": {"name": "Lách Đòn", "summary": "Tăng 5% né tránh."},
    "Erase the Clock": {"name": "Diệt Thời Tịch Tĩnh", "summary": "Tăng 20% kháng khống chế thời gian; mỗi 6 giây làm ngưng đọng nhịp của địch trong 1 giây."},
    "Time-Immune": {"name": "Kháng Thời", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Quiet Soul": {"name": "Hồn Tĩnh", "summary": "Tăng 10% kháng thần hồn."},
    "Primordial Stillness": {"name": "Bản Nguyên Tịch Diệt", "summary": "Khi địch không có hộ thuẫn, tăng 15% sát thương thần hồn và 12% xuyên kháng."},
    "Origin Sight": {"name": "Thấu Nguyên", "summary": "Tăng 10% sát thương thần hồn."},
    "Traceless Mind": {"name": "Tâm Không Vết", "summary": "Giảm 15% tâm ma tích tụ sau chiến đấu."},
    "Quiet Obliteration of All Forms": {"name": "Mặc Diệt Vạn Tượng", "summary": "Đòn đánh quét sạch hộ tráo địch (+35% xuyên hộ tráo) và tước 1 tầng tăng cường mỗi 3 đòn (mỗi 2,5 giây)."},
    "Timeless Void Erasure": {"name": "Vô Thời Tịch Diệt", "summary": "Miễn nhiễm làm chậm thời gian (+40% kháng thời gian) và khiến tầng tăng cường của địch tiêu tan nhanh hơn."},
    "Primordial Nothingness": {"name": "Quy Tịch Bản Nguyên", "summary": "Gây thêm 28% sát thương lên kẻ địch không có hộ thuẫn."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
