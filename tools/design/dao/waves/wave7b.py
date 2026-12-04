#!/usr/bin/env python3
"""Wave 7b modular Dao Way definitions (8 Open Ways: 4 Arms + 4 Defense, Docs 103-110).

Ways:
  103. cham_needle — Châm Đạo (Way of the Spirit Needle) [arms]
  104. cau_sickle  — Câu Đạo (Way of the Hook-Blade) [arms]
  105. quyen       — Quyền Đạo (Way of the Iron Fist) [arms]
  106. tan_parasol — Tán Đạo (Way of the Spirit Parasol) [arms]
  107. luy         — Lũy Đạo (Way of the Citadel Rampart) [defense]
  108. quy_shell   — Quy Đạo (Way of the Spirit Tortoise) [defense]
  109. ho_phach    — Hổ Phách Đạo (Way of Amber Preservation) [defense]
  110. luu_ly      — Lưu Ly Đạo (Way of Glazed Crystal) [defense]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave7b import SILHOUETTES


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
    # 103. Châm Đạo — Way of the Spirit Needle (arms)
    # ------------------------------------------------------------------
    {
        "id": "cham_needle",
        "name": "Châm Đạo",
        "title": "Linh Châm Xuyên Huyệt",
        "gloss": "Way of the Spirit Needle",
        "summary": "Ultra-fast micro hits, acupoint needle-thread stacks, and ward-piercing precision.",
        "category": "arms",
        "accent": "#C8E6FF",
        "req": {},
        "silhouette": "sil_cham_needle",
        "road_name": "Ngân Châm Lộ",
        "road_spec": [("basic_speed_pct", [], 2.0)],
        "start_name": "Ngộ Châm (First Glimpse of the Spirit Needle)",
        "theme_stats": [
            "basic_speed_pct", "art_speed_pct", "accuracy_pct", "pierce_pct",
            "resist_pen_pct", "crit_chance_pct", "attack_pct", "evade_pct",
        ],
        "facets": [
            {
                "id": "te_cham", "name": "Tế Châm", "gloss": "Hair-Fine Needle",
                "small_name": "Tế Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Ngân Ti (Silver Thread)", [("basic_speed_pct", [], 2.5)]),
                    ("Định Chuẩn (Steady Eye)", [("accuracy_pct", [], 2.5)]),
                    ("Khinh Tiễn (Feather Dart)", [("basic_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Liên Châm Tốc Ảnh (Rapid Needle Flurry)", "Rapid Needle Flurry", "major",
                             "Every 4 hits you land grant +8% basic speed for 4 s (stacks up to 3 times)."),
                "minors": [
                    eff("Mũi Kim Nhỏ (Fine Tip)", "Fine Tip", "minor", "+10% basic speed while above 60% linh lực."),
                    eff("Châm Không Thanh (Silent Needle)", "Silent Needle", "minor", "+12% accuracy."),
                ],
            },
            {
                "id": "diem_huyet", "name": "Điểm Huyệt", "gloss": "Acupoint Strike",
                "small_name": "Huyệt Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Mở Huyệt (Open the Point)", [("pierce_pct", [], 2.5)]),
                    ("Thông Kinh (Clear the Meridian)", [("resist_pen_pct", [], 2.5)]),
                    ("Án Mạch (Press the Pulse)", [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Kinh Lạc Thất Châm (Seven-Point Meridian Needle)", "Seven-Point Meridian Needle", "major",
                             "Each hit adds 1 Acupoint stack (cap 7); at 7 stacks, consume them to apply Sealed Meridian for 2 s and deal +25% damage on that hit."),
                "minors": [
                    eff("Định Huyệt (Pin the Point)", "Pin the Point", "minor", "Your hits apply 1 Snared stack for 3 s (once per 1.5 s)."),
                    eff("Khe Hở Kinh Mạch (Meridian Gap)", "Meridian Gap", "minor", "+8% pierce."),
                ],
            },
            {
                "id": "xuyen_giap", "name": "Xuyên Giáp", "gloss": "Piercing the Seam",
                "small_name": "Xuyên Khí", "small": [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Thấu Cốt (Through the Bone)", [("resist_pen_pct", [], 2.5)]),
                    ("Xuyên Tráo (Through the Ward)", [("pierce_pct", [], 2.5)]),
                    ("Châm Phá (Needle Breach)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Xuyên Vân Phá Tráo (Cloud-Piercing Needle)", "Cloud-Piercing Needle", "major",
                             "Your hits gain +18% bypass against ward shields and +12% armor penetration."),
                "minors": [
                    eff("Đâm Khe (Needle Seam)", "Needle Seam", "minor", "Your crits apply 1 Sundered stack for 4 s (once per 1 s)."),
                    eff("Lách Giáp (Slip the Plate)", "Slip the Plate", "minor", "+10% armor penetration."),
                ],
            },
            {
                "id": "dan_tuyen", "name": "Dẫn Tuyến", "gloss": "Spirit Threading",
                "small_name": "Tuyến Khí", "small": [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Chỉ Vàng (Golden Thread)", [("art_speed_pct", [], 2.5)]),
                    ("Khâu Hồn (Stitch the Shadow)", [("crit_chance_pct", [], 2.0)]),
                    ("Liên Tuyến (Linked Thread)", [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Kim Tuyến Liên Hoàn (Linked Needle Thread)", "Linked Needle Thread", "major",
                             "When you fire an art, fire a free needle micro-hit (c_trig 0.35) if you landed at least 3 hits since your last art."),
                "minors": [
                    eff("Dây Tơ Mỏng (Gossamer Line)", "Gossamer Line", "minor", "+8% art speed."),
                    eff("Thêu Ý (Embroidered Intent)", "Embroidered Intent", "minor", "During herb gathering, spot fine roots more easily (+10% herb growth)."),
                ],
            },
            {
                "id": "phi_cham", "name": "Phi Châm", "gloss": "Flying Needle",
                "small_name": "Phi Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Ảnh Châm (Shadow Needle)", [("evade_pct", [], 2.5)]),
                    ("Tật Ảnh (Swift Flick)", [("basic_speed_pct", [], 2.0), ("crit_chance_pct", [], 1.0)]),
                    ("Vô Thanh (Soundless Flight)", [("evade_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Vũ Châm Tán Ảnh (Needle Rain)", "Needle Rain", "major",
                             "When you evade an attack, immediately loose a counter needle hit (c_trig 0.4, once per 1 s)."),
                "minors": [
                    eff("Nghiêng Mình (Side-Step)", "Side-Step", "minor", "+5% evade."),
                    eff("Nhẹ Tay (Light Wrist)", "Light Wrist", "minor", "Your needle crits restore 1.5% max linh lực (once per 1 s)."),
                ],
            },
        ],
        "capstones": [
            cap("diem_huyet", "Vạn Châm Quy Tông (Ten Thousand Needles Return)", "Ten Thousand Needles Return", "keystone",
                "Each hit against a target with Sealed Meridian deals +20% more damage and extends Sealed Meridian by 1 pulse (once per 3 s).",
                "Cannot use slow heavy arts (art speed cannot drop below +0%)"),
            cap("xuyen_giap", "Nhất Châm Phá Vạn Pháp (One Needle Breaks Ten Thousand Wards)", "One Needle Breaks Ten Thousand Wards", "keystone",
                "Your hits ignore block and gain +35% ward bypass.",
                "You deal 15% less direct damage to unshielded foes"),
            cap("dan_tuyen", "Thiên Tơ Vô Ảnh (Heavenly Thread Without Shadow)", "Heavenly Thread Without Shadow", "keystone",
                "Your basic hits have a 25% chance to trigger an extra micro-hit (c_trig 0.30, once per 0.6 s).",
                "Your max health is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 104. Câu Đạo — Way of the Hook-Blade (arms)
    # ------------------------------------------------------------------
    {
        "id": "cau_sickle",
        "name": "Câu Đạo",
        "title": "Ngân Câu Đoạt Khí",
        "gloss": "Way of the Hook-Blade",
        "summary": "Hooked disarms, stripping enemy buffs, dragging evasive foes off-guard, and bleed-laced sickle sweeps.",
        "category": "arms",
        "accent": "#9FE2BF",
        "req": {},
        "silhouette": "sil_cau_sickle",
        "road_name": "Ngân Câu Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Câu (First Glimpse of the Hook-Blade)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "crit_chance_pct", "crit_damage_pct",
            "resist_pen_pct", "pierce_pct", "block_rating", "evade_pct",
        ],
        "facets": [
            {
                "id": "moc_ngang", "name": "Móc Ngang", "gloss": "Lateral Hook",
                "small_name": "Móc Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Lưỡi Câu Sắc (Keen Hook)", [("attack_pct", [], 2.5)]),
                    ("Bắt Bóng (Catch the Shadow)", [("accuracy_pct", [], 2.5)]),
                    ("Kéo Lệch (Pull Off-Balance)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Câu Hoàn Khóa Bộ (Hook-and-Snare)", "Hook-and-Snare", "major",
                             "Your hits apply Hooked for 3 s (once per 4 s), preventing escape and setting the target off-guard."),
                "minors": [
                    eff("Gài Mũi (Catch the Seam)", "Catch the Seam", "minor", "+10% accuracy."),
                    eff("Giật Nhẹ (Quick Tug)", "Quick Tug", "minor", "When your attack is evaded, gain +15% accuracy for 3 s."),
                ],
            },
            {
                "id": "doat_binh", "name": "Đoạt Binh", "gloss": "Disarming Catch",
                "small_name": "Đoạt Khí", "small": [("block_rating", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Khóa Cổ Tay (Wrist Lock)", [("block_rating", [], 2.5)]),
                    ("Tước Giáp (Strip the Plate)", [("pierce_pct", [], 2.5)]),
                    ("Đoạt Thế (Seize the Stance)", [("block_rating", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Ngân Câu Đoạt Thế (Silver Hook Disarm)", "Silver Hook Disarm", "major",
                             "When you block an attack, strip 1 buff from the attacker and apply 1 Sundered stack for 4 s (once per 1.5 s)."),
                "minors": [
                    eff("Gạt Lưỡi (Parry Hook)", "Parry Hook", "minor", "+8 block rating."),
                    eff("Xé Hộ Khí (Tear the Aura)", "Tear the Aura", "minor", "Your crits strip 1 buff from the foe (once per 2 s)."),
                ],
            },
            {
                "id": "keo_anh", "name": "Kéo Ảnh", "gloss": "Dragging the Evasive",
                "small_name": "Kéo Khí", "small": [("accuracy_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Bắt Gió (Catch the Wind)", [("accuracy_pct", [], 2.5)]),
                    ("Trói Bước (Bind the Step)", [("evade_pct", [], 2.0)]),
                    ("Lưới Câu (Hook Net)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Truy Ảnh Câu Hồn (Shadow-Dragging Hook)", "Shadow-Dragging Hook", "major",
                             "Your hits apply 1 Snared stack for 3 s (once per 1 s) and deal +15% more damage against Hooked or Snared foes."),
                "minors": [
                    eff("Cản Bước (Trip Step)", "Trip Step", "minor", "+10% accuracy against evasive targets."),
                    eff("Đuổi Dấu (Track the Trail)", "Track the Trail", "minor", "+8% hunting yield in the wild."),
                ],
            },
            {
                "id": "liem_huyet", "name": "Liêm Huyết", "gloss": "Sickle Bloodletting",
                "small_name": "Liêm Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Vành Trăng Khuyết (Crescent Edge)", [("crit_chance_pct", [], 2.5)]),
                    ("Xé Vết Thương (Rending Curve)", [("crit_damage_pct", [], 3.0)]),
                    ("Lưỡi Liêm Đỏ (Crimson Sickle)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Nguyệt Liêm Xé Mạch (Crescent Sickle Rend)", "Crescent Sickle Rend", "major",
                             "Your crits inflict 2 Bleed stacks for 4 s; hitting a Bleeding foe grants +6% crit damage per Bleed stack (cap +30%)."),
                "minors": [
                    eff("Rạch Sâu (Deep Cut)", "Deep Cut", "minor", "+4% crit chance."),
                    eff("Máu Khó Đông (Sickle Thin Blood)", "Sickle Thin Blood", "minor", "+10% status duration."),
                ],
            },
            {
                "id": "hoi_cau", "name": "Hồi Câu", "gloss": "Returning Hook",
                "small_name": "Hồi Khí", "small": [("attack_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Vòng Xoay (Spinning Ring)", [("attack_pct", [], 2.0), ("evade_pct", [], 1.0)]),
                    ("Thu Câu (Draw Back)", [("block_rating", [], 2.5)]),
                    ("Nhất Kích Hồi Thủ (Backhand Riposte)", [("crit_damage_pct", [], 2.5)]),
                ],
                "major": eff("Hồi Câu Phản Trảm (Backhand Hook Riposte)", "Backhand Hook Riposte", "major",
                             "Every time you strip a buff or apply Hooked, immediately unleash a free hook slash (c_trig 0.45, once per 1.2 s)."),
                "minors": [
                    eff("Thu Thế Nhanh (Quick Recovery)", "Quick Recovery", "minor", "+5% evade."),
                    eff("Nối Nhịp (Chain the Swing)", "Chain the Swing", "minor", "Your arts fire +6% faster after a block for 3 s."),
                ],
            },
        ],
        "capstones": [
            cap("doat_binh", "Vạn Khí Quy Câu (All Weapons Bow to the Hook)", "All Weapons Bow to the Hook", "keystone",
                "Each time you strip a buff from the foe, gain +12% damage (up to 4 stacks) for 6 s and heal 2% max health.",
                "Your block rating cannot exceed 40"),
            cap("keo_anh", "Thiên La Địa Câu (Heaven-and-Earth Snaring Hook)", "Heaven-and-Earth Snaring Hook", "keystone",
                "Your hits ignore enemy evade while the foe has Hooked or 3+ Snared stacks.",
                "You cannot evade enemy attacks"),
            cap("liem_huyet", "Huyết Nguyệt Liên Câu (Blood-Moon Chain Sickle)", "Blood-Moon Chain Sickle", "keystone",
                "Every Bleed tick on a Hooked foe triggers a free sickle graze (c_trig 0.25, once per 1.0 s).",
                "Your ward efficiency is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 105. Quyền Đạo — Way of the Iron Fist (arms)
    # ------------------------------------------------------------------
    {
        "id": "quyen",
        "name": "Quyền Đạo",
        "title": "Thiết Quyền Chấn Nhạc",
        "gloss": "Way of the Iron Fist",
        "summary": "Bare-knuckle combo momentum ramping per consecutive hit, shock-tremor bursts, and unbreakable stance.",
        "category": "arms",
        "accent": "#E8845A",
        "req": {},
        "silhouette": "sil_quyen",
        "road_name": "Thiết Quyền Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Quyền (First Glimpse of the Iron Fist)",
        "theme_stats": [
            "attack_pct", "basic_speed_pct", "crit_damage_pct", "khi_huyet_pct",
            "block_rating", "resist_pen_pct", "defense_pct", "accuracy_pct",
        ],
        "facets": [
            {
                "id": "thiet_cot", "name": "Thiết Cốt", "gloss": "Iron Knuckle",
                "small_name": "Cốt Khí", "small": [("attack_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Nắm Đấm Thép (Steel Fist)", [("attack_pct", [], 2.5)]),
                    ("Gân Cốt Cứng (Tempered Sinew)", [("khi_huyet_pct", [], 2.5)]),
                    ("Đập Đá (Stone Breaker)", [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Thiết Quyền Toái Thạch (Stone-Crushing Fist)", "Stone-Crushing Fist", "major",
                             "Your basic hits deal +15% more damage and apply 1 Eroded stack for 4 s (once per 1 s)."),
                "minors": [
                    eff("Đấm Thẳng (Straight Jab)", "Straight Jab", "minor", "+10% basic attack coefficient."),
                    eff("Da Dày Thịt Chắc (Iron Skin)", "Iron Skin", "minor", "+8% defense."),
                ],
            },
            {
                "id": "lien_quyen", "name": "Liên Quyền", "gloss": "Chain Combo",
                "small_name": "Liên Khí", "small": [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Liên Hoàn (Relentless Chain)", [("basic_speed_pct", [], 2.5)]),
                    ("Không Kẽ Hở (No Opening)", [("accuracy_pct", [], 2.5)]),
                    ("Quyền Phong (Fist Gale)", [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Bá Quyền Điệp Thế (Stacking Fist Momentum)", "Stacking Fist Momentum", "major",
                             "Each consecutive hit you land builds 1 Fist Momentum stack (cap 10), granting +3% damage per stack; being evaded halves your stacks."),
                "minors": [
                    eff("Nhịp Quyền (Combo Rhythm)", "Combo Rhythm", "minor", "+8% basic speed."),
                    eff("Khởi Quyền (Opening Jab)", "Opening Jab", "minor", "Start each fight with 3 Fist Momentum stacks."),
                ],
            },
            {
                "id": "chan_kinh", "name": "Chấn Kình", "gloss": "Shock Tremor",
                "small_name": "Chấn Khí", "small": [("crit_damage_pct", [], 2.0), ("resist_pen_pct", [], 1.0)],
                "notables": [
                    ("Kình Lực Ngầm (Internal Force)", [("resist_pen_pct", [], 2.5)]),
                    ("Chấn Đập (Concussive Blow)", [("crit_damage_pct", [], 3.0)]),
                    ("Phá Nội (Internal Rupture)", [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Chấn Sơn Kình (Mountain-Shaking Tremor)", "Mountain-Shaking Tremor", "major",
                             "Every 5th hit triggers a shockwave free hit (c_trig 0.55) and applies 1 Pressed stack for 2 s."),
                "minors": [
                    eff("Dư Chấn (Aftershock)", "Aftershock", "minor", "Your crits deal +15% crit damage."),
                    eff("Đập Vang (Resonant Knuckle)", "Resonant Knuckle", "minor", "+8% armor penetration."),
                ],
            },
            {
                "id": "tram_bo", "name": "Trầm Bộ", "gloss": "Sunken Stance",
                "small_name": "Bộ Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Đứng Vững (Rooted Horse Stance)", [("block_rating", [], 2.5)]),
                    ("Thân Như Bàn Thạch (Boulder Body)", [("defense_pct", [], 2.5)]),
                    ("Chịu Đòn (Iron Guard)", [("khi_huyet_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Bất Động Kim Cương Thế (Unmoved Vajra Stance)", "Unmoved Vajra Stance", "major",
                             "You cannot be pushed or moved; while you hold 5+ Fist Momentum, take 12% less damage from hits."),
                "minors": [
                    eff("Hạ Trọng Tâm (Low Center)", "Low Center", "minor", "+8 block rating."),
                    eff("Tập Quyền Hằng Ngày (Daily Forms)", "Daily Forms", "minor", "+4% cultivation speed."),
                ],
            },
            {
                "id": "huyet_quyen", "name": "Huyết Quyền", "gloss": "Bloodied Knuckle",
                "small_name": "Huyết Khí", "small": [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Máu Nóng (Boiling Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Quyền Sinh Lực (Vitality Strike)", [("attack_pct", [], 2.5)]),
                    ("Bất Khuất (Unyielding)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Quyền Phản Chấn (Bloodied Knuckle Surge)", "Bloodied Knuckle Surge", "major",
                             "When you are hit below 50% health, gain 2 Fist Momentum stacks and +15% damage for 4 s (once per 3 s)."),
                "minors": [
                    eff("Gồng Mình (Brace)", "Brace", "minor", "When hit, gain +5 block rating for 3 s."),
                    eff("Ý Chí Sắt (Iron-Fist Will)", "Iron-Fist Will", "minor", "+8% max health."),
                ],
            },
        ],
        "capstones": [
            cap("lien_quyen", "Thập Liên Bất Đoạn (Unbroken Ten-Fist Chain)", "Unbroken Ten-Fist Chain", "keystone",
                "Fist Momentum cap doubles to 20 and never decays on misses; at 20 stacks, your hits always crit.",
                "You cannot evade attacks"),
            cap("chan_kinh", "Nhất Quyền Khai Sơn (One Fist Splits the Mountain)", "One Fist Splits the Mountain", "keystone",
                "Mountain-Shaking Tremor triggers every 3rd hit and ignores block.",
                "Your art speed is reduced by 20%"),
            cap("tram_bo", "Cương Quyền Bất Hoại (Indestructible Iron Fist)", "Indestructible Iron Fist", "keystone",
                "While above 40% health, blocking an attack grants 1 Earth buff stack and fires a free fist counter (c_trig 0.45, once per 1 s).",
                "Your ward shields are 30% weaker"),
        ],
    },

    # ------------------------------------------------------------------
    # 106. Tán Đạo — Way of the Spirit Parasol (arms)
    # ------------------------------------------------------------------
    {
        "id": "tan_parasol",
        "name": "Tán Đạo",
        "title": "Linh Tán Khai Hợp",
        "gloss": "Way of the Spirit Parasol",
        "summary": "Rotating canopy parry, alternating Open-Ward and Closed-Storm stances, and deflecting whirlwind arcs.",
        "category": "arms",
        "accent": "#D4A5FF",
        "req": {},
        "silhouette": "sil_tan_parasol",
        "road_name": "Linh Tán Lộ",
        "road_spec": [("block_rating", [], 2.0)],
        "start_name": "Ngộ Tán (First Glimpse of the Spirit Parasol)",
        "theme_stats": [
            "block_rating", "evade_pct", "attack_pct", "art_speed_pct",
            "ward_efficiency_pct", "defense_pct", "crit_chance_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "khai_tan", "name": "Khai Tán", "gloss": "Open Canopy",
                "small_name": "Khai Khí", "small": [("block_rating", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Mở Tán (Spread the Ribs)", [("block_rating", [], 2.5)]),
                    ("Lọng Che (Canopy Shelter)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Giữ Tráo (Canopy Ward)", [("defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Tán Khai Hộ Chủ (Open Canopy Bastion)", "Open Canopy Bastion", "major",
                             "In Open Canopy stance, gain +20 block rating and +15% ward efficiency; blocking restores 1.5% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Nan Tán Cứng (Steel Ribs)", "Steel Ribs", "minor", "+8 block rating."),
                    eff("Che Mưa Gió (Rain Shield)", "Rain Shield", "minor", "+10% all resistances while shielded."),
                ],
            },
            {
                "id": "hop_tan", "name": "Hợp Tán", "gloss": "Closed Storm",
                "small_name": "Hợp Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Thu Tán (Snap Shut)", [("attack_pct", [], 2.5)]),
                    ("Mũi Tán Nhọn (Parasol Spike)", [("crit_chance_pct", [], 2.5)]),
                    ("Đâm Xoáy (Spiral Thrust)", [("attack_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tán Hợp Phá Phong (Closed Parasol Thrust)", "Closed Parasol Thrust", "major",
                             "In Closed Storm stance, your hits deal +18% more damage and gain +8% crit chance."),
                "minors": [
                    eff("Đầu Tán Sắc (Iron Ferrule)", "Iron Ferrule", "minor", "+8% attack."),
                    eff("Xoay Cổ Tay (Wrist Flick)", "Wrist Flick", "minor", "+6% art speed."),
                ],
            },
            {
                "id": "chuyen_tan", "name": "Chuyển Tán", "gloss": "Stance Alternation",
                "small_name": "Chuyển Khí", "small": [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Đóng Mở Nhịp Nhàng (Rhythmic Fold)", [("art_speed_pct", [], 2.5)]),
                    ("Lướt Gió (Wind Glide)", [("evade_pct", [], 2.0)]),
                    ("Nhất Khai Nhất Hợp (Open and Shut)", [("art_speed_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Khai Hợp Vô Thường (Alternating Parasol Stance)", "Alternating Parasol Stance", "major",
                             "Each art fired toggles between Open Canopy and Closed Storm; on stance switch, gain a 5% max-health shield for 3 s and +12% art speed for 3 s."),
                "minors": [
                    eff("Chuyển Thế Nhanh (Quick Pivot)", "Quick Pivot", "minor", "+5% evade."),
                    eff("Thu Gió (Gather the Gust)", "Gather the Gust", "minor", "Switching stance grants 1 Wind buff stack."),
                ],
            },
            {
                "id": "toan_tan", "name": "Toàn Tán", "gloss": "Spinning Canopy",
                "small_name": "Toàn Khí", "small": [("evade_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Tán Xoay (Whirling Canopy)", [("evade_pct", [], 2.5)]),
                    ("Hất Đòn (Deflecting Rim)", [("block_rating", [], 2.5)]),
                    ("Vòng Gió (Wind Ring)", [("evade_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Tán Toàn Phản Phong (Whirling Canopy Deflection)", "Whirling Canopy Deflection", "major",
                             "When you block or evade, fire a spinning parasol arc (c_trig 0.40, once per 1 s) and apply 1 Wind debuff stack."),
                "minors": [
                    eff("Mép Tán Sắc (Bladed Rim)", "Bladed Rim", "minor", "Your crits apply 1 Bleed stack for 3 s (once per 1.5 s)."),
                    eff("Dạo Dưới Mưa (Walk in the Rain)", "Walk in the Rain", "minor", "+6% travel speed."),
                ],
            },
            {
                "id": "hoa_tan", "name": "Hoa Tán", "gloss": "Blossom Canopy",
                "small_name": "Hoa Khí", "small": [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Vẽ Hoa Lên Tán (Painted Silk)", [("resist_pct", [], 2.5)]),
                    ("Hương Tán (Silken Grace)", [("defense_pct", [], 2.5)]),
                    ("Bền Bỉ (Lacquered Frame)", [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Hoa Tán Tịch Vũ (Blossom Canopy Calm)", "Blossom Canopy Calm", "major",
                             "Every 2nd stance switch cleanses 1 debuff from yourself and heals 2.5% max health."),
                "minors": [
                    eff("Lụa Bền (Tough Silk)", "Tough Silk", "minor", "+8% defense."),
                    eff("Tâm Tĩnh Dưới Tán (Calm Beneath the Canopy)", "Calm Beneath the Canopy", "minor", "+8% all resistances."),
                ],
            },
        ],
        "capstones": [
            cap("chuyen_tan", "Khai Hợp Tự Tại (Effortless Open and Shut)", "Effortless Open and Shut", "keystone",
                "You gain both Open Canopy and Closed Storm bonuses simultaneously for 3 s after firing any art.",
                "Your arts cost 15% more linh lực"),
            cap("toan_tan", "Thiên Toàn Vạn Ảnh Tán (Ten-Thousand-Shadow Spinning Parasol)", "Ten-Thousand-Shadow Spinning Parasol", "keystone",
                "Whirling Canopy Deflection has no cooldown and also applies 1 Blinded stack (once per 2 s).",
                "Your basic attack speed is reduced by 20%"),
            cap("khai_tan", "Bất Phá Linh Tán (Unbroken Spirit Parasol)", "Unbroken Spirit Parasol", "keystone",
                "Your block chance is rolled twice (double block) while you hold an active ward shield.",
                "Your evade is set to 0"),
        ],
    },

    # ------------------------------------------------------------------
    # 107. Lũy Đạo — Way of the Citadel Rampart (defense)
    # ------------------------------------------------------------------
    {
        "id": "luy",
        "name": "Lũy Đạo",
        "title": "Thiên Lũy Bất Di",
        "gloss": "Way of the Citadel Rampart",
        "summary": "Layered bastion fortifications, hardening armor after surviving bursts, and immovable citadel anchor.",
        "category": "defense",
        "accent": "#A69076",
        "req": {},
        "silhouette": "sil_luy",
        "road_name": "Thạch Lũy Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Lũy (First Glimpse of the Citadel Rampart)",
        "theme_stats": [
            "defense_pct", "block_rating", "khi_huyet_pct", "ward_efficiency_pct",
            "resist_pct", "body_shield_pct", "health_regen_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "thach_tuong", "name": "Thạch Tường", "gloss": "Stone Wall",
                "small_name": "Tường Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Đá Tảng (Ashlar Block)", [("defense_pct", [], 2.5)]),
                    ("Thành Cao (High Parapet)", [("khi_huyet_pct", [], 2.5)]),
                    ("Nền Móng (Deep Foundation)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Trọng Lũy Chịu Đòn (Citadel Wall Brace)", "Citadel Wall Brace", "major",
                             "When you take a hit dealing more than 8% of your max health, gain +15% defense and +15 block rating for 4 s."),
                "minors": [
                    eff("Đá Dày (Rampart Thick Stone)", "Rampart Thick Stone", "minor", "+10% defense."),
                    eff("Chân Tường Vững (Rampart Footing)", "Rampart Footing", "minor", "+8% status resistance."),
                ],
            },
            {
                "id": "trung_luy", "name": "Trùng Lũy", "gloss": "Layered Ramparts",
                "small_name": "Trùng Khí", "small": [("ward_efficiency_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Tam Trùng Lũy (Triple Wall)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Hộ Thân Lũy (Rampart Shell)", [("body_shield_pct", [], 2.5)]),
                    ("Trùng Điệp (Layered Bastion)", [("ward_efficiency_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Tam Trùng Hộ Thành (Triple Bastion Ward)", "Triple Bastion Ward", "major",
                             "At fight start and every 12 s, gain a 7% max-health shield for 6 s and 1 Earth buff stack."),
                "minors": [
                    eff("Tường Ngoài (Outer Bailey)", "Outer Bailey", "minor", "+10% ward efficiency."),
                    eff("Hao Tổn Giảm (Low Upkeep)", "Low Upkeep", "minor", "-10% formation upkeep."),
                ],
            },
            {
                "id": "bat_di", "name": "Bất Di", "gloss": "Immovable Anchor",
                "small_name": "Bất Di Khí", "small": [("block_rating", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Cọc Đóng Sâu (Driven Pile)", [("block_rating", [], 2.5)]),
                    ("Tâm Bất Động (Steady Gate)", [("status_resist_pct", [], 2.5)]),
                    ("Không Lùi Bước (No Retreat)", [("block_rating", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Bàn Thạch Bất Di (Immovable Rampart)", "Immovable Rampart", "major",
                             "You are unmoved by knockback or displacement; every 2 s you stand unmoved, gain 1 Rampart stack (cap 6, +3% defense and +3 block rating each)."),
                "minors": [
                    eff("Giữ Cổng (Hold the Rampart Gate)", "Hold the Rampart Gate", "minor", "+10 block rating."),
                    eff("Kháng Khống Chế (Rampart Iron Anchor)", "Rampart Iron Anchor", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "thu_thanh", "name": "Thủ Thành", "gloss": "Garrison Endurance",
                "small_name": "Thủ Khí", "small": [("health_regen_pct", [], 0.8), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Lương Thảo Đủ (Full Granary)", [("khi_huyet_pct", [], 2.5)]),
                    ("Hồi Sức Trong Thành (Garrison Rest)", [("health_regen_pct", [], 1.2)]),
                    ("Thành Trì Kiên Cố (Fortified Keep)", [("health_regen_pct", [], 0.8), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Kiên Bích Thanh Dã (Fortify and Endure)", "Fortify and Endure", "major",
                             "While your shield holds, your health regeneration is increased by +35% and incoming tick damage is reduced by 15%."),
                "minors": [
                    eff("Giếng Trong Thành (Citadel Well)", "Citadel Well", "minor", "+10% healing taken."),
                    eff("Sửa Thành (Mending the Wall)", "Mending the Wall", "minor", "+10% health regeneration."),
                ],
            },
            {
                "id": "phan_tien", "name": "Phản Tiễn", "gloss": "Battlement Volley",
                "small_name": "Tiễn Khí", "small": [("resist_pct", [], 1.5), ("block_rating", [], 1.0)],
                "notables": [
                    ("Lỗ Châu Mai (Arrow Slit)", [("block_rating", [], 2.5)]),
                    ("Giáp Đá (Stone Mantle)", [("resist_pct", [], 2.5)]),
                    ("Thành Phản (Rampart Rebound)", [("defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Thành Đầu Phản Tiễn (Battlement Counter-Volley)", "Battlement Counter-Volley", "major",
                             "When you block an attack, return 25% of the blocked damage to the attacker and apply 1 Earth debuff stack (once per 1 s)."),
                "minors": [
                    eff("Tường Chắn Tên (Arrow Shield)", "Arrow Shield", "minor", "+8% all resistances."),
                    eff("Cổng Sắt (Iron Portcullis)", "Iron Portcullis", "minor", "Once per fight, refuse down and heal 10% max health."),
                ],
            },
        ],
        "capstones": [
            cap("trung_luy", "Vạn Trùng Thiên Lũy (Ten-Thousand-Fold Sky Rampart)", "Ten-Thousand-Fold Sky Rampart", "keystone",
                "A single hit can never deal more than 18% of your max health while you have an active shield.",
                "Your evade is set to 0 and travel speed is -15%"),
            cap("bat_di", "Bất Động Như Sơn (Unmoved as a Mountain)", "Unmoved as a Mountain", "keystone",
                "Immovable Rampart stacks double to 12 and never reset; at 12 stacks you are immune to Stun/Bound/Off-Guard.",
                "Your escape chance is set to 0"),
            cap("thu_thanh", "Thành Không Thất Thủ (The Unfallen Citadel)", "The Unfallen Citadel", "keystone",
                "Your shields never decay over time and gain a minimum floor equal to 4% of your max health.",
                "Your attack is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 108. Quy Đạo — Way of the Spirit Tortoise (defense)
    # ------------------------------------------------------------------
    {
        "id": "quy_shell",
        "name": "Quy Đạo",
        "title": "Huyền Quy Trường Thọ",
        "gloss": "Way of the Spirit Tortoise",
        "summary": "Glacial endurance, thorny carapace return damage when shielded, and deep longevity recovery.",
        "category": "defense",
        "accent": "#6E9E7A",
        "req": {},
        "silhouette": "sil_quy_shell",
        "road_name": "Huyền Quy Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Ngộ Quy (First Glimpse of the Spirit Tortoise)",
        "theme_stats": [
            "khi_huyet_pct", "defense_pct", "health_regen_pct", "ward_efficiency_pct",
            "resist_pct", "lifespan_pct", "block_rating", "healing_pct",
        ],
        "facets": [
            {
                "id": "quy_giap", "name": "Quy Giáp", "gloss": "Carapace Shell",
                "small_name": "Giáp Khí", "small": [("defense_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Mai Đá Cổ (Ancient Shell)", [("defense_pct", [], 2.5)]),
                    ("Vân Mai Rùa (Hexagonal Scutes)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Lưng Đồi (Hill-Back)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Huyền Quy Thạch Giáp (Mystic Tortoise Carapace)", "Mystic Tortoise Carapace", "major",
                             "When your ward absorbs damage, gain +2% defense for 5 s (stacks up to 6 times) and reflect 18% of absorbed damage."),
                "minors": [
                    eff("Vảy Cứng (Hard Scute)", "Hard Scute", "minor", "+10% ward efficiency."),
                    eff("Mai Kín (Sealed Carapace)", "Sealed Carapace", "minor", "+10% defense."),
                ],
            },
            {
                "id": "gai_quy", "name": "Gai Quy", "gloss": "Thorny Scutes",
                "small_name": "Gai Khí", "small": [("block_rating", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Gai Ngược (Backwards Spine)", [("block_rating", [], 2.5)]),
                    ("Vỏ Gai (Thorny Ridge)", [("resist_pct", [], 2.5)]),
                    ("Chạm Là Đau (Biting Rim)", [("defense_pct", [], 1.5), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Bàn Quy Phản Thích (Spined Tortoise Return)", "Spined Tortoise Return", "major",
                             "Whenever you are hit while shielded, deal 30% return damage and inflict 1 Bleed stack on the attacker (once per 1 s)."),
                "minors": [
                    eff("Gai Nhọn (Sharp Scute)", "Sharp Scute", "minor", "+8 block rating."),
                    eff("Kháng Đòn (Thick Ridge)", "Thick Ridge", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "quy_tuc", "name": "Quy Tức", "gloss": "Tortoise Breath",
                "small_name": "Tức Khí", "small": [("health_regen_pct", [], 0.8), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Thở Sâu (Deep Hibernation)", [("health_regen_pct", [], 1.2)]),
                    ("Hồi Sinh Chậm (Slow Renewal)", [("healing_pct", [], 2.5)]),
                    ("Mạch Chậm (Slow Pulse)", [("health_regen_pct", [], 0.8), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Quy Tức Dưỡng Sinh (Tortoise Breath Recovery)", "Tortoise Breath Recovery", "major",
                             "Every 4 s, heal 3% of your max health and gain 1 Water buff stack."),
                "minors": [
                    eff("Hơi Dài (Tortoise Long Breath)", "Tortoise Long Breath", "minor", "+12% health regeneration."),
                    eff("Tĩnh Tâm Dưỡng Khí (Quiet Breathing)", "Quiet Breathing", "minor", "+3% cultivation speed in seclusion."),
                ],
            },
            {
                "id": "truong_tho", "name": "Trường Thọ", "gloss": "Longevity",
                "small_name": "Thọ Khí", "small": [("lifespan_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Ngàn Năm (Thousand Years)", [("lifespan_pct", [], 2.5)]),
                    ("Huyết Mạch Dài (Long Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Bất Lão (Ageless Shell)", [("lifespan_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thọ Nguyên Bất Tận (Ageless Tortoise Marrow)", "Ageless Tortoise Marrow", "major",
                             "Your max health is bolstered by +12%; when you drop below 35% health, gain a 10% max-health shield for 5 s (once per 15 s)."),
                "minors": [
                    eff("Thọ Khí (Vital Span)", "Vital Span", "minor", "+10% lifespan."),
                    eff("Kháng Độc Cổ (Ancient Resistance)", "Ancient Resistance", "minor", "+12% pill poison resistance."),
                ],
            },
            {
                "id": "tram_tinh", "name": "Trầm Tĩnh", "gloss": "Glacial Stillness",
                "small_name": "Tĩnh Khí", "small": [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Đáy Sông Sâu (Deep Riverbed)", [("resist_pct", [], 2.5)]),
                    ("Chậm Mà Chắc (Slow and Steady)", [("defense_pct", [], 2.5)]),
                    ("Lặng Nước (Still Water)", [("healing_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Trầm Uyên Bất Động (Glacial Riverbed Stillness)", "Glacial Riverbed Stillness", "major",
                             "Incoming tick damage is reduced by 20% and enemy critical damage against you is dampened by 15%."),
                "minors": [
                    eff("Lắng Đọng (Sediment Calm)", "Sediment Calm", "minor", "+10% healing."),
                    eff("Chậm Rãi (Unrushed)", "Unrushed", "minor", "Your buffs last +10% longer."),
                ],
            },
        ],
        "capstones": [
            cap("quy_giap", "Bát Quái Huyền Quy Giáp (Eight-Trigram Tortoise Carapace)", "Eight-Trigram Tortoise Carapace", "keystone",
                "While shielded, you take 18% less damage from all hits and reflect 35% of absorbed damage back as physical/water damage.",
                "Your art speed and basic speed are reduced by 15%"),
            cap("quy_tuc", "Thiên Niên Quy Tức Công (Millennium Tortoise Breath)", "Millennium Tortoise Breath", "keystone",
                "Every 4 s of Tortoise Breath Recovery also cleanses 1 debuff and grants a 4% max-health shield if at full health.",
                "You deal 15% less critical damage"),
            cap("truong_tho", "Bất Tử Huyền Quy (Undying Mystic Tortoise)", "Undying Mystic Tortoise", "keystone",
                "Once per fight, refuse down and immediately restore 25% max health plus a 15% max-health shield for 5 s.",
                "Your evade is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 109. Hổ Phách Đạo — Way of Amber Preservation (defense)
    # ------------------------------------------------------------------
    {
        "id": "ho_phach",
        "name": "Hổ Phách Đạo",
        "title": "Hổ Phách Phong Tồn",
        "gloss": "Way of Amber Preservation",
        "summary": "Encasing and preserving buffs and timers, resin stasis wards, and steady amber regeneration.",
        "category": "defense",
        "accent": "#E8A838",
        "req": {},
        "silhouette": "sil_ho_phach",
        "road_name": "Hổ Phách Lộ",
        "road_spec": [("stack_duration_pct", [], 2.0)],
        "start_name": "Ngộ Hổ Phách (First Glimpse of Amber Preservation)",
        "theme_stats": [
            "stack_duration_pct", "cast_ward_duration_pct", "ward_efficiency_pct",
            "health_regen_pct", "defense_pct", "resist_pct", "lifespan_pct", "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "phong_nhua", "name": "Phong Nhựa", "gloss": "Resin Encasing",
                "small_name": "Nhựa Khí", "small": [("cast_ward_duration_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Nhựa Thông Vàng (Golden Pine Resin)", [("cast_ward_duration_pct", [], 2.5)]),
                    ("Bọc Hổ Phách (Amber Coating)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Lớp Nhựa Dày (Thick Resin)", [("defense_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Nhựa Tùng Bọc Thân (Golden Resin Ward)", "Golden Resin Ward", "major",
                             "Your cast wards last +25% longer and grant +10% defense while active."),
                "minors": [
                    eff("Dẻo Nhựa (Pliable Resin)", "Pliable Resin", "minor", "+12% cast ward duration."),
                    eff("Keo Vàng (Amber Seal)", "Amber Seal", "minor", "+8% ward efficiency."),
                ],
            },
            {
                "id": "ton_tuc", "name": "Tồn Tức", "gloss": "Preserved Buffs",
                "small_name": "Tồn Khí", "small": [("stack_duration_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Giữ Nguyên Vẹn (Intact Preservation)", [("stack_duration_pct", [], 2.5)]),
                    ("Chống Xói Mòn (Resist Decay)", [("timer_resist_pct", [], 2.5)]),
                    ("Lưu Khí (Stored Breath)", [("stack_duration_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Hổ Phách Tồn Khí (Amber-Preserved Qi)", "Amber-Preserved Qi", "major",
                             "Whenever you gain a buff stack, extend all your active buffs by 1 s (once per 2 s) and gain +10% cleanse resistance."),
                "minors": [
                    eff("Không Phai (Unfading)", "Unfading", "minor", "+12% buff stack duration."),
                    eff("Bền Vững (Enduring)", "Enduring", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "ngung_thoi", "name": "Ngưng Thời", "gloss": "Resin Stasis",
                "small_name": "Ngưng Khí", "small": [("defense_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Đông Cứng Thời Gian (Frozen Moment)", [("timer_resist_pct", [], 2.5)]),
                    ("Vỏ Tĩnh Lặng (Stillness Shell)", [("defense_pct", [], 2.5)]),
                    ("Khoảnh Khắc Vàng (Golden Instant)", [("cast_ward_duration_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Hổ Phách Ngưng Trệ (Amber Stasis)", "Amber Stasis", "major",
                             "When your shield is broken, trigger Amber Stasis for 2 s: dampen incoming damage by 25% and pause decay on your buffs (once per 10 s)."),
                "minors": [
                    eff("Khựng Nhịp (Brief Pause)", "Brief Pause", "minor", "When hit, gain +8% defense for 2 s."),
                    eff("Bọc Kín (Sealed Amber)", "Sealed Amber", "minor", "+8% all resistances."),
                ],
            },
            {
                "id": "duong_ho", "name": "Dưỡng Hổ", "gloss": "Amber Regeneration",
                "small_name": "Dưỡng Khí", "small": [("health_regen_pct", [], 0.8), ("lifespan_pct", [], 1.5)],
                "notables": [
                    ("Mạch Nhựa Sống (Living Resin)", [("health_regen_pct", [], 1.2)]),
                    ("Trường Tồn (Long Preservation)", [("lifespan_pct", [], 2.5)]),
                    ("Dưỡng Huyết (Nourished Marrow)", [("health_regen_pct", [], 0.8), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Nhựa Vàng Dưỡng Mạch (Amber Marrow Renewal)", "Amber Marrow Renewal", "major",
                             "For each active buff stack you hold, gain +4% health regeneration (cap +32%)."),
                "minors": [
                    eff("Giọt Nhựa Ấm (Warm Drop)", "Warm Drop", "minor", "+10% health regeneration."),
                    eff("Bảo Quản Dược Liệu (Herb Preservation)", "Herb Preservation", "minor", "+10% pill effect."),
                ],
            },
            {
                "id": "tinh_hach", "name": "Tinh Phách", "gloss": "Fossilized Core",
                "small_name": "Phách Khí", "small": [("resist_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Lõi Hổ Phách (Amber Heart)", [("resist_pct", [], 2.5)]),
                    ("Ngàn Năm Không Hư (Millennium Amber)", [("lifespan_pct", [], 2.0), ("stack_duration_pct", [], 1.5)]),
                    ("Kết Tinh (Crystallized Resin)", [("ward_efficiency_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Vạn Niên Hổ Phách Tâm (Ten-Thousand-Year Amber Core)", "Ten-Thousand-Year Amber Core", "major",
                             "Every 6 s, gain 1 Earth buff stack and refresh your oldest active ward shield by 2 s."),
                "minors": [
                    eff("Ánh Vàng Dịu (Soft Amber Glow)", "Soft Amber Glow", "minor", "+8% all resistances."),
                    eff("Giữ Tinh Túy (Lock Essence)", "Lock Essence", "minor", "+8% lifespan."),
                ],
            },
        ],
        "capstones": [
            cap("ton_tuc", "Vĩnh Tồn Hổ Phách Cảnh (Eternal Amber Preservation)", "Eternal Amber Preservation", "keystone",
                "Your buff stacks cannot be stripped by enemy effects and last +50% longer.",
                "You cannot gain more than 12 total buff stacks at once"),
            cap("ngung_thoi", "Thời Gian Phong Ấn (Time-Sealed Amber)", "Time-Sealed Amber", "keystone",
                "Amber Stasis triggers automatically every 12 s even without a shield break, granting a 8% max-health shield and 30% damage dampening for 2.5 s.",
                "Your art cooldowns cannot be hasted above +10%"),
            cap("phong_nhua", "Kim Phách Bất Diệt Thân (Indestructible Golden Amber Body)", "Indestructible Golden Amber Body", "keystone",
                "While you hold 4+ buff stacks, incoming critical hits deal 35% less damage to you.",
                "Your attack is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 110. Lưu Ly Đạo — Way of Glazed Crystal (defense)
    # ------------------------------------------------------------------
    {
        "id": "luu_ly",
        "name": "Lưu Ly Đạo",
        "title": "Lưu Ly Tịnh Thân",
        "gloss": "Way of Glazed Crystal",
        "summary": "Translucent crystal armor, light refraction, active debuff cleansing, and high curse and soul-hit resistance.",
        "category": "defense",
        "accent": "#8CE8FF",
        "req": {},
        "silhouette": "sil_luu_ly",
        "road_name": "Lưu Ly Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Ngộ Lưu Ly (First Glimpse of Glazed Crystal)",
        "theme_stats": [
            "soul_res_pct", "status_resist_pct", "resist_pct", "defense_pct",
            "tam_ma_resist_pct", "ward_efficiency_pct", "healing_pct", "body_shield_pct",
        ],
        "facets": [
            {
                "id": "luu_ly_than", "name": "Lưu Ly Thân", "gloss": "Glazed Crystal Body",
                "small_name": "Lưu Ly Khí", "small": [("defense_pct", [], 1.5), ("body_shield_pct", [], 1.5)],
                "notables": [
                    ("Thân Trong Suốt (Translucent Frame)", [("defense_pct", [], 2.5)]),
                    ("Giáp Pha Lê (Crystal Mantle)", [("body_shield_pct", [], 2.5)]),
                    ("Ánh Men Sứ (Glazed Sheen)", [("defense_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)]),
                ],
                "major": eff("Lưu Ly Bảo Giáp (Glazed Crystal Armor)", "Glazed Crystal Armor", "major",
                             "Your body shield also absorbs 25% of incoming soul and chaos damage; when hit, gain a 3% max-health shield (once per 4 s)."),
                "minors": [
                    eff("Mặt Kính Sáng (Polished Facet)", "Polished Facet", "minor", "+10% defense."),
                    eff("Lớp Men Dày (Thick Glaze)", "Thick Glaze", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "tinh_khiet", "name": "Tịnh Khiết", "gloss": "Spotless Purity",
                "small_name": "Tịnh Khí", "small": [("status_resist_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Không Nhiễm Bụi (Unstained)", [("status_resist_pct", [], 2.5)]),
                    ("Rửa Sạch (Purifying Wash)", [("healing_pct", [], 2.5)]),
                    ("Tâm Như Ngọc (Jade-Clear Heart)", [("status_resist_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Lưu Ly Tịnh Hóa (Crystal Purification)", "Crystal Purification", "major",
                             "Every 5 s, cleanse 1 debuff or curse from yourself; each cleanse heals you for 2.5% of max health."),
                "minors": [
                    eff("Trong Veo (Crystal Clear)", "Crystal Clear", "minor", "+10% status resistance."),
                    eff("Tẩy Trần (Crystal Dust Wash)", "Crystal Dust Wash", "minor", "+10% healing."),
                ],
            },
            {
                "id": "chiet_quang", "name": "Chiết Quang", "gloss": "Light Refraction",
                "small_name": "Quang Khí", "small": [("resist_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Lăng Kính (Crystal Prism)", [("resist_pct", [], 2.5)]),
                    ("Tán Xạ Ánh Sáng (Refracting Shield)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Phản Chiếu (Mirror Glaze)", [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thất Sắc Chiết Quang (Prismatic Refraction)", "Prismatic Refraction", "major",
                             "Whenever an enemy applies a curse or debuff to you, reflect 15% of your next hit's defense-scaled damage or apply Blinded for 2 s (once per 3 s)."),
                "minors": [
                    eff("Mặt Cắt Sáng (Bright Bevel)", "Bright Bevel", "minor", "+10% all resistances."),
                    eff("Chói Mắt (Dazzling Glaze)", "Dazzling Glaze", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "ho_hon", "name": "Hộ Hồn", "gloss": "Soul Purity",
                "small_name": "Hồn Khí", "small": [("soul_res_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Thần Thức Trong Suốt (Clear Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Trừ Tâm Ma (Clear Heart Demon)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Hồn Kính (Mirror Soul)", [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Lưu Ly Hộ Hồn Tráo (Crystal Soul-Ward)", "Crystal Soul-Ward", "major",
                             "When you take soul damage, reduce it by 20% and reflect 20% of the soul damage back to the attacker (once per 1.5 s)."),
                "minors": [
                    eff("Định Hồn (Crystal Steady Soul)", "Crystal Steady Soul", "minor", "+10% soul resistance."),
                    eff("Tâm Không Vẩn Đục (Crystal Untainted Mind)", "Crystal Untainted Mind", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "ngoc_luyen", "name": "Ngọc Luyện", "gloss": "Kiln-Fired Temper",
                "small_name": "Luyện Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Lửa Lò Luyện (Kiln Fire)", [("resist_pct", [], 2.5)]),
                    ("Men Ngọc (Porcelain Sheen)", [("defense_pct", [], 2.5)]),
                    ("Trong Ngoài Như Một (Pure Inside and Out)", [("soul_res_pct", [], 1.5), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Bát Nhã Lưu Ly Quang (Kiln-Tempered Radiance)", "Kiln-Tempered Radiance", "major",
                             "Every time you cleanse a debuff, gain +8% all resistances and +8% soul resistance for 5 s (stacks up to 3 times)."),
                "minors": [
                    eff("Không Tì Vết (Flawless Glaze)", "Flawless Glaze", "minor", "+8% defense."),
                    eff("Luyện Tâm (Tempered Spirit)", "Tempered Spirit", "minor", "Heart demon gain after fights is reduced by 15%."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_khiet", "Vô Cấu Lưu Ly Thân (Spotless Glazed Crystal Body)", "Spotless Glazed Crystal Body", "keystone",
                "You are immune to Poison and Bleed ticks while above 50% health, and Crystal Purification cleanses 2 debuffs each trigger.",
                "Your ward shields have 20% less maximum capacity"),
            cap("ho_hon", "Lưu Ly Kim Thân Bất Nhiễm (Untainted Crystal Soul-Body)", "Untainted Crystal Soul-Body", "keystone",
                "Your soul resistance cannot drop below 50%, and you reflect 35% of all curse applications back onto the attacker.",
                "You deal 15% less physical damage"),
            cap("chiet_quang", "Cửu Sắc Lưu Ly Tráo (Nine-Color Crystal Dome)", "Nine-Color Crystal Dome", "keystone",
                "When your ward absorbs damage, gain 1 random elemental buff stack (once per 2 s) and cleanse 1 debuff on every 4th absorption.",
                "Your basic attack speed is reduced by 15%"),
        ],
    },
]


# ----------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("cham_needle", "One Needle Breaks Ten Thousand Wards"), ("luy", "Ten-Thousand-Fold Sky Rampart")),
    (("cau_sickle", "All Weapons Bow to the Hook"), ("ho_phach", "Eternal Amber Preservation")),
    (("quyen", "Unbroken Ten-Fist Chain"), ("tan_parasol", "Unbroken Spirit Parasol")),
    (("quy_shell", "Eight-Trigram Tortoise Carapace"), ("luu_ly", "Spotless Glazed Crystal Body")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("quyen", "Unbroken Ten-Fist Chain"): ([], ["evade"]),
    ("tan_parasol", "Unbroken Spirit Parasol"): (["block"], ["evade"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 103. cham_needle ===
    "Rapid Needle Flurry": _dao_eff(
        "cham_needle",
        "Every 4 hits you land grant +8% basic speed for 4 s (stacks up to 3 times).",
        [
            {"id": "eff:Rapid Needle Flurry hit", "on": "hit_landed",
             "do": [{"counter": {"id": "cham_needle_flurry_cnt", "add": 1}}]},
            {"id": "eff:Rapid Needle Flurry proc", "on": "hit_landed",
             "if": [{"read": "own.counter.cham_needle_flurry_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "cham_needle_flurry_cnt", "set": 0}},
                    {"counter": {"id": "cham_needle_flurry_spd", "add": 1}}]},
            {"id": "eff:Rapid Needle Flurry mod", "on": "always",
             "scale": {"read": "own.counter.cham_needle_flurry_spd", "per": 1, "cap": 3},
             "do": [{"mod": {"basic_speed": 8}}]},
        ],
        counters=[{"id": "cham_needle_flurry_cnt", "cap": 4}, {"id": "cham_needle_flurry_spd", "cap": 3}],
    ),
    "Fine Tip": _dao_eff(
        "cham_needle",
        "+10% basic speed while above 60% linh lực.",
        [{"id": "eff:Fine Tip", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.6}],
          "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Silent Needle": _dao_eff(
        "cham_needle",
        "+12% accuracy.",
        [{"id": "eff:Silent Needle", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Seven-Point Meridian Needle": _dao_eff(
        "cham_needle",
        "Each hit adds 1 Acupoint stack (cap 7); at 7 stacks, consume them to apply Sealed Meridian for 2 s and deal +25% damage on that hit.",
        [
            {"id": "eff:Seven-Point Meridian Needle add", "on": "hit_landed",
             "do": [{"counter": {"id": "cham_needle_acupoint", "add": 1}}]},
            {"id": "eff:Seven-Point Meridian Needle burst", "on": "hit_landed",
             "if": [{"read": "own.counter.cham_needle_acupoint", "op": ">=", "value": 7}],
             "do": [{"counter": {"id": "cham_needle_acupoint", "set": 0}},
                    {"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2}},
                    {"mod": {"dmg_more": 25, "for": 1}}]},
        ],
        counters=[{"id": "cham_needle_acupoint", "cap": 7, "growing": True}],
    ),
    "Pin the Point": _dao_eff(
        "cham_needle",
        "Your hits apply 1 Snared stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Pin the Point", "on": "hit_landed", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]}],
    ),
    "Meridian Gap": _dao_eff(
        "cham_needle",
        "+8% pierce.",
        [{"id": "eff:Meridian Gap", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Cloud-Piercing Needle": _dao_eff(
        "cham_needle",
        "Your hits gain +18% bypass against ward shields and +12% armor penetration.",
        [{"id": "eff:Cloud-Piercing Needle", "on": "always",
          "do": [{"mod": {"bypass": 18, "pen": 12}}]}],
    ),
    "Needle Seam": _dao_eff(
        "cham_needle",
        "Your crits apply 1 Sundered stack for 4 s (once per 1 s).",
        [{"id": "eff:Needle Seam", "on": "crit", "limit": {"cooldown": 1.0},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Slip the Plate": _dao_eff(
        "cham_needle",
        "+10% armor penetration.",
        [{"id": "eff:Slip the Plate", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Linked Needle Thread": _dao_eff(
        "cham_needle",
        "When you fire an art, fire a free needle micro-hit (c_trig 0.35) if you landed at least 3 hits since your last art.",
        [
            {"id": "eff:Linked Needle Thread count", "on": "hit_landed",
             "do": [{"counter": {"id": "cham_needle_thread_hits", "add": 1}}]},
            {"id": "eff:Linked Needle Thread fire", "on": "art_fired",
             "if": [{"read": "own.counter.cham_needle_thread_hits", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "cham_needle_thread_hits", "set": 0}},
                    {"free_hit": {"c_trig": 0.35, "tags": ["arms"]}}]},
        ],
        counters=[{"id": "cham_needle_thread_hits", "cap": 10}],
    ),
    "Gossamer Line": _dao_eff(
        "cham_needle",
        "+8% art speed.",
        [{"id": "eff:Gossamer Line", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Embroidered Intent": _world_eff(
        "cham_needle",
        "During herb gathering, spot fine roots more easily (+10% herb growth).",
        "herb_field",
    ),
    "Needle Rain": _dao_eff(
        "cham_needle",
        "When you evade an attack, immediately loose a counter needle hit (c_trig 0.4, once per 1 s).",
        [{"id": "eff:Needle Rain", "on": "evaded", "limit": {"cooldown": 1.0},
          "do": [{"free_hit": {"c_trig": 0.4, "tags": ["arms"]}}]}],
    ),
    "Side-Step": _dao_eff(
        "cham_needle",
        "+5% evade.",
        [{"id": "eff:Side-Step", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Light Wrist": _dao_eff(
        "cham_needle",
        "Your needle crits restore 1.5% max linh lực (once per 1 s).",
        [{"id": "eff:Light Wrist", "on": "crit", "limit": {"cooldown": 1.0},
          "do": [{"gain_qi": {"share": 0.015}}]}],
    ),
    "Ten Thousand Needles Return": _dao_eff(
        "cham_needle",
        "Each hit against a target with Sealed Meridian deals +20% more damage.",
        [{"id": "eff:Ten Thousand Needles Return", "on": "always",
          "if": [{"read": "foe.status.sealed_meridian", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 20}}]}],
    ),
    "One Needle Breaks Ten Thousand Wards": _dao_eff(
        "cham_needle",
        "Your hits ignore block and gain +35% ward bypass.",
        [{"id": "eff:One Needle Breaks Ten Thousand Wards", "on": "always",
          "do": [{"mod": {"ignore_block": True, "bypass": 35}}]}],
    ),
    "Heavenly Thread Without Shadow": _dao_eff(
        "cham_needle",
        "Your hits have a 25% chance to trigger an extra micro-hit (c_trig 0.30, once per 0.6 s).",
        [{"id": "eff:Heavenly Thread Without Shadow", "on": "hit_landed",
          "chance": 0.25, "limit": {"cooldown": 0.6},
          "do": [{"free_hit": {"c_trig": 0.30, "tags": ["arms"]}}]}],
    ),

    # === 104. cau_sickle ===
    "Hook-and-Snare": _dao_eff(
        "cau_sickle",
        "Your hits apply Hooked for 3 s (once per 4 s), preventing escape and setting the target off-guard.",
        [{"id": "eff:Hook-and-Snare", "on": "hit_landed", "limit": {"cooldown": 4.0},
          "do": [{"status": {"target": "foe", "id": "hooked", "stacks": 1, "dur": 3}}]}],
    ),
    "Catch the Seam": _dao_eff(
        "cau_sickle",
        "+10% accuracy.",
        [{"id": "eff:Catch the Seam", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Quick Tug": _dao_eff(
        "cau_sickle",
        "When your attack is evaded, gain +15% accuracy for 3 s.",
        [{"id": "eff:Quick Tug", "on": "was_evaded",
          "do": [{"mod": {"acc": 15, "for": 3}}]}],
    ),
    "Silver Hook Disarm": _dao_eff(
        "cau_sickle",
        "When you block an attack, strip 1 buff from the attacker and apply 1 Sundered stack for 4 s (once per 1.5 s).",
        [{"id": "eff:Silver Hook Disarm", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}},
                 {"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 4}}]}],
    ),
    "Parry Hook": _dao_eff(
        "cau_sickle",
        "+8 block rating.",
        [{"id": "eff:Parry Hook", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Tear the Aura": _dao_eff(
        "cau_sickle",
        "Your crits strip 1 buff from the foe (once per 2 s).",
        [{"id": "eff:Tear the Aura", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"strip": {"target": "foe", "kind": "buff", "n": 1}}]}],
    ),
    "Shadow-Dragging Hook": _dao_eff(
        "cau_sickle",
        "Your hits apply 1 Snared stack for 3 s (once per 1 s) and deal +15% more damage against Hooked foes.",
        [
            {"id": "eff:Shadow-Dragging Hook snare", "on": "hit_landed", "limit": {"cooldown": 1.0},
             "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Shadow-Dragging Hook dmg", "on": "always",
             "if": [{"read": "foe.status.hooked", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
    ),
    "Trip Step": _dao_eff(
        "cau_sickle",
        "+10% accuracy against evasive targets.",
        [{"id": "eff:Trip Step", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Track the Trail": _world_eff(
        "cau_sickle",
        "+8% hunting yield in the wild.",
        "hunting",
    ),
    "Crescent Sickle Rend": _dao_eff(
        "cau_sickle",
        "Your crits inflict 2 Bleed stacks for 4 s; hitting a Bleeding foe grants +6% crit damage per Bleed stack (cap +30%).",
        [
            {"id": "eff:Crescent Sickle Rend bleed", "on": "crit",
             "do": [{"status": {"target": "foe", "id": "bleed", "stacks": 2, "dur": 4}}]},
            {"id": "eff:Crescent Sickle Rend scale", "on": "always",
             "scale": {"read": "foe.status.bleed", "per": 1, "cap": 5},
             "do": [{"mod": {"crit_mult": 6}}]},
        ],
    ),
    "Deep Cut": _dao_eff(
        "cau_sickle",
        "+4% crit chance.",
        [{"id": "eff:Deep Cut", "on": "always", "do": [{"mod": {"crit": 4}}]}],
    ),
    "Sickle Thin Blood": _dao_eff(
        "cau_sickle",
        "+10% status duration.",
        [{"id": "eff:Sickle Thin Blood", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Backhand Hook Riposte": _dao_eff(
        "cau_sickle",
        "Every time you block, unleash a free hook slash (c_trig 0.45, once per 1.2 s).",
        [{"id": "eff:Backhand Hook Riposte", "on": "blocked", "limit": {"cooldown": 1.2},
          "do": [{"free_hit": {"c_trig": 0.45, "tags": ["arms"]}}]}],
    ),
    "Quick Recovery": _dao_eff(
        "cau_sickle",
        "+5% evade.",
        [{"id": "eff:Quick Recovery", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Chain the Swing": _dao_eff(
        "cau_sickle",
        "Your arts fire +6% faster after a block for 3 s.",
        [{"id": "eff:Chain the Swing", "on": "blocked",
          "do": [{"mod": {"art_speed": 6, "for": 3}}]}],
    ),
    "All Weapons Bow to the Hook": _dao_eff(
        "cau_sickle",
        "Each time you block, gain +10% damage (up to 4 stacks) and heal 2% max health (once per 2 s).",
        [
            {"id": "eff:All Weapons Bow to the Hook proc", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "cau_sickle_disarm_stk", "add": 1}},
                    {"heal": {"share": 0.02}}]},
            {"id": "eff:All Weapons Bow to the Hook mod", "on": "always",
             "scale": {"read": "own.counter.cau_sickle_disarm_stk", "per": 1, "cap": 4},
             "do": [{"mod": {"dmg_more": 10}}]},
        ],
        counters=[{"id": "cau_sickle_disarm_stk", "cap": 4}],
    ),
    "Heaven-and-Earth Snaring Hook": _dao_eff(
        "cau_sickle",
        "Your hits gain +25% accuracy and ignore evade while the foe has Hooked.",
        [{"id": "eff:Heaven-and-Earth Snaring Hook", "on": "always",
          "if": [{"read": "foe.status.hooked", "op": ">=", "value": 1}],
          "do": [{"mod": {"acc": 25, "no_evade": True}}]}],
    ),
    "Blood-Moon Chain Sickle": _dao_eff(
        "cau_sickle",
        "Every Bleed tick you deal triggers a free sickle graze (c_trig 0.25, once per 1.0 s).",
        [{"id": "eff:Blood-Moon Chain Sickle", "on": "tick_dealt", "limit": {"cooldown": 1.0},
          "do": [{"free_hit": {"c_trig": 0.25, "tags": ["arms"]}}]}],
    ),

    # === 105. quyen ===
    "Stone-Crushing Fist": _dao_eff(
        "quyen",
        "Your hits deal +15% more damage and apply 1 Eroded stack for 4 s (once per 1 s).",
        [
            {"id": "eff:Stone-Crushing Fist dmg", "on": "always",
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Stone-Crushing Fist erode", "on": "hit_landed", "limit": {"cooldown": 1.0},
             "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Straight Jab": _dao_eff(
        "quyen",
        "+10% basic attack coefficient.",
        [{"id": "eff:Straight Jab", "on": "always", "do": [{"mod": {"basic_coef": 10}}]}],
    ),
    "Iron Skin": _dao_eff(
        "quyen",
        "+8% damage dampening.",
        [{"id": "eff:Iron Skin", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Stacking Fist Momentum": _dao_eff(
        "quyen",
        "Each consecutive hit you land builds 1 Fist Momentum stack (cap 10), granting +3% damage per stack; being evaded halves your stacks.",
        [
            {"id": "eff:Stacking Fist Momentum add", "on": "hit_landed",
             "do": [{"counter": {"id": "quyen_momentum", "add": 1}}]},
            {"id": "eff:Stacking Fist Momentum miss", "on": "was_evaded",
             "do": [{"counter": {"id": "quyen_momentum", "set": 0}}]},
            {"id": "eff:Stacking Fist Momentum mod", "on": "always",
             "scale": {"read": "own.counter.quyen_momentum", "per": 1, "cap": 10},
             "do": [{"mod": {"dmg_more": 3}}]},
        ],
        counters=[{"id": "quyen_momentum", "cap": 10, "growing": True}],
    ),
    "Combo Rhythm": _dao_eff(
        "quyen",
        "+8% basic speed.",
        [{"id": "eff:Combo Rhythm", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Opening Jab": _dao_eff(
        "quyen",
        "Start each fight with 3 Fist Momentum stacks.",
        [{"id": "eff:Opening Jab", "on": "fight_start",
          "do": [{"counter": {"id": "quyen_momentum", "add": 3}}]}],
        counters=[{"id": "quyen_momentum", "cap": 10, "growing": True}],
    ),
    "Mountain-Shaking Tremor": _dao_eff(
        "quyen",
        "Every 5th hit triggers a shockwave free hit (c_trig 0.55) and applies 1 Pressed stack for 2 s.",
        [
            {"id": "eff:Mountain-Shaking Tremor cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "quyen_tremor_cnt", "add": 1}}]},
            {"id": "eff:Mountain-Shaking Tremor proc", "on": "hit_landed",
             "if": [{"read": "own.counter.quyen_tremor_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "quyen_tremor_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.55, "tags": ["arms"]}},
                    {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 2}}]},
        ],
        counters=[{"id": "quyen_tremor_cnt", "cap": 5}],
    ),
    "Aftershock": _dao_eff(
        "quyen",
        "Your crits deal +15% crit damage.",
        [{"id": "eff:Aftershock", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Resonant Knuckle": _dao_eff(
        "quyen",
        "+8% armor penetration.",
        [{"id": "eff:Resonant Knuckle", "on": "always", "do": [{"mod": {"pen": 8}}]}],
    ),
    "Unmoved Vajra Stance": _dao_eff(
        "quyen",
        "You cannot be pushed or moved; while you hold 5+ Fist Momentum, take 12% less damage from hits.",
        [
            {"id": "eff:Unmoved Vajra Stance base", "on": "always",
             "do": [{"mod": {"unmoved": True}}]},
            {"id": "eff:Unmoved Vajra Stance guard", "on": "always",
             "if": [{"read": "own.counter.quyen_momentum", "op": ">=", "value": 5}],
             "do": [{"mod": {"dampen_taken": 12}}]},
        ],
        counters=[{"id": "quyen_momentum", "cap": 10, "growing": True}],
    ),
    "Low Center": _dao_eff(
        "quyen",
        "+8 block rating.",
        [{"id": "eff:Low Center", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Daily Forms": _world_eff(
        "quyen",
        "+4% cultivation speed.",
        "cultivation",
    ),
    "Bloodied Knuckle Surge": _dao_eff(
        "quyen",
        "When you are hit below 50% health, gain 2 Fist Momentum stacks and +15% damage for 4 s (once per 3 s).",
        [{"id": "eff:Bloodied Knuckle Surge", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "limit": {"cooldown": 3.0},
          "do": [{"counter": {"id": "quyen_momentum", "add": 2}},
                 {"mod": {"dmg_more": 15, "for": 4}}]}],
        counters=[{"id": "quyen_momentum", "cap": 10, "growing": True}],
    ),
    "Brace": _dao_eff(
        "quyen",
        "When hit, gain +5 block rating for 3 s.",
        [{"id": "eff:Brace", "on": "was_hit", "do": [{"mod": {"block": 5, "for": 3}}]}],
    ),
    "Iron-Fist Will": _dao_eff(
        "quyen",
        "+8% damage dampening below 40% health.",
        [{"id": "eff:Iron-Fist Will", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.4}],
          "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Unbroken Ten-Fist Chain": _dao_eff(
        "quyen",
        "At 10 Fist Momentum stacks, your hits always crit.",
        [{"id": "eff:Unbroken Ten-Fist Chain", "on": "always",
          "if": [{"read": "own.counter.quyen_momentum", "op": ">=", "value": 10}],
          "do": [{"mod": {"sure_crit": True}}]}],
        counters=[{"id": "quyen_momentum", "cap": 10, "growing": True}],
    ),
    "One Fist Splits the Mountain": _dao_eff(
        "quyen",
        "Your hits ignore block and trigger an extra tremor every 3 s.",
        [
            {"id": "eff:One Fist Splits the Mountain blk", "on": "always",
             "do": [{"mod": {"ignore_block": True}}]},
            {"id": "eff:One Fist Splits the Mountain hit", "on": "hit_landed",
             "limit": {"cooldown": 3.0},
             "do": [{"free_hit": {"c_trig": 0.5, "tags": ["arms"]}}]},
        ],
    ),
    "Indestructible Iron Fist": _dao_eff(
        "quyen",
        "While above 40% health, blocking an attack grants 1 Earth buff stack and fires a free fist counter (c_trig 0.45, once per 1 s).",
        [{"id": "eff:Indestructible Iron Fist", "on": "blocked",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.4}],
          "limit": {"cooldown": 1.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}},
                 {"free_hit": {"c_trig": 0.45, "tags": ["arms"]}}]}],
    ),

    # === 106. tan_parasol ===
    "Open Canopy Bastion": _dao_eff(
        "tan_parasol",
        "In Open Canopy stance, gain +20 block rating and +15% ward efficiency; blocking restores 1.5% max linh lực (once per 1.5 s).",
        [
            {"id": "eff:Open Canopy Bastion stance", "on": "always",
             "if": [{"read": "own.counter.tan_parasol_closed", "op": "==", "value": 0}],
             "do": [{"mod": {"block": 20, "ward_pct": 15}}]},
            {"id": "eff:Open Canopy Bastion qi", "on": "blocked",
             "if": [{"read": "own.counter.tan_parasol_closed", "op": "==", "value": 0}],
             "limit": {"cooldown": 1.5},
             "do": [{"gain_qi": {"share": 0.015}}]},
        ],
        counters=[{"id": "tan_parasol_closed", "cap": 1}],
    ),
    "Steel Ribs": _dao_eff(
        "tan_parasol",
        "+8 block rating.",
        [{"id": "eff:Steel Ribs", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Rain Shield": _dao_eff(
        "tan_parasol",
        "+10% all resistances while shielded.",
        [{"id": "eff:Rain Shield", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"resist": 10}}]}],
    ),
    "Closed Parasol Thrust": _dao_eff(
        "tan_parasol",
        "In Closed Storm stance, your hits deal +18% more damage and gain +8% crit chance.",
        [{"id": "eff:Closed Parasol Thrust", "on": "always",
          "if": [{"read": "own.counter.tan_parasol_closed", "op": "==", "value": 1}],
          "do": [{"mod": {"dmg_more": 18, "crit": 8}}]}],
        counters=[{"id": "tan_parasol_closed", "cap": 1}],
    ),
    "Iron Ferrule": _dao_eff(
        "tan_parasol",
        "+8% damage.",
        [{"id": "eff:Iron Ferrule", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Wrist Flick": _dao_eff(
        "tan_parasol",
        "+6% art speed.",
        [{"id": "eff:Wrist Flick", "on": "always", "do": [{"mod": {"art_speed": 6}}]}],
    ),
    "Alternating Parasol Stance": _dao_eff(
        "tan_parasol",
        "Each art fired toggles between Open Canopy and Closed Storm; on stance switch, gain a 5% max-health shield for 3 s and +12% art speed for 3 s.",
        [
            {"id": "eff:Alternating Parasol Stance to_open", "on": "art_fired",
             "if": [{"read": "own.counter.tan_parasol_closed", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "tan_parasol_closed", "set": 0}},
                    {"counter": {"id": "tan_parasol_just_opened", "set": 1}},
                    {"shield": {"share": 0.05, "for": 3}},
                    {"mod": {"art_speed": 12, "for": 3}}]},
            {"id": "eff:Alternating Parasol Stance to_closed", "on": "art_fired",
             "if": [{"read": "own.counter.tan_parasol_closed", "op": "==", "value": 0},
                    {"read": "own.counter.tan_parasol_just_opened", "op": "==", "value": 0}],
             "do": [{"counter": {"id": "tan_parasol_closed", "set": 1}},
                    {"shield": {"share": 0.05, "for": 3}},
                    {"mod": {"art_speed": 12, "for": 3}}]},
            {"id": "eff:Alternating Parasol Stance reset", "on": "art_fired",
             "if": [{"read": "own.counter.tan_parasol_just_opened", "op": ">=", "value": 1}],
             "do": [{"counter": {"id": "tan_parasol_just_opened", "set": 0}}]},
        ],
        counters=[{"id": "tan_parasol_closed", "cap": 1}, {"id": "tan_parasol_just_opened", "cap": 1}],
    ),
    "Quick Pivot": _dao_eff(
        "tan_parasol",
        "+5% evade.",
        [{"id": "eff:Quick Pivot", "on": "always", "do": [{"mod": {"evade": 5}}]}],
    ),
    "Gather the Gust": _dao_eff(
        "tan_parasol",
        "Firing an art grants 1 Wind buff stack (once per 3 s).",
        [{"id": "eff:Gather the Gust", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "wind", "n": 1}}]}],
    ),
    "Whirling Canopy Deflection": _dao_eff(
        "tan_parasol",
        "When you block or evade, fire a spinning parasol arc (c_trig 0.40, once per 1 s) and apply 1 Wind debuff stack.",
        [
            {"id": "eff:Whirling Canopy Deflection blk", "on": "blocked", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.40, "tags": ["arms"]}},
                    {"stacks": {"side": "foe", "kind": "debuff", "el": "wind", "n": 1}}]},
            {"id": "eff:Whirling Canopy Deflection evd", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.40, "tags": ["arms"]}},
                    {"stacks": {"side": "foe", "kind": "debuff", "el": "wind", "n": 1}}]},
        ],
    ),
    "Bladed Rim": _dao_eff(
        "tan_parasol",
        "Your crits apply 1 Bleed stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Bladed Rim", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 3}}]}],
    ),
    "Walk in the Rain": _world_eff(
        "tan_parasol",
        "+6% travel speed.",
        "travel",
    ),
    "Blossom Canopy Calm": _dao_eff(
        "tan_parasol",
        "Every 2nd art fired cleanses 1 debuff from yourself and heals 2.5% max health.",
        [
            {"id": "eff:Blossom Canopy Calm cnt", "on": "art_fired",
             "do": [{"counter": {"id": "tan_parasol_calm_cnt", "add": 1}}]},
            {"id": "eff:Blossom Canopy Calm proc", "on": "art_fired",
             "if": [{"read": "own.counter.tan_parasol_calm_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "tan_parasol_calm_cnt", "set": 0}},
                    {"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                    {"heal": {"share": 0.025}}]},
        ],
        counters=[{"id": "tan_parasol_calm_cnt", "cap": 2}],
    ),
    "Tough Silk": _dao_eff(
        "tan_parasol",
        "+8% damage dampening.",
        [{"id": "eff:Tough Silk", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Calm Beneath the Canopy": _dao_eff(
        "tan_parasol",
        "+8% all resistances.",
        [{"id": "eff:Calm Beneath the Canopy", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Effortless Open and Shut": _dao_eff(
        "tan_parasol",
        "For 3 s after firing any art, gain +15% damage and +15 block rating.",
        [{"id": "eff:Effortless Open and Shut", "on": "art_fired",
          "do": [{"mod": {"dmg_more": 15, "block": 15, "for": 3}}]}],
    ),
    "Ten-Thousand-Shadow Spinning Parasol": _dao_eff(
        "tan_parasol",
        "When you block or evade, apply 1 Blinded stack for 3 s (once per 2 s).",
        [
            {"id": "eff:Ten-Thousand-Shadow Spinning Parasol blk", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Ten-Thousand-Shadow Spinning Parasol evd", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 3}}]},
        ],
    ),
    "Unbroken Spirit Parasol": _dao_eff(
        "tan_parasol",
        "Your block chance is rolled twice (double block) while you hold an active ward shield.",
        [{"id": "eff:Unbroken Spirit Parasol", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"double_block": True, "no_evade": True}}]}],
    ),

    # === 107. luy ===
    "Citadel Wall Brace": _dao_eff(
        "luy",
        "When you take a hit, gain +15% damage dampening and +15 block rating for 4 s (once per 5 s).",
        [{"id": "eff:Citadel Wall Brace", "on": "was_hit", "limit": {"cooldown": 5.0},
          "do": [{"mod": {"dampen_taken": 15, "block": 15, "for": 4}}]}],
    ),
    "Rampart Thick Stone": _dao_eff(
        "luy",
        "+10% damage dampening.",
        [{"id": "eff:Rampart Thick Stone", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Rampart Footing": _dao_eff(
        "luy",
        "+8% status resistance.",
        [{"id": "eff:Rampart Footing", "on": "always", "do": [{"mod": {"status_resist": 8}}]}],
    ),
    "Triple Bastion Ward": _dao_eff(
        "luy",
        "At fight start and every 12 s, gain a 7% max-health shield for 6 s and 1 Earth buff stack.",
        [
            {"id": "eff:Triple Bastion Ward start", "on": "fight_start",
             "do": [{"shield": {"share": 0.07, "for": 6}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}}]},
            {"id": "eff:Triple Bastion Ward pulse", "on": "pulse", "limit": {"cooldown": 12.0},
             "do": [{"shield": {"share": 0.07, "for": 6}},
                    {"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}}]},
        ],
    ),
    "Outer Bailey": _dao_eff(
        "luy",
        "+10% ward efficiency.",
        [{"id": "eff:Outer Bailey", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Low Upkeep": _world_eff(
        "luy",
        "-10% formation upkeep.",
        "formation_upkeep",
    ),
    "Immovable Rampart": _dao_eff(
        "luy",
        "You are unmoved; every 2 s you build 1 Rampart stack (cap 6, +2% damage dampening and +3 block rating each).",
        [
            {"id": "eff:Immovable Rampart base", "on": "always", "do": [{"mod": {"unmoved": True}}]},
            {"id": "eff:Immovable Rampart gain", "on": "pulse", "limit": {"cooldown": 2.0},
             "do": [{"counter": {"id": "luy_rampart", "add": 1}}]},
            {"id": "eff:Immovable Rampart mod", "on": "always",
             "scale": {"read": "own.counter.luy_rampart", "per": 1, "cap": 6},
             "do": [{"mod": {"dampen_taken": 2, "block": 3}}]},
        ],
        counters=[{"id": "luy_rampart", "cap": 6, "growing": True}],
    ),
    "Hold the Rampart Gate": _dao_eff(
        "luy",
        "+10 block rating.",
        [{"id": "eff:Hold the Rampart Gate", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Rampart Iron Anchor": _dao_eff(
        "luy",
        "+10% timer resistance.",
        [{"id": "eff:Rampart Iron Anchor", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Fortify and Endure": _dao_eff(
        "luy",
        "While your shield holds, your health regeneration is increased by +35% and tick damage taken is reduced by 15%.",
        [{"id": "eff:Fortify and Endure", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"hregen_inc": 35, "tick_block": 15}}]}],
    ),
    "Citadel Well": _dao_eff(
        "luy",
        "+10% healing taken.",
        [{"id": "eff:Citadel Well", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Mending the Wall": _dao_eff(
        "luy",
        "+10% health regeneration.",
        [{"id": "eff:Mending the Wall", "on": "always", "do": [{"mod": {"hregen_inc": 10}}]}],
    ),
    "Battlement Counter-Volley": _dao_eff(
        "luy",
        "When you block an attack, return 25% of the blocked damage to the attacker and apply 1 Earth debuff stack (once per 1 s).",
        [{"id": "eff:Battlement Counter-Volley", "on": "blocked", "limit": {"cooldown": 1.0},
          "do": [{"return_damage": {"share": 0.25}},
                 {"stacks": {"side": "foe", "kind": "debuff", "el": "earth", "n": 1}}]}],
    ),
    "Arrow Shield": _dao_eff(
        "luy",
        "+8% all resistances.",
        [{"id": "eff:Arrow Shield", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Iron Portcullis": _dao_eff(
        "luy",
        "Once per fight, refuse down and heal 10% max health.",
        [{"id": "eff:Iron Portcullis", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.10}}]}],
    ),
    "Ten-Thousand-Fold Sky Rampart": _dao_eff(
        "luy",
        "A single hit can never deal more than 18% of your max health while you have an active shield.",
        [{"id": "eff:Ten-Thousand-Fold Sky Rampart", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"max_hit_hp_share": 0.18, "no_evade": True}}]}],
    ),
    "Unmoved as a Mountain": _dao_eff(
        "luy",
        "While you hold 6 Rampart stacks, you are immune to new status ailments.",
        [{"id": "eff:Unmoved as a Mountain", "on": "always",
          "if": [{"read": "own.counter.luy_rampart", "op": ">=", "value": 6}],
          "do": [{"mod": {"status_immune": True}}]}],
        counters=[{"id": "luy_rampart", "cap": 6, "growing": True}],
    ),
    "The Unfallen Citadel": _dao_eff(
        "luy",
        "Your shields never decay over time and gain a minimum floor equal to 4% of your max health.",
        [{"id": "eff:The Unfallen Citadel", "on": "always",
          "do": [{"mod": {"shield_no_wear": True, "shield_floor": 0.04}}]}],
    ),

    # === 108. quy_shell ===
    "Mystic Tortoise Carapace": _dao_eff(
        "quy_shell",
        "When your ward absorbs damage, gain +2% damage dampening (stacks up to 6 times) and reflect 18% of absorbed damage.",
        [
            {"id": "eff:Mystic Tortoise Carapace abs", "on": "ward_absorbed", "limit": {"cooldown": 1.0},
             "do": [{"counter": {"id": "quy_shell_carapace", "add": 1}},
                    {"return_damage": {"share": 0.18}}]},
            {"id": "eff:Mystic Tortoise Carapace mod", "on": "always",
             "scale": {"read": "own.counter.quy_shell_carapace", "per": 1, "cap": 6},
             "do": [{"mod": {"dampen_taken": 2}}]},
        ],
        counters=[{"id": "quy_shell_carapace", "cap": 6, "growing": True}],
    ),
    "Hard Scute": _dao_eff(
        "quy_shell",
        "+10% ward efficiency.",
        [{"id": "eff:Hard Scute", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Sealed Carapace": _dao_eff(
        "quy_shell",
        "+10% damage dampening.",
        [{"id": "eff:Sealed Carapace", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Spined Tortoise Return": _dao_eff(
        "quy_shell",
        "Whenever you are hit while shielded, deal 30% return damage and inflict 1 Bleed stack on the attacker (once per 1 s).",
        [{"id": "eff:Spined Tortoise Return", "on": "was_hit",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "limit": {"cooldown": 1.0},
          "do": [{"return_damage": {"share": 0.30}},
                 {"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 4}}]}],
    ),
    "Sharp Scute": _dao_eff(
        "quy_shell",
        "+8 block rating.",
        [{"id": "eff:Sharp Scute", "on": "always", "do": [{"mod": {"block": 8}}]}],
    ),
    "Thick Ridge": _dao_eff(
        "quy_shell",
        "+8% all resistances.",
        [{"id": "eff:Thick Ridge", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Tortoise Breath Recovery": _dao_eff(
        "quy_shell",
        "Every 4 s, heal 3% of your max health and gain 1 Water buff stack.",
        [{"id": "eff:Tortoise Breath Recovery", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"heal": {"share": 0.03}},
                 {"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]}],
    ),
    "Tortoise Long Breath": _dao_eff(
        "quy_shell",
        "+12% health regeneration.",
        [{"id": "eff:Tortoise Long Breath", "on": "always", "do": [{"mod": {"hregen_inc": 12}}]}],
    ),
    "Quiet Breathing": _world_eff(
        "quy_shell",
        "+3% cultivation speed in seclusion.",
        "seclusion",
    ),
    "Ageless Tortoise Marrow": _dao_eff(
        "quy_shell",
        "When you drop below 35% health, gain a 10% max-health shield for 5 s (once per 15 s).",
        [{"id": "eff:Ageless Tortoise Marrow", "on": "was_hit",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.35}],
          "limit": {"cooldown": 15.0},
          "do": [{"shield": {"share": 0.10, "for": 5}}]}],
    ),
    "Vital Span": _world_eff(
        "quy_shell",
        "+10% lifespan.",
        "lifespan",
    ),
    "Ancient Resistance": _world_eff(
        "quy_shell",
        "+12% pill poison resistance.",
        "alchemy",
    ),
    "Glacial Riverbed Stillness": _dao_eff(
        "quy_shell",
        "Incoming tick damage is reduced by 20% and all resistances are +10%.",
        [{"id": "eff:Glacial Riverbed Stillness", "on": "always",
          "do": [{"mod": {"tick_block": 20, "resist": 10}}]}],
    ),
    "Sediment Calm": _dao_eff(
        "quy_shell",
        "+10% healing.",
        [{"id": "eff:Sediment Calm", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Unrushed": _dao_eff(
        "quy_shell",
        "Your buffs last +10% longer.",
        [{"id": "eff:Unrushed", "on": "always", "do": [{"mod": {"stack_dur": 10}}]}],
    ),
    "Eight-Trigram Tortoise Carapace": _dao_eff(
        "quy_shell",
        "While shielded, you take 18% less damage from all hits and reflect 35% of absorbed damage.",
        [
            {"id": "eff:Eight-Trigram Tortoise Carapace damp", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
             "do": [{"mod": {"dampen_taken": 18}}]},
            {"id": "eff:Eight-Trigram Tortoise Carapace refl", "on": "ward_absorbed", "limit": {"cooldown": 1.0},
             "do": [{"return_damage": {"share": 0.35}}]},
        ],
    ),
    "Millennium Tortoise Breath": _dao_eff(
        "quy_shell",
        "Every 4 s, cleanse 1 debuff and gain a 4% max-health shield for 4 s.",
        [{"id": "eff:Millennium Tortoise Breath", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}},
                 {"shield": {"share": 0.04, "for": 4}}]}],
    ),
    "Undying Mystic Tortoise": _dao_eff(
        "quy_shell",
        "Once per fight, refuse down and immediately restore 25% max health plus a 15% max-health shield for 5 s.",
        [{"id": "eff:Undying Mystic Tortoise", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_share": 0.25}},
                 {"shield": {"share": 0.15, "for": 5}}]}],
    ),

    # === 109. ho_phach ===
    "Golden Resin Ward": _dao_eff(
        "ho_phach",
        "Your cast wards last +25% longer and grant +10% damage dampening while active.",
        [
            {"id": "eff:Golden Resin Ward dur", "on": "always",
             "do": [{"mod": {"cast_ward_dur": 25}}]},
            {"id": "eff:Golden Resin Ward damp", "on": "always",
             "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
             "do": [{"mod": {"dampen_taken": 10}}]},
        ],
    ),
    "Pliable Resin": _dao_eff(
        "ho_phach",
        "+12% cast ward duration.",
        [{"id": "eff:Pliable Resin", "on": "always", "do": [{"mod": {"cast_ward_dur": 12}}]}],
    ),
    "Amber Seal": _dao_eff(
        "ho_phach",
        "+8% ward efficiency.",
        [{"id": "eff:Amber Seal", "on": "always", "do": [{"mod": {"ward_pct": 8}}]}],
    ),
    "Amber-Preserved Qi": _dao_eff(
        "ho_phach",
        "Whenever you gain a buff stack, gain +10% cleanse resistance and +15% buff duration.",
        [{"id": "eff:Amber-Preserved Qi", "on": "always",
          "do": [{"mod": {"cleanse_resist": 10, "stack_dur": 15}}]}],
    ),
    "Unfading": _dao_eff(
        "ho_phach",
        "+12% buff stack duration.",
        [{"id": "eff:Unfading", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Enduring": _dao_eff(
        "ho_phach",
        "+10% timer resistance.",
        [{"id": "eff:Enduring", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Amber Stasis": _dao_eff(
        "ho_phach",
        "When your shield is broken, dampen incoming damage by 25% for 2 s (once per 10 s).",
        [{"id": "eff:Amber Stasis", "on": "shield_broken", "limit": {"cooldown": 10.0},
          "do": [{"mod": {"dampen_taken": 25, "for": 2}}]}],
    ),
    "Brief Pause": _dao_eff(
        "ho_phach",
        "When hit, gain +8% damage dampening for 2 s.",
        [{"id": "eff:Brief Pause", "on": "was_hit",
          "do": [{"mod": {"dampen_taken": 8, "for": 2}}]}],
    ),
    "Sealed Amber": _dao_eff(
        "ho_phach",
        "+8% all resistances.",
        [{"id": "eff:Sealed Amber", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Amber Marrow Renewal": _dao_eff(
        "ho_phach",
        "While you hold an active shield, gain +32% health regeneration.",
        [{"id": "eff:Amber Marrow Renewal", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"hregen_inc": 32}}]}],
    ),
    "Warm Drop": _dao_eff(
        "ho_phach",
        "+10% health regeneration.",
        [{"id": "eff:Warm Drop", "on": "always", "do": [{"mod": {"hregen_inc": 10}}]}],
    ),
    "Herb Preservation": _world_eff(
        "ho_phach",
        "+10% pill effect.",
        "alchemy",
    ),
    "Ten-Thousand-Year Amber Core": _dao_eff(
        "ho_phach",
        "Every 6 s, gain 1 Earth buff stack and a 4% max-health shield for 4 s.",
        [{"id": "eff:Ten-Thousand-Year Amber Core", "on": "pulse", "limit": {"cooldown": 6.0},
          "do": [{"stacks": {"side": "own", "kind": "buff", "el": "earth", "n": 1}},
                 {"shield": {"share": 0.04, "for": 4}}]}],
    ),
    "Soft Amber Glow": _dao_eff(
        "ho_phach",
        "+8% all resistances.",
        [{"id": "eff:Soft Amber Glow", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Lock Essence": _world_eff(
        "ho_phach",
        "+8% lifespan.",
        "lifespan",
    ),
    "Eternal Amber Preservation": _dao_eff(
        "ho_phach",
        "Your buff stacks resist enemy stripping (+50% cleanse resistance) and last +50% longer.",
        [{"id": "eff:Eternal Amber Preservation", "on": "always",
          "do": [{"mod": {"cleanse_resist": 50, "stack_dur": 50}}]}],
    ),
    "Time-Sealed Amber": _dao_eff(
        "ho_phach",
        "Every 12 s, gain an 8% max-health shield and 30% damage dampening for 2.5 s.",
        [{"id": "eff:Time-Sealed Amber", "on": "pulse", "limit": {"cooldown": 12.0},
          "do": [{"shield": {"share": 0.08, "for": 2.5}},
                 {"mod": {"dampen_taken": 30, "for": 2.5}}]}],
    ),
    "Indestructible Golden Amber Body": _dao_eff(
        "ho_phach",
        "While shielded, incoming damage is dampened by 20%.",
        [{"id": "eff:Indestructible Golden Amber Body", "on": "always",
          "if": [{"read": "own.body_shield_share", "op": "==", "value": 1}],
          "do": [{"mod": {"dampen_taken": 20}}]}],
    ),

    # === 110. luu_ly ===
    "Glazed Crystal Armor": _dao_eff(
        "luu_ly",
        "Your body shield stops soul damage; when hit, gain a 3% max-health shield (once per 4 s).",
        [
            {"id": "eff:Glazed Crystal Armor soul", "on": "always",
             "do": [{"mod": {"body_stops_soul": True}}]},
            {"id": "eff:Glazed Crystal Armor shd", "on": "was_hit", "limit": {"cooldown": 4.0},
             "do": [{"shield": {"share": 0.03, "for": 3}}]},
        ],
    ),
    "Polished Facet": _dao_eff(
        "luu_ly",
        "+10% damage dampening.",
        [{"id": "eff:Polished Facet", "on": "always", "do": [{"mod": {"dampen_taken": 10}}]}],
    ),
    "Thick Glaze": _dao_eff(
        "luu_ly",
        "+10% ward efficiency.",
        [{"id": "eff:Thick Glaze", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Crystal Purification": _dao_eff(
        "luu_ly",
        "Every 5 s, cleanse 1 debuff from yourself; each cleanse heals you for 2.5% of max health.",
        [
            {"id": "eff:Crystal Purification pulse", "on": "pulse", "limit": {"cooldown": 5.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
            {"id": "eff:Crystal Purification heal", "on": "cleansed",
             "do": [{"heal": {"share": 0.025}}]},
        ],
    ),
    "Crystal Clear": _dao_eff(
        "luu_ly",
        "+10% status resistance.",
        [{"id": "eff:Crystal Clear", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Crystal Dust Wash": _dao_eff(
        "luu_ly",
        "+10% healing.",
        [{"id": "eff:Crystal Dust Wash", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Prismatic Refraction": _dao_eff(
        "luu_ly",
        "Whenever a status is applied to you, apply Blinded for 2 s to the attacker (once per 3 s).",
        [{"id": "eff:Prismatic Refraction", "on": "status_applied", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "blinded", "stacks": 1, "dur": 2}}]}],
    ),
    "Bright Bevel": _dao_eff(
        "luu_ly",
        "+10% all resistances.",
        [{"id": "eff:Bright Bevel", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Dazzling Glaze": _dao_eff(
        "luu_ly",
        "+10% ward efficiency.",
        [{"id": "eff:Dazzling Glaze", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Crystal Soul-Ward": _dao_eff(
        "luu_ly",
        "When you take soul damage, reduce it by 20% and reflect 20% of the soul damage back to the attacker.",
        [{"id": "eff:Crystal Soul-Ward", "on": "always",
          "do": [{"mod": {"soul_res": 20, "soul_reflect": 20}}]}],
    ),
    "Crystal Steady Soul": _dao_eff(
        "luu_ly",
        "+10% soul resistance.",
        [{"id": "eff:Crystal Steady Soul", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Crystal Untainted Mind": _world_eff(
        "luu_ly",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Kiln-Tempered Radiance": _dao_eff(
        "luu_ly",
        "Every time you cleanse a debuff, gain +12% all resistances and +12% soul resistance for 5 s.",
        [{"id": "eff:Kiln-Tempered Radiance", "on": "cleansed",
          "do": [{"mod": {"resist": 12, "soul_res": 12, "for": 5}}]}],
    ),
    "Flawless Glaze": _dao_eff(
        "luu_ly",
        "+8% damage dampening.",
        [{"id": "eff:Flawless Glaze", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Tempered Spirit": _world_eff(
        "luu_ly",
        "Heart demon gain after fights is reduced by 15%.",
        "tam_ma",
    ),
    "Spotless Glazed Crystal Body": _dao_eff(
        "luu_ly",
        "While above 50% health, incoming tick damage is blocked by 50% and Crystal Purification triggers every 3 s.",
        [
            {"id": "eff:Spotless Glazed Crystal Body tick", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"tick_block": 50}}]},
            {"id": "eff:Spotless Glazed Crystal Body cln", "on": "pulse", "limit": {"cooldown": 3.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),
    "Untainted Crystal Soul-Body": _dao_eff(
        "luu_ly",
        "Gain +40% soul resistance and reflect 35% of curse applications back onto the attacker.",
        [{"id": "eff:Untainted Crystal Soul-Body", "on": "always",
          "do": [{"mod": {"soul_res": 40, "curse_reflect": 35}}]}],
    ),
    "Nine-Color Crystal Dome": _dao_eff(
        "luu_ly",
        "When your ward absorbs damage, gain 1 Water buff stack (once per 2 s) and cleanse 1 debuff (once per 6 s).",
        [
            {"id": "eff:Nine-Color Crystal Dome buf", "on": "ward_absorbed", "limit": {"cooldown": 2.0},
             "do": [{"stacks": {"side": "own", "kind": "buff", "el": "water", "n": 1}}]},
            {"id": "eff:Nine-Color Crystal Dome cln", "on": "ward_absorbed", "limit": {"cooldown": 6.0},
             "do": [{"cleanse": {"target": "own", "kind": "debuff", "n": 1}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "cham_needle": {
        "name": "Châm Đạo",
        "title": "Linh Châm Xuyên Huyệt",
        "gloss": "Đạo của Linh Châm",
        "summary": "Đánh siêu nhanh từng mũi châm nhỏ, tích tầng điểm huyệt xuyên giáp và châm chỉ dẫn khí.",
    },
    "cau_sickle": {
        "name": "Câu Đạo",
        "title": "Ngân Câu Đoạt Khí",
        "gloss": "Đạo của Lưỡi Câu",
        "summary": "Móc đoạt thế địch, tước bỏ tầng tăng cường, kéo kẻ né tránh vào tầm chém.",
    },
    "quyen": {
        "name": "Quyền Đạo",
        "title": "Thiết Quyền Chấn Nhạc",
        "gloss": "Đạo của Thiết Quyền",
        "summary": "Liên hoàn quyền cước tích thế theo từng đòn trúng, chấn kình phá hộ thuẫn và thế đứng bất động.",
    },
    "tan_parasol": {
        "name": "Tán Đạo",
        "title": "Linh Tán Khai Hợp",
        "gloss": "Đạo của Linh Tán",
        "summary": "Xoay tán đỡ gạt, luân phiên thế Khai Tán hộ thân và Hợp Tán công sát.",
    },
    "luy": {
        "name": "Lũy Đạo",
        "title": "Thiên Lũy Bất Di",
        "gloss": "Đạo của Thành Lũy",
        "summary": "Trùng lũy hộ thành nhiều lớp, cứng cáp hơn sau khi chịu đòn nặng, thế đứng bất di bất dịch.",
    },
    "quy_shell": {
        "name": "Quy Đạo",
        "title": "Huyền Quy Trường Thọ",
        "gloss": "Đạo của Huyền Quy",
        "summary": "Sức bền trường thọ trầm tĩnh, phản thương khi có hộ thuẫn và hồi phục bền bỉ.",
    },
    "ho_phach": {
        "name": "Hổ Phách Đạo",
        "title": "Hổ Phách Phong Tồn",
        "gloss": "Đạo của Hổ Phách",
        "summary": "Bọc nhựa phong tồn tầng tăng cường và thời hạn hộ tráo, ngưng trệ bảo hộ và dưỡng mạch.",
    },
    "luu_ly": {
        "name": "Lưu Ly Đạo",
        "title": "Lưu Ly Tịnh Thân",
        "gloss": "Đạo của Lưu Ly",
        "summary": "Giáp lưu ly trong suốt chiết quang, thanh tẩy bất lợi và kháng thần hồn, nguyền rủa.",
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
    # cham_needle
    "Rapid Needle Flurry": {"name": "Liên Châm Tốc Ảnh", "summary": "Mỗi 4 đòn trúng tăng 8% tốc độ đánh thường trong 4 giây (tối đa 3 tầng)."},
    "Fine Tip": {"name": "Mũi Kim Nhỏ", "summary": "Tăng 10% tốc độ đánh thường khi linh lực trên 60%."},
    "Silent Needle": {"name": "Châm Không Thanh", "summary": "Tăng 12% độ chính xác."},
    "Seven-Point Meridian Needle": {"name": "Kinh Lạc Thất Châm", "summary": "Mỗi đòn trúng tích 1 tầng Điểm Huyệt (tối đa 7); đủ 7 tầng sẽ tiêu hao để phong bế kinh mạch 2 giây và gây thêm 25% sát thương."},
    "Pin the Point": {"name": "Định Huyệt", "summary": "Đòn đánh gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Meridian Gap": {"name": "Khe Hở Kinh Mạch", "summary": "Tăng 8% xuyên thủng."},
    "Cloud-Piercing Needle": {"name": "Xuyên Vân Phá Tráo", "summary": "Đòn đánh bỏ qua thêm 18% hộ thuẫn và tăng 12% xuyên giáp."},
    "Needle Seam": {"name": "Đâm Khe", "summary": "Bạo kích gây 1 tầng Phá Giáp trong 4 giây (tối đa mỗi 1 giây)."},
    "Slip the Plate": {"name": "Lách Giáp", "summary": "Tăng 10% xuyên giáp."},
    "Linked Needle Thread": {"name": "Kim Tuyến Liên Hoàn", "summary": "Khi thi triển pháp quyết, bắn thêm một mũi châm phụ nếu đã đánh trúng ít nhất 3 đòn trước đó."},
    "Gossamer Line": {"name": "Dây Tơ Mỏng", "summary": "Tăng 8% tốc độ thi triển."},
    "Embroidered Intent": {"name": "Thêu Ý", "summary": "Khi thu hái dược liệu, tăng 10% tốc độ sinh trưởng linh thảo."},
    "Needle Rain": {"name": "Vũ Châm Tán Ảnh", "summary": "Khi né tránh thành công, phóng ngay một mũi châm phản kích (tối đa mỗi 1 giây)."},
    "Side-Step": {"name": "Nghiêng Mình", "summary": "Tăng 5% né tránh."},
    "Light Wrist": {"name": "Nhẹ Tay", "summary": "Bạo kích hồi phục 1,5% linh lực tối đa (tối đa mỗi 1 giây)."},
    "Ten Thousand Needles Return": {"name": "Vạn Châm Quy Tông", "summary": "Gây thêm 20% sát thương lên mục tiêu đang bị phong bế kinh mạch."},
    "One Needle Breaks Ten Thousand Wards": {"name": "Nhất Châm Phá Vạn Pháp", "summary": "Đòn đánh bỏ qua đỡ gạt và bỏ qua thêm 35% hộ thuẫn."},
    "Heavenly Thread Without Shadow": {"name": "Thiên Tơ Vô Ảnh", "summary": "Đòn đánh có 25% xác suất kích hoạt thêm một mũi châm phụ (tối đa mỗi 0,6 giây)."},
    # cau_sickle
    "Hook-and-Snare": {"name": "Câu Hoàn Khóa Bộ", "summary": "Đòn đánh gây trạng thái Mắc Câu trong 3 giây (tối đa mỗi 4 giây), ngăn thoát thân và làm địch lộ sơ hở."},
    "Catch the Seam": {"name": "Gài Mũi", "summary": "Tăng 10% độ chính xác."},
    "Quick Tug": {"name": "Giật Nhẹ", "summary": "Khi bị né tránh, tăng 15% độ chính xác trong 3 giây."},
    "Silver Hook Disarm": {"name": "Ngân Câu Đoạt Thế", "summary": "Khi đỡ gạt thành công, tước 1 tầng tăng cường của địch và gây 1 tầng Phá Giáp trong 4 giây (tối đa mỗi 1,5 giây)."},
    "Parry Hook": {"name": "Gạt Lưỡi", "summary": "Tăng 8 điểm đỡ gạt."},
    "Tear the Aura": {"name": "Xé Hộ Khí", "summary": "Bạo kích tước 1 tầng tăng cường của địch (tối đa mỗi 2 giây)."},
    "Shadow-Dragging Hook": {"name": "Truy Ảnh Câu Hồn", "summary": "Gây 1 tầng Trói Chân trong 3 giây và gây thêm 15% sát thương lên mục tiêu đang Mắc Câu."},
    "Trip Step": {"name": "Cản Bước", "summary": "Tăng 10% độ chính xác trước kẻ hay né tránh."},
    "Track the Trail": {"name": "Đuổi Dấu", "summary": "Tăng 8% thu hoạch khi săn bắt ngoài hoang dã."},
    "Crescent Sickle Rend": {"name": "Nguyệt Liêm Xé Mạch", "summary": "Bạo kích gây 2 tầng Xuất Huyết trong 4 giây; đánh mục tiêu đang xuất huyết tăng thêm 6% sát thương bạo kích mỗi tầng (tối đa 30%)."},
    "Deep Cut": {"name": "Rạch Sâu", "summary": "Tăng 4% tỷ lệ bạo kích."},
    "Sickle Thin Blood": {"name": "Máu Khó Đông", "summary": "Tăng 10% thời gian duy trì trạng thái bất lợi."},
    "Backhand Hook Riposte": {"name": "Hồi Câu Phản Trảm", "summary": "Mỗi khi đỡ gạt thành công, tung ngay một nhát câu phản kích (tối đa mỗi 1,2 giây)."},
    "Quick Recovery": {"name": "Thu Thế Nhanh", "summary": "Tăng 5% né tránh."},
    "Chain the Swing": {"name": "Nối Nhịp", "summary": "Sau khi đỡ gạt, pháp quyết thi triển nhanh hơn 6% trong 3 giây."},
    "All Weapons Bow to the Hook": {"name": "Vạn Khí Quy Câu", "summary": "Mỗi lần đỡ gạt tăng 10% sát thương (tối đa 4 tầng) và hồi 2% sinh lực tối đa (tối đa mỗi 2 giây)."},
    "Heaven-and-Earth Snaring Hook": {"name": "Thiên La Địa Câu", "summary": "Tăng 25% độ chính xác và không thể bị né tránh khi mục tiêu đang Mắc Câu."},
    "Blood-Moon Chain Sickle": {"name": "Huyết Nguyệt Liên Câu", "summary": "Mỗi nhịp xuất huyết gây ra kích hoạt một nhát liềm quét phụ (tối đa mỗi 1 giây)."},
    # quyen
    "Stone-Crushing Fist": {"name": "Thiết Quyền Toái Thạch", "summary": "Đòn đánh gây thêm 15% sát thương và tích 1 tầng Xói Mòn trong 4 giây (tối đa mỗi 1 giây)."},
    "Straight Jab": {"name": "Đấm Thẳng", "summary": "Tăng 10% hệ số đánh thường."},
    "Iron Skin": {"name": "Da Dày Thịt Chắc", "summary": "Giảm 8% sát thương gánh chịu."},
    "Stacking Fist Momentum": {"name": "Bá Quyền Điệp Thế", "summary": "Mỗi đòn trúng tích 1 tầng Quyền Thế (tối đa 10), tăng 3% sát thương mỗi tầng; bị né tránh sẽ mất thế."},
    "Combo Rhythm": {"name": "Nhịp Quyền", "summary": "Tăng 8% tốc độ đánh thường."},
    "Opening Jab": {"name": "Khởi Quyền", "summary": "Khởi đầu trận với 3 tầng Quyền Thế."},
    "Mountain-Shaking Tremor": {"name": "Chấn Sơn Kình", "summary": "Mỗi đòn trúng thứ 5 kích hoạt một đòn chấn kình phụ và gây trạng thái Áp Chế trong 2 giây."},
    "Aftershock": {"name": "Dư Chấn", "summary": "Tăng 15% sát thương bạo kích."},
    "Resonant Knuckle": {"name": "Đập Vang", "summary": "Tăng 8% xuyên giáp."},
    "Unmoved Vajra Stance": {"name": "Bất Động Kim Cương Thế", "summary": "Không thể bị đẩy lùi; khi có từ 5 tầng Quyền Thế trở lên, giảm 12% sát thương nhận vào."},
    "Low Center": {"name": "Hạ Trọng Tâm", "summary": "Tăng 8 điểm đỡ gạt."},
    "Daily Forms": {"name": "Tập Quyền Hằng Ngày", "summary": "Tăng 4% tốc độ tu luyện."},
    "Bloodied Knuckle Surge": {"name": "Huyết Quyền Phản Chấn", "summary": "Khi chịu đòn dưới 50% sinh lực, nhận 2 tầng Quyền Thế và tăng 15% sát thương trong 4 giây (tối đa mỗi 3 giây)."},
    "Brace": {"name": "Gồng Mình", "summary": "Khi chịu đòn, tăng 5 điểm đỡ gạt trong 3 giây."},
    "Iron-Fist Will": {"name": "Ý Chí Sắt", "summary": "Giảm 8% sát thương nhận vào khi sinh lực dưới 40%."},
    "Unbroken Ten-Fist Chain": {"name": "Thập Liên Bất Đoạn", "summary": "Khi đạt 10 tầng Quyền Thế, mọi đòn đánh chắc chắn bạo kích."},
    "One Fist Splits the Mountain": {"name": "Nhất Quyền Khai Sơn", "summary": "Đòn đánh bỏ qua đỡ gạt và kích hoạt chấn kình phụ mỗi 3 giây."},
    "Indestructible Iron Fist": {"name": "Cương Quyền Bất Hoại", "summary": "Khi trên 40% sinh lực, đỡ gạt đòn đánh ban cho 1 tầng Thổ và tung đòn phản kích (tối đa mỗi 1 giây)."},
    # tan_parasol
    "Open Canopy Bastion": {"name": "Tán Khai Hộ Chủ", "summary": "Ở thế Khai Tán, tăng 20 điểm đỡ gạt và 15% hiệu quả hộ tráo; đỡ gạt hồi 1,5% linh lực tối đa."},
    "Steel Ribs": {"name": "Nan Tán Cứng", "summary": "Tăng 8 điểm đỡ gạt."},
    "Rain Shield": {"name": "Che Mưa Gió", "summary": "Tăng 10% mọi kháng tính khi đang có hộ thuẫn."},
    "Closed Parasol Thrust": {"name": "Tán Hợp Phá Phong", "summary": "Ở thế Hợp Tán, gây thêm 18% sát thương và tăng 8% tỷ lệ bạo kích."},
    "Iron Ferrule": {"name": "Đầu Tán Sắc", "summary": "Tăng 8% sát thương."},
    "Wrist Flick": {"name": "Xoay Cổ Tay", "summary": "Tăng 6% tốc độ thi triển."},
    "Alternating Parasol Stance": {"name": "Khai Hợp Vô Thường", "summary": "Mỗi lần thi triển pháp quyết sẽ đảo thế Khai/Hợp, nhận hộ thuẫn bằng 5% sinh lực tối đa và tăng 12% tốc độ thi triển trong 3 giây."},
    "Quick Pivot": {"name": "Chuyển Thế Nhanh", "summary": "Tăng 5% né tránh."},
    "Gather the Gust": {"name": "Thu Gió", "summary": "Thi triển pháp quyết ban cho 1 tầng Phong (tối đa mỗi 3 giây)."},
    "Whirling Canopy Deflection": {"name": "Tán Toàn Phản Phong", "summary": "Khi đỡ gạt hoặc né tránh, quét tán phản kích và gây 1 tầng suy yếu Phong lên địch (tối đa mỗi 1 giây)."},
    "Bladed Rim": {"name": "Mép Tán Sắc", "summary": "Bạo kích gây 1 tầng Xuất Huyết trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Walk in the Rain": {"name": "Dạo Dưới Mưa", "summary": "Tăng 6% tốc độ di chuyển."},
    "Blossom Canopy Calm": {"name": "Hoa Tán Tịch Vũ", "summary": "Mỗi 2 lần thi triển pháp quyết, thanh tẩy 1 trạng thái bất lợi và hồi 2,5% sinh lực tối đa."},
    "Tough Silk": {"name": "Lụa Bền", "summary": "Giảm 8% sát thương nhận vào."},
    "Calm Beneath the Canopy": {"name": "Tâm Tĩnh Dưới Tán", "summary": "Tăng 8% mọi kháng tính."},
    "Effortless Open and Shut": {"name": "Khai Hợp Tự Tại", "summary": "Trong 3 giây sau khi thi triển pháp quyết, tăng 15% sát thương và 15 điểm đỡ gạt."},
    "Ten-Thousand-Shadow Spinning Parasol": {"name": "Thiên Toàn Vạn Ảnh Tán", "summary": "Khi đỡ gạt hoặc né tránh, gây trạng thái Mù Lòa trong 3 giây (tối đa mỗi 2 giây)."},
    "Unbroken Spirit Parasol": {"name": "Bất Phá Linh Tán", "summary": "Khi đang có hộ thuẫn, xác suất đỡ gạt được tính hai lần."},
    # luy
    "Citadel Wall Brace": {"name": "Trọng Lũy Chịu Đòn", "summary": "Khi chịu đòn, giảm 15% sát thương nhận vào và tăng 15 điểm đỡ gạt trong 4 giây (tối đa mỗi 5 giây)."},
    "Rampart Thick Stone": {"name": "Đá Dày", "summary": "Giảm 10% sát thương nhận vào."},
    "Rampart Footing": {"name": "Chân Tường Vững", "summary": "Tăng 8% kháng trạng thái."},
    "Triple Bastion Ward": {"name": "Tam Trùng Hộ Thành", "summary": "Đầu trận và mỗi 12 giây, nhận hộ thuẫn bằng 7% sinh lực tối đa trong 6 giây cùng 1 tầng Thổ."},
    "Outer Bailey": {"name": "Tường Ngoài", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Low Upkeep": {"name": "Hao Tổn Giảm", "summary": "Giảm 10% tiêu hao duy trì trận pháp."},
    "Immovable Rampart": {"name": "Bàn Thạch Bất Di", "summary": "Không thể bị đẩy lùi; mỗi 2 giây tích 1 tầng Thành Lũy (tối đa 6), mỗi tầng giảm 2% sát thương và tăng 3 điểm đỡ gạt."},
    "Hold the Rampart Gate": {"name": "Giữ Cổng", "summary": "Tăng 10 điểm đỡ gạt."},
    "Rampart Iron Anchor": {"name": "Kháng Khống Chế", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Fortify and Endure": {"name": "Kiên Bích Thanh Dã", "summary": "Khi còn hộ thuẫn, tăng 35% hồi phục sinh lực và giảm 15% sát thương theo nhịp."},
    "Citadel Well": {"name": "Giếng Trong Thành", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Mending the Wall": {"name": "Sửa Thành", "summary": "Tăng 10% hồi phục sinh lực."},
    "Battlement Counter-Volley": {"name": "Thành Đầu Phản Tiễn", "summary": "Khi đỡ gạt thành công, phản lại 25% sát thương và gây 1 tầng suy yếu Thổ (tối đa mỗi 1 giây)."},
    "Arrow Shield": {"name": "Tường Chắn Tên", "summary": "Tăng 8% mọi kháng tính."},
    "Iron Portcullis": {"name": "Cổng Sắt", "summary": "Mỗi trận một lần, từ chối gục ngã và hồi 10% sinh lực tối đa."},
    "Ten-Thousand-Fold Sky Rampart": {"name": "Vạn Trùng Thiên Lũy", "summary": "Khi đang có hộ thuẫn, một đòn đánh không thể gây quá 18% sinh lực tối đa."},
    "Unmoved as a Mountain": {"name": "Bất Động Như Sơn", "summary": "Khi đủ 6 tầng Thành Lũy, miễn nhiễm với mọi trạng thái bất lợi mới."},
    "The Unfallen Citadel": {"name": "Thành Không Thất Thủ", "summary": "Hộ thuẫn không tự suy giảm theo thời gian và luôn giữ mức sàn tối thiểu 4% sinh lực tối đa."},
    # quy_shell
    "Mystic Tortoise Carapace": {"name": "Huyền Quy Thạch Giáp", "summary": "Khi hộ tráo hấp thụ sát thương, giảm thêm 2% sát thương (tối đa 6 tầng) và phản lại 18% sát thương hấp thụ."},
    "Hard Scute": {"name": "Vảy Cứng", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Sealed Carapace": {"name": "Mai Kín", "summary": "Giảm 10% sát thương nhận vào."},
    "Spined Tortoise Return": {"name": "Bàn Quy Phản Thích", "summary": "Khi bị đánh lúc đang có hộ thuẫn, phản lại 30% sát thương và gây 1 tầng Xuất Huyết (tối đa mỗi 1 giây)."},
    "Sharp Scute": {"name": "Gai Nhọn", "summary": "Tăng 8 điểm đỡ gạt."},
    "Thick Ridge": {"name": "Kháng Đòn", "summary": "Tăng 8% mọi kháng tính."},
    "Tortoise Breath Recovery": {"name": "Quy Tức Dưỡng Sinh", "summary": "Mỗi 4 giây, hồi 3% sinh lực tối đa và nhận 1 tầng Thủy."},
    "Tortoise Long Breath": {"name": "Hơi Dài", "summary": "Tăng 12% hồi phục sinh lực."},
    "Quiet Breathing": {"name": "Tĩnh Tâm Dưỡng Khí", "summary": "Tăng 3% tốc độ tu luyện khi bế quan."},
    "Ageless Tortoise Marrow": {"name": "Thọ Nguyên Bất Tận", "summary": "Khi sinh lực xuống dưới 35%, nhận hộ thuẫn bằng 10% sinh lực tối đa trong 5 giây (tối đa mỗi 15 giây)."},
    "Vital Span": {"name": "Thọ Khí", "summary": "Tăng 10% thọ nguyên."},
    "Ancient Resistance": {"name": "Kháng Độc Cổ", "summary": "Tăng 12% kháng đan độc."},
    "Glacial Riverbed Stillness": {"name": "Trầm Uyên Bất Động", "summary": "Giảm 20% sát thương theo nhịp nhận vào và tăng 10% mọi kháng tính."},
    "Sediment Calm": {"name": "Lắng Đọng", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Unrushed": {"name": "Chậm Rãi", "summary": "Các tầng tăng cường duy trì lâu hơn 10%."},
    "Eight-Trigram Tortoise Carapace": {"name": "Bát Quái Huyền Quy Giáp", "summary": "Khi có hộ thuẫn, giảm 18% sát thương nhận vào và phản lại 35% sát thương hấp thụ."},
    "Millennium Tortoise Breath": {"name": "Thiên Niên Quy Tức Công", "summary": "Mỗi 4 giây, thanh tẩy 1 trạng thái bất lợi và nhận hộ thuẫn 4% sinh lực tối đa."},
    "Undying Mystic Tortoise": {"name": "Bất Tử Huyền Quy", "summary": "Mỗi trận một lần, từ chối gục ngã, hồi 25% sinh lực tối đa và nhận hộ thuẫn 15% sinh lực tối đa trong 5 giây."},
    # ho_phach
    "Golden Resin Ward": {"name": "Nhựa Tùng Bọc Thân", "summary": "Hộ tráo thi triển duy trì lâu hơn 25% và giảm 10% sát thương nhận vào khi đang có hộ thuẫn."},
    "Pliable Resin": {"name": "Dẻo Nhựa", "summary": "Tăng 12% thời gian duy trì hộ tráo."},
    "Amber Seal": {"name": "Keo Vàng", "summary": "Tăng 8% hiệu quả hộ tráo."},
    "Amber-Preserved Qi": {"name": "Hổ Phách Tồn Khí", "summary": "Tăng 10% kháng tước tầng và tăng 15% thời gian duy trì tầng tăng cường."},
    "Unfading": {"name": "Không Phai", "summary": "Tăng 12% thời gian duy trì tầng tăng cường."},
    "Enduring": {"name": "Bền Vững", "summary": "Tăng 10% kháng khống chế thời gian."},
    "Amber Stasis": {"name": "Hổ Phách Ngưng Trệ", "summary": "Khi hộ thuẫn bị phá vỡ, giảm 25% sát thương nhận vào trong 2 giây (tối đa mỗi 10 giây)."},
    "Brief Pause": {"name": "Khựng Nhịp", "summary": "Khi chịu đòn, giảm 8% sát thương nhận vào trong 2 giây."},
    "Sealed Amber": {"name": "Bọc Kín", "summary": "Tăng 8% mọi kháng tính."},
    "Amber Marrow Renewal": {"name": "Nhựa Vàng Dưỡng Mạch", "summary": "Khi đang có hộ thuẫn, tăng 32% hồi phục sinh lực."},
    "Warm Drop": {"name": "Giọt Nhựa Ấm", "summary": "Tăng 10% hồi phục sinh lực."},
    "Herb Preservation": {"name": "Bảo Quản Dược Liệu", "summary": "Tăng 10% hiệu quả đan dược."},
    "Ten-Thousand-Year Amber Core": {"name": "Vạn Niên Hổ Phách Tâm", "summary": "Mỗi 6 giây, nhận 1 tầng Thổ và hộ thuẫn bằng 4% sinh lực tối đa trong 4 giây."},
    "Soft Amber Glow": {"name": "Ánh Vàng Dịu", "summary": "Tăng 8% mọi kháng tính."},
    "Lock Essence": {"name": "Giữ Tinh Túy", "summary": "Tăng 8% thọ nguyên."},
    "Eternal Amber Preservation": {"name": "Vĩnh Tồn Hổ Phách Cảnh", "summary": "Tăng 50% kháng tước tầng và tăng 50% thời gian duy trì tầng tăng cường."},
    "Time-Sealed Amber": {"name": "Thời Gian Phong Ấn", "summary": "Mỗi 12 giây, nhận hộ thuẫn 8% sinh lực tối đa và giảm 30% sát thương nhận vào trong 2,5 giây."},
    "Indestructible Golden Amber Body": {"name": "Kim Phách Bất Diệt Thân", "summary": "Khi đang có hộ thuẫn, giảm 20% sát thương nhận vào."},
    # luu_ly
    "Glazed Crystal Armor": {"name": "Lưu Ly Bảo Giáp", "summary": "Hộ thể chắn cả sát thương thần hồn; khi chịu đòn nhận hộ thuẫn 3% sinh lực tối đa (tối đa mỗi 4 giây)."},
    "Polished Facet": {"name": "Mặt Kính Sáng", "summary": "Giảm 10% sát thương nhận vào."},
    "Thick Glaze": {"name": "Lớp Men Dày", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Crystal Purification": {"name": "Lưu Ly Tịnh Hóa", "summary": "Mỗi 5 giây thanh tẩy 1 trạng thái bất lợi; mỗi lần thanh tẩy hồi 2,5% sinh lực tối đa."},
    "Crystal Clear": {"name": "Trong Veo", "summary": "Tăng 10% kháng trạng thái."},
    "Crystal Dust Wash": {"name": "Tẩy Trần", "summary": "Tăng 10% hiệu quả hồi phục."},
    "Prismatic Refraction": {"name": "Thất Sắc Chiết Quang", "summary": "Khi bị áp đặt trạng thái bất lợi, gây Mù Lòa lên kẻ địch trong 2 giây (tối đa mỗi 3 giây)."},
    "Bright Bevel": {"name": "Mặt Cắt Sáng", "summary": "Tăng 10% mọi kháng tính."},
    "Dazzling Glaze": {"name": "Chói Mắt", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Crystal Soul-Ward": {"name": "Lưu Ly Hộ Hồn Tráo", "summary": "Tăng 20% kháng thần hồn và phản lại 20% sát thương thần hồn."},
    "Crystal Steady Soul": {"name": "Định Hồn", "summary": "Tăng 10% kháng thần hồn."},
    "Crystal Untainted Mind": {"name": "Tâm Không Vẩn Đục", "summary": "Tăng 12% kháng tâm ma."},
    "Kiln-Tempered Radiance": {"name": "Bát Nhã Lưu Ly Quang", "summary": "Mỗi khi thanh tẩy trạng thái bất lợi, tăng 12% mọi kháng tính và 12% kháng thần hồn trong 5 giây."},
    "Flawless Glaze": {"name": "Không Tì Vết", "summary": "Giảm 8% sát thương nhận vào."},
    "Tempered Spirit": {"name": "Luyện Tâm", "summary": "Giảm 15% tâm ma tích tụ sau chiến đấu."},
    "Spotless Glazed Crystal Body": {"name": "Vô Cấu Lưu Ly Thân", "summary": "Khi sinh lực trên 50%, chặn 50% sát thương theo nhịp và thanh tẩy 1 trạng thái bất lợi mỗi 3 giây."},
    "Untainted Crystal Soul-Body": {"name": "Lưu Ly Kim Thân Bất Nhiễm", "summary": "Tăng 40% kháng thần hồn và phản lại 35% lời nguyền lên kẻ thi triển."},
    "Nine-Color Crystal Dome": {"name": "Cửu Sắc Lưu Ly Tráo", "summary": "Khi hộ tráo hấp thụ sát thương, nhận 1 tầng Thủy và thanh tẩy 1 trạng thái bất lợi."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
