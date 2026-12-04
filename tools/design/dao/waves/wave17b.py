#!/usr/bin/env python3
"""Wave 17b modular Dao Way definitions (8 Open Life Ways, Docs 263-270).

Ways:
  263. pham_tam    — Phàm Tâm Đạo (Way of the Mortal Heart) [life]
  264. van_hoi     — Vấn Hỏi Đạo (Way of Relentless Inquiry) [life]
  265. tuy_nguyen  — Tùy Duyên Đạo (Way of Following Affinity) [life]
  266. duong_sinh  — Dưỡng Sinh Đạo (Way of Nurturing Vitality) [life]
  267. thoat_tuc   — Thoát Tục Đạo (Way of Transcending the Dust) [life]
  268. binh_an     — Bình Đạm Đạo (Way of Plain Serenity) [life]
  269. khat_vong   — Khát Vọng Đạo (Way of Burning Aspiration) [life]
  270. quy_an      — Quy Ẩn Đạo (Way of Returning to the Vale) [life]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave17b import SILHOUETTES  # noqa: F401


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
    # 263. Phàm Tâm Đạo — Way of the Mortal Heart (life)
    # ------------------------------------------------------------------
    {
        "id": "pham_tam",
        "name": "Phàm Tâm Đạo",
        "title": "Phàm Tâm Bất Diệt",
        "gloss": "Way of the Mortal Heart",
        "summary": "Grounded humanity that anchors dao heart, resists mental corruption, and pierces ornate enemy buffs.",
        "category": "life",
        "accent": "#D9A87E",
        "req": {},
        "silhouette": "sil_pham_tam",
        "road_name": "Phàm Trần Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Giữ Phàm Tâm (First Glimpse of the Mortal Heart)",
        "theme_stats": [
            "dao_tam", "tam_ma_resist_pct", "soul_res_pct", "pierce_pct",
            "resist_pen_pct", "accuracy_pct", "khi_huyet_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "chan_tinh", "name": "Chân Tình", "gloss": "True Feeling",
                "small_name": "Tình Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Sơ Tâm (First Vow)", [("dao_tam", [], 2.5)]),
                    ("Bất Hoặc (Unshaken Mind)", [("tam_ma_resist_pct", [], 3.0)]),
                    ("Cố Hương (Old Hearth)", [("dao_tam", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Phàm Tâm Bất Động (Unmoved Mortal Heart)", "Unmoved Mortal Heart", "major",
                             "When you suffer a mental or soul status, cleanse 1 debuff and gain +15% soul resistance for 4 s (once per 6 s)."),
                "minors": [
                    eff("Nhớ Cội Nguồn (Remember the Root)", "Remember the Root", "minor", "+12% soul resistance."),
                    eff("Bếp Lửa Quê (Hearth Ember)", "Hearth Ember", "minor", "Reduces heart demon buildup during breakthroughs and seclusion."),
                ],
            },
            {
                "id": "thau_ao", "name": "Thấu Ảo", "gloss": "Seeing Through Glamour",
                "small_name": "Minh Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Mắt Trần (Mortal Eye)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Hoa Mĩ (Cut the Ornate)", [("pierce_pct", [], 2.5)]),
                    ("Chính Giác (Plain Sight)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Phá Vọng Quy Chân (Pierce the Ornate)", "Pierce the Ornate", "major",
                             "Gain +10% pierce and +10% armor penetration against foes with active buffs (doubled if they have 3 or more buffs)."),
                "minors": [
                    eff("Vạch Trần (Strip the Veil)", "Strip the Veil", "minor", "Your hits have a 20% chance to strip 1 enemy buff (once per 4 s)."),
                    eff("Nhìn Thẳng (Direct Gaze)", "Direct Gaze", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "kho_tu", "name": "Khổ Tu", "gloss": "Humble Toil",
                "small_name": "Cần Khí", "small": [("khi_huyet_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Chân Đất (Barefoot Walk)", [("khi_huyet_pct", [], 2.5)]),
                    ("Da Sắt Phàm (Weather-Hardened)", [("status_resist_pct", [], 2.5)]),
                    ("Bền Bỉ (Steady Toil)", [("khi_huyet_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Thân Phàm Chịu Khổ (Calloused Endurance)", "Calloused Endurance", "major",
                             "Each time you are hit, gain 1 Humble Grit stack (cap 5), granting +3% damage reduction per stack."),
                "minors": [
                    eff("Gân Cốt Phàm (Mortal Sinew)", "Mortal Sinew", "minor", "+10% status resistance."),
                    eff("Cày Sâu Cuốc Bẫm (Deep Plowing)", "Deep Plowing", "minor", "Improves mission income and mortal craft yields by +8%."),
                ],
            },
            {
                "id": "hoa_giai", "name": "Hóa Giải", "gloss": "Disarming Pride",
                "small_name": "Giải Khí", "small": [("resist_pen_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Hạ Ngạo (Humble the Proud)", [("resist_pen_pct", [], 2.5)]),
                    ("Tĩnh Thần (Calm Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Phản Phác (Return to Plainness)", [("pierce_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Phản Phác Quy Chân (Unadorned Truth)", "Unadorned Truth", "major",
                             "When the enemy gains a buff, your next hit deals +18% more damage and ignores 20% ward shield (once per 3 s)."),
                "minors": [
                    eff("Áo Vải Thô (Homespun Robe)", "Homespun Robe", "minor", "+15% ward bypass."),
                    eff("Lòng Không Vướng (Unentangled Heart)", "Unentangled Heart", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "nhan_hoa", "name": "Nhân Hòa", "gloss": "Human Warmth",
                "small_name": "Hòa Khí", "small": [("dao_tam", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Nghĩa Tình (Kinship Bond)", [("dao_tam", [], 2.5)]),
                    ("Tâm An (Steady Pulse)", [("soul_res_pct", [], 2.0), ("tam_ma_resist_pct", [], 1.5)]),
                    ("Đồng Cam (Shared Burden)", [("khi_huyet_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Niệm Phàm Tâm (One Mortal Thought)", "One Mortal Thought", "major",
                             "At fight start and every 10 s, restore 4% max health and cleanse 1 debuff."),
                "minors": [
                    eff("Chén Trà Nhạt (Plain Tea)", "Plain Tea", "minor", "+6% health regeneration."),
                    eff("Lời Dặn Cũ (Old Counsel)", "Old Counsel", "minor", "Deepens bonds with mortal and sect companions in world encounters."),
                ],
            },
        ],
        "capstones": [
            cap("chan_tinh", "Phàm Tâm Bất Diệt (Undying Mortal Heart)", "Undying Mortal Heart", "keystone",
                "Once per fight when reduced to lethal damage, refuse defeat at 15% max health and cleanse all debuffs.",
                "Reduces your maximum linh lực by 10%"),
            cap("thau_ao", "Nhất Kiến Phá Vạn Hoa (Plain Truth Shatters Splendor)", "Plain Truth Shatters Splendor", "keystone",
                "Your hits against buffed enemies ignore block and deal +22% more damage.",
                "You cannot gain more than 3 buff stacks at once"),
            cap("kho_tu", "Bách Luyện Phàm Thai (Hundred-Tempered Mortal Frame)", "Hundred-Tempered Mortal Frame", "keystone",
                "Gain +18% status resistance and +15% soul resistance; every 5 hits taken heals you for 5% max health.",
                "Your crit damage multiplier is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 264. Vấn Hỏi Đạo — Way of Relentless Inquiry (life)
    # ------------------------------------------------------------------
    {
        "id": "van_hoi",
        "name": "Vấn Hỏi Đạo",
        "title": "Thiên Vấn Cầu Chân",
        "gloss": "Way of Relentless Inquiry",
        "summary": "Every enemy art observed sharpens evade, accuracy, and penetration as you dissect their patterns.",
        "category": "life",
        "accent": "#8FD3E8",
        "req": {},
        "silhouette": "sil_van_hoi",
        "road_name": "Vấn Đạo Lộ",
        "road_spec": [("ngo_tinh", [], 2.0)],
        "start_name": "Khởi Vấn (First Question of the Path)",
        "theme_stats": [
            "ngo_tinh", "accuracy_pct", "evade_pct", "pierce_pct",
            "resist_pen_pct", "art_speed_pct", "than_thuc_pct", "crit_chance_pct",
        ],
        "facets": [
            {
                "id": "quan_sat", "name": "Quan Sát", "gloss": "Keen Observation",
                "small_name": "Sát Khí", "small": [("accuracy_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Soi Chiêu (Read the Move)", [("accuracy_pct", [], 2.5)]),
                    ("Đoán Thế (Anticipate Form)", [("evade_pct", [], 2.5)]),
                    ("Tĩnh Nhãn (Still Eye)", [("accuracy_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Thức Chiêu Phá Thế (Pattern Dissection)", "Pattern Dissection", "major",
                             "Each time the enemy fires an art, gain 1 Inquiry stack (cap 6), granting +3% evade and +4% accuracy per stack."),
                "minors": [
                    eff("Ghi Nhớ Nhịp Điệu (Note the Cadence)", "Note the Cadence", "minor", "+8% accuracy."),
                    eff("Đọc Sách Cổ (Marginalia)", "Marginalia", "minor", "+2 comprehension for learning and mastering techniques."),
                ],
            },
            {
                "id": "phan_bien", "name": "Phản Biện", "gloss": "Cross-Examination",
                "small_name": "Biện Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Chất Vấn (Sharp Question)", [("pierce_pct", [], 2.5)]),
                    ("Vặn Thế (Counter-Thesis)", [("resist_pen_pct", [], 2.5)]),
                    ("Tìm Kẽ Hở (Find the Flaw)", [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Vấn Đáp Vô Song (Unanswered Question)", "Unanswered Question", "major",
                             "When you evade an enemy attack, apply 1 Exposed stack for 4 s and gain +12% armor penetration for 4 s (once per 2 s)."),
                "minors": [
                    eff("Bắt Lỗi (Spot the Slip)", "Spot the Slip", "minor", "+10% armor penetration."),
                    eff("Đánh Vào Điểm Yếu (Strike the Gap)", "Strike the Gap", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "suy_luan", "name": "Suy Luận", "gloss": "Deductive Chain",
                "small_name": "Luận Khí", "small": [("ngo_tinh", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Lý Mạch (Thread of Reason)", [("art_speed_pct", [], 2.5)]),
                    ("Minh Biện (Lucid Mind)", [("ngo_tinh", [], 2.5)]),
                    ("Thông Suốt (Clear Inference)", [("art_speed_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Suy Diễn (Deductive Surge)", "Deductive Surge", "major",
                             "Every 3 Inquiry stacks gained grant +10% art speed and +10% crit chance for 5 s."),
                "minors": [
                    eff("Nhanh Trí (Incisive Deduction)", "Incisive Deduction", "minor", "+8% art speed."),
                    eff("Tĩnh Tâm Suy Nghĩ (Quiet Study)", "Quiet Study", "minor", "+4% cultivation speed from clearer comprehension."),
                ],
            },
            {
                "id": "nghi_van", "name": "Nghi Vấn", "gloss": "Constructive Doubt",
                "small_name": "Nghi Khí", "small": [("evade_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Nghi Thế (Doubt the Stance)", [("evade_pct", [], 2.5)]),
                    ("Thần Thức Sắc (Probing Spirit)", [("than_thuc_pct", [], 2.5)]),
                    ("Tránh Thực (Avoid the Solid)", [("evade_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Vấn Tâm Tự Minh (Self-Questioning Clarity)", "Self-Questioning Clarity", "major",
                             "Your hits against Exposed foes deal +15% more damage and restore 2% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Nghiêng Bước (Side-Glance)", "Side-Glance", "minor", "+5% evade."),
                    eff("Dò Xét (Probe Depth)", "Probe Depth", "minor", "+10% soul sense."),
                ],
            },
            {
                "id": "cau_chan", "name": "Cầu Chân", "gloss": "Seeking Truth",
                "small_name": "Chân Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Chạm Gốc (Touch the Core)", [("crit_chance_pct", [], 2.5)]),
                    ("Chuẩn Xác (Exact Answer)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Mê (Dispel Doubt)", [("resist_pen_pct", [], 1.5), ("ngo_tinh", [], 1.5)]),
                ],
                "major": eff("Nhất Vấn Phá Mê (One Question Shatters Illusion)", "One Question Shatters Illusion", "major",
                             "At 6 Inquiry stacks, your next art hit is a guaranteed crit and deals +25% more damage, resetting Inquiry to 2."),
                "minors": [
                    eff("Đúng Trọng Tâm (On the Mark)", "On the Mark", "minor", "+6% crit chance."),
                    eff("Ghi Chép Đạo Lộ (Field Notes)", "Field Notes", "minor", "Grants bonus insight when discovering ruins and bestiary entries."),
                ],
            },
        ],
        "capstones": [
            cap("quan_sat", "Thiên Vấn Vạn Chiêu (Ten Thousand Questions Read Every Art)", "Ten Thousand Questions Read Every Art", "keystone",
                "Double the evade and accuracy bonuses from Inquiry stacks, and start every fight with 2 Inquiry stacks.",
                "Your block rating is reduced by 25%"),
            cap("phan_bien", "Biện Phá Hư Không (Refute the Formless)", "Refute the Formless", "keystone",
                "When the enemy fires an art, immediately fire a free counter-probe hit (c_trig 0.40, once per 2 s) that applies Exposed.",
                "Your max health is reduced by 10%"),
            cap("cau_chan", "Chân Lý Duy Nhất (The Singular Answer)", "The Singular Answer", "keystone",
                "Your hits gain +25% pierce and +20% armor penetration against enemies with Exposed or Off-Guard.",
                "You deal 12% less damage during the first 3 seconds of combat"),
        ],
    },

    # ------------------------------------------------------------------
    # 265. Tùy Duyên Đạo — Way of Following Affinity (life)
    # ------------------------------------------------------------------
    {
        "id": "tuy_nguyen",
        "name": "Tùy Duyên Đạo",
        "title": "Tùy Duyên Tự Tại",
        "gloss": "Way of Following Affinity",
        "summary": "Fortune-guided adaptability that turns shifting combat states into opportunistic linh lực refunds and lucky strikes.",
        "category": "life",
        "accent": "#E8C574",
        "req": {},
        "silhouette": "sil_tuy_nguyen",
        "road_name": "Tùy Duyên Lộ",
        "road_spec": [("co_duyen_pct", [], 2.5)],
        "start_name": "Gặp Duyên (First Glimpse of Affinity)",
        "theme_stats": [
            "co_duyen_pct", "khi_van", "evade_pct", "crit_chance_pct",
            "linh_luc_regen_pct", "art_cost_pct", "travel_speed_pct", "escape_pct",
        ],
        "facets": [
            {
                "id": "thuan_the", "name": "Thuận Thế", "gloss": "Riding the Current",
                "small_name": "Thuận Khí", "small": [("co_duyen_pct", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Theo Gió (With the Wind)", [("evade_pct", [], 2.5)]),
                    ("Duyên Khởi (Rising Fortune)", [("co_duyen_pct", [], 2.5)]),
                    ("Lướt Sóng (Ride the Crest)", [("evade_pct", [], 1.5), ("khi_van", [], 1.5)]),
                ],
                "major": eff("Thuận Duyên Đắc Khí (Current-Fed Qi)", "Current-Fed Qi", "major",
                             "Whenever you evade or cleanse a debuff, refund 5% max linh lực and gain +8% art speed for 4 s (once per 2 s)."),
                "minors": [
                    eff("Nhẹ Bước Duyên (Light-Footed Luck)", "Light-Footed Luck", "minor", "+5% evade."),
                    eff("Gặp Thời (Right Moment)", "Right Moment", "minor", "+10% world fortune encounter chance."),
                ],
            },
            {
                "id": "ky_ngo", "name": "Kỳ Ngộ", "gloss": "Fortuitous Encounter",
                "small_name": "Ngộ Khí", "small": [("khi_van", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Gặp May (Lucky Turn)", [("khi_van", [], 2.5)]),
                    ("Điểm Sáng (Spark of Luck)", [("crit_chance_pct", [], 2.0)]),
                    ("Chạm Duyên (Brush of Fate)", [("co_duyen_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Kỳ Ngộ Liên Châu (Chain of Fortuity)", "Chain of Fortuity", "major",
                             "Your arts have a 25% chance to refund 30% of their linh lực cost and grant +15% crit chance on the next hit."),
                "minors": [
                    eff("Nhặt Ngọc (Stray Jade)", "Stray Jade", "minor", "+6% crit chance."),
                    eff("Duyên Báu (Treasure Affinity)", "Treasure Affinity", "minor", "Increases rare drop discovery in ruins and Secret Domains."),
                ],
            },
            {
                "id": "tu_tai", "name": "Tự Tại", "gloss": "Unfettered Ease",
                "small_name": "Tự Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("art_cost_pct", [], 1.5)],
                "notables": [
                    ("Thảnh Thơi (Unstrained)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tiết Khí (Effortless Cast)", [("art_cost_pct", [], 2.5)]),
                    ("Du Thuyền (Drifting Boat)", [("linh_luc_regen_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Không Tranh Cưỡng (Unforced Flow)", "Unforced Flow", "major",
                             "Whenever a status expires or is applied on you, restore 3% max linh lực (once per 2.5 s)."),
                "minors": [
                    eff("Khí Nhàn (Unforced Breath)", "Unforced Breath", "minor", "+10% linh lực regeneration."),
                    eff("Dễ Dàng (Light Cost)", "Light Cost", "minor", "-6% art linh lực cost."),
                ],
            },
            {
                "id": "duyen_khoi", "name": "Duyên Khởi", "gloss": "Turning Tide",
                "small_name": "Chuyển Khí", "small": [("co_duyen_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Xoay Vần (Turning Wheel)", [("co_duyen_pct", [], 2.5)]),
                    ("Thoát Hiểm (Slip the Snare)", [("escape_pct", [], 2.5)]),
                    ("Gió Đổi Chiều (Shifting Breeze)", [("travel_speed_pct", [], 2.0), ("evade_pct", [], 1.0)]),
                ],
                "major": eff("Chuyển Nguy Thành An (Turn Peril to Peace)", "Turn Peril to Peace", "major",
                             "When your shield breaks or you suffer a crit, gain a 10% max health ward shield for 3 s and +12% evade (once per 6 s)."),
                "minors": [
                    eff("Đường Thoát (Open Gate)", "Open Gate", "minor", "+10% escape chance."),
                    eff("Bước Nhàn (Leisurely Stride)", "Leisurely Stride", "minor", "+8% travel speed."),
                ],
            },
            {
                "id": "vo_cuong", "name": "Vô Cưỡng", "gloss": "Without Forcing",
                "small_name": "Nhàn Khí", "small": [("khi_van", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Tùy Tâm (As the Heart Moves)", [("khi_van", [], 2.5)]),
                    ("Dòng Chảy (Gentle Stream)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Hợp Duyên (Harmonious Fate)", [("co_duyen_pct", [], 1.5), ("art_cost_pct", [], 1.5)]),
                ],
                "major": eff("Duyên Đến Tự Thành (Fortune Ripens)", "Fortune Ripens", "major",
                             "Every 8 s, gain 1 Affinity Boon stack (cap 3); firing an art consumes all stacks to deal +10% more damage per stack."),
                "minors": [
                    eff("Chờ Gió Lên (Wait for the Breeze)", "Wait for the Breeze", "minor", "+6% art cost reduction."),
                    eff("Lộc Trời (Heavenly Gift)", "Heavenly Gift", "minor", "Occasionally grants extra spirit stones or herbs on peaceful travel."),
                ],
            },
        ],
        "capstones": [
            cap("thuan_the", "Thiên Địa Tùy Duyên (Heaven and Earth Follow Affinity)", "Heaven and Earth Follow Affinity", "keystone",
                "Whenever you gain or lose any combat state or status, restore 2.5% max linh lực and gain +5% evade for 3 s (once per 1.5 s).",
                "Reduces your base attack by 8%"),
            cap("ky_ngo", "Vạn Sự Kỳ Ngộ (Ten Thousand Fortunate Turns)", "Ten Thousand Fortunate Turns", "keystone",
                "Your arts have a 30% chance to fire an extra free follow-up hit (c_trig 0.45, once per 2 s).",
                "Your art linh lực costs are increased by 12%"),
            cap("duyen_khoi", "Tùy Duyên Bất Bại (Unbroken by Fate)", "Unbroken by Fate", "keystone",
                "Your crits have a 40% chance to cleanse 1 debuff and grant a 6% max health shield for 3 s (once per 3 s).",
                "Reduces your maximum health by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 266. Dưỡng Sinh Đạo — Way of Nurturing Vitality (life)
    # ------------------------------------------------------------------
    {
        "id": "duong_sinh",
        "name": "Dưỡng Sinh Đạo",
        "title": "Điều Tức Trường Sinh",
        "gloss": "Way of Nurturing Vitality",
        "summary": "Rhythmic breathing and meridian circulation that harmonize steady health and linh lực regeneration.",
        "category": "life",
        "accent": "#7CD49E",
        "req": {},
        "silhouette": "sil_duong_sinh",
        "road_name": "Dưỡng Sinh Lộ",
        "road_spec": [("health_regen_pct", [], 2.5)],
        "start_name": "Điều Tức (First Breath of Vitality)",
        "theme_stats": [
            "health_regen_pct", "health_regen_inc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct",
            "healing_pct", "healing_taken_pct", "khi_huyet_pct", "lifespan_pct",
        ],
        "facets": [
            {
                "id": "tho_nap", "name": "Thổ Nạp", "gloss": "Rhythmic Breathing",
                "small_name": "Tức Khí", "small": [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Hít Sâu (Deep Inhale)", [("health_regen_pct", [], 2.5)]),
                    ("Thở Đều (Even Exhale)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Điều Hòa (Balanced Breath)", [("health_regen_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Chu Thiên Thổ Nạp (Orbital Breathing)", "Orbital Breathing", "major",
                             "Every 2 s pulse, heal for 1.5% max health and restore 1.5% max linh lực."),
                "minors": [
                    eff("Nhịp Thở Dài (Deep-Rooted Exhale)", "Deep-Rooted Exhale", "minor", "+10% health regeneration."),
                    eff("Khí Tức Miên Miên (Unbroken Breath)", "Unbroken Breath", "minor", "+10% linh lực regeneration."),
                ],
            },
            {
                "id": "tinh_huyet", "name": "Tinh Huyết", "gloss": "Nourishing Blood",
                "small_name": "Huyết Khí", "small": [("khi_huyet_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Bổ Huyết (Enrich the Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Dưỡng Mạch (Nourish Vessels)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Tân (Fresh Marrow)", [("health_regen_inc_pct", [], 2.0), ("khi_huyet_pct", [], 1.0)]),
                ],
                "major": eff("Huyết Khí Tương Sinh (Blood and Qi Harmonized)", "Blood and Qi Harmonized", "major",
                             "While above 70% health, gain +20% linh lực regeneration; while below 70% health, gain +25% healing received."),
                "minors": [
                    eff("Ấm Đạo Nguyên (Warm Dao Source)", "Warm Dao Source", "minor", "+10% healing received."),
                    eff("Cháo Dược Thiện (Medicinal Broth)", "Medicinal Broth", "minor", "Improves cooking and pill recovery effects by +10%."),
                ],
            },
            {
                "id": "can_bang", "name": "Cân Bằng", "gloss": "Yin-Yang Equilibrium",
                "small_name": "Hòa Khí", "small": [("health_regen_inc_pct", [], 1.5), ("linh_luc_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Điều Âm Dương (Balance Yin and Yang)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Linh Huyết Đồng Nguyên (Shared Source)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Thuận Mạch (Smooth Meridian)", [("healing_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Sinh Sinh Bất Tức (Ceaseless Renewal)", "Ceaseless Renewal", "major",
                             "When you are healed, gain +12% damage reduction for 2.5 s (once per 3 s)."),
                "minors": [
                    eff("Dòng Chảy Êm (Gentle Current)", "Gentle Current", "minor", "+12% health regeneration multiplier."),
                    eff("Suối Nguồn Trong (Nurturing Wellspring)", "Nurturing Wellspring", "minor", "+12% linh lực regeneration multiplier."),
                ],
            },
            {
                "id": "truong_tho", "name": "Trường Thọ", "gloss": "Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Tùng Hạc (Pine and Crane)", [("lifespan_pct", [], 3.0)]),
                    ("Bền Gốc (Deep Root)", [("khi_huyet_pct", [], 2.5)]),
                    ("Dưỡng Thọ (Nurture Years)", [("lifespan_pct", [], 2.0), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Quy Tức Dưỡng Nguyên (Tortoise-Breath Preservation)", "Tortoise-Breath Preservation", "major",
                             "Any overhealing beyond full health is converted into a ward shield (up to 12% max health, lasting 4 s)."),
                "minors": [
                    eff("Ngủ Ngon Giấc (Restful Sleep)", "Restful Sleep", "minor", "Reduces fatigue and speeds recovery after seclusion."),
                    eff("Sống Lâu Khỏe Mạnh (Vital Years)", "Vital Years", "minor", "+8% maximum health."),
                ],
            },
            {
                "id": "hoi_xuan", "name": "Hồi Xuân", "gloss": "Returning Spring",
                "small_name": "Xuân Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Mầm Xuân (Spring Sprout)", [("healing_pct", [], 2.5)]),
                    ("Nước Mưa Đầu (First Rain)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Cơ (Spark of Life)", [("healing_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Khô Mộc Phùng Xuân (Withered Wood Meets Spring)", "Withered Wood Meets Spring", "major",
                             "When your health drops below 45%, burst-heal for 12% max health and cleanse 2 debuffs (once per fight)."),
                "minors": [
                    eff("Cỏ Non (Tender Shoot)", "Tender Shoot", "minor", "+10% outgoing healing."),
                    eff("Dưỡng Thảo (Herb Tending)", "Herb Tending", "minor", "+10% herb field growth rate."),
                ],
            },
        ],
        "capstones": [
            cap("tho_nap", "Đại Chu Thiên Vận Chuyển (Grand Orbital Circulation)", "Grand Orbital Circulation", "keystone",
                "Double the healing and linh lực restoration of Orbital Breathing, and gain +25% health and linh lực regeneration.",
                "Reduces your crit chance by 15%"),
            cap("can_bang", "Trường Sinh Bất Lão (Ageless Vitality)", "Ageless Vitality", "keystone",
                "Every 4 s pulse, cleanse 1 debuff and heal 3% max health.",
                "You deal 12% less direct damage"),
            cap("hoi_xuan", "Vạn Vật Hồi Xuân (Ten Thousand Things Renew)", "Ten Thousand Things Renew", "keystone",
                "Whenever you heal, deal 10% of the healed amount as return damage if attacked within 2 s, and gain +20% healing received.",
                "Reduces your evade by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 267. Thoát Tục Đạo — Way of Transcending the Dust (life)
    # ------------------------------------------------------------------
    {
        "id": "thoat_tuc",
        "name": "Thoát Tục Đạo",
        "title": "Bất Nhiễm Hồng Trần",
        "gloss": "Way of Transcending the Dust",
        "summary": "Detached lightness that shakes off weighed and snared grime, turning clean movement into swift grace.",
        "category": "life",
        "accent": "#E6F2F5",
        "req": {},
        "silhouette": "sil_thoat_tuc",
        "road_name": "Thoát Trần Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Phủi Bụi (First Step Beyond the Dust)",
        "theme_stats": [
            "evade_pct", "status_resist_pct", "basic_speed_pct", "art_speed_pct",
            "travel_speed_pct", "escape_pct", "soul_res_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "bat_nhiem", "name": "Bất Nhiễm", "gloss": "Unstained by Dust",
                "small_name": "Tịnh Khí", "small": [("status_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Sen Trong Bùn (Lotus in Mud)", [("status_resist_pct", [], 2.5)]),
                    ("Lòng Sạch (Clear Heart)", [("soul_res_pct", [], 2.5)]),
                    ("Không Bám Bụi (Dustless)", [("status_resist_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Bất Nhiễm Trần Ai (Unstained by Red Dust)", "Unstained by Red Dust", "major",
                             "Gain +20% status resistance against Weighed and Snared; whenever you resist or cleanse a movement debuff, gain +12% basic speed for 4 s."),
                "minors": [
                    eff("Phủi Áo (Brush the Sleeve)", "Brush the Sleeve", "minor", "+10% status resistance."),
                    eff("Tâm Tịnh (Clean Spirit)", "Clean Spirit", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "khinh_than", "name": "Khinh Thân", "gloss": "Weightless Frame",
                "small_name": "Khinh Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Lướt Cỏ (Skim the Grass)", [("evade_pct", [], 2.5)]),
                    ("Nhẹ Như Lông (Feather Light)", [("basic_speed_pct", [], 2.5)]),
                    ("Gió Nâng (Wind-Borne)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Khinh Thân Đạp Tuyết (Tread Snow Without Trace)", "Tread Snow Without Trace", "major",
                             "While you have no active debuffs, gain +12% evade and +10% basic speed."),
                "minors": [
                    eff("Bước Nhẹ (Dustless Footwork)", "Dustless Footwork", "minor", "+5% evade."),
                    eff("Lướt Gió (Wind Skim)", "Wind Skim", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "phat_tuy", "name": "Phất Tụ", "gloss": "Sleeve-Flick Release",
                "small_name": "Phất Khí", "small": [("art_speed_pct", [], 1.5), ("escape_pct", [], 1.5)],
                "notables": [
                    ("Phất Tay Áo (Flick the Sleeve)", [("art_speed_pct", [], 2.5)]),
                    ("Không Lưu Dấu (Leave No Trace)", [("escape_pct", [], 2.5)]),
                    ("Thoát Vây (Slip the Net)", [("evade_pct", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Phất Tụ Thanh Phong (Clear Breeze Sleeve-Flick)", "Clear Breeze Sleeve-Flick", "major",
                             "Every 6 s, automatically cleanse 1 debuff and gain +8% evade for 3 s."),
                "minors": [
                    eff("Tay Áo Gió (Wind Sleeve)", "Wind Sleeve", "minor", "+8% art speed."),
                    eff("Thân Nhanh (Nimble Flight)", "Nimble Flight", "minor", "+12% escape chance."),
                ],
            },
            {
                "id": "van_du", "name": "Vân Du", "gloss": "Cloud Wandering",
                "small_name": "Vân Khí", "small": [("travel_speed_pct", [], 2.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Đạp Mây (Cloud Treading)", [("travel_speed_pct", [], 2.5)]),
                    ("Ngao Du (Free Roaming)", [("evade_pct", [], 2.5)]),
                    ("Đường Xa Nhẹ (Light Journey)", [("travel_speed_pct", [], 2.0), ("accuracy_pct", [], 1.0)]),
                ],
                "major": eff("Vân Du Tứ Hải (Wander Beyond the Dust)", "Wander Beyond the Dust", "major",
                             "When you evade an attack, gain +15% accuracy and +10% crit chance on your next hit (once per 1.5 s)."),
                "minors": [
                    eff("Gió Đưa (Carried by Wind)", "Carried by Wind", "minor", "+10% travel speed."),
                    eff("Mây Trắng (White Cloud)", "White Cloud", "minor", "Reduces travel fatigue and hazard penalties on the world map."),
                ],
            },
            {
                "id": "sieu_thoat", "name": "Siêu Thoát", "gloss": "Transcendent Poise",
                "small_name": "Siêu Khí", "small": [("accuracy_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Đứng Ngoài Cuộc (Above the Fray)", [("accuracy_pct", [], 2.5)]),
                    ("Thanh Thản (Serene Motion)", [("basic_speed_pct", [], 2.5)]),
                    ("Thoát Phàm (Shed the Mundane)", [("evade_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Siêu Thoát Trần Phàm (Shed the Heavy World)", "Shed the Heavy World", "major",
                             "When you fire an art, cleanse 1 debuff and gain +10% evade for 3 s (once per 4 s)."),
                "minors": [
                    eff("Ánh Mắt Thanh (Clear Gaze)", "Clear Gaze", "minor", "+8% accuracy."),
                    eff("Tâm Không Bận (Unburdened Mind)", "Unburdened Mind", "minor", "+8% status resistance."),
                ],
            },
        ],
        "capstones": [
            cap("bat_nhiem", "Vạn Trần Bất Nhiễm (Ten Thousand Dusts Touch Me Not)", "Ten Thousand Dusts Touch Me Not", "keystone",
                "Gain +30% status resistance; whenever you cleanse a debuff, restore 4% max health and 4% max linh lực.",
                "Reduces your defense by 15%"),
            cap("khinh_than", "Đạp Hư Ngự Phong (Tread the Void, Ride the Wind)", "Tread the Void, Ride the Wind", "keystone",
                "Gain +15% evade and +15% basic speed; evading an attack triggers a swift counter hit (c_trig 0.35, once per 1.5 s).",
                "Reduces your maximum health by 12%"),
            cap("sieu_thoat", "Phiêu Diêu Ngoại Vật (Drifting Beyond Things)", "Drifting Beyond Things", "keystone",
                "Immune to speed reduction from debuffs while above 50% linh lực, and gain +15% art speed.",
                "Your block rating is set to 0"),
        ],
    },

    # ------------------------------------------------------------------
    # 268. Bình Đạm Đạo — Way of Plain Serenity (life)
    # ------------------------------------------------------------------
    {
        "id": "binh_an",
        "name": "Bình Đạm Đạo",
        "title": "Bình Đạm Thủ Nhất",
        "gloss": "Way of Plain Serenity",
        "summary": "Calm, even-tempered mastery that dampens volatile crit extremes on both sides in favor of steady consistency.",
        "category": "life",
        "accent": "#B8C4B8",
        "req": {},
        "silhouette": "sil_binh_an",
        "road_name": "Bình Đạm Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Bình Tâm (First Taste of Plain Serenity)",
        "theme_stats": [
            "defense_pct", "resist_pct", "accuracy_pct", "attack_pct",
            "block_rating", "dao_tam", "health_regen_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "tinh_lang", "name": "Tĩnh Lặng", "gloss": "Still Water",
                "small_name": "Tĩnh Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Mặt Hồ Phẳng (Flat Lake)", [("defense_pct", [], 2.5)]),
                    ("Không Gợn Sóng (Rippleless)", [("resist_pct", [], 2.5)]),
                    ("Lòng Tĩnh (Calm Depth)", [("defense_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Tâm Như Chỉ Thủy (Heart Like Still Water)", "Heart Like Still Water", "major",
                             "Enemy crits against you deal 25% less damage, and you gain +10% defense."),
                "minors": [
                    eff("Giữ Nhịp (Keep Pace)", "Keep Pace", "minor", "+8% defense."),
                    eff("Lặng Tiếng (Unrippled Breath)", "Unrippled Breath", "minor", "+8% elemental resistance."),
                ],
            },
            {
                "id": "quan_binh", "name": "Quân Bình", "gloss": "Even Measure",
                "small_name": "Bình Khí", "small": [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Đánh Đều Tay (Even Hand)", [("attack_pct", [], 2.5)]),
                    ("Không Lệch (Unerring Line)", [("accuracy_pct", [], 2.5)]),
                    ("Vững Thế (Square Stance)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Bình Đạm Chân Công (True Plain Skill)", "True Plain Skill", "major",
                             "Gain +14% attack and +14% accuracy, trading flashy bursts for reliable strikes."),
                "minors": [
                    eff("Đòn Chuẩn (Standard Stroke)", "Standard Stroke", "minor", "+8% attack."),
                    eff("Mắt Bình Thường (Level Eye)", "Level Eye", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "thu_nhat", "name": "Thủ Nhất", "gloss": "Holding the One",
                "small_name": "Nhất Khí", "small": [("block_rating", [], 2.0), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Giữ Một Mối (Hold One Thread)", [("block_rating", [], 2.5)]),
                    ("Chịu Đòn Đều (Steady Guard)", [("resist_pct", [], 2.5)]),
                    ("Vững Tâm (Firm Center)", [("block_rating", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Thủ Nhất Bất Loạn (Guard the One)", "Guard the One", "major",
                             "When you block an attack, reduce incoming damage by an additional 10% and restore 2% max health (once per 2 s)."),
                "minors": [
                    eff("Cánh Tay Vững (Steady Arm)", "Steady Arm", "minor", "+12 block rating."),
                    eff("Không Hoảng (Unflustered)", "Unflustered", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "dam_bac", "name": "Đạm Bạc", "gloss": "Frugal Clarity",
                "small_name": "Đạm Khí", "small": [("health_regen_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Cơm Thanh Đạm (Simple Meal)", [("health_regen_pct", [], 2.5)]),
                    ("Ít Dục (Few Desires)", [("dao_tam", [], 2.5)]),
                    ("Sống Giản Dị (Plain Living)", [("health_regen_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Đạm Bạc Minh Chí (Frugality Clarifies Purpose)", "Frugality Clarifies Purpose", "major",
                             "Every 5 s pulse, gain +4% attack and +4% defense (stacks up to 4 times) as long as your health stays above 40%."),
                "minors": [
                    eff("Áo Vải Sạch (Clean Cloth)", "Clean Cloth", "minor", "+10% health regeneration."),
                    eff("Sống Thanh Bạch (Quiet Upkeep)", "Quiet Upkeep", "minor", "Reduces daily sect and formation upkeep costs by 10%."),
                ],
            },
            {
                "id": "thuong_hang", "name": "Thường Hằng", "gloss": "Everyday Constancy",
                "small_name": "Hằng Khí", "small": [("accuracy_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Ngày Qua Ngày (Day by Day)", [("attack_pct", [], 2.0), ("accuracy_pct", [], 1.0)]),
                    ("Bền Lòng (Even Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Không Chấp (Unattached)", [("resist_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Bình Thường Tâm Thị Đạo (Ordinary Mind Is the Way)", "Ordinary Mind Is the Way", "major",
                             "When the enemy lands a crit on you, dampen their next 2 hits by 15% damage (once per 4 s)."),
                "minors": [
                    eff("Thở Đều Đặn (Regular Breath)", "Regular Breath", "minor", "+8% elemental resistance."),
                    eff("Tập Luyện Đều (Daily Drill)", "Daily Drill", "minor", "+4% steady cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_lang", "Vạn Ba Bất Kinh (Ten Thousand Waves Stir Not)", "Ten Thousand Waves Stir Not", "keystone",
                "Cap enemy crit damage against you and gain +18% damage reduction against crits, plus +15% defense.",
                "Your own crit chance is reduced by 20%"),
            cap("quan_binh", "Vô Kỳ Vô Quái (No Tricks, Only Truth)", "No Tricks, Only Truth", "keystone",
                "Your non-crit hits deal +24% more damage and never miss against enemies below +30% evade.",
                "Your crits deal no bonus crit damage (crit multiplier capped)"),
            cap("thu_nhat", "Bình Đạm Trường Cửu (Enduring Plainness)", "Enduring Plainness", "keystone",
                "Gain +15% block rating, +15% elemental resistance, and +15% attack.",
                "Your art speed and basic speed cannot exceed +15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 269. Khát Vọng Đạo — Way of Burning Aspiration (life)
    # ------------------------------------------------------------------
    {
        "id": "khat_vong",
        "name": "Khát Vọng Đạo",
        "title": "Nghịch Cảnh Bùng Cháy",
        "gloss": "Way of Burning Aspiration",
        "summary": "Fierce cultivation drive that erupts into clutch surges of speed, power, and survival when battered below half health.",
        "category": "life",
        "accent": "#E86A4A",
        "req": {},
        "silhouette": "sil_khat_vong",
        "road_name": "Khát Vọng Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Chí Lớn (First Spark of Aspiration)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "basic_speed_pct",
            "art_speed_pct", "khi_huyet_pct", "cultivation_speed_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "chi_lon", "name": "Chí Lớn", "gloss": "Great Ambition",
                "small_name": "Chí Khí", "small": [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Khát Đạo (Thirst for the Way)", [("attack_pct", [], 2.5)]),
                    ("Chí Bất Khuất (Unbent Will)", [("dao_tam", [], 2.5)]),
                    ("Vươn Lên (Reach Higher)", [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Nghịch Cảnh Bùng Phát (Crucible Surge)", "Crucible Surge", "major",
                             "While below 50% health, gain +20% attack and +15% basic speed."),
                "minors": [
                    eff("Nung Nấu (Smoldering Drive)", "Smoldering Drive", "minor", "+8% attack."),
                    eff("Dốc Sức Tu Luyện (Relentless Practice)", "Relentless Practice", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "quyet_liet", "name": "Quyết Liệt", "gloss": "Fierce Resolve",
                "small_name": "Liệt Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Đánh Cược (All-In Strike)", [("crit_chance_pct", [], 2.5)]),
                    ("Lửa Tham Vọng (Fierce Flame)", [("crit_damage_pct", [], 3.0)]),
                    ("Bứt Phá (Break the Limit)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Cảnh Phản Kích (Desperate Counter-Flame)", "Desperate Counter-Flame", "major",
                             "When your health drops below 50%, gain +18% crit chance and +25% crit damage for 6 s (once per 12 s)."),
                "minors": [
                    eff("Mũi Nhọn (Aspiration Edge)", "Aspiration Edge", "minor", "+6% crit chance."),
                    eff("Sức Bật (Recoil Spring)", "Recoil Spring", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "but_pha", "name": "Bứt Phá", "gloss": "Breaking Limits",
                "small_name": "Phá Khí", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Nhanh Hơn Nữa (Faster Still)", [("basic_speed_pct", [], 2.5)]),
                    ("Thúc Giục (Urge the Qi)", [("art_speed_pct", [], 2.5)]),
                    ("Không Chùn Bước (Never Falter)", [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Vượt Ngưỡng Sinh Tử (Surpass the Threshold)", "Surpass the Threshold", "major",
                             "Every 20% health you are missing grants +8% art speed and +6% attack."),
                "minors": [
                    eff("Nhịp Tim Gấp (Racing Pulse)", "Racing Pulse", "minor", "+8% basic speed."),
                    eff("Phát Chiêu Nhanh (Hasty Cast)", "Hasty Cast", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "cuong_nhan", "name": "Cương Nhẫn", "gloss": "Iron Grit",
                "small_name": "Nhẫn Khí", "small": [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Chịu Đòn Tiến Lên (Advance Through Blows)", [("khi_huyet_pct", [], 2.5)]),
                    ("Cắn Răng (Clenched Jaw)", [("attack_pct", [], 2.5)]),
                    ("Sức Sống Mãnh Liệt (Fierce Vitality)", [("khi_huyet_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Thương Tích Thành Lửa (Wounds Fuel the Fire)", "Wounds Fuel the Fire", "major",
                             "When you take damage while below 60% health, restore 3% max linh lực and gain +10% damage on your next hit (once per 2 s)."),
                "minors": [
                    eff("Máu Nóng (Hot Blood)", "Hot Blood", "minor", "+8% maximum health."),
                    eff("Khí Thế Bức Người (Fierce Presence)", "Fierce Presence", "minor", "Boosts breakthrough momentum when attempting risky realm advances."),
                ],
            },
            {
                "id": "thang_hoa", "name": "Thăng Hoa", "gloss": "Ascendant Spark",
                "small_name": "Thăng Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Chạm Đỉnh (Touch the Peak)", [("crit_damage_pct", [], 3.0)]),
                    ("Khát Khao Đột Phá (Breakthrough Hunger)", [("cultivation_speed_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                    ("Tia Sáng Cuối (Last Spark)", [("crit_chance_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Niệm Thăng Hoa (Clutch Ascension)", "Clutch Ascension", "major",
                             "When you drop below 35% health, gain a 14% max health shield for 4 s and immediately reset art cadence (once per fight)."),
                "minors": [
                    eff("Không Chịu Thua (Refuse Defeat)", "Refuse Defeat", "minor", "+10% crit damage."),
                    eff("Lửa Lòng (Inner Furnace)", "Inner Furnace", "minor", "+20% linh lực gained on crits."),
                ],
            },
        ],
        "capstones": [
            cap("chi_lon", "Khát Vọng Bất Diệt (Unquenchable Aspiration)", "Unquenchable Aspiration", "keystone",
                "Once per fight at lethal damage, refuse defeat at 10% max health, gain +30% attack and +25% speed for 6 s.",
                "You take 10% more damage while above 70% health"),
            cap("quyet_liet", "Bất Thành Nhân Tắc Thành Quỷ (Victory or Ruin)", "Victory or Ruin", "keystone",
                "Below 50% health, your hits gain +25% crit chance and leech 8% of damage dealt as health.",
                "Your healing from regeneration is halved"),
            cap("but_pha", "Phá Kén Thành Điệp (Shatter the Cocoon)", "Shatter the Cocoon", "keystone",
                "Each art fired while below 60% health deals +28% more damage and triggers a free follow-up strike (c_trig 0.40, once per 3 s).",
                "Your art linh lực costs increase by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 270. Quy Ẩn Đạo — Way of Returning to the Vale (life)
    # ------------------------------------------------------------------
    {
        "id": "quy_an",
        "name": "Quy Ẩn Đạo",
        "title": "Quy Ẩn Sơn Lâm",
        "gloss": "Way of Returning to the Vale",
        "summary": "Graceful disengagement, veiled mountain calm, and sharp counter-punishes against reckless pursuers.",
        "category": "life",
        "accent": "#6E8F7B",
        "req": {},
        "silhouette": "sil_quy_an",
        "road_name": "Quy Ẩn Lộ",
        "road_spec": [("escape_pct", [], 2.5)],
        "start_name": "Ẩn Tích (First Step into the Vale)",
        "theme_stats": [
            "escape_pct", "stealth", "evade_pct", "travel_speed_pct",
            "crit_chance_pct", "accuracy_pct", "health_regen_pct", "herb_growth_pct",
        ],
        "facets": [
            {
                "id": "an_tich", "name": "Ẩn Tích", "gloss": "Veiled Footprints",
                "small_name": "Ẩn Khí", "small": [("stealth", [], 2.0), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Khuất Bóng (Fade in Mist)", [("stealth", [], 3.0)]),
                    ("Tránh Mũi (Slip the Edge)", [("evade_pct", [], 2.5)]),
                    ("Lẩn Rừng (Forest Cover)", [("stealth", [], 1.5), ("escape_pct", [], 1.5)]),
                ],
                "major": eff("Sơn Lâm Ẩn Thân (Mountain Mist Veil)", "Mountain Mist Veil", "major",
                             "At fight start, gain Veiled for 4 s and +15% evade while Veiled."),
                "minors": [
                    eff("Áo Rêu Xanh (Moss Cloak)", "Moss Cloak", "minor", "+12 stealth."),
                    eff("Lùi Một Bước (Vale-Bound Step)", "Vale-Bound Step", "minor", "+5% evade."),
                ],
            },
            {
                "id": "thoai_lui", "name": "Thoái Lui", "gloss": "Graceful Retreat",
                "small_name": "Thoái Khí", "small": [("escape_pct", [], 2.0), ("travel_speed_pct", [], 1.5)],
                "notables": [
                    ("Rút Êm (Clean Exit)", [("escape_pct", [], 3.0)]),
                    ("Đường Rừng Quen (Familiar Trail)", [("travel_speed_pct", [], 2.5)]),
                    ("Nhường Ba Thước (Yield Three Paces)", [("escape_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Dĩ Thoái Vi Tiến (Retreat to Advance)", "Retreat to Advance", "major",
                             "When you evade an attack, gain +18% crit chance on your next strike and restore 2% max health (once per 2 s)."),
                "minors": [
                    eff("Biết Thời Thoái (Know When to Yield)", "Know When to Yield", "minor", "+12% escape chance."),
                    eff("Đường Tắt Núi (Mountain Shortcut)", "Mountain Shortcut", "minor", "+10% travel speed."),
                ],
            },
            {
                "id": "phan_sat", "name": "Phản Sát", "gloss": "Punishing the Pursuer",
                "small_name": "Phục Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Bẫy Đá (Rockfall Ambush)", [("crit_chance_pct", [], 2.5)]),
                    ("Nhắm Kẻ Đuổi (Aim at the Chaser)", [("accuracy_pct", [], 2.5)]),
                    ("Đánh Lén (Ambush Cut)", [("crit_chance_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Truy Kích Tất Phạt (Punish the Pursuer)", "Punish the Pursuer", "major",
                             "When the enemy misses you or fires an art while you are Veiled, fire a counter-ambush hit (c_trig 0.45, once per 2 s) that applies Off-Guard."),
                "minors": [
                    eff("Mũi Tên Rừng (Forest Arrow)", "Forest Arrow", "minor", "+10% accuracy."),
                    eff("Đòn Bất Ngờ (Sudden Strike)", "Sudden Strike", "minor", "+6% crit chance."),
                ],
            },
            {
                "id": "son_cu", "name": "Sơn Cư", "gloss": "Mountain Hermitage",
                "small_name": "Cư Khí", "small": [("health_regen_pct", [], 1.5), ("herb_growth_pct", [], 2.0)],
                "notables": [
                    ("Suối Núi (Mountain Spring)", [("health_regen_pct", [], 2.5)]),
                    ("Vườn Thảo Dược (Hermit Herb Patch)", [("herb_growth_pct", [], 3.0)]),
                    ("Tĩnh Cư (Quiet Abode)", [("health_regen_pct", [], 1.5), ("stealth", [], 1.5)]),
                ],
                "major": eff("Tùng Phong Dưỡng Thần (Pine-Wind Recovery)", "Pine-Wind Recovery", "major",
                             "Every 4 s pulse while above 40% linh lực, heal 2.5% max health and gain Veiled for 1.5 s (once per 8 s)."),
                "minors": [
                    eff("Trà Thông (Pine Needle Tea)", "Pine Needle Tea", "minor", "+10% health regeneration."),
                    eff("Trồng Thuốc (Herb Cultivation)", "Herb Cultivation", "minor", "+12% herb field growth."),
                ],
            },
            {
                "id": "an_the", "name": "Ẩn Thế", "gloss": "Hidden from the World",
                "small_name": "Thế Khí", "small": [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Vô Ảnh (No Shadow)", [("evade_pct", [], 2.5)]),
                    ("Tĩnh Quan (Quiet Watch)", [("accuracy_pct", [], 2.5)]),
                    ("Về Núi (Return to the Peaks)", [("escape_pct", [], 1.5), ("health_regen_pct", [], 1.5)]),
                ],
                "major": eff("Thâm Sơn Bất Lộ (Hidden in Deep Peaks)", "Hidden in Deep Peaks", "major",
                             "While Veiled, your hits deal +20% more damage and ignore 25% block."),
                "minors": [
                    eff("Bóng Tùng (Pine Shadow)", "Pine Shadow", "minor", "+10% evade while above 50% health."),
                    eff("Rời Bụi Trần (Leave the Roads)", "Leave the Roads", "minor", "Reduces hostile encounter frequency while traveling."),
                ],
            },
        ],
        "capstones": [
            cap("an_tich", "Quy Ẩn Vô Tung (Vanish Into the Vale)", "Vanish Into the Vale", "keystone",
                "Every 8 s, gain Veiled for 3 s; while Veiled, gain +25% evade and +20% crit chance.",
                "Reduces your maximum health by 10%"),
            cap("thoai_lui", "Tị Thực Kích Hư (Shun the Solid, Strike the Hollow)", "Shun the Solid, Strike the Hollow", "keystone",
                "Guaranteed escape from non-forced duels, and in combat every evade restores 4% max health and 4% max linh lực (once per 2 s).",
                "You deal 12% less damage to targets that have not missed you"),
            cap("phan_sat", "Sơn Quỷ Phục Kích (Mountain Shade Ambush)", "Mountain Shade Ambush", "keystone",
                "Your first hit out of Veiled is a guaranteed crit dealing +35% more damage and applying Snared for 3 s.",
                "Reduces your defense by 15%"),
        ],
    },
]

RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("pham_tam", "Undying Mortal Heart"), ("thoat_tuc", "Drifting Beyond Things")),
    (("binh_an", "Ten Thousand Waves Stir Not"), ("khat_vong", "Victory or Ruin")),
    (("van_hoi", "Ten Thousand Questions Read Every Art"), ("quy_an", "Vanish Into the Vale")),
    (("tuy_nguyen", "Heaven and Earth Follow Affinity"), ("binh_an", "Enduring Plainness")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("thoat_tuc", "Tread the Void, Ride the Wind"): (["evade"], []),
    ("binh_an", "No Tricks, Only Truth"): ([], ["crit_bonus"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 263. pham_tam ===
    "Unmoved Mortal Heart": _dao_eff(
        "pham_tam",
        "When you suffer a mental or soul status, cleanse 1 debuff and gain +15% soul resistance for 4 s (once per 6 s).",
        [
            {"id": "eff:Unmoved Mortal Heart proc", "on": "status_applied", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"count": 1}}, {"mod": {"soul_res": 15, "for": 4}}]},
        ],
    ),
    "Remember the Root": _dao_eff(
        "pham_tam",
        "+12% soul resistance.",
        [{"id": "eff:Remember the Root", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Hearth Ember": _world_eff(
        "pham_tam",
        "Reduces heart demon buildup during breakthroughs and seclusion.",
        "tam_ma",
    ),
    "Pierce the Ornate": _dao_eff(
        "pham_tam",
        "Gain +10% pierce and +10% armor penetration against foes with active buffs (doubled if they have 3 or more buffs).",
        [
            {"id": "eff:Pierce the Ornate 1", "on": "always",
             "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}],
             "do": [{"mod": {"pierce": 10, "pen": 10}}]},
            {"id": "eff:Pierce the Ornate 3", "on": "always",
             "if": [{"read": "foe.buff_elements", "op": ">=", "value": 3}],
             "do": [{"mod": {"pierce": 10, "pen": 10}}]},
        ],
    ),
    "Strip the Veil": _dao_eff(
        "pham_tam",
        "Your hits have a 20% chance to strip 1 enemy buff (once per 4 s).",
        [{"id": "eff:Strip the Veil", "on": "hit_landed", "chance": 0.20, "limit": {"cooldown": 4.0},
          "do": [{"strip": {"target": "foe", "count": 1}}]}],
    ),
    "Direct Gaze": _dao_eff(
        "pham_tam",
        "+10% accuracy.",
        [{"id": "eff:Direct Gaze", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Calloused Endurance": _dao_eff(
        "pham_tam",
        "Each time you are hit, gain 1 Humble Grit stack (cap 5), granting +3% damage reduction per stack.",
        [
            {"id": "eff:Calloused Endurance hit", "on": "was_hit",
             "do": [{"counter": {"id": "pham_tam_grit", "add": 1}}]},
            {"id": "eff:Calloused Endurance mod", "on": "always",
             "scale": {"read": "own.counter.pham_tam_grit", "per": 1, "cap": 5},
             "do": [{"mod": {"dampen_taken": 3}}]},
        ],
        counters=[{"id": "pham_tam_grit", "cap": 5}],
    ),
    "Mortal Sinew": _dao_eff(
        "pham_tam",
        "+10% status resistance.",
        [{"id": "eff:Mortal Sinew", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Deep Plowing": _world_eff(
        "pham_tam",
        "Improves mission income and mortal craft yields by +8%.",
        "missions",
    ),
    "Unadorned Truth": _dao_eff(
        "pham_tam",
        "When the enemy gains a buff, your next hit deals +18% more damage and ignores 20% ward shield (once per 3 s).",
        [
            {"id": "eff:Unadorned Truth trig", "on": "buff_gained", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"dmg_more": 18, "bypass": 20, "for": 5}}]},
        ],
    ),
    "Homespun Robe": _dao_eff(
        "pham_tam",
        "+15% ward bypass.",
        [{"id": "eff:Homespun Robe", "on": "always", "do": [{"mod": {"bypass": 15}}]}],
    ),
    "Unentangled Heart": _dao_eff(
        "pham_tam",
        "+8% pierce.",
        [{"id": "eff:Unentangled Heart", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "One Mortal Thought": _dao_eff(
        "pham_tam",
        "At fight start and every 10 s, restore 4% max health and cleanse 1 debuff.",
        [
            {"id": "eff:One Mortal Thought start", "on": "fight_start",
             "do": [{"heal": {"share": 0.04}}, {"cleanse": {"count": 1}}]},
            {"id": "eff:One Mortal Thought pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"heal": {"share": 0.04}}, {"cleanse": {"count": 1}}]},
        ],
    ),
    "Plain Tea": _dao_eff(
        "pham_tam",
        "+6% health regeneration.",
        [{"id": "eff:Plain Tea", "on": "always", "do": [{"mod": {"hregen": 6}}]}],
    ),
    "Old Counsel": _world_eff(
        "pham_tam",
        "Deepens bonds with mortal and sect companions in world encounters.",
        "npc_ties",
    ),
    "Undying Mortal Heart": _dao_eff(
        "pham_tam",
        "Once per fight when reduced to lethal damage, refuse defeat at 15% max health and cleanse all debuffs.",
        [
            {"id": "eff:Undying Mortal Heart ref", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.15}}, {"cleanse": {"count": 6}}]},
            {"id": "eff:Undying Mortal Heart draw", "on": "always",
             "do": [{"mod": {"regen": -10}}]},
        ],
    ),
    "Plain Truth Shatters Splendor": _dao_eff(
        "pham_tam",
        "Your hits against buffed enemies ignore block and deal +22% more damage.",
        [{"id": "eff:Plain Truth Shatters Splendor", "on": "always",
          "if": [{"read": "foe.buff_elements", "op": ">=", "value": 1}],
          "do": [{"mod": {"ignore_block": 1, "dmg_more": 22}}]}],
    ),
    "Hundred-Tempered Mortal Frame": _dao_eff(
        "pham_tam",
        "Gain +18% status resistance and +15% soul resistance; every 5 hits taken heals you for 5% max health.",
        [
            {"id": "eff:Hundred-Tempered Mortal Frame stat", "on": "always",
             "do": [{"mod": {"status_resist": 18, "soul_res": 15, "crit_mult": -20}}]},
            {"id": "eff:Hundred-Tempered Mortal Frame cnt", "on": "was_hit",
             "do": [{"counter": {"id": "pham_tam_hits_taken", "add": 1}}]},
            {"id": "eff:Hundred-Tempered Mortal Frame heal", "on": "was_hit",
             "if": [{"read": "own.counter.pham_tam_hits_taken", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "pham_tam_hits_taken", "set": 0}}, {"heal": {"share": 0.05}}]},
        ],
        counters=[{"id": "pham_tam_hits_taken", "cap": 5}],
    ),

    # === 264. van_hoi ===
    "Pattern Dissection": _dao_eff(
        "van_hoi",
        "Each time the enemy fires an art, gain 1 Inquiry stack (cap 6), granting +3% evade and +4% accuracy per stack.",
        [
            {"id": "eff:Pattern Dissection cnt", "on": "foe_art_fired",
             "do": [{"counter": {"id": "van_hoi_inquiry", "add": 1}}]},
            {"id": "eff:Pattern Dissection mod", "on": "always",
             "scale": {"read": "own.counter.van_hoi_inquiry", "per": 1, "cap": 6},
             "do": [{"mod": {"evade": 3, "acc": 4}}]},
        ],
        counters=[{"id": "van_hoi_inquiry", "cap": 6}],
    ),
    "Note the Cadence": _dao_eff(
        "van_hoi",
        "+8% accuracy.",
        [{"id": "eff:Note the Cadence", "on": "always", "do": [{"mod": {"acc": 8}}]}],
    ),
    "Marginalia": _world_eff(
        "van_hoi",
        "+2 comprehension for learning and mastering techniques.",
        "technique_learn",
    ),
    "Unanswered Question": _dao_eff(
        "van_hoi",
        "When you evade an enemy attack, apply 1 Exposed stack for 4 s and gain +12% armor penetration for 4 s (once per 2 s).",
        [
            {"id": "eff:Unanswered Question proc", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 4}},
                    {"mod": {"pen": 12, "for": 4}}]},
        ],
    ),
    "Spot the Slip": _dao_eff(
        "van_hoi",
        "+10% armor penetration.",
        [{"id": "eff:Spot the Slip", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Strike the Gap": _dao_eff(
        "van_hoi",
        "+8% pierce.",
        [{"id": "eff:Strike the Gap", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Deductive Surge": _dao_eff(
        "van_hoi",
        "Every 3 Inquiry stacks gained grant +10% art speed and +10% crit chance for 5 s.",
        [
            {"id": "eff:Deductive Surge trig", "on": "foe_art_fired",
             "if": [{"read": "own.counter.van_hoi_inquiry", "op": ">=", "value": 3}],
             "limit": {"cooldown": 5.0},
             "do": [{"mod": {"art_speed": 10, "crit": 10, "for": 5}}]},
        ],
    ),
    "Incisive Deduction": _dao_eff(
        "van_hoi",
        "+8% art speed.",
        [{"id": "eff:Incisive Deduction", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Quiet Study": _world_eff(
        "van_hoi",
        "+4% cultivation speed from clearer comprehension.",
        "cultivation",
    ),
    "Self-Questioning Clarity": _dao_eff(
        "van_hoi",
        "Your hits against Exposed foes deal +15% more damage and restore 2% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Self-Questioning Clarity mod", "on": "always",
             "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Self-Questioning Clarity qi", "on": "hit_landed", "limit": {"cooldown": 1.5},
             "if": [{"read": "foe.status.exposed", "op": ">=", "value": 1}],
             "do": [{"gain_qi": {"share": 0.02}}]},
        ],
    ),
    "Side-Glance": _dao_eff(
        "van_hoi",
        "+5% evade.",
        [{"id": "eff:Side-Glance", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Probe Depth": _dao_eff(
        "van_hoi",
        "+10% soul sense.",
        [{"id": "eff:Probe Depth", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "One Question Shatters Illusion": _dao_eff(
        "van_hoi",
        "At 6 Inquiry stacks, your next art hit is a guaranteed crit and deals +25% more damage, resetting Inquiry to 2.",
        [
            {"id": "eff:One Question Shatters Illusion mod", "on": "always",
             "if": [{"read": "own.counter.van_hoi_inquiry", "op": ">=", "value": 6}],
             "do": [{"mod": {"sure_crit": 1, "dmg_more": 25}}]},
            {"id": "eff:One Question Shatters Illusion reset", "on": "art_fired",
             "if": [{"read": "own.counter.van_hoi_inquiry", "op": ">=", "value": 6}],
             "do": [{"counter": {"id": "van_hoi_inquiry", "set": 2}}]},
        ],
        counters=[{"id": "van_hoi_inquiry", "cap": 6}],
    ),
    "On the Mark": _dao_eff(
        "van_hoi",
        "+6% crit chance.",
        [{"id": "eff:On the Mark", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Field Notes": _world_eff(
        "van_hoi",
        "Grants bonus insight when discovering ruins and bestiary entries.",
        "bestiary",
    ),
    "Ten Thousand Questions Read Every Art": _dao_eff(
        "van_hoi",
        "Double the evade and accuracy bonuses from Inquiry stacks, and start every fight with 2 Inquiry stacks.",
        [
            {"id": "eff:Ten Thousand Questions start", "on": "fight_start",
             "do": [{"counter": {"id": "van_hoi_inquiry", "add": 2}}]},
            {"id": "eff:Ten Thousand Questions mod", "on": "always",
             "scale": {"read": "own.counter.van_hoi_inquiry", "per": 1, "cap": 6},
             "do": [{"mod": {"evade": 3, "acc": 4}}]},
            {"id": "eff:Ten Thousand Questions drawback", "on": "always",
             "do": [{"mod": {"block": -25}}]},
        ],
        counters=[{"id": "van_hoi_inquiry", "cap": 6}],
    ),
    "Refute the Formless": _dao_eff(
        "van_hoi",
        "When the enemy fires an art, immediately fire a free counter-probe hit (c_trig 0.40, once per 2 s) that applies Exposed.",
        [{"id": "eff:Refute the Formless", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c_trig": 0.40, "tags": ["life"]}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 4}}]}],
    ),
    "The Singular Answer": _dao_eff(
        "van_hoi",
        "Your hits gain +25% pierce and +20% armor penetration against enemies with Exposed or Off-Guard.",
        [
            {"id": "eff:The Singular Answer mod", "on": "always",
             "if": [{"any": [{"read": "foe.status.exposed", "op": ">=", "value": 1},
                             {"read": "foe.status.off_guard", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"pierce": 25, "pen": 20}}]},
            {"id": "eff:The Singular Answer drawback", "on": "always",
             "if": [{"read": "time", "op": "<", "value": 3.0}],
             "do": [{"mod": {"dmg_more": -12}}]},
        ],
    ),

    # === 265. tuy_nguyen ===
    "Current-Fed Qi": _dao_eff(
        "tuy_nguyen",
        "Whenever you evade or cleanse a debuff, refund 5% max linh lực and gain +8% art speed for 4 s (once per 2 s).",
        [
            {"id": "eff:Current-Fed Qi evade", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"share": 0.05}}, {"mod": {"art_speed": 8, "for": 4}}]},
            {"id": "eff:Current-Fed Qi cleanse", "on": "cleansed", "limit": {"cooldown": 2.0},
             "do": [{"gain_qi": {"share": 0.05}}, {"mod": {"art_speed": 8, "for": 4}}]},
        ],
    ),
    "Light-Footed Luck": _dao_eff(
        "tuy_nguyen",
        "+5% evade.",
        [{"id": "eff:Light-Footed Luck", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Right Moment": _world_eff(
        "tuy_nguyen",
        "+10% world fortune encounter chance.",
        "world_events",
    ),
    "Chain of Fortuity": _dao_eff(
        "tuy_nguyen",
        "Your arts have a 25% chance to refund 30% of their linh lực cost and grant +15% crit chance on the next hit.",
        [
            {"id": "eff:Chain of Fortuity proc", "on": "art_fired", "chance": 0.25,
             "do": [{"refund": {"qi_share": 0.30}}, {"mod": {"crit": 15, "for": 4}}]},
        ],
    ),
    "Stray Jade": _dao_eff(
        "tuy_nguyen",
        "+6% crit chance.",
        [{"id": "eff:Stray Jade", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Treasure Affinity": _world_eff(
        "tuy_nguyen",
        "Increases rare drop discovery in ruins and Secret Domains.",
        "loot",
    ),
    "Unforced Flow": _dao_eff(
        "tuy_nguyen",
        "Whenever a status expires or is applied on you, restore 3% max linh lực (once per 2.5 s).",
        [{"id": "eff:Unforced Flow", "on": "status_applied", "limit": {"cooldown": 2.5},
          "do": [{"gain_qi": {"share": 0.03}}]}],
    ),
    "Unforced Breath": _dao_eff(
        "tuy_nguyen",
        "+10% linh lực regeneration.",
        [{"id": "eff:Unforced Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Light Cost": _dao_eff(
        "tuy_nguyen",
        "-6% art linh lực cost.",
        [{"id": "eff:Light Cost", "on": "always", "do": [{"mod": {"cost_red": 0.06}}]}],
    ),
    "Turn Peril to Peace": _dao_eff(
        "tuy_nguyen",
        "When your shield breaks or you suffer a crit, gain a 10% max health ward shield for 3 s and +12% evade (once per 6 s).",
        [
            {"id": "eff:Turn Peril to Peace brk", "on": "shield_broken", "limit": {"cooldown": 6.0},
             "do": [{"shield": {"hp_share": 0.10, "dur": 3}}, {"mod": {"evade": 12, "for": 3}}]},
        ],
    ),
    "Open Gate": _dao_eff(
        "tuy_nguyen",
        "+10% escape chance.",
        [{"id": "eff:Open Gate", "on": "always", "do": [{"mod": {"escape": 10}}]}],
    ),
    "Leisurely Stride": _world_eff(
        "tuy_nguyen",
        "+8% travel speed.",
        "travel",
    ),
    "Fortune Ripens": _dao_eff(
        "tuy_nguyen",
        "Every 8 s, gain 1 Affinity Boon stack (cap 3); firing an art consumes all stacks to deal +10% more damage per stack.",
        [
            {"id": "eff:Fortune Ripens pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"counter": {"id": "tuy_nguyen_boon", "add": 1}}]},
            {"id": "eff:Fortune Ripens mod", "on": "always",
             "scale": {"read": "own.counter.tuy_nguyen_boon", "per": 1, "cap": 3},
             "do": [{"mod": {"dmg_more": 10}}]},
            {"id": "eff:Fortune Ripens spend", "on": "art_fired",
             "if": [{"read": "own.counter.tuy_nguyen_boon", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "tuy_nguyen_boon", "set": 0}}]},
        ],
        counters=[{"id": "tuy_nguyen_boon", "cap": 3}],
    ),
    "Wait for the Breeze": _dao_eff(
        "tuy_nguyen",
        "+6% art cost reduction.",
        [{"id": "eff:Wait for the Breeze", "on": "always", "do": [{"mod": {"cost_red": 0.06}}]}],
    ),
    "Heavenly Gift": _world_eff(
        "tuy_nguyen",
        "Occasionally grants extra spirit stones or herbs on peaceful travel.",
        "world_economy",
    ),
    "Heaven and Earth Follow Affinity": _dao_eff(
        "tuy_nguyen",
        "Whenever you gain or lose any combat state or status, restore 2.5% max linh lực and gain +5% evade for 3 s (once per 1.5 s).",
        [
            {"id": "eff:Heaven and Earth Follow Affinity proc", "on": "status_applied", "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"share": 0.025}}, {"mod": {"evade": 5, "for": 3}}]},
            {"id": "eff:Heaven and Earth Follow Affinity draw", "on": "always",
             "do": [{"mod": {"dmg_more": -8}}]},
        ],
    ),
    "Ten Thousand Fortunate Turns": _dao_eff(
        "tuy_nguyen",
        "Your arts have a 30% chance to fire an extra free follow-up hit (c_trig 0.45, once per 2 s).",
        [
            {"id": "eff:Ten Thousand Fortunate Turns hit", "on": "art_fired", "chance": 0.30, "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"c_trig": 0.45, "tags": ["life"]}}]},
            {"id": "eff:Ten Thousand Fortunate Turns draw", "on": "always",
             "do": [{"mod": {"cost_red": -0.12}}]},
        ],
    ),
    "Unbroken by Fate": _dao_eff(
        "tuy_nguyen",
        "Your crits have a 40% chance to cleanse 1 debuff and grant a 6% max health shield for 3 s (once per 3 s).",
        [{"id": "eff:Unbroken by Fate", "on": "crit", "chance": 0.40, "limit": {"cooldown": 3.0},
          "do": [{"cleanse": {"count": 1}}, {"shield": {"hp_share": 0.06, "dur": 3}}]}],
    ),

    # === 266. duong_sinh ===
    "Orbital Breathing": _dao_eff(
        "duong_sinh",
        "Every 2 s pulse, heal for 1.5% max health and restore 1.5% max linh lực.",
        [{"id": "eff:Orbital Breathing", "on": "pulse", "limit": {"cooldown": 2.0},
          "do": [{"heal": {"share": 0.015}}, {"gain_qi": {"share": 0.015}}]}],
    ),
    "Deep-Rooted Exhale": _dao_eff(
        "duong_sinh",
        "+10% health regeneration.",
        [{"id": "eff:Deep-Rooted Exhale", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Unbroken Breath": _dao_eff(
        "duong_sinh",
        "+10% linh lực regeneration.",
        [{"id": "eff:Unbroken Breath", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Blood and Qi Harmonized": _dao_eff(
        "duong_sinh",
        "While above 70% health, gain +20% linh lực regeneration; while below 70% health, gain +25% healing received.",
        [
            {"id": "eff:Blood and Qi Harmonized hi", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.70}],
             "do": [{"mod": {"regen": 20}}]},
            {"id": "eff:Blood and Qi Harmonized lo", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.70}],
             "do": [{"mod": {"heal_taken": 25}}]},
        ],
    ),
    "Warm Dao Source": _dao_eff(
        "duong_sinh",
        "+10% healing received.",
        [{"id": "eff:Warm Dao Source", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Medicinal Broth": _world_eff(
        "duong_sinh",
        "Improves cooking and pill recovery effects by +10%.",
        "cooking",
    ),
    "Ceaseless Renewal": _dao_eff(
        "duong_sinh",
        "When you are healed, gain +12% damage reduction for 2.5 s (once per 3 s).",
        [
            {"id": "eff:Ceaseless Renewal proc", "on": "heal_restored", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"dampen_taken": 12, "for": 2.5}}]},
        ],
    ),
    "Gentle Current": _dao_eff(
        "duong_sinh",
        "+12% health regeneration multiplier.",
        [{"id": "eff:Gentle Current", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Nurturing Wellspring": _dao_eff(
        "duong_sinh",
        "+12% linh lực regeneration multiplier.",
        [{"id": "eff:Nurturing Wellspring", "on": "always", "do": [{"mod": {"hregen_inc": 6, "regen": 6}}]}],
    ),
    "Tortoise-Breath Preservation": _dao_eff(
        "duong_sinh",
        "Any overhealing beyond full health is converted into a ward shield (up to 12% max health, lasting 4 s).",
        [{"id": "eff:Tortoise-Breath Preservation", "on": "heal_overflow", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"hp_share": 0.08, "dur": 4}}]}],
    ),
    "Restful Sleep": _world_eff(
        "duong_sinh",
        "Reduces fatigue and speeds recovery after seclusion.",
        "seclusion",
    ),
    "Vital Years": _dao_eff(
        "duong_sinh",
        "+8% maximum health.",
        [{"id": "eff:Vital Years", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Withered Wood Meets Spring": _dao_eff(
        "duong_sinh",
        "When your health drops below 45%, burst-heal for 12% max health and cleanse 2 debuffs (once per fight).",
        [{"id": "eff:Withered Wood Meets Spring", "on": "was_hit", "limit": {"per_fight": 1},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.45}],
          "do": [{"heal": {"share": 0.12}}, {"cleanse": {"count": 2}}]}],
    ),
    "Tender Shoot": _dao_eff(
        "duong_sinh",
        "+10% outgoing healing.",
        [{"id": "eff:Tender Shoot", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Herb Tending": _world_eff(
        "duong_sinh",
        "+10% herb field growth rate.",
        "herb_field",
    ),
    "Grand Orbital Circulation": _dao_eff(
        "duong_sinh",
        "Double the healing and linh lực restoration of Orbital Breathing, and gain +25% health and linh lực regeneration.",
        [
            {"id": "eff:Grand Orbital Circulation pulse", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.015}}, {"gain_qi": {"share": 0.015}}]},
            {"id": "eff:Grand Orbital Circulation mod", "on": "always",
             "do": [{"mod": {"hregen": 25, "regen": 25, "crit": -15}}]},
        ],
    ),
    "Ageless Vitality": _dao_eff(
        "duong_sinh",
        "Every 4 s pulse, cleanse 1 debuff and heal 3% max health.",
        [
            {"id": "eff:Ageless Vitality pulse", "on": "pulse", "limit": {"cooldown": 4.0},
             "do": [{"cleanse": {"count": 1}}, {"heal": {"share": 0.03}}]},
            {"id": "eff:Ageless Vitality draw", "on": "always",
             "do": [{"mod": {"dmg_more": -12}}]},
        ],
    ),
    "Ten Thousand Things Renew": _dao_eff(
        "duong_sinh",
        "Whenever you heal, deal 10% of the healed amount as return damage if attacked within 2 s, and gain +20% healing received.",
        [
            {"id": "eff:Ten Thousand Things Renew ret", "on": "was_hit",
             "if": [{"read": "own.since.heal_restored", "op": "<=", "value": 2}],
             "do": [{"return_damage": {"share": 0.12}}]},
            {"id": "eff:Ten Thousand Things Renew mod", "on": "always",
             "do": [{"mod": {"heal_taken": 20, "evade": -12}}]},
        ],
    ),

    # === 267. thoat_tuc ===
    "Unstained by Red Dust": _dao_eff(
        "thoat_tuc",
        "Gain +20% status resistance against Weighed and Snared; whenever you resist or cleanse a movement debuff, gain +12% basic speed for 4 s.",
        [
            {"id": "eff:Unstained by Red Dust res", "on": "always",
             "do": [{"mod": {"status_resist": 20}}]},
            {"id": "eff:Unstained by Red Dust proc", "on": "cleansed", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"basic_speed": 12, "for": 4}}]},
        ],
    ),
    "Brush the Sleeve": _dao_eff(
        "thoat_tuc",
        "+10% status resistance.",
        [{"id": "eff:Brush the Sleeve", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Clean Spirit": _dao_eff(
        "thoat_tuc",
        "+10% soul resistance.",
        [{"id": "eff:Clean Spirit", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Tread Snow Without Trace": _dao_eff(
        "thoat_tuc",
        "While you have no active debuffs, gain +12% evade and +10% basic speed.",
        [{"id": "eff:Tread Snow Without Trace", "on": "always",
          "if": [{"read": "own.distinct_statuses", "op": "==", "value": 0}],
          "do": [{"mod": {"evade": 12, "basic_speed": 10}}]}],
    ),
    "Dustless Footwork": _dao_eff(
        "thoat_tuc",
        "+5% evade.",
        [{"id": "eff:Dustless Footwork", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Wind Skim": _dao_eff(
        "thoat_tuc",
        "+8% basic speed.",
        [{"id": "eff:Wind Skim", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Clear Breeze Sleeve-Flick": _dao_eff(
        "thoat_tuc",
        "Every 6 s, automatically cleanse 1 debuff and gain +8% evade for 3 s.",
        [
            {"id": "eff:Clear Breeze Sleeve-Flick proc", "on": "pulse", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"count": 1}}, {"mod": {"evade": 8, "for": 3}}]},
        ],
    ),
    "Wind Sleeve": _dao_eff(
        "thoat_tuc",
        "+8% art speed.",
        [{"id": "eff:Wind Sleeve", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Nimble Flight": _dao_eff(
        "thoat_tuc",
        "+12% escape chance.",
        [{"id": "eff:Nimble Flight", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Wander Beyond the Dust": _dao_eff(
        "thoat_tuc",
        "When you evade an attack, gain +15% accuracy and +10% crit chance on your next hit (once per 1.5 s).",
        [
            {"id": "eff:Wander Beyond the Dust ev", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"mod": {"acc": 15, "crit": 10, "for": 3}}]},
        ],
    ),
    "Carried by Wind": _world_eff(
        "thoat_tuc",
        "+10% travel speed.",
        "travel",
    ),
    "White Cloud": _world_eff(
        "thoat_tuc",
        "Reduces travel fatigue and hazard penalties on the world map.",
        "world_map",
    ),
    "Shed the Heavy World": _dao_eff(
        "thoat_tuc",
        "When you fire an art, cleanse 1 debuff and gain +10% evade for 3 s (once per 4 s).",
        [
            {"id": "eff:Shed the Heavy World art", "on": "art_fired", "limit": {"cooldown": 4.0},
             "do": [{"cleanse": {"count": 1}}, {"mod": {"evade": 10, "for": 3}}]},
        ],
    ),
    "Clear Gaze": _dao_eff(
        "thoat_tuc",
        "+8% accuracy.",
        [{"id": "eff:Clear Gaze", "on": "always", "do": [{"mod": {"acc": 8}}]}],
    ),
    "Unburdened Mind": _dao_eff(
        "thoat_tuc",
        "+8% status resistance.",
        [{"id": "eff:Unburdened Mind", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Ten Thousand Dusts Touch Me Not": _dao_eff(
        "thoat_tuc",
        "Gain +30% status resistance; whenever you cleanse a debuff, restore 4% max health and 4% max linh lực.",
        [
            {"id": "eff:Ten Thousand Dusts stat", "on": "always",
             "do": [{"mod": {"status_resist": 30, "resist": -15}}]},
            {"id": "eff:Ten Thousand Dusts cln", "on": "cleansed", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.04}}, {"gain_qi": {"share": 0.04}}]},
        ],
    ),
    "Tread the Void, Ride the Wind": _dao_eff(
        "thoat_tuc",
        "Gain +15% evade and +15% basic speed; evading an attack triggers a swift counter hit (c_trig 0.35, once per 1.5 s).",
        [
            {"id": "eff:Tread the Void stat", "on": "always",
             "do": [{"mod": {"evade": 15, "basic_speed": 15}}]},
            {"id": "eff:Tread the Void ctr", "on": "evaded", "limit": {"cooldown": 1.5},
             "do": [{"free_hit": {"c_trig": 0.35, "tags": ["life"]}}]},
        ],
    ),
    "Drifting Beyond Things": _dao_eff(
        "thoat_tuc",
        "Immune to speed reduction from debuffs while above 50% linh lực, and gain +15% art speed.",
        [{"id": "eff:Drifting Beyond Things", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.50}],
          "do": [{"mod": {"art_speed": 15, "no_block": 1}}]}],
    ),

    # === 268. binh_an ===
    "Heart Like Still Water": _dao_eff(
        "binh_an",
        "Enemy crits against you deal 25% less damage, and you gain +10% defense.",
        [{"id": "eff:Heart Like Still Water", "on": "always",
          "do": [{"mod": {"dampen_taken": 10, "resist": 10}}]}],
    ),
    "Keep Pace": _dao_eff(
        "binh_an",
        "+8% defense.",
        [{"id": "eff:Keep Pace", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Unrippled Breath": _dao_eff(
        "binh_an",
        "+8% elemental resistance.",
        [{"id": "eff:Unrippled Breath", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "True Plain Skill": _dao_eff(
        "binh_an",
        "Gain +14% attack and +14% accuracy, trading flashy bursts for reliable strikes.",
        [{"id": "eff:True Plain Skill", "on": "always",
          "do": [{"mod": {"dmg_more": 14, "acc": 14}}]}],
    ),
    "Standard Stroke": _dao_eff(
        "binh_an",
        "+8% attack.",
        [{"id": "eff:Standard Stroke", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Level Eye": _dao_eff(
        "binh_an",
        "+10% accuracy.",
        [{"id": "eff:Level Eye", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Guard the One": _dao_eff(
        "binh_an",
        "When you block an attack, reduce incoming damage by an additional 10% and restore 2% max health (once per 2 s).",
        [{"id": "eff:Guard the One", "on": "blocked", "limit": {"cooldown": 2.0},
          "do": [{"heal": {"share": 0.02}}, {"mod": {"dampen_taken": 10}}]}],
    ),
    "Steady Arm": _dao_eff(
        "binh_an",
        "+12 block rating.",
        [{"id": "eff:Steady Arm", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Unflustered": _dao_eff(
        "binh_an",
        "+10% soul resistance.",
        [{"id": "eff:Unflustered", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Frugality Clarifies Purpose": _dao_eff(
        "binh_an",
        "Every 5 s pulse, gain +4% attack and +4% defense (stacks up to 4 times) as long as your health stays above 40%.",
        [
            {"id": "eff:Frugality Clarifies Purpose add", "on": "pulse", "limit": {"cooldown": 5.0},
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.40}],
             "do": [{"counter": {"id": "binh_an_steady", "add": 1}}]},
            {"id": "eff:Frugality Clarifies Purpose mod", "on": "always",
             "scale": {"read": "own.counter.binh_an_steady", "per": 1, "cap": 4},
             "do": [{"mod": {"dmg_more": 4, "resist": 4}}]},
        ],
        counters=[{"id": "binh_an_steady", "cap": 4}],
    ),
    "Clean Cloth": _dao_eff(
        "binh_an",
        "+10% health regeneration.",
        [{"id": "eff:Clean Cloth", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Quiet Upkeep": _world_eff(
        "binh_an",
        "Reduces daily sect and formation upkeep costs by 10%.",
        "formation_upkeep",
    ),
    "Ordinary Mind Is the Way": _dao_eff(
        "binh_an",
        "When the enemy lands a crit on you, dampen their next 2 hits by 15% damage (once per 4 s).",
        [
            {"id": "eff:Ordinary Mind Is the Way hit", "on": "was_hit", "filter": {"is_crit": True}, "limit": {"cooldown": 4.0},
             "do": [{"mod": {"dampen_taken": 15, "for": 4}}]},
        ],
    ),
    "Regular Breath": _dao_eff(
        "binh_an",
        "+8% elemental resistance.",
        [{"id": "eff:Regular Breath", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Daily Drill": _world_eff(
        "binh_an",
        "+4% steady cultivation speed.",
        "cultivation",
    ),
    "Ten Thousand Waves Stir Not": _dao_eff(
        "binh_an",
        "Cap enemy crit damage against you and gain +18% damage reduction against crits, plus +15% defense.",
        [{"id": "eff:Ten Thousand Waves Stir Not", "on": "always",
          "do": [{"mod": {"dampen_taken": 18, "resist": 15, "crit": -20}}]}],
    ),
    "No Tricks, Only Truth": _dao_eff(
        "binh_an",
        "Your non-crit hits deal +24% more damage and never miss against enemies below +30% evade.",
        [{"id": "eff:No Tricks, Only Truth", "on": "always",
          "do": [{"mod": {"dmg_more": 24, "acc": 20, "crit_cap_to": 0}}]}],
    ),
    "Enduring Plainness": _dao_eff(
        "binh_an",
        "Gain +15% block rating, +15% elemental resistance, and +15% attack.",
        [{"id": "eff:Enduring Plainness", "on": "always",
          "do": [{"mod": {"block": 15, "resist": 15, "dmg_more": 15, "speed_locked": 1}}]}],
    ),

    # === 269. khat_vong ===
    "Crucible Surge": _dao_eff(
        "khat_vong",
        "While below 50% health, gain +20% attack and +15% basic speed.",
        [{"id": "eff:Crucible Surge", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
          "do": [{"mod": {"dmg_more": 20, "basic_speed": 15}}]}],
    ),
    "Smoldering Drive": _dao_eff(
        "khat_vong",
        "+8% attack.",
        [{"id": "eff:Smoldering Drive", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Relentless Practice": _world_eff(
        "khat_vong",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Desperate Counter-Flame": _dao_eff(
        "khat_vong",
        "When your health drops below 50%, gain +18% crit chance and +25% crit damage for 6 s (once per 12 s).",
        [
            {"id": "eff:Desperate Counter-Flame trig", "on": "was_hit", "limit": {"cooldown": 12.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
             "do": [{"mod": {"crit": 18, "crit_mult": 25, "for": 6}}]},
        ],
    ),
    "Aspiration Edge": _dao_eff(
        "khat_vong",
        "+6% crit chance.",
        [{"id": "eff:Aspiration Edge", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Recoil Spring": _dao_eff(
        "khat_vong",
        "+12% crit damage.",
        [{"id": "eff:Recoil Spring", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Surpass the Threshold": _dao_eff(
        "khat_vong",
        "Every 20% health you are missing grants +8% art speed and +6% attack.",
        [{"id": "eff:Surpass the Threshold", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.80}],
          "do": [{"mod": {"art_speed": 8, "dmg_more": 6}}]}],
    ),
    "Racing Pulse": _dao_eff(
        "khat_vong",
        "+8% basic speed.",
        [{"id": "eff:Racing Pulse", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Hasty Cast": _dao_eff(
        "khat_vong",
        "+8% art speed.",
        [{"id": "eff:Hasty Cast", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Wounds Fuel the Fire": _dao_eff(
        "khat_vong",
        "When you take damage while below 60% health, restore 3% max linh lực and gain +10% damage on your next hit (once per 2 s).",
        [
            {"id": "eff:Wounds Fuel the Fire trig", "on": "was_hit", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
             "do": [{"gain_qi": {"share": 0.03}}, {"mod": {"dmg_more": 10, "for": 4}}]},
        ],
    ),
    "Hot Blood": _dao_eff(
        "khat_vong",
        "+8% maximum health.",
        [{"id": "eff:Hot Blood", "on": "always", "do": [{"mod": {"hregen": 8}}]}],
    ),
    "Fierce Presence": _world_eff(
        "khat_vong",
        "Boosts breakthrough momentum when attempting risky realm advances.",
        "breakthrough",
    ),
    "Clutch Ascension": _dao_eff(
        "khat_vong",
        "When you drop below 35% health, gain a 14% max health shield for 4 s and immediately reset art cadence (once per fight).",
        [{"id": "eff:Clutch Ascension", "on": "was_hit", "limit": {"per_fight": 1},
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.35}],
          "do": [{"shield": {"hp_share": 0.14, "dur": 4}}, {"gain_qi": {"share": 0.10}}]}],
    ),
    "Refuse Defeat": _dao_eff(
        "khat_vong",
        "+10% crit damage.",
        [{"id": "eff:Refuse Defeat", "on": "always", "do": [{"mod": {"crit_mult": 10}}]}],
    ),
    "Inner Furnace": _dao_eff(
        "khat_vong",
        "+20% linh lực gained on crits.",
        [{"id": "eff:Inner Furnace", "on": "always", "do": [{"mod": {"qi_on_crit": 20}}]}],
    ),
    "Unquenchable Aspiration": _dao_eff(
        "khat_vong",
        "Once per fight at lethal damage, refuse defeat at 10% max health, gain +30% attack and +25% speed for 6 s.",
        [
            {"id": "eff:Unquenchable Aspiration ref", "on": "down", "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"hp_share": 0.10}}, {"mod": {"dmg_more": 30, "basic_speed": 25, "art_speed": 25, "for": 6}}]},
            {"id": "eff:Unquenchable Aspiration draw", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">", "value": 0.70}],
             "do": [{"mod": {"dampen_taken": -10}}]},
        ],
    ),
    "Victory or Ruin": _dao_eff(
        "khat_vong",
        "Below 50% health, your hits gain +25% crit chance and leech 8% of damage dealt as health.",
        [
            {"id": "eff:Victory or Ruin mod", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.50}],
             "do": [{"mod": {"crit": 25, "leech_hp": 8}}]},
            {"id": "eff:Victory or Ruin draw", "on": "always",
             "do": [{"mod": {"hregen_inc": -50}}]},
        ],
    ),
    "Shatter the Cocoon": _dao_eff(
        "khat_vong",
        "Each art fired while below 60% health deals +28% more damage and triggers a free follow-up strike (c_trig 0.40, once per 3 s).",
        [
            {"id": "eff:Shatter the Cocoon mod", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
             "do": [{"mod": {"dmg_more": 28, "cost_red": -0.15}}]},
            {"id": "eff:Shatter the Cocoon hit", "on": "art_fired", "limit": {"cooldown": 3.0},
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.60}],
             "do": [{"free_hit": {"c_trig": 0.40, "tags": ["life"]}}]},
        ],
    ),

    # === 270. quy_an ===
    "Mountain Mist Veil": _dao_eff(
        "quy_an",
        "At fight start, gain Veiled for 4 s and +15% evade while Veiled.",
        [
            {"id": "eff:Mountain Mist Veil start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Mountain Mist Veil mod", "on": "always",
             "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 15}}]},
        ],
    ),
    "Moss Cloak": _dao_eff(
        "quy_an",
        "+12 stealth.",
        [{"id": "eff:Moss Cloak", "on": "always", "do": [{"mod": {"evade": 4}}]}],
    ),
    "Vale-Bound Step": _dao_eff(
        "quy_an",
        "+5% evade.",
        [{"id": "eff:Vale-Bound Step", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Retreat to Advance": _dao_eff(
        "quy_an",
        "When you evade an attack, gain +18% crit chance on your next strike and restore 2% max health (once per 2 s).",
        [
            {"id": "eff:Retreat to Advance ev", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.02}}, {"mod": {"crit": 18, "for": 4}}]},
        ],
    ),
    "Know When to Yield": _dao_eff(
        "quy_an",
        "+12% escape chance.",
        [{"id": "eff:Know When to Yield", "on": "always", "do": [{"mod": {"escape": 12}}]}],
    ),
    "Mountain Shortcut": _world_eff(
        "quy_an",
        "+10% travel speed.",
        "travel",
    ),
    "Punish the Pursuer": _dao_eff(
        "quy_an",
        "When the enemy misses you or fires an art while you are Veiled, fire a counter-ambush hit (c_trig 0.45, once per 2 s) that applies Off-Guard.",
        [{"id": "eff:Punish the Pursuer", "on": "evaded", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["life"]}},
                 {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}}]}],
    ),
    "Forest Arrow": _dao_eff(
        "quy_an",
        "+10% accuracy.",
        [{"id": "eff:Forest Arrow", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Sudden Strike": _dao_eff(
        "quy_an",
        "+6% crit chance.",
        [{"id": "eff:Sudden Strike", "on": "always", "do": [{"mod": {"crit": 6}}]}],
    ),
    "Pine-Wind Recovery": _dao_eff(
        "quy_an",
        "Every 4 s pulse while above 40% linh lực, heal 2.5% max health and gain Veiled for 1.5 s (once per 8 s).",
        [{"id": "eff:Pine-Wind Recovery", "on": "pulse", "limit": {"cooldown": 8.0},
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.40}],
          "do": [{"heal": {"share": 0.025}}, {"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2}}]}],
    ),
    "Pine Needle Tea": _dao_eff(
        "quy_an",
        "+10% health regeneration.",
        [{"id": "eff:Pine Needle Tea", "on": "always", "do": [{"mod": {"hregen": 10}}]}],
    ),
    "Herb Cultivation": _world_eff(
        "quy_an",
        "+12% herb field growth.",
        "herb_field",
    ),
    "Hidden in Deep Peaks": _dao_eff(
        "quy_an",
        "While Veiled, your hits deal +20% more damage and ignore 25% block.",
        [{"id": "eff:Hidden in Deep Peaks", "on": "always",
          "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 20, "bypass": 25}}]}],
    ),
    "Pine Shadow": _dao_eff(
        "quy_an",
        "+10% evade while above 50% health.",
        [{"id": "eff:Pine Shadow", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.50}],
          "do": [{"mod": {"evade": 10}}]}],
    ),
    "Leave the Roads": _world_eff(
        "quy_an",
        "Reduces hostile encounter frequency while traveling.",
        "travel_seclusion",
    ),
    "Vanish Into the Vale": _dao_eff(
        "quy_an",
        "Every 8 s, gain Veiled for 3 s; while Veiled, gain +25% evade and +20% crit chance.",
        [
            {"id": "eff:Vanish Into the Vale pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Vanish Into the Vale mod", "on": "always",
             "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}],
             "do": [{"mod": {"evade": 25, "crit": 20}}]},
        ],
    ),
    "Shun the Solid, Strike the Hollow": _dao_eff(
        "quy_an",
        "Guaranteed escape from non-forced duels, and in combat every evade restores 4% max health and 4% max linh lực (once per 2 s).",
        [
            {"id": "eff:Shun the Solid esc", "on": "always",
             "do": [{"mod": {"escape_sure": 1, "dmg_more": -12}}]},
            {"id": "eff:Shun the Solid ev", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"share": 0.04}}, {"gain_qi": {"share": 0.04}}]},
        ],
    ),
    "Mountain Shade Ambush": _dao_eff(
        "quy_an",
        "Your first hit out of Veiled is a guaranteed crit dealing +35% more damage and applying Snared for 3 s.",
        [
            {"id": "eff:Mountain Shade Ambush mod", "on": "always",
             "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}],
             "do": [{"mod": {"sure_crit": 1, "dmg_more": 35}}]},
            {"id": "eff:Mountain Shade Ambush snr", "on": "hit_landed", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.status.veiled", "op": ">=", "value": 1}],
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Mountain Shade Ambush draw", "on": "always",
             "do": [{"mod": {"resist": -15}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI / EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "pham_tam": {
        "name": "Phàm Tâm Đạo",
        "title": "Phàm Tâm Bất Diệt",
        "gloss": "Đạo của Phàm Tâm",
        "summary": "Giữ vững cội nguồn nhân tâm để trấn định đạo tâm, kháng tâm ma và xuyên phá tầng tăng cường hoa mỹ của địch.",
    },
    "van_hoi": {
        "name": "Vấn Hỏi Đạo",
        "title": "Thiên Vấn Cầu Chân",
        "gloss": "Đạo của Vấn Hỏi",
        "summary": "Mỗi chiêu thức địch thi triển đều được quan sát và phân tích, tăng né tránh, độ chính xác và xuyên thủng.",
    },
    "tuy_nguyen": {
        "name": "Tùy Duyên Đạo",
        "title": "Tùy Duyên Tự Tại",
        "gloss": "Đạo của Tùy Duyên",
        "summary": "Nương theo cơ duyên và dòng chảy chiến cuộc, biến đổi trạng thái thành linh lực hoàn trả và cơ hội phản kích.",
    },
    "duong_sinh": {
        "name": "Dưỡng Sinh Đạo",
        "title": "Điều Tức Trường Sinh",
        "gloss": "Đạo của Dưỡng Sinh",
        "summary": "Hô hấp điều tức nhịp nhàng, điều hòa hồi phục khí huyết và linh lực bền bỉ theo từng nhịp giao chiến.",
    },
    "thoat_tuc": {
        "name": "Thoát Tục Đạo",
        "title": "Bất Nhiễm Hồng Trần",
        "gloss": "Đạo của Thoát Tục",
        "summary": "Thân pháp thanh thoát rũ bỏ bụi trần, kháng các bất lợi trói chân và trì trệ để xuất chiêu linh hoạt.",
    },
    "binh_an": {
        "name": "Bình Đạm Đạo",
        "title": "Bình Đạm Thủ Nhất",
        "gloss": "Đạo của Bình Đạm",
        "summary": "Tâm cảnh bình thản tiết chế bạo kích cực đoan của cả hai phía, lấy sự ổn định và chuẩn xác làm gốc.",
    },
    "khat_vong": {
        "name": "Khát Vọng Đạo",
        "title": "Nghịch Cảnh Bùng Cháy",
        "gloss": "Đạo của Khát Vọng",
        "summary": "Chí hướng tu hành mãnh liệt bùng phát thành tốc độ, sát thương và sức bật sinh tồn khi máu xuống dưới một nửa.",
    },
    "quy_an": {
        "name": "Quy Ẩn Đạo",
        "title": "Quy Ẩn Sơn Lâm",
        "gloss": "Đạo của Quy Ẩn",
        "summary": "Ẩn mình nơi rừng núi, thoái lui khéo léo và trừng phạt sắc bén những kẻ đuổi đánh liều lĩnh.",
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
    # pham_tam
    "Unmoved Mortal Heart": {"name": "Phàm Tâm Bất Động", "summary": "Khi chịu bất lợi tinh thần hoặc thần hồn, thanh tẩy 1 bất lợi và tăng 15% kháng thần hồn trong 4 giây (tối đa mỗi 6 giây)."},
    "Remember the Root": {"name": "Nhớ Cội Nguồn", "summary": "Tăng 12% kháng thần hồn."},
    "Hearth Ember": {"name": "Bếp Lửa Quê", "summary": "Giảm tích tụ tâm ma khi đột phá và bế quan."},
    "Pierce the Ornate": {"name": "Phá Vọng Quy Chân", "summary": "Tăng 10% xuyên thủng và 10% xuyên giáp trước kẻ địch đang có tầng tăng cường (gấp đôi nếu địch có từ 3 tầng trở lên)."},
    "Strip the Veil": {"name": "Vạch Trần", "summary": "Đòn đánh có 20% xác suất tước bỏ 1 tầng tăng cường của địch (tối đa mỗi 4 giây)."},
    "Direct Gaze": {"name": "Nhìn Thẳng", "summary": "Tăng 10% độ chính xác."},
    "Calloused Endurance": {"name": "Thân Phàm Chịu Khổ", "summary": "Mỗi lần trúng đòn tích 1 tầng Bền Bỉ (tối đa 5 tầng), giảm 3% sát thương phải chịu mỗi tầng."},
    "Mortal Sinew": {"name": "Gân Cốt Phàm", "summary": "Tăng 10% kháng trạng thái bất lợi."},
    "Deep Plowing": {"name": "Cày Sâu Cuốc Bẫm", "summary": "Tăng 8% thu nhập nhiệm vụ và sản lượng nghề phàm."},
    "Unadorned Truth": {"name": "Phản Phác Quy Chân", "summary": "Khi địch nhận tầng tăng cường, đòn kế tiếp gây thêm 18% sát thương và bỏ qua 20% hộ thuẫn (tối đa mỗi 3 giây)."},
    "Homespun Robe": {"name": "Áo Vải Thô", "summary": "Bỏ qua thêm 15% hộ thuẫn."},
    "Unentangled Heart": {"name": "Lòng Không Vướng", "summary": "Tăng 8% xuyên thủng."},
    "One Mortal Thought": {"name": "Nhất Niệm Phàm Tâm", "summary": "Đầu trận và mỗi 10 giây hồi 4% sinh lực tối đa rồi thanh tẩy 1 bất lợi."},
    "Plain Tea": {"name": "Chén Trà Nhạt", "summary": "Tăng 6% hồi phục sinh lực."},
    "Old Counsel": {"name": "Lời Dặn Cũ", "summary": "Gắn kết sâu sắc hơn với đồng hành trong các sự kiện giang hồ."},
    "Undying Mortal Heart": {"name": "Phàm Tâm Bất Diệt", "summary": "Một lần mỗi trận khi chịu đòn chí mạng, giữ lại 15% sinh lực tối đa và thanh tẩy toàn bộ bất lợi."},
    "Plain Truth Shatters Splendor": {"name": "Nhất Kiến Phá Vạn Hoa", "summary": "Đòn đánh lên kẻ địch có tầng tăng cường bỏ qua đỡ gạt và gây thêm 22% sát thương."},
    "Hundred-Tempered Mortal Frame": {"name": "Bách Luyện Phàm Thai", "summary": "Tăng 18% kháng bất lợi và 15% kháng thần hồn; mỗi 5 lần trúng đòn hồi 5% sinh lực tối đa."},

    # van_hoi
    "Pattern Dissection": {"name": "Thức Chiêu Phá Thế", "summary": "Mỗi khi địch thi triển pháp quyết, tích 1 tầng Vấn Đáp (tối đa 6 tầng), tăng 3% né tránh và 4% độ chính xác mỗi tầng."},
    "Note the Cadence": {"name": "Ghi Nhớ Nhịp Điệu", "summary": "Tăng 8% độ chính xác."},
    "Marginalia": {"name": "Đọc Sách Cổ", "summary": "Tăng 2 ngộ tính khi lĩnh hội và tinh thông công pháp."},
    "Unanswered Question": {"name": "Vấn Đáp Vô Song", "summary": "Khi né tránh thành công, gây 1 tầng Phơi Bày trong 4 giây và tăng 12% xuyên giáp trong 4 giây (tối đa mỗi 2 giây)."},
    "Spot the Slip": {"name": "Bắt Lỗi", "summary": "Tăng 10% xuyên giáp."},
    "Strike the Gap": {"name": "Đánh Vào Điểm Yếu", "summary": "Tăng 8% xuyên thủng."},
    "Deductive Surge": {"name": "Liên Hoàn Suy Diễn", "summary": "Khi đạt từ 3 tầng Vấn Đáp trở lên, tăng 10% tốc độ thi triển và 10% tỷ lệ bạo kích trong 5 giây."},
    "Incisive Deduction": {"name": "Nhanh Trí", "summary": "Tăng 8% tốc độ thi triển."},
    "Quiet Study": {"name": "Tĩnh Tâm Suy Nghĩ", "summary": "Tăng 4% tốc độ tu luyện nhờ ngộ tính thông suốt."},
    "Self-Questioning Clarity": {"name": "Vấn Tâm Tự Minh", "summary": "Đòn đánh lên mục tiêu bị Phơi Bày gây thêm 15% sát thương và hồi 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Side-Glance": {"name": "Nghiêng Bước", "summary": "Tăng 5% né tránh."},
    "Probe Depth": {"name": "Dò Xét", "summary": "Tăng 10% thần thức."},
    "One Question Shatters Illusion": {"name": "Nhất Vấn Phá Mê", "summary": "Ở 6 tầng Vấn Đáp, pháp quyết kế tiếp chắc chắn bạo kích và gây thêm 25% sát thương, sau đó đặt lại còn 2 tầng."},
    "On the Mark": {"name": "Đúng Trọng Tâm", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Field Notes": {"name": "Ghi Chép Đạo Lộ", "summary": "Nhận thêm thu hoạch ngộ tính khi khám phá di tích và đồ giám."},
    "Ten Thousand Questions Read Every Art": {"name": "Thiên Vấn Vạn Chiêu", "summary": "Nhân đôi lượng né tránh và độ chính xác từ tầng Vấn Đáp, khởi đầu trận với sẵn 2 tầng."},
    "Refute the Formless": {"name": "Biện Phá Hư Không", "summary": "Khi địch thi triển pháp quyết, lập tức phản kích một đòn dò xét (tối đa mỗi 2 giây) và gây Phơi Bày."},
    "The Singular Answer": {"name": "Chân Lý Duy Nhất", "summary": "Tăng 25% xuyên thủng và 20% xuyên giáp lên kẻ địch đang bị Phơi Bày hoặc Sơ Hở."},

    # tuy_nguyen
    "Current-Fed Qi": {"name": "Thuận Duyên Đắc Khí", "summary": "Khi né tránh hoặc thanh tẩy bất lợi, hoàn trả 5% linh lực tối đa và tăng 8% tốc độ thi triển trong 4 giây (tối đa mỗi 2 giây)."},
    "Light-Footed Luck": {"name": "Nhẹ Bước Duyên", "summary": "Tăng 5% né tránh."},
    "Right Moment": {"name": "Gặp Thời", "summary": "Tăng 10% cơ hội gặp kỳ ngộ ngoài thế giới."},
    "Chain of Fortuity": {"name": "Kỳ Ngộ Liên Châu", "summary": "Pháp quyết có 25% xác suất hoàn trả 30% linh lực tiêu hao và tăng 15% tỷ lệ bạo kích cho đòn kế tiếp."},
    "Stray Jade": {"name": "Nhặt Ngọc", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Treasure Affinity": {"name": "Duyên Báu", "summary": "Tăng tỷ lệ tìm thấy bảo vật hiếm trong di tích và bí cảnh."},
    "Unforced Flow": {"name": "Tâm Không Tranh Cưỡng", "summary": "Khi chịu trạng thái mới, hồi phục 3% linh lực tối đa (tối đa mỗi 2,5 giây)."},
    "Unforced Breath": {"name": "Khí Nhàn", "summary": "Tăng 10% hồi phục linh lực."},
    "Light Cost": {"name": "Dễ Dàng", "summary": "Giảm 6% tiêu hao linh lực của pháp quyết."},
    "Turn Peril to Peace": {"name": "Chuyển Nguy Thành An", "summary": "Khi vỡ hộ thuẫn, nhận hộ thuẫn bằng 10% sinh lực tối đa trong 3 giây và tăng 12% né tránh (tối đa mỗi 6 giây)."},
    "Open Gate": {"name": "Đường Thoát", "summary": "Tăng 10% tỷ lệ thoát thân."},
    "Leisurely Stride": {"name": "Bước Nhàn", "summary": "Tăng 8% tốc độ di chuyển."},
    "Fortune Ripens": {"name": "Duyên Đến Tự Thành", "summary": "Mỗi 8 giây tích 1 tầng Phúc Duyên (tối đa 3); khi thi triển pháp quyết sẽ tiêu hao để gây thêm 10% sát thương mỗi tầng."},
    "Wait for the Breeze": {"name": "Chờ Gió Lên", "summary": "Giảm 6% tiêu hao linh lực của pháp quyết."},
    "Heavenly Gift": {"name": "Lộc Trời", "summary": "Thỉnh thoảng nhận thêm linh thạch hoặc linh thảo khi du hành bình yên."},
    "Heaven and Earth Follow Affinity": {"name": "Thiên Địa Tùy Duyên", "summary": "Mỗi khi trạng thái thay đổi, hồi 2,5% linh lực tối đa và tăng 5% né tránh trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Ten Thousand Fortunate Turns": {"name": "Vạn Sự Kỳ Ngộ", "summary": "Pháp quyết có 30% xác suất đánh bồi thêm một đòn phụ miễn phí (tối đa mỗi 2 giây)."},
    "Unbroken by Fate": {"name": "Tùy Duyên Bất Bại", "summary": "Bạo kích có 40% xác suất thanh tẩy 1 bất lợi và tạo hộ thuẫn 6% sinh lực tối đa trong 3 giây (tối đa mỗi 3 giây)."},

    # duong_sinh
    "Orbital Breathing": {"name": "Chu Thiên Thổ Nạp", "summary": "Mỗi 2 giây hồi 1,5% sinh lực tối đa và 1,5% linh lực tối đa."},
    "Deep-Rooted Exhale": {"name": "Nhịp Thở Dài", "summary": "Tăng 10% hồi phục sinh lực."},
    "Unbroken Breath": {"name": "Khí Tức Miên Miên", "summary": "Tăng 10% hồi phục linh lực."},
    "Blood and Qi Harmonized": {"name": "Huyết Khí Tương Sinh", "summary": "Khi sinh lực trên 70%, tăng 20% hồi phục linh lực; khi dưới 70%, tăng 25% hiệu quả trị liệu nhận vào."},
    "Warm Dao Source": {"name": "Ấm Đạo Nguyên", "summary": "Tăng 10% hiệu quả trị liệu nhận vào."},
    "Medicinal Broth": {"name": "Cháo Dược Thiện", "summary": "Tăng 10% hiệu quả hồi phục từ nấu ăn và đan dược."},
    "Ceaseless Renewal": {"name": "Sinh Sinh Bất Tức", "summary": "Khi được hồi máu, giảm 12% sát thương phải chịu trong 2,5 giây (tối đa mỗi 3 giây)."},
    "Gentle Current": {"name": "Dòng Chảy Êm", "summary": "Tăng 12% hệ số hồi phục sinh lực."},
    "Nurturing Wellspring": {"name": "Suối Nguồn Trong", "summary": "Tăng 6% hệ số hồi phục sinh lực và 6% hồi phục linh lực."},
    "Tortoise-Breath Preservation": {"name": "Quy Tức Dưỡng Nguyên", "summary": "Lượng hồi máu vượt mức tối đa chuyển thành hộ thuẫn tạm thời trong 4 giây (tối đa mỗi 3 giây)."},
    "Restful Sleep": {"name": "Ngủ Ngon Giấc", "summary": "Giảm mệt mỏi và tăng tốc độ hồi phục sau khi bế quan."},
    "Vital Years": {"name": "Sống Lâu Khỏe Mạnh", "summary": "Tăng 8% hồi phục sinh lực."},
    "Withered Wood Meets Spring": {"name": "Khô Mộc Phùng Xuân", "summary": "Khi sinh lực xuống dưới 45%, lập tức hồi 12% sinh lực tối đa và thanh tẩy 2 bất lợi (một lần mỗi trận)."},
    "Tender Shoot": {"name": "Cỏ Non", "summary": "Tăng 10% lượng trị liệu gây ra."},
    "Herb Tending": {"name": "Dưỡng Thảo", "summary": "Tăng 10% tốc độ sinh trưởng linh thảo trong dược viên."},
    "Grand Orbital Circulation": {"name": "Đại Chu Thiên Vận Chuyển", "summary": "Nhân đôi lượng hồi phục của Chu Thiên Thổ Nạp và tăng 25% hồi phục sinh lực cùng linh lực."},
    "Ageless Vitality": {"name": "Trường Sinh Bất Lão", "summary": "Mỗi 4 giây thanh tẩy 1 bất lợi và hồi 3% sinh lực tối đa."},
    "Ten Thousand Things Renew": {"name": "Vạn Vật Hồi Xuân", "summary": "Sau khi được hồi máu, phản trả 12% sát thương nếu bị đánh trong 2 giây và tăng 20% trị liệu nhận vào."},

    # thoat_tuc
    "Unstained by Red Dust": {"name": "Bất Nhiễm Trần Ai", "summary": "Tăng 20% kháng bất lợi; mỗi khi thanh tẩy bất lợi sẽ tăng 12% tốc độ đánh thường trong 4 giây."},
    "Brush the Sleeve": {"name": "Phủi Áo", "summary": "Tăng 10% kháng bất lợi."},
    "Clean Spirit": {"name": "Tâm Tịnh", "summary": "Tăng 10% kháng thần hồn."},
    "Tread Snow Without Trace": {"name": "Khinh Thân Đạp Tuyết", "summary": "Khi không mang bất lợi nào, tăng 12% né tránh và 10% tốc độ đánh thường."},
    "Dustless Footwork": {"name": "Bước Nhẹ", "summary": "Tăng 5% né tránh."},
    "Wind Skim": {"name": "Lướt Gió", "summary": "Tăng 8% tốc độ đánh thường."},
    "Clear Breeze Sleeve-Flick": {"name": "Phất Tụ Thanh Phong", "summary": "Mỗi 6 giây tự động thanh tẩy 1 bất lợi và tăng 8% né tránh trong 3 giây."},
    "Wind Sleeve": {"name": "Tay Áo Gió", "summary": "Tăng 8% tốc độ thi triển."},
    "Nimble Flight": {"name": "Thân Nhanh", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Wander Beyond the Dust": {"name": "Vân Du Tứ Hải", "summary": "Khi né tránh thành công, tăng 15% độ chính xác và 10% tỷ lệ bạo kích cho đòn kế tiếp (tối đa mỗi 1,5 giây)."},
    "Carried by Wind": {"name": "Gió Đưa", "summary": "Tăng 10% tốc độ di chuyển."},
    "White Cloud": {"name": "Mây Trắng", "summary": "Giảm tiêu hao thể lực và nguy hiểm khi du hành trên bản đồ."},
    "Shed the Heavy World": {"name": "Siêu Thoát Trần Phàm", "summary": "Khi thi triển pháp quyết, thanh tẩy 1 bất lợi và tăng 10% né tránh trong 3 giây (tối đa mỗi 4 giây)."},
    "Clear Gaze": {"name": "Ánh Mắt Thanh", "summary": "Tăng 8% độ chính xác."},
    "Unburdened Mind": {"name": "Tâm Không Bận", "summary": "Tăng 8% kháng bất lợi."},
    "Ten Thousand Dusts Touch Me Not": {"name": "Vạn Trần Bất Nhiễm", "summary": "Tăng 30% kháng bất lợi; mỗi khi thanh tẩy bất lợi hồi 4% sinh lực và 4% linh lực tối đa."},
    "Tread the Void, Ride the Wind": {"name": "Đạp Hư Ngự Phong", "summary": "Tăng 15% né tránh và 15% tốc độ đánh thường; né tránh thành công kích hoạt một đòn phản công nhanh."},
    "Drifting Beyond Things": {"name": "Phiêu Diêu Ngoại Vật", "summary": "Khi linh lực trên 50%, tăng 15% tốc độ thi triển."},

    # binh_an
    "Heart Like Still Water": {"name": "Tâm Như Chỉ Thủy", "summary": "Giảm 10% sát thương phải chịu và tăng 10% kháng nguyên tố."},
    "Keep Pace": {"name": "Giữ Nhịp", "summary": "Tăng 8% kháng nguyên tố."},
    "Unrippled Breath": {"name": "Lặng Tiếng", "summary": "Tăng 8% kháng nguyên tố."},
    "True Plain Skill": {"name": "Bình Đạm Chân Công", "summary": "Tăng 14% sát thương và 14% độ chính xác."},
    "Standard Stroke": {"name": "Đòn Chuẩn", "summary": "Tăng 8% sát thương."},
    "Level Eye": {"name": "Mắt Bình Thường", "summary": "Tăng 10% độ chính xác."},
    "Guard the One": {"name": "Thủ Nhất Bất Loạn", "summary": "Khi đỡ gạt thành công, giảm thêm 10% sát thương nhận vào và hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Steady Arm": {"name": "Cánh Tay Vững", "summary": "Tăng 12 điểm đỡ gạt."},
    "Unflustered": {"name": "Không Hoảng", "summary": "Tăng 10% kháng thần hồn."},
    "Frugality Clarifies Purpose": {"name": "Đạm Bạc Minh Chí", "summary": "Mỗi 5 giây khi sinh lực trên 40%, tích 1 tầng Kiên Định (tối đa 4 tầng), tăng 4% sát thương và 4% kháng nguyên tố mỗi tầng."},
    "Clean Cloth": {"name": "Áo Vải Sạch", "summary": "Tăng 10% hồi phục sinh lực."},
    "Quiet Upkeep": {"name": "Sống Thanh Bạch", "summary": "Giảm 10% chi phí duy trì tông môn và trận pháp hằng ngày."},
    "Ordinary Mind Is the Way": {"name": "Bình Thường Tâm Thị Đạo", "summary": "Khi chịu bạo kích từ địch, giảm 15% sát thương phải chịu trong 4 giây (tối đa mỗi 4 giây)."},
    "Regular Breath": {"name": "Thở Đều Đặn", "summary": "Tăng 8% kháng nguyên tố."},
    "Daily Drill": {"name": "Tập Luyện Đều", "summary": "Tăng 4% tốc độ tu luyện ổn định."},
    "Ten Thousand Waves Stir Not": {"name": "Vạn Ba Bất Kinh", "summary": "Giảm 18% sát thương phải chịu và tăng 15% kháng nguyên tố."},
    "No Tricks, Only Truth": {"name": "Vô Kỳ Vô Quái", "summary": "Đòn đánh thường gây thêm 24% sát thương và tăng 20% độ chính xác, không còn bạo kích."},
    "Enduring Plainness": {"name": "Bình Đạm Trường Cửu", "summary": "Tăng 15 điểm đỡ gạt, 15% kháng nguyên tố và 15% sát thương."},

    # khat_vong
    "Crucible Surge": {"name": "Nghịch Cảnh Bùng Phát", "summary": "Khi sinh lực dưới 50%, tăng 20% sát thương và 15% tốc độ đánh thường."},
    "Smoldering Drive": {"name": "Nung Nấu", "summary": "Tăng 8% sát thương."},
    "Relentless Practice": {"name": "Dốc Sức Tu Luyện", "summary": "Tăng 4% tốc độ tu luyện."},
    "Desperate Counter-Flame": {"name": "Tuyệt Cảnh Phản Kích", "summary": "Khi sinh lực xuống dưới 50%, tăng 18% tỷ lệ bạo kích và 25% sát thương bạo kích trong 6 giây (tối đa mỗi 12 giây)."},
    "Aspiration Edge": {"name": "Mũi Nhọn", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Recoil Spring": {"name": "Sức Bật", "summary": "Tăng 12% sát thương bạo kích."},
    "Surpass the Threshold": {"name": "Vượt Ngưỡng Sinh Tử", "summary": "Khi sinh lực dưới 80%, tăng 8% tốc độ thi triển và 6% sát thương."},
    "Racing Pulse": {"name": "Nhịp Tim Gấp", "summary": "Tăng 8% tốc độ đánh thường."},
    "Hasty Cast": {"name": "Phát Chiêu Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Wounds Fuel the Fire": {"name": "Thương Tích Thành Lửa", "summary": "Khi chịu đòn lúc sinh lực dưới 60%, hồi 3% linh lực tối đa và tăng 10% sát thương trong 4 giây (tối đa mỗi 2 giây)."},
    "Hot Blood": {"name": "Máu Nóng", "summary": "Tăng 8% hồi phục sinh lực."},
    "Fierce Presence": {"name": "Khí Thế Bức Người", "summary": "Tăng khí thế đột phá khi xông pha cảnh giới cao hơn."},
    "Clutch Ascension": {"name": "Nhất Niệm Thăng Hoa", "summary": "Khi sinh lực xuống dưới 35%, nhận hộ thuẫn 14% sinh lực tối đa trong 4 giây và hồi 10% linh lực (một lần mỗi trận)."},
    "Refuse Defeat": {"name": "Không Chịu Thua", "summary": "Tăng 10% sát thương bạo kích."},
    "Inner Furnace": {"name": "Lửa Lòng", "summary": "Tăng 20% linh lực hồi phục khi bạo kích."},
    "Unquenchable Aspiration": {"name": "Khát Vọng Bất Diệt", "summary": "Một lần mỗi trận khi chịu đòn chí mạng, giữ lại 10% sinh lực tối đa rồi tăng 30% sát thương và 25% tốc độ trong 6 giây."},
    "Victory or Ruin": {"name": "Bất Thành Nhân Tắc Thành Quỷ", "summary": "Khi sinh lực dưới 50%, tăng 25% tỷ lệ bạo kích và hút 8% sát thương gây ra thành sinh lực."},
    "Shatter the Cocoon": {"name": "Phá Kén Thành Điệp", "summary": "Khi sinh lực dưới 60%, pháp quyết gây thêm 28% sát thương và đánh bồi một đòn phụ miễn phí (tối đa mỗi 3 giây)."},

    # quy_an
    "Mountain Mist Veil": {"name": "Sơn Lâm Ẩn Thân", "summary": "Đầu trận nhận Ẩn Thân trong 4 giây và tăng 15% né tránh khi đang Ẩn Thân."},
    "Moss Cloak": {"name": "Áo Rêu Xanh", "summary": "Tăng 4% né tránh."},
    "Vale-Bound Step": {"name": "Lùi Một Bước", "summary": "Tăng 5% né tránh."},
    "Retreat to Advance": {"name": "Dĩ Thoái Vi Tiến", "summary": "Khi né tránh thành công, hồi 2% sinh lực tối đa và tăng 18% tỷ lệ bạo kích trong 4 giây (tối đa mỗi 2 giây)."},
    "Know When to Yield": {"name": "Biết Thời Thoái", "summary": "Tăng 12% tỷ lệ thoát thân."},
    "Mountain Shortcut": {"name": "Đường Tắt Núi", "summary": "Tăng 10% tốc độ di chuyển."},
    "Punish the Pursuer": {"name": "Truy Kích Tất Phạt", "summary": "Khi né tránh thành công, phản kích bằng một đòn phục kích gây Sơ Hở trong 3 giây (tối đa mỗi 2 giây)."},
    "Forest Arrow": {"name": "Mũi Tên Rừng", "summary": "Tăng 10% độ chính xác."},
    "Sudden Strike": {"name": "Đòn Bất Ngờ", "summary": "Tăng 6% tỷ lệ bạo kích."},
    "Pine-Wind Recovery": {"name": "Tùng Phong Dưỡng Thần", "summary": "Mỗi 8 giây khi linh lực trên 40%, hồi 2,5% sinh lực tối đa và nhận Ẩn Thân trong 2 giây."},
    "Pine Needle Tea": {"name": "Trà Thông", "summary": "Tăng 10% hồi phục sinh lực."},
    "Herb Cultivation": {"name": "Trồng Thuốc", "summary": "Tăng 12% tốc độ sinh trưởng linh thảo trong dược viên."},
    "Hidden in Deep Peaks": {"name": "Thâm Sơn Bất Lộ", "summary": "Khi đang Ẩn Thân, đòn đánh gây thêm 20% sát thương và bỏ qua 25% hộ thuẫn."},
    "Pine Shadow": {"name": "Bóng Tùng", "summary": "Tăng 10% né tránh khi sinh lực trên 50%."},
    "Leave the Roads": {"name": "Rời Bụi Trần", "summary": "Giảm tần suất chạm trán kẻ thù khi du hành."},
    "Vanish Into the Vale": {"name": "Quy Ẩn Vô Tung", "summary": "Mỗi 8 giây nhận Ẩn Thân trong 3 giây; khi đang Ẩn Thân tăng 25% né tránh và 20% tỷ lệ bạo kích."},
    "Shun the Solid, Strike the Hollow": {"name": "Tị Thực Kích Hư", "summary": "Chắc chắn thoát thân khi không bị cưỡng ép giao đấu; mỗi lần né tránh hồi 4% sinh lực và 4% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Mountain Shade Ambush": {"name": "Sơn Quỷ Phục Kích", "summary": "Khi đang Ẩn Thân, đòn đánh chắc chắn bạo kích, gây thêm 35% sát thương và Trói Chân địch trong 3 giây."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
