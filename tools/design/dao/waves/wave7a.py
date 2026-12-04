#!/usr/bin/env python3
"""Wave 7a modular Dao Way definitions (8 Arms Ways, docs 095-102).

Ways:
  1. con        — Côn Đạo (095-con.md)
  2. phu_axe    — Phủ Đạo (096-phu-axe.md)
  3. chuy       — Chùy Đạo (097-chuy.md)
  4. tien_whip  — Tiên Đạo (098-tien-whip.md)
  5. phien      — Phiến Đạo (099-phien.md)
  6. chi_finger — Chỉ Đạo (100-chi-finger.md)
  7. trao       — Trảo Đạo (101-trao.md)
  8. thuan_bash — Thuẫn Kích Đạo (102-thuan-bash.md)
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff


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
    # =========================================================================
    # 095. Côn Đạo — Way of the Staff
    # =========================================================================
    {
        "id": "con",
        "name": "Côn Đạo",
        "title": "Linh Côn Hoành Tảo",
        "gloss": "Way of the Staff",
        "summary": "Sweeping martial arcs, stagger and guard-break reach, and relentless multi-hit staff cadence.",
        "category": "arms",
        "accent": "#C89B54",
        "req": {},
        "silhouette": "sil_con",
        "road_name": "Linh Côn Lộ",
        "road_spec": [("attack_pct", ["weapon"], 2.0)],
        "start_name": "Kiến Côn Ý (Glimpse of the Sweeping Staff)",
        "theme_stats": [
            "attack_pct", "artifact_attack_pct", "basic_speed_pct", "art_speed_pct",
            "accuracy_pct", "block_rating", "resist_pen_pct", "crit_chance_pct",
        ],
        "facets": [
            {
                "id": "hoanh_con", "name": "Hoành Côn", "gloss": "Sweeping Staff",
                "small_name": "Côn Phong", "small": [("attack_pct", ["weapon"], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Hoành Tảo (Wide Sweep)", [("attack_pct", ["weapon"], 2.5)]),
                    ("Trường Ảnh (Long Shadow)", [("accuracy_pct", [], 2.5)]),
                    ("Phá Trận (Formation Break)", [("attack_pct", ["weapon"], 1.5), ("resist_pen_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Hoành Tảo Bát Phương (Eight-Direction Sweep)", "Eight-Direction Sweep", "major",
                             "Your weapon hits sweep all ward shields at 30% effectiveness and deal +15% more damage against foes with off_guard."),
                "minors": [
                    eff("Đầu Côn Khai Lộ (Opening Staff Arc)", "Opening Staff Arc", "minor",
                        "At fight start, gain +12% weapon attack and +10% accuracy for 6 s."),
                    eff("Côn Ảnh Liên Ba (Rippling Staff Shadow)", "Rippling Staff Shadow", "minor",
                        "Weapon hits apply off_guard for 3 s (once per 2 s)."),
                ],
            },
            {
                "id": "khieu_dat", "name": "Khiêu Đả", "gloss": "Stagger Strike",
                "small_name": "Khiêu Kích", "small": [("resist_pen_pct", ["physical"], 1.5), ("attack_pct", ["physical"], 1.5)],
                "notables": [
                    ("Khiêu Thế (Uplifting Flick)", [("resist_pen_pct", ["physical"], 2.5)]),
                    ("Đả Cốt (Bone Tap)", [("attack_pct", ["physical"], 2.5)]),
                    ("Chấn Thủ (Hand-Jarring Blow)", [("attack_pct", ["weapon"], 1.5), ("block_rating", [], 2.0)]),
                ],
                "major": eff("Đả Thảo Kinh Xà (Startling Stagger)", "Startling Stagger", "major",
                             "Your crits apply off_guard and weighed for 3 s, and deal +18% more damage to weighed foes."),
                "minors": [
                    eff("Phá Thủ Thế (Break the Guard)", "Break the Guard", "minor",
                        "Weapon hits against a blocking foe reduce their block effectiveness by +12% penetration for 3 s."),
                    eff("Kình Lực Đầu Côn (Tip-Weighted Force)", "Tip-Weighted Force", "minor",
                        "+10% physical penetration while wielding a weapon."),
                ],
            },
            {
                "id": "lien_hoan", "name": "Liên Hoàn", "gloss": "Multi-Hit Cadence",
                "small_name": "Liên Kích", "small": [("basic_speed_pct", [], 1.5), ("art_speed_pct", [], 1.0)],
                "notables": [
                    ("Tam Điệp Côn (Triple Staff Beat)", [("basic_speed_pct", [], 2.5)]),
                    ("Chuyển Cổ Tay (Wrist Snap)", [("art_speed_pct", [], 2.5)]),
                    ("Nhịp Không Dứt (Unbroken Rhythm)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Thất Kích (Sevenfold Staff Cadence)", "Sevenfold Staff Cadence", "major",
                             "Each weapon hit grants 1 Cadence (cap 6): +4% basic speed and +3% more damage per stack; resets after 4 s without hitting."),
                "minors": [
                    eff("Hồi Côn Tức Thì (Instant Staff Recovery)", "Instant Staff Recovery", "minor",
                        "Every 3rd basic hit grants +8% art speed for 3 s."),
                    eff("Luyện Côn Nhật Khóa (Daily Staff Drill)", "Daily Staff Drill", "minor",
                        "+6% training efficiency during seclusion drills."),
                ],
            },
            {
                "id": "truong_the", "name": "Trường Thế", "gloss": "Long Reach",
                "small_name": "Trường Côn", "small": [("artifact_attack_pct", ["weapon"], 1.5), ("attack_pct", ["weapon"], 1.5)],
                "notables": [
                    ("Nhất Thốn Trường (An Inch Longer)", [("artifact_attack_pct", ["weapon"], 2.5)]),
                    ("Tầm Xa Chế Địch (Outreach Control)", [("attack_pct", ["weapon"], 2.0), ("accuracy_pct", [], 1.0)]),
                    ("Linh Mộc Côn (Spirit-Wood Shaft)", [("artifact_attack_pct", ["weapon"], 1.5), ("block_rating", [], 2.0)]),
                ],
                "major": eff("Trường Côn Tiên Thủ (First-Reach Advantage)", "First-Reach Advantage", "major",
                             "For the first 8 s of combat, gain +20% basic speed, +15% accuracy, and +12% more damage."),
                "minors": [
                    eff("Giữ Khoảng Cách (Keep at Bay)", "Keep at Bay", "minor",
                        "When you land a hit, gain +8 block rating for 2.5 s."),
                    eff("Thế Côn Mở Đường (Path-Clearing Stance)", "Path-Clearing Stance", "minor",
                        "+5% travel speed on the world map."),
                ],
            },
            {
                "id": "dinh_phong", "name": "Định Phong", "gloss": "Staff Stillness",
                "small_name": "Định Thế", "small": [("block_rating", [], 2.0), ("crit_chance_pct", [], 1.0)],
                "notables": [
                    ("Hoành Côn Đỡ Đòn (Cross-Staff Parry)", [("block_rating", [], 3.0)]),
                    ("Tâm Tĩnh Thủ Vững (Calm Grip)", [("block_rating", [], 2.0), ("accuracy_pct", [], 1.5)]),
                    ("Phản Côn (Counter Swing)", [("crit_chance_pct", [], 2.0), ("attack_pct", ["weapon"], 1.5)]),
                ],
                "major": eff("Định Phong Tĩnh Lãng (Staff Calms the Gale)", "Staff Calms the Gale", "major",
                             "Blocking a hit grants +15% more damage on your next weapon hit within 3 s and restores 2% qi."),
                "minors": [
                    eff("Bát Phong Bất Động (Unmoved by Eight Winds)", "Unmoved by Eight Winds", "minor",
                        "+12 block rating while above 50% health."),
                    eff("Thu Côn Nhập Tĩnh (Sheathe the Staff)", "Sheathe the Staff", "minor",
                        "Gain +8% health regen for 4 s after blocking."),
                ],
            },
        ],
        "capstones": [
            cap("lien_hoan", "Liên Hoàn Toàn Phong (Whirlwind Staff Cadence)", "Whirlwind Staff Cadence", "keystone",
                "Every 4th weapon hit fires a bonus sweeping weapon hit (65% power); you take +10% more damage if you have not blocked recently.",
                "You take slightly more damage when caught unguarded"),
            cap("khieu_dat", "Hoành Tảo Thiên Quân (Heaven-Sweeping Reach)", "Heaven-Sweeping Reach", "keystone",
                "Your weapon hits sweep all ward shields and deal +25% more damage against off_guard or weighed foes; -15% evade.",
                "-15% evade"),
            cap("dinh_phong", "Định Hải Thần Châm (Unshaken Staff Anchor)", "Unshaken Staff Anchor", "keystone",
                "You stand unmoved with +30 block rating and +20% more damage; -20% evade.",
                "-20% evade"),
        ],
    },

    # =========================================================================
    # 096. Phủ Đạo — Way of the Great Axe
    # =========================================================================
    {
        "id": "phu_axe",
        "name": "Phủ Đạo",
        "title": "Khai Sơn Đại Phủ",
        "gloss": "Way of the Great Axe",
        "summary": "Heavy cleave buildup, shield and block shattering, and sundered physical impact.",
        "category": "arms",
        "accent": "#B84A39",
        "req": {},
        "silhouette": "sil_phu_axe",
        "road_name": "Khai Sơn Lộ",
        "road_spec": [("attack_pct", ["physical"], 2.0)],
        "start_name": "Kiến Phủ Ý (Glimpse of the Mountain-Splitting Axe)",
        "theme_stats": [
            "attack_pct", "crit_damage_pct", "resist_pen_pct", "artifact_attack_pct",
            "pierce_pct", "khi_huyet_pct", "crit_chance_pct", "block_rating",
        ],
        "facets": [
            {
                "id": "khai_son", "name": "Khai Sơn", "gloss": "Mountain Cleave",
                "small_name": "Trọng Phủ", "small": [("attack_pct", ["physical"], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Phủ Chém Ngang (Broad Cleave)", [("attack_pct", ["physical"], 2.5)]),
                    ("Lưỡi Nặng (Heavy Bit)", [("crit_damage_pct", [], 3.5)]),
                    ("Khai Thạch (Stone Splitter)", [("attack_pct", ["weapon"], 2.0), ("resist_pen_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Khai Sơn Đoạn Nhạc (Mountain-Cleaving Blow)", "Mountain-Cleaving Blow", "major",
                             "Your slow weapon arts deal +25% more damage and gain +15% crit damage."),
                "minors": [
                    eff("Đè Nặng (Crushing Heft)", "Crushing Heft", "minor",
                        "Weapon hits against foes above 65% health gain +12% more damage."),
                    eff("Rèn Lưỡi Đại Phủ (Honing the Great Bit)", "Honing the Great Bit", "minor",
                        "+8% refining success when forging heavy weapons."),
                ],
            },
            {
                "id": "pha_giap", "name": "Phá Giáp", "gloss": "Armor Sunder",
                "small_name": "Toái Giáp", "small": [("resist_pen_pct", ["physical"], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Nứt Giáp (Cracked Plate)", [("resist_pen_pct", ["physical"], 2.5)]),
                    ("Xuyên Thiết (Iron-Piercing Edge)", [("pierce_pct", [], 2.5)]),
                    ("Tổn Thương Sâu (Deep Gash)", [("resist_pen_pct", ["physical"], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Phủ Lạc Giáp Toái (Sundered Armor)", "Sundered Armor", "major",
                             "Your weapon crits apply sundered for 5 s, and you deal +20% more damage to sundered foes."),
                "minors": [
                    eff("Chẻ Đôi Hộ Thể (Split the Body Guard)", "Split the Body Guard", "minor",
                        "+14% physical penetration against sundered foes."),
                    eff("Vết Chém Sâu (Deep Cleave Mark)", "Deep Cleave Mark", "minor",
                        "Weapon hits extend sundered on the target (apply 1 stack, once per 3 s)."),
                ],
            },
            {
                "id": "trong_the", "name": "Trọng Thế", "gloss": "Heavy Momentum",
                "small_name": "Trọng Khí", "small": [("khi_huyet_pct", [], 1.0), ("attack_pct", ["weapon"], 1.5)],
                "notables": [
                    ("Thân Khí Trầm Hùng (Stout Frame)", [("khi_huyet_pct", [], 1.5)]),
                    ("Đà Rơi (Falling Momentum)", [("attack_pct", ["weapon"], 2.5)]),
                    ("Lực Tòng Yêu (Waist-Driven Swing)", [("khi_huyet_pct", [], 1.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Tích Thế Đại Phủ (Gathering Axe Momentum)", "Gathering Axe Momentum", "major",
                             "Each slow art fired grants 1 Axe Heft (cap 5): +7% more damage and +4% physical penetration per stack."),
                "minors": [
                    eff("Khởi Phủ Trầm Ổn (Grounded Backswing)", "Grounded Backswing", "minor",
                        "At fight start, begin with 2 Axe Heft stacks."),
                    eff("Huyết Khí Cuồn Cuộn (Surging Blood-Qi)", "Surging Blood-Qi", "minor",
                        "+10% health when above 50% health? No, +10% crit damage while you hold Axe Heft."),
                ],
            },
            {
                "id": "xuyen_thuan", "name": "Xuyên Thuẫn", "gloss": "Shield Shatter",
                "small_name": "Phá Thuẫn", "small": [("artifact_attack_pct", ["weapon"], 1.5), ("resist_pen_pct", ["physical"], 1.5)],
                "notables": [
                    ("Chặt Vỡ Thuẫn (Shield Breaker)", [("artifact_attack_pct", ["weapon"], 2.5)]),
                    ("Cắt Đứt Linh Tráo (Ward Sever)", [("resist_pen_pct", ["physical"], 2.0), ("pierce_pct", [], 1.0)]),
                    ("Áp Đảo Phòng Ngự (Crush Defense)", [("attack_pct", ["weapon"], 2.0), ("crit_chance_pct", [], 1.0)]),
                ],
                "major": eff("Phá Thuẫn Đoạn Tráo (Shatter Every Shield)", "Shatter Every Shield", "major",
                             "When you break a foe's shield, deal a bonus physical cleave hit (80% power) and apply sundered for 5 s."),
                "minors": [
                    eff("Lưỡi Phủ Đập Thuẫn (Shield-Cracking Bit)", "Shield-Cracking Bit", "minor",
                        "Deal +20% more damage while the foe has a shield up."),
                    eff("Hủy Thế Thủ (Ruin the Guard)", "Ruin the Guard", "minor",
                        "Weapon hits strip 1 earth or metal buff on crit (once per 3 s)."),
                ],
            },
            {
                "id": "ba_khi", "name": "Bá Khí", "gloss": "Overbearing Might",
                "small_name": "Bá Ý", "small": [("crit_chance_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Khí Thế Áp Đảo (Overbearing Aura)", [("crit_chance_pct", [], 2.0)]),
                    ("Cứng Cỏi Như Thiết (Iron Stance)", [("block_rating", [], 2.5)]),
                    ("Nhất Phủ Uy Chấn (Dread Swing)", [("crit_damage_pct", [], 2.5), ("attack_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Bá Phủ Lâm Trần (Overbearing Axe Descent)", "Overbearing Axe Descent", "major",
                             "Your weapon hits ignore 100% of enemy block when you crit and grant +15% crit damage for 4 s."),
                "minors": [
                    eff("Uy Áp Bốn Phương (Intimidating Presence)", "Intimidating Presence", "minor",
                        "Foes hit by your slow arts suffer afraid for 2.5 s (once per 5 s)."),
                    eff("Khiên Lớn Không Sợ (Fearless Advance)", "Fearless Advance", "minor",
                        "+10% mission income from martial bounty contracts."),
                ],
            },
        ],
        "capstones": [
            cap("khai_son", "Khai Sơn Nhất Phủ (Mountain-Splitting Cleave)", "Mountain-Splitting Cleave", "keystone",
                "Your slow weapon arts always crit and deal +35% more damage; -20% basic speed.",
                "-20% basic speed"),
            cap("pha_giap", "Toái Thuẫn Đoạn Giáp (Sundered Bastion)", "Sundered Bastion", "keystone",
                "Breaking a shield grants +25% physical penetration for 5 s and applies 2 sundered stacks; no evade.",
                "You cannot evade"),
            cap("xuyen_thuan", "Trọng Phủ Áp Đỉnh (Overwhelming Weight)", "Overwhelming Weight", "keystone",
                "Your weapon hits ignore enemy block and deal +30% more damage against foes above 50% health; -25% art speed.",
                "-25% art speed"),
        ],
    },

    # =========================================================================
    # 097. Chùy Đạo — Way of the War Mace
    # =========================================================================
    {
        "id": "chuy",
        "name": "Chùy Đạo",
        "title": "Chấn Nhạc Trọng Chùy",
        "gloss": "Way of the War Mace",
        "summary": "Concussive weighed and paralytic shockwaves with armor-bypassing blunt tremors.",
        "category": "arms",
        "accent": "#7A6A58",
        "req": {},
        "silhouette": "sil_chuy",
        "road_name": "Chấn Nhạc Lộ",
        "road_spec": [("resist_pen_pct", ["physical"], 2.0)],
        "start_name": "Kiến Chùy Ý (Glimpse of the Earth-Shaking Mace)",
        "theme_stats": [
            "attack_pct", "resist_pen_pct", "status_duration_pct", "artifact_attack_pct",
            "defense_pct", "khi_huyet_pct", "block_rating", "status_resist_pct",
        ],
        "facets": [
            {
                "id": "chan_nhac", "name": "Chấn Nhạc", "gloss": "Concussive Shock",
                "small_name": "Chấn Kình", "small": [("attack_pct", ["physical"], 1.5), ("resist_pen_pct", ["physical"], 1.5)],
                "notables": [
                    ("Chùy Chấn (Mace Shock)", [("attack_pct", ["physical"], 2.5)]),
                    ("Thấu Giáp Chấn (Penetrating Jolt)", [("resist_pen_pct", ["physical"], 2.5)]),
                    ("Âm Vang Nặng (Heavy Resonance)", [("attack_pct", ["weapon"], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Chấn Nhạc Kinh Thiên (Concussive Shockwave)", "Concussive Shockwave", "major",
                             "Every 3rd weapon hit emits a concussive shockwave (60% power) and applies weighed for 4 s."),
                "minors": [
                    eff("Đập Vang (Ringing Blow)", "Ringing Blow", "minor",
                        "Weapon hits deal +12% more damage to weighed foes."),
                    eff("Lực Nện Sâu (Deep Concussion)", "Deep Concussion", "minor",
                        "+10% status duration on your physical hits."),
                ],
            },
            {
                "id": "tram_trong", "name": "Trầm Trọng", "gloss": "Crushing Weight",
                "small_name": "Trầm Lực", "small": [("khi_huyet_pct", [], 1.0), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Thân Như Bàn Thạch (Stone-Like Body)", [("defense_pct", [], 2.5)]),
                    ("Sức Nặng Ngàn Cân (Thousand-Catty Might)", [("khi_huyet_pct", [], 1.5)]),
                    ("Vững Thế Chùy (Anchored Mace)", [("block_rating", [], 2.0), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Quân Trọng Chùy (Thousand-Catty Mace)", "Thousand-Catty Mace", "major",
                             "While above 60% health, gain +20% more damage and +15% status resist."),
                "minors": [
                    eff("Chống Đẩy Lùi (Mace Braced Stance)", "Mace Braced Stance", "minor",
                        "+12% defense while wielding a weapon."),
                    eff("Rèn Luyện Gân Cốt (Sinew and Bone Tempering)", "Sinew and Bone Tempering", "minor",
                        "+8% body-tempering cultivation efficiency."),
                ],
            },
            {
                "id": "te_liet", "name": "Tê Liệt", "gloss": "Paralytic Tremor",
                "small_name": "Ma Tý", "small": [("status_duration_pct", [], 1.5), ("attack_pct", ["weapon"], 1.5)],
                "notables": [
                    ("Tê Dại Kinh Mạch (Numbed Meridians)", [("status_duration_pct", [], 2.5)]),
                    ("Đánh Tê Tay (Arm-Numbing Smash)", [("attack_pct", ["weapon"], 2.0), ("resist_pen_pct", ["physical"], 1.0)]),
                    ("Chậm Nhịp Địch (Slowed Cadence)", [("status_duration_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Chấn Tê Tứ Chi (Limb-Numbing Tremor)", "Limb-Numbing Tremor", "major",
                             "Weapon hits against weighed foes apply paralytic for 3 s (once per 3 s), and you deal +16% more damage to paralytic foes."),
                "minors": [
                    eff("Khí Chấn Ngưng Trệ (Slowed Cadence)", "Slowed Cadence", "minor",
                        "Paralytic foes suffer -10% evade (via +15% accuracy against them)."),
                    eff("Búa Đập Liên Hồi (Hammering Follow-Up)", "Hammering Follow-Up", "minor",
                        "Gain +10% art speed for 3 s after applying paralytic."),
                ],
            },
            {
                "id": "thau_cot", "name": "Thấu Cốt", "gloss": "Armor-Bypassing Quake",
                "small_name": "Thấu Kình", "small": [("resist_pen_pct", ["physical"], 2.0), ("artifact_attack_pct", ["weapon"], 1.5)],
                "notables": [
                    ("Cách Sơn Đả Ngưu (Through-Armor Strike)", [("resist_pen_pct", ["physical"], 3.0)]),
                    ("Chùy Đầu Nạm Sắt (Iron-Studded Head)", [("artifact_attack_pct", ["weapon"], 2.5)]),
                    ("Xuyên Thấu Nội Phủ (Internal Quake)", [("resist_pen_pct", ["physical"], 1.5), ("attack_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Thấu Cốt Ám Kình (Bone-Bypassing Force)", "Bone-Bypassing Force", "major",
                             "Your physical weapon hits bypass 22% of enemy defenses and gain +15% physical penetration."),
                "minors": [
                    eff("Đập Vỡ Hộ Thể (Crush the Shell)", "Crush the Shell", "minor",
                        "Deal +15% more damage against foes with high armor (when target has shield or earth buff)."),
                    eff("Tinh Luyện Kim Thạch (Ore and Stone Assay)", "Ore and Stone Assay", "minor",
                        "+8% refining quality chance on heavy metal gear."),
                ],
            },
            {
                "id": "du_chan", "name": "Dư Chấn", "gloss": "Aftershock Echo",
                "small_name": "Dư Âm", "small": [("block_rating", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Vang Vọng Không Dứt (Lingering Echo)", [("status_duration_pct", [], 2.0)]),
                    ("Chùy Chặn Đòn (Mace Ward-Off)", [("block_rating", [], 2.5)]),
                    ("Tâm Không Động (Unshaken Core)", [("status_resist_pct", [], 2.5)]),
                ],
                "major": eff("Dư Chấn Tam Điệp (Triple Aftershock)", "Triple Aftershock", "major",
                             "When you apply weighed or paralytic, store 1 Echo (cap 3): your next art consumes all Echoes for +12% more damage per stack."),
                "minors": [
                    eff("Hồi Âm Hộ Thân (Resonant Guard)", "Resonant Guard", "minor",
                        "Gain +10 block rating while you hold any Echo stack."),
                    eff("Chấn Định Tâm Thần (Steady the Mind)", "Steady the Mind", "minor",
                        "+10% timer resist against foe slowdowns."),
                ],
            },
        ],
        "capstones": [
            cap("chan_nhac", "Địa Động Sơn Dao (Earth-Shaking Tremor)", "Earth-Shaking Tremor", "keystone",
                "Every 3rd weapon hit applies weighed and paralytic and deals +30% more damage; -20% basic speed.",
                "-20% basic speed"),
            cap("thau_cot", "Cách Sơn Đả Ngưu (Bone-Bypassing Impact)", "Bone-Bypassing Impact", "keystone",
                "+35% damage bypass and +20% physical penetration on physical hits; you cannot gain qi on hit.",
                "You cannot gain qi on hit"),
            cap("te_liet", "Lôi Chấn Tê Mạch (Thunderous Nerve-Jolt)", "Thunderous Nerve-Jolt", "keystone",
                "Applying paralytic triggers an immediate blunt tremor hit (55% power, once per 1.2 s); -20% evade.",
                "-20% evade"),
        ],
    },

    # =========================================================================
    # 098. Tiên Đạo — Way of the Spirit Whip
    # =========================================================================
    {
        "id": "tien_whip",
        "name": "Tiên Đạo",
        "title": "Linh Xà Trường Tiên",
        "gloss": "Way of the Spirit Whip",
        "summary": "Long-lash snared, hooked, and bound control that punishes evading foes from afar.",
        "category": "arms",
        "accent": "#9A6FB0",
        "req": {},
        "silhouette": "sil_tien_whip",
        "road_name": "Linh Xà Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Kiến Tiên Ý (Glimpse of the Coiling Spirit Whip)",
        "theme_stats": [
            "accuracy_pct", "attack_pct", "status_duration_pct", "art_speed_pct",
            "evade_pct", "artifact_attack_pct", "crit_chance_pct", "basic_speed_pct",
        ],
        "facets": [
            {
                "id": "truong_tien", "name": "Trường Tiên", "gloss": "Long Lash",
                "small_name": "Tiên Ảnh", "small": [("attack_pct", ["weapon"], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Quất Xa (Distant Snap)", [("attack_pct", ["weapon"], 2.5)]),
                    ("Đầu Tiên Chính Xác (Pinpoint Tip)", [("accuracy_pct", [], 2.5)]),
                    ("Bóng Tiên Xoáy (Whirling Lash)", [("art_speed_pct", [], 1.5), ("attack_pct", ["weapon"], 1.5)]),
                ],
                "major": eff("Trường Tiên Phá Không (Air-Cracking Long Lash)", "Air-Cracking Long Lash", "major",
                             "Your weapon hits gain +20% accuracy and deal +18% more damage against snared or hooked foes."),
                "minors": [
                    eff("Đầu Tiên Xé Gió (Wind-Snapping Tip)", "Wind-Snapping Tip", "minor",
                        "At fight start, your first 3 weapon hits gain +20% crit chance."),
                    eff("Thu Phục Linh Thú (Beast-Taming Crack)", "Beast-Taming Crack", "minor",
                        "+8% spirit beast taming chance."),
                ],
            },
            {
                "id": "cau_trieu", "name": "Câu Triền", "gloss": "Hook & Snare",
                "small_name": "Triền Khí", "small": [("status_duration_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Móc Câu Khóa Chân (Ankle Hook)", [("status_duration_pct", [], 2.5)]),
                    ("Siết Vòng Tiên (Tightening Coil)", [("accuracy_pct", [], 2.0), ("attack_pct", ["weapon"], 1.5)]),
                    ("Kéo Lệch Trọng Tâm (Off-Balance Pull)", [("status_duration_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Linh Xà Triền Thân (Serpent's Snare)", "Serpent's Snare", "major",
                             "Weapon hits apply snared for 4 s (once per 2 s); crits also apply hooked for 3 s."),
                "minors": [
                    eff("Kéo Đứt Nhịp (Yank the Rhythm)", "Yank the Rhythm", "minor",
                        "Applying snared grants you +10% art speed for 3 s."),
                    eff("Móc Vào Khe Hở (Hook the Gap)", "Hook the Gap", "minor",
                        "+12% physical penetration against hooked foes."),
                ],
            },
            {
                "id": "phong_thuc", "name": "Phong Thúc", "gloss": "Binding Coil",
                "small_name": "Thúc Phược", "small": [("artifact_attack_pct", ["weapon"], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Chín Vòng Khóa Thân (Nine-Coil Bind)", [("status_duration_pct", [], 2.5)]),
                    ("Linh Tiên Đúc Kín (Woven Lash)", [("artifact_attack_pct", ["weapon"], 2.5)]),
                    ("Trói Chặt Thân Pháp (Bind the Footwork)", [("status_duration_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Cửu Tiết Phong Thúc (Nine-Section Binding)", "Nine-Section Binding", "major",
                             "When a foe has both snared and hooked, your next weapon art binds them (bound for 3 s) and deals +22% more damage."),
                "minors": [
                    eff("Siết Chặt Vòng Vây (Tighten the Noose)", "Tighten the Noose", "minor",
                        "Deal +15% more damage against bound foes."),
                    eff("Khó Thoát Khỏi Tiên (No Slipping Away)", "No Slipping Away", "minor",
                        "+15% status duration on snared, hooked, and bound."),
                ],
            },
            {
                "id": "truy_anh", "name": "Truy Ảnh", "gloss": "Evade Punisher",
                "small_name": "Truy Kích", "small": [("art_speed_pct", [], 1.5), ("basic_speed_pct", [], 1.5)],
                "notables": [
                    ("Đuổi Theo Bóng (Chase the Afterimage)", [("basic_speed_pct", [], 2.5)]),
                    ("Quất Ngược Chiều (Back-Crack)", [("art_speed_pct", [], 2.5)]),
                    ("Né Không Thoát (No Dodge Escapes)", [("accuracy_pct", [], 2.0), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Né Đâu Cho Thoát (Punish Every Evade)", "Punish Every Evade", "major",
                             "Whenever your attack is evaded, immediately lash back with a free weapon hit (75% power) and apply snared for 3 s."),
                "minors": [
                    eff("Đoán Hướng Né (Read the Sidestep)", "Read the Sidestep", "minor",
                        "After an attack is evaded, gain +25% accuracy for 4 s."),
                    eff("Tiên Tốc Như Điện (Whip-Crack Tempo)", "Whip-Crack Tempo", "minor",
                        "+8% basic speed while the foe is snared or bound."),
                ],
            },
            {
                "id": "linh_xa", "name": "Linh Xà", "gloss": "Spirit Serpent",
                "small_name": "Xà Hành", "small": [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Thân Pháp Linh Xà (Serpent Step)", [("evade_pct", [], 2.5)]),
                    ("Đầu Xà Mổ Điểm (Viper Strike)", [("crit_chance_pct", [], 2.5)]),
                    ("Uốn Lượn Tự Nhiên (Fluid Coil)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Linh Xà Xuất Động (Spirit Serpent Strikes)", "Spirit Serpent Strikes", "major",
                             "Evading an attack grants +18% crit chance and +15% more damage on your next weapon hit within 3 s."),
                "minors": [
                    eff("Tiên Ảnh Hộ Thân (Whirling Lash Veil)", "Whirling Lash Veil", "minor",
                        "+10% evade while you have a weapon slotted."),
                    eff("Lối Đi Quanh Co (Winding Trail)", "Winding Trail", "minor",
                        "+8% escape chance in world encounters."),
                ],
            },
        ],
        "capstones": [
            cap("truy_anh", "Thiên La Địa Võng (No Escape from the Lash)", "No Escape from the Lash", "keystone",
                "Whenever a foe evades your attack, lash them with a free hit (85% power) and apply bound for 2.5 s; -15 block rating.",
                "-15 block rating"),
            cap("phong_thuc", "Linh Xà Tỏa Mạch (Serpent's Shackling Coil)", "Serpent's Shackling Coil", "keystone",
                "Every 2nd weapon art applies snared and hooked and grants +25% more damage against bound foes; -20% ward power.",
                "-20% ward power"),
            cap("cau_trieu", "Cửu Hoàn Câu Hồn (Nine-Ring Soul Hook)", "Nine-Ring Soul Hook", "keystone",
                "Your hits apply hooked and deal +25% more damage to hooked foes, plus +30% accuracy; -15% healing.",
                "-15% healing"),
        ],
    },

    # =========================================================================
    # 099. Phiến Đạo — Way of the Iron Fan
    # =========================================================================
    {
        "id": "phien",
        "name": "Phiến Đạo",
        "title": "Thiết Cốt Thanh Phong",
        "gloss": "Way of the Iron Fan",
        "summary": "Wind and feather-blade gusts, concealed needle bursts, and unfolding block-and-evade grace.",
        "category": "arms",
        "accent": "#5CA4A9",
        "req": {},
        "silhouette": "sil_phien",
        "road_name": "Thanh Phong Lộ",
        "road_spec": [("attack_pct", ["fan"], 2.0)],
        "start_name": "Kiến Phiến Ý (Glimpse of the Iron-Ribbed Fan)",
        "theme_stats": [
            "attack_pct", "art_speed_pct", "evade_pct", "block_rating",
            "pierce_pct", "crit_chance_pct", "artifact_attack_pct", "resist_pct",
        ],
        "facets": [
            {
                "id": "phong_nhan", "name": "Phong Nhận", "gloss": "Wind-Blade Gust",
                "small_name": "Phong Khí", "small": [("attack_pct", ["fan"], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Quạt Sinh Phong (Fan Raises Wind)", [("attack_pct", ["fan"], 2.5)]),
                    ("Lưỡi Gió Mỏng (Thin Wind-Edge)", [("attack_pct", ["phong"], 2.5)]),
                    ("Cuồng Phong Thoáng Qua (Sudden Gust)", [("art_speed_pct", [], 2.0), ("attack_pct", ["fan"], 1.5)]),
                ],
                "major": eff("Thanh Phong Phất Diện (Breeze-Blade Gust)", "Breeze-Blade Gust", "major",
                             "Your fan arts deal +20% more damage and grant +10% art speed for 3 s on cast."),
                "minors": [
                    eff("Gió Nhẹ Nâng Tay (Wind-Lifted Wrist)", "Wind-Lifted Wrist", "minor",
                        "+10% wind attack while wielding a fan."),
                    eff("Hợp Phiến Tụ Khí (Fold the Fan, Gather Qi)", "Fold the Fan, Gather Qi", "minor",
                        "Firing a fan art restores 2% qi (once per 2 s)."),
                ],
            },
            {
                "id": "am_cham", "name": "Ám Châm", "gloss": "Concealed Needles",
                "small_name": "Ẩn Châm", "small": [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Châm Ẩn Trong Nan (Rib-Hidden Needles)", [("pierce_pct", [], 2.5)]),
                    ("Phóng Châm Điểm Yếu (Vital Needle)", [("crit_chance_pct", [], 2.5)]),
                    ("Mũi Nhọn Xuyên Thấu (Needle Pierce)", [("pierce_pct", [], 1.5), ("attack_pct", ["pierce"], 1.5)]),
                ],
                "major": eff("Phiến Ảnh Ám Châm (Fan-Shadow Concealed Needles)", "Fan-Shadow Concealed Needles", "major",
                             "Every 3rd fan or pierce hit fires a concealed needle (50% power) that applies 1 bleed stack."),
                "minors": [
                    eff("Đầu Châm Sắc Bén (Needle-Sharp Tip)", "Needle-Sharp Tip", "minor",
                        "+12% pierce damage while above 50% health."),
                    eff("Chế Tác Ám Khí (Concealed Needle Craft)", "Concealed Needle Craft", "minor",
                        "+8% talisman ink efficiency in crafting."),
                ],
            },
            {
                "id": "thiet_cot", "name": "Thiết Cốt", "gloss": "Iron-Ribbed Guard",
                "small_name": "Thiết Nan", "small": [("block_rating", [], 2.0), ("artifact_attack_pct", ["fan"], 1.5)],
                "notables": [
                    ("Nan Sắt Đỡ Đao (Iron Ribs Parry Blades)", [("block_rating", [], 3.0)]),
                    ("Xương Quạt Cứng Cỏi (Tempered Fan Spine)", [("artifact_attack_pct", ["fan"], 2.5)]),
                    ("Khép Mở Như Thuẫn (Open-Shut Shield)", [("block_rating", [], 1.5), ("resist_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Thiết Cốt Ngưng Phong (Iron-Ribbed Bulwark)", "Iron-Ribbed Bulwark", "major",
                             "Blocking a hit grants +12% evade for 3 s and empowers your next fan art with +18% more damage."),
                "minors": [
                    eff("Đỡ Nhẹ Hóa Nặng (Soft Block)", "Soft Block", "minor",
                        "+10 block rating while you have a fan slotted."),
                    eff("Kháng Phong Hàn (Wind-Tamed Coat)", "Wind-Tamed Coat", "minor",
                        "+10% physical resistance when above 60% health."),
                ],
            },
            {
                "id": "phien_vu", "name": "Phiến Vũ", "gloss": "Fan-Dance Grace",
                "small_name": "Vũ Bộ", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Bước Nhảy Phiến Vũ (Fan-Dance Step)", [("evade_pct", [], 2.5)]),
                    ("Xoay Quạt Đổi Thế (Spinning Fan Turn)", [("art_speed_pct", [], 2.5)]),
                    ("Lướt Gió (Wind-Skimming Grace)", [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Phiến Vũ Kinh Hồng (Startled-Swan Fan Dance)", "Startled-Swan Fan Dance", "major",
                             "Evading an attack grants +15% art speed and +15% crit chance for 3 s."),
                "minors": [
                    eff("Áo Tay Phất Gió (Sleeve-Breeze Grace)", "Sleeve-Breeze Grace", "minor",
                        "+8% evade after firing a fan art (for 2.5 s)."),
                    eff("Phong Thái Tao Nhã (Poised Bearing)", "Poised Bearing", "minor",
                        "+8% co duyen luck in social encounters."),
                ],
            },
            {
                "id": "tu_phong", "name": "Tụ Phong", "gloss": "Gathering Gale",
                "small_name": "Tụ Khí", "small": [("attack_pct", ["fan"], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Gom Gió Vào Nan (Gather Wind in the Ribs)", [("attack_pct", ["fan"], 2.5)]),
                    ("Lốc Xoáy Đầu Phiến (Tip Vortex)", [("crit_chance_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                    ("Khí Thanh Thản (Clear Gale)", [("art_speed_pct", [], 1.5), ("resist_pct", ["phong"], 2.0)]),
                ],
                "major": eff("Tụ Phong Thành Bão (Gathering Fan Tempest)", "Gathering Fan Tempest", "major",
                             "Each fan art fired grants 1 Gale (cap 5): +5% more damage and +2% evade per stack."),
                "minors": [
                    eff("Phất Tay Gây Gió (Flick of the Wrist)", "Flick of the Wrist", "minor",
                        "Start each fight with 2 Gale stacks."),
                    eff("Thổi Tan Khói Bụi (Dispel the Haze)", "Dispel the Haze", "minor",
                        "At 5 Gale, your next fan art cleanses 1 debuff on you (once per 6 s)."),
                ],
            },
        ],
        "capstones": [
            cap("phong_nhan", "Thiết Cốt Cuồng Phong (Gale-Ribbed Iron Fan)", "Gale-Ribbed Iron Fan", "keystone",
                "Your fan arts deal +30% more damage and gain +20% art speed; -20% all resistances.",
                "-20% all resistances"),
            cap("am_cham", "Bạo Vũ Lê Hoa (Thousand Concealed Needles)", "Thousand Concealed Needles", "keystone",
                "On evade or block, launch a concealed needle (55% power, applies bleed, once per 0.8 s); -15% health regen.",
                "-15% health regen"),
            cap("phien_vu", "Khai Phiến Sinh Phong (Grace of the Unfolding Fan)", "Grace of the Unfolding Fan", "keystone",
                "+18% evade, +18 block rating, and each fan art grants +6% more damage (cap 5); -20% life leech.",
                "-20% life leech"),
        ],
    },

    # =========================================================================
    # 100. Chỉ Đạo — Way of the Acupoint Finger
    # =========================================================================
    {
        "id": "chi_finger",
        "name": "Chỉ Đạo",
        "title": "Điểm Huyệt Thấu Mạch",
        "gloss": "Way of the Acupoint Finger",
        "summary": "Single-point piercing strikes that seal meridians with sealed_meridian and detonate vital acupoints.",
        "category": "arms",
        "accent": "#4F86C6",
        "req": {},
        "silhouette": "sil_chi_finger",
        "road_name": "Điểm Huyệt Lộ",
        "road_spec": [("pierce_pct", [], 2.0)],
        "start_name": "Kiến Chỉ Ý (Glimpse of the Acupoint Finger)",
        "theme_stats": [
            "pierce_pct", "accuracy_pct", "crit_chance_pct", "crit_damage_pct",
            "resist_pen_pct", "attack_pct", "art_speed_pct", "status_duration_pct",
        ],
        "facets": [
            {
                "id": "diem_huyet", "name": "Điểm Huyệt", "gloss": "Acupoint Strike",
                "small_name": "Chỉ Điểm", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Nhận Đúng Huyệt (True Acupoint)", [("accuracy_pct", [], 2.5)]),
                    ("Đầu Ngón Xuyên Thấu (Piercing Fingertip)", [("pierce_pct", [], 2.5)]),
                    ("Kinh Mạch Rõ Ràng (Meridian Sight)", [("accuracy_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Chỉ Điểm Huyệt (One-Finger Acupoint)", "One-Finger Acupoint", "major",
                             "Your crits apply sealed_meridian for 4 s, and you deal +20% more damage to sealed_meridian foes."),
                "minors": [
                    eff("Chạm Mạch (Touch the Meridian)", "Touch the Meridian", "minor",
                        "+15% accuracy against foes with sealed_meridian."),
                    eff("Y Lý Thông Kinh (Meridian Lore)", "Meridian Lore", "minor",
                        "+8% alchemy success when brewing meridian pills."),
                ],
            },
            {
                "id": "xuyen_tam", "name": "Xuyên Tâm", "gloss": "Single-Point Pierce",
                "small_name": "Xuyên Thấu", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", ["physical"], 1.5)],
                "notables": [
                    ("Tụ Lực Một Điểm (Single-Point Focus)", [("pierce_pct", [], 2.5)]),
                    ("Thấu Cốt Chỉ (Bone-Piercing Finger)", [("resist_pen_pct", ["physical"], 2.5)]),
                    ("Đâm Thẳng Tâm Mạch (Heart-Line Thrust)", [("pierce_pct", [], 1.5), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Xuyên Tâm Nhất Chỉ (Single-Point Pierce)", "Single-Point Pierce", "major",
                             "Your pierce hits gain +20% penetration and +18% crit damage."),
                "minors": [
                    eff("Đầu Chỉ Như Châm (Needle-Tipped Finger)", "Needle-Tipped Finger", "minor",
                        "+12% pierce damage while above 60% health."),
                    eff("Phá Hộ Thể Điểm (Point-Break)", "Point-Break", "minor",
                        "Pierce hits bypass 15% of enemy defenses on crit."),
                ],
            },
            {
                "id": "phong_mach", "name": "Phong Mạch", "gloss": "Meridian Seal",
                "small_name": "Phong Bế", "small": [("status_duration_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Khóa Mạch Lâu Hơn (Lingering Seal)", [("status_duration_pct", [], 2.5)]),
                    ("Chặn Khí Lưu Thông (Halt Qi Flow)", [("crit_chance_pct", [], 2.0), ("resist_pen_pct", ["physical"], 1.5)]),
                    ("Đoạn Mạch (Severed Pulse)", [("status_duration_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Phong Mạch Đoạn Khí (Seal Meridian, Sever Qi)", "Seal Meridian, Sever Qi", "major",
                             "When you apply sealed_meridian, also apply qi_disruption for 3 s and burn 4% of the foe's qi (once per 3 s)."),
                "minors": [
                    eff("Mạch Đóng Khí Tắc (Blocked Meridian)", "Blocked Meridian", "minor",
                        "Deal +14% more damage to foes with qi_disruption."),
                    eff("Kéo Dài Phong Ấn (Extended Seal)", "Extended Seal", "minor",
                        "+15% status duration while wielding no heavy armor? No, +15% status duration while above 50% qi."),
                ],
            },
            {
                "id": "ngung_chi", "name": "Ngưng Chỉ", "gloss": "Focused Finger",
                "small_name": "Ngưng Lực", "small": [("art_speed_pct", [], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Xuất Chỉ Như Chớp (Flash Finger)", [("art_speed_pct", [], 2.5)]),
                    ("Chỉ Kình Sắc Lẹm (Razor Focus)", [("crit_damage_pct", [], 3.0)]),
                    ("Liên Chỉ (Rapid Finger)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Ngưng Chỉ Tụ Khí (Condensed Finger Qi)", "Condensed Finger Qi", "major",
                             "Each hit builds 1 Acupoint Mark (cap 5); at 5, your next hit consumes all Marks to always crit and deal +25% more damage."),
                "minors": [
                    eff("Nhịp Chỉ Nhanh (Quick Finger Tempo)", "Quick Finger Tempo", "minor",
                        "Consuming Acupoint Marks grants +12% art speed for 3 s."),
                    eff("Tĩnh Tâm Ngắm Huyệt (Steady Aim)", "Steady Aim", "minor",
                        "+8% dao tam mental steadiness."),
                ],
            },
            {
                "id": "pha_khi", "name": "Phá Khí", "gloss": "Qi-Point Burst",
                "small_name": "Bạo Huyệt", "small": [("attack_pct", ["pierce"], 1.5), ("crit_damage_pct", [], 1.5)],
                "notables": [
                    ("Phá Huyệt Bạo Khí (Acupoint Rupture)", [("attack_pct", ["pierce"], 2.5)]),
                    ("Kích Nổ Linh Mạch (Meridian Detonation)", [("crit_damage_pct", [], 3.0)]),
                    ("Xé Vỡ Đan Điền (Dantian Shock)", [("attack_pct", ["pierce"], 1.5), ("resist_pen_pct", ["physical"], 1.5)]),
                ],
                "major": eff("Phá Huyệt Bạo Phát (Vital Acupoint Burst)", "Vital Acupoint Burst", "major",
                             "Every 4th hit on a sealed_meridian foe triggers a vital burst (70% power, pierce) and restores 3% of your qi."),
                "minors": [
                    eff("Hấp Thụ Dư Khí (Draw Residual Qi)", "Draw Residual Qi", "minor",
                        "+3% qi gained on crit."),
                    eff("Điểm Huyệt Trừ Độc (Acupoint Detox)", "Acupoint Detox", "minor",
                        "Triggering a vital burst cleanses 1 debuff on you (once per 6 s)."),
                ],
            },
        ],
        "capstones": [
            cap("diem_huyet", "Nhất Chỉ Phong Mạch (One-Finger Meridian Seal)", "One-Finger Meridian Seal", "keystone",
                "Your crits apply sealed_meridian and qi_disruption, and you deal +35% more damage to sealed_meridian foes; -20% ward power.",
                "-20% ward power"),
            cap("xuyen_tam", "Thấu Huyệt Xuyên Tâm (Needle-Point Penetration)", "Needle-Point Penetration", "keystone",
                "+35% pierce damage and +25% physical penetration on pierce hits; -20 block rating.",
                "-20 block rating"),
            cap("pha_khi", "Cửu Huyệt Bạo Phá (Nine-Acupoint Rupture)", "Nine-Acupoint Rupture", "keystone",
                "Every 4th hit on a sealed_meridian foe triggers a vital burst (90% power) and burns 6% foe qi; -15% healing.",
                "-15% healing"),
        ],
    },

    # =========================================================================
    # 101. Trảo Đạo — Way of the Talon
    # =========================================================================
    {
        "id": "trao",
        "name": "Trảo Đạo",
        "title": "Huyết Ưng Liệt Trảo",
        "gloss": "Way of the Talon",
        "summary": "Bleed lacerations, ward-tearing claws, and wounded predator scaling.",
        "category": "arms",
        "accent": "#C43B4B",
        "req": {},
        "silhouette": "sil_trao",
        "road_name": "Huyết Trảo Lộ",
        "road_spec": [("attack_pct", ["bleed"], 2.0)],
        "start_name": "Kiến Trảo Ý (Glimpse of the Rending Talon)",
        "theme_stats": [
            "attack_pct", "stack_effect_pct", "healing_pct", "crit_chance_pct",
            "crit_damage_pct", "basic_speed_pct", "pierce_pct", "stack_duration_pct",
        ],
        "facets": [
            {
                "id": "xet_giap", "name": "Xé Giáp", "gloss": "Rending Claw",
                "small_name": "Liệt Trảo", "small": [("attack_pct", ["weapon"], 1.5), ("pierce_pct", [], 1.5)],
                "notables": [
                    ("Móng Vuốt Sắc (Razor Talons)", [("attack_pct", ["weapon"], 2.5)]),
                    ("Cào Xé Khe Hở (Tear the Seam)", [("pierce_pct", [], 2.5)]),
                    ("Đôi Trảo Liên Hoàn (Twin Talon Slash)", [("basic_speed_pct", [], 1.5), ("attack_pct", ["weapon"], 1.5)]),
                ],
                "major": eff("Liệt Trảo Xé Thịt (Rending Talon Slash)", "Rending Talon Slash", "major",
                             "Your weapon hits apply 1 bleed stack (once per 1.5 s) and deal +15% more damage to bleeding foes."),
                "minors": [
                    eff("Vuốt Nhọn Khai Phong (First-Blood Talons)", "First-Blood Talons", "minor",
                        "For the first 6 s of combat, gain +15% basic speed and +10% crit chance."),
                    eff("Bóc Giáp Sắt (Peel the Plate)", "Peel the Plate", "minor",
                        "Weapon hits against bleeding foes gain +12% pierce damage."),
                ],
            },
            {
                "id": "huyet_ngan", "name": "Huyết Ngân", "gloss": "Crimson Laceration",
                "small_name": "Huyết Trảo", "small": [("attack_pct", ["bleed"], 1.5), ("stack_effect_pct", ["bleed"], 1.5)],
                "notables": [
                    ("Vết Cào Sâu (Deep Laceration)", [("stack_effect_pct", ["bleed"], 2.5)]),
                    ("Máu Chảy Không Ngớt (Unceasing Bleed)", [("stack_duration_pct", ["bleed"], 2.5)]),
                    ("Huyết Sắc Lệ Trảo (Crimson Claw)", [("attack_pct", ["bleed"], 2.0), ("crit_damage_pct", [], 2.0)]),
                ],
                "major": eff("Huyết Ngân Thấu Cốt (Crimson Laceration)", "Crimson Laceration", "major",
                             "Your crits apply 2 bleed stacks, and bleed ticks deal +25% more damage."),
                "minors": [
                    eff("Chảy Máu Dài Lâu (Lingering Bleed)", "Lingering Bleed", "minor",
                        "+15% bleed stack duration."),
                    eff("Khát Máu Nhẹ (Blood-Scented Claw)", "Blood-Scented Claw", "minor",
                        "Gain +1.5% life leech while the foe is bleeding."),
                ],
            },
            {
                "id": "pha_tro", "name": "Phá Tráo", "gloss": "Ward-Tearing Talon",
                "small_name": "Toái Tráo", "small": [("crit_chance_pct", [], 1.5), ("attack_pct", ["weapon"], 1.5)],
                "notables": [
                    ("Cào Vỡ Linh Tráo (Shred the Ward)", [("attack_pct", ["weapon"], 2.5)]),
                    ("Xé Bỏ Gia Trì (Strip the Blessing)", [("crit_chance_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                    ("Đoạt Khí Hộ Thể (Snatch the Guard)", [("crit_damage_pct", [], 2.5), ("attack_pct", ["weapon"], 1.0)]),
                ],
                "major": eff("Phá Tráo Đoạt Linh (Ward-Shredding Talon)", "Ward-Shredding Talon", "major",
                             "Your weapon hits sweep all ward shields and strip 1 buff on crit (once per 2 s)."),
                "minors": [
                    eff("Móc Vào Khe Tráo (Hook the Ward Seam)", "Hook the Ward Seam", "minor",
                        "Deal +18% more damage while the foe has a shield up."),
                    eff("Xé Rách Hộ Thuẫn (Tear the Barrier)", "Tear the Barrier", "minor",
                        "Breaking a shield applies 3 bleed stacks."),
                ],
            },
            {
                "id": "sanh_moi", "name": "Săn Mồi", "gloss": "Predator's Scent",
                "small_name": "Thú Tính", "small": [("crit_chance_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Ngửi Mùi Máu (Scent of Blood)", [("crit_chance_pct", [], 2.0)]),
                    ("Hút Huyết Sinh Lực (Predator's Leech)", [("healing_pct", [], 2.0)]),
                    ("Xé Xác Con Mồi (Savage Finish)", [("crit_damage_pct", [], 3.0)]),
                ],
                "major": eff("Huyết Địch Bội Lực (Wounded Predator)", "Wounded Predator", "major",
                             "Deal up to +28% more damage against foes below 50% health, and leech +3% health on bleed ticks."),
                "minors": [
                    eff("Truy Đuổi Kẻ Thương (Hunt the Wounded)", "Hunt the Wounded", "minor",
                        "Gain +15% basic speed when the foe is below 50% health."),
                    eff("Thu Hoạch Chiến Lợi (Predator's Spoils)", "Predator's Spoils", "minor",
                        "+10% hunting yield in wild beast encounters."),
                ],
            },
            {
                "id": "ung_kich", "name": "Ưng Kích", "gloss": "Diving Strike",
                "small_name": "Ưng Phác", "small": [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Lao Xuống Như Ưng (Hawk Dive)", [("basic_speed_pct", [], 2.5)]),
                    ("Móng Chụp Chí Mạng (Fatal Grasp)", [("crit_chance_pct", [], 2.5)]),
                    ("Nhanh Như Chớp (Talon Flash)", [("basic_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Huyết Ưng Phác Thực (Diving Hawk Rend)", "Diving Hawk Rend", "major",
                             "Every 4th basic hit triggers a diving talon strike (65% power) that applies 2 bleed stacks."),
                "minors": [
                    eff("Đôi Cánh Lướt Gió (Wind-Skimming Wings)", "Wind-Skimming Wings", "minor",
                        "+10% basic speed while wielding a weapon."),
                    eff("Đoạt Mệnh Tức Khắc (Snap Finish)", "Snap Finish", "minor",
                        "+15% crit damage against bleeding foes."),
                ],
            },
        ],
        "capstones": [
            cap("huyet_ngan", "Huyết Trảo Cuồng Liệt (Crimson Talon Frenzy)", "Crimson Talon Frenzy", "keystone",
                "Weapon crits apply 2 bleed stacks, bleed deals +30% more damage, and +4% life leech vs bleeding foes; -20% ward power.",
                "-20% ward power"),
            cap("pha_tro", "Phá Tráo Toái Thuẫn (Ward-Shredding Raze)", "Ward-Shredding Raze", "keystone",
                "Weapon hits sweep all ward shields and strip 1 buff on crit (once per 1.5 s); -15 block rating.",
                "-15 block rating"),
            cap("sanh_moi", "Ưng Kích Đoạt Mệnh (Apex Predator's Rend)", "Apex Predator's Rend", "keystone",
                "Deal +40% more damage against foes below 50% health or bleeding; -20% all resistances.",
                "-20% all resistances"),
        ],
    },

    # =========================================================================
    # 102. Thuẫn Kích Đạo — Way of the Shield Bash
    # =========================================================================
    {
        "id": "thuan_bash",
        "name": "Thuẫn Kích Đạo",
        "title": "Bất Động Thiết Thuẫn",
        "gloss": "Way of the Shield Bash",
        "summary": "Converts block rating and body-shield resilience into blunt counter-rams and return damage.",
        "category": "arms",
        "accent": "#6E8296",
        "req": {},
        "silhouette": "sil_thuan_bash",
        "road_name": "Thiết Thuẫn Lộ",
        "road_spec": [("block_rating", [], 3.0)],
        "start_name": "Kiến Thuẫn Ý (Glimpse of the Iron Bastion Shield)",
        "theme_stats": [
            "block_rating", "body_shield_pct", "defense_pct", "resist_pct",
            "attack_pct", "artifact_defense_pct", "khi_huyet_pct", "ward_efficiency_pct",
        ],
        "facets": [
            {
                "id": "thiet_bich", "name": "Thiết Bích", "gloss": "Iron Wall",
                "small_name": "Thiết Thuẫn", "small": [("block_rating", [], 2.5), ("defense_pct", [], 2.0)],
                "notables": [
                    ("Mặt Thuẫn Dày (Thick Shield Face)", [("block_rating", [], 3.5)]),
                    ("Khí Giáp Kiên Cố (Solid Defense)", [("defense_pct", [], 3.0)]),
                    ("Lấy Thủ Làm Công (Defense as Offense)", [("block_rating", [], 2.5), ("attack_pct", ["physical"], 2.0)]),
                ],
                "major": eff("Thiết Bích Đồng Tường (Iron-Wall Bastion)", "Iron-Wall Bastion", "major",
                             "Gain +20 block rating and +12% damage dampening while you have a shield active."),
                "minors": [
                    eff("Dựng Thuẫn Khai Trận (Raise the Shield)", "Raise the Shield", "minor",
                        "At fight start, gain a shield equal to 10% of your max health."),
                    eff("Giữ Mặt Thuẫn (Hold the Rim)", "Hold the Rim", "minor",
                        "+10% physical resistance while you have a shield."),
                ],
            },
            {
                "id": "phan_xung", "name": "Phản Xung", "gloss": "Counter-Ram",
                "small_name": "Phản Kích", "small": [("block_rating", [], 2.0), ("attack_pct", ["physical"], 1.5)],
                "notables": [
                    ("Đỡ Rồi Húc (Block & Ram)", [("block_rating", [], 2.5)]),
                    ("Mặt Thuẫn Nện Mạnh (Heavy Rim Slam)", [("attack_pct", ["physical"], 2.5)]),
                    ("Phản Chấn Sắc Bén (Sharp Rebound)", [("block_rating", [], 1.5), ("attack_pct", ["weapon"], 1.5)]),
                ],
                "major": eff("Thuẫn Kích Phản Xung (Shield Counter-Ram)", "Shield Counter-Ram", "major",
                             "Whenever you block a hit, strike back with a blunt shield-ram (60% power, once per 0.8 s) and return 15% damage."),
                "minors": [
                    eff("Húc Choáng Váng (Staggering Ram)", "Staggering Ram", "minor",
                        "Blocking a hit applies off_guard to the attacker for 2.5 s (once per 2 s)."),
                    eff("Đà Phản Kích (Counter Momentum)", "Counter Momentum", "minor",
                        "After blocking, gain +12% more damage for 3 s."),
                ],
            },
            {
                "id": "ho_than", "name": "Hộ Thân", "gloss": "Body-Shield Bulwark",
                "small_name": "Hộ Thể", "small": [("body_shield_pct", [], 2.0), ("artifact_defense_pct", [], 2.0)],
                "notables": [
                    ("Hộ Thể Kiên Cố (Dense Body-Shield)", [("body_shield_pct", [], 3.0)]),
                    ("Thuẫn Khí Hộ Tâm (Shield-Core Guard)", [("artifact_defense_pct", [], 3.0)]),
                    ("Che Chở Toàn Thân (Full-Body Cover)", [("body_shield_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Hộ Thân Thiết Giáp (Body-Shield Rampart)", "Body-Shield Rampart", "major",
                             "When you are hit, gain a shield equal to 3% of max health (once per 2 s) and +10% ward power."),
                "minors": [
                    eff("Khí Thuẫn Bền Bỉ (Enduring Body-Shield)", "Enduring Body-Shield", "minor",
                        "+15% shield hold and +10% ward efficiency."),
                    eff("Bảo Vệ Đồng Hành (Guard the Line)", "Guard the Line", "minor",
                        "+8% companion power when traveling with allies."),
                ],
            },
            {
                "id": "tran_ap", "name": "Trấn Áp", "gloss": "Crushing Bash",
                "small_name": "Thuẫn Áp", "small": [("attack_pct", ["physical"], 1.5), ("khi_huyet_pct", [], 1.0)],
                "notables": [
                    ("Lấy Thịt Đè Người (Crushing Advance)", [("khi_huyet_pct", [], 1.5)]),
                    ("Húc Vỡ Thế Công (Break the Charge)", [("attack_pct", ["physical"], 2.5)]),
                    ("Uy Lực Trọng Thuẫn (Heavy Shield Force)", [("attack_pct", ["weapon"], 1.5), ("block_rating", [], 2.0)]),
                ],
                "major": eff("Trọng Thuẫn Trấn Áp (Crushing Shield Advance)", "Crushing Shield Advance", "major",
                             "Your physical hits deal +22% more damage while you have a shield, and apply weighed for 3 s (once per 3 s)."),
                "minors": [
                    eff("Đè Bẹp Sức Kháng (Crush Resistance)", "Crush Resistance", "minor",
                        "+12% physical penetration while you have a shield."),
                    eff("Thuẫn Đỡ Phản Đòn (Shield-Backed Blow)", "Shield-Backed Blow", "minor",
                        "Each blocked hit grants 1 Bastion stack (cap 5): +4% more damage per stack."),
                ],
            },
            {
                "id": "bat_dong", "name": "Bất Động", "gloss": "Immovable Bastion",
                "small_name": "Bất Chuyển", "small": [("resist_pct", ["physical"], 2.0), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Vững Như Thái Sơn (Mount Tai Stance)", [("resist_pct", ["physical"], 2.5)]),
                    ("Trận Thuẫn Bất Phá (Unbroken Bulwark)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Tâm Tĩnh Như Băng (Calm Behind Iron)", [("defense_pct", [], 2.0), ("block_rating", [], 1.5)]),
                ],
                "major": eff("Bất Động Như Sơn (Immovable Fortress)", "Immovable Fortress", "major",
                             "You stand unmoved with +15% all resistances and +20 block rating while above 40% health."),
                "minors": [
                    eff("Chống Đỡ Bền Bỉ (Tireless Guard)", "Tireless Guard", "minor",
                        "Blocking a hit restores 1.5% health (once per 1.5 s)."),
                    eff("Tĩnh Thủ Dưỡng Khí (Calm Guard, Rest Qi)", "Calm Guard, Rest Qi", "minor",
                        "+10% qi regen while you have a shield."),
                ],
            },
        ],
        "capstones": [
            cap("phan_xung", "Thiết Thuẫn Phản Xung (Iron Bastion Counter-Ram)", "Iron Bastion Counter-Ram", "keystone",
                "Every blocked hit triggers a blunt shield-ram (75% power, once per 0.6 s) and returns 25% damage; -25% evade.",
                "-25% evade"),
            cap("tran_ap", "Trọng Thuẫn Chấn Kích (Juggernaut Shield Slam)", "Juggernaut Shield Slam", "keystone",
                "+30 block rating and +28% more damage while you have a shield; -20% art speed.",
                "-20% art speed"),
            cap("bat_dong", "Bất Động Thành Lũy (Immovable Iron Citadel)", "Immovable Iron Citadel", "keystone",
                "You stand unmoved, double your block effectiveness, and take 25% less damage while shielded; you cannot evade.",
                "You cannot evade"),
        ],
    },
]


# =============================================================================
# Rival Pairs & Capstone Tags
# =============================================================================
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("phu_axe", "Mountain-Splitting Cleave"), ("phien", "Grace of the Unfolding Fan")),
    (("thuan_bash", "Immovable Iron Citadel"), ("trao", "Apex Predator's Rend")),
    (("con", "Whirlwind Staff Cadence"), ("chuy", "Earth-Shaking Tremor")),
    (("tien_whip", "No Escape from the Lash"), ("chi_finger", "One-Finger Meridian Seal")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# =============================================================================
# Combat Engine & World Effects
# =============================================================================
EFFECTS: dict[str, dict[str, Any]] = {
    # --- 095. Côn Đạo (con) ---
    "Eight-Direction Sweep": _dao_eff(
        "con",
        "Your weapon hits sweep all ward shields at 30% effectiveness and deal +15% more damage against foes with off_guard.",
        [
            {"id": "eff:Eight-Direction Sweep sweep", "on": "always", "do": [{"mod": {"sweep_wards": 1}}]},
            {
                "id": "eff:Eight-Direction Sweep og",
                "on": "always",
                "if": [{"read": "foe.status.off_guard", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 15}}],
            },
        ],
    ),
    "Opening Staff Arc": _dao_eff(
        "con",
        "At fight start, gain +12% weapon attack and +10% accuracy for 6 s.",
        [
            {
                "id": "eff:Opening Staff Arc",
                "on": "fight_start",
                "do": [{"mod": {"dmg_more": 12, "acc": 10, "for": 6}}],
            }
        ],
    ),
    "Rippling Staff Shadow": _dao_eff(
        "con",
        "Weapon hits apply off_guard for 3 s (once per 2 s).",
        [
            {
                "id": "eff:Rippling Staff Shadow",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"cooldown": 2.0},
                "do": [{"status": {"id": "off_guard", "to": "foe", "stacks": 1, "for": 3}}],
            }
        ],
    ),
    "Startling Stagger": _dao_eff(
        "con",
        "Your crits apply off_guard and weighed for 3 s, and deal +18% more damage to weighed foes.",
        [
            {
                "id": "eff:Startling Stagger crit",
                "on": "crit",
                "do": [
                    {"status": {"id": "off_guard", "to": "foe", "stacks": 1, "for": 3}},
                    {"status": {"id": "weighed", "to": "foe", "stacks": 1, "for": 3}},
                ],
            },
            {
                "id": "eff:Startling Stagger dmg",
                "on": "always",
                "if": [{"read": "foe.status.weighed", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 18}}],
            },
        ],
    ),
    "Break the Guard": _dao_eff(
        "con",
        "Weapon hits against a blocking foe reduce their block effectiveness by +12% penetration for 3 s.",
        [
            {
                "id": "eff:Break the Guard",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "do": [{"mod": {"pen": 12, "for": 3}}],
            }
        ],
    ),
    "Tip-Weighted Force": _dao_eff(
        "con",
        "+10% physical penetration while wielding a weapon.",
        [{"id": "eff:Tip-Weighted Force", "on": "always", "filter": {"dtype": "phys"}, "do": [{"mod": {"pen": 10}}]}],
    ),
    "Sevenfold Staff Cadence": _dao_eff(
        "con",
        "Each weapon hit grants 1 Cadence (cap 6): +4% basic speed and +3% more damage per stack; resets after 4 s without hitting.",
        [
            {
                "id": "eff:Sevenfold Staff Cadence hit",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "do": [{"counter": {"id": "con_cadence", "add": 1}}, {"timer": {"id": "con_cadence_decay", "for": 4}}],
            },
            {
                "id": "eff:Sevenfold Staff Cadence mod",
                "on": "always",
                "scale": {"read": "own.counter.con_cadence", "per": 1, "cap": 6},
                "do": [{"mod": {"basic_speed": 4, "dmg_more": 3}}],
            },
        ],
        counters=[{"id": "con_cadence", "cap": 6, "growing": True}],
    ),
    "Instant Staff Recovery": _dao_eff(
        "con",
        "Every 3rd basic hit grants +8% art speed for 3 s.",
        [
            {
                "id": "eff:Instant Staff Recovery",
                "on": "hit_landed",
                "filter": {"tags": ["basic"]},
                "limit": {"every": 3},
                "do": [{"mod": {"art_speed": 8, "for": 3}}],
            }
        ],
    ),
    "Daily Staff Drill": _world_eff("con", "+6% training efficiency during seclusion drills.", "seclusion"),
    "First-Reach Advantage": _dao_eff(
        "con",
        "For the first 8 s of combat, gain +20% basic speed, +15% accuracy, and +12% more damage.",
        [
            {
                "id": "eff:First-Reach Advantage",
                "on": "fight_start",
                "do": [{"mod": {"basic_speed": 20, "acc": 15, "dmg_more": 12, "for": 8}}],
            }
        ],
    ),
    "Keep at Bay": _dao_eff(
        "con",
        "When you land a hit, gain +8 block rating for 2.5 s.",
        [{"id": "eff:Keep at Bay", "on": "hit_landed", "do": [{"mod": {"block": 8, "for": 2.5}}]}],
    ),
    "Path-Clearing Stance": _world_eff("con", "+5% travel speed on the world map.", "travel"),
    "Staff Calms the Gale": _dao_eff(
        "con",
        "Blocking a hit grants +15% more damage on your next weapon hit within 3 s and restores 2% qi.",
        [
            {
                "id": "eff:Staff Calms the Gale",
                "on": "blocked",
                "do": [{"mod": {"dmg_more": 15, "for": 3}}, {"gain_qi": {"share": 0.02}}],
            }
        ],
    ),
    "Unmoved by Eight Winds": _dao_eff(
        "con",
        "+12 block rating while above 50% health.",
        [
            {
                "id": "eff:Unmoved by Eight Winds",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
                "do": [{"mod": {"block": 12}}],
            }
        ],
    ),
    "Sheathe the Staff": _dao_eff(
        "con",
        "Gain +8% health regen for 4 s after blocking.",
        [{"id": "eff:Sheathe the Staff", "on": "blocked", "do": [{"mod": {"hregen": 8, "for": 4}}]}],
    ),
    "Whirlwind Staff Cadence": _dao_eff(
        "con",
        "Every 4th weapon hit fires a bonus sweeping weapon hit (65% power); you take +10% more damage if you have not blocked recently.",
        [
            {
                "id": "eff:Whirlwind Staff Cadence hit",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"every": 4, "cooldown": 0.6},
                "do": [{"free_hit": {"c_trig": 0.65, "dtype": "phys", "tags": ["weapon"]}}],
            },
            {"id": "eff:Whirlwind Staff Cadence trade", "on": "always", "do": [{"mod": {"dampen_taken": -10}}]},
        ],
    ),
    "Heaven-Sweeping Reach": _dao_eff(
        "con",
        "Your weapon hits sweep all ward shields and deal +25% more damage against off_guard or weighed foes; -15% evade.",
        [
            {"id": "eff:Heaven-Sweeping Reach sweep", "on": "always", "do": [{"mod": {"sweep_wards": 1, "evade": -15}}]},
            {
                "id": "eff:Heaven-Sweeping Reach og",
                "on": "always",
                "if": [{"read": "foe.status.off_guard", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 25}}],
            },
        ],
    ),
    "Unshaken Staff Anchor": _dao_eff(
        "con",
        "You stand unmoved with +30 block rating and +20% more damage; -20% evade.",
        [
            {
                "id": "eff:Unshaken Staff Anchor",
                "on": "always",
                "do": [{"mod": {"unmoved": 1, "block": 30, "dmg_more": 20, "evade": -20}}],
            }
        ],
    ),

    # --- 096. Phủ Đạo (phu_axe) ---
    "Mountain-Cleaving Blow": _dao_eff(
        "phu_axe",
        "Your slow weapon arts deal +25% more damage and gain +15% crit damage.",
        [
            {
                "id": "eff:Mountain-Cleaving Blow",
                "on": "always",
                "filter": {"tags": ["slow", "weapon"]},
                "do": [{"mod": {"dmg_more": 25, "crit_mult": 15}}],
            }
        ],
    ),
    "Crushing Heft": _dao_eff(
        "phu_axe",
        "Weapon hits against foes above 65% health gain +12% more damage.",
        [
            {
                "id": "eff:Crushing Heft",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.65}],
                "do": [{"mod": {"dmg_more": 12}}],
            }
        ],
    ),
    "Honing the Great Bit": _world_eff("phu_axe", "+8% refining success when forging heavy weapons.", "refining"),
    "Sundered Armor": _dao_eff(
        "phu_axe",
        "Your weapon crits apply sundered for 5 s, and you deal +20% more damage to sundered foes.",
        [
            {
                "id": "eff:Sundered Armor crit",
                "on": "crit",
                "do": [{"status": {"id": "sundered", "to": "foe", "stacks": 1, "for": 5}}],
            },
            {
                "id": "eff:Sundered Armor dmg",
                "on": "always",
                "if": [{"read": "foe.status.sundered", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 20}}],
            },
        ],
    ),
    "Split the Body Guard": _dao_eff(
        "phu_axe",
        "+14% physical penetration against sundered foes.",
        [
            {
                "id": "eff:Split the Body Guard",
                "on": "always",
                "if": [{"read": "foe.status.sundered", "op": ">", "value": 0}],
                "do": [{"mod": {"pen": 14}}],
            }
        ],
    ),
    "Deep Cleave Mark": _dao_eff(
        "phu_axe",
        "Weapon hits extend sundered on the target (apply 1 stack, once per 3 s).",
        [
            {
                "id": "eff:Deep Cleave Mark",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"cooldown": 3.0},
                "do": [{"status": {"id": "sundered", "to": "foe", "stacks": 1, "for": 4}}],
            }
        ],
    ),
    "Gathering Axe Momentum": _dao_eff(
        "phu_axe",
        "Each slow art fired grants 1 Axe Heft (cap 5): +7% more damage and +4% physical penetration per stack.",
        [
            {
                "id": "eff:Gathering Axe Momentum add",
                "on": "art_fired",
                "filter": {"tags": ["slow"]},
                "do": [{"counter": {"id": "phu_heft", "add": 1}}],
            },
            {
                "id": "eff:Gathering Axe Momentum mod",
                "on": "always",
                "scale": {"read": "own.counter.phu_heft", "per": 1, "cap": 5},
                "do": [{"mod": {"dmg_more": 7, "pen": 4}}],
            },
        ],
        counters=[{"id": "phu_heft", "cap": 5, "growing": True}],
    ),
    "Grounded Backswing": _dao_eff(
        "phu_axe",
        "At fight start, begin with 2 Axe Heft stacks.",
        [{"id": "eff:Grounded Backswing", "on": "fight_start", "do": [{"counter": {"id": "phu_heft", "add": 2}}]}],
        counters=[{"id": "phu_heft", "cap": 5, "growing": True}],
    ),
    "Surging Blood-Qi": _dao_eff(
        "phu_axe",
        "+10% crit damage while you hold Axe Heft.",
        [
            {
                "id": "eff:Surging Blood-Qi",
                "on": "always",
                "if": [{"read": "own.counter.phu_heft", "op": ">", "value": 0}],
                "do": [{"mod": {"crit_mult": 10}}],
            }
        ],
        counters=[{"id": "phu_heft", "cap": 5, "growing": True}],
    ),
    "Shatter Every Shield": _dao_eff(
        "phu_axe",
        "When you break a foe's shield, deal a bonus physical cleave hit (80% power) and apply sundered for 5 s.",
        [
            {
                "id": "eff:Shatter Every Shield",
                "on": "shield_broken",
                "limit": {"cooldown": 1.0},
                "do": [
                    {"free_hit": {"c_trig": 0.8, "dtype": "phys", "tags": ["weapon"]}},
                    {"status": {"id": "sundered", "to": "foe", "stacks": 1, "for": 5}},
                ],
            }
        ],
    ),
    "Shield-Cracking Bit": _dao_eff(
        "phu_axe",
        "Deal +20% more damage while the foe has a shield up.",
        [
            {
                "id": "eff:Shield-Cracking Bit",
                "on": "always",
                "if": [{"read": "foe.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 20}}],
            }
        ],
    ),
    "Ruin the Guard": _dao_eff(
        "phu_axe",
        "Weapon hits strip 1 earth or metal buff on crit (once per 3 s).",
        [
            {
                "id": "eff:Ruin the Guard",
                "on": "crit",
                "limit": {"cooldown": 3.0},
                "do": [{"strip": {"kind": "buff", "count": 1}}],
            }
        ],
    ),
    "Overbearing Axe Descent": _dao_eff(
        "phu_axe",
        "Your weapon hits ignore 100% of enemy block when you crit and grant +15% crit damage for 4 s.",
        [
            {
                "id": "eff:Overbearing Axe Descent",
                "on": "crit",
                "do": [{"mod": {"ignore_block": 1, "crit_mult": 15, "for": 4}}],
            }
        ],
    ),
    "Intimidating Presence": _dao_eff(
        "phu_axe",
        "Foes hit by your slow arts suffer afraid for 2.5 s (once per 5 s).",
        [
            {
                "id": "eff:Intimidating Presence",
                "on": "hit_landed",
                "filter": {"tags": ["slow"]},
                "limit": {"cooldown": 5.0},
                "do": [{"status": {"id": "afraid", "to": "foe", "stacks": 1, "for": 2.5}}],
            }
        ],
    ),
    "Fearless Advance": _world_eff("phu_axe", "+10% mission income from martial bounty contracts.", "missions"),
    "Mountain-Splitting Cleave": _dao_eff(
        "phu_axe",
        "Your slow weapon arts always crit and deal +35% more damage; -20% basic speed.",
        [
            {
                "id": "eff:Mountain-Splitting Cleave art",
                "on": "always",
                "filter": {"tags": ["slow", "weapon"]},
                "do": [{"mod": {"sure_crit": 1, "dmg_more": 35}}],
            },
            {"id": "eff:Mountain-Splitting Cleave trade", "on": "always", "do": [{"mod": {"basic_speed": -20}}]},
        ],
    ),
    "Sundered Bastion": _dao_eff(
        "phu_axe",
        "Breaking a shield grants +25% physical penetration for 5 s and applies 2 sundered stacks; no evade.",
        [
            {
                "id": "eff:Sundered Bastion break",
                "on": "shield_broken",
                "do": [
                    {"mod": {"pen": 25, "for": 5}},
                    {"status": {"id": "sundered", "to": "foe", "stacks": 2, "for": 5}},
                ],
            },
            {"id": "eff:Sundered Bastion trade", "on": "always", "do": [{"mod": {"no_evade": 1}}]},
        ],
    ),
    "Overwhelming Weight": _dao_eff(
        "phu_axe",
        "Your weapon hits ignore enemy block and deal +30% more damage against foes above 50% health; -25% art speed.",
        [
            {"id": "eff:Overwhelming Weight block", "on": "always", "do": [{"mod": {"ignore_block": 1, "art_speed": -25}}]},
            {
                "id": "eff:Overwhelming Weight dmg",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": ">=", "value": 0.5}],
                "do": [{"mod": {"dmg_more": 30}}],
            },
        ],
    ),

    # --- 097. Chùy Đạo (chuy) ---
    "Concussive Shockwave": _dao_eff(
        "chuy",
        "Every 3rd weapon hit emits a concussive shockwave (60% power) and applies weighed for 4 s.",
        [
            {
                "id": "eff:Concussive Shockwave",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"every": 3, "cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.6, "dtype": "phys", "tags": ["weapon"]}},
                    {"status": {"id": "weighed", "to": "foe", "stacks": 1, "for": 4}},
                ],
            }
        ],
    ),
    "Ringing Blow": _dao_eff(
        "chuy",
        "Weapon hits deal +12% more damage to weighed foes.",
        [
            {
                "id": "eff:Ringing Blow",
                "on": "always",
                "if": [{"read": "foe.status.weighed", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 12}}],
            }
        ],
    ),
    "Deep Concussion": _dao_eff(
        "chuy",
        "+10% status duration on your physical hits.",
        [{"id": "eff:Deep Concussion", "on": "always", "filter": {"dtype": "phys"}, "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Thousand-Catty Mace": _dao_eff(
        "chuy",
        "While above 60% health, gain +20% more damage and +15% status resist.",
        [
            {
                "id": "eff:Thousand-Catty Mace",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}],
                "do": [{"mod": {"dmg_more": 20, "status_resist": 15}}],
            }
        ],
    ),
    "Mace Braced Stance": _dao_eff(
        "chuy",
        "+12% defense while wielding a weapon.",
        [{"id": "eff:Mace Braced Stance", "on": "always", "do": [{"mod": {"dampen_taken": 8}}]}],
    ),
    "Sinew and Bone Tempering": _world_eff("chuy", "+8% body-tempering cultivation efficiency.", "cultivation"),
    "Limb-Numbing Tremor": _dao_eff(
        "chuy",
        "Weapon hits against weighed foes apply paralytic for 3 s (once per 3 s), and you deal +16% more damage to paralytic foes.",
        [
            {
                "id": "eff:Limb-Numbing Tremor apply",
                "on": "hit_landed",
                "if": [{"read": "foe.status.weighed", "op": ">", "value": 0}],
                "limit": {"cooldown": 3.0},
                "do": [{"status": {"id": "paralytic", "to": "foe", "stacks": 1, "for": 3}}],
            },
            {
                "id": "eff:Limb-Numbing Tremor dmg",
                "on": "always",
                "if": [{"read": "foe.status.paralytic", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 16}}],
            },
        ],
    ),
    "Slowed Cadence": _dao_eff(
        "chuy",
        "Paralytic foes are easier to strike (+15% accuracy against paralytic foes).",
        [
            {
                "id": "eff:Slowed Cadence",
                "on": "always",
                "if": [{"read": "foe.status.paralytic", "op": ">", "value": 0}],
                "do": [{"mod": {"acc": 15}}],
            }
        ],
    ),
    "Hammering Follow-Up": _dao_eff(
        "chuy",
        "Gain +10% art speed for 3 s after applying paralytic.",
        [
            {
                "id": "eff:Hammering Follow-Up",
                "on": "status_applied",
                "filter": {"status": ["paralytic"]},
                "do": [{"mod": {"art_speed": 10, "for": 3}}],
            }
        ],
    ),
    "Bone-Bypassing Force": _dao_eff(
        "chuy",
        "Your physical weapon hits bypass 22% of enemy defenses and gain +15% physical penetration.",
        [
            {
                "id": "eff:Bone-Bypassing Force",
                "on": "always",
                "filter": {"dtype": "phys"},
                "do": [{"mod": {"bypass": 22, "pen": 15}}],
            }
        ],
    ),
    "Crush the Shell": _dao_eff(
        "chuy",
        "Deal +15% more damage while the foe has a shield.",
        [
            {
                "id": "eff:Crush the Shell",
                "on": "always",
                "if": [{"read": "foe.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 15}}],
            }
        ],
    ),
    "Ore and Stone Assay": _world_eff("chuy", "+8% refining quality chance on heavy metal gear.", "refining"),
    "Triple Aftershock": _dao_eff(
        "chuy",
        "When you apply weighed or paralytic, store 1 Echo (cap 3): your next art consumes all Echoes for +12% more damage per stack.",
        [
            {
                "id": "eff:Triple Aftershock gain",
                "on": "status_applied",
                "filter": {"status": ["weighed", "paralytic"]},
                "do": [{"counter": {"id": "chuy_echo", "add": 1}}],
            },
            {
                "id": "eff:Triple Aftershock mod",
                "on": "always",
                "scale": {"read": "own.counter.chuy_echo", "per": 1, "cap": 3},
                "do": [{"mod": {"dmg_more": 12}}],
            },
            {
                "id": "eff:Triple Aftershock spend",
                "on": "art_fired",
                "do": [{"counter": {"id": "chuy_echo", "set": 0}}],
            },
        ],
        counters=[{"id": "chuy_echo", "cap": 3, "growing": True}],
    ),
    "Resonant Guard": _dao_eff(
        "chuy",
        "Gain +10 block rating while you hold any Echo stack.",
        [
            {
                "id": "eff:Resonant Guard",
                "on": "always",
                "if": [{"read": "own.counter.chuy_echo", "op": ">", "value": 0}],
                "do": [{"mod": {"block": 10}}],
            }
        ],
        counters=[{"id": "chuy_echo", "cap": 3, "growing": True}],
    ),
    "Steady the Mind": _dao_eff(
        "chuy",
        "+10% timer resist against foe slowdowns.",
        [{"id": "eff:Steady the Mind", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Earth-Shaking Tremor": _dao_eff(
        "chuy",
        "Every 3rd weapon hit applies weighed and paralytic and deals +30% more damage; -20% basic speed.",
        [
            {
                "id": "eff:Earth-Shaking Tremor",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"every": 3},
                "do": [
                    {"status": {"id": "weighed", "to": "foe", "stacks": 1, "for": 4}},
                    {"status": {"id": "paralytic", "to": "foe", "stacks": 1, "for": 3}},
                    {"mod": {"dmg_more": 30, "for": 2}},
                ],
            },
            {"id": "eff:Earth-Shaking Tremor trade", "on": "always", "do": [{"mod": {"basic_speed": -20}}]},
        ],
    ),
    "Bone-Bypassing Impact": _dao_eff(
        "chuy",
        "+35% damage bypass and +20% physical penetration on physical hits; you cannot gain qi on hit.",
        [
            {
                "id": "eff:Bone-Bypassing Impact",
                "on": "always",
                "filter": {"dtype": "phys"},
                "do": [{"mod": {"bypass": 35, "pen": 20}}],
            },
            {"id": "eff:Bone-Bypassing Impact trade", "on": "always", "do": [{"mod": {"no_gain_on_hit": 1}}]},
        ],
    ),
    "Thunderous Nerve-Jolt": _dao_eff(
        "chuy",
        "Applying paralytic triggers an immediate blunt tremor hit (55% power, once per 1.2 s); -20% evade.",
        [
            {
                "id": "eff:Thunderous Nerve-Jolt",
                "on": "status_applied",
                "filter": {"status": ["paralytic"]},
                "limit": {"cooldown": 1.2},
                "do": [{"free_hit": {"c_trig": 0.55, "dtype": "phys", "tags": ["weapon"]}}],
            },
            {"id": "eff:Thunderous Nerve-Jolt trade", "on": "always", "do": [{"mod": {"evade": -20}}]},
        ],
    ),

    # --- 098. Tiên Đạo (tien_whip) ---
    "Air-Cracking Long Lash": _dao_eff(
        "tien_whip",
        "Your weapon hits gain +20% accuracy and deal +18% more damage against snared or hooked foes.",
        [
            {"id": "eff:Air-Cracking Long Lash acc", "on": "always", "do": [{"mod": {"acc": 20}}]},
            {
                "id": "eff:Air-Cracking Long Lash dmg",
                "on": "always",
                "if": [{"read": "foe.status.snared", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 18}}],
            },
        ],
    ),
    "Wind-Snapping Tip": _dao_eff(
        "tien_whip",
        "At fight start, gain +20% crit chance for 5 s.",
        [{"id": "eff:Wind-Snapping Tip", "on": "fight_start", "do": [{"mod": {"crit": 20, "for": 5}}]}],
    ),
    "Beast-Taming Crack": _world_eff("tien_whip", "+8% spirit beast taming chance.", "spirit_beast"),
    "Serpent's Snare": _dao_eff(
        "tien_whip",
        "Weapon hits apply snared for 4 s (once per 2 s); crits also apply hooked for 3 s.",
        [
            {
                "id": "eff:Serpent's Snare hit",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"cooldown": 2.0},
                "do": [{"status": {"id": "snared", "to": "foe", "stacks": 1, "for": 4}}],
            },
            {
                "id": "eff:Serpent's Snare crit",
                "on": "crit",
                "limit": {"cooldown": 2.0},
                "do": [{"status": {"id": "hooked", "to": "foe", "stacks": 1, "for": 3}}],
            },
        ],
    ),
    "Yank the Rhythm": _dao_eff(
        "tien_whip",
        "Applying snared grants you +10% art speed for 3 s.",
        [
            {
                "id": "eff:Yank the Rhythm",
                "on": "status_applied",
                "filter": {"status": ["snared"]},
                "do": [{"mod": {"art_speed": 10, "for": 3}}],
            }
        ],
    ),
    "Hook the Gap": _dao_eff(
        "tien_whip",
        "+12% physical penetration against hooked foes.",
        [
            {
                "id": "eff:Hook the Gap",
                "on": "always",
                "if": [{"read": "foe.status.hooked", "op": ">", "value": 0}],
                "do": [{"mod": {"pen": 12}}],
            }
        ],
    ),
    "Nine-Section Binding": _dao_eff(
        "tien_whip",
        "When a foe has both snared and hooked, your next weapon art binds them (bound for 3 s) and deals +22% more damage.",
        [
            {
                "id": "eff:Nine-Section Binding",
                "on": "art_fired",
                "if": [
                    {"read": "foe.status.snared", "op": ">", "value": 0},
                    {"read": "foe.status.hooked", "op": ">", "value": 0},
                ],
                "do": [
                    {"status": {"id": "bound", "to": "foe", "stacks": 1, "for": 3}},
                    {"mod": {"dmg_more": 22, "for": 2}},
                ],
            }
        ],
    ),
    "Tighten the Noose": _dao_eff(
        "tien_whip",
        "Deal +15% more damage against bound foes.",
        [
            {
                "id": "eff:Tighten the Noose",
                "on": "always",
                "if": [{"read": "foe.status.bound", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 15}}],
            }
        ],
    ),
    "No Slipping Away": _dao_eff(
        "tien_whip",
        "+15% status duration on your control marks.",
        [{"id": "eff:No Slipping Away", "on": "always", "do": [{"mod": {"status_dur": 15}}]}],
    ),
    "Punish Every Evade": _dao_eff(
        "tien_whip",
        "Whenever your attack is evaded, immediately lash back with a free weapon hit (75% power) and apply snared for 3 s.",
        [
            {
                "id": "eff:Punish Every Evade",
                "on": "was_evaded",
                "limit": {"cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.75, "dtype": "phys", "tags": ["weapon"]}},
                    {"status": {"id": "snared", "to": "foe", "stacks": 1, "for": 3}},
                ],
            }
        ],
    ),
    "Read the Sidestep": _dao_eff(
        "tien_whip",
        "After an attack is evaded, gain +25% accuracy for 4 s.",
        [{"id": "eff:Read the Sidestep", "on": "was_evaded", "do": [{"mod": {"acc": 25, "for": 4}}]}],
    ),
    "Whip-Crack Tempo": _dao_eff(
        "tien_whip",
        "+8% basic speed while the foe is snared.",
        [
            {
                "id": "eff:Whip-Crack Tempo",
                "on": "always",
                "if": [{"read": "foe.status.snared", "op": ">", "value": 0}],
                "do": [{"mod": {"basic_speed": 8}}],
            }
        ],
    ),
    "Spirit Serpent Strikes": _dao_eff(
        "tien_whip",
        "Evading an attack grants +18% crit chance and +15% more damage on your next weapon hit within 3 s.",
        [{"id": "eff:Spirit Serpent Strikes", "on": "evaded", "do": [{"mod": {"crit": 18, "dmg_more": 15, "for": 3}}]}],
    ),
    "Whirling Lash Veil": _dao_eff(
        "tien_whip",
        "+10% evade while wielding a weapon.",
        [{"id": "eff:Whirling Lash Veil", "on": "always", "do": [{"mod": {"evade": 10}}]}],
    ),
    "Winding Trail": _world_eff("tien_whip", "+8% escape chance in world encounters.", "travel"),
    "No Escape from the Lash": _dao_eff(
        "tien_whip",
        "Whenever a foe evades your attack, lash them with a free hit (85% power) and apply bound for 2.5 s; -15 block rating.",
        [
            {
                "id": "eff:No Escape from the Lash",
                "on": "was_evaded",
                "limit": {"cooldown": 0.6},
                "do": [
                    {"free_hit": {"c_trig": 0.85, "dtype": "phys", "tags": ["weapon"]}},
                    {"status": {"id": "bound", "to": "foe", "stacks": 1, "for": 2.5}},
                ],
            },
            {"id": "eff:No Escape from the Lash trade", "on": "always", "do": [{"mod": {"block": -15}}]},
        ],
    ),
    "Serpent's Shackling Coil": _dao_eff(
        "tien_whip",
        "Every 2nd weapon art applies snared and hooked and grants +25% more damage against bound foes; -20% ward power.",
        [
            {
                "id": "eff:Serpent's Shackling Coil art",
                "on": "art_fired",
                "filter": {"tags": ["weapon"]},
                "limit": {"every": 2},
                "do": [
                    {"status": {"id": "snared", "to": "foe", "stacks": 1, "for": 4}},
                    {"status": {"id": "hooked", "to": "foe", "stacks": 1, "for": 4}},
                ],
            },
            {
                "id": "eff:Serpent's Shackling Coil dmg",
                "on": "always",
                "if": [{"read": "foe.status.bound", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 25}}],
            },
            {"id": "eff:Serpent's Shackling Coil trade", "on": "always", "do": [{"mod": {"ward_pct": -20}}]},
        ],
    ),
    "Nine-Ring Soul Hook": _dao_eff(
        "tien_whip",
        "Your hits apply hooked and deal +25% more damage to hooked foes, plus +30% accuracy; -15% healing.",
        [
            {
                "id": "eff:Nine-Ring Soul Hook hit",
                "on": "hit_landed",
                "limit": {"cooldown": 2.0},
                "do": [{"status": {"id": "hooked", "to": "foe", "stacks": 1, "for": 4}}],
            },
            {
                "id": "eff:Nine-Ring Soul Hook dmg",
                "on": "always",
                "if": [{"read": "foe.status.hooked", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 25}}],
            },
            {"id": "eff:Nine-Ring Soul Hook acc", "on": "always", "do": [{"mod": {"acc": 30, "healing": -15}}]},
        ],
    ),

    # --- 099. Phiến Đạo (phien) ---
    "Breeze-Blade Gust": _dao_eff(
        "phien",
        "Your fan arts deal +20% more damage and grant +10% art speed for 3 s on cast.",
        [
            {"id": "eff:Breeze-Blade Gust dmg", "on": "always", "filter": {"tags": ["fan"]}, "do": [{"mod": {"dmg_more": 20}}]},
            {"id": "eff:Breeze-Blade Gust spd", "on": "art_fired", "filter": {"tags": ["fan"]}, "do": [{"mod": {"art_speed": 10, "for": 3}}]},
        ],
    ),
    "Wind-Lifted Wrist": _dao_eff(
        "phien",
        "+10% wind damage while wielding a fan.",
        [{"id": "eff:Wind-Lifted Wrist", "on": "always", "filter": {"element": "wind"}, "do": [{"mod": {"dmg_more": 10}}]}],
    ),
    "Fold the Fan, Gather Qi": _dao_eff(
        "phien",
        "Firing a fan art restores 2% qi (once per 2 s).",
        [
            {
                "id": "eff:Fold the Fan, Gather Qi",
                "on": "art_fired",
                "filter": {"tags": ["fan"]},
                "limit": {"cooldown": 2.0},
                "do": [{"gain_qi": {"share": 0.02}}],
            }
        ],
    ),
    "Fan-Shadow Concealed Needles": _dao_eff(
        "phien",
        "Every 3rd fan or pierce hit fires a concealed needle (50% power) that applies 1 bleed stack.",
        [
            {
                "id": "eff:Fan-Shadow Concealed Needles",
                "on": "hit_landed",
                "filter": {"tags": ["fan"]},
                "limit": {"every": 3, "cooldown": 0.7},
                "do": [
                    {"free_hit": {"c_trig": 0.5, "dtype": "phys", "tags": ["pierce"]}},
                    {"status": {"id": "bleed", "to": "foe", "stacks": 1, "for": 5}},
                ],
            }
        ],
    ),
    "Needle-Sharp Tip": _dao_eff(
        "phien",
        "+12% pierce damage while above 50% health.",
        [
            {
                "id": "eff:Needle-Sharp Tip",
                "on": "always",
                "filter": {"tags": ["pierce"]},
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
                "do": [{"mod": {"pierce": 12}}],
            }
        ],
    ),
    "Concealed Needle Craft": _world_eff("phien", "+8% talisman ink efficiency in crafting.", "talisman_craft"),
    "Iron-Ribbed Bulwark": _dao_eff(
        "phien",
        "Blocking a hit grants +12% evade for 3 s and empowers your next fan art with +18% more damage.",
        [{"id": "eff:Iron-Ribbed Bulwark", "on": "blocked", "do": [{"mod": {"evade": 12, "dmg_more": 18, "for": 3}}]}],
    ),
    "Soft Block": _dao_eff(
        "phien",
        "+10 block rating while you have a fan slotted.",
        [{"id": "eff:Soft Block", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Wind-Tamed Coat": _dao_eff(
        "phien",
        "+10% physical resistance when above 60% health.",
        [
            {
                "id": "eff:Wind-Tamed Coat",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}],
                "do": [{"mod": {"resist": 10}}],
            }
        ],
    ),
    "Startled-Swan Fan Dance": _dao_eff(
        "phien",
        "Evading an attack grants +15% art speed and +15% crit chance for 3 s.",
        [{"id": "eff:Startled-Swan Fan Dance", "on": "evaded", "do": [{"mod": {"art_speed": 15, "crit": 15, "for": 3}}]}],
    ),
    "Sleeve-Breeze Grace": _dao_eff(
        "phien",
        "+8% evade after firing a fan art (for 2.5 s).",
        [{"id": "eff:Sleeve-Breeze Grace", "on": "art_fired", "filter": {"tags": ["fan"]}, "do": [{"mod": {"evade": 8, "for": 2.5}}]}],
    ),
    "Poised Bearing": _world_eff("phien", "+8% co duyen luck in social encounters.", "world_social"),
    "Gathering Fan Tempest": _dao_eff(
        "phien",
        "Each fan art fired grants 1 Gale (cap 5): +5% more damage and +2% evade per stack.",
        [
            {
                "id": "eff:Gathering Fan Tempest add",
                "on": "art_fired",
                "filter": {"tags": ["fan"]},
                "do": [{"counter": {"id": "phien_gale", "add": 1}}],
            },
            {
                "id": "eff:Gathering Fan Tempest mod",
                "on": "always",
                "scale": {"read": "own.counter.phien_gale", "per": 1, "cap": 5},
                "do": [{"mod": {"dmg_more": 5, "evade": 2}}],
            },
        ],
        counters=[{"id": "phien_gale", "cap": 5, "growing": True}],
    ),
    "Flick of the Wrist": _dao_eff(
        "phien",
        "Start each fight with 2 Gale stacks.",
        [{"id": "eff:Flick of the Wrist", "on": "fight_start", "do": [{"counter": {"id": "phien_gale", "add": 2}}]}],
        counters=[{"id": "phien_gale", "cap": 5, "growing": True}],
    ),
    "Dispel the Haze": _dao_eff(
        "phien",
        "At 5 Gale, your next fan art cleanses 1 debuff on you (once per 6 s).",
        [
            {
                "id": "eff:Dispel the Haze",
                "on": "art_fired",
                "filter": {"tags": ["fan"]},
                "if": [{"read": "own.counter.phien_gale", "op": ">=", "value": 5}],
                "limit": {"cooldown": 6.0},
                "do": [{"cleanse": {"kind": "debuff", "count": 1}}],
            }
        ],
        counters=[{"id": "phien_gale", "cap": 5, "growing": True}],
    ),
    "Gale-Ribbed Iron Fan": _dao_eff(
        "phien",
        "Your fan arts deal +30% more damage and gain +20% art speed; -20% all resistances.",
        [
            {"id": "eff:Gale-Ribbed Iron Fan art", "on": "always", "filter": {"tags": ["fan"]}, "do": [{"mod": {"dmg_more": 30, "art_speed": 20}}]},
            {"id": "eff:Gale-Ribbed Iron Fan trade", "on": "always", "do": [{"mod": {"resist": -20}}]},
        ],
    ),
    "Thousand Concealed Needles": _dao_eff(
        "phien",
        "On evade or block, launch a concealed needle (55% power, applies bleed, once per 0.8 s); -15% health regen.",
        [
            {
                "id": "eff:Thousand Concealed Needles evade",
                "on": "evaded",
                "limit": {"cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.55, "dtype": "phys", "tags": ["pierce"]}},
                    {"status": {"id": "bleed", "to": "foe", "stacks": 1, "for": 5}},
                ],
            },
            {
                "id": "eff:Thousand Concealed Needles block",
                "on": "blocked",
                "limit": {"cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.55, "dtype": "phys", "tags": ["pierce"]}},
                    {"status": {"id": "bleed", "to": "foe", "stacks": 1, "for": 5}},
                ],
            },
            {"id": "eff:Thousand Concealed Needles trade", "on": "always", "do": [{"mod": {"hregen": -15}}]},
        ],
    ),
    "Grace of the Unfolding Fan": _dao_eff(
        "phien",
        "+18% evade, +18 block rating, and each fan art grants +6% more damage (cap 5); -20% life leech.",
        [
            {"id": "eff:Grace of the Unfolding Fan base", "on": "always", "do": [{"mod": {"evade": 18, "block": 18, "leech_hp": -20}}]},
            {
                "id": "eff:Grace of the Unfolding Fan add",
                "on": "art_fired",
                "filter": {"tags": ["fan"]},
                "do": [{"counter": {"id": "phien_grace", "add": 1}}],
            },
            {
                "id": "eff:Grace of the Unfolding Fan mod",
                "on": "always",
                "scale": {"read": "own.counter.phien_grace", "per": 1, "cap": 5},
                "do": [{"mod": {"dmg_more": 6}}],
            },
        ],
        counters=[{"id": "phien_grace", "cap": 5, "growing": True}],
    ),

    # --- 100. Chỉ Đạo (chi_finger) ---
    "One-Finger Acupoint": _dao_eff(
        "chi_finger",
        "Your crits apply sealed_meridian for 4 s, and you deal +20% more damage to sealed_meridian foes.",
        [
            {
                "id": "eff:One-Finger Acupoint crit",
                "on": "crit",
                "do": [{"status": {"id": "sealed_meridian", "to": "foe", "stacks": 1, "for": 4}}],
            },
            {
                "id": "eff:One-Finger Acupoint dmg",
                "on": "always",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 20}}],
            },
        ],
    ),
    "Touch the Meridian": _dao_eff(
        "chi_finger",
        "+15% accuracy against foes with sealed_meridian.",
        [
            {
                "id": "eff:Touch the Meridian",
                "on": "always",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "do": [{"mod": {"acc": 15}}],
            }
        ],
    ),
    "Meridian Lore": _world_eff("chi_finger", "+8% alchemy success when brewing meridian pills.", "alchemy"),
    "Single-Point Pierce": _dao_eff(
        "chi_finger",
        "Your pierce hits gain +20% penetration and +18% crit damage.",
        [
            {
                "id": "eff:Single-Point Pierce",
                "on": "always",
                "filter": {"tags": ["pierce"]},
                "do": [{"mod": {"pen": 20, "crit_mult": 18}}],
            }
        ],
    ),
    "Needle-Tipped Finger": _dao_eff(
        "chi_finger",
        "+12% pierce damage while above 60% health.",
        [
            {
                "id": "eff:Needle-Tipped Finger",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}],
                "do": [{"mod": {"pierce": 12}}],
            }
        ],
    ),
    "Point-Break": _dao_eff(
        "chi_finger",
        "Pierce hits bypass 15% of enemy defenses on crit.",
        [{"id": "eff:Point-Break", "on": "crit", "filter": {"tags": ["pierce"]}, "do": [{"mod": {"bypass": 15, "for": 3}}]}],
    ),
    "Seal Meridian, Sever Qi": _dao_eff(
        "chi_finger",
        "When you apply sealed_meridian, also apply qi_disruption for 3 s and burn 4% of the foe's qi (once per 3 s).",
        [
            {
                "id": "eff:Seal Meridian, Sever Qi",
                "on": "status_applied",
                "filter": {"status": ["sealed_meridian"]},
                "limit": {"cooldown": 3.0},
                "do": [
                    {"status": {"id": "qi_disruption", "to": "foe", "stacks": 1, "for": 3}},
                    {"burn_qi": {"share": 0.04, "to": "foe"}},
                ],
            }
        ],
    ),
    "Blocked Meridian": _dao_eff(
        "chi_finger",
        "Deal +14% more damage to foes with qi_disruption.",
        [
            {
                "id": "eff:Blocked Meridian",
                "on": "always",
                "if": [{"read": "foe.status.qi_disruption", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 14}}],
            }
        ],
    ),
    "Extended Seal": _dao_eff(
        "chi_finger",
        "+15% status duration while above 50% qi.",
        [
            {
                "id": "eff:Extended Seal",
                "on": "always",
                "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
                "do": [{"mod": {"status_dur": 15}}],
            }
        ],
    ),
    "Condensed Finger Qi": _dao_eff(
        "chi_finger",
        "Each hit builds 1 Acupoint Mark (cap 5); at 5, your next hit consumes all Marks to always crit and deal +25% more damage.",
        [
            {
                "id": "eff:Condensed Finger Qi add",
                "on": "hit_landed",
                "do": [{"counter": {"id": "chi_mark", "add": 1}}],
            },
            {
                "id": "eff:Condensed Finger Qi mod",
                "on": "always",
                "if": [{"read": "own.counter.chi_mark", "op": ">=", "value": 5}],
                "do": [{"mod": {"sure_crit": 1, "dmg_more": 25}}],
            },
            {
                "id": "eff:Condensed Finger Qi reset",
                "on": "crit",
                "if": [{"read": "own.counter.chi_mark", "op": ">=", "value": 5}],
                "do": [{"counter": {"id": "chi_mark", "set": 0}}],
            },
        ],
        counters=[{"id": "chi_mark", "cap": 5, "growing": True}],
    ),
    "Quick Finger Tempo": _dao_eff(
        "chi_finger",
        "Landing a crit grants +12% art speed for 3 s.",
        [{"id": "eff:Quick Finger Tempo", "on": "crit", "do": [{"mod": {"art_speed": 12, "for": 3}}]}],
    ),
    "Steady Aim": _world_eff("chi_finger", "+8% dao tam mental steadiness.", "character_sheet"),
    "Vital Acupoint Burst": _dao_eff(
        "chi_finger",
        "Every 4th hit on a sealed_meridian foe triggers a vital burst (70% power, pierce) and restores 3% of your qi.",
        [
            {
                "id": "eff:Vital Acupoint Burst",
                "on": "hit_landed",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "limit": {"every": 4, "cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.7, "dtype": "phys", "tags": ["pierce"]}},
                    {"gain_qi": {"share": 0.03}},
                ],
            }
        ],
    ),
    "Draw Residual Qi": _dao_eff(
        "chi_finger",
        "+3% qi gained on crit.",
        [{"id": "eff:Draw Residual Qi", "on": "always", "do": [{"mod": {"qi_on_crit": 3}}]}],
    ),
    "Acupoint Detox": _dao_eff(
        "chi_finger",
        "Landing a crit on a sealed_meridian foe cleanses 1 debuff on you (once per 6 s).",
        [
            {
                "id": "eff:Acupoint Detox",
                "on": "crit",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "limit": {"cooldown": 6.0},
                "do": [{"cleanse": {"kind": "debuff", "count": 1}}],
            }
        ],
    ),
    "One-Finger Meridian Seal": _dao_eff(
        "chi_finger",
        "Your crits apply sealed_meridian and qi_disruption, and you deal +35% more damage to sealed_meridian foes; -20% ward power.",
        [
            {
                "id": "eff:One-Finger Meridian Seal crit",
                "on": "crit",
                "do": [
                    {"status": {"id": "sealed_meridian", "to": "foe", "stacks": 1, "for": 4}},
                    {"status": {"id": "qi_disruption", "to": "foe", "stacks": 1, "for": 3}},
                ],
            },
            {
                "id": "eff:One-Finger Meridian Seal dmg",
                "on": "always",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 35}}],
            },
            {"id": "eff:One-Finger Meridian Seal trade", "on": "always", "do": [{"mod": {"ward_pct": -20}}]},
        ],
    ),
    "Needle-Point Penetration": _dao_eff(
        "chi_finger",
        "+35% pierce damage and +25% physical penetration on pierce hits; -20 block rating.",
        [
            {
                "id": "eff:Needle-Point Penetration",
                "on": "always",
                "filter": {"tags": ["pierce"]},
                "do": [{"mod": {"pierce": 35, "pen": 25}}],
            },
            {"id": "eff:Needle-Point Penetration trade", "on": "always", "do": [{"mod": {"block": -20}}]},
        ],
    ),
    "Nine-Acupoint Rupture": _dao_eff(
        "chi_finger",
        "Every 4th hit on a sealed_meridian foe triggers a vital burst (90% power) and burns 6% foe qi; -15% healing.",
        [
            {
                "id": "eff:Nine-Acupoint Rupture",
                "on": "hit_landed",
                "if": [{"read": "foe.status.sealed_meridian", "op": ">", "value": 0}],
                "limit": {"every": 4, "cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.9, "dtype": "phys", "tags": ["pierce"]}},
                    {"burn_qi": {"share": 0.06, "to": "foe"}},
                ],
            },
            {"id": "eff:Nine-Acupoint Rupture trade", "on": "always", "do": [{"mod": {"healing": -15}}]},
        ],
    ),

    # --- 101. Trảo Đạo (trao) ---
    "Rending Talon Slash": _dao_eff(
        "trao",
        "Your weapon hits apply 1 bleed stack (once per 1.5 s) and deal +15% more damage to bleeding foes.",
        [
            {
                "id": "eff:Rending Talon Slash hit",
                "on": "hit_landed",
                "filter": {"tags": ["weapon"]},
                "limit": {"cooldown": 1.5},
                "do": [{"status": {"id": "bleed", "to": "foe", "stacks": 1, "for": 5}}],
            },
            {
                "id": "eff:Rending Talon Slash dmg",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 15}}],
            },
        ],
    ),
    "First-Blood Talons": _dao_eff(
        "trao",
        "For the first 6 s of combat, gain +15% basic speed and +10% crit chance.",
        [{"id": "eff:First-Blood Talons", "on": "fight_start", "do": [{"mod": {"basic_speed": 15, "crit": 10, "for": 6}}]}],
    ),
    "Peel the Plate": _dao_eff(
        "trao",
        "Weapon hits against bleeding foes gain +12% pierce damage.",
        [
            {
                "id": "eff:Peel the Plate",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">", "value": 0}],
                "do": [{"mod": {"pierce": 12}}],
            }
        ],
    ),
    "Crimson Laceration": _dao_eff(
        "trao",
        "Your crits apply 2 bleed stacks, and bleed ticks deal +25% more damage.",
        [
            {"id": "eff:Crimson Laceration crit", "on": "crit", "do": [{"status": {"id": "bleed", "to": "foe", "stacks": 2, "for": 5}}]},
            {"id": "eff:Crimson Laceration mod", "on": "tick_dealt", "filter": {"status": "bleed"}, "limit": {"cooldown": 2.0}, "do": [{"mod": {"dmg_more": 25, "for": 2}}]},
        ],
    ),
    "Lingering Bleed": _dao_eff(
        "trao",
        "+15% bleed stack duration.",
        [{"id": "eff:Lingering Bleed", "on": "always", "do": [{"mod": {"status_dur": 15, "status": "bleed"}}]}],
    ),
    "Blood-Scented Claw": _dao_eff(
        "trao",
        "Gain +1.5% life leech while the foe is bleeding.",
        [
            {
                "id": "eff:Blood-Scented Claw",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">", "value": 0}],
                "do": [{"mod": {"leech_hp": 1.5}}],
            }
        ],
    ),
    "Ward-Shredding Talon": _dao_eff(
        "trao",
        "Your weapon hits sweep all ward shields and strip 1 buff on crit (once per 2 s).",
        [
            {"id": "eff:Ward-Shredding Talon sweep", "on": "always", "do": [{"mod": {"sweep_wards": 1}}]},
            {"id": "eff:Ward-Shredding Talon strip", "on": "crit", "limit": {"cooldown": 2.0}, "do": [{"strip": {"kind": "buff", "count": 1}}]},
        ],
    ),
    "Hook the Ward Seam": _dao_eff(
        "trao",
        "Deal +18% more damage while the foe has a shield up.",
        [
            {
                "id": "eff:Hook the Ward Seam",
                "on": "always",
                "if": [{"read": "foe.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 18}}],
            }
        ],
    ),
    "Tear the Barrier": _dao_eff(
        "trao",
        "Breaking a shield applies 3 bleed stacks.",
        [{"id": "eff:Tear the Barrier", "on": "shield_broken", "do": [{"status": {"id": "bleed", "to": "foe", "stacks": 3, "for": 5}}]}],
    ),
    "Wounded Predator": _dao_eff(
        "trao",
        "Deal +28% more damage against foes below 50% health, and leech +3% health on bleed ticks.",
        [
            {
                "id": "eff:Wounded Predator dmg",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.5}],
                "do": [{"mod": {"dmg_more": 28}}],
            },
            {"id": "eff:Wounded Predator leech", "on": "always", "do": [{"mod": {"leech_on_ticks": 3}}]},
        ],
    ),
    "Hunt the Wounded": _dao_eff(
        "trao",
        "Gain +15% basic speed when the foe is below 50% health.",
        [
            {
                "id": "eff:Hunt the Wounded",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.5}],
                "do": [{"mod": {"basic_speed": 15}}],
            }
        ],
    ),
    "Predator's Spoils": _world_eff("trao", "+10% hunting yield in wild beast encounters.", "hunting"),
    "Diving Hawk Rend": _dao_eff(
        "trao",
        "Every 4th basic hit triggers a diving talon strike (65% power) that applies 2 bleed stacks.",
        [
            {
                "id": "eff:Diving Hawk Rend",
                "on": "hit_landed",
                "filter": {"tags": ["basic"]},
                "limit": {"every": 4, "cooldown": 0.6},
                "do": [
                    {"free_hit": {"c_trig": 0.65, "dtype": "phys", "tags": ["weapon"]}},
                    {"status": {"id": "bleed", "to": "foe", "stacks": 2, "for": 5}},
                ],
            }
        ],
    ),
    "Wind-Skimming Wings": _dao_eff(
        "trao",
        "+10% basic speed while wielding a weapon.",
        [{"id": "eff:Wind-Skimming Wings", "on": "always", "do": [{"mod": {"basic_speed": 10}}]}],
    ),
    "Snap Finish": _dao_eff(
        "trao",
        "+15% crit damage against bleeding foes.",
        [
            {
                "id": "eff:Snap Finish",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">", "value": 0}],
                "do": [{"mod": {"crit_mult": 15}}],
            }
        ],
    ),
    "Crimson Talon Frenzy": _dao_eff(
        "trao",
        "Weapon crits apply 2 bleed stacks, bleed deals +30% more damage, and +4% life leech vs bleeding foes; -20% ward power.",
        [
            {"id": "eff:Crimson Talon Frenzy crit", "on": "crit", "do": [{"status": {"id": "bleed", "to": "foe", "stacks": 2, "for": 5}}]},
            {"id": "eff:Crimson Talon Frenzy mod", "on": "tick_dealt", "filter": {"status": "bleed"}, "limit": {"cooldown": 2.0}, "do": [{"mod": {"dmg_more": 30, "for": 2}}]},
            {
                "id": "eff:Crimson Talon Frenzy leech",
                "on": "always",
                "if": [{"read": "foe.status.bleed", "op": ">", "value": 0}],
                "do": [{"mod": {"leech_hp": 4}}],
            },
            {"id": "eff:Crimson Talon Frenzy trade", "on": "always", "do": [{"mod": {"ward_pct": -20}}]},
        ],
    ),
    "Ward-Shredding Raze": _dao_eff(
        "trao",
        "Weapon hits sweep all ward shields and strip 1 buff on crit (once per 1.5 s); -15 block rating.",
        [
            {"id": "eff:Ward-Shredding Raze sweep", "on": "always", "do": [{"mod": {"sweep_wards": 1, "block": -15}}]},
            {"id": "eff:Ward-Shredding Raze strip", "on": "crit", "limit": {"cooldown": 1.5}, "do": [{"strip": {"kind": "buff", "count": 1}}]},
        ],
    ),
    "Apex Predator's Rend": _dao_eff(
        "trao",
        "Deal +40% more damage against foes below 50% health or bleeding; -20% all resistances.",
        [
            {
                "id": "eff:Apex Predator's Rend dmg",
                "on": "always",
                "if": [{"read": "foe.hp_share", "op": "<=", "value": 0.5}],
                "do": [{"mod": {"dmg_more": 40}}],
            },
            {"id": "eff:Apex Predator's Rend trade", "on": "always", "do": [{"mod": {"resist": -20}}]},
        ],
    ),

    # --- 102. Thuẫn Kích Đạo (thuan_bash) ---
    "Iron-Wall Bastion": _dao_eff(
        "thuan_bash",
        "Gain +20 block rating and +12% damage dampening while you have a shield active.",
        [
            {
                "id": "eff:Iron-Wall Bastion",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"block": 20, "dampen_taken": 12}}],
            }
        ],
    ),
    "Raise the Shield": _dao_eff(
        "thuan_bash",
        "At fight start, gain a shield equal to 10% of your max health.",
        [{"id": "eff:Raise the Shield", "on": "fight_start", "do": [{"shield": {"share": 0.1}}]}],
    ),
    "Hold the Rim": _dao_eff(
        "thuan_bash",
        "+10% physical resistance while you have a shield.",
        [
            {
                "id": "eff:Hold the Rim",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"resist": 10}}],
            }
        ],
    ),
    "Shield Counter-Ram": _dao_eff(
        "thuan_bash",
        "Whenever you block a hit, strike back with a blunt shield-ram (60% power, once per 0.8 s) and return 15% damage.",
        [
            {
                "id": "eff:Shield Counter-Ram",
                "on": "blocked",
                "limit": {"cooldown": 0.8},
                "do": [
                    {"free_hit": {"c_trig": 0.6, "dtype": "phys", "tags": ["weapon"]}},
                    {"return_damage": {"share": 0.15}},
                ],
            }
        ],
    ),
    "Staggering Ram": _dao_eff(
        "thuan_bash",
        "Blocking a hit applies off_guard to the attacker for 2.5 s (once per 2 s).",
        [
            {
                "id": "eff:Staggering Ram",
                "on": "blocked",
                "limit": {"cooldown": 2.0},
                "do": [{"status": {"id": "off_guard", "to": "foe", "stacks": 1, "for": 2.5}}],
            }
        ],
    ),
    "Counter Momentum": _dao_eff(
        "thuan_bash",
        "After blocking, gain +12% more damage for 3 s.",
        [{"id": "eff:Counter Momentum", "on": "blocked", "do": [{"mod": {"dmg_more": 12, "for": 3}}]}],
    ),
    "Body-Shield Rampart": _dao_eff(
        "thuan_bash",
        "When you are hit, gain a shield equal to 3% of max health (once per 2 s) and +10% ward power.",
        [
            {"id": "eff:Body-Shield Rampart ward", "on": "always", "do": [{"mod": {"ward_pct": 10}}]},
            {"id": "eff:Body-Shield Rampart hit", "on": "was_hit", "limit": {"cooldown": 2.0}, "do": [{"shield": {"share": 0.03}}]},
        ],
    ),
    "Enduring Body-Shield": _dao_eff(
        "thuan_bash",
        "+15% shield hold and +10% ward efficiency.",
        [{"id": "eff:Enduring Body-Shield", "on": "always", "do": [{"mod": {"shield_hold": 15, "ward_pct": 10}}]}],
    ),
    "Guard the Line": _world_eff("thuan_bash", "+8% companion power when traveling with allies.", "missions"),
    "Crushing Shield Advance": _dao_eff(
        "thuan_bash",
        "Your physical hits deal +22% more damage while you have a shield, and apply weighed for 3 s (once per 3 s).",
        [
            {
                "id": "eff:Crushing Shield Advance dmg",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"dmg_more": 22}}],
            },
            {
                "id": "eff:Crushing Shield Advance status",
                "on": "hit_landed",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "limit": {"cooldown": 3.0},
                "do": [{"status": {"id": "weighed", "to": "foe", "stacks": 1, "for": 3}}],
            },
        ],
    ),
    "Crush Resistance": _dao_eff(
        "thuan_bash",
        "+12% physical penetration while you have a shield.",
        [
            {
                "id": "eff:Crush Resistance",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"pen": 12}}],
            }
        ],
    ),
    "Shield-Backed Blow": _dao_eff(
        "thuan_bash",
        "Each blocked hit grants 1 Bastion stack (cap 5): +4% more damage per stack.",
        [
            {"id": "eff:Shield-Backed Blow add", "on": "blocked", "do": [{"counter": {"id": "thuan_bastion", "add": 1}}]},
            {
                "id": "eff:Shield-Backed Blow mod",
                "on": "always",
                "scale": {"read": "own.counter.thuan_bastion", "per": 1, "cap": 5},
                "do": [{"mod": {"dmg_more": 4}}],
            },
        ],
        counters=[{"id": "thuan_bastion", "cap": 5, "growing": True}],
    ),
    "Immovable Fortress": _dao_eff(
        "thuan_bash",
        "You stand unmoved with +15% all resistances and +20 block rating while above 40% health.",
        [
            {
                "id": "eff:Immovable Fortress",
                "on": "always",
                "if": [{"read": "own.hp_share", "op": ">=", "value": 0.4}],
                "do": [{"mod": {"unmoved": 1, "resist": 15, "block": 20}}],
            }
        ],
    ),
    "Tireless Guard": _dao_eff(
        "thuan_bash",
        "Blocking a hit restores 1.5% health (once per 1.5 s).",
        [{"id": "eff:Tireless Guard", "on": "blocked", "limit": {"cooldown": 1.5}, "do": [{"heal": {"share": 0.015}}]}],
    ),
    "Calm Guard, Rest Qi": _dao_eff(
        "thuan_bash",
        "+10% qi regen while you have a shield.",
        [
            {
                "id": "eff:Calm Guard, Rest Qi",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"regen": 10}}],
            }
        ],
    ),
    "Iron Bastion Counter-Ram": _dao_eff(
        "thuan_bash",
        "Every blocked hit triggers a blunt shield-ram (75% power, once per 0.6 s) and returns 25% damage; -25% evade.",
        [
            {
                "id": "eff:Iron Bastion Counter-Ram",
                "on": "blocked",
                "limit": {"cooldown": 0.6},
                "do": [
                    {"free_hit": {"c_trig": 0.75, "dtype": "phys", "tags": ["weapon"]}},
                    {"return_damage": {"share": 0.25}},
                ],
            },
            {"id": "eff:Iron Bastion Counter-Ram trade", "on": "always", "do": [{"mod": {"evade": -25}}]},
        ],
    ),
    "Juggernaut Shield Slam": _dao_eff(
        "thuan_bash",
        "+30 block rating and +28% more damage while you have a shield; -20% art speed.",
        [
            {
                "id": "eff:Juggernaut Shield Slam keystone",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"block": 30, "dmg_more": 28}}],
            },
            {"id": "eff:Juggernaut Shield Slam trade", "on": "always", "do": [{"mod": {"art_speed": -20}}]},
        ],
    ),
    "Immovable Iron Citadel": _dao_eff(
        "thuan_bash",
        "You stand unmoved, double your block effectiveness, and take 25% less damage while shielded; you cannot evade.",
        [
            {
                "id": "eff:Immovable Iron Citadel",
                "on": "always",
                "if": [{"read": "own.body_shield_share", "op": ">", "value": 0}],
                "do": [{"mod": {"unmoved": 1, "double_block": 1, "dampen_taken": 25}}],
            },
            {"id": "eff:Immovable Iron Citadel trade", "on": "always", "do": [{"mod": {"no_evade": 1}}]},
        ],
    ),
}


# =============================================================================
# Localization (VI & EN)
# =============================================================================
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "con": {
        "name": "Côn Đạo",
        "title": "Linh Côn Hoành Tảo",
        "gloss": "Đạo Của Trường Côn",
        "summary": "Thế côn quét ngang tầm xa, đánh lệch trọng tâm phá thế thủ và nhịp liên kích không dứt.",
    },
    "phu_axe": {
        "name": "Phủ Đạo",
        "title": "Khai Sơn Đại Phủ",
        "gloss": "Đạo Của Đại Phủ",
        "summary": "Tích thế chém nặng, bổ vỡ hộ thuẫn lẫn đỡ gạt và khắc ấn phá giáp sâu sắc.",
    },
    "chuy": {
        "name": "Chùy Đạo",
        "title": "Chấn Nhạc Trọng Chùy",
        "gloss": "Đạo Của Trọng Chùy",
        "summary": "Sóng chấn động gây trầm trọng và tê liệt cùng ám kình xuyên thấu giáp trụ.",
    },
    "tien_whip": {
        "name": "Tiên Đạo",
        "title": "Linh Xà Trường Tiên",
        "gloss": "Đạo Của Trường Tiên",
        "summary": "Đường roi dài câu thúc, trói buộc từ xa và trừng phạt kẻ địch né tránh.",
    },
    "phien": {
        "name": "Phiến Đạo",
        "title": "Thiết Cốt Thanh Phong",
        "gloss": "Đạo Của Thiết Phiến",
        "summary": "Lưỡi gió thanh nhã, ám châm giấu trong nan quạt cùng thân pháp công thủ vẹn toàn.",
    },
    "chi_finger": {
        "name": "Chỉ Đạo",
        "title": "Điểm Huyệt Thấu Mạch",
        "gloss": "Đạo Của Điểm Huyệt Chỉ",
        "summary": "Tụ lực một điểm xuyên thấu, điểm phong kinh mạch và kích nổ huyệt đạo yếu hại.",
    },
    "trao": {
        "name": "Trảo Đạo",
        "title": "Huyết Ưng Liệt Trảo",
        "gloss": "Đạo Của Thiết Trảo",
        "summary": "Móng vuốt gây chảy máu, xé rách hộ tráo và gia tăng uy lực trước con mồi bị thương.",
    },
    "thuan_bash": {
        "name": "Thuẫn Kích Đạo",
        "title": "Bất Động Thiết Thuẫn",
        "gloss": "Đạo Của Thuẫn Kích",
        "summary": "Chuyển hóa khả năng đỡ gạt và hộ thể thành đòn phản xung nặng nề cùng sát thương phản chấn.",
    },
}

L10N_EN_DAO: dict[str, dict[str, str]] = {
    "con": {
        "name": "Staff Dao",
        "title": "Sweeping Spirit Staff",
        "gloss": "Way of the Staff",
        "summary": "Sweeping martial arcs, stagger and guard-break reach, and relentless multi-hit staff cadence.",
    },
    "phu_axe": {
        "name": "Great Axe Dao",
        "title": "Mountain-Splitting Axe",
        "gloss": "Way of the Great Axe",
        "summary": "Heavy cleave buildup, shield and block shattering, and sundered physical impact.",
    },
    "chuy": {
        "name": "War Mace Dao",
        "title": "Earth-Shaking Mace",
        "gloss": "Way of the War Mace",
        "summary": "Concussive weighed and paralytic shockwaves with armor-bypassing blunt tremors.",
    },
    "tien_whip": {
        "name": "Spirit Whip Dao",
        "title": "Coiling Serpent Whip",
        "gloss": "Way of the Spirit Whip",
        "summary": "Long-lash snared, hooked, and bound control that punishes evading foes from afar.",
    },
    "phien": {
        "name": "Iron Fan Dao",
        "title": "Iron-Ribbed Gale Fan",
        "gloss": "Way of the Iron Fan",
        "summary": "Wind and feather-blade gusts, concealed needle bursts, and unfolding block-and-evade grace.",
    },
    "chi_finger": {
        "name": "Acupoint Finger Dao",
        "title": "Meridian-Piercing Finger",
        "gloss": "Way of the Acupoint Finger",
        "summary": "Single-point piercing strikes that seal meridians and detonate vital acupoints.",
    },
    "trao": {
        "name": "Talon Dao",
        "title": "Crimson Hawk Talon",
        "gloss": "Way of the Talon",
        "summary": "Bleed lacerations, ward-tearing claws, and wounded predator scaling.",
    },
    "thuan_bash": {
        "name": "Shield Bash Dao",
        "title": "Immovable Iron Bastion",
        "gloss": "Way of the Shield Bash",
        "summary": "Converts block rating and body-shield resilience into blunt counter-rams and return damage.",
    },
}

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # con
    "Eight-Direction Sweep": {"name": "Hoành Tảo Bát Phương", "summary": "Đòn vũ khí quét qua mọi hộ tráo và gây thêm 15% sát thương lên mục tiêu đang sơ hở."},
    "Opening Staff Arc": {"name": "Đầu Côn Khai Lộ", "summary": "Đầu trận nhận thêm 12% sát thương và 10% chính xác trong 6 giây."},
    "Rippling Staff Shadow": {"name": "Côn Ảnh Liên Ba", "summary": "Đòn vũ khí gây trạng thái sơ hở trong 3 giây (tối đa mỗi 2 giây)."},
    "Startling Stagger": {"name": "Đả Thảo Kinh Xà", "summary": "Đòn bạo kích gây sơ hở và trầm trọng trong 3 giây, đồng thời tăng 18% sát thương lên mục tiêu trầm trọng."},
    "Break the Guard": {"name": "Phá Thủ Thế", "summary": "Đòn vũ khí tăng thêm 12% xuyên kháng trong 3 giây."},
    "Tip-Weighted Force": {"name": "Kình Lực Đầu Côn", "summary": "Tăng 10% xuyên kháng vật lý."},
    "Sevenfold Staff Cadence": {"name": "Liên Hoàn Thất Kích", "summary": "Mỗi đòn vũ khí tích 1 tầng Nhịp Côn (tối đa 6), tăng tốc độ đánh thường và sát thương."},
    "Instant Staff Recovery": {"name": "Hồi Côn Tức Thì", "summary": "Mỗi đòn đánh thường thứ 3 tăng 8% tốc độ chiêu thức trong 3 giây."},
    "Daily Staff Drill": {"name": "Luyện Côn Nhật Khóa", "summary": "Tăng 6% hiệu suất tu luyện khi bế quan."},
    "First-Reach Advantage": {"name": "Trường Côn Tiên Thủ", "summary": "Trong 8 giây đầu trận, tăng tốc độ đánh thường, chính xác và sát thương."},
    "Keep at Bay": {"name": "Giữ Khoảng Cách", "summary": "Khi đánh trúng, nhận thêm 8 điểm đỡ gạt trong 2.5 giây."},
    "Path-Clearing Stance": {"name": "Thế Côn Mở Đường", "summary": "Tăng 5% tốc độ di chuyển trên bản đồ thế giới."},
    "Staff Calms the Gale": {"name": "Định Phong Tĩnh Lãng", "summary": "Đỡ gạt thành công tăng 15% sát thương trong 3 giây và hồi 2% linh lực."},
    "Unmoved by Eight Winds": {"name": "Bát Phong Bất Động", "summary": "Tăng 12 điểm đỡ gạt khi sinh lực trên 50%."},
    "Sheathe the Staff": {"name": "Thu Côn Nhập Tĩnh", "summary": "Sau khi đỡ gạt, tăng 8% hồi phục sinh lực trong 4 giây."},
    "Whirlwind Staff Cadence": {"name": "Liên Hoàn Toàn Phong", "summary": "Mỗi đòn vũ khí thứ 4 tung thêm một đòn quét côn phụ, nhưng phải chịu thêm 10% sát thương."},
    "Heaven-Sweeping Reach": {"name": "Hoành Tảo Thiên Quân", "summary": "Đòn vũ khí quét mọi hộ tráo và tăng 25% sát thương lên mục tiêu sơ hở, nhưng giảm 15% né tránh."},
    "Unshaken Staff Anchor": {"name": "Định Hải Thần Châm", "summary": "Đứng vững bất động với +30 đỡ gạt và +20% sát thương, nhưng giảm 20% né tránh."},
    # phu_axe
    "Mountain-Cleaving Blow": {"name": "Khai Sơn Đoạn Nhạc", "summary": "Chiêu thức vũ khí chậm gây thêm 25% sát thương và +15% sát thương bạo kích."},
    "Crushing Heft": {"name": "Đè Nặng", "summary": "Gây thêm 12% sát thương lên mục tiêu có sinh lực trên 65%."},
    "Honing the Great Bit": {"name": "Rèn Lưỡi Đại Phủ", "summary": "Tăng 8% tỷ lệ thành công khi luyện chế vũ khí nặng."},
    "Sundered Armor": {"name": "Phủ Lạc Giáp Toái", "summary": "Đòn bạo kích gây phá giáp trong 5 giây và tăng 20% sát thương lên mục tiêu phá giáp."},
    "Split the Body Guard": {"name": "Chẻ Đôi Hộ Thể", "summary": "Tăng 14% xuyên kháng vật lý trước mục tiêu bị phá giáp."},
    "Deep Cleave Mark": {"name": "Vết Chém Sâu", "summary": "Đòn vũ khí duy trì phá giáp lên mục tiêu (mỗi 3 giây)."},
    "Gathering Axe Momentum": {"name": "Tích Thế Đại Phủ", "summary": "Mỗi chiêu thức chậm tích 1 tầng Thế Phủ (tối đa 5), tăng sát thương và xuyên kháng."},
    "Grounded Backswing": {"name": "Khởi Phủ Trầm Ổn", "summary": "Vào trận với sẵn 2 tầng Thế Phủ."},
    "Surging Blood-Qi": {"name": "Huyết Khí Cuồn Cuộn", "summary": "Tăng 10% sát thương bạo kích khi đang giữ Thế Phủ."},
    "Shatter Every Shield": {"name": "Phá Thuẫn Đoạn Tráo", "summary": "Khi đánh vỡ hộ thuẫn địch, tung thêm một nhát chém phụ và gây phá giáp."},
    "Shield-Cracking Bit": {"name": "Lưỡi Phủ Đập Thuẫn", "summary": "Gây thêm 20% sát thương khi mục tiêu đang có hộ thuẫn."},
    "Ruin the Guard": {"name": "Hủy Thế Thủ", "summary": "Đòn bạo kích gỡ bỏ 1 tầng buff của mục tiêu (mỗi 3 giây)."},
    "Overbearing Axe Descent": {"name": "Bá Phủ Lâm Trần", "summary": "Đòn bạo kích bỏ qua đỡ gạt và tăng 15% sát thương bạo kích trong 4 giây."},
    "Intimidating Presence": {"name": "Uy Áp Bốn Phương", "summary": "Chiêu thức chậm khiến mục tiêu khiếp sợ trong 2.5 giây (mỗi 5 giây)."},
    "Fearless Advance": {"name": "Khiên Lớn Không Sợ", "summary": "Tăng 10% thu nhập từ nhiệm vụ săn thưởng võ đạo."},
    "Mountain-Splitting Cleave": {"name": "Khai Sơn Nhất Phủ", "summary": "Chiêu thức vũ khí chậm chắc chắn bạo kích và tăng 35% sát thương, nhưng giảm 20% tốc độ đánh thường."},
    "Sundered Bastion": {"name": "Toái Thuẫn Đoạn Giáp", "summary": "Phá vỡ hộ thuẫn tăng 25% xuyên kháng trong 5 giây và gây 2 tầng phá giáp; không thể né tránh."},
    "Overwhelming Weight": {"name": "Trọng Phủ Áp Đỉnh", "summary": "Đòn vũ khí bỏ qua đỡ gạt và tăng 30% sát thương khi địch trên 50% sinh lực, nhưng giảm 25% tốc độ chiêu thức."},
    # chuy
    "Concussive Shockwave": {"name": "Chấn Nhạc Kinh Thiên", "summary": "Mỗi đòn vũ khí thứ 3 phát sóng chấn động phụ và gây trầm trọng trong 4 giây."},
    "Ringing Blow": {"name": "Đập Vang", "summary": "Gây thêm 12% sát thương lên mục tiêu đang trầm trọng."},
    "Deep Concussion": {"name": "Lực Nện Sâu", "summary": "Tăng 10% thời gian hiệu ứng bất lợi từ đòn vật lý."},
    "Thousand-Catty Mace": {"name": "Thiên Quân Trọng Chùy", "summary": "Khi sinh lực trên 60%, tăng 20% sát thương và 15% kháng hiệu ứng bất lợi."},
    "Mace Braced Stance": {"name": "Chống Đẩy Lùi", "summary": "Giảm 8% sát thương phải chịu."},
    "Sinew and Bone Tempering": {"name": "Rèn Luyện Gân Cốt", "summary": "Tăng 8% hiệu suất tu luyện thể chất."},
    "Limb-Numbing Tremor": {"name": "Chấn Tê Tứ Chi", "summary": "Đánh trúng mục tiêu trầm trọng gây tê liệt trong 3 giây và tăng 16% sát thương lên mục tiêu tê liệt."},
    "Slowed Cadence": {"name": "Chậm Nhịp Địch", "summary": "Tăng 15% chính xác trước mục tiêu đang tê liệt."},
    "Hammering Follow-Up": {"name": "Búa Đập Liên Hồi", "summary": "Sau khi gây tê liệt, tăng 10% tốc độ chiêu thức trong 3 giây."},
    "Bone-Bypassing Force": {"name": "Thấu Cốt Ám Kình", "summary": "Đòn vật lý xuyên thấu 22% phòng ngự và tăng 15% xuyên kháng vật lý."},
    "Crush the Shell": {"name": "Đập Vỡ Hộ Thể", "summary": "Gây thêm 15% sát thương khi mục tiêu đang có hộ thuẫn."},
    "Ore and Stone Assay": {"name": "Tinh Luyện Kim Thạch", "summary": "Tăng 8% tỷ lệ phẩm chất cao khi luyện chế giáp khí nặng."},
    "Triple Aftershock": {"name": "Dư Chấn Tam Điệp", "summary": "Mỗi lần gây trầm trọng hoặc tê liệt tích 1 tầng Dư Chấn (tối đa 3), cường hóa chiêu thức kế tiếp."},
    "Resonant Guard": {"name": "Hồi Âm Hộ Thân", "summary": "Tăng 10 điểm đỡ gạt khi đang giữ tầng Dư Chấn."},
    "Steady the Mind": {"name": "Chấn Định Tâm Thần", "summary": "Tăng 10% kháng hiệu ứng làm chậm nhịp chiêu thức."},
    "Earth-Shaking Tremor": {"name": "Địa Động Sơn Dao", "summary": "Mỗi đòn vũ khí thứ 3 gây trầm trọng, tê liệt và tăng 30% sát thương, nhưng giảm 20% tốc độ đánh thường."},
    "Bone-Bypassing Impact": {"name": "Cách Sơn Đả Ngưu", "summary": "Đòn vật lý xuyên thấu 35% phòng ngự và tăng 20% xuyên kháng, nhưng không thể hồi linh lực khi đánh trúng."},
    "Thunderous Nerve-Jolt": {"name": "Lôi Chấn Tê Mạch", "summary": "Khi gây tê liệt, giáng thêm một đòn chấn động phụ (mỗi 1.2 giây), nhưng giảm 20% né tránh."},
    # tien_whip
    "Air-Cracking Long Lash": {"name": "Trường Tiên Phá Không", "summary": "Tăng 20% chính xác và gây thêm 18% sát thương lên mục tiêu mắc lưới."},
    "Wind-Snapping Tip": {"name": "Đầu Tiên Xé Gió", "summary": "Đầu trận nhận thêm 20% tỷ lệ bạo kích trong 5 giây."},
    "Beast-Taming Crack": {"name": "Thu Phục Linh Thú", "summary": "Tăng 8% tỷ lệ thuần hóa linh thú."},
    "Serpent's Snare": {"name": "Linh Xà Triền Thân", "summary": "Đòn vũ khí gây mắc lưới trong 4 giây; đòn bạo kích gây thêm câu thúc trong 3 giây."},
    "Yank the Rhythm": {"name": "Kéo Đứt Nhịp", "summary": "Khi gây mắc lưới, tăng 10% tốc độ chiêu thức trong 3 giây."},
    "Hook the Gap": {"name": "Móc Vào Khe Hở", "summary": "Tăng 12% xuyên kháng vật lý trước mục tiêu đang bị câu thúc."},
    "Nine-Section Binding": {"name": "Cửu Tiết Phong Thúc", "summary": "Khi mục tiêu vừa mắc lưới vừa bị câu thúc, chiêu thức kế tiếp gây trói buộc và tăng 22% sát thương."},
    "Tighten the Noose": {"name": "Siết Chặt Vòng Vây", "summary": "Gây thêm 15% sát thương lên mục tiêu đang bị trói buộc."},
    "No Slipping Away": {"name": "Khó Thoát Khỏi Tiên", "summary": "Tăng 15% thời gian hiệu lực của mọi trạng thái khống chế."},
    "Punish Every Evade": {"name": "Né Đâu Cho Thoát", "summary": "Khi địch né được đòn đánh, lập tức quất trả một đòn phụ và gây mắc lưới trong 3 giây."},
    "Read the Sidestep": {"name": "Đoán Hướng Né", "summary": "Sau khi bị địch né, tăng 25% chính xác trong 4 giây."},
    "Whip-Crack Tempo": {"name": "Tiên Tốc Như Điện", "summary": "Tăng 8% tốc độ đánh thường khi mục tiêu đang mắc lưới."},
    "Spirit Serpent Strikes": {"name": "Linh Xà Xuất Động", "summary": "Khi né tránh thành công, tăng 18% bạo kích và 15% sát thương trong 3 giây."},
    "Whirling Lash Veil": {"name": "Tiên Ảnh Hộ Thân", "summary": "Tăng 10% né tránh khi chiến đấu."},
    "Winding Trail": {"name": "Lối Đi Quanh Co", "summary": "Tăng 8% tỷ lệ thoát thân khi gặp biến cố trên đường."},
    "No Escape from the Lash": {"name": "Thiên La Địa Võng", "summary": "Khi địch né đòn, quất trả đòn phụ mạnh mẽ và gây trói buộc trong 2.5 giây, nhưng giảm 15 điểm đỡ gạt."},
    "Serpent's Shackling Coil": {"name": "Linh Xà Tỏa Mạch", "summary": "Mỗi chiêu thức vũ khí thứ 2 gây mắc lưới và câu thúc, tăng 25% sát thương lên địch trói buộc, nhưng giảm 20% hiệu lực hộ tráo."},
    "Nine-Ring Soul Hook": {"name": "Cửu Hoàn Câu Hồn", "summary": "Đòn đánh gây câu thúc, tăng 25% sát thương lên mục tiêu câu thúc và +30% chính xác, nhưng giảm 15% hiệu quả trị liệu."},
    # phien
    "Breeze-Blade Gust": {"name": "Thanh Phong Phất Diện", "summary": "Chiêu thức quạt gây thêm 20% sát thương và tăng 10% tốc độ chiêu thức trong 3 giây."},
    "Wind-Lifted Wrist": {"name": "Gió Nhẹ Nâng Tay", "summary": "Tăng 10% sát thương hệ Phong."},
    "Fold the Fan, Gather Qi": {"name": "Hợp Phiến Tụ Khí", "summary": "Thi triển chiêu thức quạt giúp hồi 2% linh lực (mỗi 2 giây)."},
    "Fan-Shadow Concealed Needles": {"name": "Phiến Ảnh Ám Châm", "summary": "Mỗi đòn quạt thứ 3 phóng ra một ám châm phụ gây 1 tầng chảy máu."},
    "Needle-Sharp Tip": {"name": "Đầu Châm Sắc Bén", "summary": "Tăng 12% sát thương xuyên thấu khi sinh lực trên 50%."},
    "Concealed Needle Craft": {"name": "Chế Tác Ám Khí", "summary": "Tiết kiệm 8% chu sa khi chế phù."},
    "Iron-Ribbed Bulwark": {"name": "Thiết Cốt Ngưng Phong", "summary": "Đỡ gạt thành công tăng 12% né tránh và 18% sát thương trong 3 giây."},
    "Soft Block": {"name": "Đỡ Nhẹ Hóa Nặng", "summary": "Tăng 10 điểm đỡ gạt."},
    "Wind-Tamed Coat": {"name": "Kháng Phong Hàn", "summary": "Tăng 10% kháng sát thương khi sinh lực trên 60%."},
    "Startled-Swan Fan Dance": {"name": "Phiến Vũ Kinh Hồng", "summary": "Né tránh thành công tăng 15% tốc độ chiêu thức và 15% bạo kích trong 3 giây."},
    "Sleeve-Breeze Grace": {"name": "Áo Tay Phất Gió", "summary": "Sau khi dùng chiêu thức quạt, tăng 8% né tránh trong 2.5 giây."},
    "Poised Bearing": {"name": "Phong Thái Tao Nhã", "summary": "Tăng 8% cơ duyên trong các sự kiện giao du."},
    "Gathering Fan Tempest": {"name": "Tụ Phong Thành Bão", "summary": "Mỗi chiêu thức quạt tích 1 tầng Cuồng Phong (tối đa 5), tăng sát thương và né tránh."},
    "Flick of the Wrist": {"name": "Phất Tay Gây Gió", "summary": "Khởi đầu trận đấu với sẵn 2 tầng Cuồng Phong."},
    "Dispel the Haze": {"name": "Thổi Tan Khói Bụi", "summary": "Khi đạt 5 tầng Cuồng Phong, chiêu thức quạt kế tiếp giải trừ 1 trạng thái bất lợi."},
    "Gale-Ribbed Iron Fan": {"name": "Thiết Cốt Cuồng Phong", "summary": "Chiêu thức quạt tăng 30% sát thương và 20% tốc độ chiêu thức, nhưng giảm 20% kháng mọi hệ."},
    "Thousand Concealed Needles": {"name": "Bạo Vũ Lê Hoa", "summary": "Khi né tránh hoặc đỡ gạt, phóng ám châm gây chảy máu (mỗi 0.8 giây), nhưng giảm 15% hồi phục sinh lực."},
    "Grace of the Unfolding Fan": {"name": "Khai Phiến Sinh Phong", "summary": "Tăng 18% né tránh, 18 điểm đỡ gạt và tích tầng tăng sát thương quạt, nhưng giảm 20% hút máu."},
    # chi_finger
    "One-Finger Acupoint": {"name": "Nhất Chỉ Điểm Huyệt", "summary": "Đòn bạo kích gây phong mạch trong 4 giây và tăng 20% sát thương lên mục tiêu phong mạch."},
    "Touch the Meridian": {"name": "Chạm Mạch", "summary": "Tăng 15% chính xác trước mục tiêu đang bị phong mạch."},
    "Meridian Lore": {"name": "Y Lý Thông Kinh", "summary": "Tăng 8% tỷ lệ thành công khi luyện đan thông mạch."},
    "Single-Point Pierce": {"name": "Xuyên Tâm Nhất Chỉ", "summary": "Đòn xuyên thấu tăng 20% xuyên kháng và 18% sát thương bạo kích."},
    "Needle-Tipped Finger": {"name": "Đầu Chỉ Như Châm", "summary": "Tăng 12% sát thương xuyên thấu khi sinh lực trên 60%."},
    "Point-Break": {"name": "Phá Hộ Thể Điểm", "summary": "Đòn xuyên thấu bạo kích bỏ qua 15% phòng ngự trong 3 giây."},
    "Seal Meridian, Sever Qi": {"name": "Phong Mạch Đoạn Khí", "summary": "Khi gây phong mạch, đồng thời gây loạn khí và thiêu đốt 4% linh lực của địch."},
    "Blocked Meridian": {"name": "Mạch Đóng Khí Tắc", "summary": "Gây thêm 14% sát thương lên mục tiêu đang bị loạn khí."},
    "Extended Seal": {"name": "Kéo Dài Phong Ấn", "summary": "Tăng 15% thời gian hiệu lực trạng thái khi linh lực trên 50%."},
    "Condensed Finger Qi": {"name": "Ngưng Chỉ Tụ Khí", "summary": "Mỗi đòn tích 1 Huyệt Ấn (tối đa 5); khi đủ 5 ấn, đòn kế tiếp chắc chắn bạo kích và tăng 25% sát thương."},
    "Quick Finger Tempo": {"name": "Nhịp Chỉ Nhanh", "summary": "Đòn bạo kích tăng 12% tốc độ chiêu thức trong 3 giây."},
    "Steady Aim": {"name": "Tĩnh Tâm Ngắm Huyệt", "summary": "Tăng 8% sự vững vàng của đạo tâm."},
    "Vital Acupoint Burst": {"name": "Phá Huyệt Bạo Phát", "summary": "Mỗi đòn thứ 4 lên mục tiêu phong mạch kích nổ huyệt đạo và hồi 3% linh lực."},
    "Draw Residual Qi": {"name": "Hấp Thụ Dư Khí", "summary": "Hồi thêm 3% linh lực khi bạo kích."},
    "Acupoint Detox": {"name": "Điểm Huyệt Trừ Độc", "summary": "Bạo kích lên mục tiêu phong mạch giải trừ 1 trạng thái bất lợi (mỗi 6 giây)."},
    "One-Finger Meridian Seal": {"name": "Nhất Chỉ Phong Mạch", "summary": "Bạo kích gây phong mạch và loạn khí, tăng 35% sát thương lên địch phong mạch, nhưng giảm 20% hiệu lực hộ tráo."},
    "Needle-Point Penetration": {"name": "Thấu Huyệt Xuyên Tâm", "summary": "Tăng 35% sát thương xuyên thấu và 25% xuyên kháng vật lý, nhưng giảm 20 điểm đỡ gạt."},
    "Nine-Acupoint Rupture": {"name": "Cửu Huyệt Bạo Phá", "summary": "Mỗi đòn thứ 4 lên địch phong mạch kích nổ huyệt lớn và đốt 6% linh lực địch, nhưng giảm 15% trị liệu."},
    # trao
    "Rending Talon Slash": {"name": "Liệt Trảo Xé Thịt", "summary": "Đòn vũ khí gây 1 tầng chảy máu và tăng 15% sát thương lên mục tiêu đang chảy máu."},
    "First-Blood Talons": {"name": "Vuốt Nhọn Khai Phong", "summary": "Trong 6 giây đầu trận, tăng 15% tốc độ đánh thường và 10% bạo kích."},
    "Peel the Plate": {"name": "Bóc Giáp Sắt", "summary": "Đòn đánh lên mục tiêu chảy máu nhận thêm 12% sát thương xuyên thấu."},
    "Crimson Laceration": {"name": "Huyết Ngân Thấu Cốt", "summary": "Đòn bạo kích gây 2 tầng chảy máu và sát thương chảy máu tăng 25%."},
    "Lingering Bleed": {"name": "Chảy Máu Dài Lâu", "summary": "Tăng 15% thời gian duy trì chảy máu."},
    "Blood-Scented Claw": {"name": "Khát Máu Nhẹ", "summary": "Nhận thêm 1.5% hút máu khi mục tiêu đang chảy máu."},
    "Ward-Shredding Talon": {"name": "Phá Tráo Đoạt Linh", "summary": "Đòn vũ khí quét qua mọi hộ tráo và gỡ 1 buff khi bạo kích (mỗi 2 giây)."},
    "Hook the Ward Seam": {"name": "Móc Vào Khe Tráo", "summary": "Gây thêm 18% sát thương khi mục tiêu đang có hộ thuẫn."},
    "Tear the Barrier": {"name": "Xé Rách Hộ Thuẫn", "summary": "Phá vỡ hộ thuẫn gây ngay 3 tầng chảy máu."},
    "Wounded Predator": {"name": "Huyết Địch Bội Lực", "summary": "Gây thêm 28% sát thương khi địch dưới 50% sinh lực và hút máu từ sát thương theo thời gian."},
    "Hunt the Wounded": {"name": "Truy Đuổi Kẻ Thương", "summary": "Tăng 15% tốc độ đánh thường khi mục tiêu dưới 50% sinh lực."},
    "Predator's Spoils": {"name": "Thu Hoạch Chiến Lợi", "summary": "Tăng 10% sản lượng khi săn bắt yêu thú."},
    "Diving Hawk Rend": {"name": "Huyết Ưng Phác Thực", "summary": "Mỗi đòn đánh thường thứ 4 tung cú vồ phụ gây 2 tầng chảy máu."},
    "Wind-Skimming Wings": {"name": "Đôi Cánh Lướt Gió", "summary": "Tăng 10% tốc độ đánh thường."},
    "Snap Finish": {"name": "Đoạt Mệnh Tức Khắc", "summary": "Tăng 15% sát thương bạo kích lên mục tiêu đang chảy máu."},
    "Crimson Talon Frenzy": {"name": "Huyết Trảo Cuồng Liệt", "summary": "Bạo kích gây 2 tầng chảy máu, chảy máu mạnh hơn 30% và +4% hút máu, nhưng giảm 20% hiệu lực hộ tráo."},
    "Ward-Shredding Raze": {"name": "Phá Tráo Toái Thuẫn", "summary": "Quét mọi hộ tráo và gỡ buff khi bạo kích (mỗi 1.5 giây), nhưng giảm 15 điểm đỡ gạt."},
    "Apex Predator's Rend": {"name": "Ưng Kích Đoạt Mệnh", "summary": "Gây thêm 40% sát thương khi mục tiêu dưới 50% sinh lực, nhưng giảm 20% kháng mọi hệ."},
    # thuan_bash
    "Iron-Wall Bastion": {"name": "Thiết Bích Đồng Tường", "summary": "Khi đang có hộ thuẫn, tăng 20 điểm đỡ gạt và giảm 12% sát thương phải chịu."},
    "Raise the Shield": {"name": "Dựng Thuẫn Khai Trận", "summary": "Đầu trận nhận một lớp hộ thuẫn bằng 10% sinh lực tối đa."},
    "Hold the Rim": {"name": "Giữ Mặt Thuẫn", "summary": "Tăng 10% kháng sát thương khi đang có hộ thuẫn."},
    "Shield Counter-Ram": {"name": "Thuẫn Kích Phản Xung", "summary": "Khi đỡ gạt thành công, húc trả bằng mặt thuẫn (mỗi 0.8 giây) và phản 15% sát thương."},
    "Staggering Ram": {"name": "Húc Choáng Váng", "summary": "Đỡ gạt thành công khiến kẻ tấn công bị sơ hở trong 2.5 giây."},
    "Counter Momentum": {"name": "Đà Phản Kích", "summary": "Sau khi đỡ gạt, tăng 12% sát thương trong 3 giây."},
    "Body-Shield Rampart": {"name": "Hộ Thân Thiết Giáp", "summary": "Khi bị đánh trúng, nhận hộ thuẫn bằng 3% sinh lực tối đa (mỗi 2 giây) và +10% hiệu lực hộ tráo."},
    "Enduring Body-Shield": {"name": "Khí Thuẫn Bền Bỉ", "summary": "Tăng 15% độ bền hộ thuẫn và 10% hiệu lực hộ tráo."},
    "Guard the Line": {"name": "Bảo Vệ Đồng Hành", "summary": "Tăng 8% sức mạnh đồng hành khi làm nhiệm vụ."},
    "Crushing Shield Advance": {"name": "Trọng Thuẫn Trấn Áp", "summary": "Khi có hộ thuẫn, tăng 22% sát thương và gây trầm trọng trong 3 giây."},
    "Crush Resistance": {"name": "Đè Bẹp Sức Kháng", "summary": "Tăng 12% xuyên kháng vật lý khi đang có hộ thuẫn."},
    "Shield-Backed Blow": {"name": "Thuẫn Đỡ Phản Đòn", "summary": "Mỗi lần đỡ gạt tích 1 tầng Kiên Thủ (tối đa 5), tăng 4% sát thương mỗi tầng."},
    "Immovable Fortress": {"name": "Bất Động Như Sơn", "summary": "Đứng vững bất động với +15% kháng mọi hệ và +20 đỡ gạt khi sinh lực trên 40%."},
    "Tireless Guard": {"name": "Chống Đỡ Bền Bỉ", "summary": "Đỡ gạt thành công hồi 1.5% sinh lực (mỗi 1.5 giây)."},
    "Calm Guard, Rest Qi": {"name": "Tĩnh Thủ Dưỡng Khí", "summary": "Tăng 10% hồi phục linh lực khi đang có hộ thuẫn."},
    "Iron Bastion Counter-Ram": {"name": "Thiết Thuẫn Phản Xung", "summary": "Mỗi lần đỡ gạt húc trả cực mạnh và phản 25% sát thương, nhưng giảm 25% né tránh."},
    "Juggernaut Shield Slam": {"name": "Trọng Thuẫn Chấn Kích", "summary": "Khi có hộ thuẫn, tăng 30 điểm đỡ gạt và 28% sát thương, nhưng giảm 20% tốc độ chiêu thức."},
    "Immovable Iron Citadel": {"name": "Bất Động Thành Lũy", "summary": "Đứng vững bất động, nhân đôi hiệu quả đỡ gạt và giảm 25% sát thương khi có hộ thuẫn; không thể né tránh."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    # con
    "Eight-Direction Sweep": {"name": "Eight-Direction Sweep", "summary": "Your weapon hits sweep all ward shields and deal +15% more damage against off-guard foes."},
    "Opening Staff Arc": {"name": "Opening Staff Arc", "summary": "At fight start, gain +12% weapon attack and +10% accuracy for 6 s."},
    "Rippling Staff Shadow": {"name": "Rippling Staff Shadow", "summary": "Weapon hits apply off-guard for 3 s (once per 2 s)."},
    "Startling Stagger": {"name": "Startling Stagger", "summary": "Your crits apply off-guard and weighed for 3 s, and deal +18% more damage to weighed foes."},
    "Break the Guard": {"name": "Break the Guard", "summary": "Weapon hits grant +12% penetration for 3 s."},
    "Tip-Weighted Force": {"name": "Tip-Weighted Force", "summary": "+10% physical penetration while wielding a weapon."},
    "Sevenfold Staff Cadence": {"name": "Sevenfold Staff Cadence", "summary": "Each weapon hit grants 1 Cadence (cap 6): +4% basic speed and +3% more damage per stack."},
    "Instant Staff Recovery": {"name": "Instant Staff Recovery", "summary": "Every 3rd basic hit grants +8% art speed for 3 s."},
    "Daily Staff Drill": {"name": "Daily Staff Drill", "summary": "+6% training efficiency during seclusion drills."},
    "First-Reach Advantage": {"name": "First-Reach Advantage", "summary": "For the first 8 s of combat, gain +20% basic speed, +15% accuracy, and +12% more damage."},
    "Keep at Bay": {"name": "Keep at Bay", "summary": "When you land a hit, gain +8 block rating for 2.5 s."},
    "Path-Clearing Stance": {"name": "Path-Clearing Stance", "summary": "+5% travel speed on the world map."},
    "Staff Calms the Gale": {"name": "Staff Calms the Gale", "summary": "Blocking a hit grants +15% more damage for 3 s and restores 2% qi."},
    "Unmoved by Eight Winds": {"name": "Unmoved by Eight Winds", "summary": "+12 block rating while above 50% health."},
    "Sheathe the Staff": {"name": "Sheathe the Staff", "summary": "Gain +8% health regen for 4 s after blocking."},
    "Whirlwind Staff Cadence": {"name": "Whirlwind Staff Cadence", "summary": "Every 4th weapon hit fires a bonus sweeping hit (65% power); you take +10% more damage."},
    "Heaven-Sweeping Reach": {"name": "Heaven-Sweeping Reach", "summary": "Weapon hits sweep all ward shields and deal +25% more damage to off-guard foes; -15% evade."},
    "Unshaken Staff Anchor": {"name": "Unshaken Staff Anchor", "summary": "Stand unmoved with +30 block rating and +20% more damage; -20% evade."},
    # phu_axe
    "Mountain-Cleaving Blow": {"name": "Mountain-Cleaving Blow", "summary": "Your slow weapon arts deal +25% more damage and gain +15% crit damage."},
    "Crushing Heft": {"name": "Crushing Heft", "summary": "Weapon hits against foes above 65% health gain +12% more damage."},
    "Honing the Great Bit": {"name": "Honing the Great Bit", "summary": "+8% refining success when forging heavy weapons."},
    "Sundered Armor": {"name": "Sundered Armor", "summary": "Your weapon crits apply sundered for 5 s, and you deal +20% more damage to sundered foes."},
    "Split the Body Guard": {"name": "Split the Body Guard", "summary": "+14% physical penetration against sundered foes."},
    "Deep Cleave Mark": {"name": "Deep Cleave Mark", "summary": "Weapon hits refresh sundered on the target (once per 3 s)."},
    "Gathering Axe Momentum": {"name": "Gathering Axe Momentum", "summary": "Each slow art fired grants 1 Axe Heft (cap 5): +7% more damage and +4% physical penetration per stack."},
    "Grounded Backswing": {"name": "Grounded Backswing", "summary": "At fight start, begin with 2 Axe Heft stacks."},
    "Surging Blood-Qi": {"name": "Surging Blood-Qi", "summary": "+10% crit damage while you hold Axe Heft."},
    "Shatter Every Shield": {"name": "Shatter Every Shield", "summary": "Breaking a foe's shield deals a bonus physical cleave hit (80% power) and applies sundered."},
    "Shield-Cracking Bit": {"name": "Shield-Cracking Bit", "summary": "Deal +20% more damage while the foe has a shield up."},
    "Ruin the Guard": {"name": "Ruin the Guard", "summary": "Weapon hits strip 1 buff on crit (once per 3 s)."},
    "Overbearing Axe Descent": {"name": "Overbearing Axe Descent", "summary": "Your weapon hits ignore enemy block on crit and grant +15% crit damage for 4 s."},
    "Intimidating Presence": {"name": "Intimidating Presence", "summary": "Foes hit by your slow arts suffer afraid for 2.5 s (once per 5 s)."},
    "Fearless Advance": {"name": "Fearless Advance", "summary": "+10% mission income from martial bounty contracts."},
    "Mountain-Splitting Cleave": {"name": "Mountain-Splitting Cleave", "summary": "Your slow weapon arts always crit and deal +35% more damage; -20% basic speed."},
    "Sundered Bastion": {"name": "Sundered Bastion", "summary": "Breaking a shield grants +25% physical penetration for 5 s and applies 2 sundered stacks; no evade."},
    "Overwhelming Weight": {"name": "Overwhelming Weight", "summary": "Weapon hits ignore block and deal +30% more damage above 50% foe health; -25% art speed."},
    # chuy
    "Concussive Shockwave": {"name": "Concussive Shockwave", "summary": "Every 3rd weapon hit emits a concussive shockwave (60% power) and applies weighed for 4 s."},
    "Ringing Blow": {"name": "Ringing Blow", "summary": "Weapon hits deal +12% more damage to weighed foes."},
    "Deep Concussion": {"name": "Deep Concussion", "summary": "+10% status duration on your physical hits."},
    "Thousand-Catty Mace": {"name": "Thousand-Catty Mace", "summary": "While above 60% health, gain +20% more damage and +15% status resist."},
    "Mace Braced Stance": {"name": "Mace Braced Stance", "summary": "Take 8% less damage from incoming hits."},
    "Sinew and Bone Tempering": {"name": "Sinew and Bone Tempering", "summary": "+8% body-tempering cultivation efficiency."},
    "Limb-Numbing Tremor": {"name": "Limb-Numbing Tremor", "summary": "Weapon hits against weighed foes apply paralytic for 3 s, and deal +16% more damage to paralytic foes."},
    "Slowed Cadence": {"name": "Slowed Cadence", "summary": "+15% accuracy against paralytic foes."},
    "Hammering Follow-Up": {"name": "Hammering Follow-Up", "summary": "Gain +10% art speed for 3 s after applying paralytic."},
    "Bone-Bypassing Force": {"name": "Bone-Bypassing Force", "summary": "Your physical hits bypass 22% of enemy defenses and gain +15% physical penetration."},
    "Crush the Shell": {"name": "Crush the Shell", "summary": "Deal +15% more damage while the foe has a shield."},
    "Ore and Stone Assay": {"name": "Ore and Stone Assay", "summary": "+8% refining quality chance on heavy metal gear."},
    "Triple Aftershock": {"name": "Triple Aftershock", "summary": "Applying weighed or paralytic stores 1 Echo (cap 3): your next art deals +12% more damage per stack."},
    "Resonant Guard": {"name": "Resonant Guard", "summary": "Gain +10 block rating while you hold any Echo stack."},
    "Steady the Mind": {"name": "Steady the Mind", "summary": "+10% timer resist against foe slowdowns."},
    "Earth-Shaking Tremor": {"name": "Earth-Shaking Tremor", "summary": "Every 3rd weapon hit applies weighed and paralytic and deals +30% more damage; -20% basic speed."},
    "Bone-Bypassing Impact": {"name": "Bone-Bypassing Impact", "summary": "+35% damage bypass and +20% physical penetration on physical hits; you cannot gain qi on hit."},
    "Thunderous Nerve-Jolt": {"name": "Thunderous Nerve-Jolt", "summary": "Applying paralytic triggers an immediate blunt tremor hit (55% power); -20% evade."},
    # tien_whip
    "Air-Cracking Long Lash": {"name": "Air-Cracking Long Lash", "summary": "Gain +20% accuracy and deal +18% more damage against snared foes."},
    "Wind-Snapping Tip": {"name": "Wind-Snapping Tip", "summary": "At fight start, gain +20% crit chance for 5 s."},
    "Beast-Taming Crack": {"name": "Beast-Taming Crack", "summary": "+8% spirit beast taming chance."},
    "Serpent's Snare": {"name": "Serpent's Snare", "summary": "Weapon hits apply snared for 4 s; crits also apply hooked for 3 s."},
    "Yank the Rhythm": {"name": "Yank the Rhythm", "summary": "Applying snared grants you +10% art speed for 3 s."},
    "Hook the Gap": {"name": "Hook the Gap", "summary": "+12% physical penetration against hooked foes."},
    "Nine-Section Binding": {"name": "Nine-Section Binding", "summary": "When a foe has both snared and hooked, your next weapon art binds them and deals +22% more damage."},
    "Tighten the Noose": {"name": "Tighten the Noose", "summary": "Deal +15% more damage against bound foes."},
    "No Slipping Away": {"name": "No Slipping Away", "summary": "+15% status duration on your control marks."},
    "Punish Every Evade": {"name": "Punish Every Evade", "summary": "Whenever your attack is evaded, lash back with a free hit (75% power) and apply snared."},
    "Read the Sidestep": {"name": "Read the Sidestep", "summary": "After an attack is evaded, gain +25% accuracy for 4 s."},
    "Whip-Crack Tempo": {"name": "Whip-Crack Tempo", "summary": "+8% basic speed while the foe is snared."},
    "Spirit Serpent Strikes": {"name": "Spirit Serpent Strikes", "summary": "Evading an attack grants +18% crit chance and +15% more damage for 3 s."},
    "Whirling Lash Veil": {"name": "Whirling Lash Veil", "summary": "+10% evade in combat."},
    "Winding Trail": {"name": "Winding Trail", "summary": "+8% escape chance in world encounters."},
    "No Escape from the Lash": {"name": "No Escape from the Lash", "summary": "Whenever a foe evades your attack, lash them (85% power) and apply bound for 2.5 s; -15 block rating."},
    "Serpent's Shackling Coil": {"name": "Serpent's Shackling Coil", "summary": "Every 2nd weapon art applies snared and hooked, +25% more damage vs bound foes; -20% ward power."},
    "Nine-Ring Soul Hook": {"name": "Nine-Ring Soul Hook", "summary": "Hits apply hooked, +25% more damage vs hooked foes, +30% accuracy; -15% healing."},
    # phien
    "Breeze-Blade Gust": {"name": "Breeze-Blade Gust", "summary": "Your fan arts deal +20% more damage and grant +10% art speed for 3 s on cast."},
    "Wind-Lifted Wrist": {"name": "Wind-Lifted Wrist", "summary": "+10% wind damage."},
    "Fold the Fan, Gather Qi": {"name": "Fold the Fan, Gather Qi", "summary": "Firing a fan art restores 2% qi (once per 2 s)."},
    "Fan-Shadow Concealed Needles": {"name": "Fan-Shadow Concealed Needles", "summary": "Every 3rd fan hit fires a concealed needle (50% power) that applies 1 bleed stack."},
    "Needle-Sharp Tip": {"name": "Needle-Sharp Tip", "summary": "+12% pierce damage while above 50% health."},
    "Concealed Needle Craft": {"name": "Concealed Needle Craft", "summary": "+8% talisman ink efficiency in crafting."},
    "Iron-Ribbed Bulwark": {"name": "Iron-Ribbed Bulwark", "summary": "Blocking a hit grants +12% evade and +18% more damage for 3 s."},
    "Soft Block": {"name": "Soft Block", "summary": "+10 block rating."},
    "Wind-Tamed Coat": {"name": "Wind-Tamed Coat", "summary": "+10% all resistances when above 60% health."},
    "Startled-Swan Fan Dance": {"name": "Startled-Swan Fan Dance", "summary": "Evading an attack grants +15% art speed and +15% crit chance for 3 s."},
    "Sleeve-Breeze Grace": {"name": "Sleeve-Breeze Grace", "summary": "+8% evade after firing a fan art (for 2.5 s)."},
    "Poised Bearing": {"name": "Poised Bearing", "summary": "+8% destiny luck in social encounters."},
    "Gathering Fan Tempest": {"name": "Gathering Fan Tempest", "summary": "Each fan art fired grants 1 Gale (cap 5): +5% more damage and +2% evade per stack."},
    "Flick of the Wrist": {"name": "Flick of the Wrist", "summary": "Start each fight with 2 Gale stacks."},
    "Dispel the Haze": {"name": "Dispel the Haze", "summary": "At 5 Gale, your next fan art cleanses 1 debuff on you (once per 6 s)."},
    "Gale-Ribbed Iron Fan": {"name": "Gale-Ribbed Iron Fan", "summary": "Your fan arts deal +30% more damage and gain +20% art speed; -20% all resistances."},
    "Thousand Concealed Needles": {"name": "Thousand Concealed Needles", "summary": "On evade or block, launch a concealed needle (55% power, applies bleed); -15% health regen."},
    "Grace of the Unfolding Fan": {"name": "Grace of the Unfolding Fan", "summary": "+18% evade, +18 block rating, and each fan art grants +6% more damage (cap 5); -20% life leech."},
    # chi_finger
    "One-Finger Acupoint": {"name": "One-Finger Acupoint", "summary": "Your crits seal meridians for 4 s, and you deal +20% more damage to meridian-sealed foes."},
    "Touch the Meridian": {"name": "Touch the Meridian", "summary": "+15% accuracy against meridian-sealed foes."},
    "Meridian Lore": {"name": "Meridian Lore", "summary": "+8% alchemy success when brewing meridian pills."},
    "Single-Point Pierce": {"name": "Single-Point Pierce", "summary": "Your pierce hits gain +20% penetration and +18% crit damage."},
    "Needle-Tipped Finger": {"name": "Needle-Tipped Finger", "summary": "+12% pierce damage while above 60% health."},
    "Point-Break": {"name": "Point-Break", "summary": "Pierce hits bypass 15% of enemy defenses on crit."},
    "Seal Meridian, Sever Qi": {"name": "Seal Meridian, Sever Qi", "summary": "Sealing a meridian also disrupts qi and burns 4% of the foe's qi (once per 3 s)."},
    "Blocked Meridian": {"name": "Blocked Meridian", "summary": "Deal +14% more damage to qi-disrupted foes."},
    "Extended Seal": {"name": "Extended Seal", "summary": "+15% status duration while above 50% qi."},
    "Condensed Finger Qi": {"name": "Condensed Finger Qi", "summary": "Each hit builds 1 Acupoint Mark (cap 5); at 5, your next hit always crits and deals +25% more damage."},
    "Quick Finger Tempo": {"name": "Quick Finger Tempo", "summary": "Landing a crit grants +12% art speed for 3 s."},
    "Steady Aim": {"name": "Steady Aim", "summary": "+8% Dao heart mental steadiness."},
    "Vital Acupoint Burst": {"name": "Vital Acupoint Burst", "summary": "Every 4th hit on a meridian-sealed foe triggers a vital burst (70% power) and restores 3% qi."},
    "Draw Residual Qi": {"name": "Draw Residual Qi", "summary": "+3% qi gained on crit."},
    "Acupoint Detox": {"name": "Acupoint Detox", "summary": "Landing a crit on a meridian-sealed foe cleanses 1 debuff on you (once per 6 s)."},
    "One-Finger Meridian Seal": {"name": "One-Finger Meridian Seal", "summary": "Crits seal meridians and disrupt qi, +35% more damage to meridian-sealed foes; -20% ward power."},
    "Needle-Point Penetration": {"name": "Needle-Point Penetration", "summary": "+35% pierce damage and +25% physical penetration on pierce hits; -20 block rating."},
    "Nine-Acupoint Rupture": {"name": "Nine-Acupoint Rupture", "summary": "Every 4th hit on a meridian-sealed foe triggers a vital burst (90% power) and burns 6% foe qi; -15% healing."},
    # trao
    "Rending Talon Slash": {"name": "Rending Talon Slash", "summary": "Weapon hits apply 1 bleed stack and deal +15% more damage to bleeding foes."},
    "First-Blood Talons": {"name": "First-Blood Talons", "summary": "For the first 6 s of combat, gain +15% basic speed and +10% crit chance."},
    "Peel the Plate": {"name": "Peel the Plate", "summary": "Weapon hits against bleeding foes gain +12% pierce damage."},
    "Crimson Laceration": {"name": "Crimson Laceration", "summary": "Your crits apply 2 bleed stacks, and bleed ticks deal +25% more damage."},
    "Lingering Bleed": {"name": "Lingering Bleed", "summary": "+15% bleed stack duration."},
    "Blood-Scented Claw": {"name": "Blood-Scented Claw", "summary": "Gain +1.5% life leech while the foe is bleeding."},
    "Ward-Shredding Talon": {"name": "Ward-Shredding Talon", "summary": "Your weapon hits sweep all ward shields and strip 1 buff on crit (once per 2 s)."},
    "Hook the Ward Seam": {"name": "Hook the Ward Seam", "summary": "Deal +18% more damage while the foe has a shield up."},
    "Tear the Barrier": {"name": "Tear the Barrier", "summary": "Breaking a shield applies 3 bleed stacks."},
    "Wounded Predator": {"name": "Wounded Predator", "summary": "Deal +28% more damage against foes below 50% health, and leech +3% health on ticks."},
    "Hunt the Wounded": {"name": "Hunt the Wounded", "summary": "Gain +15% basic speed when the foe is below 50% health."},
    "Predator's Spoils": {"name": "Predator's Spoils", "summary": "+10% hunting yield in wild beast encounters."},
    "Diving Hawk Rend": {"name": "Diving Hawk Rend", "summary": "Every 4th basic hit triggers a diving talon strike (65% power) that applies 2 bleed stacks."},
    "Wind-Skimming Wings": {"name": "Wind-Skimming Wings", "summary": "+10% basic speed."},
    "Snap Finish": {"name": "Snap Finish", "summary": "+15% crit damage against bleeding foes."},
    "Crimson Talon Frenzy": {"name": "Crimson Talon Frenzy", "summary": "Crits apply 2 bleed stacks, bleed deals +30% more damage, +4% life leech vs bleeding; -20% ward power."},
    "Ward-Shredding Raze": {"name": "Ward-Shredding Raze", "summary": "Sweep all ward shields and strip 1 buff on crit (once per 1.5 s); -15 block rating."},
    "Apex Predator's Rend": {"name": "Apex Predator's Rend", "summary": "Deal +40% more damage against foes below 50% health; -20% all resistances."},
    # thuan_bash
    "Iron-Wall Bastion": {"name": "Iron-Wall Bastion", "summary": "Gain +20 block rating and +12% damage dampening while you have a shield active."},
    "Raise the Shield": {"name": "Raise the Shield", "summary": "At fight start, gain a shield equal to 10% of your max health."},
    "Hold the Rim": {"name": "Hold the Rim", "summary": "+10% all resistances while you have a shield."},
    "Shield Counter-Ram": {"name": "Shield Counter-Ram", "summary": "Blocking a hit triggers a blunt shield-ram (60% power) and returns 15% damage."},
    "Staggering Ram": {"name": "Staggering Ram", "summary": "Blocking a hit applies off-guard to the attacker for 2.5 s."},
    "Counter Momentum": {"name": "Counter Momentum", "summary": "After blocking, gain +12% more damage for 3 s."},
    "Body-Shield Rampart": {"name": "Body-Shield Rampart", "summary": "When hit, gain a 3% max-health shield (once per 2 s) and +10% ward power."},
    "Enduring Body-Shield": {"name": "Enduring Body-Shield", "summary": "+15% shield hold and +10% ward power."},
    "Guard the Line": {"name": "Guard the Line", "summary": "+8% companion power when traveling with allies."},
    "Crushing Shield Advance": {"name": "Crushing Shield Advance", "summary": "While shielded, deal +22% more damage and apply weighed for 3 s."},
    "Crush Resistance": {"name": "Crush Resistance", "summary": "+12% physical penetration while you have a shield."},
    "Shield-Backed Blow": {"name": "Shield-Backed Blow", "summary": "Each blocked hit grants 1 Bastion stack (cap 5): +4% more damage per stack."},
    "Immovable Fortress": {"name": "Immovable Fortress", "summary": "Stand unmoved with +15% all resistances and +20 block rating while above 40% health."},
    "Tireless Guard": {"name": "Tireless Guard", "summary": "Blocking a hit restores 1.5% health (once per 1.5 s)."},
    "Calm Guard, Rest Qi": {"name": "Calm Guard, Rest Qi", "summary": "+10% qi regen while you have a shield."},
    "Iron Bastion Counter-Ram": {"name": "Iron Bastion Counter-Ram", "summary": "Every blocked hit triggers a blunt shield-ram (75% power) and returns 25% damage; -25% evade."},
    "Juggernaut Shield Slam": {"name": "Juggernaut Shield Slam", "summary": "+30 block rating and +28% more damage while you have a shield; -20% art speed."},
    "Immovable Iron Citadel": {"name": "Immovable Iron Citadel", "summary": "Stand unmoved, double block effectiveness, take 25% less damage while shielded; no evade."},
}
