#!/usr/bin/env python3
"""Wave 11b modular Dao Way definitions (8 Open Ways: Life, Docs 167-174).

Ways:
  167. can_cu      — Cần Cù Đạo (Way of Relentless Diligence) [life]
  168. thuan_phac  — Thuần Phác Đạo (Way of Uncarved Simplicity) [life]
  169. tich_tinh   — Tịch Tĩnh Đạo (Way of Deep Quietude) [life]
  170. hieu_sinh   — Hiếu Sinh Đạo (Way of Reverence for Life) [life]
  171. trung_nghia — Trung Nghĩa Đạo (Way of Loyalty & Honor) [life]
  172. phu_du      — Phù Du Đạo (Way of the Mayfly) [life]
  173. tang_thuong — Tang Thương Đạo (Way of Worldly Vicissitudes) [life]
  174. do_the      — Độ Thế Đạo (Way of World-Deliverance) [life]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave11b import SILHOUETTES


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
    # 167. Cần Cù Đạo — Way of Relentless Diligence (life)
    # ------------------------------------------------------------------
    {
        "id": "can_cu",
        "name": "Cần Cù Đạo",
        "title": "Cần Năng Bổ Chuyết",
        "gloss": "Way of Relentless Diligence",
        "summary": "Steady accumulation from basic hits, tireless stamina, mission income, and honest discipline.",
        "category": "life",
        "accent": "#D4A359",
        "req": {},
        "silhouette": "sil_can_cu",
        "road_name": "Cần Hành Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Cần (First Glimpse of Diligence)",
        "theme_stats": [
            "basic_speed_pct", "attack_pct", "mission_income_pct", "cultivation_speed_pct",
            "health_regen_pct", "linh_luc_regen_pct", "accuracy_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "tich_buoc", "name": "Tích Bước", "gloss": "Step by Step",
                "small_name": "Bộ Khí", "small": [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Cần Bộ (Steady Stride)", [("basic_speed_pct", [], 2.5)]),
                    ("Luyện Quyền (Daily Drill)", [("attack_pct", [], 2.5)]),
                    ("Bất Đãi (Unflagging Pace)", [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Tích Tiểu Thành Đại (Small Steps Make Greatness)", "Small Steps Make Greatness", "major",
                             "Every 5 basic hits you land grant +5% attack and +4% basic speed (stacks up to 5 times)."),
                "minors": [
                    eff("Mỗi Ngày Một Bước (One Step Daily)", "One Step Daily", "minor", "+8% basic speed."),
                    eff("Đều Đặn Không Ngừng (Steady Rhythm)", "Steady Rhythm", "minor", "+6% attack."),
                ],
            },
            {
                "id": "can_lao", "name": "Cần Lao", "gloss": "Tireless Labor",
                "small_name": "Lao Khí", "small": [("mission_income_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Cần Lao Sinh Tài (Labor Yields Harvest)", [("mission_income_pct", [], 2.5)]),
                    ("Bền Sức (Enduring Stamina)", [("health_regen_pct", [], 2.5)]),
                    ("Thủ Nghiệp (Honest Craft)", [("mission_income_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Bất Khả Gián Đoạn (Unbroken Effort)", "Unbroken Effort", "major",
                             "Each hit landed grants 1 Diligence stack (+3% damage dealt, cap 5); missing resets 2 stacks."),
                "minors": [
                    eff("Chăm Chỉ Nhận Việc (Diligent Errands)", "Diligent Errands", "minor", "+15% mission income."),
                    eff("Không Ngại Nhọc (Untiring Frame)", "Untiring Frame", "minor", "+8% health regen."),
                ],
            },
            {
                "id": "thu_khao", "name": "Thủ Khảo", "gloss": "Honest Discipline",
                "small_name": "Thủ Khí", "small": [("accuracy_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Chính Chuẩn (True Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Định Tâm (Steadfast Heart)", [("dao_tam", [], 2.5)]),
                    ("Không Lệch (Unwavering Hand)", [("accuracy_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Chính Tâm Định Lực (Disciplined Resolve)", "Disciplined Resolve", "major",
                             "While above 50% HP, gain +12% accuracy and +10% status resist."),
                "minors": [
                    eff("Nhắm Chắc (Measured Strike)", "Measured Strike", "minor", "+10% accuracy."),
                    eff("Giữ Kỷ Luật (Keep the Rule)", "Keep the Rule", "minor", "+12% timer resist."),
                ],
            },
            {
                "id": "nhat_nhat", "name": "Nhật Nhật", "gloss": "Day After Day",
                "small_name": "Nhật Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Tảo Tu (Morning Practice)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hành Trì (Daily Cultivation)", [("cultivation_speed_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                    ("Tức Khí (Measured Breath)", [("linh_luc_regen_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tích Thủy Xuyên Thạch (Drip Pierces Stone)", "Drip Pierces Stone", "major",
                             "Every 3 pulses restore 2.5% max linh lực and gain +6% basic speed for 3 s."),
                "minors": [
                    eff("Hơi Thở Đều (Even Breathing)", "Even Breathing", "minor", "+10% linh lực regen."),
                    eff("Dưỡng Thần Mỗi Đêm (Nightly Reflection)", "Nightly Reflection", "minor", "+8% health regen increase."),
                ],
            },
            {
                "id": "ben_bi", "name": "Bền Bỉ", "gloss": "Unyielding Persistence",
                "small_name": "Bền Khí", "small": [("attack_pct", [], 1.5), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Chịu Đựng (Quiet Endurance)", [("health_regen_pct", [], 2.5)]),
                    ("Đánh Lại (Press Again)", [("attack_pct", [], 2.0), ("accuracy_pct", [], 1.0)]),
                    ("Bất Khuất (Unbent Will)", [("dao_tam", [], 2.0), ("basic_speed_pct", [], 1.0)]),
                ],
                "major": eff("Thiên Đạo Thù Cần (Heaven Rewards Diligence)", "Heaven Rewards Diligence", "major",
                             "When your attack is blocked or evaded, gain +15% accuracy and +8% pierce on your next hit."),
                "minors": [
                    eff("Không Nản Lòng (Never Discouraged)", "Never Discouraged", "minor", "When evaded, restore 2% max linh lực (once per 2 s)."),
                    eff("Mài Sắt Thành Kim (Grind Iron to Needle)", "Grind Iron to Needle", "minor", "+8% basic attack power."),
                ],
            },
        ],
        "capstones": [
            cap("tich_buoc", "Cần Năng Bổ Chuyết (Diligence Outlasts Genius)", "Diligence Outlasts Genius", "keystone",
                "Basic hits gain +4% more damage per Diligence stack (cap 8 stacks).",
                "Your art speed is reduced by 15%."),
            cap("nhat_nhat", "Thủy Tích Thạch Xuyên (Water Pierces Stone)", "Water Pierces Stone", "keystone",
                "Every 10th hit you land ignores block and deals +40% more damage.",
                "Your critical chance is capped at 0% (cannot crit)."),
            cap("ben_bi", "Thiên Thù Cần Lao (Honest Labor's Harvest)", "Honest Labor's Harvest", "keystone",
                "Gain +25% mission income and +12% basic speed in combat.",
                "You cannot gain linh lực on hit."),
        ],
    },

    # ------------------------------------------------------------------
    # 168. Thuần Phác Đạo — Way of Uncarved Simplicity (life)
    # ------------------------------------------------------------------
    {
        "id": "thuan_phac",
        "name": "Thuần Phác Đạo",
        "title": "Đại Phác Bất Điêu",
        "gloss": "Way of Uncarved Simplicity",
        "summary": "Supercharges raw basic attacks and unadorned endurance while trading away flashy multi-buff reliance.",
        "category": "life",
        "accent": "#C2B280",
        "req": {},
        "silhouette": "sil_thuan_phac",
        "road_name": "Phác Ngọc Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Phác (First Glimpse of the Uncarved)",
        "theme_stats": [
            "attack_pct", "basic_speed_pct", "khi_huyet_pct", "defense_pct",
            "resist_pct", "accuracy_pct", "dao_tam", "body_shield_pct",
        ],
        "facets": [
            {
                "id": "moc_phac", "name": "Mộc Phác", "gloss": "Uncarved Wood",
                "small_name": "Mộc Khí", "small": [("attack_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Nguyên Mộc (Raw Timber)", [("attack_pct", [], 2.5)]),
                    ("Trực Quyền (Direct Blow)", [("basic_speed_pct", [], 2.5)]),
                    ("Lực Thuần (Pure Force)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Đại Xảo Nhược Chuyết (Great Skill Seems Clumsy)", "Great Skill Seems Clumsy", "major",
                             "Gain +20% basic attack power and +10% attack."),
                "minors": [
                    eff("Đòn Thẳng (Straight Strike)", "Straight Strike", "minor", "+12% basic attack power."),
                    eff("Tay Vững (Steady Grip)", "Steady Grip", "minor", "+8% accuracy."),
                ],
            },
            {
                "id": "vo_hoa", "name": "Vô Hoa", "gloss": "Stripped of Ornament",
                "small_name": "Tố Khí", "small": [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tố Diện (Plain Face)", [("attack_pct", [], 2.5)]),
                    ("Khử Hoa (Shed Ornament)", [("dao_tam", [], 2.5)]),
                    ("Chân Lực (Unadorned Might)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tẩy Hoa Quy Phác (Shed Ornament for Substance)", "Shed Ornament for Substance", "major",
                             "Deal +20% more damage while you have no active elemental buffs."),
                "minors": [
                    eff("Không Mượn Sắc (No Borrowed Colors)", "No Borrowed Colors", "minor", "+10% damage dealt on basic hits."),
                    eff("Bản Thể (True Frame)", "True Frame", "minor", "+8% attack."),
                ],
            },
            {
                "id": "thuan_nhat", "name": "Thuần Nhất", "gloss": "Single-Minded",
                "small_name": "Nhất Khí", "small": [("accuracy_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Chuyên Tâm (Single Focus)", [("accuracy_pct", [], 2.5)]),
                    ("Liên Đả (Plain Cadence)", [("basic_speed_pct", [], 2.0), ("attack_pct", [], 1.0)]),
                    ("Bất Tạp (Unmixed Intent)", [("dao_tam", [], 2.0), ("accuracy_pct", [], 1.0)]),
                ],
                "major": eff("Đơn Đao Trực Nhập (One Blade Straight In)", "One Blade Straight In", "major",
                             "Your basic hits gain +15% pierce and +12% critical chance."),
                "minors": [
                    eff("Một Chiêu Thuần Thục (One Mastered Move)", "One Mastered Move", "minor", "+8% pierce."),
                    eff("Chặt Chẽ (Tight Form)", "Tight Form", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "tinh_chat", "name": "Tinh Chất", "gloss": "Pure Substance",
                "small_name": "Chất Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Cân Cốt (Sinew and Bone)", [("khi_huyet_pct", [], 2.5)]),
                    ("Thân Dày (Solid Frame)", [("defense_pct", [], 2.5)]),
                    ("Thiết Bì (Weathered Hide)", [("body_shield_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Chân Chất Bất Phá (Unbroken Substance)", "Unbroken Substance", "major",
                             "Gain +15% defense and +15% status resist."),
                "minors": [
                    eff("Chất Phác Luyện Khí (Honest Forging)", "Honest Forging", "minor", "Refining gear yields +8% success rate through steady hammering."),
                    eff("Thân Cứng (Sturdy Body)", "Sturdy Body", "minor", "+10% defense."),
                ],
            },
            {
                "id": "quy_chan", "name": "Quy Chân", "gloss": "Return to Truth",
                "small_name": "Chân Khí", "small": [("resist_pct", [], 1.5), ("body_shield_pct", [], 1.0)],
                "notables": [
                    ("Phản Chân (Return to True)", [("resist_pct", [], 2.5)]),
                    ("Hộ Chân (Guard the Core)", [("body_shield_pct", [], 2.0), ("khi_huyet_pct", [], 1.0)]),
                    ("Bất Hoặc (Undazzled)", [("dao_tam", [], 2.0), ("resist_pct", [], 1.0)]),
                ],
                "major": eff("Phản Phác Quy Chân (Return to the Uncarved)", "Return to the Uncarved", "major",
                             "When struck by a foe art, cleanse 1 debuff and heal 2.5% max HP (once per 4 s)."),
                "minors": [
                    eff("Phá Huyễn (See Through Show)", "See Through Show", "minor", "+10% resist."),
                    eff("Tự Tại (Plain Composure)", "Plain Composure", "minor", "+8% soul resist."),
                ],
            },
        ],
        "capstones": [
            cap("moc_phac", "Đại Phác Bất Điêu (Uncarved Block Supremacy)", "Uncarved Block Supremacy", "keystone",
                "Gain +45% basic attack power and +15% basic speed.",
                "Your art speed is reduced by 40%."),
            cap("vo_hoa", "Vô Hoa Tịch Diệt (Void of Ornament)", "Void of Ornament", "keystone",
                "Deal +30% more damage and take 12% less damage while you have no active elemental buffs.",
                "Your elemental buff duration is reduced by 50%."),
            cap("quy_chan", "Phác Quyền Phá Xảo (Plain Fist Breaks Artifice)", "Plain Fist Breaks Artifice", "keystone",
                "Your basic hits strip 1 buff from the foe (once per 2.5 s) and deal +15% more damage against buffed foes.",
                "Your art cost reduction is lowered by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 169. Tịch Tĩnh Đạo — Way of Deep Quietude (life)
    # ------------------------------------------------------------------
    {
        "id": "tich_tinh",
        "name": "Tịch Tĩnh Đạo",
        "title": "Vạn Lại Câu Tịch",
        "gloss": "Way of Deep Quietude",
        "summary": "Xianxia Bản Nguyên of hushed stillness that slows enemy art cadence, cools overheating fury, and calms the pulse.",
        "category": "life",
        "accent": "#7FA8B8",
        "req": {},
        "silhouette": "sil_tich_tinh",
        "road_name": "Tịch Tâm Lộ",
        "road_spec": [("resist_pct", [], 2.0)],
        "start_name": "Ngộ Tịch (First Glimpse of Deep Quietude)",
        "theme_stats": [
            "resist_pct", "status_resist_pct", "timer_resist_pct", "defense_pct",
            "linh_luc_regen_pct", "dao_tam", "evade_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tinh_thuy", "name": "Tĩnh Thủy", "gloss": "Still Water",
                "small_name": "Tĩnh Khí", "small": [("resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Thủy Tĩnh (Mirror Water)", [("resist_pct", [], 2.5)]),
                    ("Hoãn Thời (Slowed Tide)", [("timer_resist_pct", [], 2.5)]),
                    ("Lặng Sóng (Calmed Wave)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Chỉ Thủy Tịch Tâm (Still Water Quietude)", "Still Water Quietude", "major",
                             "Take 10% less damage and gain +15% timer resist."),
                "minors": [
                    eff("Mặt Hồ Phẳng (Flat Lake)", "Flat Lake", "minor", "+10% resist."),
                    eff("Chậm Nhịp (Unrushed Pulse)", "Unrushed Pulse", "minor", "+12% timer resist."),
                ],
            },
            {
                "id": "tram_lang", "name": "Trầm Lặng", "gloss": "Hushed Silence",
                "small_name": "Trầm Khí", "small": [("status_resist_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Vô Ba (No Ripple)", [("status_resist_pct", [], 2.5)]),
                    ("Khinh Tịch (Silent Step)", [("evade_pct", [], 2.5)]),
                    ("Áp Thanh (Muffled Sound)", [("resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Tịch Tĩnh Pháp Vực (Domain of Quietude)", "Domain of Quietude", "major",
                             "Every 3 pulses apply 1 Slowed Time stack to the foe for 3 s."),
                "minors": [
                    eff("Lắng Tiếng (Hush the Din)", "Hush the Din", "minor", "On fight start, apply 1 Stagnation stack to the foe for 4 s."),
                    eff("Ẩn Tức (Hidden Breath)", "Hidden Breath", "minor", "+5% evade."),
                ],
            },
            {
                "id": "ha_hoa", "name": "Hạ Hỏa", "gloss": "Cooling the Flame",
                "small_name": "Hàn Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.0)],
                "notables": [
                    ("Tức Nộ (Cool the Fury)", [("defense_pct", [], 2.5)]),
                    ("Giảm Sát (Dampen Edge)", [("resist_pct", [], 2.5)]),
                    ("Thanh Lương (Cool Clarity)", [("status_resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Tâm Hạ Hỏa (Cool the Overheated Strike)", "Cool the Overheated Strike", "major",
                             "When the foe crits you, apply Heavy Breath for 3 s and heal 3% max HP (once per 3 s)."),
                "minors": [
                    eff("Tắt Lửa Giận (Quench the Spark)", "Quench the Spark", "minor", "Reduce incoming damage by 6%."),
                    eff("Bình Tức (Calm the Breath)", "Calm the Breath", "minor", "+10% defense."),
                ],
            },
            {
                "id": "tinh_tam", "name": "Tịnh Tâm", "gloss": "Pure Stillness",
                "small_name": "Tịnh Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Định Thần (Settled Spirit)", [("dao_tam", [], 2.5)]),
                    ("Vô Ma (Free of Demons)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Tịnh Niệm (Clear Thought)", [("linh_luc_regen_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Định Thần Vô Nhiễu (Unshaken Stillness)", "Unshaken Stillness", "major",
                             "Gain +20% status resist and +15% soul resist."),
                "minors": [
                    eff("Tĩnh Tọa Ngộ Đạo (Quiet Seclusion)", "Quiet Seclusion", "minor", "During seclusion, gain +10% breakthrough calm and reduced tâm ma buildup."),
                    eff("Không Động (Unmoved Mind)", "Unmoved Mind", "minor", "+12% linh lực regen."),
                ],
            },
            {
                "id": "vo_thanh", "name": "Vô Thanh", "gloss": "Soundless Void",
                "small_name": "Vô Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Tịch Diệt (Soundless Fade)", [("evade_pct", [], 2.0), ("resist_pct", [], 1.0)]),
                    ("Hồi Khí (Quiet Recovery)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Ẩn Ảnh (Hushed Shadow)", [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Lại Câu Tịch (All Sounds Hushed)", "All Sounds Hushed", "major",
                             "When the foe fires an art, gain a ward shield equal to 6% max HP for 3 s (once per 3 s)."),
                "minors": [
                    eff("Màn Tĩnh (Veil of Silence)", "Veil of Silence", "minor", "+12% ward power."),
                    eff("Lặng Lẽ Rút Khí (Silent Draw)", "Silent Draw", "minor", "When a foe art fires, restore 2% max linh lực (once per 2.5 s)."),
                ],
            },
        ],
        "capstones": [
            cap("tram_lang", "Tịch Tĩnh Vĩnh Hằng (Domain of Absolute Stillness)", "Domain of Absolute Stillness", "keystone",
                "On fight start, apply Slowed Time to the foe for 5 s, and every 2 pulses apply 1 Stagnation stack for 3 s.",
                "Your own basic speed is reduced by 15%."),
            cap("ha_hoa", "Băng Tâm Tịch Hỏa (Extinguish the Frenzy)", "Extinguish the Frenzy", "keystone",
                "When the foe crits you, gain 1 Quietude stack (+5% resist, cap 5) and reduce incoming damage by 10%.",
                "Your own critical chance is reduced by 10%."),
            cap("vo_thanh", "Vạn Âm Quy Tịch (Ten Thousand Sounds Hushed)", "Ten Thousand Sounds Hushed", "keystone",
                "Every 4th foe art applies Silence to the foe for 1.5 s and restores 5% max linh lực to you.",
                "Your attack is reduced by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 170. Hiếu Sinh Đạo — Way of Reverence for Life (life)
    # ------------------------------------------------------------------
    {
        "id": "hieu_sinh",
        "name": "Hiếu Sinh Đạo",
        "title": "Thượng Thiên Hiếu Sinh",
        "gloss": "Way of Reverence for Life",
        "summary": "Overflow heal shields, gentle wound soothing, refusal of lethal execution, and enduring vitality.",
        "category": "life",
        "accent": "#7BC96F",
        "req": {},
        "silhouette": "sil_hieu_sinh",
        "road_name": "Sinh Sinh Lộ",
        "road_spec": [("healing_pct", [], 2.0)],
        "start_name": "Ngộ Sinh (First Glimpse of Reverence for Life)",
        "theme_stats": [
            "healing_pct", "healing_taken_pct", "health_regen_pct", "health_regen_inc_pct",
            "khi_huyet_pct", "lifespan_pct", "body_shield_pct", "herb_growth_pct",
        ],
        "facets": [
            {
                "id": "duong_sinh", "name": "Dưỡng Sinh", "gloss": "Nurturing Life",
                "small_name": "Dưỡng Khí", "small": [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)],
                "notables": [
                    ("Sinh Khí (Vital Breath)", [("healing_pct", [], 2.5)]),
                    ("Dưỡng Mạch (Tend the Pulse)", [("health_regen_pct", [], 2.5)]),
                    ("Thịnh Huyết (Full Vitality)", [("khi_huyet_pct", [], 1.5), ("health_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Sinh Bất Tức (Ceaseless Vitality)", "Ceaseless Vitality", "major",
                             "Gain +20% healing dealt and +25% health regen increase."),
                "minors": [
                    eff("Nước Nguồn (Living Spring Water)", "Living Spring Water", "minor", "+10% healing dealt."),
                    eff("Mạch Ấm (Warm Pulse)", "Warm Pulse", "minor", "+12% health regen."),
                ],
            },
            {
                "id": "tran_sinh", "name": "Trân Sinh", "gloss": "Overflow Shield",
                "small_name": "Trân Khí", "small": [("body_shield_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Cam Lộ (Sweet Dew)", [("healing_taken_pct", [], 2.5)]),
                    ("Hộ Sinh (Life Shield)", [("body_shield_pct", [], 2.5)]),
                    ("Tụ Sinh (Gather Overflow)", [("healing_pct", [], 1.5), ("body_shield_pct", [], 1.5)]),
                ],
                "major": eff("Cam Lộ Hóa Thuẫn (Overflow Dew Shield)", "Overflow Dew Shield", "major",
                             "When your healing overflows max HP, gain a shield equal to 5% max HP for 4 s (once per 1.5 s)."),
                "minors": [
                    eff("Giữ Giọt Dư (Keep the Spare Drop)", "Keep the Spare Drop", "minor", "+10% healing taken."),
                    eff("Vỏ Sinh Khí (Vital Shell)", "Vital Shell", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "vuot_ve", "name": "Vuốt Ve", "gloss": "Wound Soothing",
                "small_name": "An Khí", "small": [("health_regen_inc_pct", [], 1.5), ("herb_growth_pct", [], 1.0)],
                "notables": [
                    ("An Thương (Soothe the Cut)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Hái Thảo (Tend the Herbs)", [("herb_growth_pct", [], 2.5)]),
                    ("Dịu Đau (Ease the Ache)", [("healing_taken_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Cứu Khổ Phù Nguy (Rescue in Peril)", "Rescue in Peril", "major",
                             "When wounded below 40% HP, heal 8% max HP and cleanse 1 debuff (once per 8 s)."),
                "minors": [
                    eff("Rửa Vết Thương (Wash the Wound)", "Wash the Wound", "minor", "When a heal restores HP, cleanse 1 debuff (once per 6 s)."),
                    eff("Vườn Thuốc Xanh (Lush Herb Garden)", "Lush Herb Garden", "minor", "+12% herb growth speed in the herb field."),
                ],
            },
            {
                "id": "bat_sat", "name": "Bất Sát", "gloss": "Refusal of Slaughter",
                "small_name": "Từ Khí", "small": [("khi_huyet_pct", [], 1.5), ("healing_taken_pct", [], 1.0)],
                "notables": [
                    ("Từ Bi (Merciful Guard)", [("khi_huyet_pct", [], 2.5)]),
                    ("Hóa Giải (Soften the Blow)", [("body_shield_pct", [], 2.0), ("healing_taken_pct", [], 1.0)]),
                    ("Nhân Tâm (Humane Heart)", [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Thượng Thiên Hiếu Sinh (Heaven Cherishes Life)", "Heaven Cherishes Life", "major",
                             "While above 50% HP, reduce incoming damage by 15% and gain +12% status resist."),
                "minors": [
                    eff("Không Tranh Sát (Unwilling to Slay)", "Unwilling to Slay", "minor", "Reduce incoming damage by 6%."),
                    eff("Giữ Mạng (Preserve the Living)", "Preserve the Living", "minor", "+10% status resist."),
                ],
            },
            {
                "id": "truong_sinh", "name": "Trường Sinh", "gloss": "Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Diên Niên (Extended Years)", [("lifespan_pct", [], 2.5)]),
                    ("Cố Bản (Anchor the Root)", [("khi_huyet_pct", [], 2.5)]),
                    ("Trường Cửu (Lasting Breath)", [("lifespan_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Tục Mệnh Diên Niên (Extend the Mortal Thread)", "Extend the Mortal Thread", "major",
                             "Once per fight, refuse defeat at 0 HP and recover 20% max HP plus a 10% max HP shield."),
                "minors": [
                    eff("Khí Huyết Dồi Dào (Abundant Blood)", "Abundant Blood", "minor", "Gain +12% heal cap."),
                    eff("Nhịp Sống Dai (Tenacious Pulse)", "Tenacious Pulse", "minor", "Every 5 pulses heal 3% max HP."),
                ],
            },
        ],
        "capstones": [
            cap("tran_sinh", "Cam Lộ Hộ Thân (Overflowing Dew Bastion)", "Overflowing Dew Bastion", "keystone",
                "On heal overflow, gain an 8% max HP shield and +10% resist for 4 s (once per 2 s).",
                "Your direct damage dealt is reduced by 15%."),
            cap("bat_sat", "Hiếu Sinh Bất Sát Giới (Vow of Non-Slaughter)", "Vow of Non-Slaughter", "keystone",
                "Take 18% less damage from all sources and gain +20% healing taken.",
                "Your critical damage multiplier is reduced by 30%."),
            cap("truong_sinh", "Nghịch Thiên Tục Mệnh (Refuse the Final Breath)", "Refuse the Final Breath", "keystone",
                "Once per fight, refuse defeat with 30% max HP, cleanse all debuffs, and gain a 15% max HP shield.",
                "Your art cost reduction is lowered by 15%."),
        ],
    },

    # ------------------------------------------------------------------
    # 171. Trung Nghĩa Đạo — Way of Loyalty & Honor (life)
    # ------------------------------------------------------------------
    {
        "id": "trung_nghia",
        "name": "Trung Nghĩa Đạo",
        "title": "Đan Tâm Chiếu Hãn Thanh",
        "gloss": "Way of Loyalty & Honor",
        "summary": "Steadfast companion guard, righteous counter-strikes when struck, and an unyielding oath of honor.",
        "category": "life",
        "accent": "#D9534F",
        "req": {},
        "silhouette": "sil_trung_nghia",
        "road_name": "Nghĩa Đảm Lộ",
        "road_spec": [("companion_power_pct", [], 2.0)],
        "start_name": "Ngộ Nghĩa (First Glimpse of Loyalty & Honor)",
        "theme_stats": [
            "companion_power_pct", "companion_health_pct", "companion_speed_pct", "block_rating",
            "defense_pct", "attack_pct", "dao_tam", "khi_huyet_pct",
        ],
        "facets": [
            {
                "id": "dong_tam", "name": "Đồng Tâm", "gloss": "Shared Heart",
                "small_name": "Đồng Khí", "small": [("companion_power_pct", [], 1.5), ("companion_speed_pct", [], 1.5)],
                "notables": [
                    ("Hợp Lực (United Might)", [("companion_power_pct", [], 2.5)]),
                    ("Kề Vai (Shoulder to Shoulder)", [("companion_speed_pct", [], 2.5)]),
                    ("Đồng Hành (Shared Stride)", [("companion_health_pct", [], 1.5), ("companion_power_pct", [], 1.5)]),
                ],
                "major": eff("Đồng Sinh Cộng Tử (Live and Die Together)", "Live and Die Together", "major",
                             "Your companions gain +18% power and +12% speed."),
                "minors": [
                    eff("Hô Ứng (Call and Answer)", "Call and Answer", "minor", "+12% companion power."),
                    eff("Giữ Nhịp Chung (Shared Cadence)", "Shared Cadence", "minor", "+10% companion speed."),
                ],
            },
            {
                "id": "ho_chu", "name": "Hộ Chủ", "gloss": "Guardian Oath",
                "small_name": "Hộ Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Che Chở (Shield the Ally)", [("block_rating", [], 2.5)]),
                    ("Giáp Trung Thành (Loyal Plate)", [("defense_pct", [], 2.5)]),
                    ("Hộ Giá (Stand Guard)", [("block_rating", [], 1.5), ("companion_health_pct", [], 1.5)]),
                ],
                "major": eff("Trung Thần Hộ Giá (Loyal Guardian)", "Loyal Guardian", "major",
                             "Gain +15 block; whenever you block an attack, heal 2% max HP (once per 1.5 s)."),
                "minors": [
                    eff("Đỡ Đòn (Take the Blow)", "Take the Blow", "minor", "+10 block."),
                    eff("Vững Vàng (Stand Firm)", "Stand Firm", "minor", "+10% defense."),
                ],
            },
            {
                "id": "nghia_phan", "name": "Nghĩa Phẫn", "gloss": "Righteous Counter",
                "small_name": "Phẫn Khí", "small": [("attack_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Phản Kích (Strike Back)", [("attack_pct", [], 2.5)]),
                    ("Không Lùi (Never Yield)", [("block_rating", [], 2.0), ("attack_pct", [], 1.0)]),
                    ("Nghĩa Dũng (Righteous Valor)", [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Kiến Nghĩa Dũng Vi (Step Up for Honor)", "Step Up for Honor", "major",
                             "When you are hit, immediately launch a counter hit (0.45 coefficient, once per 1.8 s)."),
                "minors": [
                    eff("Trả Đủ (Answer in Kind)", "Answer in Kind", "minor", "When you block, deal 10% return damage."),
                    eff("Uy Nghiêm (Stern Bearing)", "Stern Bearing", "minor", "+8% attack."),
                ],
            },
            {
                "id": "chinh_khi", "name": "Chính Khí", "gloss": "Upright Spirit",
                "small_name": "Chính Khí", "small": [("dao_tam", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Hạo Nhiên (Upright Aura)", [("dao_tam", [], 2.5)]),
                    ("Quang Minh (Open Duel)", [("attack_pct", [], 2.5)]),
                    ("Bất Khuất Tâm (Unbent Spirit)", [("dao_tam", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hạo Nhiên Chính Khí (Righteous Aura)", "Righteous Aura", "major",
                             "Gain +15% attack and +15% status resist."),
                "minors": [
                    eff("Trọng Nghĩa Khinh Tài (Honor Over Gold)", "Honor Over Gold", "minor", "Earn +10% goodwill when aiding allies and sect companions."),
                    eff("Chính Trực (Straightforward)", "Straightforward", "minor", "+10% resist."),
                ],
            },
            {
                "id": "the_uoc", "name": "Thệ Ước", "gloss": "Unbroken Vow",
                "small_name": "Thệ Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Lời Thề Sắt (Iron Oath)", [("khi_huyet_pct", [], 2.5)]),
                    ("Tử Thủ (Hold to the End)", [("defense_pct", [], 2.0), ("block_rating", [], 1.0)]),
                    ("Đồng Cam (Share the Burden)", [("companion_health_pct", [], 2.0), ("dao_tam", [], 1.0)]),
                ],
                "major": eff("Thiết Huyết Đan Tâm (Iron-Blooded Oath)", "Iron-Blooded Oath", "major",
                             "While below 50% HP, gain +20 block and +15% attack."),
                "minors": [
                    eff("Giữ Lời (Keep the Word)", "Keep the Word", "minor", "While below 50% HP, gain +12% status resist."),
                    eff("Huyết Thệ (Crimson Vow)", "Crimson Vow", "minor", "On fight start, gain a 6% max HP shield."),
                ],
            },
        ],
        "capstones": [
            cap("dong_tam", "Kết Nghĩa Kim Lan (Sworn Brothers in Arms)", "Sworn Brothers in Arms", "keystone",
                "Gain +30% companion power and +20% companion speed.",
                "Your solo evade is reduced by 12%."),
            cap("nghia_phan", "Nghĩa Phẫn Phản Kích (Righteous Retribution)", "Righteous Retribution", "keystone",
                "Whenever you are hit or block, fire a counter hit (0.50 coefficient, once per 1.0 s) that deals +20% more damage.",
                "Your evade is reduced by 15%."),
            cap("the_uoc", "Đan Tâm Chiếu Hãn Thanh (Oath Unbroken Until Death)", "Oath Unbroken Until Death", "keystone",
                "While below 45% HP, gain Unmoved status and take 25% less damage.",
                "You cannot escape from combat (-100% escape)."),
        ],
    },

    # ------------------------------------------------------------------
    # 172. Phù Du Đạo — Way of the Mayfly (life)
    # ------------------------------------------------------------------
    {
        "id": "phu_du",
        "name": "Phù Du Đạo",
        "title": "Triêu Sinh Mộ Tử",
        "gloss": "Way of the Mayfly",
        "summary": "Dazzling explosive opening-seconds brilliance that races against the clock before fading.",
        "category": "life",
        "accent": "#E8C547",
        "req": {},
        "silhouette": "sil_phu_du",
        "road_name": "Triêu Lộ Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Phù Du (First Glimpse of the Mayfly)",
        "theme_stats": [
            "basic_speed_pct", "art_speed_pct", "crit_chance_pct", "crit_damage_pct",
            "attack_pct", "evade_pct", "escape_pct", "travel_speed_pct",
        ],
        "facets": [
            {
                "id": "trieu_sinh", "name": "Triêu Sinh", "gloss": "Dawn-Born",
                "small_name": "Triêu Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Bình Minh (First Light)", [("basic_speed_pct", [], 2.5)]),
                    ("Khởi Thủ Nhanh (Swift Opening)", [("art_speed_pct", [], 2.5)]),
                    ("Tia Nắng Đầu (Early Ray)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Triêu Sinh Mộ Tử (Born at Dawn)", "Born at Dawn", "major",
                             "At fight start, gain +30% opening haste and +20% critical chance for 6 s."),
                "minors": [
                    eff("Đánh Phủ Đầu (Opening Strike)", "Opening Strike", "minor", "+15% opening haste."),
                    eff("Lóe Sáng (First Flash)", "First Flash", "minor", "+6% critical chance."),
                ],
            },
            {
                "id": "quang_huy", "name": "Quang Huy", "gloss": "Fleeting Radiance",
                "small_name": "Quang Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Chói Lòa (Dazzling)", [("crit_damage_pct", [], 2.5)]),
                    ("Điểm Sáng (Bright Edge)", [("crit_chance_pct", [], 2.0), ("attack_pct", [], 1.0)]),
                    ("Hào Quang Ngắn (Brief Halo)", [("crit_damage_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Phù Du Tỏa Sáng (Mayfly Radiance)", "Mayfly Radiance", "major",
                             "Deal +25% critical damage multiplier and +12% more damage on crits."),
                "minors": [
                    eff("Tia Chớp (Spark)", "Spark", "minor", "+15% critical damage multiplier."),
                    eff("Ánh Rực (Bright Flare)", "Bright Flare", "minor", "+8% attack."),
                ],
            },
            {
                "id": "vu_diep", "name": "Vũ Điệp", "gloss": "Ephemeral Wings",
                "small_name": "Điệp Khí", "small": [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Cánh Mỏng (Gossamer Wing)", [("evade_pct", [], 2.5)]),
                    ("Thoát Nhanh (Dart Away)", [("escape_pct", [], 2.5)]),
                    ("Lướt Gió (Skim the Breeze)", [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Phiêu Diêu Nhất Thuấn (Fleeting Flutter)", "Fleeting Flutter", "major",
                             "Gain +12% evade and +15% basic speed."),
                "minors": [
                    eff("Bay Thoáng (Brief Flight)", "Brief Flight", "minor", "+6% evade."),
                    eff("Lướt Đường Xa (Swift Wing)", "Swift Wing", "minor", "+10% travel speed on the world map."),
                ],
            },
            {
                "id": "chay_thoi", "name": "Chạy Thời", "gloss": "Racing the Clock",
                "small_name": "Thời Khí", "small": [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Tranh Từng Giây (Seize Every Moment)", [("art_speed_pct", [], 2.5)]),
                    ("Dốc Sức (All Out)", [("attack_pct", [], 2.5)]),
                    ("Nhịp Gấp (Urgent Cadence)", [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tranh Phân Đoạt Miểu (Race Against Time)", "Race Against Time", "major",
                             "Each of your first 6 pulses grants 1 Flash stack (+5% attack, cap 6)."),
                "minors": [
                    eff("Gấp Gáp (Urgent)", "Urgent", "minor", "+10% art speed."),
                    eff("Không Chờ Đợi (No Waiting)", "No Waiting", "minor", "+10% basic speed."),
                ],
            },
            {
                "id": "tan_hoa", "name": "Tàn Hoa", "gloss": "Falling Blossom",
                "small_name": "Tàn Khí", "small": [("crit_damage_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Rực Rỡ Cuối (Final Glow)", [("crit_damage_pct", [], 2.5)]),
                    ("Tàn Ảnh (Afterimage)", [("evade_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Đoạn Tuyệt (Last Spark)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)]),
                ],
                "major": eff("Hồi Quang Phản Chiếu (Final Radiance)", "Final Radiance", "major",
                             "When dropping below 30% HP, gain +30% art speed and +25% critical chance for 5 s (once per fight)."),
                "minors": [
                    eff("Cháy Hết Mình (Flare to Ash)", "Flare to Ash", "minor", "+10% critical damage multiplier."),
                    eff("Thoát Thân (Fleeting Escape)", "Fleeting Escape", "minor", "+12% escape."),
                ],
            },
        ],
        "capstones": [
            cap("trieu_sinh", "Triêu Lộ Nhất Thuấn (Brilliance of a Single Dawn)", "Brilliance of a Single Dawn", "keystone",
                "Gain +45% opening haste and +30% more damage during the opening window.",
                "Your resist is reduced by 15%."),
            cap("quang_huy", "Phần Thân Phù Du (Burn the Candle at Both Ends)", "Burn the Candle at Both Ends", "keystone",
                "Gain +35% critical damage multiplier and +20% critical chance.",
                "You take 15% more damage from all sources."),
            cap("tan_hoa", "Phù Du Tuyệt Sáng (Last Flash of the Mayfly)", "Last Flash of the Mayfly", "keystone",
                "When dropping below 35% HP, gain Sure Crit and +35% basic speed for 3 s (once per fight).",
                "Your healing taken is reduced by 25%."),
        ],
    },

    # ------------------------------------------------------------------
    # 173. Tang Thương Đạo — Way of Worldly Vicissitudes (life)
    # ------------------------------------------------------------------
    {
        "id": "tang_thuong",
        "name": "Tang Thương Đạo",
        "title": "Thương Hải Tang Điền",
        "gloss": "Way of Worldly Vicissitudes",
        "summary": "Weathered elder resilience that grows stronger as rounds wear on and scars deepen.",
        "category": "life",
        "accent": "#8B7D6B",
        "req": {},
        "silhouette": "sil_tang_thuong",
        "road_name": "Tang Hải Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Tang Thương (First Glimpse of Vicissitudes)",
        "theme_stats": [
            "defense_pct", "resist_pct", "khi_huyet_pct", "health_regen_pct",
            "status_resist_pct", "timer_resist_pct", "attack_pct", "lifespan_pct",
        ],
        "facets": [
            {
                "id": "phong_suong", "name": "Phong Sương", "gloss": "Wind and Frost",
                "small_name": "Sương Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Da Sạm Nắng (Weathered Skin)", [("defense_pct", [], 2.5)]),
                    ("Chịu Sương Gió (Frost-Tested)", [("resist_pct", [], 2.5)]),
                    ("Thân Già Cứng (Hardened Frame)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Kinh Lịch Phong Sương (Weathered by Frost)", "Weathered by Frost", "major",
                             "Gain +15% defense and +15% resist."),
                "minors": [
                    eff("Áo Bạc Màu (Faded Cloak)", "Faded Cloak", "minor", "+10% defense."),
                    eff("Không Sợ Lạnh (Unbothered by Cold)", "Unbothered by Cold", "minor", "+10% resist."),
                ],
            },
            {
                "id": "bien_hai", "name": "Biển Hải", "gloss": "Seas to Mulberry Fields",
                "small_name": "Hải Khí", "small": [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Năm Tháng Tích Tụ (Years Accumulated)", [("khi_huyet_pct", [], 2.5)]),
                    ("Sức Lão Thành (Seasoned Force)", [("attack_pct", [], 2.5)]),
                    ("Trường Kỳ (Long Horizon)", [("defense_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tang Điền Thương Hải (Seas and Mulberries)", "Seas and Mulberries", "major",
                             "Every 2 pulses gain 1 Age stack (+3% defense and +3% more damage, cap 10)."),
                "minors": [
                    eff("Chậm Mà Chắc (Epochal Patience)", "Epochal Patience", "minor", "Every 3 pulses gain +4% resist (stacks up to 4 times)."),
                    eff("Gốc Già Vững (Deep Elder Root)", "Deep Elder Root", "minor", "+8% defense."),
                ],
            },
            {
                "id": "thuong_tich", "name": "Thương Tích", "gloss": "Old Scars",
                "small_name": "Thương Khí", "small": [("health_regen_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Vết Sẹo Cũ (Old Scar)", [("attack_pct", [], 2.5)]),
                    ("Hồi Sức (Second Wind)", [("health_regen_pct", [], 2.5)]),
                    ("Sống Sót (Survivor)", [("khi_huyet_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Bách Chiến Dư Sinh (Scarred Survivor)", "Scarred Survivor", "major",
                             "While below 50% HP, take 25% less damage and gain +20% attack."),
                "minors": [
                    eff("Cắn Răng Chịu (Bite Through Pain)", "Bite Through Pain", "minor", "While below 50% HP, gain +12% resist."),
                    eff("Vết Thương Lành (Healed Scars)", "Healed Scars", "minor", "+10% health regen."),
                ],
            },
            {
                "id": "nhan_nai", "name": "Nhẫn Nại", "gloss": "Patient Endurance",
                "small_name": "Nhẫn Khí", "small": [("status_resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Nhẫn Nhịn (Forbearance)", [("status_resist_pct", [], 2.5)]),
                    ("Chịu Thời Gian (Outlast the Clock)", [("timer_resist_pct", [], 2.5)]),
                    ("Tâm Bất Động (Unruffled Heart)", [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Trầm Tĩnh Thủ Thành (Patient Bastion)", "Patient Bastion", "major",
                             "Gain +20% timer resist and +20% status resist."),
                "minors": [
                    eff("Đợi Thời Cơ (Bide One's Time)", "Bide One's Time", "minor", "+12% timer resist."),
                    eff("Không Hoảng Loạn (Unshaken)", "Unshaken Resolve", "minor", "+10% status resist."),
                ],
            },
            {
                "id": "di_lao", "name": "Di Lão", "gloss": "Elder Wisdom",
                "small_name": "Lão Khí", "small": [("lifespan_pct", [], 1.5), ("health_regen_pct", [], 1.0)],
                "notables": [
                    ("Tuổi Thọ Dài (Long Years)", [("lifespan_pct", [], 2.5)]),
                    ("Dưỡng Lão (Elder Care)", [("health_regen_pct", [], 2.5)]),
                    ("Lão Luyện (Seasoned Craft)", [("defense_pct", [], 1.5), ("lifespan_pct", [], 1.5)]),
                ],
                "major": eff("Dư Uy Bất Tuyệt (Enduring Might)", "Enduring Might", "major",
                             "Every 5 hits you take, heal 4% max HP and gain +10% attack for 4 s."),
                "minors": [
                    eff("Lão Thành Trì Trọng (Elder's Counsel)", "Elder's Counsel", "minor", "Gain +10% goodwill when advising younger cultivators in social encounters."),
                    eff("Bền Bỉ Tới Già (Steady to the End)", "Steady to the End", "minor", "+10% healing taken."),
                ],
            },
        ],
        "capstones": [
            cap("bien_hai", "Thương Hải Tang Điền (Seas Become Mulberry Fields)", "Seas Become Mulberry Fields", "keystone",
                "Every pulse grants 1 Vicissitude stack (+2% more damage and +2% resist, cap 15 stacks).",
                "Your basic speed is reduced by 10%."),
            cap("thuong_tich", "Tuế Hàn Tùng Bách (Weathered Pine in Winter)", "Weathered Pine in Winter", "keystone",
                "While below 50% HP, gain Unmoved status, take 30% less damage, and gain +25% healing taken.",
                "Your critical chance is reduced by 15%."),
            cap("di_lao", "Bách Chiến Lão Tướng (Veteran of a Hundred Battles)", "Veteran of a Hundred Battles", "keystone",
                "No single hit you take can exceed 22% of your max HP.",
                "Your evade is reduced by 20%."),
        ],
    },

    # ------------------------------------------------------------------
    # 174. Độ Thế Đạo — Way of World-Deliverance (life)
    # ------------------------------------------------------------------
    {
        "id": "do_the",
        "name": "Độ Thế Đạo",
        "title": "Phổ Độ Chúng Sinh",
        "gloss": "Way of World-Deliverance",
        "summary": "Purifies corrupted ticks, cleanses ailments, and radiates protective benevolence.",
        "category": "life",
        "accent": "#F0E68C",
        "req": {},
        "silhouette": "sil_do_the",
        "road_name": "Độ Thế Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Ngộ Độ Thế (First Glimpse of Deliverance)",
        "theme_stats": [
            "status_resist_pct", "healing_pct", "resist_pct", "soul_res_pct",
            "tam_ma_resist_pct", "linh_luc_regen_pct", "dao_tam", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "tinh_hoa", "name": "Tịnh Hóa", "gloss": "Purification",
                "small_name": "Tịnh Khí", "small": [("healing_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Tẩy Trần (Wash Away Dust)", [("status_resist_pct", [], 3.0)]),
                    ("Cam Tuyền (Pure Spring)", [("healing_pct", [], 3.0)]),
                    ("Thanh Tịnh (Spotless)", [("dao_tam", [], 2.0), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Phổ Độ Chúng Sinh (Universal Deliverance)", "Universal Deliverance", "major",
                             "Every 4 pulses cleanse 1 debuff and heal 2.5% max HP."),
                "minors": [
                    eff("Rửa Sạch (Cleanse the Taint)", "Cleanse the Taint", "minor", "+10% status resist."),
                    eff("Giọt Tịnh Thủy (Drop of Pure Water)", "Drop of Pure Water", "minor", "+10% healing dealt."),
                ],
            },
            {
                "id": "giai_doc", "name": "Giải Độc", "gloss": "Purging Corruption",
                "small_name": "Giải Khí", "small": [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Trừ Độc (Purge Venom)", [("resist_pct", [], 3.0)]),
                    ("Hóa Ách (Dissolve Bane)", [("status_resist_pct", [], 3.0)]),
                    ("Chặn Trọc (Block Corruption)", [("ward_efficiency_pct", [], 2.0), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tiêu Tai Giải Ách (Dispel Calamity)", "Dispel Calamity", "major",
                             "Gain +20% tick block against periodic damage and +15% status resist."),
                "minors": [
                    eff("Chắn Độc Khí (Ward Against Miasma)", "Ward Against Miasma", "minor", "+12% tick block."),
                    eff("Giải Trọc (Clear the Miasma)", "Clear the Miasma", "minor", "+10% resist."),
                ],
            },
            {
                "id": "tu_quang", "name": "Từ Quang", "gloss": "Radiant Benevolence",
                "small_name": "Quang Khí", "small": [("resist_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Hộ Hồn Quang (Soul-Guarding Light)", [("soul_res_pct", [], 3.0)]),
                    ("Từ Tráo (Merciful Ward)", [("ward_efficiency_pct", [], 3.0)]),
                    ("Chiếu Sáng (Gentle Radiance)", [("tam_ma_resist_pct", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Từ Bi Quang Chiếu (Radiant Benevolence)", "Radiant Benevolence", "major",
                             "Gain +20% soul resist and +15% ward power."),
                "minors": [
                    eff("Ánh Lành (Benign Light)", "Benign Light", "minor", "+12% soul resist."),
                    eff("Vòng Quang (Halo Ward)", "Halo Ward", "minor", "+12% ward power."),
                ],
            },
            {
                "id": "cuu_do", "name": "Cứu Độ", "gloss": "Deliverance",
                "small_name": "Độ Khí", "small": [("resist_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Tiếp Khí (Renew Breath)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tịnh Ma (Quell Inner Demons)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Thiện Nguyện (Goodwill)", [("dao_tam", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Hóa Giải Oán Khí (Transform Affliction)", "Transform Affliction", "major",
                             "When a foe applies a status to you, restore 4% max linh lực and gain 1 Grace stack (+4% healing, cap 5, once per 2 s)."),
                "minors": [
                    eff("Thiện Duyên Độ Thế (Shrine Blessings)", "Shrine Blessings", "minor", "At world shrines, receive +15% blessing potency and lower tâm ma."),
                    eff("Nguồn Linh Thanh (Pure Spirit Well)", "Pure Spirit Well", "minor", "+10% linh lực regen."),
                ],
            },
            {
                "id": "vien_man", "name": "Viên Mãn", "gloss": "Serene Completion",
                "small_name": "Viên Khí", "small": [("resist_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Tâm Viên (Whole Heart)", [("dao_tam", [], 3.0)]),
                    ("An Tường (Serene Grace)", [("resist_pct", [], 2.5), ("ward_efficiency_pct", [], 1.5)]),
                    ("Vô Ưu (Untroubled)", [("status_resist_pct", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Kim Thân Độ Thế (Golden Body of Deliverance)", "Golden Body of Deliverance", "major",
                             "Whenever you cleanse a debuff, gain a 5% max HP shield for 4 s (once per 2 s)."),
                "minors": [
                    eff("Viên Dung (Harmonious)", "Harmonious", "minor", "+10% resist."),
                    eff("Thân Thanh Tịnh (Pure Frame)", "Pure Frame", "minor", "Every 5 pulses gain a 4% max HP ward shield for 3 s."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_hoa", "Tịnh Liên Độ Thế (Lotus of Pure Deliverance)", "Lotus of Pure Deliverance", "keystone",
                "Every 2 pulses cleanse 1 debuff and heal 3% max HP.",
                "Your attack is reduced by 15%."),
            cap("giai_doc", "Hóa Độc Vi Cam Lộ (Turn Poison into Nectar)", "Turn Poison into Nectar", "keystone",
                "Convert 25% of incoming tick damage into healing and gain +20% tick block.",
                "Your critical chance is reduced by 15%."),
            cap("vien_man", "Phật Quang Phổ Chiếu (Radiant Halo of Salvation)", "Radiant Halo of Salvation", "keystone",
                "Gain +25% soul resist, +20% status resist, and immunity to Silence.",
                "Your pierce is reduced by 20%."),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("can_cu", "Water Pierces Stone"), ("phu_du", "Burn the Candle at Both Ends")),
    (("thuan_phac", "Uncarved Block Supremacy"), ("do_the", "Lotus of Pure Deliverance")),
    (("tich_tinh", "Domain of Absolute Stillness"), ("phu_du", "Brilliance of a Single Dawn")),
    (("hieu_sinh", "Vow of Non-Slaughter"), ("trung_nghia", "Righteous Retribution")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 167. can_cu ===
    "Small Steps Make Greatness": _dao_eff(
        "can_cu",
        "Every 5 basic hits you land grant +5% attack and +4% basic speed (stacks up to 5 times).",
        [
            {"id": "eff:Small Steps Make Greatness hit", "on": "hit_landed",
             "do": [{"counter": {"id": "can_cu_step_cnt", "add": 1}}]},
            {"id": "eff:Small Steps Make Greatness proc", "on": "hit_landed",
             "if": [{"read": "own.counter.can_cu_step_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "can_cu_step_cnt", "set": 0}},
                    {"counter": {"id": "can_cu_step_stacks", "add": 1}}]},
            {"id": "eff:Small Steps Make Greatness mod", "on": "always",
             "scale": {"read": "own.counter.can_cu_step_stacks", "per": 1, "cap": 5},
             "do": [{"mod": {"dmg_more": 5, "basic_speed": 4}}]},
        ],
        counters=[{"id": "can_cu_step_cnt", "cap": 5}, {"id": "can_cu_step_stacks", "cap": 5, "growing": True}],
    ),
    "One Step Daily": _dao_eff(
        "can_cu",
        "+8% basic speed.",
        [{"id": "eff:One Step Daily", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Steady Rhythm": _dao_eff(
        "can_cu",
        "+6% attack.",
        [{"id": "eff:Steady Rhythm", "on": "always", "do": [{"mod": {"dmg_more": 6}}]}],
    ),
    "Unbroken Effort": _dao_eff(
        "can_cu",
        "Each hit landed grants 1 Diligence stack (+3% damage dealt, cap 5); missing resets 2 stacks.",
        [
            {"id": "eff:Unbroken Effort add", "on": "hit_landed",
             "do": [{"counter": {"id": "can_cu_diligence", "add": 1}}]},
            {"id": "eff:Unbroken Effort miss", "on": "was_evaded",
             "do": [{"counter": {"id": "can_cu_diligence", "add": -2}}]},
            {"id": "eff:Unbroken Effort mod", "on": "always",
             "scale": {"read": "own.counter.can_cu_diligence", "per": 1, "cap": 5},
             "do": [{"mod": {"dmg_more": 3}}]},
        ],
        counters=[{"id": "can_cu_diligence", "cap": 8, "growing": True}],
    ),
    "Diligent Errands": _world_eff(
        "can_cu",
        "+15% mission income.",
        "missions",
    ),
    "Untiring Frame": _dao_eff(
        "can_cu",
        "+8% health regen.",
        [{"id": "eff:Untiring Frame", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Disciplined Resolve": _dao_eff(
        "can_cu",
        "While above 50% HP, gain +12% accuracy and +10% status resist.",
        [{"id": "eff:Disciplined Resolve", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"acc": 12, "status_resist": 10}}]}],
    ),
    "Measured Strike": _dao_eff(
        "can_cu",
        "+10% accuracy.",
        [{"id": "eff:Measured Strike", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Keep the Rule": _dao_eff(
        "can_cu",
        "+12% timer resist.",
        [{"id": "eff:Keep the Rule", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Drip Pierces Stone": _dao_eff(
        "can_cu",
        "Every 3 pulses restore 2.5% max linh lực and gain +6% basic speed for 3 s.",
        [
            {"id": "eff:Drip Pierces Stone cnt", "on": "pulse",
             "do": [{"counter": {"id": "can_cu_drip_cnt", "add": 1}}]},
            {"id": "eff:Drip Pierces Stone proc", "on": "pulse",
             "if": [{"read": "own.counter.can_cu_drip_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "can_cu_drip_cnt", "set": 0}},
                    {"gain_qi": {"share_max": 0.025}},
                    {"mod": {"basic_speed": 6, "for": 3}}]},
        ],
        counters=[{"id": "can_cu_drip_cnt", "cap": 3}],
    ),
    "Even Breathing": _dao_eff(
        "can_cu",
        "+10% linh lực regen.",
        [{"id": "eff:Even Breathing", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Nightly Reflection": _dao_eff(
        "can_cu",
        "+8% health regen increase.",
        [{"id": "eff:Nightly Reflection", "on": "always", "do": [{"mod": {"hregen_inc": 8}}]}],
    ),
    "Heaven Rewards Diligence": _dao_eff(
        "can_cu",
        "When your attack is blocked or evaded, gain +15% accuracy and +8% pierce on your next hit.",
        [{"id": "eff:Heaven Rewards Diligence", "on": "was_evaded",
          "do": [{"mod": {"acc": 15, "pierce": 8, "for": 1}}]}],
    ),
    "Never Discouraged": _dao_eff(
        "can_cu",
        "When evaded, restore 2% max linh lực (once per 2 s).",
        [{"id": "eff:Never Discouraged", "on": "was_evaded", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share_max": 0.02}}]}],
    ),
    "Grind Iron to Needle": _dao_eff(
        "can_cu",
        "+8% basic attack power.",
        [{"id": "eff:Grind Iron to Needle", "on": "always", "do": [{"mod": {"basic_coef": 8}}]}],
    ),
    "Diligence Outlasts Genius": _dao_eff(
        "can_cu",
        "Basic hits gain +4% more damage per Diligence stack (cap 8 stacks). Your art speed is reduced by 15%.",
        [
            {"id": "eff:Diligence Outlasts Genius scale", "on": "always",
             "scale": {"read": "own.counter.can_cu_diligence", "per": 1, "cap": 8},
             "do": [{"mod": {"dmg_more": 4}}]},
            {"id": "eff:Diligence Outlasts Genius pen", "on": "always",
             "do": [{"mod": {"art_speed": -15}}]},
        ],
    ),
    "Water Pierces Stone": _dao_eff(
        "can_cu",
        "Every 10th hit you land ignores block and deals +40% more damage. Your critical chance is capped at 0% (cannot crit).",
        [
            {"id": "eff:Water Pierces Stone cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "can_cu_stone_cnt", "add": 1}}]},
            {"id": "eff:Water Pierces Stone proc", "on": "hit_landed",
             "if": [{"read": "own.counter.can_cu_stone_cnt", "op": ">=", "value": 10}],
             "do": [{"counter": {"id": "can_cu_stone_cnt", "set": 0}},
                    {"mod": {"ignore_block": 1, "dmg_more": 40, "for": 1}}]},
            {"id": "eff:Water Pierces Stone cap", "on": "always",
             "do": [{"mod": {"crit_cap_to": 0}}]},
        ],
        counters=[{"id": "can_cu_stone_cnt", "cap": 10}],
    ),
    "Honest Labor's Harvest": _dao_eff(
        "can_cu",
        "Gain +25% mission income and +12% basic speed in combat. You cannot gain linh lực on hit.",
        [{"id": "eff:Honest Labor's Harvest", "on": "always",
          "do": [{"mod": {"basic_speed": 12, "no_gain_on_hit": 1}}]}],
    ),

    # === 168. thuan_phac ===
    "Great Skill Seems Clumsy": _dao_eff(
        "thuan_phac",
        "Gain +20% basic attack power and +10% attack.",
        [{"id": "eff:Great Skill Seems Clumsy", "on": "always",
          "do": [{"mod": {"basic_coef": 20, "dmg_more": 10}}]}],
    ),
    "Straight Strike": _dao_eff(
        "thuan_phac",
        "+12% basic attack power.",
        [{"id": "eff:Straight Strike", "on": "always", "do": [{"mod": {"basic_coef": 12}}]}],
    ),
    "Steady Grip": _dao_eff(
        "thuan_phac",
        "+8% accuracy.",
        [{"id": "eff:Steady Grip", "on": "always", "do": [{"mod": {"acc": 8}}]}],
    ),
    "Shed Ornament for Substance": _dao_eff(
        "thuan_phac",
        "Deal +20% more damage while you have no active elemental buffs.",
        [{"id": "eff:Shed Ornament for Substance", "on": "always",
          "if": [{"read": "own.buff_elements", "op": "==", "value": 0}],
          "do": [{"mod": {"dmg_more": 20}}]}],
    ),
    "No Borrowed Colors": _dao_eff(
        "thuan_phac",
        "+10% damage dealt on basic hits.",
        [{"id": "eff:No Borrowed Colors", "on": "always", "do": [{"mod": {"basic_coef": 10}}]}],
    ),
    "True Frame": _dao_eff(
        "thuan_phac",
        "+8% attack.",
        [{"id": "eff:True Frame", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "One Blade Straight In": _dao_eff(
        "thuan_phac",
        "Your basic hits gain +15% pierce and +12% critical chance.",
        [{"id": "eff:One Blade Straight In", "on": "always",
          "do": [{"mod": {"pierce": 15, "crit": 12}}]}],
    ),
    "One Mastered Move": _dao_eff(
        "thuan_phac",
        "+8% pierce.",
        [{"id": "eff:One Mastered Move", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Tight Form": _dao_eff(
        "thuan_phac",
        "+8% basic speed.",
        [{"id": "eff:Tight Form", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Unbroken Substance": _dao_eff(
        "thuan_phac",
        "Gain +15% defense and +15% status resist.",
        [{"id": "eff:Unbroken Substance", "on": "always",
          "do": [{"mod": {"dampen_taken": 15, "status_resist": 15}}]}],
    ),
    "Honest Forging": _world_eff(
        "thuan_phac",
        "Refining gear yields +8% success rate through steady hammering.",
        "refining",
    ),
    "Sturdy Body": _dao_eff(
        "thuan_phac",
        "+10% defense.",
        [{"id": "eff:Sturdy Body", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Return to the Uncarved": _dao_eff(
        "thuan_phac",
        "When struck by a foe art, cleanse 1 debuff and heal 2.5% max HP (once per 4 s).",
        [{"id": "eff:Return to the Uncarved", "on": "foe_art_fired", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"count": 1}}, {"heal": {"share_max": 0.025}}]}],
    ),
    "See Through Show": _dao_eff(
        "thuan_phac",
        "+10% resist.",
        [{"id": "eff:See Through Show", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Plain Composure": _dao_eff(
        "thuan_phac",
        "+8% soul resist.",
        [{"id": "eff:Plain Composure", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Uncarved Block Supremacy": _dao_eff(
        "thuan_phac",
        "Gain +45% basic attack power and +15% basic speed. Your art speed is reduced by 40%.",
        [{"id": "eff:Uncarved Block Supremacy", "on": "always",
          "do": [{"mod": {"basic_coef": 45, "basic_speed": 15, "art_speed": -40}}]}],
    ),
    "Void of Ornament": _dao_eff(
        "thuan_phac",
        "Deal +30% more damage and take 12% less damage while you have no active elemental buffs. Your elemental buff duration is reduced by 50%.",
        [
            {"id": "eff:Void of Ornament active", "on": "always",
             "if": [{"read": "own.buff_elements", "op": "==", "value": 0}],
             "do": [{"mod": {"dmg_more": 30, "dampen_taken": 12}}]},
            {"id": "eff:Void of Ornament pen", "on": "always",
             "do": [{"mod": {"stack_dur": -50}}]},
        ],
    ),
    "Plain Fist Breaks Artifice": _dao_eff(
        "thuan_phac",
        "Your basic hits strip 1 buff from the foe (once per 2.5 s) and deal +15% more damage against buffed foes. Your art cost reduction is lowered by 15%.",
        [
            {"id": "eff:Plain Fist Breaks Artifice strip", "on": "hit_landed", "limit": {"cooldown": 2.5},
             "do": [{"strip": {"target": "foe", "count": 1}}]},
            {"id": "eff:Plain Fist Breaks Artifice dmg", "on": "always",
             "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Plain Fist Breaks Artifice pen", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),

    # === 169. tich_tinh ===
    "Still Water Quietude": _dao_eff(
        "tich_tinh",
        "Take 10% less damage and gain +15% timer resist.",
        [{"id": "eff:Still Water Quietude", "on": "always",
          "do": [{"mod": {"dampen_taken": 10, "timer_resist": 15}}]}],
    ),
    "Flat Lake": _dao_eff(
        "tich_tinh",
        "+10% resist.",
        [{"id": "eff:Flat Lake", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Unrushed Pulse": _dao_eff(
        "tich_tinh",
        "+12% timer resist.",
        [{"id": "eff:Unrushed Pulse", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Domain of Quietude": _dao_eff(
        "tich_tinh",
        "Every 3 pulses apply 1 Slowed Time stack to the foe for 3 s.",
        [
            {"id": "eff:Domain of Quietude cnt", "on": "pulse",
             "do": [{"counter": {"id": "tich_tinh_slow_cnt", "add": 1}}]},
            {"id": "eff:Domain of Quietude proc", "on": "pulse",
             "if": [{"read": "own.counter.tich_tinh_slow_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tich_tinh_slow_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "for": 3}}]},
        ],
        counters=[{"id": "tich_tinh_slow_cnt", "cap": 3}],
    ),
    "Hush the Din": _dao_eff(
        "tich_tinh",
        "On fight start, apply 1 Stagnation stack to the foe for 4 s.",
        [{"id": "eff:Hush the Din", "on": "fight_start",
          "do": [{"status": {"target": "foe", "id": "stagnation", "stacks": 1, "for": 4}}]}],
    ),
    "Hidden Breath": _dao_eff(
        "tich_tinh",
        "+5% evade.",
        [{"id": "eff:Hidden Breath", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Cool the Overheated Strike": _dao_eff(
        "tich_tinh",
        "When you are hit, apply Heavy Breath for 3 s and heal 3% max HP (once per 3 s).",
        [{"id": "eff:Cool the Overheated Strike", "on": "was_hit", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "for": 3}},
                 {"heal": {"share_max": 0.03}}]}],
    ),
    "Quench the Spark": _dao_eff(
        "tich_tinh",
        "Reduce incoming damage by 6%.",
        [{"id": "eff:Quench the Spark", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Calm the Breath": _dao_eff(
        "tich_tinh",
        "+10% defense.",
        [{"id": "eff:Calm the Breath", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Unshaken Stillness": _dao_eff(
        "tich_tinh",
        "Gain +20% status resist and +15% soul resist.",
        [{"id": "eff:Unshaken Stillness", "on": "always",
          "do": [{"mod": {"status_resist": 20, "soul_res": 15}}]}],
    ),
    "Quiet Seclusion": _world_eff(
        "tich_tinh",
        "During seclusion, gain +10% breakthrough calm and reduced tâm ma buildup.",
        "seclusion",
    ),
    "Unmoved Mind": _dao_eff(
        "tich_tinh",
        "+12% linh lực regen.",
        [{"id": "eff:Unmoved Mind", "on": "always", "do": [{"mod": {"regen": 12}}]}],
    ),
    "All Sounds Hushed": _dao_eff(
        "tich_tinh",
        "When the foe fires an art, gain a ward shield equal to 6% max HP for 3 s (once per 3 s).",
        [{"id": "eff:All Sounds Hushed", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share_max": 0.06, "for": 3}}]}],
    ),
    "Veil of Silence": _dao_eff(
        "tich_tinh",
        "+12% ward power.",
        [{"id": "eff:Veil of Silence", "on": "always", "do": [{"mod": {"ward_pct": 12}}]}],
    ),
    "Silent Draw": _dao_eff(
        "tich_tinh",
        "When a foe art fires, restore 2% max linh lực (once per 2.5 s).",
        [{"id": "eff:Silent Draw", "on": "foe_art_fired", "limit": {"cooldown": 2.5},
          "do": [{"gain_qi": {"share_max": 0.02}}]}],
    ),
    "Domain of Absolute Stillness": _dao_eff(
        "tich_tinh",
        "On fight start, apply Slowed Time to the foe for 5 s, and every 2 pulses apply 1 Stagnation stack for 3 s. Your own basic speed is reduced by 15%.",
        [
            {"id": "eff:Domain of Absolute Stillness start", "on": "fight_start",
             "do": [{"status": {"target": "foe", "id": "slowed_time", "stacks": 1, "for": 5}}]},
            {"id": "eff:Domain of Absolute Stillness cnt", "on": "pulse",
             "do": [{"counter": {"id": "tich_tinh_stag_cnt", "add": 1}}]},
            {"id": "eff:Domain of Absolute Stillness proc", "on": "pulse",
             "if": [{"read": "own.counter.tich_tinh_stag_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "tich_tinh_stag_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "stagnation", "stacks": 1, "for": 3}}]},
            {"id": "eff:Domain of Absolute Stillness pen", "on": "always",
             "do": [{"mod": {"basic_speed": -15}}]},
        ],
        counters=[{"id": "tich_tinh_stag_cnt", "cap": 2}],
    ),
    "Extinguish the Frenzy": _dao_eff(
        "tich_tinh",
        "When you are hit, gain 1 Quietude stack (+5% resist, cap 5, once per 1.5 s) and reduce incoming damage by 10%. Your own critical chance is reduced by 10%.",
        [
            {"id": "eff:Extinguish the Frenzy hit", "on": "was_hit",
                "do": [{"counter": {"id": "tich_tinh_quiet_cnt", "add": 1}}]},
            {"id": "eff:Extinguish the Frenzy scale", "on": "always",
             "scale": {"read": "own.counter.tich_tinh_quiet_cnt", "per": 1, "cap": 5},
             "do": [{"mod": {"resist": 5}}]},
            {"id": "eff:Extinguish the Frenzy base", "on": "always",
             "do": [{"mod": {"dampen_taken": 10, "crit": -10}}]},
        ],
        counters=[{"id": "tich_tinh_quiet_cnt", "cap": 5, "growing": True}],
    ),
    "Ten Thousand Sounds Hushed": _dao_eff(
        "tich_tinh",
        "Every 4th foe art applies Silence to the foe for 1.5 s and restores 5% max linh lực to you. Your attack is reduced by 15%.",
        [
            {"id": "eff:Ten Thousand Sounds Hushed cnt", "on": "foe_art_fired",
             "do": [{"counter": {"id": "tich_tinh_art_cnt", "add": 1}}]},
            {"id": "eff:Ten Thousand Sounds Hushed proc", "on": "foe_art_fired",
             "if": [{"read": "own.counter.tich_tinh_art_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tich_tinh_art_cnt", "set": 0}},
                    {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}},
                    {"gain_qi": {"share_max": 0.05}}]},
            {"id": "eff:Ten Thousand Sounds Hushed pen", "on": "always",
             "do": [{"mod": {"dmg_more": -15}}]},
        ],
        counters=[{"id": "tich_tinh_art_cnt", "cap": 4}],
    ),

    # === 170. hieu_sinh ===
    "Ceaseless Vitality": _dao_eff(
        "hieu_sinh",
        "Gain +20% healing dealt and +25% health regen increase.",
        [{"id": "eff:Ceaseless Vitality", "on": "always",
          "do": [{"mod": {"healing": 20, "hregen_inc": 25}}]}],
    ),
    "Living Spring Water": _dao_eff(
        "hieu_sinh",
        "+10% healing dealt.",
        [{"id": "eff:Living Spring Water", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Warm Pulse": _dao_eff(
        "hieu_sinh",
        "+12% health regen.",
        [{"id": "eff:Warm Pulse", "on": "always", "do": [{"mod": {"hregen": 12}}]}],
    ),
    "Overflow Dew Shield": _dao_eff(
        "hieu_sinh",
        "When your healing overflows max HP, gain a shield equal to 5% max HP for 4 s (once per 1.5 s).",
        [{"id": "eff:Overflow Dew Shield", "on": "heal_overflow", "limit": {"cooldown": 1.5},
          "do": [{"shield": {"share_max": 0.05, "for": 4}}]}],
    ),
    "Keep the Spare Drop": _dao_eff(
        "hieu_sinh",
        "+10% healing taken.",
        [{"id": "eff:Keep the Spare Drop", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Vital Shell": _dao_eff(
        "hieu_sinh",
        "+10% body shield.",
        [{"id": "eff:Vital Shell", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Rescue in Peril": _dao_eff(
        "hieu_sinh",
        "When wounded below 40% HP, heal 8% max HP and cleanse 1 debuff (once per 8 s).",
        [{"id": "eff:Rescue in Peril", "on": "wounded", "limit": {"cooldown": 8.0},
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.4}],
          "do": [{"heal": {"share_max": 0.08}}, {"cleanse": {"count": 1}}]}],
    ),
    "Wash the Wound": _dao_eff(
        "hieu_sinh",
        "When a heal restores HP, cleanse 1 debuff (once per 6 s).",
        [{"id": "eff:Wash the Wound", "on": "heal_restored", "limit": {"cooldown": 6.0},
          "do": [{"cleanse": {"count": 1}}]}],
    ),
    "Lush Herb Garden": _world_eff(
        "hieu_sinh",
        "+12% herb growth speed in the herb field.",
        "herb_field",
    ),
    "Heaven Cherishes Life": _dao_eff(
        "hieu_sinh",
        "While above 50% HP, reduce incoming damage by 15% and gain +12% status resist.",
        [{"id": "eff:Heaven Cherishes Life", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"dampen_taken": 15, "status_resist": 12}}]}],
    ),
    "Unwilling to Slay": _dao_eff(
        "hieu_sinh",
        "Reduce incoming damage by 6%.",
        [{"id": "eff:Unwilling to Slay", "on": "always", "do": [{"mod": {"dampen_taken": 6}}]}],
    ),
    "Preserve the Living": _dao_eff(
        "hieu_sinh",
        "+10% status resist.",
        [{"id": "eff:Preserve the Living", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Extend the Mortal Thread": _dao_eff(
        "hieu_sinh",
        "Once per fight, refuse defeat at 0 HP and recover 20% max HP plus a 10% max HP shield.",
        [{"id": "eff:Extend the Mortal Thread", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"hp_share": 0.2}}, {"shield": {"share_max": 0.1, "for": 4}}]}],
    ),
    "Abundant Blood": _dao_eff(
        "hieu_sinh",
        "Gain +12% heal cap.",
        [{"id": "eff:Abundant Blood", "on": "always", "do": [{"mod": {"heal_cap": 12}}]}],
    ),
    "Tenacious Pulse": _dao_eff(
        "hieu_sinh",
        "Every 5 pulses heal 3% max HP.",
        [
            {"id": "eff:Tenacious Pulse cnt", "on": "pulse",
             "do": [{"counter": {"id": "hieu_sinh_pulse_cnt", "add": 1}}]},
            {"id": "eff:Tenacious Pulse proc", "on": "pulse",
             "if": [{"read": "own.counter.hieu_sinh_pulse_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "hieu_sinh_pulse_cnt", "set": 0}},
                    {"heal": {"share_max": 0.03}}]},
        ],
        counters=[{"id": "hieu_sinh_pulse_cnt", "cap": 5}],
    ),
    "Overflowing Dew Bastion": _dao_eff(
        "hieu_sinh",
        "On heal overflow, gain an 8% max HP shield and +10% resist for 4 s (once per 2 s). Your direct damage dealt is reduced by 15%.",
        [
            {"id": "eff:Overflowing Dew Bastion proc", "on": "heal_overflow", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"share_max": 0.08, "for": 4}}, {"mod": {"resist": 10, "for": 4}}]},
            {"id": "eff:Overflowing Dew Bastion pen", "on": "always",
             "do": [{"mod": {"dmg_more": -15}}]},
        ],
    ),
    "Vow of Non-Slaughter": _dao_eff(
        "hieu_sinh",
        "Take 18% less damage from all sources and gain +20% healing taken. Your critical damage multiplier is reduced by 30%.",
        [{"id": "eff:Vow of Non-Slaughter", "on": "always",
          "do": [{"mod": {"dampen_taken": 18, "heal_taken": 20, "crit_mult": -30}}]}],
    ),
    "Refuse the Final Breath": _dao_eff(
        "hieu_sinh",
        "Once per fight, refuse defeat with 30% max HP, cleanse all debuffs, and gain a 15% max HP shield. Your art cost reduction is lowered by 15%.",
        [
            {"id": "eff:Refuse the Final Breath proc", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.3}}, {"cleanse": {"count": 99}},
                    {"shield": {"share_max": 0.15, "for": 5}}]},
            {"id": "eff:Refuse the Final Breath pen", "on": "always",
             "do": [{"mod": {"cost_red": -0.15}}]},
        ],
    ),

    # === 171. trung_nghia ===
    "Live and Die Together": _dao_eff(
        "trung_nghia",
        "Your companions gain +18% power and +12% speed.",
        [{"id": "eff:Live and Die Together", "on": "always",
          "do": [{"mod": {"companion_power": 18, "companion_speed": 12}}]}],
    ),
    "Call and Answer": _dao_eff(
        "trung_nghia",
        "+12% companion power.",
        [{"id": "eff:Call and Answer", "on": "always", "do": [{"mod": {"companion_power": 12}}]}],
    ),
    "Shared Cadence": _dao_eff(
        "trung_nghia",
        "+10% companion speed.",
        [{"id": "eff:Shared Cadence", "on": "always", "do": [{"mod": {"companion_speed": 10}}]}],
    ),
    "Loyal Guardian": _dao_eff(
        "trung_nghia",
        "Gain +15 block; whenever you block an attack, heal 2% max HP (once per 1.5 s).",
        [
            {"id": "eff:Loyal Guardian base", "on": "always", "do": [{"mod": {"block": 15}}]},
            {"id": "eff:Loyal Guardian heal", "on": "blocked", "limit": {"cooldown": 1.5},
             "do": [{"heal": {"share_max": 0.02}}]},
        ],
    ),
    "Take the Blow": _dao_eff(
        "trung_nghia",
        "+10 block.",
        [{"id": "eff:Take the Blow", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Stand Firm": _dao_eff(
        "trung_nghia",
        "+10% defense.",
        [{"id": "eff:Stand Firm", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Step Up for Honor": _dao_eff(
        "trung_nghia",
        "When you are hit, immediately launch a counter hit (0.45 coefficient, once per 1.8 s).",
        [{"id": "eff:Step Up for Honor", "on": "was_hit", "limit": {"cooldown": 1.8},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["life"]}}]}],
    ),
    "Answer in Kind": _dao_eff(
        "trung_nghia",
        "When you block, deal 10% return damage.",
        [{"id": "eff:Answer in Kind", "on": "blocked",
          "do": [{"return_damage": {"share": 0.1}}]}],
    ),
    "Stern Bearing": _dao_eff(
        "trung_nghia",
        "+8% attack.",
        [{"id": "eff:Stern Bearing", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Righteous Aura": _dao_eff(
        "trung_nghia",
        "Gain +15% attack and +15% status resist.",
        [{"id": "eff:Righteous Aura", "on": "always",
          "do": [{"mod": {"dmg_more": 15, "status_resist": 15}}]}],
    ),
    "Honor Over Gold": _world_eff(
        "trung_nghia",
        "Earn +10% goodwill when aiding allies and sect companions.",
        "npc_ties",
    ),
    "Straightforward": _dao_eff(
        "trung_nghia",
        "+10% resist.",
        [{"id": "eff:Straightforward", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Iron-Blooded Oath": _dao_eff(
        "trung_nghia",
        "While below 50% HP, gain +20 block and +15% attack.",
        [{"id": "eff:Iron-Blooded Oath", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"block": 20, "dmg_more": 15}}]}],
    ),
    "Keep the Word": _dao_eff(
        "trung_nghia",
        "While below 50% HP, gain +12% status resist.",
        [{"id": "eff:Keep the Word", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Crimson Vow": _dao_eff(
        "trung_nghia",
        "On fight start, gain a 6% max HP shield.",
        [{"id": "eff:Crimson Vow", "on": "fight_start",
          "do": [{"shield": {"share_max": 0.06, "for": 6}}]}],
    ),
    "Sworn Brothers in Arms": _dao_eff(
        "trung_nghia",
        "Gain +30% companion power and +20% companion speed. Your solo evade is reduced by 12%.",
        [{"id": "eff:Sworn Brothers in Arms", "on": "always",
          "do": [{"mod": {"companion_power": 30, "companion_speed": 20, "evade": -12}}]}],
    ),
    "Righteous Retribution": _dao_eff(
        "trung_nghia",
        "Whenever you are hit or block, fire a counter hit (0.50 coefficient, once per 1.0 s) that deals +20% more damage. Your evade is reduced by 15%.",
        [
            {"id": "eff:Righteous Retribution hit", "on": "was_hit", "limit": {"cooldown": 1.0},
             "do": [{"mod": {"dmg_more": 20, "for": 1}}, {"free_hit": {"c_trig": 0.5, "tags": ["life"]}}]},
            {"id": "eff:Righteous Retribution blk", "on": "blocked", "limit": {"cooldown": 1.0},
             "do": [{"mod": {"dmg_more": 20, "for": 1}}, {"free_hit": {"c_trig": 0.5, "tags": ["life"]}}]},
            {"id": "eff:Righteous Retribution pen", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "Oath Unbroken Until Death": _dao_eff(
        "trung_nghia",
        "While below 45% HP, gain Unmoved status and take 25% less damage. You cannot escape from combat (-100% escape).",
        [
            {"id": "eff:Oath Unbroken Until Death low", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.45}],
             "do": [{"mod": {"unmoved": 1, "dampen_taken": 25}}]},
            {"id": "eff:Oath Unbroken Until Death pen", "on": "always",
             "do": [{"mod": {"escape": -100}}]},
        ],
    ),

    # === 172. phu_du ===
    "Born at Dawn": _dao_eff(
        "phu_du",
        "At fight start, gain +30% opening haste and +20% critical chance for 6 s.",
        [{"id": "eff:Born at Dawn", "on": "fight_start",
          "do": [{"mod": {"opening_haste": 30, "crit": 20, "for": 6}}]}],
    ),
    "Opening Strike": _dao_eff(
        "phu_du",
        "+15% opening haste.",
        [{"id": "eff:Opening Strike", "on": "always", "do": [{"mod": {"opening_haste": 15}}]}],
    ),
    "First Flash": _dao_eff(
        "phu_du",
        "+6% critical chance.",
        [{"id": "eff:First Flash", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Mayfly Radiance": _dao_eff(
        "phu_du",
        "Deal +25% critical damage multiplier and +12% more damage on crits.",
        [
            {"id": "eff:Mayfly Radiance mult", "on": "always", "do": [{"mod": {"crit_mult": 25}}]},
            {"id": "eff:Mayfly Radiance crit", "on": "crit", "do": [{"mod": {"dmg_more": 12, "for": 1}}]},
        ],
    ),
    "Spark": _dao_eff(
        "phu_du",
        "+15% critical damage multiplier.",
        [{"id": "eff:Spark", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Bright Flare": _dao_eff(
        "phu_du",
        "+8% attack.",
        [{"id": "eff:Bright Flare", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Fleeting Flutter": _dao_eff(
        "phu_du",
        "Gain +12% evade and +15% basic speed.",
        [{"id": "eff:Fleeting Flutter", "on": "always",
          "do": [{"mod": {"evade": 12, "basic_speed": 15}}]}],
    ),
    "Brief Flight": _dao_eff(
        "phu_du",
        "+6% evade.",
        [{"id": "eff:Brief Flight", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Swift Wing": _world_eff(
        "phu_du",
        "+10% travel speed on the world map.",
        "travel",
    ),
    "Race Against Time": _dao_eff(
        "phu_du",
        "Each of your first 6 pulses grants 1 Flash stack (+5% attack, cap 6).",
        [
            {"id": "eff:Race Against Time add", "on": "pulse",
             "if": [{"read": "own.counter.phu_du_flash", "op": "<", "value": 6}],
             "do": [{"counter": {"id": "phu_du_flash", "add": 1}}]},
            {"id": "eff:Race Against Time scale", "on": "always",
             "scale": {"read": "own.counter.phu_du_flash", "per": 1, "cap": 6},
             "do": [{"mod": {"dmg_more": 5}}]},
        ],
        counters=[{"id": "phu_du_flash", "cap": 6, "growing": True}],
    ),
    "Urgent": _dao_eff(
        "phu_du",
        "+10% art speed.",
        [{"id": "eff:Urgent", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "No Waiting": _dao_eff(
        "phu_du",
        "+10% basic speed.",
        [{"id": "eff:No Waiting", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Final Radiance": _dao_eff(
        "phu_du",
        "When dropping below 30% HP, gain +30% art speed and +25% critical chance for 5 s (once per fight).",
        [{"id": "eff:Final Radiance", "on": "wounded", "limit": {"per_fight": 1},
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.3}],
          "do": [{"mod": {"art_speed": 30, "crit": 25, "for": 5}}]}],
    ),
    "Flare to Ash": _dao_eff(
        "phu_du",
        "+10% critical damage multiplier.",
        [{"id": "eff:Flare to Ash", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Fleeting Escape": _dao_eff(
        "phu_du",
        "+12% escape.",
        [{"id": "eff:Fleeting Escape", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Brilliance of a Single Dawn": _dao_eff(
        "phu_du",
        "Gain +45% opening haste and +30% more damage during the opening window. Your resist is reduced by 15%.",
        [
            {"id": "eff:Brilliance of a Single Dawn start", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 45, "dmg_more": 30, "for": 8}}]},
            {"id": "eff:Brilliance of a Single Dawn pen", "on": "always",
             "do": [{"mod": {"resist": -15}}]},
        ],
    ),
    "Burn the Candle at Both Ends": _dao_eff(
        "phu_du",
        "Gain +35% critical damage multiplier and +20% critical chance. You take 15% more damage from all sources.",
        [{"id": "eff:Burn the Candle at Both Ends", "on": "always",
          "do": [{"mod": {"crit_mult": 35, "crit": 20, "dampen_taken": -15}}]}],
    ),
    "Last Flash of the Mayfly": _dao_eff(
        "phu_du",
        "When dropping below 35% HP, gain Sure Crit and +35% basic speed for 3 s (once per fight). Your healing taken is reduced by 25%.",
        [
            {"id": "eff:Last Flash of the Mayfly proc", "on": "wounded", "limit": {"per_fight": 1},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.35}],
             "do": [{"mod": {"sure_crit": 1, "basic_speed": 35, "for": 3}}]},
            {"id": "eff:Last Flash of the Mayfly pen", "on": "always",
             "do": [{"mod": {"heal_taken": -25}}]},
        ],
    ),

    # === 173. tang_thuong ===
    "Weathered by Frost": _dao_eff(
        "tang_thuong",
        "Gain +15% defense and +15% resist.",
        [{"id": "eff:Weathered by Frost", "on": "always",
          "do": [{"mod": {"dampen_taken": 15, "resist": 15}}]}],
    ),
    "Faded Cloak": _dao_eff(
        "tang_thuong",
        "+10% defense.",
        [{"id": "eff:Faded Cloak", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Unbothered by Cold": _dao_eff(
        "tang_thuong",
        "+10% resist.",
        [{"id": "eff:Unbothered by Cold", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Seas and Mulberries": _dao_eff(
        "tang_thuong",
        "Every 2 pulses gain 1 Age stack (+3% defense and +3% more damage, cap 10).",
        [
            {"id": "eff:Seas and Mulberries cnt", "on": "pulse",
             "do": [{"counter": {"id": "tang_thuong_age_cnt", "add": 1}}]},
            {"id": "eff:Seas and Mulberries proc", "on": "pulse",
             "if": [{"read": "own.counter.tang_thuong_age_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "tang_thuong_age_cnt", "set": 0}},
                    {"counter": {"id": "tang_thuong_age_stacks", "add": 1}}]},
            {"id": "eff:Seas and Mulberries scale", "on": "always",
             "scale": {"read": "own.counter.tang_thuong_age_stacks", "per": 1, "cap": 10},
             "do": [{"mod": {"dampen_taken": 3, "dmg_more": 3}}]},
        ],
        counters=[{"id": "tang_thuong_age_cnt", "cap": 2}, {"id": "tang_thuong_age_stacks", "cap": 10, "growing": True}],
    ),
    "Epochal Patience": _dao_eff(
        "tang_thuong",
        "Every 3 pulses gain +4% resist (stacks up to 4 times).",
        [
            {"id": "eff:Epochal Patience cnt", "on": "pulse",
             "do": [{"counter": {"id": "tang_thuong_slow_cnt", "add": 1}}]},
            {"id": "eff:Epochal Patience proc", "on": "pulse",
             "if": [{"read": "own.counter.tang_thuong_slow_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tang_thuong_slow_cnt", "set": 0}},
                    {"counter": {"id": "tang_thuong_slow_res", "add": 1}}]},
            {"id": "eff:Epochal Patience scale", "on": "always",
             "scale": {"read": "own.counter.tang_thuong_slow_res", "per": 1, "cap": 4},
             "do": [{"mod": {"resist": 4}}]},
        ],
        counters=[{"id": "tang_thuong_slow_cnt", "cap": 3}, {"id": "tang_thuong_slow_res", "cap": 4, "growing": True}],
    ),
    "Deep Elder Root": _dao_eff(
        "tang_thuong",
        "+8% defense.",
        [{"id": "eff:Deep Elder Root", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Scarred Survivor": _dao_eff(
        "tang_thuong",
        "While below 50% HP, take 25% less damage and gain +20% attack.",
        [{"id": "eff:Scarred Survivor", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"dampen_taken": 25, "dmg_more": 20}}]}],
    ),
    "Bite Through Pain": _dao_eff(
        "tang_thuong",
        "While below 50% HP, gain +12% resist.",
        [{"id": "eff:Bite Through Pain", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"resist": 12}}]}],
    ),
    "Healed Scars": _dao_eff(
        "tang_thuong",
        "+10% health regen.",
        [{"id": "eff:Healed Scars", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Patient Bastion": _dao_eff(
        "tang_thuong",
        "Gain +20% timer resist and +20% status resist.",
        [{"id": "eff:Patient Bastion", "on": "always",
          "do": [{"mod": {"timer_resist": 20, "status_resist": 20}}]}],
    ),
    "Bide One's Time": _dao_eff(
        "tang_thuong",
        "+12% timer resist.",
        [{"id": "eff:Bide One's Time", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Unshaken Resolve": _dao_eff(
        "tang_thuong",
        "+10% status resist.",
        [{"id": "eff:Unshaken", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Enduring Might": _dao_eff(
        "tang_thuong",
        "Every 5 hits you take, heal 4% max HP and gain +10% attack for 4 s.",
        [
            {"id": "eff:Enduring Might cnt", "on": "was_hit",
             "do": [{"counter": {"id": "tang_thuong_taken_cnt", "add": 1}}]},
            {"id": "eff:Enduring Might proc", "on": "was_hit",
             "if": [{"read": "own.counter.tang_thuong_taken_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tang_thuong_taken_cnt", "set": 0}},
                    {"heal": {"share_max": 0.04}},
                    {"mod": {"dmg_more": 10, "for": 4}}]},
        ],
        counters=[{"id": "tang_thuong_taken_cnt", "cap": 5}],
    ),
    "Elder's Counsel": _world_eff(
        "tang_thuong",
        "Gain +10% goodwill when advising younger cultivators in social encounters.",
        "world_social",
    ),
    "Steady to the End": _dao_eff(
        "tang_thuong",
        "+10% healing taken.",
        [{"id": "eff:Steady to the End", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Seas Become Mulberry Fields": _dao_eff(
        "tang_thuong",
        "Every pulse grants 1 Vicissitude stack (+2% more damage and +2% resist, cap 15 stacks). Your basic speed is reduced by 10%.",
        [
            {"id": "eff:Seas Become Mulberry Fields add", "on": "pulse",
             "do": [{"counter": {"id": "tang_thuong_vic_stacks", "add": 1}}]},
            {"id": "eff:Seas Become Mulberry Fields scale", "on": "always",
             "scale": {"read": "own.counter.tang_thuong_vic_stacks", "per": 1, "cap": 15},
             "do": [{"mod": {"dmg_more": 2, "resist": 2}}]},
            {"id": "eff:Seas Become Mulberry Fields pen", "on": "always",
             "do": [{"mod": {"basic_speed": -10}}]},
        ],
        counters=[{"id": "tang_thuong_vic_stacks", "cap": 15, "growing": True}],
    ),
    "Weathered Pine in Winter": _dao_eff(
        "tang_thuong",
        "While below 50% HP, gain Unmoved status, take 30% less damage, and gain +25% healing taken. Your critical chance is reduced by 15%.",
        [
            {"id": "eff:Weathered Pine in Winter low", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"unmoved": 1, "dampen_taken": 30, "heal_taken": 25}}]},
            {"id": "eff:Weathered Pine in Winter pen", "on": "always",
             "do": [{"mod": {"crit": -15}}]},
        ],
    ),
    "Veteran of a Hundred Battles": _dao_eff(
        "tang_thuong",
        "No single hit you take can exceed 22% of your max HP. Your evade is reduced by 20%.",
        [{"id": "eff:Veteran of a Hundred Battles", "on": "always",
          "do": [{"mod": {"max_hit_hp_share": 0.22, "evade": -20}}]}],
    ),

    # === 174. do_the ===
    "Universal Deliverance": _dao_eff(
        "do_the",
        "Every 4 pulses cleanse 1 debuff and heal 2.5% max HP.",
        [
            {"id": "eff:Universal Deliverance cnt", "on": "pulse",
             "do": [{"counter": {"id": "do_the_cleanse_cnt", "add": 1}}]},
            {"id": "eff:Universal Deliverance proc", "on": "pulse",
             "if": [{"read": "own.counter.do_the_cleanse_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "do_the_cleanse_cnt", "set": 0}},
                    {"cleanse": {"count": 1}},
                    {"heal": {"share_max": 0.025}}]},
        ],
        counters=[{"id": "do_the_cleanse_cnt", "cap": 4}],
    ),
    "Cleanse the Taint": _dao_eff(
        "do_the",
        "+10% status resist.",
        [{"id": "eff:Cleanse the Taint", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Drop of Pure Water": _dao_eff(
        "do_the",
        "+10% healing dealt.",
        [{"id": "eff:Drop of Pure Water", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Dispel Calamity": _dao_eff(
        "do_the",
        "Gain +20% tick block against periodic damage and +15% status resist.",
        [{"id": "eff:Dispel Calamity", "on": "always",
          "do": [{"mod": {"tick_block": 20, "status_resist": 15}}]}],
    ),
    "Ward Against Miasma": _dao_eff(
        "do_the",
        "+12% tick block.",
        [{"id": "eff:Ward Against Miasma", "on": "always", "do": [{"mod": {"tick_block": 12}}]}],
    ),
    "Clear the Miasma": _dao_eff(
        "do_the",
        "+10% resist.",
        [{"id": "eff:Clear the Miasma", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Radiant Benevolence": _dao_eff(
        "do_the",
        "Gain +20% soul resist and +15% ward power.",
        [{"id": "eff:Radiant Benevolence", "on": "always",
          "do": [{"mod": {"soul_res": 20, "ward_pct": 15}}]}],
    ),
    "Benign Light": _dao_eff(
        "do_the",
        "+12% soul resist.",
        [{"id": "eff:Benign Light", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Halo Ward": _dao_eff(
        "do_the",
        "+12% ward power.",
        [{"id": "eff:Halo Ward", "on": "always", "do": [{"mod": {"ward_pct": 12}}]}],
    ),
    "Transform Affliction": _dao_eff(
        "do_the",
        "When a foe applies a status to you, restore 4% max linh lực and gain 1 Grace stack (+4% healing, cap 5, once per 2 s).",
        [
            {"id": "eff:Transform Affliction proc", "on": "status_applied", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"share_max": 0.04}},
                    {"counter": {"id": "do_the_grace_stacks", "add": 1}}]},
            {"id": "eff:Transform Affliction scale", "on": "always",
             "scale": {"read": "own.counter.do_the_grace_stacks", "per": 1, "cap": 5},
             "do": [{"mod": {"healing": 4}}]},
        ],
        counters=[{"id": "do_the_grace_stacks", "cap": 5, "growing": True}],
    ),
    "Shrine Blessings": _world_eff(
        "do_the",
        "At world shrines, receive +15% blessing potency and lower tâm ma.",
        "world_shrine",
    ),
    "Pure Spirit Well": _dao_eff(
        "do_the",
        "+10% linh lực regen.",
        [{"id": "eff:Pure Spirit Well", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Golden Body of Deliverance": _dao_eff(
        "do_the",
        "Whenever you cleanse a debuff, gain a 5% max HP shield for 4 s (once per 2 s).",
        [{"id": "eff:Golden Body of Deliverance", "on": "cleansed", "limit": {"cooldown": 2.0},
          "do": [{"shield": {"share_max": 0.05, "for": 4}}]}],
    ),
    "Harmonious": _dao_eff(
        "do_the",
        "+10% resist.",
        [{"id": "eff:Harmonious", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Pure Frame": _dao_eff(
        "do_the",
        "Every 5 pulses gain a 4% max HP ward shield for 3 s.",
        [
            {"id": "eff:Pure Frame cnt", "on": "pulse",
             "do": [{"counter": {"id": "do_the_ward_cnt", "add": 1}}]},
            {"id": "eff:Pure Frame proc", "on": "pulse",
             "if": [{"read": "own.counter.do_the_ward_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "do_the_ward_cnt", "set": 0}},
                    {"shield": {"share_max": 0.04, "for": 3}}]},
        ],
        counters=[{"id": "do_the_ward_cnt", "cap": 5}],
    ),
    "Lotus of Pure Deliverance": _dao_eff(
        "do_the",
        "Every 2 pulses cleanse 1 debuff and heal 3% max HP. Your attack is reduced by 15%.",
        [
            {"id": "eff:Lotus of Pure Deliverance cnt", "on": "pulse",
             "do": [{"counter": {"id": "do_the_lotus_cnt", "add": 1}}]},
            {"id": "eff:Lotus of Pure Deliverance proc", "on": "pulse",
             "if": [{"read": "own.counter.do_the_lotus_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "do_the_lotus_cnt", "set": 0}},
                    {"cleanse": {"count": 1}},
                    {"heal": {"share_max": 0.03}}]},
            {"id": "eff:Lotus of Pure Deliverance pen", "on": "always",
             "do": [{"mod": {"dmg_more": -15}}]},
        ],
        counters=[{"id": "do_the_lotus_cnt", "cap": 2}],
    ),
    "Turn Poison into Nectar": _dao_eff(
        "do_the",
        "Convert 25% of incoming tick damage into healing and gain +20% tick block. Your critical chance is reduced by 15%.",
        [{"id": "eff:Turn Poison into Nectar", "on": "always",
          "do": [{"mod": {"tick_to_heal": 25, "tick_block": 20, "crit": -15}}]}],
    ),
    "Radiant Halo of Salvation": _dao_eff(
        "do_the",
        "Gain +25% soul resist, +20% status resist, and immunity to Silence. Your pierce is reduced by 20%.",
        [{"id": "do_the", "on": "always",
          "do": [{"mod": {"soul_res": 25, "status_resist": 20, "status_immune": ["silence"], "pierce": -20}}]}
         if False else
         {"id": "eff:Radiant Halo of Salvation", "on": "always",
          "do": [{"mod": {"soul_res": 25, "status_resist": 20, "status_immune": ["silence"], "pierce": -20}}]}],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "can_cu": {
        "name": "Cần Cù Đạo",
        "title": "Cần Năng Bổ Chuyết",
        "gloss": "Đạo của Sự Cần Cù",
        "summary": "Tích lũy bền bỉ từ từng đòn đánh thường, thu nhập nhiệm vụ, sức bền ổn định và kỷ luật chân chất.",
    },
    "thuan_phac": {
        "name": "Thuần Phác Đạo",
        "title": "Đại Phác Bất Điêu",
        "gloss": "Đạo của Sự Thuần Phác",
        "summary": "Cường hóa đòn đánh thường và nội lực bản thân, buông bỏ phù hoa nhiều tầng tăng cường.",
    },
    "tich_tinh": {
        "name": "Tịch Tĩnh Đạo",
        "title": "Vạn Lại Câu Tịch",
        "gloss": "Đạo của Sự Tịch Tĩnh",
        "summary": "Bản nguyên tĩnh lặng làm chậm nhịp pháp quyết của địch, hạ hỏa cuồng bạo và giữ nhịp tâm tĩnh.",
    },
    "hieu_sinh": {
        "name": "Hiếu Sinh Đạo",
        "title": "Thượng Thiên Hiếu Sinh",
        "gloss": "Đạo của Lòng Hiếu Sinh",
        "summary": "Hồi phục tràn thành hộ thuẫn, xoa dịu thương tích, từ chối sát nghiệt và dưỡng sinh trường tồn.",
    },
    "trung_nghia": {
        "name": "Trung Nghĩa Đạo",
        "title": "Đan Tâm Chiếu Hãn Thanh",
        "gloss": "Đạo của Trung Nghĩa",
        "summary": "Hộ vệ đồng hành vững vàng, phản kích chính nghĩa khi chịu đòn và giữ trọn lời thề trung liệt.",
    },
    "phu_du": {
        "name": "Phù Du Đạo",
        "title": "Triêu Sinh Mộ Tử",
        "gloss": "Đạo của Phù Du",
        "summary": "Bùng nổ rực rỡ trong những giây khai chiến đầu tiên, chạy đua cùng thời gian trước khi tàn phai.",
    },
    "tang_thuong": {
        "name": "Tang Thương Đạo",
        "title": "Thương Hải Tang Điền",
        "gloss": "Đạo của Tang Thương",
        "summary": "Sức bền dạn dày phong sương càng đánh lâu càng vững, vết thương cũ hóa thành uy thế lão luyện.",
    },
    "do_the": {
        "name": "Độ Thế Đạo",
        "title": "Phổ Độ Chúng Sinh",
        "gloss": "Đạo của Độ Thế",
        "summary": "Thanh tẩy trọc khí từng nhịp, giải trừ ác trạng và tỏa ánh từ quang hộ mệnh.",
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
    # can_cu
    "Small Steps Make Greatness": {"name": "Tích Tiểu Thành Đại", "summary": "Mỗi 5 đòn đánh thường trúng đích tăng 5% công kích và 4% tốc độ đánh thường (tối đa 5 tầng)."},
    "One Step Daily": {"name": "Mỗi Ngày Một Bước", "summary": "Tăng 8% tốc độ đánh thường."},
    "Steady Rhythm": {"name": "Đều Đặn Không Ngừng", "summary": "Tăng 6% công kích."},
    "Unbroken Effort": {"name": "Bất Khả Gián Đoạn", "summary": "Mỗi đòn trúng tích 1 tầng Cần Mẫn (tăng 3% sát thương, tối đa 5 tầng); đánh hụt mất 2 tầng."},
    "Diligent Errands": {"name": "Chăm Chỉ Nhận Việc", "summary": "Tăng 15% phần thưởng từ nhiệm vụ."},
    "Untiring Frame": {"name": "Không Ngại Nhọc", "summary": "Tăng 8% hồi phục sinh lực."},
    "Disciplined Resolve": {"name": "Chính Tâm Định Lực", "summary": "Khi sinh lực trên 50%, tăng 12% độ chính xác và 10% kháng trạng thái."},
    "Measured Strike": {"name": "Nhắm Chắc", "summary": "Tăng 10% độ chính xác."},
    "Keep the Rule": {"name": "Giữ Kỷ Luật", "summary": "Tăng 12% kháng trì trệ."},
    "Drip Pierces Stone": {"name": "Tích Thủy Xuyên Thạch", "summary": "Mỗi 3 nhịp hồi phục 2,5% linh lực tối đa và tăng 6% tốc độ đánh thường trong 3 giây."},
    "Even Breathing": {"name": "Hơi Thở Đều", "summary": "Tăng 10% hồi phục linh lực."},
    "Nightly Reflection": {"name": "Dưỡng Thần Mỗi Đêm", "summary": "Tăng 8% hiệu suất hồi phục sinh lực."},
    "Heaven Rewards Diligence": {"name": "Thiên Đạo Thù Cần", "summary": "Khi đòn đánh bị né tránh, đòn kế tiếp tăng 15% độ chính xác và 8% xuyên thủng."},
    "Never Discouraged": {"name": "Không Nản Lòng", "summary": "Khi bị né tránh, hồi phục 2% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Grind Iron to Needle": {"name": "Mài Sắt Thành Kim", "summary": "Tăng 8% uy lực đòn đánh thường."},
    "Diligence Outlasts Genius": {"name": "Cần Năng Bổ Chuyết", "summary": "Đòn đánh thường gây thêm 4% sát thương mỗi tầng Cần Mẫn (tối đa 8 tầng); đổi lại tốc độ thi triển giảm 15%."},
    "Water Pierces Stone": {"name": "Thủy Tích Thạch Xuyên", "summary": "Mỗi đòn thứ 10 bỏ qua đỡ gạt và gây thêm 40% sát thương; đổi lại không thể bạo kích."},
    "Honest Labor's Harvest": {"name": "Thiên Thù Cần Lao", "summary": "Tăng 25% thu nhập nhiệm vụ và 12% tốc độ đánh thường; đổi lại không thể hồi linh lực khi đánh trúng."},

    # thuan_phac
    "Great Skill Seems Clumsy": {"name": "Đại Xảo Nhược Chuyết", "summary": "Tăng 20% uy lực đòn đánh thường và 10% công kích."},
    "Straight Strike": {"name": "Đòn Thẳng", "summary": "Tăng 12% uy lực đòn đánh thường."},
    "Steady Grip": {"name": "Tay Vững", "summary": "Tăng 8% độ chính xác."},
    "Shed Ornament for Substance": {"name": "Tẩy Hoa Quy Phác", "summary": "Gây thêm 20% sát thương khi bản thân không có tầng tăng cường nguyên tố nào."},
    "No Borrowed Colors": {"name": "Không Mượn Sắc", "summary": "Tăng 10% uy lực đòn đánh thường."},
    "True Frame": {"name": "Bản Thể", "summary": "Tăng 8% công kích."},
    "One Blade Straight In": {"name": "Đơn Đao Trực Nhập", "summary": "Tăng 15% xuyên thủng và 12% tỷ lệ bạo kích."},
    "One Mastered Move": {"name": "Một Chiêu Thuần Thục", "summary": "Tăng 8% xuyên thủng."},
    "Tight Form": {"name": "Chặt Chẽ", "summary": "Tăng 8% tốc độ đánh thường."},
    "Unbroken Substance": {"name": "Chân Chất Bất Phá", "summary": "Tăng 15% phòng ngự và 15% kháng trạng thái."},
    "Honest Forging": {"name": "Chất Phác Luyện Khí", "summary": "Tăng 8% tỷ lệ thành công khi luyện khí nhờ rèn giũa chắc tay."},
    "Sturdy Body": {"name": "Thân Cứng", "summary": "Tăng 10% phòng ngự."},
    "Return to the Uncarved": {"name": "Phản Phác Quy Chân", "summary": "Khi trúng pháp quyết của địch, thanh tẩy 1 trạng thái bất lợi và hồi 2,5% sinh lực tối đa (tối đa mỗi 4 giây)."},
    "See Through Show": {"name": "Phá Huyễn", "summary": "Tăng 10% kháng thuật."},
    "Plain Composure": {"name": "Tự Tại", "summary": "Tăng 8% kháng thần hồn."},
    "Uncarved Block Supremacy": {"name": "Đại Phác Bất Điêu", "summary": "Tăng 45% uy lực đòn đánh thường và 15% tốc độ đánh thường; đổi lại tốc độ thi triển giảm 40%."},
    "Void of Ornament": {"name": "Vô Hoa Tịch Diệt", "summary": "Gây thêm 30% sát thương và giảm 12% sát thương nhận vào khi không có tầng tăng cường; đổi lại thời gian tầng tăng cường giảm 50%."},
    "Plain Fist Breaks Artifice": {"name": "Phác Quyền Phá Xảo", "summary": "Đòn đánh tước 1 tầng tăng cường của địch (mỗi 2,5 giây) và gây thêm 15% sát thương lên mục tiêu có tăng cường; đổi lại tiêu hao linh lực tăng 15%."},

    # tich_tinh
    "Still Water Quietude": {"name": "Chỉ Thủy Tịch Tâm", "summary": "Giảm 10% sát thương nhận vào và tăng 15% kháng trì trệ."},
    "Flat Lake": {"name": "Mặt Hồ Phẳng", "summary": "Tăng 10% kháng thuật."},
    "Unrushed Pulse": {"name": "Chậm Nhịp", "summary": "Tăng 12% kháng trì trệ."},
    "Domain of Quietude": {"name": "Tịch Tĩnh Pháp Vực", "summary": "Mỗi 3 nhịp gây 1 tầng Chậm Thời Gian lên địch trong 3 giây."},
    "Hush the Din": {"name": "Lắng Tiếng", "summary": "Khi vào trận, gây 1 tầng Ngưng Trệ lên địch trong 4 giây."},
    "Hidden Breath": {"name": "Ẩn Tức", "summary": "Tăng 5% né tránh."},
    "Cool the Overheated Strike": {"name": "Thanh Tâm Hạ Hỏa", "summary": "Khi bị địch bạo kích, gây Nặng Hơi lên địch trong 3 giây và hồi 3% sinh lực tối đa (tối đa mỗi 3 giây)."},
    "Quench the Spark": {"name": "Tắt Lửa Giận", "summary": "Giảm 6% sát thương nhận vào."},
    "Calm the Breath": {"name": "Bình Tức", "summary": "Tăng 10% phòng ngự."},
    "Unshaken Stillness": {"name": "Định Thần Vô Nhiễu", "summary": "Tăng 20% kháng trạng thái và 15% kháng thần hồn."},
    "Quiet Seclusion": {"name": "Tĩnh Tọa Ngộ Đạo", "summary": "Khi bế quan, tăng sự tĩnh tâm đột phá và giảm tích tụ tâm ma."},
    "Unmoved Mind": {"name": "Không Động", "summary": "Tăng 12% hồi phục linh lực."},
    "All Sounds Hushed": {"name": "Vạn Lại Câu Tịch", "summary": "Khi địch thi triển pháp quyết, nhận hộ thuẫn bằng 6% sinh lực tối đa trong 3 giây (tối đa mỗi 3 giây)."},
    "Veil of Silence": {"name": "Màn Tĩnh", "summary": "Tăng 12% uy lực hộ tráo."},
    "Silent Draw": {"name": "Lặng Lẽ Rút Khí", "summary": "Khi địch thi triển pháp quyết, hồi 2% linh lực tối đa (tối đa mỗi 2,5 giây)."},
    "Domain of Absolute Stillness": {"name": "Tịch Tĩnh Vĩnh Hằng", "summary": "Khi vào trận gây Chậm Thời Gian trong 5 giây và mỗi 2 nhịp gây 1 tầng Ngưng Trệ; đổi lại tốc độ đánh thường giảm 15%."},
    "Extinguish the Frenzy": {"name": "Băng Tâm Tịch Hỏa", "summary": "Khi bị địch bạo kích, tích 1 tầng Tĩnh Tâm (+5% kháng thuật, tối đa 5 tầng) và giảm 10% sát thương nhận vào; đổi lại tỷ lệ bạo kích giảm 10%."},
    "Ten Thousand Sounds Hushed": {"name": "Vạn Âm Quy Tịch", "summary": "Mỗi 4 pháp quyết của địch sẽ gây Trầm Mặc lên địch 1,5 giây và hồi 5% linh lực tối đa; đổi lại công kích giảm 15%."},

    # hieu_sinh
    "Ceaseless Vitality": {"name": "Sinh Sinh Bất Tức", "summary": "Tăng 20% lượng hồi phục và 25% hiệu suất hồi sinh lực."},
    "Living Spring Water": {"name": "Nước Nguồn", "summary": "Tăng 10% lượng hồi phục."},
    "Warm Pulse": {"name": "Mạch Ấm", "summary": "Tăng 12% hồi phục sinh lực."},
    "Overflow Dew Shield": {"name": "Cam Lộ Hóa Thuẫn", "summary": "Khi hồi phục vượt mức sinh lực tối đa, nhận hộ thuẫn bằng 5% sinh lực tối đa trong 4 giây (tối đa mỗi 1,5 giây)."},
    "Keep the Spare Drop": {"name": "Giữ Giọt Dư", "summary": "Tăng 10% hồi phục nhận vào."},
    "Vital Shell": {"name": "Vỏ Sinh Khí", "summary": "Tăng 10% uy lực hộ tráo."},
    "Rescue in Peril": {"name": "Cứu Khổ Phù Nguy", "summary": "Khi sinh lực xuống dưới 40%, hồi 8% sinh lực tối đa và thanh tẩy 1 trạng thái bất lợi (tối đa mỗi 8 giây)."},
    "Wash the Wound": {"name": "Rửa Vết Thương", "summary": "Khi được hồi phục sinh lực, thanh tẩy 1 trạng thái bất lợi (tối đa mỗi 6 giây)."},
    "Lush Herb Garden": {"name": "Vườn Thuốc Xanh", "summary": "Tăng 12% tốc độ sinh trưởng linh thảo trong vườn dược."},
    "Heaven Cherishes Life": {"name": "Thượng Thiên Hiếu Sinh", "summary": "Khi sinh lực trên 50%, giảm 15% sát thương nhận vào và tăng 12% kháng trạng thái."},
    "Unwilling to Slay": {"name": "Không Tranh Sát", "summary": "Giảm 6% sát thương nhận vào."},
    "Preserve the Living": {"name": "Giữ Mạng", "summary": "Tăng 10% kháng trạng thái."},
    "Extend the Mortal Thread": {"name": "Tục Mệnh Diên Niên", "summary": "Một lần mỗi trận, từ chối gục ngã và hồi lại 20% sinh lực tối đa cùng 10% hộ thuẫn."},
    "Abundant Blood": {"name": "Khí Huyết Dồi Dào", "summary": "Tăng 12% giới hạn hồi phục."},
    "Tenacious Pulse": {"name": "Nhịp Sống Dai", "summary": "Mỗi 5 nhịp hồi phục 3% sinh lực tối đa."},
    "Overflowing Dew Bastion": {"name": "Cam Lộ Hộ Thân", "summary": "Khi hồi phục tràn, nhận hộ thuẫn 8% sinh lực tối đa và tăng 10% kháng thuật trong 4 giây; đổi lại sát thương gây ra giảm 15%."},
    "Vow of Non-Slaughter": {"name": "Hiếu Sinh Bất Sát Giới", "summary": "Giảm 18% sát thương nhận vào và tăng 20% hồi phục nhận vào; đổi lại sát thương bạo kích giảm 30%."},
    "Refuse the Final Breath": {"name": "Nghịch Thiên Tục Mệnh", "summary": "Một lần mỗi trận, từ chối gục ngã với 30% sinh lực, thanh tẩy mọi bất lợi và nhận 15% hộ thuẫn; đổi lại tiêu hao linh lực tăng 15%."},

    # trung_nghia
    "Live and Die Together": {"name": "Đồng Sinh Cộng Tử", "summary": "Tăng 18% sức mạnh và 12% tốc độ cho đồng hành."},
    "Call and Answer": {"name": "Hô Ứng", "summary": "Tăng 12% sức mạnh đồng hành."},
    "Shared Cadence": {"name": "Giữ Nhịp Chung", "summary": "Tăng 10% tốc độ đồng hành."},
    "Loyal Guardian": {"name": "Trung Thần Hộ Giá", "summary": "Tăng 15 điểm đỡ gạt; mỗi khi đỡ gạt thành công, hồi 2% sinh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Take the Blow": {"name": "Đỡ Đòn", "summary": "Tăng 10 điểm đỡ gạt."},
    "Stand Firm": {"name": "Vững Vàng", "summary": "Tăng 10% phòng ngự."},
    "Step Up for Honor": {"name": "Kiến Nghĩa Dũng Vi", "summary": "Khi bị đánh trúng, lập tức tung một đòn phản kích (hệ số 0,45, tối đa mỗi 1,8 giây)."},
    "Answer in Kind": {"name": "Trả Đủ", "summary": "Khi đỡ gạt thành công, phản lại 10% sát thương."},
    "Stern Bearing": {"name": "Uy Nghiêm", "summary": "Tăng 8% công kích."},
    "Righteous Aura": {"name": "Hạo Nhiên Chính Khí", "summary": "Tăng 15% công kích và 15% kháng trạng thái."},
    "Honor Over Gold": {"name": "Trọng Nghĩa Khinh Tài", "summary": "Tăng 10% hảo cảm khi tương trợ bằng hữu và đồng môn."},
    "Straightforward": {"name": "Chính Trực", "summary": "Tăng 10% kháng thuật."},
    "Iron-Blooded Oath": {"name": "Thiết Huyết Đan Tâm", "summary": "Khi sinh lực dưới 50%, tăng 20 điểm đỡ gạt và 15% công kích."},
    "Keep the Word": {"name": "Giữ Lời", "summary": "Khi sinh lực dưới 50%, tăng 12% kháng trạng thái."},
    "Crimson Vow": {"name": "Huyết Thệ", "summary": "Khi vào trận nhận hộ thuẫn bằng 6% sinh lực tối đa trong 6 giây."},
    "Sworn Brothers in Arms": {"name": "Kết Nghĩa Kim Lan", "summary": "Tăng 30% sức mạnh và 20% tốc độ đồng hành; đổi lại né tránh bản thân giảm 12%."},
    "Righteous Retribution": {"name": "Nghĩa Phẫn Phản Kích", "summary": "Mỗi khi bị đánh hoặc đỡ gạt, tung đòn phản kích (hệ số 0,50, mỗi 1 giây) gây thêm 20% sát thương; đổi lại né tránh giảm 15%."},
    "Oath Unbroken Until Death": {"name": "Đan Tâm Chiếu Hãn Thanh", "summary": "Khi sinh lực dưới 45%, nhận thế Bất Di và giảm 25% sát thương nhận vào; đổi lại không thể thoát thân."},

    # phu_du
    "Born at Dawn": {"name": "Triêu Sinh Mộ Tử", "summary": "Khi vào trận, tăng 30% tốc độ khai chiến và 20% tỷ lệ bạo kích trong 6 giây."},
    "Opening Strike": {"name": "Đánh Phủ Đầu", "summary": "Tăng 15% tốc độ khai chiến."},
    "First Flash": {"name": "Lóe Sáng", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Mayfly Radiance": {"name": "Phù Du Tỏa Sáng", "summary": "Tăng 25% sát thương bạo kích và gây thêm 12% sát thương khi bạo kích."},
    "Spark": {"name": "Tia Chớp", "summary": "Tăng 15% sát thương bạo kích."},
    "Bright Flare": {"name": "Ánh Rực", "summary": "Tăng 8% công kích."},
    "Fleeting Flutter": {"name": "Phiêu Diêu Nhất Thuấn", "summary": "Tăng 12% né tránh và 15% tốc độ đánh thường."},
    "Brief Flight": {"name": "Bay Thoáng", "summary": "Tăng 6% né tránh."},
    "Swift Wing": {"name": "Lướt Đường Xa", "summary": "Tăng 10% tốc độ di chuyển trên bản đồ thế giới."},
    "Race Against Time": {"name": "Tranh Phân Đoạt Miểu", "summary": "Trong 6 nhịp đầu tiên, mỗi nhịp tích 1 tầng Lưu Quang (+5% công kích, tối đa 6 tầng)."},
    "Urgent": {"name": "Gấp Gáp", "summary": "Tăng 10% tốc độ thi triển."},
    "No Waiting": {"name": "Không Chờ Đợi", "summary": "Tăng 10% tốc độ đánh thường."},
    "Final Radiance": {"name": "Hồi Quang Phản Chiếu", "summary": "Khi sinh lực dưới 30%, tăng 30% tốc độ thi triển và 25% tỷ lệ bạo kích trong 5 giây (1 lần mỗi trận)."},
    "Flare to Ash": {"name": "Cháy Hết Mình", "summary": "Tăng 10% sát thương bạo kích."},
    "Fleeting Escape": {"name": "Thoát Thân", "summary": "Tăng 12% khả năng thoát thân."},
    "Brilliance of a Single Dawn": {"name": "Triêu Lộ Nhất Thuấn", "summary": "Tăng 45% tốc độ khai chiến và gây thêm 30% sát thương trong 8 giây đầu; đổi lại kháng thuật giảm 15%."},
    "Burn the Candle at Both Ends": {"name": "Phần Thân Phù Du", "summary": "Tăng 35% sát thương bạo kích và 20% tỷ lệ bạo kích; đổi lại chịu thêm 15% sát thương."},
    "Last Flash of the Mayfly": {"name": "Phù Du Tuyệt Sáng", "summary": "Khi sinh lực dưới 35%, chắc chắn bạo kích và tăng 35% tốc độ đánh thường trong 3 giây; đổi lại hồi phục nhận vào giảm 25%."},

    # tang_thuong
    "Weathered by Frost": {"name": "Kinh Lịch Phong Sương", "summary": "Tăng 15% phòng ngự và 15% kháng thuật."},
    "Faded Cloak": {"name": "Áo Bạc Màu", "summary": "Tăng 10% phòng ngự."},
    "Unbothered by Cold": {"name": "Không Sợ Lạnh", "summary": "Tăng 10% kháng thuật."},
    "Seas and Mulberries": {"name": "Tang Điền Thương Hải", "summary": "Mỗi 2 nhịp tích 1 tầng Tuế Nguyệt (+3% phòng ngự và +3% sát thương, tối đa 10 tầng)."},
    "Epochal Patience": {"name": "Chậm Mà Chắc", "summary": "Mỗi 3 nhịp tăng 4% kháng thuật (tối đa 4 tầng)."},
    "Deep Elder Root": {"name": "Gốc Già Vững", "summary": "Tăng 8% phòng ngự."},
    "Scarred Survivor": {"name": "Bách Chiến Dư Sinh", "summary": "Khi sinh lực dưới 50%, giảm 25% sát thương nhận vào và tăng 20% công kích."},
    "Bite Through Pain": {"name": "Cắn Răng Chịu", "summary": "Khi sinh lực dưới 50%, tăng 12% kháng thuật."},
    "Healed Scars": {"name": "Vết Thương Lành", "summary": "Tăng 10% hồi phục sinh lực."},
    "Patient Bastion": {"name": "Trầm Tĩnh Thủ Thành", "summary": "Tăng 20% kháng trì trệ và 20% kháng trạng thái."},
    "Bide One's Time": {"name": "Đợi Thời Cơ", "summary": "Tăng 12% kháng trì trệ."},
    "Unshaken Resolve": {"name": "Không Hoảng Loạn", "summary": "Tăng 10% kháng trạng thái."},
    "Enduring Might": {"name": "Dư Uy Bất Tuyệt", "summary": "Mỗi 5 lần chịu đòn, hồi 4% sinh lực tối đa và tăng 10% công kích trong 4 giây."},
    "Elder's Counsel": {"name": "Lão Thành Trì Trọng", "summary": "Tăng 10% hảo cảm khi chỉ điểm hậu bối trong giao du."},
    "Steady to the End": {"name": "Bền Bỉ Tới Già", "summary": "Tăng 10% hồi phục nhận vào."},
    "Seas Become Mulberry Fields": {"name": "Thương Hải Tang Điền", "summary": "Mỗi nhịp tích 1 tầng Tang Thương (+2% sát thương và +2% kháng thuật, tối đa 15 tầng); đổi lại tốc độ đánh thường giảm 10%."},
    "Weathered Pine in Winter": {"name": "Tuế Hàn Tùng Bách", "summary": "Khi sinh lực dưới 50%, nhận thế Bất Di, giảm 30% sát thương nhận vào và tăng 25% hồi phục nhận vào; đổi lại tỷ lệ bạo kích giảm 15%."},
    "Veteran of a Hundred Battles": {"name": "Bách Chiến Lão Tướng", "summary": "Mỗi đòn chịu vào không thể vượt quá 22% sinh lực tối đa; đổi lại né tránh giảm 20%."},

    # do_the
    "Universal Deliverance": {"name": "Phổ Độ Chúng Sinh", "summary": "Mỗi 4 nhịp thanh tẩy 1 trạng thái bất lợi và hồi 2,5% sinh lực tối đa."},
    "Cleanse the Taint": {"name": "Rửa Sạch", "summary": "Tăng 10% kháng trạng thái."},
    "Drop of Pure Water": {"name": "Giọt Tịnh Thủy", "summary": "Tăng 10% lượng hồi phục."},
    "Dispel Calamity": {"name": "Tiêu Tai Giải Ách", "summary": "Tăng 20% chặn sát thương theo nhịp và 15% kháng trạng thái."},
    "Ward Against Miasma": {"name": "Chắn Độc Khí", "summary": "Tăng 12% chặn sát thương theo nhịp."},
    "Clear the Miasma": {"name": "Giải Trọc", "summary": "Tăng 10% kháng thuật."},
    "Radiant Benevolence": {"name": "Từ Bi Quang Chiếu", "summary": "Tăng 20% kháng thần hồn và 15% uy lực hộ tráo."},
    "Benign Light": {"name": "Ánh Lành", "summary": "Tăng 12% kháng thần hồn."},
    "Halo Ward": {"name": "Vòng Quang", "summary": "Tăng 12% uy lực hộ tráo."},
    "Transform Affliction": {"name": "Hóa Giải Oán Khí", "summary": "Khi bị địch áp đặt trạng thái, hồi 4% linh lực tối đa và tích 1 tầng Từ Ân (+4% hồi phục, tối đa 5 tầng, mỗi 2 giây)."},
    "Shrine Blessings": {"name": "Thiện Duyên Độ Thế", "summary": "Tại các miếu cổ, tăng 15% hiệu lực chúc phúc và giảm tâm ma."},
    "Pure Spirit Well": {"name": "Nguồn Linh Thanh", "summary": "Tăng 10% hồi phục linh lực."},
    "Golden Body of Deliverance": {"name": "Kim Thân Độ Thế", "summary": "Mỗi khi thanh tẩy bất lợi, nhận hộ thuẫn bằng 5% sinh lực tối đa trong 4 giây (tối đa mỗi 2 giây)."},
    "Harmonious": {"name": "Viên Dung", "summary": "Tăng 10% kháng thuật."},
    "Pure Frame": {"name": "Thân Thanh Tịnh", "summary": "Mỗi 5 nhịp nhận hộ thuẫn bằng 4% sinh lực tối đa trong 3 giây."},
    "Lotus of Pure Deliverance": {"name": "Tịnh Liên Độ Thế", "summary": "Mỗi 2 nhịp thanh tẩy 1 bất lợi và hồi 3% sinh lực tối đa; đổi lại công kích giảm 15%."},
    "Turn Poison into Nectar": {"name": "Hóa Độc Vi Cam Lộ", "summary": "Chuyển 25% sát thương theo nhịp thành hồi phục và tăng 20% chặn sát thương theo nhịp; đổi lại tỷ lệ bạo kích giảm 15%."},
    "Radiant Halo of Salvation": {"name": "Phật Quang Phổ Chiếu", "summary": "Tăng 25% kháng thần hồn, 20% kháng trạng thái và miễn nhiễm Trầm Mặc; đổi lại xuyên thủng giảm 20%."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
