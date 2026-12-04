#!/usr/bin/env python3
"""Wave 18a modular Dao Way definitions (8 Rules Ways, Docs 271-278).

Ways:
  271. sat_luc       — Sát Lục Đạo (Way of Slaughter) [rules]
  272. hinh_phat     — Hình Phạt Đạo (Way of Heavenly Punishment) [rules]
  273. phong_an      — Phong Ấn Đạo (Way of Absolute Sealing) [rules]
  274. thue_cost     — Chế Hành Đạo (Way of Restraint & Checks) [rules]
  275. tuyet_doi     — Tuyệt Đối Đạo (Way of Unconditional Decree) [rules]
  276. nghich_chuyen — Nghịch Chuyển Đạo (Way of Reversal) [rules]
  277. tuoc_doat     — Tước Đoạt Đạo (Way of Deprivation) [rules]
  278. bao_ho        — Bảo Hộ Đạo (Way of Sacred Sanctuary) [rules]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave18a import SILHOUETTES  # noqa: F401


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
    # 271. Sát Lục Đạo — Way of Slaughter (rules)
    # ------------------------------------------------------------------
    {
        "id": "sat_luc",
        "name": "Sát Lục Đạo",
        "title": "Sát Ý Thành Luật",
        "gloss": "Way of Slaughter",
        "summary": "Escalating crimson carnage fed by bleed ticks, wounded blows, and kill momentum.",
        "category": "rules",
        "accent": "#8B1A1A",
        "req": {},
        "silhouette": "sil_sat_luc",
        "road_name": "Huyết Sát Lộ",
        "road_spec": [("attack_pct", [], 2.0)],
        "start_name": "Ngộ Sát (First Glimpse of Slaughter)",
        "theme_stats": [
            "attack_pct", "crit_chance_pct", "crit_damage_pct", "pierce_pct",
            "basic_speed_pct", "accuracy_pct", "stack_effect_pct", "stack_duration_pct",
        ],
        "facets": [
            {
                "id": "huyet_nham", "name": "Huyết Nhẫn", "gloss": "Bloodied Edge",
                "small_name": "Sát Khí", "small": [("attack_pct", [], 1.5), ("pierce_pct", [], 1.0)],
                "notables": [
                    ("Phong Huyết (Blood-Whetted)", [("attack_pct", [], 2.5)]),
                    ("Liệt Nhục (Flesh-Rending)", [("pierce_pct", [], 2.5)]),
                    ("Hàn Quang Sát (Cold Killing Edge)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Đao Khai Sát (Blood-Edge Opening)", "Blood-Edge Opening", "major",
                             "Your hits apply 1 Bleed stack for 4 s (once per 1.2 s), and deal +10% damage against bleeding foes."),
                "minors": [
                    eff("Mũi Đao Thấm Máu (Blood-Stained Edge)", "Blood-Stained Edge", "minor", "+10% attack power."),
                    eff("Xé Vết Thương (Tear the Wound)", "Tear the Wound", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "tan_thuong", "name": "Tàn Thương", "gloss": "Wounded Prey",
                "small_name": "Thương Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Đuổi Dấu Máu (Scent of Blood)", [("crit_chance_pct", [], 2.0)]),
                    ("Chém Vào Chỗ Yếu (Strike the Vital)", [("crit_damage_pct", [], 3.0)]),
                    ("Áp Sát (Relentless Press)", [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thừa Thắng Truy Sát (Press the Wounded)", "Press the Wounded", "major",
                             "When you are wounded or the foe is below 50% health, gain +18% crit chance and +20% crit damage."),
                "minors": [
                    eff("Nhìn Thấu Sơ Hở (Slaughter-Edge Aim)", "Slaughter-Edge Aim", "minor", "+10% accuracy."),
                    eff("Săn Đuổi (Bloodhound)", "Bloodhound", "minor", "+12% crit damage."),
                ],
            },
            {
                "id": "huyet_trieu", "name": "Huyết Triều", "gloss": "Crimson Tide",
                "small_name": "Triều Khí", "small": [("stack_effect_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Máu Chảy Không Ngừng (Unceasing Flow)", [("stack_duration_pct", [], 2.5)]),
                    ("Huyết Độc Thấm Sâu (Deep Crimson)", [("stack_effect_pct", [], 2.5)]),
                    ("Bạo Huyết (Surging Vein)", [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Triều Cổ Động (Crimson Tide Surge)", "Crimson Tide Surge", "major",
                             "Each time your Bleed ticks on the foe, gain 1 Slaughter stack (cap 8); each stack grants +4% attack and +3% basic speed."),
                "minors": [
                    eff("Hút Máu Dưỡng Đao (Blood-Fed Blade)", "Blood-Fed Blade", "minor", "Your Bleed ticks heal you for 15% of tick damage dealt."),
                    eff("Khát Máu (Bloodthirst)", "Bloodthirst", "minor", "+8% basic speed."),
                ],
            },
            {
                "id": "sat_the", "name": "Sát Thế", "gloss": "Killing Momentum",
                "small_name": "Thế Khí", "small": [("basic_speed_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Nhất Kích Tất Sát (Decisive Blow)", [("attack_pct", [], 2.5)]),
                    ("Liên Hoàn Sát (Chain Carnage)", [("basic_speed_pct", [], 2.5)]),
                    ("Phá Khí (Shatter Spirit)", [("pierce_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Sát Thế Vô Hạn (Unstoppable Carnage)", "Unstoppable Carnage", "major",
                             "On kill or when the foe drops below 30% health, gain +20% damage and +15% basic speed for the rest of the fight (once per fight)."),
                "minors": [
                    eff("Trấn Áp Chiến Trường (Battlefield Dread)", "Battlefield Dread", "minor", "Your crits apply 1 Afraid stack for 3 s (once per 2 s)."),
                    eff("Tàn Sát (Ruthless Toll)", "Ruthless Toll", "minor", "+8% loot yield from defeated foes."),
                ],
            },
            {
                "id": "tu_tuyet", "name": "Tử Tuyệt", "gloss": "Death Sentence",
                "small_name": "Tuyệt Khí", "small": [("crit_damage_pct", [], 2.0), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Đoạt Mệnh (Claim the Life)", [("crit_damage_pct", [], 3.0)]),
                    ("Chí Tử (Lethal Precision)", [("crit_chance_pct", [], 2.0)]),
                    ("Vô Hồi (No Turning Back)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Tử Tuyệt Tuyên Cáo (Crimson Execution)", "Crimson Execution", "major",
                             "Crits against foes with 3+ Bleed stacks apply 1 Exposed stack for 3 s and trigger a free strike (c_trig 0.30, once per 2 s)."),
                "minors": [
                    eff("Tàn Nhẫn (Merciless)", "Merciless", "minor", "+15% crit damage."),
                    eff("Sát Tâm Bất Động (Cold Slaughter Mind)", "Cold Slaughter Mind", "minor", "+10% heart demon resistance."),
                ],
            },
        ],
        "capstones": [
            cap("huyet_trieu", "Huyết Hải Vô Biên (Boundless Sea of Slaughter)", "Boundless Sea of Slaughter", "keystone",
                "At 8 Slaughter stacks, your hits deal +25% more damage and leach 12% of damage dealt as health.",
                "Your healing from external pills and arts is reduced by 35%"),
            cap("sat_the", "Sát Lục Pháp Tắc (Law of Absolute Slaughter)", "Law of Absolute Slaughter", "keystone",
                "Each time you land a crit, apply 2 Bleed stacks and deal +15% damage on your next hit.",
                "Your block rating and evade are reduced by 15%"),
            cap("tu_tuyet", "Nhất Niệm Tru Tâm (One Thought Execution)", "One Thought Execution", "keystone",
                "Against foes below 35% health, your hits ignore block and deal +30% crit damage.",
                "Your ward shields have 25% less capacity"),
        ],
    },

    # ------------------------------------------------------------------
    # 272. Hình Phạt Đạo — Way of Heavenly Punishment (rules)
    # ------------------------------------------------------------------
    {
        "id": "hinh_phat",
        "name": "Hình Phạt Đạo",
        "title": "Thiên Luật Trừng Giới",
        "gloss": "Way of Heavenly Punishment",
        "summary": "Judicial backlash that punishes excessive foe healing, crits, and art surges.",
        "category": "rules",
        "accent": "#B8860B",
        "req": {},
        "silhouette": "sil_hinh_phat",
        "road_name": "Thiên Hình Lộ",
        "road_spec": [("defense_pct", [], 2.0)],
        "start_name": "Ngộ Hình (First Glimpse of Heavenly Punishment)",
        "theme_stats": [
            "defense_pct", "resist_pct", "attack_pct", "accuracy_pct",
            "dao_tam", "block_rating", "timer_resist_pct", "soul_res_pct",
        ],
        "facets": [
            {
                "id": "xet_xu", "name": "Xét Xử", "gloss": "Indictment",
                "small_name": "Hình Khí", "small": [("accuracy_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Lập Án (Write the Charge)", [("accuracy_pct", [], 2.5)]),
                    ("Công Chính (Impartial Edge)", [("attack_pct", [], 2.0)]),
                    ("Minh Sát (Clear Judgment)", [("dao_tam", [], 2.0)]),
                ],
                "major": eff("Thiên Luật Định Tội (Heavenly Indictment)", "Heavenly Indictment", "major",
                             "When the foe gains a buff or lands a crit, add 1 Guilt stack (cap 6); each stack grants you +5% attack and +4% defense."),
                "minors": [
                    eff("Mắt Trời Không Lọt (All-Seeing Law)", "All-Seeing Law", "minor", "+12% accuracy."),
                    eff("Chính Khí (Righteous Bearing)", "Righteous Bearing", "minor", "+8% defense."),
                ],
            },
            {
                "id": "phat_du", "name": "Phạt Dư", "gloss": "Punish Excess",
                "small_name": "Phạt Khí", "small": [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Cấm Vượt Mức (Forbid Excess)", [("resist_pct", [], 2.5)]),
                    ("Trọng Giới (Heavy Sanction)", [("defense_pct", [], 2.5)]),
                    ("Định Tội (Seal the Verdict)", [("accuracy_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Phạt Pháp Phản Chấn (Backlash of Excess)", "Backlash of Excess", "major",
                             "When the foe fires an art, return 18% of your attack as punishing backlash damage (once per 1.5 s) and apply 1 Pressed stack."),
                "minors": [
                    eff("Cắt Bớt Dư Thừa (Trim the Surplus)", "Trim the Surplus", "minor", "+10% all resistances."),
                    eff("Khắc Chế Tà Khí (Curb Excess)", "Curb Excess", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "cam_tri", "name": "Cấm Trị", "gloss": "Sanction Recovery",
                "small_name": "Cấm Khí", "small": [("attack_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Án Phạt Huyết Mạch (Sanction the Pulse)", [("attack_pct", [], 2.5)]),
                    ("Bất Dung Hồi Phục (Deny Recovery)", [("timer_resist_pct", [], 2.5)]),
                    ("Nghiêm Hình (Stern Decree)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Phạt Đoạt Hồi (Punish the Mending)", "Punish the Mending", "major",
                             "When the foe restores health, strike them for a free backlash hit (c_trig 0.35, once per 1.5 s) and inflict 1 Withering stack for 4 s."),
                "minors": [
                    eff("Trọng Tội Khó Tha (Unforgiven)", "Unforgiven", "minor", "Your hits apply 1 Sundered stack for 3 s (once per 2 s)."),
                    eff("Kháng Thời Hạn (Law Over Time)", "Law Over Time", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "trung_gioi", "name": "Trừng Giới", "gloss": "Retribution",
                "small_name": "Giới Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Đỡ Tội (Brace the Scale)", [("block_rating", [], 2.5)]),
                    ("Thân Như Thiết Luật (Iron-Law Body)", [("defense_pct", [], 2.5)]),
                    ("Phản Phạt (Retributive Guard)", [("block_rating", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thiết Luật Phản Phạt (Iron-Law Retribution)", "Iron-Law Retribution", "major",
                             "When you block an attack, return 25% of incoming damage and add 1 Guilt stack (once per 1 s)."),
                "minors": [
                    eff("Thuẫn Công Chính (Shield of Equity)", "Shield of Equity", "minor", "+10% block rating."),
                    eff("Tâm Bất Khuất (Unbending Will)", "Unbending Will", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "thien_uy", "name": "Thiên Uy", "gloss": "Heavenly Majesty",
                "small_name": "Uy Khí", "small": [("dao_tam", [], 2.0), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Đạo Tâm Như Sắt (Iron Dao Heart)", [("dao_tam", [], 2.5)]),
                    ("Uy Nghiêm Chấn Nhiếp (Awe-Inspiring Decree)", [("soul_res_pct", [], 2.5)]),
                    ("Thiên Phán (Heavenly Verdict)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Uy Giáng Phạt (Heavenly Verdict)", "Heavenly Verdict", "major",
                             "At 6 Guilt stacks, consume them to deal a free judgment strike (c_trig 0.55) and apply 1 Paralytic stack for 2 s."),
                "minors": [
                    eff("Uy Tín Tông Môn (Sect Authority)", "Sect Authority", "minor", "+10% mission income."),
                    eff("Hộ Hồn Chính Khí (Righteous Soul-Guard)", "Righteous Soul-Guard", "minor", "+10% soul resistance."),
                ],
            },
        ],
        "capstones": [
            cap("phat_du", "Thiên Hình Phản Chấn (Absolute Backlash Decree)", "Absolute Backlash Decree", "keystone",
                "Whenever the foe fires an art or lands a crit, immediately fire a free counter-hit (c_trig 0.40, once per 1.2 s).",
                "Your art speed is reduced by 15%"),
            cap("cam_tri", "Hình Luật Tuyệt Hồi (Sanction of Zero Recovery)", "Sanction of Zero Recovery", "keystone",
                "Foes with 2+ debuffs take +20% more damage from your judgment hits and cannot trigger healing surges freely.",
                "Your own healing effectiveness is reduced by 20%"),
            cap("thien_uy", "Cửu Thiên Hình Đỉnh (Nine-Heaven Execution Tripod)", "Nine-Heaven Execution Tripod", "keystone",
                "Guilt stacks cap at 10; every 5 stacks trigger a free judgment strike without consuming stacks (once per 2 s).",
                "Your evade is reduced by 15%"),
        ],
    },

    # ------------------------------------------------------------------
    # 273. Phong Ấn Đạo — Way of Absolute Sealing (rules)
    # ------------------------------------------------------------------
    {
        "id": "phong_an",
        "name": "Phong Ấn Đạo",
        "title": "Vạn Pháp Giai Phong",
        "gloss": "Way of Absolute Sealing",
        "summary": "Cumulative seal stacks that lock qi, meridians, and silence enemy arts.",
        "category": "rules",
        "accent": "#4B3B78",
        "req": {},
        "silhouette": "sil_phong_an",
        "road_name": "Cấm Ấn Lộ",
        "road_spec": [("status_duration_pct", [], 2.0)],
        "start_name": "Ngộ Ấn (First Glimpse of Absolute Sealing)",
        "theme_stats": [
            "status_duration_pct", "stack_duration_pct", "accuracy_pct", "resist_pct",
            "defense_pct", "than_thuc_pct", "art_speed_pct", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "ket_an", "name": "Kết Ấn", "gloss": "Seal Weaving",
                "small_name": "Ấn Khí", "small": [("accuracy_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Thủ Ấn Nhanh (Swift Mudra)", [("art_speed_pct", [], 2.5)]),
                    ("Khóa Mạch Chuẩn (True Seal Aim)", [("accuracy_pct", [], 2.5)]),
                    ("Ấn Văn Cổ (Ancient Seal Script)", [("than_thuc_pct", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Thập Phương Phong Ấn (Ten-Direction Seal)", "Ten-Direction Seal", "major",
                             "Every 3rd hit or art you land adds 1 Seal stack (cap 5); at 5 stacks, consume them to apply Sealed Qi for 2.5 s."),
                "minors": [
                    eff("Ngón Tay Kết Ấn (Nimble Mudra)", "Nimble Mudra", "minor", "+8% art speed."),
                    eff("Định Vị Khóa Mạch (Lock the Meridian)", "Lock the Meridian", "minor", "+12% accuracy."),
                ],
            },
            {
                "id": "toa_kinh", "name": "Tỏa Kinh", "gloss": "Meridian Lock",
                "small_name": "Tỏa Khí", "small": [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.5)],
                "notables": [
                    ("Kinh Mạch Đóng Băng (Frozen Meridian)", [("status_duration_pct", [], 2.5)]),
                    ("Ấn Bền Vững (Enduring Seal)", [("stack_duration_pct", [], 2.5)]),
                    ("Trấn Mạch (Suppress the Pulse)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Tỏa Kinh Đoạn Mạch (Meridian-Locking Seal)", "Meridian-Locking Seal", "major",
                             "Your arts apply 1 Sealed Meridian stack for 2.5 s (once per 3 s)."),
                "minors": [
                    eff("Kéo Dài Phong Ấn (Prolonged Seal)", "Prolonged Seal", "minor", "+12% status duration."),
                    eff("Khóa Linh Khí (Seal the Breath)", "Seal the Breath", "minor", "Your hits apply 1 Stagnation stack for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "tich_thanh", "name": "Tịch Thanh", "gloss": "Silence Decree",
                "small_name": "Tịch Khí", "small": [("than_thuc_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Vô Thanh Giới (Soundless Realm)", [("than_thuc_pct", [], 2.5)]),
                    ("Miễn Nhiễm Cấm Chế (Seal Immunity)", [("status_resist_pct", [], 2.5)]),
                    ("Áp Chế Pháp Quyết (Suppress the Chant)", [("accuracy_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tịch Thanh Cấm Ngôn (Silence-Seal Edict)", "Silence-Seal Edict", "major",
                             "When the foe has 2+ debuffs, your next art applies Silence for 2 s (once per 4 s)."),
                "minors": [
                    eff("Tâm Tĩnh Vô Âm (Quiet Mind)", "Quiet Mind", "minor", "+10% status resistance."),
                    eff("Đè Nén Khẩu Quyết (Choke the Chant)", "Choke the Chant", "minor", "+10% spirit sense."),
                ],
            },
            {
                "id": "trung_an", "name": "Trùng Ấn", "gloss": "Layered Seals",
                "small_name": "Trùng Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Ấn Chồng Ấn (Seal Upon Seal)", [("resist_pct", [], 2.5)]),
                    ("Thạch Ấn Hộ Thân (Stone Seal Guard)", [("defense_pct", [], 2.5)]),
                    ("Vòng Khóa Kép (Double Lock)", [("status_duration_pct", [], 1.5), ("stack_duration_pct", [], 1.5)]),
                ],
                "major": eff("Trùng Điệp Phong Cấm (Layered Seal Ward)", "Layered Seal Ward", "major",
                             "While the foe suffers from Sealed Qi, Sealed Meridian, or Silence, you take 15% less damage and gain +10% all resistances."),
                "minors": [
                    eff("Lớp Ấn Bảo Hộ (Seal Shell)", "Seal Shell", "minor", "+8% defense."),
                    eff("Phù Ấn Cổ (Ancient Seal Talisman)", "Ancient Seal Talisman", "minor", "+10% talisman power."),
                ],
            },
            {
                "id": "bat_giai", "name": "Bất Giải", "gloss": "Unbreakable Seal",
                "small_name": "Cố Khí", "small": [("stack_duration_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Khó Phá Khó Giải (Hard to Break)", [("stack_duration_pct", [], 2.5)]),
                    ("Ấn Định Càn Khôn (World-Locking Seal)", [("status_duration_pct", [], 2.5)]),
                    ("Cố Thủ Phong Cấm (Hold the Seal)", [("resist_pct", [], 1.5), ("than_thuc_pct", [], 1.5)]),
                ],
                "major": eff("Phong Ấn Bất Phá (Undying Seal Script)", "Undying Seal Script", "major",
                             "Your seals are harder to shake off: gain +20% status duration and refresh 1 Seal stack whenever the foe tries to cleanse (once per 2 s)."),
                "minors": [
                    eff("Khắc Ấn Sâu (Deeply Etched)", "Deeply Etched", "minor", "+12% stack duration."),
                    eff("Giữ Chặt Bí Cảnh (Seal the Vault)", "Seal the Vault", "minor", "+10% formation power."),
                ],
            },
        ],
        "capstones": [
            cap("ket_an", "Tam Ấn Hợp Nhất (Threefold Absolute Seal)", "Threefold Absolute Seal", "keystone",
                "At 5 Seal stacks, apply Sealed Qi, Sealed Meridian, and Silence together for 2 s (once per 6 s).",
                "Your direct hit damage is reduced by 15%"),
            cap("toa_kinh", "Vạn Mạch Giai Phong (Ten Thousand Meridians Locked)", "Ten Thousand Meridians Locked", "keystone",
                "Foes affected by Sealed Meridian take +20% more damage from your attacks and lose 10% art speed.",
                "Your basic attack speed is reduced by 12%"),
            cap("bat_giai", "Thái Cổ Phong Thiên Ấn (Primordial Heaven-Sealing Stamp)", "Primordial Heaven-Sealing Stamp", "keystone",
                "At fight start, immediately apply Sealed Qi for 2 s and gain a ward shield equal to 15% of max health.",
                "Your crit damage is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 274. Chế Hành Đạo — Way of Restraint & Checks (rules)
    # ------------------------------------------------------------------
    {
        "id": "thue_cost",
        "name": "Chế Hành Đạo",
        "title": "Dĩ Chế Ngự Động",
        "gloss": "Way of Restraint & Checks",
        "summary": "Taxing every enemy cast with extra linh lực drain, cost penalties, and qi backlash.",
        "category": "rules",
        "accent": "#2E6F64",
        "req": {},
        "silhouette": "sil_thue_cost",
        "road_name": "Chế Hành Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Ngộ Chế (First Glimpse of Restraint & Checks)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_regen_pct", "art_cost_pct", "defense_pct",
            "resist_pct", "than_thuc_cost_pct", "block_rating", "timer_resist_pct",
        ],
        "facets": [
            {
                "id": "tang_thue", "name": "Tăng Thuế", "gloss": "Cast Tax",
                "small_name": "Thuế Khí", "small": [("linh_luc_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Thuế Pháp Quyết (Art Levy)", [("linh_luc_pct", [], 2.5)]),
                    ("Trọng Lệ (Heavy Tariff)", [("defense_pct", [], 2.0)]),
                    ("Tiết Kiệm Linh Lực (Frugal Flow)", [("art_cost_pct", [], 2.5)]),
                ],
                "major": eff("Pháp Thuế Nặng Nề (Heavy Cast Levy)", "Heavy Cast Levy", "major",
                             "Whenever the foe fires an art, burn 4% of their max linh lực and apply 1 Qi Disruption stack for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Giảm Hao Tổn (Lean Expenditure)", "Lean Expenditure", "minor", "+8% art cost reduction."),
                    eff("Định Mức Linh Lực (Qi Quota)", "Qi Quota", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "triet_mach", "name": "Triệt Mạch", "gloss": "Drain the Source",
                "small_name": "Triệt Khí", "small": [("linh_luc_regen_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Hút Cạn Suối Nguồn (Dry the Spring)", [("resist_pct", [], 2.5)]),
                    ("Bù Đắp Chân Nguyên (Replenish True Qi)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Kiềm Chế Linh Đạo (Curb Spirit Flow)", [("than_thuc_cost_pct", [], 2.0)]),
                ],
                "major": eff("Thuế Chuyển Bồi Nguyên (Tax-Fed Restoration)", "Tax-Fed Restoration", "major",
                             "When the foe pays extra cost or has qi drained, restore 3% of your max linh lực (once per 1.2 s)."),
                "minors": [
                    eff("Khí Hải Sâu Rộng (Deep Qi Sea)", "Deep Qi Sea", "minor", "+10% linh lực regeneration."),
                    eff("Đè Nén Linh Mạch (Press the Vein)", "Press the Vein", "minor", "Your hits apply 1 Heavy Breath stack for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "phan_thu", "name": "Phản Thu", "gloss": "Cost Backlash",
                "small_name": "Phản Khí", "small": [("block_rating", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Ngăn Dòng Pháp Thuật (Dam the Spell)", [("block_rating", [], 2.5)]),
                    ("Cân Bằng Lực Lượng (Balance of Force)", [("defense_pct", [], 2.5)]),
                    ("Kháng Cự Hao Tổn (Resist the Toll)", [("timer_resist_pct", [], 2.0)]),
                ],
                "major": eff("Kiệt Lực Phản Chấn (Exhaustion Backlash)", "Exhaustion Backlash", "major",
                             "When the foe's linh lực is drained or taxed, deal a free backlash strike (c_trig 0.30, once per 1.8 s)."),
                "minors": [
                    eff("Chắn Đòn Hao Khí (Taxing Guard)", "Taxing Guard", "minor", "+10% block rating."),
                    eff("Tính Toán Chuẩn Xác (Exact Ledger)", "Exact Ledger", "minor", "+8% trading and mission income."),
                ],
            },
            {
                "id": "ap_che", "name": "Áp Chế", "gloss": "Suppressive Check",
                "small_name": "Áp Khí", "small": [("resist_pct", [], 1.5), ("timer_resist_pct", [], 1.5)],
                "notables": [
                    ("Khóa Nhịp Xuất Chiêu (Check the Tempo)", [("timer_resist_pct", [], 2.5)]),
                    ("Giữ Thế Cân Bằng (Hold the Balance)", [("resist_pct", [], 2.5)]),
                    ("Tiết Chế Thần Thức (Temper Spirit Sense)", [("than_thuc_cost_pct", [], 2.0)]),
                ],
                "major": eff("Chế Hành Tỏa Khí (Check-and-Bind)", "Check-and-Bind", "major",
                             "While the foe is below 50% linh lực, you take 15% less damage and deal +15% more damage."),
                "minors": [
                    eff("Vững Như Bàn Cân (Steady Scale)", "Steady Scale", "minor", "+10% all resistances."),
                    eff("Kiểm Soát Tiết Tấu (Control the Pace)", "Control the Pace", "minor", "+10% timer resistance."),
                ],
            },
            {
                "id": "tiet_luu", "name": "Tiết Lưu", "gloss": "Throttled Flow",
                "small_name": "Lưu Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Tiết Lưu Chân Khí (Throttle the Current)", [("art_cost_pct", [], 2.5)]),
                    ("Trữ Khí Lâu Dài (Long Reserve)", [("linh_luc_pct", [], 2.5)]),
                    ("Hồi Khí Nhanh (Swift Recovery)", [("linh_luc_regen_pct", [], 2.0)]),
                ],
                "major": eff("Vạn Pháp Triều Cống (Tribute of Ten Thousand Arts)", "Tribute of Ten Thousand Arts", "major",
                             "Every 2nd foe art fired grants you +12% art speed and +10% defense for 4 s (stacks up to 3 times)."),
                "minors": [
                    eff("Dòng Chảy Điều Độ (Measured Stream)", "Measured Stream", "minor", "+10% art cost reduction."),
                    eff("Kho Dự Trữ (Qi Reservoir)", "Qi Reservoir", "minor", "+12% max linh lực."),
                ],
            },
        ],
        "capstones": [
            cap("tang_thue", "Thiên Thuế Vô Miễn (Inescapable Heavenly Levy)", "Inescapable Heavenly Levy", "keystone",
                "Every foe art burns 8% of their max linh lực and deals 12% of their attack back to them as backlash damage.",
                "Your own art costs are increased by 15%"),
            cap("triet_mach", "Khô Kiệt Chi Luật (Law of the Dry Well)", "Law of the Dry Well", "keystone",
                "While the foe is below 40% linh lực, your hits deal +25% more damage and apply 1 Sealed Qi stack every 5 s.",
                "Your crit chance is reduced by 10%"),
            cap("tiet_luu", "Chế Hành Tuyệt Đối (Absolute Equilibrium Check)", "Absolute Equilibrium Check", "keystone",
                "You gain +20% damage reduction and +20% linh lực regeneration whenever your linh lực share exceeds the foe's.",
                "Your basic attack speed is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 275. Tuyệt Đối Đạo — Way of Unconditional Decree (rules)
    # ------------------------------------------------------------------
    {
        "id": "tuyet_doi",
        "name": "Tuyệt Đối Đạo",
        "title": "Nhất Ngôn Thành Pháp",
        "gloss": "Way of Unconditional Decree",
        "summary": "Unconditional precision windows granting sure crits, block-ignore, and no-evade decrees.",
        "category": "rules",
        "accent": "#E6D8AD",
        "req": {},
        "silhouette": "sil_tuyet_doi",
        "road_name": "Tuyệt Đối Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Tuyệt (First Glimpse of Unconditional Decree)",
        "theme_stats": [
            "accuracy_pct", "crit_chance_pct", "crit_damage_pct", "pierce_pct",
            "resist_pen_pct", "attack_pct", "dao_tam", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "tat_trung", "name": "Tất Trung", "gloss": "Unerring Strike",
                "small_name": "Chuẩn Khí", "small": [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Vô Hư Phát (No Wasted Strike)", [("accuracy_pct", [], 2.5)]),
                    ("Xuyên Thấu Tuyệt Đối (Absolute Pierce)", [("pierce_pct", [], 2.5)]),
                    ("Định Mệnh Điểm (Fated Mark)", [("attack_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Bất Khả Né Tránh (Decree of No Evasion)", "Decree of No Evasion", "major",
                             "Every 4th hit you land cannot be evaded and ignores block, dealing +15% damage."),
                "minors": [
                    eff("Mắt Định Mệnh (Unblinking Eye)", "Unblinking Eye", "minor", "+15% accuracy."),
                    eff("Đâm Thẳng Trung Tâm (Straight to the Core)", "Straight to the Core", "minor", "+10% pierce."),
                ],
            },
            {
                "id": "tat_bao", "name": "Tất Bạo", "gloss": "Certain Crit",
                "small_name": "Bạo Khí", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Định Bạo (Decreed Crit)", [("crit_chance_pct", [], 2.0)]),
                    ("Phá Đỉnh (Peak Shatter)", [("crit_damage_pct", [], 3.0)]),
                    ("Khí Thế Tuyệt Đối (Unconditional Force)", [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tất Bạo Chi Chuẩn (Window of Certain Crit)", "Window of Certain Crit", "major",
                             "Every 5th hit is a guaranteed crit with +25% crit damage."),
                "minors": [
                    eff("Nhịp Bạo Kích (Crit Cadence)", "Crit Cadence", "minor", "+8% crit chance."),
                    eff("Sức Nặng Tuyên Cáo (Weight of Decree)", "Weight of Decree", "minor", "+15% crit damage."),
                ],
            },
            {
                "id": "pha_thu", "name": "Phá Thủ", "gloss": "Shatter Guard",
                "small_name": "Phá Khí", "small": [("resist_pen_pct", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Vô Cản (Unobstructed)", [("resist_pen_pct", [], 2.5)]),
                    ("Trực Chỉ Bản Nguyên (Strike the Root)", [("attack_pct", [], 2.5)]),
                    ("Xuyên Kháng (Pierce Resistance)", [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Phá Giáp Tuyệt Đối (Decree of Shattered Guard)", "Decree of Shattered Guard", "major",
                             "Your arts ignore block and gain +20% armor penetration."),
                "minors": [
                    eff("Không Ngại Phòng Ngự (No Guard Holds)", "No Guard Holds", "minor", "+12% armor penetration."),
                    eff("Xuyên Thẳng Mục Tiêu (Direct Breach)", "Direct Breach", "minor", "+10% attack power."),
                ],
            },
            {
                "id": "chi_ton", "name": "Chí Tôn", "gloss": "Sovereign Will",
                "small_name": "Tôn Khí", "small": [("dao_tam", [], 2.0), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Đạo Tâm Bất Di (Unmoved Dao Heart)", [("dao_tam", [], 2.5)]),
                    ("Sắc Lệnh Nhanh (Swift Edict)", [("art_speed_pct", [], 2.5)]),
                    ("Quyết Đoán (Resolute)", [("attack_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Ý Chí Bất Di (Unmoved Decree)", "Unmoved Decree", "major",
                             "You cannot be staggered or slowed in tempo easily: gain unmoved and +12% art speed while above 50% health."),
                "minors": [
                    eff("Tâm Như Bàn Thạch (Bedrock Mind)", "Bedrock Mind", "minor", "+12% heart demon resistance."),
                    eff("Lệnh Truyền Tức Thì (Instant Edict)", "Instant Edict", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "tuyen_cao", "name": "Tuyên Cáo", "gloss": "Final Verdict",
                "small_name": "Cáo Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Một Lời Định Đoạt (One Word Decides)", [("attack_pct", [], 2.5)]),
                    ("Án Đã Tuyên (The Verdict Stands)", [("crit_damage_pct", [], 2.5)]),
                    ("Không Chấp Nhận Phản Bác (Uncontested)", [("accuracy_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Đối Tuyên Phán (Absolute Proclamation)", "Absolute Proclamation", "major",
                             "When you fire an art, your next basic hit is guaranteed to crit and cannot be evaded."),
                "minors": [
                    eff("Khí Phách Tôn Nghiêm (Absolute Poise)", "Absolute Poise", "minor", "+10% breakthrough insight."),
                    eff("Chém Dứt Khoát (Clean Cut)", "Clean Cut", "minor", "+12% crit damage."),
                ],
            },
        ],
        "capstones": [
            cap("tat_trung", "Bất Khả Vi Phạm (Inviolable Decree)", "Inviolable Decree", "keystone",
                "All your attacks cannot be evaded and ignore block.",
                "Your art costs are increased by 25% and your evade is reduced by 15%"),
            cap("tat_bao", "Tuyệt Đối Tất Bạo (Absolute Certainty of Crit)", "Absolute Certainty of Crit", "keystone",
                "Every 3rd hit is a guaranteed crit, and your crits deal +25% more damage.",
                "Your max health is reduced by 15%"),
            cap("tuyen_cao", "Nhất Ngôn Phá Vạn Pháp (One Word Breaks Ten Thousand Laws)", "One Word Breaks Ten Thousand Laws", "keystone",
                "Your hits ignore damage dampening and gain +25% ward bypass.",
                "Your healing effectiveness is reduced by 25%"),
        ],
    },

    # ------------------------------------------------------------------
    # 276. Nghịch Chuyển Đạo — Way of Reversal (rules)
    # ------------------------------------------------------------------
    {
        "id": "nghich_chuyen",
        "name": "Nghịch Chuyển Đạo",
        "title": "Đảo Nghịch Càn Khôn",
        "gloss": "Way of Reversal",
        "summary": "Turning enemy debuffs back onto the caster and inverting healing or damage surges.",
        "category": "rules",
        "accent": "#6A4C93",
        "req": {},
        "silhouette": "sil_nghich_chuyen",
        "road_name": "Nghịch Chuyển Lộ",
        "road_spec": [("status_resist_pct", [], 2.0)],
        "start_name": "Ngộ Nghịch (First Glimpse of Reversal)",
        "theme_stats": [
            "status_resist_pct", "resist_pct", "evade_pct", "healing_pct",
            "soul_res_pct", "attack_pct", "defense_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Mirror Turn",
                "small_name": "Chiếu Khí", "small": [("status_resist_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Gương Trả Bóng (Mirror Returns)", [("status_resist_pct", [], 2.5)]),
                    ("Đổi Chiều Khí (Reverse the Current)", [("resist_pct", [], 2.5)]),
                    ("Thân Gương (Mirrored Body)", [("defense_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Di Hoa Tiếp Mộc (Transfer the Affliction)", "Transfer the Affliction", "major",
                             "Every 6 s, if you carry 2+ debuffs, move 1 of your debuffs onto the foe and heal 4% of max health."),
                "minors": [
                    eff("Đẩy Bất Lợi (Deflect Curse)", "Deflect Curse", "minor", "+10% status resistance."),
                    eff("Tĩnh Tâm Đảo Khí (Calm Inversion)", "Calm Inversion", "minor", "+10% all resistances."),
                ],
            },
            {
                "id": "dao_nguoc", "name": "Đảo Ngược", "gloss": "Invert Surge",
                "small_name": "Đảo Khí", "small": [("attack_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Họa Thành Phúc (Turn Bane to Boon)", [("attack_pct", [], 2.5)]),
                    ("Né Để Phản (Slip and Invert)", [("evade_pct", [], 2.5)]),
                    ("Nghịch Thế (Reverse Momentum)", [("art_speed_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Nghịch Mệnh Phản Kích (Reversal Counter)", "Reversal Counter", "major",
                             "When you are hit while below 50% health, gain +15% attack and +10% evade for 4 s (once per 3 s)."),
                "minors": [
                    eff("Chuyển Nguy Thành An (Turn Peril)", "Turn Peril", "minor", "+6% evade."),
                    eff("Nghịch Khí (Counter-Current)", "Counter-Current", "minor", "+10% attack power."),
                ],
            },
            {
                "id": "hoan_hon", "name": "Hoán Hồn", "gloss": "Soul Inversion",
                "small_name": "Hoán Khí", "small": [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Trả Nguyền (Return the Hex)", [("soul_res_pct", [], 2.5)]),
                    ("Đổi Vị Hồn (Swap Soul-Weight)", [("resist_pct", [], 2.5)]),
                    ("Tâm Gương (Soul Mirror)", [("status_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Nghịch Chuyển Chú Nguyền (Curse Inversion)", "Curse Inversion", "major",
                             "Reflect 30% of curse applications and +20% of soul damage back onto the attacker."),
                "minors": [
                    eff("Hồn Gương (Reflected Soul)", "Reflected Soul", "minor", "+12% soul resistance."),
                    eff("Tâm Bất Nhiễm (Untainted Reflection)", "Untainted Reflection", "minor", "+10% heart demon resistance."),
                ],
            },
            {
                "id": "bien_tri", "name": "Biến Trị", "gloss": "Healing Inversion",
                "small_name": "Biến Khí", "small": [("healing_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Độc Thành Dược (Turn Poison to Medicine)", [("healing_pct", [], 2.5)]),
                    ("Hồi Sinh Nghịch Thế (Inverse Mending)", [("defense_pct", [], 2.5)]),
                    ("Lưu Chuyển Sinh Tử (Life-Death Turn)", [("healing_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Độc Hóa Linh Đan (Poison to Medicine)", "Poison to Medicine", "major",
                             "Convert 35% of tick damage you take into healing instead, and restore 2% health whenever you cleanse a debuff."),
                "minors": [
                    eff("Hóa Giải Độc Tính (Neutralize Venom)", "Neutralize Venom", "minor", "+10% pill effectiveness."),
                    eff("Dưỡng Sinh Nghịch (Inverse Vitality)", "Inverse Vitality", "minor", "+10% healing effectiveness."),
                ],
            },
            {
                "id": "can_khon", "name": "Càn Khôn", "gloss": "Heaven-Earth Flip",
                "small_name": "Khôn Khí", "small": [("art_speed_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Xoay Chuyển Thế Cục (Turn the Tide)", [("art_speed_pct", [], 2.5)]),
                    ("Bàn Tay Lật Trời (Heaven-Flipping Palm)", [("defense_pct", [], 2.5)]),
                    ("Đảo Cực (Polar Flip)", [("attack_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Đảo Cực Càn Khôn (Polar Inversion)", "Polar Inversion", "major",
                             "When the foe gains a buff, steal the initiative: gain +15% art speed for 4 s and fire a free strike (c_trig 0.25, once per 3 s)."),
                "minors": [
                    eff("Lật Thế Nhanh (Swift Reversal)", "Swift Reversal", "minor", "+8% art speed."),
                    eff("Đứng Vững Trong Loạn (Poise in Chaos)", "Poise in Chaos", "minor", "+8% defense."),
                ],
            },
        ],
        "capstones": [
            cap("phan_chieu", "Vạn Ách Quy Nguyên (Ten Thousand Ills Returned)", "Ten Thousand Ills Returned", "keystone",
                "Every 4 s, move up to 2 of your debuffs onto the foe and deal +10% more damage per debuff on the foe.",
                "Your own debuff duration resistance is reduced by 15%"),
            cap("hoan_hon", "Âm Dương Đảo Ảnh (Inverted Mirror of Heaven)", "Inverted Mirror of Heaven", "keystone",
                "Reflect 50% of curse applications and 35% of soul damage back to the attacker.",
                "Your physical defense is reduced by 12%"),
            cap("can_khon", "Nghịch Thiên Cải Mệnh (Defy and Invert Fate)", "Defy and Invert Fate", "keystone",
                "When you would drop below 25% health, refuse defeat once per fight, move all your debuffs to the foe, and heal 20% health.",
                "Your max health is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 277. Tước Đoạt Đạo — Way of Deprivation (rules)
    # ------------------------------------------------------------------
    {
        "id": "tuoc_doat",
        "name": "Tước Đoạt Đạo",
        "title": "Đoạt Khí Phá Tráo",
        "gloss": "Way of Deprivation",
        "summary": "Stripping enemy wards and buffs, draining qi on hit, and starving recovery.",
        "category": "rules",
        "accent": "#3D2B3D",
        "req": {},
        "silhouette": "sil_tuoc_doat",
        "road_name": "Tước Đoạt Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Ngộ Đoạt (First Glimpse of Deprivation)",
        "theme_stats": [
            "pierce_pct", "resist_pen_pct", "attack_pct", "basic_speed_pct",
            "accuracy_pct", "linh_luc_pct", "crit_chance_pct", "evade_pct",
        ],
        "facets": [
            {
                "id": "pha_trao", "name": "Phá Tráo", "gloss": "Strip the Ward",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Xé Bỏ Hộ Tráo (Rend the Ward)", [("pierce_pct", [], 2.5)]),
                    ("Bóc Lớp Giáp Khí (Peel the Shell)", [("resist_pen_pct", [], 2.5)]),
                    ("Đoạt Tráo (Ward Plunder)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Tước Tráo Đoạt Thuẫn (Ward-Stripping Decree)", "Ward-Stripping Decree", "major",
                             "Your hits gain +20% ward bypass and strip 1 buff stack from the foe (once per 2 s)."),
                "minors": [
                    eff("Đâm Xuyên Tráo (Pierce the Barrier)", "Pierce the Barrier", "minor", "+10% pierce."),
                    eff("Gỡ Lớp Hộ Thân (Strip the Guard)", "Strip the Guard", "minor", "+10% armor penetration."),
                ],
            },
            {
                "id": "hut_linh", "name": "Hút Linh", "gloss": "Drain Qi",
                "small_name": "Hút Khí", "small": [("linh_luc_pct", [], 1.5), ("attack_pct", [], 1.0)],
                "notables": [
                    ("Rút Linh Mạch (Tap the Meridian)", [("linh_luc_pct", [], 2.5)]),
                    ("Đoạt Khí Hút Nguyên (Siphon Essence)", [("attack_pct", [], 2.0)]),
                    ("Tay Nhanh Đoạt Bảo (Swift Seizure)", [("basic_speed_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Thực Khí Đoạt Nguyên (Qi-Draining Strike)", "Qi-Draining Strike", "major",
                             "Your hits burn 2.5% of the foe's max linh lực and grant you 2% of your max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Đoạt Khí Từng Giọt (Drop-by-Drop Drain)", "Drop-by-Drop Drain", "minor", "Gain 4% of damage dealt as linh lực leech."),
                    eff("Kho Linh Khí (Captured Qi)", "Captured Qi", "minor", "+10% max linh lực."),
                ],
            },
            {
                "id": "doat_thuc", "name": "Đoạt Thực", "gloss": "Starve Recovery",
                "small_name": "Thực Khí", "small": [("accuracy_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Đói Khát Linh Khí (Qi Famine)", [("accuracy_pct", [], 2.5)]),
                    ("Cướp Nhanh Hơn (Faster Theft)", [("basic_speed_pct", [], 2.5)]),
                    ("Trơ Trọi (Stripped Bare)", [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Dưỡng Khô Khí (Starve the Source)", "Starve the Source", "major",
                             "Your crits apply 1 Leaking Ward stack and 1 Eroded stack for 4 s (once per 1.5 s)."),
                "minors": [
                    eff("Cướp Cơ Hội (Seize the Edge)", "Seize the Edge", "minor", "+10% accuracy."),
                    eff("Đoạt Tài Bảo (Loot Seizure)", "Loot Seizure", "minor", "+10% loot yield from defeated foes."),
                ],
            },
            {
                "id": "thua_co", "name": "Thừa Cơ", "gloss": "Exploit Stripped",
                "small_name": "Cơ Khí", "small": [("crit_chance_pct", [], 1.5), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Đánh Kẻ Không Giáp (Strike the Unwarded)", [("crit_chance_pct", [], 2.0)]),
                    ("Thoát Thân Nhanh (Slip Away)", [("evade_pct", [], 2.5)]),
                    ("Nhân Lúc Suy Yếu (Press the Depleted)", [("attack_pct", [], 1.5), ("basic_speed_pct", [], 1.5)]),
                ],
                "major": eff("Tước Sạch Lợi Thế (Plundered Advantage)", "Plundered Advantage", "major",
                             "Each time you strip a buff or break a shield, gain +15% attack and +10% basic speed for 5 s."),
                "minors": [
                    eff("Nhạy Bén Sơ Hở (Keen Opportunist)", "Keen Opportunist", "minor", "+8% crit chance."),
                    eff("Bước Chân Trộm Khí (Nimble Step)", "Nimble Step", "minor", "+6% evade."),
                ],
            },
            {
                "id": "khong_tan", "name": "Không Tàn", "gloss": "Total Void",
                "small_name": "Không Khí", "small": [("attack_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Vét Sạch Tàn Dư (Scrape Clean)", [("attack_pct", [], 2.5)]),
                    ("Không Chừa Đường Lui (No Reserve Left)", [("resist_pen_pct", [], 2.5)]),
                    ("Tước Hết Sinh Khí (Drain Vitality)", [("crit_chance_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Đoạt Mệnh Tước Khí (Life-and-Qi Seizure)", "Life-and-Qi Seizure", "major",
                             "Your hits leech 6% of damage dealt as health and deal +15% more damage against unshielded foes."),
                "minors": [
                    eff("Cướp Sinh Lực (Vital Leech)", "Vital Leech", "minor", "Gain 5% health leech on hits."),
                    eff("Phá Mạch Hút Huyết (Vein Siphon)", "Vein Siphon", "minor", "+10% attack power."),
                ],
            },
        ],
        "capstones": [
            cap("pha_trao", "Vạn Tráo Giai Không (All Wards Stripped to Void)", "All Wards Stripped to Void", "keystone",
                "Your hits sweep wards, strip 1 buff on crit, and gain +30% ward bypass.",
                "Your own ward shields have 25% less capacity"),
            cap("hut_linh", "Thôn Phệ Linh Hải (Devour the Qi Sea)", "Devour the Qi Sea", "keystone",
                "Every hit burns 4% of the foe's max linh lực and restores 3% of your max linh lực; deal +20% damage to foes below 30% linh lực.",
                "Your max health is reduced by 12%"),
            cap("khong_tan", "Tước Đoạt Thiên Địa (Plunder Heaven and Earth)", "Plunder Heaven and Earth", "keystone",
                "When you strip a buff or break the foe's shield, immediately fire a free plunder strike (c_trig 0.45) and steal 6% of their max health as healing.",
                "Your defense is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 278. Bảo Hộ Đạo — Way of Sacred Sanctuary (rules)
    # ------------------------------------------------------------------
    {
        "id": "bao_ho",
        "name": "Bảo Hộ Đạo",
        "title": "Thánh Vực Bất Xâm",
        "gloss": "Way of Sacred Sanctuary",
        "summary": "Unbreakable shield-hold fortification and heal-overflow ward barriers.",
        "category": "rules",
        "accent": "#D4AF37",
        "req": {},
        "silhouette": "sil_bao_ho",
        "road_name": "Bảo Hộ Lộ",
        "road_spec": [("ward_efficiency_pct", [], 2.0)],
        "start_name": "Ngộ Hộ (First Glimpse of Sacred Sanctuary)",
        "theme_stats": [
            "ward_efficiency_pct", "body_shield_pct", "healing_pct", "healing_taken_pct",
            "defense_pct", "resist_pct", "khi_huyet_pct", "block_rating", "companion_health_pct",
        ],
        "facets": [
            {
                "id": "thanh_vuc", "name": "Thánh Vực", "gloss": "Sacred Bastion",
                "small_name": "Hộ Khí", "small": [("ward_efficiency_pct", [], 1.5), ("defense_pct", [], 1.0)],
                "notables": [
                    ("Kết Giới Vững Vàng (Firm Sanctuary)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Tường Thành Vàng (Golden Bastion)", [("defense_pct", [], 2.5)]),
                    ("Hộ Thân Pháp (Body-Guard Rite)", [("body_shield_pct", [], 2.0)]),
                ],
                "major": eff("Thánh Vực Bất Hoại (Unbreakable Sanctuary)", "Unbreakable Sanctuary", "major",
                             "Your ward shields do not wear down naturally and retain a minimum floor of 20% shield strength."),
                "minors": [
                    eff("Gia Cố Kết Giới (Reinforce the Ward)", "Reinforce the Ward", "minor", "+12% ward efficiency."),
                    eff("Thân Giáp Kiên Cố (Sturdy Shell)", "Sturdy Shell", "minor", "+10% body shield."),
                ],
            },
            {
                "id": "du_tri", "name": "Dư Trị", "gloss": "Overflow Ward",
                "small_name": "Trị Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Dư Ân Kết Thuẫn (Overflow Blessing)", [("healing_pct", [], 2.5)]),
                    ("Thân Thụ Linh Dược (Receptive Vessel)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Mệnh Dồi Dào (Abundant Vitality)", [("khi_huyet_pct", [], 2.0)]),
                ],
                "major": eff("Dư Trị Hóa Thuẫn (Overflow-to-Ward)", "Overflow-to-Ward", "major",
                             "Whenever your healing overflows, convert the excess into a ward shield (up to 15% of max health, once per 1.5 s)."),
                "minors": [
                    eff("Dưỡng Sinh Miên Mật (Gentle Mending)", "Gentle Mending", "minor", "+10% healing effectiveness."),
                    eff("Thuận Mạch Hồi Phục (Smooth Recovery)", "Smooth Recovery", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "co_thu", "name": "Cố Thủ", "gloss": "Steadfast Hold",
                "small_name": "Thủ Khí", "small": [("block_rating", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Đỡ Chắn Tuyệt Đối (Steadfast Parrying)", [("block_rating", [], 2.5)]),
                    ("Kháng Vạn Kiếp (Endure Ten Thousand Trials)", [("resist_pct", [], 2.5)]),
                    ("Bất Động Như Sơn (Still as the Peak)", [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Thuẫn Cố Hộ Tâm (Steadfast Shield-Hold)", "Steadfast Shield-Hold", "major",
                             "Your shields hold firm against heavy blows (+18% shield hold) and reduce incoming damage by 10% while shielded."),
                "minors": [
                    eff("Khiên Vàng (Golden Buckler)", "Golden Buckler", "minor", "+10% block rating."),
                    eff("Áo Giáp Linh Lực (Spirit Mail)", "Spirit Mail", "minor", "+10% all resistances."),
                ],
            },
            {
                "id": "tu_bi", "name": "Từ Bi", "gloss": "Compassionate Aid",
                "small_name": "Từ Khí", "small": [("khi_huyet_pct", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Sinh Khí Dồi Dào (Full Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Hòa Khí Dưỡng Thân (Harmonious Nurture)", [("healing_pct", [], 2.5)]),
                    ("Chở Che Đồng Môn (Shelter Allies)", [("companion_health_pct", [], 2.0)]),
                ],
                "major": eff("Từ Bi Hộ Trì (Sanctuary Renewal)", "Sanctuary Renewal", "major",
                             "Every 4 s, restore 3% of max health and refresh 5% of max health as a ward shield."),
                "minors": [
                    eff("Thể Phách Khỏe Mạnh (Sound Constitution)", "Sound Constitution", "minor", "+10% max health."),
                    eff("Linh Thú Bình An (Sheltered Companion)", "Sheltered Companion", "minor", "+12% companion health."),
                ],
            },
            {
                "id": "binh_an", "name": "Bình An", "gloss": "Serene Refuge",
                "small_name": "An Khí", "small": [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)],
                "notables": [
                    ("Vùng Trời Bình Yên (Peaceful Haven)", [("defense_pct", [], 2.5)]),
                    ("Tránh Họa Cầu An (Ward Off Harm)", [("resist_pct", [], 2.5)]),
                    ("Tâm An Thân Vững (Serene Body)", [("ward_efficiency_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Bình An Kết Giới (Serene Cleansing Dome)", "Serene Cleansing Dome", "major",
                             "When your ward absorbs damage, cleanse 1 debuff (once per 4 s) and gain +10% all resistances for 3 s."),
                "minors": [
                    eff("Hộ Mệnh Phù (Protective Talisman)", "Protective Talisman", "minor", "+10% defense."),
                    eff("Đạo Tràng Tĩnh Lặng (Quiet Sanctuary)", "Quiet Sanctuary", "minor", "+10% heart demon resistance."),
                ],
            },
        ],
        "capstones": [
            cap("thanh_vuc", "Kim Chung Bất Hoại Tráo (Impervious Golden Sanctuary)", "Impervious Golden Sanctuary", "keystone",
                "Your ward shields gain +30% efficiency, never wear down, and cap incoming single-hit damage at 25% of your max health.",
                "Your attack power is reduced by 15%"),
            cap("du_tri", "Cam Lộ Hải Tráo (Sweet-Dew Overflow Bastion)", "Sweet-Dew Overflow Bastion", "keystone",
                "All healing you receive is increased by 25%, and every heal overflow grants both a ward shield and +12% all resistances for 4 s.",
                "Your crit chance is reduced by 10%"),
            cap("co_thu", "Thánh Vực Thủ Hộ Giả (Guardian of the Sacred Sanctuary)", "Guardian of the Sacred Sanctuary", "keystone",
                "At fight start, raise a sanctuary shield equal to 25% of your max health; while shielded, you cannot be brought down below 1 health (once per fight).",
                "Your basic attack speed is reduced by 15%"),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("sat_luc", "Boundless Sea of Slaughter"), ("bao_ho", "Impervious Golden Sanctuary")),
    (("bao_ho", "Impervious Golden Sanctuary"), ("tuoc_doat", "All Wards Stripped to Void")),
    (("hinh_phat", "Absolute Backlash Decree"), ("tuyet_doi", "Inviolable Decree")),
    (("phong_an", "Threefold Absolute Seal"), ("nghich_chuyen", "Ten Thousand Ills Returned")),
    (("thue_cost", "Inescapable Heavenly Levy"), ("tuoc_doat", "Devour the Qi Sea")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 271. sat_luc ===
    "Blood-Edge Opening": _dao_eff(
        "sat_luc",
        "Your hits apply 1 Bleed stack for 4 s (once per 1.2 s), and deal +10% damage against bleeding foes.",
        [
            {"id": "eff:Blood-Edge Opening bleed", "on": "hit_landed", "limit": {"cooldown": 1.2},
             "do": [{"status": {"target": "foe", "id": "bleed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Blood-Edge Opening dmg", "on": "always",
             "if": [{"read": "foe.status.bleed", "op": ">=", "value": 1}],
             "do": [{"mod": {"dmg_more": 10}}]},
        ],
    ),
    "Blood-Stained Edge": _dao_eff(
        "sat_luc",
        "+10% attack power.",
        [{"id": "eff:Blood-Stained Edge", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Tear the Wound": _dao_eff(
        "sat_luc",
        "+10% pierce.",
        [{"id": "eff:Tear the Wound", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Press the Wounded": _dao_eff(
        "sat_luc",
        "When you are wounded or the foe is below 50% health, gain +18% crit chance and +20% crit damage.",
        [{"id": "eff:Press the Wounded", "on": "always",
          "if": [{"any": [
              {"read": "own.hp_share", "op": "<=", "value": 0.65},
              {"read": "foe.hp_share", "op": "<=", "value": 0.50},
          ]}],
          "do": [{"mod": {"crit": 18, "crit_mult": 20}}]}],
    ),
    "Slaughter-Edge Aim": _dao_eff(
        "sat_luc",
        "+10% accuracy.",
        [{"id": "eff:Slaughter-Edge Aim", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Bloodhound": _dao_eff(
        "sat_luc",
        "+12% crit damage.",
        [{"id": "eff:Bloodhound", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Crimson Tide Surge": _dao_eff(
        "sat_luc",
        "Each time your Bleed ticks on the foe, gain 1 Slaughter stack (cap 8); each stack grants +4% attack and +3% basic speed.",
        [
            {"id": "eff:Crimson Tide Surge tick", "on": "tick_dealt",
             "filter": {"dtype": "phys"},
             "do": [{"counter": {"id": "sat_luc_slaughter", "add": 1}}]},
            {"id": "eff:Crimson Tide Surge mod", "on": "always",
             "scale": {"read": "own.counter.sat_luc_slaughter", "per": 1, "cap": 8},
             "do": [{"mod": {"L1": 4, "basic_speed": 3}}]},
        ],
        counters=[{"id": "sat_luc_slaughter", "cap": 8, "growing": True}],
    ),
    "Blood-Fed Blade": _dao_eff(
        "sat_luc",
        "Your Bleed ticks heal you for 15% of tick damage dealt.",
        [{"id": "eff:Blood-Fed Blade", "on": "always",
          "do": [{"mod": {"leech_on_ticks": 15}}]}],
    ),
    "Bloodthirst": _dao_eff(
        "sat_luc",
        "+8% basic speed.",
        [{"id": "eff:Bloodthirst", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Unstoppable Carnage": _dao_eff(
        "sat_luc",
        "On kill or when the foe drops below 30% health, gain +20% damage and +15% basic speed for the rest of the fight (once per fight).",
        [
            {"id": "eff:Unstoppable Carnage kill", "on": "kill",
             "do": [{"counter": {"id": "sat_luc_frenzy", "set": 1}}]},
            {"id": "eff:Unstoppable Carnage low", "on": "hit_landed",
             "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.30}],
             "do": [{"counter": {"id": "sat_luc_frenzy", "set": 1}}]},
            {"id": "eff:Unstoppable Carnage mod", "on": "always",
             "if": [{"read": "own.counter.sat_luc_frenzy", "op": "==", "value": 1}],
             "do": [{"mod": {"dmg_more": 20, "basic_speed": 15}}]},
        ],
        counters=[{"id": "sat_luc_frenzy", "cap": 1, "growing": False}],
    ),
    "Battlefield Dread": _dao_eff(
        "sat_luc",
        "Your crits apply 1 Afraid stack for 3 s (once per 2 s).",
        [{"id": "eff:Battlefield Dread", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "afraid", "stacks": 1, "dur": 3}}]}],
    ),
    "Ruthless Toll": _world_eff(
        "sat_luc",
        "+8% loot yield from defeated foes.",
        "loot",
    ),
    "Crimson Execution": _dao_eff(
        "sat_luc",
        "Crits against foes with 3+ Bleed stacks apply 1 Exposed stack for 3 s and trigger a free strike (c_trig 0.30, once per 2 s).",
        [{"id": "eff:Crimson Execution", "on": "crit", "limit": {"cooldown": 2.0},
          "if": [{"read": "foe.status.bleed", "op": ">=", "value": 3}],
          "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}},
                 {"free_hit": {"c_trig": 0.30}}]}],
    ),
    "Merciless": _dao_eff(
        "sat_luc",
        "+15% crit damage.",
        [{"id": "eff:Merciless", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Cold Slaughter Mind": _world_eff(
        "sat_luc",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Boundless Sea of Slaughter": _dao_eff(
        "sat_luc",
        "At 8 Slaughter stacks, your hits deal +25% more damage and leach 12% of damage dealt as health.",
        [{"id": "eff:Boundless Sea of Slaughter", "on": "always",
          "if": [{"read": "own.counter.sat_luc_slaughter", "op": ">=", "value": 8}],
          "do": [{"mod": {"dmg_more": 25, "leech_hp": 12}}]}],
    ),
    "Law of Absolute Slaughter": _dao_eff(
        "sat_luc",
        "Each time you land a crit, apply 2 Bleed stacks and deal +15% damage on your next hit.",
        [{"id": "eff:Law of Absolute Slaughter", "on": "crit",
          "do": [{"status": {"target": "foe", "id": "bleed", "stacks": 2, "dur": 4}},
                 {"mod": {"dmg_more": 15, "for": 1}}]}],
    ),
    "One Thought Execution": _dao_eff(
        "sat_luc",
        "Against foes below 35% health, your hits ignore block and deal +30% crit damage.",
        [{"id": "eff:One Thought Execution", "on": "always",
          "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.35}],
          "do": [{"mod": {"ignore_block": True, "crit_mult": 30}}]}],
    ),

    # === 272. hinh_phat ===
    "Heavenly Indictment": _dao_eff(
        "hinh_phat",
        "When the foe gains a buff or lands a crit, add 1 Guilt stack (cap 6); each stack grants you +5% attack and +4% defense.",
        [
            {"id": "eff:Heavenly Indictment hit", "on": "was_hit", "filter": {"is_crit": True},
             "do": [{"counter": {"id": "hinh_phat_guilt", "add": 1}}]},
            {"id": "eff:Heavenly Indictment art", "on": "foe_art_fired",
             "do": [{"counter": {"id": "hinh_phat_guilt", "add": 1}}]},
            {"id": "eff:Heavenly Indictment mod", "on": "always",
             "scale": {"read": "own.counter.hinh_phat_guilt", "per": 1, "cap": 6},
             "do": [{"mod": {"L1": 5, "L2": 4}}]},
        ],
        counters=[{"id": "hinh_phat_guilt", "cap": 10, "growing": True}],
    ),
    "All-Seeing Law": _dao_eff(
        "hinh_phat",
        "+12% accuracy.",
        [{"id": "eff:All-Seeing Law", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Righteous Bearing": _dao_eff(
        "hinh_phat",
        "+8% defense.",
        [{"id": "eff:Righteous Bearing", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Backlash of Excess": _dao_eff(
        "hinh_phat",
        "When the foe fires an art, return 18% of your attack as punishing backlash damage (once per 1.5 s) and apply 1 Pressed stack.",
        [{"id": "eff:Backlash of Excess", "on": "foe_art_fired", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"pct": 18}},
                 {"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]}],
    ),
    "Trim the Surplus": _dao_eff(
        "hinh_phat",
        "+10% all resistances.",
        [{"id": "eff:Trim the Surplus", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Curb Excess": _dao_eff(
        "hinh_phat",
        "+10% soul resistance.",
        [{"id": "eff:Curb Excess", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Punish the Mending": _dao_eff(
        "hinh_phat",
        "When the foe restores health, strike them for a free backlash hit (c_trig 0.35, once per 1.5 s) and inflict 1 Withering stack for 4 s.",
        [{"id": "eff:Punish the Mending", "on": "foe_art_fired", "limit": {"cooldown": 1.5},
          "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"free_hit": {"c_trig": 0.35}},
                 {"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 4}}]}],
    ),
    "Unforgiven": _dao_eff(
        "hinh_phat",
        "Your hits apply 1 Sundered stack for 3 s (once per 2 s).",
        [{"id": "eff:Unforgiven", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 1, "dur": 3}}]}],
    ),
    "Law Over Time": _dao_eff(
        "hinh_phat",
        "+10% timer resistance.",
        [{"id": "eff:Law Over Time", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Iron-Law Retribution": _dao_eff(
        "hinh_phat",
        "When you block an attack, return 25% of incoming damage and add 1 Guilt stack (once per 1 s).",
        [{"id": "eff:Iron-Law Retribution", "on": "blocked", "limit": {"cooldown": 1.0},
          "do": [{"return_damage": {"pct": 25}},
                 {"counter": {"id": "hinh_phat_guilt", "add": 1}}]}],
        counters=[{"id": "hinh_phat_guilt", "cap": 10, "growing": True}],
    ),
    "Shield of Equity": _dao_eff(
        "hinh_phat",
        "+10% block rating.",
        [{"id": "eff:Shield of Equity", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Unbending Will": _world_eff(
        "hinh_phat",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Heavenly Verdict": _dao_eff(
        "hinh_phat",
        "At 6 Guilt stacks, consume them to deal a free judgment strike (c_trig 0.55) and apply 1 Paralytic stack for 2 s.",
        [{"id": "eff:Heavenly Verdict", "on": "hit_landed",
          "if": [{"read": "own.counter.hinh_phat_guilt", "op": ">=", "value": 6}],
          "do": [{"counter": {"id": "hinh_phat_guilt", "set": 0}},
                 {"free_hit": {"c_trig": 0.55}},
                 {"status": {"target": "foe", "id": "paralytic", "stacks": 1, "dur": 2}}]}],
        counters=[{"id": "hinh_phat_guilt", "cap": 10, "growing": True}],
    ),
    "Sect Authority": _world_eff(
        "hinh_phat",
        "+10% mission income.",
        "missions",
    ),
    "Righteous Soul-Guard": _dao_eff(
        "hinh_phat",
        "+10% soul resistance.",
        [{"id": "eff:Righteous Soul-Guard", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Absolute Backlash Decree": _dao_eff(
        "hinh_phat",
        "Whenever the foe fires an art or lands a crit, immediately fire a free counter-hit (c_trig 0.40, once per 1.2 s).",
        [
            {"id": "eff:Absolute Backlash Decree art", "on": "foe_art_fired", "limit": {"cooldown": 1.2},
             "do": [{"free_hit": {"c_trig": 0.40}}]},
            {"id": "eff:Absolute Backlash Decree crit", "on": "was_hit", "filter": {"is_crit": True}, "limit": {"cooldown": 1.2},
             "do": [{"free_hit": {"c_trig": 0.40}}]},
        ],
    ),
    "Sanction of Zero Recovery": _dao_eff(
        "hinh_phat",
        "Foes with 2+ debuffs take +20% more damage from your judgment hits and cannot trigger healing surges freely.",
        [{"id": "eff:Sanction of Zero Recovery", "on": "always",
          "if": [{"read": "foe.distinct_statuses", "op": ">=", "value": 2}],
          "do": [{"mod": {"dmg_more": 20}}]}],
    ),
    "Nine-Heaven Execution Tripod": _dao_eff(
        "hinh_phat",
        "Guilt stacks cap at 10; every 5 stacks trigger a free judgment strike without consuming stacks (once per 2 s).",
        [{"id": "eff:Nine-Heaven Execution Tripod", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "if": [{"read": "own.counter.hinh_phat_guilt", "op": ">=", "value": 5}],
          "do": [{"free_hit": {"c_trig": 0.45}}]}],
    ),

    # === 273. phong_an ===
    "Ten-Direction Seal": _dao_eff(
        "phong_an",
        "Every 3rd hit or art you land adds 1 Seal stack (cap 5); at 5 stacks, consume them to apply Sealed Qi for 2.5 s.",
        [
            {"id": "eff:Ten-Direction Seal add", "on": "hit_landed",
             "do": [{"counter": {"id": "phong_an_seal", "add": 1}}]},
            {"id": "eff:Ten-Direction Seal burst", "on": "hit_landed",
             "if": [{"read": "own.counter.phong_an_seal", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "phong_an_seal", "set": 0}},
                    {"status": {"target": "foe", "id": "sealed_qi", "stacks": 1, "dur": 2.5}}]},
        ],
        counters=[{"id": "phong_an_seal", "cap": 5, "growing": True}],
    ),
    "Nimble Mudra": _dao_eff(
        "phong_an",
        "+8% art speed.",
        [{"id": "eff:Nimble Mudra", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Lock the Meridian": _dao_eff(
        "phong_an",
        "+12% accuracy.",
        [{"id": "eff:Lock the Meridian", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Meridian-Locking Seal": _dao_eff(
        "phong_an",
        "Your arts apply 1 Sealed Meridian stack for 2.5 s (once per 3 s).",
        [{"id": "eff:Meridian-Locking Seal", "on": "art_fired", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2.5}}]}],
    ),
    "Prolonged Seal": _dao_eff(
        "phong_an",
        "+12% status duration.",
        [{"id": "eff:Prolonged Seal", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Seal the Breath": _dao_eff(
        "phong_an",
        "Your hits apply 1 Stagnation stack for 3 s (once per 2 s).",
        [{"id": "eff:Seal the Breath", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "stagnation", "stacks": 1, "dur": 3}}]}],
    ),
    "Silence-Seal Edict": _dao_eff(
        "phong_an",
        "When the foe has 2+ debuffs, your next art applies Silence for 2 s (once per 4 s).",
        [{"id": "eff:Silence-Seal Edict", "on": "art_fired", "limit": {"cooldown": 4.0},
          "if": [{"read": "foe.distinct_statuses", "op": ">=", "value": 2}],
          "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}]}],
    ),
    "Quiet Mind": _dao_eff(
        "phong_an",
        "+10% status resistance.",
        [{"id": "eff:Quiet Mind", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Choke the Chant": _dao_eff(
        "phong_an",
        "+10% spirit sense.",
        [{"id": "eff:Choke the Chant", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Layered Seal Ward": _dao_eff(
        "phong_an",
        "While the foe suffers from Sealed Qi, Sealed Meridian, or Silence, you take 15% less damage and gain +10% all resistances.",
        [{"id": "eff:Layered Seal Ward", "on": "always",
          "if": [{"any": [
              {"read": "foe.status.sealed_qi", "op": ">=", "value": 1},
              {"read": "foe.status.sealed_meridian", "op": ">=", "value": 1},
              {"read": "foe.status.silence", "op": ">=", "value": 1},
          ]}],
          "do": [{"mod": {"dampen_taken": 15, "resist": 10}}]}],
    ),
    "Seal Shell": _dao_eff(
        "phong_an",
        "+8% defense.",
        [{"id": "eff:Seal Shell", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Ancient Seal Talisman": _world_eff(
        "phong_an",
        "+10% talisman power.",
        "talisman_craft",
    ),
    "Undying Seal Script": _dao_eff(
        "phong_an",
        "Your seals are harder to shake off: gain +20% status duration and refresh 1 Seal stack whenever the foe tries to cleanse (once per 2 s).",
        [{"id": "eff:Undying Seal Script", "on": "always",
          "do": [{"mod": {"status_dur": 20}}]}],
    ),
    "Deeply Etched": _dao_eff(
        "phong_an",
        "+12% stack duration.",
        [{"id": "eff:Deeply Etched", "on": "always", "do": [{"mod": {"stack_dur": 12}}]}],
    ),
    "Seal the Vault": _world_eff(
        "phong_an",
        "+10% formation power.",
        "formation_prep",
    ),
    "Threefold Absolute Seal": _dao_eff(
        "phong_an",
        "At 5 Seal stacks, apply Sealed Qi, Sealed Meridian, and Silence together for 2 s (once per 6 s).",
        [{"id": "eff:Threefold Absolute Seal", "on": "hit_landed", "limit": {"cooldown": 6.0},
          "if": [{"read": "own.counter.phong_an_seal", "op": ">=", "value": 5}],
          "do": [{"status": {"target": "foe", "id": "sealed_qi", "stacks": 1, "dur": 2}},
                 {"status": {"target": "foe", "id": "sealed_meridian", "stacks": 1, "dur": 2}},
                 {"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 2}}]}],
    ),
    "Ten Thousand Meridians Locked": _dao_eff(
        "phong_an",
        "Foes affected by Sealed Meridian take +20% more damage from your attacks and lose 10% art speed.",
        [{"id": "eff:Ten Thousand Meridians Locked", "on": "always",
          "if": [{"read": "foe.status.sealed_meridian", "op": ">=", "value": 1}],
          "do": [{"mod": {"dmg_more": 20}}]}],
    ),
    "Primordial Heaven-Sealing Stamp": _dao_eff(
        "phong_an",
        "At fight start, immediately apply Sealed Qi for 2 s and gain a ward shield equal to 15% of max health.",
        [{"id": "eff:Primordial Heaven-Sealing Stamp", "on": "fight_start",
          "do": [{"status": {"target": "foe", "id": "sealed_qi", "stacks": 1, "dur": 2}},
                 {"shield": {"pct_max_hp": 15}}]}],
    ),

    # === 274. thue_cost ===
    "Heavy Cast Levy": _dao_eff(
        "thue_cost",
        "Whenever the foe fires an art, burn 4% of their max linh lực and apply 1 Qi Disruption stack for 3 s (once per 1.5 s).",
        [{"id": "eff:Heavy Cast Levy", "on": "foe_art_fired", "limit": {"cooldown": 1.5},
          "do": [{"burn_qi": {"target": "foe", "pct_max": 4}},
                 {"status": {"target": "foe", "id": "qi_disruption", "stacks": 1, "dur": 3}}]}],
    ),
    "Lean Expenditure": _dao_eff(
        "thue_cost",
        "+8% art cost reduction.",
        [{"id": "eff:Lean Expenditure", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Qi Quota": _dao_eff(
        "thue_cost",
        "+10% max linh lực.",
        [{"id": "eff:Qi Quota", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Tax-Fed Restoration": _dao_eff(
        "thue_cost",
        "When the foe pays extra cost or has qi drained, restore 3% of your max linh lực (once per 1.2 s).",
        [{"id": "eff:Tax-Fed Restoration", "on": "foe_cost_extra", "limit": {"cooldown": 1.2},
          "do": [{"gain_qi": {"pct_max": 3}}]}],
    ),
    "Dry the Spring": _dao_eff(
        "thue_cost",
        "+10% all resistances.",
        [{"id": "eff:Dry the Spring", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Qi Reservoir": _dao_eff(
        "thue_cost",
        "+12% max linh lực.",
        [{"id": "eff:Qi Reservoir", "on": "always", "do": [{"mod": {"L5": 12}}]}],
    ),
    "Deep Qi Sea": _dao_eff(
        "thue_cost",
        "+10% linh lực regeneration.",
        [{"id": "eff:Deep Qi Sea", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Press the Vein": _dao_eff(
        "thue_cost",
        "Your hits apply 1 Heavy Breath stack for 3 s (once per 2 s).",
        [{"id": "eff:Press the Vein", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "dur": 3}}]}],
    ),
    "Exhaustion Backlash": _dao_eff(
        "thue_cost",
        "When the foe's linh lực is drained or taxed, deal a free backlash strike (c_trig 0.30, once per 1.8 s).",
        [{"id": "eff:Exhaustion Backlash", "on": "foe_cost_extra", "limit": {"cooldown": 1.8},
          "do": [{"free_hit": {"c_trig": 0.30}}]}],
    ),
    "Taxing Guard": _dao_eff(
        "thue_cost",
        "+10% block rating.",
        [{"id": "eff:Taxing Guard", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Exact Ledger": _world_eff(
        "thue_cost",
        "+8% trading and mission income.",
        "economy",
    ),
    "Check-and-Bind": _dao_eff(
        "thue_cost",
        "While the foe is below 50% linh lực, you take 15% less damage and deal +15% more damage.",
        [{"id": "eff:Check-and-Bind", "on": "always",
          "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.50}],
          "do": [{"mod": {"dampen_taken": 15, "dmg_more": 15}}]}],
    ),
    "Steady Scale": _dao_eff(
        "thue_cost",
        "+10% all resistances.",
        [{"id": "eff:Steady Scale", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Control the Pace": _dao_eff(
        "thue_cost",
        "+10% timer resistance.",
        [{"id": "eff:Control the Pace", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Tribute of Ten Thousand Arts": _dao_eff(
        "thue_cost",
        "Every 2nd foe art fired grants you +12% art speed and +10% defense for 4 s (stacks up to 3 times).",
        [
            {"id": "eff:Tribute of Ten Thousand Arts add", "on": "foe_art_fired",
             "do": [{"counter": {"id": "thue_cost_tribute", "add": 1}}]},
            {"id": "eff:Tribute of Ten Thousand Arts mod", "on": "always",
             "scale": {"read": "own.counter.thue_cost_tribute", "per": 2, "cap": 3},
             "do": [{"mod": {"art_speed": 12, "L2": 10}}]},
        ],
        counters=[{"id": "thue_cost_tribute", "cap": 6, "growing": True}],
    ),
    "Measured Stream": _dao_eff(
        "thue_cost",
        "+10% art cost reduction.",
        [{"id": "eff:Measured Stream", "on": "always", "do": [{"mod": {"cost_red": 0.10}}]}],
    ),
    "Inescapable Heavenly Levy": _dao_eff(
        "thue_cost",
        "Every foe art burns 8% of their max linh lực and deals 12% of their attack back to them as backlash damage.",
        [{"id": "eff:Inescapable Heavenly Levy", "on": "foe_art_fired",
          "do": [{"burn_qi": {"target": "foe", "pct_max": 8}},
                 {"return_damage": {"pct": 12}}]}],
    ),
    "Law of the Dry Well": _dao_eff(
        "thue_cost",
        "While the foe is below 40% linh lực, your hits deal +25% more damage and apply 1 Sealed Qi stack every 5 s.",
        [
            {"id": "eff:Law of the Dry Well dmg", "on": "always",
             "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.40}],
             "do": [{"mod": {"dmg_more": 25}}]},
            {"id": "eff:Law of the Dry Well seal", "on": "pulse", "limit": {"cooldown": 5.0},
             "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.40}],
             "do": [{"status": {"target": "foe", "id": "sealed_qi", "stacks": 1, "dur": 2}}]},
        ],
    ),
    "Absolute Equilibrium Check": _dao_eff(
        "thue_cost",
        "You gain +20% damage reduction and +20% linh lực regeneration whenever your linh lực share exceeds the foe's.",
        [{"id": "eff:Absolute Equilibrium Check", "on": "always",
          "if": [{"read": "own.qi_share", "op": ">=", "value": 0.50}],
          "do": [{"mod": {"dampen_taken": 20, "regen": 20}}]}],
    ),

    # === 275. tuyet_doi ===
    "Decree of No Evasion": _dao_eff(
        "tuyet_doi",
        "Every 4th hit you land cannot be evaded and ignores block, dealing +15% damage.",
        [
            {"id": "eff:Decree of No Evasion cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tuyet_doi_hit_cnt", "add": 1}}]},
            {"id": "eff:Decree of No Evasion mod", "on": "hit_landed",
             "if": [{"read": "own.counter.tuyet_doi_hit_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "tuyet_doi_hit_cnt", "set": 0}},
                    {"mod": {"no_evade": True, "ignore_block": True, "dmg_more": 15, "for": 1}}]},
        ],
        counters=[{"id": "tuyet_doi_hit_cnt", "cap": 4, "growing": True}],
    ),
    "Unblinking Eye": _dao_eff(
        "tuyet_doi",
        "+15% accuracy.",
        [{"id": "eff:Unblinking Eye", "on": "always", "do": [{"mod": {"acc": 15}}]}],
    ),
    "Straight to the Core": _dao_eff(
        "tuyet_doi",
        "+10% pierce.",
        [{"id": "eff:Straight to the Core", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Window of Certain Crit": _dao_eff(
        "tuyet_doi",
        "Every 5th hit is a guaranteed crit with +25% crit damage.",
        [
            {"id": "eff:Window of Certain Crit cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tuyet_doi_crit_cnt", "add": 1}}]},
            {"id": "eff:Window of Certain Crit mod", "on": "hit_landed",
             "if": [{"read": "own.counter.tuyet_doi_crit_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tuyet_doi_crit_cnt", "set": 0}},
                    {"mod": {"sure_crit": True, "crit_mult": 25, "for": 1}}]},
        ],
        counters=[{"id": "tuyet_doi_crit_cnt", "cap": 5, "growing": True}],
    ),
    "Crit Cadence": _dao_eff(
        "tuyet_doi",
        "+8% crit chance.",
        [{"id": "eff:Crit Cadence", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Weight of Decree": _dao_eff(
        "tuyet_doi",
        "+15% crit damage.",
        [{"id": "eff:Weight of Decree", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Decree of Shattered Guard": _dao_eff(
        "tuyet_doi",
        "Your arts ignore block and gain +20% armor penetration.",
        [{"id": "eff:Decree of Shattered Guard", "on": "art_fired",
          "do": [{"mod": {"ignore_block": True, "pen": 20, "for": 1}}]}],
    ),
    "No Guard Holds": _dao_eff(
        "tuyet_doi",
        "+12% armor penetration.",
        [{"id": "eff:No Guard Holds", "on": "always", "do": [{"mod": {"pen": 12}}]}],
    ),
    "Direct Breach": _dao_eff(
        "tuyet_doi",
        "+10% attack power.",
        [{"id": "eff:Direct Breach", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Unmoved Decree": _dao_eff(
        "tuyet_doi",
        "You cannot be staggered or slowed in tempo easily: gain unmoved and +12% art speed while above 50% health.",
        [{"id": "eff:Unmoved Decree", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.50}],
          "do": [{"mod": {"unmoved": True, "art_speed": 12}}]}],
    ),
    "Bedrock Mind": _world_eff(
        "tuyet_doi",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Instant Edict": _dao_eff(
        "tuyet_doi",
        "+8% art speed.",
        [{"id": "eff:Instant Edict", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Absolute Proclamation": _dao_eff(
        "tuyet_doi",
        "When you fire an art, your next basic hit is guaranteed to crit and cannot be evaded.",
        [{"id": "eff:Absolute Proclamation", "on": "art_fired",
          "do": [{"mod": {"sure_crit": True, "no_evade": True, "for": 1}}]}],
    ),
    "Absolute Poise": _world_eff(
        "tuyet_doi",
        "+10% breakthrough insight.",
        "breakthrough",
    ),
    "Clean Cut": _dao_eff(
        "tuyet_doi",
        "+12% crit damage.",
        [{"id": "eff:Clean Cut", "on": "always", "do": [{"mod": {"crit_mult": 12}}]}],
    ),
    "Inviolable Decree": _dao_eff(
        "tuyet_doi",
        "All your attacks cannot be evaded and ignore block.",
        [{"id": "eff:Inviolable Decree", "on": "always",
          "do": [{"mod": {"no_evade": True, "ignore_block": True}}]}],
    ),
    "Absolute Certainty of Crit": _dao_eff(
        "tuyet_doi",
        "Every 3rd hit is a guaranteed crit, and your crits deal +25% more damage.",
        [
            {"id": "eff:Absolute Certainty of Crit cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "tuyet_doi_sure3", "add": 1}}]},
            {"id": "eff:Absolute Certainty of Crit mod", "on": "hit_landed",
             "if": [{"read": "own.counter.tuyet_doi_sure3", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "tuyet_doi_sure3", "set": 0}},
                    {"mod": {"sure_crit": True, "crit_mult": 25, "for": 1}}]},
        ],
        counters=[{"id": "tuyet_doi_sure3", "cap": 3, "growing": True}],
    ),
    "One Word Breaks Ten Thousand Laws": _dao_eff(
        "tuyet_doi",
        "Your hits ignore damage dampening and gain +25% ward bypass.",
        [{"id": "eff:One Word Breaks Ten Thousand Laws", "on": "always",
          "do": [{"mod": {"ignore_dampen": True, "bypass": 25}}]}],
    ),

    # === 276. nghich_chuyen ===
    "Transfer the Affliction": _dao_eff(
        "nghich_chuyen",
        "Every 6 s, if you carry 2+ debuffs, move 1 of your debuffs onto the foe and heal 4% of max health.",
        [{"id": "eff:Transfer the Affliction", "on": "pulse", "limit": {"cooldown": 6.0},
          "if": [{"read": "own.distinct_statuses", "op": ">=", "value": 2}],
          "do": [{"move_own_debuffs": {"count": 1}},
                 {"heal": {"pct_max": 4}}]}],
    ),
    "Deflect Curse": _dao_eff(
        "nghich_chuyen",
        "+10% status resistance.",
        [{"id": "eff:Deflect Curse", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Calm Inversion": _dao_eff(
        "nghich_chuyen",
        "+10% all resistances.",
        [{"id": "eff:Calm Inversion", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Reversal Counter": _dao_eff(
        "nghich_chuyen",
        "When you are hit while below 50% health, gain +15% attack and +10% evade for 4 s (once per 3 s).",
        [{"id": "eff:Reversal Counter", "on": "was_hit", "limit": {"cooldown": 3.0},
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.50}],
          "do": [{"mod": {"L1": 15, "evade": 10, "for": 4}}]}],
    ),
    "Turn Peril": _dao_eff(
        "nghich_chuyen",
        "+6% evade.",
        [{"id": "eff:Turn Peril", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Counter-Current": _dao_eff(
        "nghich_chuyen",
        "+10% attack power.",
        [{"id": "eff:Counter-Current", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Curse Inversion": _dao_eff(
        "nghich_chuyen",
        "Reflect 30% of curse applications and +20% of soul damage back onto the attacker.",
        [{"id": "eff:Curse Inversion", "on": "always",
          "do": [{"mod": {"curse_reflect": 30, "soul_reflect": 20}}]}],
    ),
    "Reflected Soul": _dao_eff(
        "nghich_chuyen",
        "+12% soul resistance.",
        [{"id": "eff:Reflected Soul", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Untainted Reflection": _world_eff(
        "nghich_chuyen",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Poison to Medicine": _dao_eff(
        "nghich_chuyen",
        "Convert 35% of tick damage you take into healing instead, and restore 2% health whenever you cleanse a debuff.",
        [
            {"id": "eff:Poison to Medicine tick", "on": "always",
             "do": [{"mod": {"tick_to_heal": 35}}]},
            {"id": "eff:Poison to Medicine cleanse", "on": "cleansed",
             "do": [{"heal": {"pct_max": 2}}]},
        ],
    ),
    "Neutralize Venom": _world_eff(
        "nghich_chuyen",
        "+10% pill effectiveness.",
        "alchemy",
    ),
    "Inverse Vitality": _dao_eff(
        "nghich_chuyen",
        "+10% healing effectiveness.",
        [{"id": "eff:Inverse Vitality", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Polar Inversion": _dao_eff(
        "nghich_chuyen",
        "When the foe gains a buff, steal the initiative: gain +15% art speed for 4 s and fire a free strike (c_trig 0.25, once per 3 s).",
        [{"id": "eff:Polar Inversion", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"art_speed": 15, "for": 4}},
                 {"free_hit": {"c_trig": 0.25}}]}],
    ),
    "Swift Reversal": _dao_eff(
        "nghich_chuyen",
        "+8% art speed.",
        [{"id": "eff:Swift Reversal", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Poise in Chaos": _dao_eff(
        "nghich_chuyen",
        "+8% defense.",
        [{"id": "eff:Poise in Chaos", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Ten Thousand Ills Returned": _dao_eff(
        "nghich_chuyen",
        "Every 4 s, move up to 2 of your debuffs onto the foe and deal +10% more damage per debuff on the foe.",
        [
            {"id": "eff:Ten Thousand Ills Returned move", "on": "pulse", "limit": {"cooldown": 4.0},
             "if": [{"read": "own.distinct_statuses", "op": ">=", "value": 1}],
             "do": [{"move_own_debuffs": {"count": 2}}]},
            {"id": "eff:Ten Thousand Ills Returned dmg", "on": "always",
             "scale": {"read": "foe.distinct_statuses", "per": 1, "cap": 4},
             "do": [{"mod": {"dmg_more": 10}}]},
        ],
    ),
    "Inverted Mirror of Heaven": _dao_eff(
        "nghich_chuyen",
        "Reflect 50% of curse applications and 35% of soul damage back to the attacker.",
        [{"id": "eff:Inverted Mirror of Heaven", "on": "always",
          "do": [{"mod": {"curse_reflect": 50, "soul_reflect": 35}}]}],
    ),
    "Defy and Invert Fate": _dao_eff(
        "nghich_chuyen",
        "When you would drop below 25% health, refuse defeat once per fight, move all your debuffs to the foe, and heal 20% health.",
        [{"id": "eff:Defy and Invert Fate", "on": "down", "limit": {"per_fight": 1},
          "do": [{"refuse_down": {"heal_pct": 20}},
                 {"move_own_debuffs": {"count": 5}}]}],
    ),

    # === 277. tuoc_doat ===
    "Ward-Stripping Decree": _dao_eff(
        "tuoc_doat",
        "Your hits gain +20% ward bypass and strip 1 buff stack from the foe (once per 2 s).",
        [
            {"id": "eff:Ward-Stripping Decree bypass", "on": "always",
             "do": [{"mod": {"bypass": 20}}]},
            {"id": "eff:Ward-Stripping Decree strip", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"strip": {"target": "foe", "count": 1}}]},
        ],
    ),
    "Pierce the Barrier": _dao_eff(
        "tuoc_doat",
        "+10% pierce.",
        [{"id": "eff:Pierce the Barrier", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Strip the Guard": _dao_eff(
        "tuoc_doat",
        "+10% armor penetration.",
        [{"id": "eff:Strip the Guard", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Qi-Draining Strike": _dao_eff(
        "tuoc_doat",
        "Your hits burn 2.5% of the foe's max linh lực and grant you 2% of your max linh lực (once per 1.5 s).",
        [{"id": "eff:Qi-Draining Strike", "on": "hit_landed", "limit": {"cooldown": 1.5},
          "do": [{"burn_qi": {"target": "foe", "pct_max": 2.5}},
                 {"gain_qi": {"pct_max": 2}}]}],
    ),
    "Drop-by-Drop Drain": _dao_eff(
        "tuoc_doat",
        "Gain 4% of damage dealt as linh lực leech.",
        [{"id": "eff:Drop-by-Drop Drain", "on": "always", "do": [{"mod": {"leech_qi": 4}}]}],
    ),
    "Captured Qi": _dao_eff(
        "tuoc_doat",
        "+10% max linh lực.",
        [{"id": "eff:Captured Qi", "on": "always", "do": [{"mod": {"L5": 10}}]}],
    ),
    "Starve the Source": _dao_eff(
        "tuoc_doat",
        "Your crits apply 1 Leaking Ward stack and 1 Eroded stack for 4 s (once per 1.5 s).",
        [{"id": "eff:Starve the Source", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "leaking_ward", "stacks": 1, "dur": 4}},
                 {"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]}],
    ),
    "Seize the Edge": _dao_eff(
        "tuoc_doat",
        "+10% accuracy.",
        [{"id": "eff:Seize the Edge", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Loot Seizure": _world_eff(
        "tuoc_doat",
        "+10% loot yield from defeated foes.",
        "loot",
    ),
    "Plundered Advantage": _dao_eff(
        "tuoc_doat",
        "Each time you strip a buff or break a shield, gain +15% attack and +10% basic speed for 5 s.",
        [{"id": "eff:Plundered Advantage", "on": "shield_broken",
          "do": [{"mod": {"L1": 15, "basic_speed": 10, "for": 5}}]}],
    ),
    "Keen Opportunist": _dao_eff(
        "tuoc_doat",
        "+8% crit chance.",
        [{"id": "eff:Keen Opportunist", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Nimble Step": _dao_eff(
        "tuoc_doat",
        "+6% evade.",
        [{"id": "eff:Nimble Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Life-and-Qi Seizure": _dao_eff(
        "tuoc_doat",
        "Your hits leech 6% of damage dealt as health and deal +15% more damage against unshielded foes.",
        [
            {"id": "eff:Life-and-Qi Seizure leech", "on": "always",
             "do": [{"mod": {"leech_hp": 6}}]},
            {"id": "eff:Life-and-Qi Seizure dmg", "on": "always",
             "if": [{"read": "foe.ward_share", "op": "<=", "value": 0}],
             "do": [{"mod": {"dmg_more": 15}}]},
        ],
    ),
    "Vital Leech": _dao_eff(
        "tuoc_doat",
        "Gain 5% health leech on hits.",
        [{"id": "eff:Vital Leech", "on": "always", "do": [{"mod": {"leech_hp": 5}}]}],
    ),
    "Vein Siphon": _dao_eff(
        "tuoc_doat",
        "+10% attack power.",
        [{"id": "eff:Vein Siphon", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "All Wards Stripped to Void": _dao_eff(
        "tuoc_doat",
        "Your hits sweep wards, strip 1 buff on crit, and gain +30% ward bypass.",
        [
            {"id": "eff:All Wards Stripped to Void mod", "on": "always",
             "do": [{"mod": {"sweep_wards": True, "bypass": 30}}]},
            {"id": "eff:All Wards Stripped to Void strip", "on": "crit",
             "do": [{"strip": {"target": "foe", "count": 1}}]},
        ],
    ),
    "Devour the Qi Sea": _dao_eff(
        "tuoc_doat",
        "Every hit burns 4% of the foe's max linh lực and restores 3% of your max linh lực; deal +20% damage to foes below 30% linh lực.",
        [
            {"id": "eff:Devour the Qi Sea burn", "on": "hit_landed", "limit": {"cooldown": 1.0},
             "do": [{"burn_qi": {"target": "foe", "pct_max": 4}},
                    {"gain_qi": {"pct_max": 3}}]},
            {"id": "eff:Devour the Qi Sea dmg", "on": "always",
             "if": [{"read": "foe.qi_share", "op": "<=", "value": 0.30}],
             "do": [{"mod": {"dmg_more": 20}}]},
        ],
    ),
    "Plunder Heaven and Earth": _dao_eff(
        "tuoc_doat",
        "When you strip a buff or break the foe's shield, immediately fire a free plunder strike (c_trig 0.45) and steal 6% of their max health as healing.",
        [{"id": "eff:Plunder Heaven and Earth", "on": "shield_broken",
          "do": [{"free_hit": {"c_trig": 0.45}},
                 {"heal": {"pct_max": 6}}]}],
    ),

    # === 278. bao_ho ===
    "Unbreakable Sanctuary": _dao_eff(
        "bao_ho",
        "Your ward shields do not wear down naturally and retain a minimum floor of 20% shield strength.",
        [{"id": "eff:Unbreakable Sanctuary", "on": "always",
          "do": [{"mod": {"shield_no_wear": True, "shield_floor": 20}}]}],
    ),
    "Reinforce the Ward": _dao_eff(
        "bao_ho",
        "+12% ward efficiency.",
        [{"id": "eff:Reinforce the Ward", "on": "always", "do": [{"mod": {"ward_pct": 12}}]}],
    ),
    "Sturdy Shell": _dao_eff(
        "bao_ho",
        "+10% body shield.",
        [{"id": "eff:Sturdy Shell", "on": "always", "do": [{"mod": {"L4": 10}}]}],
    ),
    "Overflow-to-Ward": _dao_eff(
        "bao_ho",
        "Whenever your healing overflows, convert the excess into a ward shield (up to 15% of max health, once per 1.5 s).",
        [{"id": "eff:Overflow-to-Ward", "on": "heal_overflow", "limit": {"cooldown": 1.5},
          "do": [{"shield": {"pct_max_hp": 10}}]}],
    ),
    "Gentle Mending": _dao_eff(
        "bao_ho",
        "+10% healing effectiveness.",
        [{"id": "eff:Gentle Mending", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Smooth Recovery": _dao_eff(
        "bao_ho",
        "+10% healing received.",
        [{"id": "eff:Smooth Recovery", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Steadfast Shield-Hold": _dao_eff(
        "bao_ho",
        "Your shields hold firm against heavy blows (+18% shield hold) and reduce incoming damage by 10% while shielded.",
        [
            {"id": "eff:Steadfast Shield-Hold hold", "on": "always",
             "do": [{"mod": {"shield_hold": 18}}]},
            {"id": "eff:Steadfast Shield-Hold dmg", "on": "always",
             "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
             "do": [{"mod": {"dampen_taken": 10}}]},
        ],
    ),
    "Golden Buckler": _dao_eff(
        "bao_ho",
        "+10% block rating.",
        [{"id": "eff:Golden Buckler", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Spirit Mail": _dao_eff(
        "bao_ho",
        "+10% all resistances.",
        [{"id": "eff:Spirit Mail", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Sanctuary Renewal": _dao_eff(
        "bao_ho",
        "Every 4 s, restore 3% of max health and refresh 5% of max health as a ward shield.",
        [{"id": "eff:Sanctuary Renewal", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"heal": {"pct_max": 3}},
                 {"shield": {"pct_max_hp": 5}}]}],
    ),
    "Sound Constitution": _dao_eff(
        "bao_ho",
        "+10% max health.",
        [{"id": "eff:Sound Constitution", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Sheltered Companion": _world_eff(
        "bao_ho",
        "+12% companion health.",
        "spirit_beast",
    ),
    "Serene Cleansing Dome": _dao_eff(
        "bao_ho",
        "When your ward absorbs damage, cleanse 1 debuff (once per 4 s) and gain +10% all resistances for 3 s.",
        [{"id": "eff:Serene Cleansing Dome", "on": "ward_absorbed", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"count": 1}},
                 {"mod": {"resist": 10, "for": 3}}]}],
    ),
    "Protective Talisman": _dao_eff(
        "bao_ho",
        "+10% defense.",
        [{"id": "eff:Protective Talisman", "on": "always", "do": [{"mod": {"L2": 10}}]}],
    ),
    "Quiet Sanctuary": _world_eff(
        "bao_ho",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Impervious Golden Sanctuary": _dao_eff(
        "bao_ho",
        "Your ward shields gain +30% efficiency, never wear down, and cap incoming single-hit damage at 25% of your max health.",
        [{"id": "eff:Impervious Golden Sanctuary", "on": "always",
          "do": [{"mod": {"ward_pct": 30, "shield_no_wear": True, "max_hit_hp_share": 25}}]}],
    ),
    "Sweet-Dew Overflow Bastion": _dao_eff(
        "bao_ho",
        "All healing you receive is increased by 25%, and every heal overflow grants both a ward shield and +12% all resistances for 4 s.",
        [
            {"id": "eff:Sweet-Dew Overflow Bastion heal", "on": "always",
             "do": [{"mod": {"heal_taken": 25}}]},
            {"id": "eff:Sweet-Dew Overflow Bastion ward", "on": "heal_overflow", "limit": {"cooldown": 2.0},
             "do": [{"shield": {"pct_max_hp": 12}},
                    {"mod": {"resist": 12, "for": 4}}]},
        ],
    ),
    "Guardian of the Sacred Sanctuary": _dao_eff(
        "bao_ho",
        "At fight start, raise a sanctuary shield equal to 25% of your max health; while shielded, you cannot be brought down below 1 health (once per fight).",
        [
            {"id": "eff:Guardian of the Sacred Sanctuary start", "on": "fight_start",
             "do": [{"shield": {"pct_max_hp": 25}}]},
            {"id": "eff:Guardian of the Sacred Sanctuary down", "on": "down", "limit": {"per_fight": 1},
             "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
             "do": [{"refuse_down": {"heal_pct": 15}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "sat_luc": {
        "name": "Sát Lục Đạo",
        "title": "Sát Ý Thành Luật",
        "gloss": "Đạo của Sát Lục",
        "summary": "Sát khí dâng trào theo từng nhịp xuất huyết, đòn thương tích và thế chém kết liễu.",
    },
    "hinh_phat": {
        "name": "Hình Phạt Đạo",
        "title": "Thiên Luật Trừng Giới",
        "gloss": "Đạo của Hình Phạt",
        "summary": "Thiên luật phản chấn, trừng phạt kẻ địch hồi phục quá mức, bạo kích hoặc thi triển pháp quyết.",
    },
    "phong_an": {
        "name": "Phong Ấn Đạo",
        "title": "Vạn Pháp Giai Phong",
        "gloss": "Đạo của Phong Ấn",
        "summary": "Chồng tầng phong ấn để khóa linh lực, bế kinh mạch và trấn áp pháp quyết đối phương.",
    },
    "thue_cost": {
        "name": "Chế Hành Đạo",
        "title": "Dĩ Chế Ngự Động",
        "gloss": "Đạo của Chế Hành",
        "summary": "Đánh thuế linh lực lên mỗi chiêu thức của địch, rút cạn nguồn khí và phản chấn khi kiệt lực.",
    },
    "tuyet_doi": {
        "name": "Tuyệt Đối Đạo",
        "title": "Nhất Ngôn Thành Pháp",
        "gloss": "Đạo của Tuyệt Đối",
        "summary": "Khoảnh khắc sắc lệnh bất di: chắc chắn bạo kích, xuyên qua đỡ gạt và không thể né tránh.",
    },
    "nghich_chuyen": {
        "name": "Nghịch Chuyển Đạo",
        "title": "Đảo Nghịch Càn Khôn",
        "gloss": "Đạo của Nghịch Chuyển",
        "summary": "Đẩy trả bất lợi về phía kẻ thi triển và chuyển hóa sát thương theo nhịp thành sinh lực.",
    },
    "tuoc_doat": {
        "name": "Tước Đoạt Đạo",
        "title": "Đoạt Khí Phá Tráo",
        "gloss": "Đạo của Tước Đoạt",
        "summary": "Xé bỏ hộ tráo, tước tầng tăng cường, hút cạn linh lực và bóp nghẹt nguồn hồi phục của địch.",
    },
    "bao_ho": {
        "name": "Bảo Hộ Đạo",
        "title": "Thánh Vực Bất Xâm",
        "gloss": "Đạo của Bảo Hộ",
        "summary": "Kết giới hộ thuẫn bất hoại, giữ vững tầng chắn và chuyển hóa lượng trị liệu dư thành hộ tráo.",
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
    # sat_luc
    "Blood-Edge Opening": {"name": "Huyết Đao Khai Sát", "summary": "Đòn đánh gây 1 tầng Xuất Huyết trong 4 giây (tối đa mỗi 1,2 giây) và tăng 10% sát thương lên mục tiêu đang xuất huyết."},
    "Blood-Stained Edge": {"name": "Mũi Đao Thấm Máu", "summary": "Tăng 10% công kích."},
    "Tear the Wound": {"name": "Xé Vết Thương", "summary": "Tăng 10% xuyên thủng."},
    "Press the Wounded": {"name": "Thừa Thắng Truy Sát", "summary": "Khi bản thân bị thương hoặc địch dưới 50% sinh lực, tăng 18% tỷ lệ bạo kích và 20% sát thương bạo kích."},
    "Slaughter-Edge Aim": {"name": "Nhìn Thấu Sơ Hở", "summary": "Tăng 10% độ chính xác."},
    "Bloodhound": {"name": "Săn Đuổi", "summary": "Tăng 12% sát thương bạo kích."},
    "Crimson Tide Surge": {"name": "Huyết Triều Cổ Động", "summary": "Mỗi lần Xuất Huyết của bạn nhảy nhịp trên địch, nhận 1 tầng Sát Ý (tối đa 8); mỗi tầng tăng 4% công kích và 3% tốc độ đánh thường."},
    "Blood-Fed Blade": {"name": "Hút Máu Dưỡng Đao", "summary": "Sát thương Xuất Huyết gây ra hồi phục cho bạn 15% lượng sát thương đó."},
    "Bloodthirst": {"name": "Khát Máu", "summary": "Tăng 8% tốc độ đánh thường."},
    "Unstoppable Carnage": {"name": "Sát Thế Vô Hạn", "summary": "Khi hạ gục hoặc khi địch xuống dưới 30% sinh lực, tăng 20% sát thương và 15% tốc độ đánh thường trong phần còn lại của trận đấu."},
    "Battlefield Dread": {"name": "Trấn Áp Chiến Trường", "summary": "Bạo kích gây 1 tầng Kinh Sợ trong 3 giây (tối đa mỗi 2 giây)."},
    "Ruthless Toll": {"name": "Tàn Sát", "summary": "Tăng 8% chiến lợi phẩm thu được từ kẻ địch bị đánh bại."},
    "Crimson Execution": {"name": "Tử Tuyệt Tuyên Cáo", "summary": "Bạo kích lên địch có từ 3 tầng Xuất Huyết gây 1 tầng Sơ Hở trong 3 giây và kích hoạt thêm một đòn đánh phụ (tối đa mỗi 2 giây)."},
    "Merciless": {"name": "Tàn Nhẫn", "summary": "Tăng 15% sát thương bạo kích."},
    "Cold Slaughter Mind": {"name": "Sát Tâm Bất Động", "summary": "Tăng 10% kháng tâm ma."},
    "Boundless Sea of Slaughter": {"name": "Huyết Hải Vô Biên", "summary": "Khi đạt 8 tầng Sát Ý, đòn đánh gây thêm 25% sát thương và hút 12% sát thương thành sinh lực."},
    "Law of Absolute Slaughter": {"name": "Sát Lục Pháp Tắc", "summary": "Mỗi lần bạo kích, gây thêm 2 tầng Xuất Huyết và tăng 15% sát thương cho đòn kế tiếp."},
    "One Thought Execution": {"name": "Nhất Niệm Tru Tâm", "summary": "Đối với địch dưới 35% sinh lực, đòn đánh bỏ qua đỡ gạt và tăng 30% sát thương bạo kích."},

    # hinh_phat
    "Heavenly Indictment": {"name": "Thiên Luật Định Tội", "summary": "Khi địch thi triển pháp quyết hoặc bạo kích, nhận 1 tầng Tội Án (tối đa 6); mỗi tầng tăng 5% công kích và 4% phòng ngự."},
    "All-Seeing Law": {"name": "Mắt Trời Không Lọt", "summary": "Tăng 12% độ chính xác."},
    "Righteous Bearing": {"name": "Chính Khí", "summary": "Tăng 8% phòng ngự."},
    "Backlash of Excess": {"name": "Phạt Pháp Phản Chấn", "summary": "Khi địch thi triển pháp quyết, phản lại 18% công kích thành sát thương trừng phạt (tối đa mỗi 1,5 giây) và gây 1 tầng Áp Bức."},
    "Trim the Surplus": {"name": "Cắt Bớt Dư Thừa", "summary": "Tăng 10% mọi kháng tính."},
    "Curb Excess": {"name": "Khắc Chế Tà Khí", "summary": "Tăng 10% kháng thần hồn."},
    "Punish the Mending": {"name": "Thiên Phạt Đoạt Hồi", "summary": "Khi địch thi triển pháp quyết lúc sinh lực còn cao, tung một đòn phản phạt phụ (tối đa mỗi 1,5 giây) và gây 1 tầng Khô Héo trong 4 giây."},
    "Unforgiven": {"name": "Trọng Tội Khó Tha", "summary": "Đòn đánh gây 1 tầng Phá Giáp trong 3 giây (tối đa mỗi 2 giây)."},
    "Law Over Time": {"name": "Kháng Thời Hạn", "summary": "Tăng 10% kháng thời hạn."},
    "Iron-Law Retribution": {"name": "Thiết Luật Phản Phạt", "summary": "Khi đỡ gạt thành công, phản lại 25% sát thương nhận vào và nhận 1 tầng Tội Án (tối đa mỗi 1 giây)."},
    "Shield of Equity": {"name": "Thuẫn Công Chính", "summary": "Tăng 10% chỉ số đỡ gạt."},
    "Unbending Will": {"name": "Tâm Bất Khuất", "summary": "Tăng 12% kháng tâm ma."},
    "Heavenly Verdict": {"name": "Thiên Uy Giáng Phạt", "summary": "Khi đủ 6 tầng Tội Án, tiêu hao để tung đòn phán quyết phụ và gây 1 tầng Tê Liệt trong 2 giây."},
    "Sect Authority": {"name": "Uy Tín Tông Môn", "summary": "Tăng 10% thu nhập từ nhiệm vụ."},
    "Righteous Soul-Guard": {"name": "Hộ Hồn Chính Khí", "summary": "Tăng 10% kháng thần hồn."},
    "Absolute Backlash Decree": {"name": "Thiên Hình Phản Chấn", "summary": "Mỗi khi địch thi triển pháp quyết hoặc bạo kích, lập tức tung một đòn phản kích phụ (tối đa mỗi 1,2 giây)."},
    "Sanction of Zero Recovery": {"name": "Hình Luật Tuyệt Hồi", "summary": "Địch mang từ 2 trạng thái bất lợi trở lên phải chịu thêm 20% sát thương từ đòn đánh của bạn."},
    "Nine-Heaven Execution Tripod": {"name": "Cửu Thiên Hình Đỉnh", "summary": "Tội Án tích tối đa 10 tầng; khi có từ 5 tầng trở lên, đòn đánh kích hoạt phán quyết phụ mà không tiêu hao tầng (tối đa mỗi 2 giây)."},

    # phong_an
    "Ten-Direction Seal": {"name": "Thập Phương Phong Ấn", "summary": "Mỗi đòn trúng tích 1 tầng Ấn Ký (tối đa 5); đủ 5 tầng sẽ tiêu hao để phong bế linh lực địch trong 2,5 giây."},
    "Nimble Mudra": {"name": "Ngón Tay Kết Ấn", "summary": "Tăng 8% tốc độ thi triển."},
    "Lock the Meridian": {"name": "Định Vị Khóa Mạch", "summary": "Tăng 12% độ chính xác."},
    "Meridian-Locking Seal": {"name": "Tỏa Kinh Đoạn Mạch", "summary": "Pháp quyết gây 1 tầng Phong Bế Kinh Mạch trong 2,5 giây (tối đa mỗi 3 giây)."},
    "Prolonged Seal": {"name": "Kéo Dài Phong Ấn", "summary": "Tăng 12% thời gian hiệu lực trạng thái."},
    "Seal the Breath": {"name": "Khóa Linh Khí", "summary": "Đòn đánh gây 1 tầng Ngưng Trệ trong 3 giây (tối đa mỗi 2 giây)."},
    "Silence-Seal Edict": {"name": "Tịch Thanh Cấm Ngôn", "summary": "Khi địch có từ 2 trạng thái bất lợi, pháp quyết kế tiếp gây Trầm Mặc trong 2 giây (tối đa mỗi 4 giây)."},
    "Quiet Mind": {"name": "Tâm Tĩnh Vô Âm", "summary": "Tăng 10% kháng trạng thái."},
    "Choke the Chant": {"name": "Đè Nén Khẩu Quyết", "summary": "Tăng 10% độ chính xác."},
    "Layered Seal Ward": {"name": "Trùng Điệp Phong Cấm", "summary": "Khi địch đang bị Phong Bế Linh Lực, Phong Bế Kinh Mạch hoặc Trầm Mặc, bạn giảm 15% sát thương nhận vào và tăng 10% mọi kháng tính."},
    "Seal Shell": {"name": "Lớp Ấn Bảo Hộ", "summary": "Tăng 8% phòng ngự."},
    "Ancient Seal Talisman": {"name": "Phù Ấn Cổ", "summary": "Tăng 10% uy lực phù chú."},
    "Undying Seal Script": {"name": "Phong Ấn Bất Phá", "summary": "Tăng 20% thời gian hiệu lực của các trạng thái bạn gây ra."},
    "Deeply Etched": {"name": "Khắc Ấn Sâu", "summary": "Tăng 12% thời gian duy trì tầng hiệu ứng."},
    "Seal the Vault": {"name": "Giữ Chặt Bí Cảnh", "summary": "Tăng 10% uy lực trận pháp."},
    "Threefold Absolute Seal": {"name": "Tam Ấn Hợp Nhất", "summary": "Khi đủ 5 tầng Ấn Ký, đồng thời gây Phong Bế Linh Lực, Phong Bế Kinh Mạch và Trầm Mặc trong 2 giây (tối đa mỗi 6 giây)."},
    "Ten Thousand Meridians Locked": {"name": "Vạn Mạch Giai Phong", "summary": "Địch đang bị Phong Bế Kinh Mạch phải chịu thêm 20% sát thương từ đòn đánh của bạn."},
    "Primordial Heaven-Sealing Stamp": {"name": "Thái Cổ Phong Thiên Ấn", "summary": "Khi vào trận, lập tức phong bế linh lực địch 2 giây và nhận hộ tráo bằng 15% sinh lực tối đa."},

    # thue_cost
    "Heavy Cast Levy": {"name": "Pháp Thuế Nặng Nề", "summary": "Khi địch thi triển pháp quyết, thiêu đốt 4% linh lực tối đa của địch và gây 1 tầng Loạn Khí trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Lean Expenditure": {"name": "Giảm Hao Tổn", "summary": "Giảm 8% tiêu hao linh lực của pháp quyết."},
    "Qi Quota": {"name": "Định Mức Linh Lực", "summary": "Tăng 10% linh lực tối đa."},
    "Tax-Fed Restoration": {"name": "Thuế Chuyển Bồi Nguyên", "summary": "Khi địch chịu chi phí phụ trội hoặc bị hút linh lực, hồi phục 3% linh lực tối đa cho bạn (tối đa mỗi 1,2 giây)."},
    "Dry the Spring": {"name": "Hút Cạn Suối Nguồn", "summary": "Tăng 10% mọi kháng tính."},
    "Qi Reservoir": {"name": "Kho Dự Trữ", "summary": "Tăng 12% linh lực tối đa."},
    "Deep Qi Sea": {"name": "Khí Hải Sâu Rộng", "summary": "Tăng 10% hồi phục linh lực."},
    "Press the Vein": {"name": "Đè Nén Linh Mạch", "summary": "Đòn đánh gây 1 tầng Thở Dốc trong 3 giây (tối đa mỗi 2 giây)."},
    "Exhaustion Backlash": {"name": "Kiệt Lực Phản Chấn", "summary": "Khi địch chịu chi phí phụ trội, tung một đòn phản chấn phụ (tối đa mỗi 1,8 giây)."},
    "Taxing Guard": {"name": "Chắn Đòn Hao Khí", "summary": "Tăng 10% chỉ số đỡ gạt."},
    "Exact Ledger": {"name": "Tính Toán Chuẩn Xác", "summary": "Tăng 8% lợi nhuận giao dịch và nhiệm vụ."},
    "Check-and-Bind": {"name": "Chế Hành Tỏa Khí", "summary": "Khi địch còn dưới 50% linh lực, bạn giảm 15% sát thương nhận vào và gây thêm 15% sát thương."},
    "Steady Scale": {"name": "Vững Như Bàn Cân", "summary": "Tăng 10% mọi kháng tính."},
    "Control the Pace": {"name": "Kiểm Soát Tiết Tấu", "summary": "Tăng 10% kháng thời hạn."},
    "Tribute of Ten Thousand Arts": {"name": "Vạn Pháp Triều Cống", "summary": "Mỗi 2 pháp quyết địch thi triển giúp bạn tăng 12% tốc độ thi triển và 10% phòng ngự (tối đa 3 tầng)."},
    "Measured Stream": {"name": "Dòng Chảy Điều Độ", "summary": "Giảm 10% tiêu hao linh lực của pháp quyết."},
    "Inescapable Heavenly Levy": {"name": "Thiên Thuế Vô Miễn", "summary": "Mỗi pháp quyết địch thi triển tự thiêu đốt 8% linh lực tối đa của họ và phản lại 12% sát thương."},
    "Law of the Dry Well": {"name": "Khô Kiệt Chi Luật", "summary": "Khi địch dưới 40% linh lực, đòn đánh gây thêm 25% sát thương và mỗi 5 giây gây 1 tầng Phong Bế Linh Lực."},
    "Absolute Equilibrium Check": {"name": "Chế Hành Tuyệt Đối", "summary": "Khi linh lực của bạn từ 50% trở lên, giảm 20% sát thương nhận vào và tăng 20% hồi phục linh lực."},

    # tuyet_doi
    "Decree of No Evasion": {"name": "Bất Khả Né Tránh", "summary": "Mỗi đòn đánh thứ 4 không thể bị né tránh, bỏ qua đỡ gạt và gây thêm 15% sát thương."},
    "Unblinking Eye": {"name": "Mắt Định Mệnh", "summary": "Tăng 15% độ chính xác."},
    "Straight to the Core": {"name": "Đâm Thẳng Trung Tâm", "summary": "Tăng 10% xuyên thủng."},
    "Window of Certain Crit": {"name": "Tất Bạo Chi Chuẩn", "summary": "Mỗi đòn đánh thứ 5 chắc chắn bạo kích và tăng 25% sát thương bạo kích."},
    "Crit Cadence": {"name": "Nhịp Bạo Kích", "summary": "Tăng 8% tỷ lệ bạo kích."},
    "Weight of Decree": {"name": "Sức Nặng Tuyên Cáo", "summary": "Tăng 15% sát thương bạo kích."},
    "Decree of Shattered Guard": {"name": "Phá Giáp Tuyệt Đối", "summary": "Pháp quyết bỏ qua đỡ gạt và tăng 20% xuyên giáp."},
    "No Guard Holds": {"name": "Không Ngại Phòng Ngự", "summary": "Tăng 12% xuyên giáp."},
    "Direct Breach": {"name": "Xuyên Thẳng Mục Tiêu", "summary": "Tăng 10% công kích."},
    "Unmoved Decree": {"name": "Ý Chí Bất Di", "summary": "Khi sinh lực trên 50%, miễn nhiễm đẩy lùi nhịp và tăng 12% tốc độ thi triển."},
    "Bedrock Mind": {"name": "Tâm Như Bàn Thạch", "summary": "Tăng 12% kháng tâm ma."},
    "Instant Edict": {"name": "Lệnh Truyền Tức Thì", "summary": "Tăng 8% tốc độ thi triển."},
    "Absolute Proclamation": {"name": "Tuyệt Đối Tuyên Phán", "summary": "Khi thi triển pháp quyết, đòn đánh kế tiếp chắc chắn bạo kích và không thể bị né tránh."},
    "Absolute Poise": {"name": "Khí Phách Tôn Nghiêm", "summary": "Tăng 10% ngộ tính khi đột phá."},
    "Clean Cut": {"name": "Chém Dứt Khoát", "summary": "Tăng 12% sát thương bạo kích."},
    "Inviolable Decree": {"name": "Bất Khả Vi Phạm", "summary": "Mọi đòn đánh của bạn không thể bị né tránh và bỏ qua đỡ gạt."},
    "Absolute Certainty of Crit": {"name": "Tuyệt Đối Tất Bạo", "summary": "Mỗi đòn đánh thứ 3 chắc chắn bạo kích và tăng 25% sát thương bạo kích."},
    "One Word Breaks Ten Thousand Laws": {"name": "Nhất Ngôn Phá Vạn Pháp", "summary": "Đòn đánh bỏ qua giảm sát thương của địch và bỏ qua thêm 25% hộ thuẫn."},

    # nghich_chuyen
    "Transfer the Affliction": {"name": "Di Hoa Tiếp Mộc", "summary": "Mỗi 6 giây, nếu mang từ 2 trạng thái bất lợi trở lên, đẩy 1 trạng thái sang địch và hồi 4% sinh lực tối đa."},
    "Deflect Curse": {"name": "Đẩy Bất Lợi", "summary": "Tăng 10% kháng trạng thái."},
    "Calm Inversion": {"name": "Tĩnh Tâm Đảo Khí", "summary": "Tăng 10% mọi kháng tính."},
    "Reversal Counter": {"name": "Nghịch Mệnh Phản Kích", "summary": "Khi bị đánh lúc dưới 50% sinh lực, tăng 15% công kích và 10% né tránh trong 4 giây (tối đa mỗi 3 giây)."},
    "Turn Peril": {"name": "Chuyển Nguy Thành An", "summary": "Tăng 6% né tránh."},
    "Counter-Current": {"name": "Nghịch Khí", "summary": "Tăng 10% công kích."},
    "Curse Inversion": {"name": "Nghịch Chuyển Chú Nguyền", "summary": "Phản lại 30% lời nguyền và 20% sát thương thần hồn lên kẻ thi triển."},
    "Reflected Soul": {"name": "Hồn Gương", "summary": "Tăng 12% kháng thần hồn."},
    "Untainted Reflection": {"name": "Tâm Bất Nhiễm", "summary": "Tăng 10% kháng tâm ma."},
    "Poison to Medicine": {"name": "Độc Hóa Linh Đan", "summary": "Chuyển 35% sát thương theo nhịp nhận vào thành trị liệu và hồi 2% sinh lực mỗi khi thanh tẩy."},
    "Neutralize Venom": {"name": "Hóa Giải Độc Tính", "summary": "Tăng 10% hiệu quả đan dược."},
    "Inverse Vitality": {"name": "Dưỡng Sinh Nghịch", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Polar Inversion": {"name": "Đảo Cực Càn Khôn", "summary": "Khi địch thi triển pháp quyết, tăng 15% tốc độ thi triển trong 4 giây và tung một đòn đánh phụ (tối đa mỗi 3 giây)."},
    "Swift Reversal": {"name": "Lật Thế Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Poise in Chaos": {"name": "Đứng Vững Trong Loạn", "summary": "Tăng 8% phòng ngự."},
    "Ten Thousand Ills Returned": {"name": "Vạn Ách Quy Nguyên", "summary": "Mỗi 4 giây, đẩy tối đa 2 trạng thái bất lợi sang địch và gây thêm 10% sát thương với mỗi bất lợi trên địch."},
    "Inverted Mirror of Heaven": {"name": "Âm Dương Đảo Ảnh", "summary": "Phản lại 50% lời nguyền và 35% sát thương thần hồn về phía kẻ thi triển."},
    "Defy and Invert Fate": {"name": "Nghịch Thiên Cải Mệnh", "summary": "Khi sắp gục ngã, một lần mỗi trận từ chối bại trận, đẩy toàn bộ bất lợi sang địch và hồi 20% sinh lực."},

    # tuoc_doat
    "Ward-Stripping Decree": {"name": "Tước Tráo Đoạt Thuẫn", "summary": "Đòn đánh bỏ qua thêm 20% hộ thuẫn và tước 1 tầng tăng cường của địch (tối đa mỗi 2 giây)."},
    "Pierce the Barrier": {"name": "Đâm Xuyên Tráo", "summary": "Tăng 10% xuyên thủng."},
    "Strip the Guard": {"name": "Gỡ Lớp Hộ Thân", "summary": "Tăng 10% xuyên giáp."},
    "Qi-Draining Strike": {"name": "Thực Khí Đoạt Nguyên", "summary": "Đòn đánh thiêu đốt 2,5% linh lực tối đa của địch và hồi lại cho bạn 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Drop-by-Drop Drain": {"name": "Đoạt Khí Từng Giọt", "summary": "Hút 4% sát thương gây ra thành linh lực."},
    "Captured Qi": {"name": "Kho Linh Khí", "summary": "Tăng 10% linh lực tối đa."},
    "Starve the Source": {"name": "Tuyệt Dưỡng Khô Khí", "summary": "Bạo kích gây 1 tầng Hộ Tráo Rò Rỉ và 1 tầng Ăn Mòn trong 4 giây (tối đa mỗi 1,5 giây)."},
    "Seize the Edge": {"name": "Cướp Cơ Hội", "summary": "Tăng 10% độ chính xác."},
    "Loot Seizure": {"name": "Đoạt Tài Bảo", "summary": "Tăng 10% chiến lợi phẩm thu được từ kẻ địch."},
    "Plundered Advantage": {"name": "Tước Sạch Lợi Thế", "summary": "Mỗi khi phá vỡ hộ thuẫn của địch, tăng 15% công kích và 10% tốc độ đánh thường trong 5 giây."},
    "Keen Opportunist": {"name": "Nhạy Bén Sơ Hở", "summary": "Tăng 8% tỷ lệ bạo kích."},
    "Nimble Step": {"name": "Bước Chân Trộm Khí", "summary": "Tăng 6% né tránh."},
    "Life-and-Qi Seizure": {"name": "Đoạt Mệnh Tước Khí", "summary": "Đòn đánh hút 6% sát thương thành sinh lực và gây thêm 15% sát thương lên địch không có hộ thuẫn."},
    "Vital Leech": {"name": "Cướp Sinh Lực", "summary": "Hút 5% sát thương gây ra thành sinh lực."},
    "Vein Siphon": {"name": "Phá Mạch Hút Huyết", "summary": "Tăng 10% công kích."},
    "All Wards Stripped to Void": {"name": "Vạn Tráo Giai Không", "summary": "Đòn đánh quét sạch hộ tráo, tước 1 tầng tăng cường khi bạo kích và bỏ qua thêm 30% hộ thuẫn."},
    "Devour the Qi Sea": {"name": "Thôn Phệ Linh Hải", "summary": "Đòn đánh đốt 4% linh lực tối đa của địch và hồi 3% linh lực tối đa cho bạn; gây thêm 20% sát thương lên địch dưới 30% linh lực."},
    "Plunder Heaven and Earth": {"name": "Tước Đoạt Thiên Địa", "summary": "Khi phá vỡ hộ thuẫn của địch, lập tức tung một đòn đánh phụ và hồi 6% sinh lực tối đa."},

    # bao_ho
    "Unbreakable Sanctuary": {"name": "Thánh Vực Bất Hoại", "summary": "Hộ tráo không tự hao mòn theo thời gian và luôn giữ mức sàn tối thiểu 20% sức bền."},
    "Reinforce the Ward": {"name": "Gia Cố Kết Giới", "summary": "Tăng 12% hiệu suất hộ tráo."},
    "Sturdy Shell": {"name": "Thân Giáp Kiên Cố", "summary": "Tăng 10% hộ thể."},
    "Overflow-to-Ward": {"name": "Dư Trị Hóa Thuẫn", "summary": "Khi lượng trị liệu vượt mức tối đa, chuyển phần dư thành hộ tráo bằng 10% sinh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Gentle Mending": {"name": "Dưỡng Sinh Miên Mật", "summary": "Tăng 10% hiệu quả trị liệu."},
    "Smooth Recovery": {"name": "Thuận Mạch Hồi Phục", "summary": "Tăng 10% lượng trị liệu nhận vào."},
    "Steadfast Shield-Hold": {"name": "Thuẫn Cố Hộ Tâm", "summary": "Tăng 18% độ bền hộ thuẫn và giảm 10% sát thương nhận vào khi đang có hộ tráo."},
    "Golden Buckler": {"name": "Khiên Vàng", "summary": "Tăng 10% chỉ số đỡ gạt."},
    "Spirit Mail": {"name": "Áo Giáp Linh Lực", "summary": "Tăng 10% mọi kháng tính."},
    "Sanctuary Renewal": {"name": "Từ Bi Hộ Trì", "summary": "Mỗi 4 giây, hồi 3% sinh lực tối đa và bổ sung hộ tráo bằng 5% sinh lực tối đa."},
    "Sound Constitution": {"name": "Thể Phách Khỏe Mạnh", "summary": "Tăng 10% sinh lực tối đa."},
    "Sheltered Companion": {"name": "Linh Thú Bình An", "summary": "Tăng 12% sinh lực cho linh thú đồng hành."},
    "Serene Cleansing Dome": {"name": "Bình An Kết Giới", "summary": "Khi hộ tráo hấp thụ sát thương, thanh tẩy 1 trạng thái bất lợi (tối đa mỗi 4 giây) và tăng 10% mọi kháng tính trong 3 giây."},
    "Protective Talisman": {"name": "Hộ Mệnh Phù", "summary": "Tăng 10% phòng ngự."},
    "Quiet Sanctuary": {"name": "Đạo Tràng Tĩnh Lặng", "summary": "Tăng 10% kháng tâm ma."},
    "Impervious Golden Sanctuary": {"name": "Kim Chung Bất Hoại Tráo", "summary": "Tăng 30% hiệu suất hộ tráo, không tự hao mòn và giới hạn sát thương mỗi đòn nhận vào tối đa 25% sinh lực tối đa."},
    "Sweet-Dew Overflow Bastion": {"name": "Cam Lộ Hải Tráo", "summary": "Tăng 25% lượng trị liệu nhận vào; mỗi lần trị liệu dư mức sẽ tạo hộ tráo và tăng 12% mọi kháng tính trong 4 giây."},
    "Guardian of the Sacred Sanctuary": {"name": "Thánh Vực Thủ Hộ Giả", "summary": "Khi vào trận, dựng hộ tráo bằng 25% sinh lực tối đa; khi còn hộ tráo, không thể bị hạ gục dưới 1 sinh lực (một lần mỗi trận)."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
