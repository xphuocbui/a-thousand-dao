#!/usr/bin/env python3
"""Wave 16a modular Dao Way definitions (8 Open Soul Ways, Docs 239-246).

Ways:
  239. kho_vinh   — Khô Vinh Đạo (Way of Wither & Bloom) [soul]
  240. than_niem  — Thần Niệm Đạo (Way of Divine Thought) [soul]
  241. tinh_than  — Tinh Thần Đạo (Way of Astral Spirit) [soul]
  242. giac_ngo   — Giác Ngộ Đạo (Way of Sudden Enlightenment) [soul]
  243. thanh_tinh — Thanh Tịnh Đạo (Way of Immaculate Purity) [soul]
  244. bi_minh    — Minh Tâm Đạo (Way of the Mirror Mind) [soul]
  245. quyet_tam  — Quyết Tâm Đạo (Way of Iron Resolve) [soul]
  246. hon_phach  — Hồn Phách Đạo (Way of the Three Hun & Seven Po) [soul]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave16a import SILHOUETTES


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
    # 239. Khô Vinh Đạo — Way of Wither & Bloom (soul)
    # ------------------------------------------------------------------
    {
        "id": "kho_vinh",
        "name": "Khô Vinh Đạo",
        "title": "Khô Vinh Luân Chuyển",
        "gloss": "Way of Wither & Bloom",
        "summary": "Alternating desiccation ticks that drain enemy vitality and rejuvenating blooms that restore your own.",
        "category": "soul",
        "accent": "#94B870",
        "req": {},
        "silhouette": "sil_kho_vinh",
        "road_name": "Khô Vinh Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ Khô Vinh (First Glimpse of Wither & Bloom)",
        "theme_stats": [
            "x_soul", "healing_pct", "healing_taken_pct", "health_regen_inc_pct",
            "status_duration_pct", "khi_huyet_pct", "soul_res_pct", "herb_growth_pct",
        ],
        "facets": [
            {
                "id": "kho_can", "name": "Khô Cạn", "gloss": "Autumn Desiccation",
                "small_name": "Khô Khí", "small": [("x_soul", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Thu Khô (Autumn Wither)", [("x_soul", [], 2.5)]),
                    ("Lạc Diệp (Falling Leaf)", [("status_duration_pct", [], 2.5)]),
                    ("Hút Mạch (Drained Sap)", [("x_soul", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Khô Mộc Hút Sinh (Withered-Root Sap Drain)", "Withered-Root Sap Drain", "major",
                             "Your hits apply 1 Withering stack for 5 s (once per 2 s); when an enemy takes a tick, gain +8% soul damage for 3 s."),
                "minors": [
                    eff("Héo Tàn (Blighted Bark)", "Blighted Bark", "minor", "+10% status duration on your ailments."),
                    eff("Vỏ Khô (Parched Husk)", "Parched Husk", "minor", "+8% soul damage."),
                ],
            },
            {
                "id": "vinh_sinh", "name": "Vinh Sinh", "gloss": "Spring Renewal",
                "small_name": "Vinh Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Xuân Mầm (Spring Bud)", [("healing_pct", [], 2.5)]),
                    ("Hồi Sinh (Returning Sap)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Mạch (Living Vein)", [("health_regen_inc_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Xuân Phong Hồi Vinh (Spring-Breeze Revival)", "Spring-Breeze Revival", "major",
                             "Every 3 ticks you deal to enemies restore 2.5% of your max vitality."),
                "minors": [
                    eff("Nụ Xanh (Verdant Bud)", "Verdant Bud", "minor", "+12% healing power."),
                    eff("Dưỡng Căn (Root Nourishment)", "Root Nourishment", "minor", "Increases herb growth rate by 15% in your herb field."),
                ],
            },
            {
                "id": "luan_hoi", "name": "Luân Hồi", "gloss": "Seasonal Turn",
                "small_name": "Chuyển Khí", "small": [("x_soul", [], 1.5), ("healing_pct", [], 1.5)],
                "notables": [
                    ("Tứ Thời (Four Seasons)", [("x_soul", [], 2.0), ("healing_pct", [], 1.5)]),
                    ("Khô Phùng Xuân (Wither Meets Spring)", [("healing_taken_pct", [], 2.5)]),
                    ("Sinh Diệt (Wax and Wane)", [("soul_res_pct", [], 2.0), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Khô Tận Vinh Lai (At Wither's End, Bloom)", "At Wither's End, Bloom", "major",
                             "Alternates Wither and Bloom every 2 pulses: Wither grants +18% soul damage; Bloom grants +20% healing and restores 3% max vitality on switch."),
                "minors": [
                    eff("Hơi Thở Mùa (Seasonal Breath)", "Seasonal Breath", "minor", "On pulse, restore 1.5% max vitality while below 50% vitality."),
                    eff("Tàn Rồi Nở (Fade Then Blossom)", "Fade Then Blossom", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "tinh_linh", "name": "Tinh Linh", "gloss": "Wood-Spirit Essence",
                "small_name": "Mộc Hồn", "small": [("khi_huyet_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Cổ Thụ (Ancient Trunk)", [("khi_huyet_pct", [], 2.5)]),
                    ("Linh Chi (Spirit Fungus)", [("soul_res_pct", [], 2.5)]),
                    ("Thảo Mộc Tâm (Herb-Spirit Heart)", [("herb_growth_pct", [], 2.0), ("healing_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Mộc Dưỡng Hồn (Verdant Spirit-Root)", "Verdant Spirit-Root", "major",
                             "When you restore vitality, gain +10% soul resistance and +10% soul damage for 4 s (once per 4 s)."),
                "minors": [
                    eff("Rễ Sâu (Deep Taproot)", "Deep Taproot", "minor", "+10% max vitality."),
                    eff("Linh Dược Thụ (Spirit-Herb Affinity)", "Spirit-Herb Affinity", "minor", "+10% alchemy success rate."),
                ],
            },
            {
                "id": "thuc_sinh", "name": "Thực Sinh", "gloss": "Parasitic Vitality",
                "small_name": "Thực Khí", "small": [("x_soul", [], 1.5), ("health_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Ký Sinh (Parasitic Vine)", [("x_soul", [], 2.5)]),
                    ("Hút Tinh (Vitality Sip)", [("health_regen_inc_pct", [], 2.5)]),
                    ("Bất Tử Đằng (Undying Vine)", [("healing_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Vĩnh Dạ Thực Sinh (Vitality-Siphoning Blight)", "Vitality-Siphoning Blight", "major",
                             "Your ticks leech 12% of their damage as vitality and inflict 1 Eroded stack on crits (once per 2 s)."),
                "minors": [
                    eff("Mầm Ký Sinh (Leech Sprout)", "Leech Sprout", "minor", "Your ticks leech 6% of their damage as vitality."),
                    eff("Sinh Khí Tự Hồi (Self-Mending Sap)", "Self-Mending Sap", "minor", "+15% vitality regeneration rate."),
                ],
            },
        ],
        "capstones": [
            cap("kho_can", "Nhất Niệm Khô Vinh (One Thought Withers, One Thought Blooms)", "One Thought Withers, One Thought Blooms", "keystone",
                "Every tick you deal to a withered foe grants +4% soul damage (stacks up to 6 times) and heals you for 1.2% max vitality.",
                "Direct non-tick hit damage is reduced by 12%."),
            cap("luan_hoi", "Tứ Quý Trường Xuân (Endless Seasonal Cycle)", "Endless Seasonal Cycle", "keystone",
                "Each time you heal above full vitality, convert overflow into a ward shield and gain +15% soul damage for 4 s.",
                "Spirit qi regeneration is reduced by 15%."),
            cap("thuc_sinh", "Khô Mộc Phùng Dương (Withered Tree Greets the Sun)", "Withered Tree Greets the Sun", "keystone",
                "When falling below 30% vitality once per fight, refuse defeat at 8% vitality, cleanse 2 ailments, and inflict 3 Withering stacks.",
                "Healing received from pills is reduced by 20%."),
        ],
    },

    # ------------------------------------------------------------------
    # 240. Thần Niệm Đạo — Way of Divine Thought (soul)
    # ------------------------------------------------------------------
    {
        "id": "than_niem",
        "name": "Thần Niệm Đạo",
        "title": "Thần Niệm Vô Tướng",
        "gloss": "Way of Divine Thought",
        "summary": "Lightning-fast divine sense probes that pierce stealth, expose openings, and accelerate opening soul strikes.",
        "category": "soul",
        "accent": "#70D6FF",
        "req": {},
        "silhouette": "sil_than_niem",
        "road_name": "Thần Niệm Lộ",
        "road_spec": [("than_thuc_pct", [], 2.0)],
        "start_name": "Ngộ Thần Niệm (First Glimpse of Divine Thought)",
        "theme_stats": [
            "than_thuc_pct", "x_soul", "accuracy_pct", "pierce_pct",
            "art_speed_pct", "crit_chance_pct", "than_thuc_cost_pct", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "linh_giac", "name": "Linh Giác", "gloss": "Keen Perception",
                "small_name": "Giác Khí", "small": [("accuracy_pct", [], 1.5), ("than_thuc_pct", [], 1.5)],
                "notables": [
                    ("Minh Sát (Clear Sight)", [("accuracy_pct", [], 2.5)]),
                    ("Thức Hải (Sea of Sense)", [("than_thuc_pct", [], 2.5)]),
                    ("Khám Phá (Pierce the Veil)", [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Phá Huyễn Chân Nhãn (Illusion-Piercing Gaze)", "Illusion-Piercing Gaze", "major",
                             "On fight start, gain +25% accuracy and inflict Exposed for 5 s on the foe."),
                "minors": [
                    eff("Nhãn Lực (Keen Eye)", "Keen Eye", "minor", "+14% accuracy."),
                    eff("Đọc Ý (Read Intent)", "Read Intent", "minor", "When your attack is evaded, gain +18% accuracy for 4 s."),
                ],
            },
            {
                "id": "tien_niem", "name": "Tiên Niệm", "gloss": "Preemptive Thought",
                "small_name": "Tiên Khí", "small": [("art_speed_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Tốc Niệm (Swift Thought)", [("art_speed_pct", [], 2.5)]),
                    ("Tiên Cơ (First Strike)", [("x_soul", [], 2.5)]),
                    ("Điện Quang (Thought Flash)", [("art_speed_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Nhất Niệm Tiên Phát (First-Thought Strike)", "First-Thought Strike", "major",
                             "Gain +30% opening haste for the first 4 s of battle and +18% soul damage on your opening hit."),
                "minors": [
                    eff("Niệm Tốc (Mental Cadence)", "Mental Cadence", "minor", "+10% art speed."),
                    eff("Khởi Niệm (Spark of Thought)", "Spark of Thought", "minor", "On fight start, gain +12% critical chance for 5 s."),
                ],
            },
            {
                "id": "xuyen_niem", "name": "Xuyên Niệm", "gloss": "Mind-Piercing Probe",
                "small_name": "Xuyên Thức", "small": [("pierce_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Châm Thức (Sense Needle)", [("pierce_pct", [], 2.5)]),
                    ("Thấu Hồn (Soul Probe)", [("x_soul", [], 2.5)]),
                    ("Khoét Khe (Find the Seam)", [("pierce_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thần Thức Xuyên Giáp (Sense-Piercing Lance)", "Sense-Piercing Lance", "major",
                             "Your soul hits gain +20% pierce and inflict 1 Off-Guard stack on critical hits (once per 2 s)."),
                "minors": [
                    eff("Khe Niệm (Hairline Crack)", "Hairline Crack", "minor", "+10% pierce."),
                    eff("Trực Giác Bén (Razor Intuition)", "Razor Intuition", "minor", "+8% critical chance."),
                ],
            },
            {
                "id": "phan_niem", "name": "Phân Niệm", "gloss": "Split Consciousness",
                "small_name": "Phân Thức", "small": [("than_thuc_pct", [], 1.5), ("than_thuc_cost_pct", [], 1.5)],
                "notables": [
                    ("Nhất Tâm Nhị Dụng (Twofold Mind)", [("than_thuc_pct", [], 2.5)]),
                    ("Tiết Thức (Frugal Sense)", [("than_thuc_cost_pct", [], 2.5)]),
                    ("Ngộ Đạo Tâm (Enlightened Focus)", [("ngo_tinh", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Bách Niệm Tề Phát (Hundred-Thought Volley)", "Hundred-Thought Volley", "major",
                             "Every 3 arts you fire unleash a free soul probe hit (0.45x power) and reduce your next art's cost by 15%."),
                "minors": [
                    eff("Nhẹ Thức (Effortless Focus)", "Effortless Focus", "minor", "-10% divine sense cost."),
                    eff("Thần Du Vạn Lý (Far-Wandering Sense)", "Far-Wandering Sense", "minor", "+12% escape chance and +10% travel speed in the world."),
                ],
            },
            {
                "id": "vo_tuong", "name": "Vô Tướng", "gloss": "Formless Projection",
                "small_name": "Vô Khí", "small": [("crit_chance_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Vô Ảnh (Shadowless)", [("crit_chance_pct", [], 2.5)]),
                    ("Thần Kích (Mind Strike)", [("x_soul", [], 2.5)]),
                    ("Khí Tượng (Thought Form)", [("than_thuc_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Thần Niệm Hóa Kiếm (Thought-Forged Blade)", "Thought-Forged Blade", "major",
                             "Your soul hits deal +15% more damage against targets with Exposed or Off-Guard."),
                "minors": [
                    eff("Ánh Niệm (Thought Gleam)", "Thought Gleam", "minor", "+10% soul damage."),
                    eff("Tĩnh Quán (Silent Observation)", "Silent Observation", "minor", "Increases comprehension by +3 when studying techniques."),
                ],
            },
        ],
        "capstones": [
            cap("tien_niem", "Nhất Niệm Định Càn Khôn (One Thought Decides Heaven and Earth)", "One Thought Decides Heaven and Earth", "keystone",
                "Your opening art is guaranteed to crit, deals +30% more damage, and pierces 25% of enemy wards.",
                "Art speed drops by 10% after the first 6 s of battle."),
            cap("xuyen_niem", "Thần Thức Vô Ngại (Unobstructed Divine Sense)", "Unobstructed Divine Sense", "keystone",
                "Your soul hits ignore block and deal +18% more damage to enemies with any active ward.",
                "Max vitality is reduced by 10%."),
            cap("phan_niem", "Vạn Niệm Quy Nhất (Ten Thousand Thoughts as One)", "Ten Thousand Thoughts as One", "keystone",
                "Every 4 arts fired grant +12% art speed and +10% soul damage for the rest of the fight (stacks up to 3 times).",
                "Basic attack damage is reduced by 20%."),
        ],
    },

    # ------------------------------------------------------------------
    # 241. Tinh Thần Đạo — Way of Astral Spirit (soul)
    # ------------------------------------------------------------------
    {
        "id": "tinh_than",
        "name": "Tinh Thần Đạo",
        "title": "Tinh Thần Bất Diệt",
        "gloss": "Way of Astral Spirit",
        "summary": "Astral spirit projection that endures soul assaults, anchors decoys, and steadily replenishes spirit qi.",
        "category": "soul",
        "accent": "#8F9BFF",
        "req": {},
        "silhouette": "sil_tinh_than",
        "road_name": "Tinh Thần Lộ",
        "road_spec": [("linh_luc_pct", [], 2.0)],
        "start_name": "Ngộ Tinh Thần (First Glimpse of Astral Spirit)",
        "theme_stats": [
            "linh_luc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct", "soul_res_pct",
            "x_soul", "ward_efficiency_pct", "linh_luc_on_crit_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "tinh_hai", "name": "Tinh Hải", "gloss": "Astral Sea",
                "small_name": "Tinh Khí", "small": [("linh_luc_pct", [], 1.5), ("linh_luc_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Biển Sao (Star Sea)", [("linh_luc_pct", [], 2.5)]),
                    ("Triều Tinh (Astral Tide)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Hội Tinh (Star Convergence)", [("linh_luc_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Tinh Hải Hồi Triều (Astral-Sea Tide)", "Astral-Sea Tide", "major",
                             "On every pulse, restore 2.5% of max spirit qi; while above 70% spirit qi, gain +14% soul damage."),
                "minors": [
                    eff("Dòng Sao (Starlight Stream)", "Starlight Stream", "minor", "+15% spirit qi regeneration rate."),
                    eff("Tụ Tinh (Gathered Starlight)", "Gathered Starlight", "minor", "+12% max spirit qi."),
                ],
            },
            {
                "id": "than_anh", "name": "Thần Ảnh", "gloss": "Astral Projection",
                "small_name": "Ảnh Khí", "small": [("soul_res_pct", [], 1.5), ("ward_efficiency_pct", [], 1.5)],
                "notables": [
                    ("Huyễn Ảnh (Spirit Mirage)", [("soul_res_pct", [], 2.5)]),
                    ("Tinh Tráo (Astral Veil)", [("ward_efficiency_pct", [], 2.5)]),
                    ("Thân Ngoại Thân (Out-of-Body)", [("soul_res_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Thần Phân Ảnh (Astral Decoy)", "Astral Decoy", "major",
                             "On fight start, conjure an astral decoy absorbing 15% of your max vitality; when it breaks, restore 12% max spirit qi."),
                "minors": [
                    eff("Hồn Kiên (Steadfast Spirit)", "Steadfast Spirit", "minor", "+10% soul resistance."),
                    eff("Màn Sao (Starry Screen)", "Starry Screen", "minor", "+10% ward efficiency."),
                ],
            },
            {
                "id": "tinh_huy", "name": "Tinh Huy", "gloss": "Starlight Radiance",
                "small_name": "Huy Khí", "small": [("x_soul", [], 1.5), ("linh_luc_on_crit_pct", [], 1.5)],
                "notables": [
                    ("Ánh Sao (Star Beam)", [("x_soul", [], 2.5)]),
                    ("Hồi Tinh (Starlight Spark)", [("linh_luc_on_crit_pct", [], 2.5)]),
                    ("Tinh Quang Phản Chiếu (Starlight Reflection)", [("soul_res_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Tinh Huy Chiếu Hồn (Starlight Soul-Flare)", "Starlight Soul-Flare", "major",
                             "Critical hits restore 4% max spirit qi and deal +15% soul damage for 3 s (once per 2 s)."),
                "minors": [
                    eff("Tia Sao (Starlet)", "Starlet", "minor", "+10% soul damage."),
                    eff("Tinh Nạp (Astral Intake)", "Astral Intake", "minor", "Restore 2% max spirit qi when you land a critical hit (once per 1.5 s)."),
                ],
            },
            {
                "id": "bat_diet", "name": "Bất Diệt", "gloss": "Undying Spirit",
                "small_name": "Kiên Hồn", "small": [("soul_res_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tinh Hồn Cố Thủ (Anchored Soul)", [("soul_res_pct", [], 2.5)]),
                    ("Đạo Tâm Vững (Steady Dao Heart)", [("dao_tam", [], 2.5)]),
                    ("Kháng Thức (Sense Shield)", [("ward_efficiency_pct", [], 1.5), ("linh_luc_regen_inc_pct", [], 1.5)]),
                ],
                "major": eff("Tinh Thần Thủ Hộ (Astral Soul-Guard)", "Astral Soul-Guard", "major",
                             "When taking a soul hit, gain +18% soul resistance for 4 s and restore 3% max spirit qi (once per 3 s)."),
                "minors": [
                    eff("Trấn Hồn (Calm the Soul)", "Calm the Soul", "minor", "+12% soul resistance."),
                    eff("Dưỡng Tinh (Nourish the Spirit)", "Nourish the Spirit", "minor", "+10% spirit qi recovery during seclusion."),
                ],
            },
            {
                "id": "van_tinh", "name": "Vạn Tinh", "gloss": "Myriad Stars",
                "small_name": "Vạn Khí", "small": [("linh_luc_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Thiên Tinh (Sky Stars)", [("linh_luc_pct", [], 2.5)]),
                    ("Tinh Lạc (Falling Star)", [("x_soul", [], 2.5)]),
                    ("Tinh Túy (Astral Marrow)", [("linh_luc_regen_inc_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Vạn Tinh Quy Nguyên (Myriad Stars Return)", "Myriad Stars Return", "major",
                             "Spending spirit qi on arts grants 1 Astral stack (cap 5); at 5 stacks, consume them to restore 15% max spirit qi and gain +20% soul damage for 4 s."),
                "minors": [
                    eff("Tàn Tinh (Residual Starlight)", "Residual Starlight", "minor", "Reduce art spirit qi cost by 8%."),
                    eff("Tinh Đài (Astral Terrace)", "Astral Terrace", "minor", "+10% cultivation speed during breakthroughs."),
                ],
            },
        ],
        "capstones": [
            cap("tinh_hai", "Tinh Hải Vô Tận (Boundless Astral Sea)", "Boundless Astral Sea", "keystone",
                "Your spirit qi regeneration cannot be halted and increases by 30%; gain +20% soul damage while above 50% spirit qi.",
                "Physical attack power is reduced by 15%."),
            cap("than_anh", "Tinh Thần Bất Diệt (Undying Astral Spirit)", "Undying Astral Spirit", "keystone",
                "When you take lethal damage once per fight, project an astral remnant at 10% vitality and 50% spirit qi, gaining +25% soul resistance for 5 s.",
                "Max vitality is reduced by 12%."),
            cap("van_tinh", "Cửu Thiên Tinh Tướng (Nine-Heavens Astral Avatar)", "Nine-Heavens Astral Avatar", "keystone",
                "Every art fired gains +15% soul damage and grants a ward equal to 4% max spirit qi (once per 2 s).",
                "Evade chance is reduced by 10%."),
        ],
    },

    # ------------------------------------------------------------------
    # 242. Giác Ngộ Đạo — Way of Sudden Enlightenment (soul)
    # ------------------------------------------------------------------
    {
        "id": "giac_ngo",
        "name": "Giác Ngộ Đạo",
        "title": "Đốn Ngộ Huyền Cơ",
        "gloss": "Way of Sudden Enlightenment",
        "summary": "An epiphany counter charged by evades, crits, and blocks that erupts into a decisive burst state.",
        "category": "soul",
        "accent": "#FFE066",
        "req": {},
        "silhouette": "sil_giac_ngo",
        "road_name": "Đốn Ngộ Lộ",
        "road_spec": [("crit_chance_pct", [], 2.0)],
        "start_name": "Ngộ Đốn Ngộ (First Glimpse of Sudden Enlightenment)",
        "theme_stats": [
            "crit_chance_pct", "crit_damage_pct", "evade_pct", "block_rating",
            "x_soul", "art_speed_pct", "ngo_tinh", "dao_tam",
        ],
        "facets": [
            {
                "id": "don_ngo", "name": "Đốn Ngộ", "gloss": "Sudden Spark",
                "small_name": "Ngộ Khí", "small": [("crit_chance_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Linh Quang (Flash of Insight)", [("crit_chance_pct", [], 2.5)]),
                    ("Đốn Khai (Sudden Opening)", [("x_soul", [], 2.5)]),
                    ("Ngộ Cơ (Seize the Moment)", [("crit_damage_pct", [], 2.0), ("ngo_tinh", [], 1.5)]),
                ],
                "major": eff("Tức Khắc Đốn Ngộ (Instant Epiphany)", "Instant Epiphany", "major",
                             "Evading, blocking, or landing a crit adds 1 Epiphany stack (cap 5); at 5 stacks, enter Enlightened for 4 s (+25% soul damage and +15% art speed)."),
                "minors": [
                    eff("Tia Sáng (Enlightening Flash)", "Enlightening Flash", "minor", "+8% critical chance."),
                    eff("Mở Mắt (Opened Eye)", "Opened Eye", "minor", "+18% critical damage."),
                ],
            },
            {
                "id": "hoat_than", "name": "Hoạt Thân", "gloss": "Effortless Dodge",
                "small_name": "Hoạt Khí", "small": [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)],
                "notables": [
                    ("Thoát Xác (Slip the Form)", [("evade_pct", [], 2.5)]),
                    ("Khinh Linh (Light Spirit)", [("art_speed_pct", [], 2.5)]),
                    ("Linh Động (Fluid Motion)", [("evade_pct", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Né Đòn Sinh Ngộ (Insight Through Evasion)", "Insight Through Evasion", "major",
                             "When you evade an attack, gain +15% critical chance and +12% art speed for 3 s (once per 1.5 s)."),
                "minors": [
                    eff("Thân Nhẹ (Weightless Step)", "Weightless Step", "minor", "+6% evade."),
                    eff("Nhanh Trí (Quick Wit)", "Quick Wit", "minor", "+8% art speed."),
                ],
            },
            {
                "id": "bat_dong", "name": "Bất Động", "gloss": "Calm Parry",
                "small_name": "Định Khí", "small": [("block_rating", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Tĩnh Gạt (Still Parry)", [("block_rating", [], 2.5)]),
                    ("Tâm Định (Settled Mind)", [("dao_tam", [], 2.5)]),
                    ("Thủ Trung Kiến Cơ (See Through the Guard)", [("block_rating", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Định Tâm Phản Ngộ (Parry Awakening)", "Parry Awakening", "major",
                             "When you block an attack, restore 3% max spirit qi and gain +15% soul damage on your next hit (once per 1.5 s)."),
                "minors": [
                    eff("Vững Tay (Steady Guard)", "Steady Guard", "minor", "+12% block rating."),
                    eff("Bất Kinh (Unstartled)", "Unstartled", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "thien_co", "name": "Thiên Cơ", "gloss": "Heavenly Opportunity",
                "small_name": "Cơ Khí", "small": [("crit_damage_pct", [], 2.0), ("ngo_tinh", [], 1.5)],
                "notables": [
                    ("Nhìn Thấu (See Through)", [("ngo_tinh", [], 2.5)]),
                    ("Phá Cục (Break the Stalemate)", [("crit_damage_pct", [], 2.5)]),
                    ("Khai Khiếu (Unblock the Aperture)", [("x_soul", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Thiên Cơ Nhất Thiểm (Heavenly Flash)", "Heavenly Flash", "major",
                             "Every 4th critical hit triggers a guaranteed critical follow-up soul burst (0.5x power)."),
                "minors": [
                    eff("Tâm Linh Tương Thông (Lucid Spark)", "Lucid Spark", "minor", "+10% soul damage."),
                    eff("Đốn Ngộ Tu Hành (Flash of Comprehension)", "Flash of Comprehension", "minor", "+12% breakthrough insight bonus."),
                ],
            },
            {
                "id": "minh_chung", "name": "Minh Chứng", "gloss": "Luminous Proof",
                "small_name": "Chứng Khí", "small": [("x_soul", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Chứng Đạo (Attest the Dao)", [("x_soul", [], 2.5)]),
                    ("Hội Tâm (Resonant Smile)", [("crit_chance_pct", [], 2.5)]),
                    ("Quán Thông (Complete Clarity)", [("dao_tam", [], 2.0), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Đại Ngộ Bộc Phát (Grand Awakening Burst)", "Grand Awakening Burst", "major",
                             "When you enter Enlightened or land a critical hit while Enlightened, cleanse 1 ailment and gain +20% critical damage for 3 s (once per 3 s)."),
                "minors": [
                    eff("Chân Ý (True Intent)", "True Intent", "minor", "+15% critical damage."),
                    eff("Tĩnh Tư (Quiet Contemplation)", "Quiet Contemplation", "minor", "Gain +10% mission and sect insight rewards."),
                ],
            },
        ],
        "capstones": [
            cap("don_ngo", "Nhất Triêu Đốn Ngộ (One-Morning Awakening)", "One-Morning Awakening", "keystone",
                "While Enlightened, your hits are guaranteed to crit and deal +25% more soul damage.",
                "Outside Enlightened, your critical damage is reduced by 25%."),
            cap("thien_co", "Phá Vọng Kiến Chân (Shatter Illusion, See Truth)", "Shatter Illusion, See Truth", "keystone",
                "Evading or blocking immediately resets your art cooldown to the next pulse and grants +20% soul damage for 2 s (once per 3 s).",
                "Max ward efficiency is reduced by 15%."),
            cap("minh_chung", "Đốn Ngộ Thành Đạo (Enlightenment Perfected)", "Enlightenment Perfected", "keystone",
                "Epiphany triggers at 3 stacks instead of 5 and lasts 6 s, granting +15% evade and +15% block while active.",
                "Base vitality is reduced by 12%."),
        ],
    },

    # ------------------------------------------------------------------
    # 243. Thanh Tịnh Đạo — Way of Immaculate Purity (soul)
    # ------------------------------------------------------------------
    {
        "id": "thanh_tinh",
        "name": "Thanh Tịnh Đạo",
        "title": "Thanh Tịnh Bất Nhiễm",
        "gloss": "Way of Immaculate Purity",
        "summary": "Cleanses charm, fear, and possession while guarding spiritual serenity against heart demons and curses.",
        "category": "soul",
        "accent": "#E8F7FF",
        "req": {},
        "silhouette": "sil_thanh_tinh",
        "road_name": "Thanh Tịnh Lộ",
        "road_spec": [("tam_ma_resist_pct", [], 2.0)],
        "start_name": "Ngộ Thanh Tịnh (First Glimpse of Immaculate Purity)",
        "theme_stats": [
            "dao_tam", "tam_ma_resist_pct", "soul_res_pct", "status_resist_pct",
            "timer_resist_pct", "x_soul", "healing_pct", "linh_luc_regen_inc_pct",
        ],
        "facets": [
            {
                "id": "vo_cau", "name": "Vô Cấu", "gloss": "Spotless Mind",
                "small_name": "Tịnh Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Bất Nhiễm (Untainted)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Trừ Ma (Banish Demons)", [("dao_tam", [], 2.5)]),
                    ("Tâm Như Thủy (Mind Like Still Water)", [("dao_tam", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Thanh Tâm Tẩy Trược (Pure-Heart Cleansing)", "Pure-Heart Cleansing", "major",
                             "Every 2 pulses, cleanse 1 ailment from yourself; if an ailment is cleansed, restore 2% max vitality."),
                "minors": [
                    eff("Áo Trắng (Spotless Robe)", "Spotless Robe", "minor", "+14% status resistance."),
                    eff("Định Thần (Still the Spirit)", "Still the Spirit", "minor", "+15% heart-demon resistance."),
                ],
            },
            {
                "id": "minh_tinh", "name": "Minh Tịnh", "gloss": "Lucid Calm",
                "small_name": "Minh Khí", "small": [("dao_tam", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Hồn Tĩnh (Quiet Soul)", [("soul_res_pct", [], 2.0)]),
                    ("Bất Loạn (Unshaken)", [("timer_resist_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                    ("Thanh Phong (Pure Breeze)", [("tam_ma_resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Bất Động Thanh Liên (Unshaken Pure Lotus)", "Unshaken Pure Lotus", "major",
                             "Gain +25% resistance to charm, fear, and possession; whenever you resist or cleanse an ailment, gain +15% soul resistance for 4 s."),
                "minors": [
                    eff("Vô Úy (Fearless Calm)", "Fearless Calm", "minor", "+12% timer resistance."),
                    eff("Tịnh Hồn (Pure Soul)", "Pure Soul", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "linh_tuyen", "name": "Linh Tuyền", "gloss": "Pure Spring",
                "small_name": "Tuyền Khí", "small": [("dao_tam", [], 1.5), ("linh_luc_regen_inc_pct", [], 1.5)],
                "notables": [
                    ("Cam Lộ (Sweet Dew)", [("healing_pct", [], 2.0), ("dao_tam", [], 1.5)]),
                    ("Suối Trong (Clear Spring)", [("linh_luc_regen_inc_pct", [], 2.5)]),
                    ("Nhuận Tâm (Moisten the Heart)", [("tam_ma_resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Cam Lộ Tẩy Trần (Sweet-Dew Purification)", "Sweet-Dew Purification", "major",
                             "When you cleanse an ailment, restore 3% max spirit qi and 3% max vitality (once per 3 s)."),
                "minors": [
                    eff("Giọt Sương (Lustral Dewdrop)", "Lustral Dewdrop", "minor", "+10% healing power."),
                    eff("Tẩy Trần (Wash the Dust)", "Wash the Dust", "minor", "Reduce heart demon accumulation by 20% during world events."),
                ],
            },
            {
                "id": "truc_ta", "name": "Trục Tà", "gloss": "Banish Malice",
                "small_name": "Trục Khí", "small": [("x_soul", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Phá Mê (Dispel Delusion)", [("x_soul", [], 2.5)]),
                    ("Tịnh Quang (Pure Light)", [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)]),
                    ("Chính Khí (Righteous Breath)", [("dao_tam", [], 2.0), ("tam_ma_resist_pct", [], 2.0)]),
                ],
                "major": eff("Tịnh Quang Trục Ám (Pure-Light Exorcism)", "Pure-Light Exorcism", "major",
                             "Your soul hits deal +16% more damage while you have no active ailments, and strip 1 buff on crit (once per 3 s)."),
                "minors": [
                    eff("Chiếu Tà (Reveal Malice)", "Reveal Malice", "minor", "+10% soul damage."),
                    eff("Định Tĩnh (Serene Poise)", "Serene Poise", "minor", "+10% spirit qi regeneration rate."),
                ],
            },
            {
                "id": "vien_man", "name": "Viên Mãn", "gloss": "Complete Serenity",
                "small_name": "Viên Khí", "small": [("dao_tam", [], 2.0), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Viên Dung (Harmonious)", [("dao_tam", [], 2.5)]),
                    ("Thường Tịnh (Ever-Still)", [("soul_res_pct", [], 2.5)]),
                    ("An Nhiên (At Ease)", [("tam_ma_resist_pct", [], 2.0), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Tâm Tịnh Vô Trần (Dustless Serenity)", "Dustless Serenity", "major",
                             "On fight start, cleanse 2 ailments and gain +15% soul resistance and +15% status resistance for 6 s."),
                "minors": [
                    eff("Tịnh Tọa (Still Meditation)", "Still Meditation", "minor", "+12% pill toxin resistance."),
                    eff("An Tâm (Unclouded Serenity)", "Unclouded Serenity", "minor", "+10% cultivation speed during tribulations."),
                ],
            },
        ],
        "capstones": [
            cap("vo_cau", "Bạch Liên Bất Nhiễm (White Lotus Untainted by Mud)", "White Lotus Untainted by Mud", "keystone",
                "You are immune to charm, fear, and possession, and gain +20% soul damage whenever you have zero ailments.",
                "Your own ailment durations on enemies are reduced by 30%."),
            cap("truc_ta", "Thanh Tịnh Phá Tà (Immaculate Light Shatters Malice)", "Immaculate Light Shatters Malice", "keystone",
                "Every cleanse triggers a pure soul pulse dealing 0.6x soul damage and applying 1 Exposed stack to the enemy.",
                "Critical damage is reduced by 20%."),
            cap("vien_man", "Thường Lạc Ngã Tịnh (Eternal Stillness)", "Eternal Stillness", "keystone",
                "On every pulse, gain +4% soul resistance and +4% status resistance (stacks up to 5 times) until you take a critical hit.",
                "Art speed is reduced by 10%."),
        ],
    },

    # ------------------------------------------------------------------
    # 244. Minh Tâm Đạo — Way of the Mirror Mind (soul)
    # ------------------------------------------------------------------
    {
        "id": "bi_minh",
        "name": "Minh Tâm Đạo",
        "title": "Minh Tâm Chiếu Ảnh",
        "gloss": "Way of the Mirror Mind",
        "summary": "A still mirror-mind that reads repeated enemy attacks to sharpen accuracy and dampen incoming critical force.",
        "category": "soul",
        "accent": "#C0D6E4",
        "req": {},
        "silhouette": "sil_bi_minh",
        "road_name": "Minh Tâm Lộ",
        "road_spec": [("accuracy_pct", [], 2.0)],
        "start_name": "Ngộ Minh Tâm (First Glimpse of the Mirror Mind)",
        "theme_stats": [
            "accuracy_pct", "soul_res_pct", "evade_pct", "block_rating",
            "x_soul", "resist_pct", "dao_tam", "ngo_tinh",
        ],
        "facets": [
            {
                "id": "chieu_kinh", "name": "Chiếu Kính", "gloss": "Clear Mirror",
                "small_name": "Kính Khí", "small": [("accuracy_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Kính Sáng (Bright Mirror)", [("accuracy_pct", [], 2.5)]),
                    ("Tâm Gương (Mirror Heart)", [("soul_res_pct", [], 2.5)]),
                    ("Soi Rõ (Clear Reflection)", [("accuracy_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Kính Chiếu Hình (Mirror-Heart Reflection)", "Mirror-Heart Reflection", "major",
                             "Each hit you take or evade adds 1 Read stack (cap 6), granting +4% accuracy and +3% evade per stack."),
                "minors": [
                    eff("Lau Bụi Kính (Wipe the Mirror)", "Wipe the Mirror", "minor", "+12% accuracy."),
                    eff("Đọc Chiêu (Read the Form)", "Read the Form", "minor", "+8% evade against repeated hits."),
                ],
            },
            {
                "id": "hoa_kinh", "name": "Hóa Kình", "gloss": "Dampen Force",
                "small_name": "Hóa Khí", "small": [("resist_pct", [], 1.5), ("block_rating", [], 1.5)],
                "notables": [
                    ("Tiêu Lực (Dissipate Force)", [("resist_pct", [], 2.5)]),
                    ("Đỡ Gạt Nhẹ (Soft Parry)", [("block_rating", [], 2.5)]),
                    ("Trầm Tĩnh (Calm Absorption)", [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Minh Kính Tiêu Lực (Mirror Dampening)", "Mirror Dampening", "major",
                             "Incoming hits lose 10% damage per consecutive hit in a batch and incoming critical damage is dampened by 15%."),
                "minors": [
                    eff("Gương Phẳng (Level Mirrorface)", "Level Mirrorface", "minor", "+10% physical resistance."),
                    eff("Hãm Thế (Check Momentum)", "Check Momentum", "minor", "+10% block rating."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Reflective Strike",
                "small_name": "Phản Khí", "small": [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Phản Quang (Reflected Light)", [("x_soul", [], 2.5)]),
                    ("Hồi Âm (Mirror Echo)", [("soul_res_pct", [], 2.5)]),
                    ("Kính Ảnh (Mirror Image)", [("x_soul", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Kính Hoa Thủy Nguyệt (Moon-in-Water Reflection)", "Moon-in-Water Reflection", "major",
                             "Reflects the first enemy hit each fight and returns 12% of soul damage taken back to the attacker."),
                "minors": [
                    eff("Ánh Kính (Mirror Glint)", "Mirror Glint", "minor", "+10% soul damage."),
                    eff("Linh Kính (Spirit Glass)", "Spirit Glass", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "doc_tam", "name": "Đọc Tâm", "gloss": "Mind Reading",
                "small_name": "Đọc Khí", "small": [("ngo_tinh", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Thấu Thị (Insightful Gaze)", [("ngo_tinh", [], 2.5)]),
                    ("Định Điểm (Pinpoint)", [("accuracy_pct", [], 2.5)]),
                    ("Tâm Ấn (Mind Seal)", [("dao_tam", [], 2.0), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Minh Tâm Đọc Chiêu (Mirror-Mind Foresight)", "Mirror-Mind Foresight", "major",
                             "When the enemy fires an art, gain +15% evade and +15% accuracy for 3 s (once per 2 s)."),
                "minors": [
                    eff("Sắc Bén (Clear Edge)", "Clear Edge", "minor", "+10% soul damage against enemies with buffs."),
                    eff("Học Nhanh (Swift Study)", "Swift Study", "minor", "+12% technique mastery gain rate."),
                ],
            },
            {
                "id": "vo_song", "name": "Vô Song", "gloss": "Unclouded Stillness",
                "small_name": "Tĩnh Khí", "small": [("dao_tam", [], 1.5), ("evade_pct", [], 1.5)],
                "notables": [
                    ("Bất Động Tâm (Still Heart)", [("dao_tam", [], 2.5)]),
                    ("Thoát Ảnh (Slip the Shadow)", [("evade_pct", [], 2.5)]),
                    ("Kính Viên (Round Mirror)", [("block_rating", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tâm Kính Bất Loạn (Unclouded Mirror)", "Unclouded Mirror", "major",
                             "When you are hit by a critical strike, gain +25% damage dampening and +15% soul resistance for 3 s (once per 3 s)."),
                "minors": [
                    eff("Vững Như Kính (Poised Mirror)", "Poised Mirror", "minor", "+8% evade."),
                    eff("Tự Tỉnh (Self-Reflection)", "Self-Reflection", "minor", "+10% spirit qi recovery during travel."),
                ],
            },
        ],
        "capstones": [
            cap("chieu_kinh", "Minh Tâm Kiến Tánh (Clear Mirror Reveals True Nature)", "Clear Mirror Reveals True Nature", "keystone",
                "At 6 Read stacks, your hits ignore evade and gain +22% soul damage.",
                "Opening haste is disabled; you cannot act faster in the first 3 s."),
            cap("hoa_kinh", "Thủy Kính Vô Ba (Still Water Knows No Waves)", "Still Water Knows No Waves", "keystone",
                "Enemy critical strikes against you cannot exceed 140% critical multiplier and grant you +15% soul resistance for 4 s.",
                "Your own critical chance is reduced by 12%."),
            cap("phan_chieu", "Tâm Kính Phản Chiếu (Absolute Mirror Reflection)", "Absolute Mirror Reflection", "keystone",
                "Whenever you evade or block an enemy art, immediately fire a free soul counter-hit (0.55x power, once per 2 s).",
                "Max vitality is reduced by 10%."),
        ],
    },

    # ------------------------------------------------------------------
    # 245. Quyết Tâm Đạo — Way of Iron Resolve (soul)
    # ------------------------------------------------------------------
    {
        "id": "quyet_tam",
        "name": "Quyết Tâm Đạo",
        "title": "Thiết Chí Phần Hồn",
        "gloss": "Way of Iron Resolve",
        "summary": "Voluntarily burns spare vitality at critical moments to unleash massive unblockable soul bursts.",
        "category": "soul",
        "accent": "#E64848",
        "req": {},
        "silhouette": "sil_quyet_tam",
        "road_name": "Quyết Tâm Lộ",
        "road_spec": [("x_soul", [], 2.0)],
        "start_name": "Ngộ Quyết Tâm (First Glimpse of Iron Resolve)",
        "theme_stats": [
            "x_soul", "attack_pct", "pierce_pct", "crit_damage_pct",
            "khi_huyet_pct", "dao_tam", "soul_res_pct", "resist_pen_pct",
        ],
        "facets": [
            {
                "id": "thieu_huyet", "name": "Thiêu Huyết", "gloss": "Vitality Burn",
                "small_name": "Huyết Khí", "small": [("x_soul", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Đốt Mạch (Burn the Vein)", [("x_soul", [], 2.5)]),
                    ("Huyết Hậu (Deep Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Lấy Mạng Đổi Đòn (Life for Blow)", [("attack_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Phần Huyết Thúc Hồn (Burn Blood, Drive Soul)", "Burn Blood, Drive Soul", "major",
                             "When you fire an art above 45% vitality, burn 3% current vitality to deal +22% soul damage on that art."),
                "minors": [
                    eff("Liều Mình (Reckless Grit)", "Reckless Grit", "minor", "+10% soul damage."),
                    eff("Khí Huyết Dồi Dào (Full-Blooded)", "Full-Blooded", "minor", "+12% max vitality."),
                ],
            },
            {
                "id": "pha_thu", "name": "Phá Thủ", "gloss": "Unblockable Will",
                "small_name": "Phá Khí", "small": [("pierce_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Xuyên Thành (Breach the Wall)", [("pierce_pct", [], 2.5)]),
                    ("Phá Kháng (Shatter Ward)", [("resist_pen_pct", [], 2.5)]),
                    ("Chí Thẳng (Unbending Thrust)", [("pierce_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Thiết Chí Phá Giáp (Iron-Will Breach)", "Iron-Will Breach", "major",
                             "Your soul hits gain +20% pierce and +15% resistance penetration against blocking foes."),
                "minors": [
                    eff("Mũi Nhọn Ý Chí (Pointed Will)", "Pointed Will", "minor", "+10% pierce."),
                    eff("Đâm Thẳng (Straight Through)", "Straight Through", "minor", "+12% resistance penetration."),
                ],
            },
            {
                "id": "tu_chien", "name": "Tử Chiến", "gloss": "Last-Stand Fury",
                "small_name": "Chiến Khí", "small": [("attack_pct", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Càng Thương Càng Mạnh (Fiercer Wounded)", [("attack_pct", [], 2.5)]),
                    ("Tuyệt Cảnh (Desperate Edge)", [("crit_damage_pct", [], 2.5)]),
                    ("Bất Khuất (Unyielding)", [("dao_tam", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tuyệt Cảnh Phản Kích (Last-Stand Soul Burst)", "Last-Stand Soul Burst", "major",
                             "While below 50% vitality, gain +25% soul damage and +18% critical damage."),
                "minors": [
                    eff("Hận Chí (Unbending Grit)", "Unbending Grit", "minor", "+12% attack power."),
                    eff("Bạo Chí (Fierce Will)", "Fierce Will", "minor", "+15% critical damage."),
                ],
            },
            {
                "id": "kien_dinh", "name": "Kiên Định", "gloss": "Unshaken Spine",
                "small_name": "Định Chí", "small": [("dao_tam", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Thiết Cốt (Iron Spine)", [("dao_tam", [], 2.5)]),
                    ("Hồn Cứng (Tempered Soul)", [("soul_res_pct", [], 2.5)]),
                    ("Không Lùi (No Step Back)", [("khi_huyet_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Bất Khuất Chiến Hồn (Unbroken Battle-Soul)", "Unbroken Battle-Soul", "major",
                             "You cannot be pushed or interrupted easily (+20% soul resistance), and taking a heavy hit grants +15% soul damage for 3 s."),
                "minors": [
                    eff("Ý Chí Thép (Steel Intent)", "Steel Intent", "minor", "+10% soul resistance."),
                    eff("Thắng Cảnh (Trial Grit)", "Trial Grit", "minor", "+10% mission combat rewards."),
                ],
            },
            {
                "id": "dong_quy", "name": "Đồng Quy", "gloss": "All-In Sacrifice",
                "small_name": "Quy Khí", "small": [("x_soul", [], 1.5), ("crit_damage_pct", [], 2.0)],
                "notables": [
                    ("Bỏ Mạng (All-In)", [("x_soul", [], 2.5)]),
                    ("Chí Tuyệt (Final Resolve)", [("crit_damage_pct", [], 2.5)]),
                    ("Hồn Bộc (Soul Eruption)", [("attack_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Quyết Tử Nhất Kích (Do-or-Die Soul Strike)", "Do-or-Die Soul Strike", "major",
                             "Every 4th hit burns 2% current vitality to gain +30% soul damage and +20% bypass on that hit."),
                "minors": [
                    eff("Nén Đau (Swallow the Pain)", "Swallow the Pain", "minor", "Reduce self-inflicted vitality burn cost by 15%."),
                    eff("Lửa Quyết Tâm (Ember of Resolve)", "Ember of Resolve", "minor", "+12% tribulation survival resilience."),
                ],
            },
        ],
        "capstones": [
            cap("thieu_huyet", "Phần Thân Độ Hồn (Burn Flesh to Temper Soul)", "Burn Flesh to Temper Soul", "keystone",
                "You may cast arts using vitality instead of spirit qi when low on qi, and burning vitality grants +35% soul damage for 3 s.",
                "Healing received from all sources is reduced by 25%."),
            cap("pha_thu", "Nhất Quyết Phá Vạn Pháp (One Resolve Breaks Ten Thousand Laws)", "One Resolve Breaks Ten Thousand Laws", "keystone",
                "Your soul hits ignore enemy block and deal +20% more damage when you are below 60% vitality.",
                "You cannot evade enemy attacks."),
            cap("tu_chien", "Chí Tồn Bất Diệt (Resolve Outlasts Death)", "Resolve Outlasts Death", "keystone",
                "Once per fight when taking lethal damage, survive at 1% vitality and immediately fire a free soul burst (0.8x power) with +30% soul damage.",
                "Max ward efficiency is reduced by 25%."),
        ],
    },

    # ------------------------------------------------------------------
    # 246. Hồn Phách Đạo — Way of the Three Hun & Seven Po (soul)
    # ------------------------------------------------------------------
    {
        "id": "hon_phach",
        "name": "Hồn Phách Đạo",
        "title": "Tam Hồn Thất Phách",
        "gloss": "Way of the Three Hun & Seven Po",
        "summary": "Cyclic spiritual Hun and physical Po pulses that alternate between fortifying soul defense and amplifying soul strikes.",
        "category": "soul",
        "accent": "#B48AFF",
        "req": {},
        "silhouette": "sil_hon_phach",
        "road_name": "Hồn Phách Lộ",
        "road_spec": [("soul_res_pct", [], 2.0)],
        "start_name": "Ngộ Hồn Phách (First Glimpse of the Three Hun & Seven Po)",
        "theme_stats": [
            "soul_res_pct", "x_soul", "khi_huyet_pct", "linh_luc_pct",
            "defense_pct", "attack_pct", "dao_tam", "lifespan_pct",
        ],
        "facets": [
            {
                "id": "tam_hon", "name": "Tam Hồn", "gloss": "Three Ethereal Hun",
                "small_name": "Hồn Khí", "small": [("x_soul", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Thái Thanh Hồn (Celestial Hun)", [("x_soul", [], 2.5)]),
                    ("Sảng Linh Hồn (Lucid Hun)", [("linh_luc_pct", [], 2.5)]),
                    ("U Tinh Hồn (Deep Hun)", [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Tam Hồn Tụ Đỉnh (Three Hun Converge)", "Three Hun Converge", "major",
                             "Every 3rd pulse enters Hun Ascendant for 3 s, granting +22% soul damage and restoring 3% max spirit qi."),
                "minors": [
                    eff("Dưỡng Tam Hồn (Nourish the Three Hun)", "Nourish the Three Hun", "minor", "+10% soul damage."),
                    eff("Hồn Trụ (Soul Pillar)", "Soul Pillar", "minor", "+12% max spirit qi."),
                ],
            },
            {
                "id": "that_phach", "name": "Thất Phách", "gloss": "Seven Corporeal Po",
                "small_name": "Phách Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Thi Cẩu Phách (Guard Po)", [("defense_pct", [], 2.5)]),
                    ("Phục Thỉ Phách (Anchor Po)", [("khi_huyet_pct", [], 2.5)]),
                    ("Thất Phách Hợp Nhất (Seven Po United)", [("soul_res_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Thất Phách Trấn Thân (Seven Po Anchor the Body)", "Seven Po Anchor the Body", "major",
                             "On odd pulses, gain +18% soul resistance and +12% physical defense for 3 s."),
                "minors": [
                    eff("Cố Phách (Firm Po)", "Firm Po", "minor", "+10% defense."),
                    eff("Hộ Phách (Guard Po)", "Guard Po", "minor", "+10% max vitality."),
                ],
            },
            {
                "id": "hon_phach_giao", "name": "Hồn Phách Giao", "gloss": "Hun-Po Resonance",
                "small_name": "Giao Khí", "small": [("soul_res_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Âm Dương Hồn Phách (Balanced Hun-Po)", [("soul_res_pct", [], 2.5)]),
                    ("Hồn Khiên Phách (Hun Guides Po)", [("x_soul", [], 2.5)]),
                    ("Mạch Hồn Phách (Soul-Body Link)", [("khi_huyet_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Hồn Phách Luân Chuyển (Hun-Po Cycle)", "Hun-Po Cycle", "major",
                             "Each hit landed while Hun Ascendant is active adds 1 Resonance stack (cap 5), granting +4% soul resistance and +4% soul damage per stack."),
                "minors": [
                    eff("Khí Hồn Tương Sinh (Spirit-Body Harmony)", "Spirit-Body Harmony", "minor", "+10% soul resistance."),
                    eff("Song Mạch (Twin Channels)", "Twin Channels", "minor", "+8% attack power."),
                ],
            },
            {
                "id": "co_nguyen", "name": "Cố Nguyên", "gloss": "Root Anchoring",
                "small_name": "Nguyên Khí", "small": [("dao_tam", [], 1.5), ("lifespan_pct", [], 1.5)],
                "notables": [
                    ("Thọ Nguyên (Long Root)", [("lifespan_pct", [], 2.5)]),
                    ("Tâm An (Anchored Heart)", [("dao_tam", [], 2.5)]),
                    ("Thủ Nguyên (Hold the Origin)", [("soul_res_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Cố Bản Bồi Nguyên (Anchor Root, Nurture Origin)", "Anchor Root, Nurture Origin", "major",
                             "When taking a soul hit, gain a ward equal to 3% max vitality and +12% soul resistance for 3 s (once per 3 s)."),
                "minors": [
                    eff("Trường Thọ Hồn (Enduring Hun)", "Enduring Hun", "minor", "+10% lifespan."),
                    eff("Hòa Hồn Dưỡng Phách (Calm Hun and Po)", "Calm Hun and Po", "minor", "+10% spirit qi and vitality recovery after battles."),
                ],
            },
            {
                "id": "hop_nhat", "name": "Hợp Nhất", "gloss": "Soul-Body Union",
                "small_name": "Hợp Khí", "small": [("x_soul", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Hồn Phách Hợp (Unified Form)", [("x_soul", [], 2.5)]),
                    ("Chấn Phách (Po Strike)", [("attack_pct", [], 2.5)]),
                    ("Tam Thất Tương Thông (Three-Seven Resonance)", [("soul_res_pct", [], 1.5), ("dao_tam", [], 1.5)]),
                ],
                "major": eff("Tam Hồn Thất Phách Quy Nhất (Three Hun, Seven Po as One)", "Three Hun, Seven Po as One", "major",
                             "When Hun Ascendant activates, fire a free soul pulse (0.5x power) and cleanse 1 ailment."),
                "minors": [
                    eff("Phách Lực (Po Force)", "Po Force", "minor", "+10% attack power."),
                    eff("Diên Niên (Extended Years)", "Extended Years", "minor", "+8% cultivation speed."),
                ],
            },
        ],
        "capstones": [
            cap("tam_hon", "Tam Hồn Bất Tán (Three Hun Never Scatter)", "Three Hun Never Scatter", "keystone",
                "Hun Ascendant triggers every 2nd pulse and grants +30% soul damage and +15% art speed.",
                "Physical defense is reduced by 15%."),
            cap("that_phach", "Thất Phách Bất Hoại (Seven Po Uncorrupted)", "Seven Po Uncorrupted", "keystone",
                "Your physical body shields against 20% of incoming soul damage and grants +25% soul resistance.",
                "Art spirit qi cost increases by 12%."),
            cap("hop_nhat", "Hồn Phách Song Tu (Dual Cultivation of Hun and Po)", "Dual Cultivation of Hun and Po", "keystone",
                "Whenever you gain a Resonance stack, restore 2% max vitality and 2% max spirit qi.",
                "Evade chance is reduced by 10%."),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("kho_vinh", "One Thought Withers, One Thought Blooms"), ("thanh_tinh", "White Lotus Untainted by Mud")),
    (("than_niem", "One Thought Decides Heaven and Earth"), ("bi_minh", "Still Water Knows No Waves")),
    (("tinh_than", "Boundless Astral Sea"), ("quyet_tam", "Burn Flesh to Temper Soul")),
    (("giac_ngo", "One-Morning Awakening"), ("hon_phach", "Seven Po Uncorrupted")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 239. kho_vinh ===
    "Withered-Root Sap Drain": _dao_eff(
        "kho_vinh",
        "Your hits apply 1 Withering stack for 5 s (once per 2 s); when an enemy takes a tick, gain +8% soul damage for 3 s.",
        [
            {"id": "eff:Withered-Root Sap Drain apply", "on": "hit_landed", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "withering", "stacks": 1, "dur": 5}}]},
            {"id": "eff:Withered-Root Sap Drain buff", "on": "tick_dealt",
             "do": [{"mod": {"x_soul": 8, "for": 3}}]},
        ],
    ),
    "Blighted Bark": _dao_eff(
        "kho_vinh",
        "+10% status duration on your ailments.",
        [{"id": "eff:Blighted Bark", "on": "always", "do": [{"mod": {"status_dur": 10}}]}],
    ),
    "Parched Husk": _dao_eff(
        "kho_vinh",
        "+8% soul damage.",
        [{"id": "eff:Parched Husk", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Spring-Breeze Revival": _dao_eff(
        "kho_vinh",
        "Every 3 ticks you deal to enemies restore 2.5% of your max vitality.",
        [
            {"id": "eff:Spring-Breeze Revival cnt", "on": "tick_dealt",
             "do": [{"counter": {"id": "kho_vinh_tick_cnt", "add": 1}}]},
            {"id": "eff:Spring-Breeze Revival heal", "on": "tick_dealt",
             "if": [{"read": "own.counter.kho_vinh_tick_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "kho_vinh_tick_cnt", "set": 0}},
                    {"heal": {"share_max": 0.025}}]},
        ],
        counters=[{"id": "kho_vinh_tick_cnt", "cap": 3}],
    ),
    "Verdant Bud": _dao_eff(
        "kho_vinh",
        "+12% healing power.",
        [{"id": "eff:Verdant Bud", "on": "always", "do": [{"mod": {"healing": 12}}]}],
    ),
    "Root Nourishment": _world_eff(
        "kho_vinh",
        "Increases herb growth rate by 15% in your herb field.",
        "herb_field",
    ),
    "At Wither's End, Bloom": _dao_eff(
        "kho_vinh",
        "Alternates Wither and Bloom every 2 pulses: Wither grants +18% soul damage; Bloom grants +20% healing and restores 3% max vitality on switch.",
        [
            {"id": "eff:At Withers End Bloom pulse", "on": "pulse",
             "do": [{"counter": {"id": "kho_vinh_cycle_cnt", "add": 1}}]},
            {"id": "eff:At Withers End Bloom to_bloom", "on": "pulse",
             "if": [{"read": "own.counter.kho_vinh_cycle_cnt", "op": ">=", "value": 2},
                    {"read": "own.counter.kho_vinh_bloom_phase", "op": "==", "value": 0}],
             "do": [{"counter": {"id": "kho_vinh_cycle_cnt", "set": 0}},
                    {"counter": {"id": "kho_vinh_bloom_phase", "set": 1}},
                    {"heal": {"share_max": 0.03}}]},
            {"id": "eff:At Withers End Bloom to_wither", "on": "pulse",
             "if": [{"read": "own.counter.kho_vinh_cycle_cnt", "op": ">=", "value": 2},
                    {"read": "own.counter.kho_vinh_bloom_phase", "op": "==", "value": 1}],
             "do": [{"counter": {"id": "kho_vinh_cycle_cnt", "set": 0}},
                    {"counter": {"id": "kho_vinh_bloom_phase", "set": 0}},
                    {"heal": {"share_max": 0.03}}]},
            {"id": "eff:At Withers End Bloom wither_mod", "on": "always",
             "if": [{"read": "own.counter.kho_vinh_bloom_phase", "op": "==", "value": 0}],
             "do": [{"mod": {"x_soul": 18}}]},
            {"id": "eff:At Withers End Bloom bloom_mod", "on": "always",
             "if": [{"read": "own.counter.kho_vinh_bloom_phase", "op": "==", "value": 1}],
             "do": [{"mod": {"healing": 20}}]},
        ],
        counters=[{"id": "kho_vinh_cycle_cnt", "cap": 2}, {"id": "kho_vinh_bloom_phase", "cap": 1}],
    ),
    "Seasonal Breath": _dao_eff(
        "kho_vinh",
        "On pulse, restore 1.5% max vitality while below 50% vitality.",
        [{"id": "eff:Seasonal Breath", "on": "pulse",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"heal": {"share_max": 0.015}}]}],
    ),
    "Fade Then Blossom": _dao_eff(
        "kho_vinh",
        "+10% healing received.",
        [{"id": "eff:Fade Then Blossom", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Verdant Spirit-Root": _dao_eff(
        "kho_vinh",
        "When you restore vitality, gain +10% soul resistance and +10% soul damage for 4 s (once per 4 s).",
        [{"id": "eff:Verdant Spirit-Root", "on": "heal_restored", "limit": {"cooldown": 4.0},
          "do": [{"mod": {"soul_res": 10, "x_soul": 10, "for": 4}}]}],
    ),
    "Deep Taproot": _dao_eff(
        "kho_vinh",
        "+10% max vitality.",
        [{"id": "eff:Deep Taproot", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Spirit-Herb Affinity": _world_eff(
        "kho_vinh",
        "+10% alchemy success rate.",
        "alchemy",
    ),
    "Vitality-Siphoning Blight": _dao_eff(
        "kho_vinh",
        "Your ticks leech 12% of their damage as vitality and inflict 1 Eroded stack on crits (once per 2 s).",
        [
            {"id": "eff:Vitality-Siphoning Blight leech", "on": "always",
             "do": [{"mod": {"leech_on_ticks": 12}}]},
            {"id": "eff:Vitality-Siphoning Blight crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Leech Sprout": _dao_eff(
        "kho_vinh",
        "Your ticks leech 6% of their damage as vitality.",
        [{"id": "eff:Leech Sprout", "on": "always", "do": [{"mod": {"leech_on_ticks": 6}}]}],
    ),
    "Self-Mending Sap": _dao_eff(
        "kho_vinh",
        "+15% vitality regeneration rate.",
        [{"id": "eff:Self-Mending Sap", "on": "always", "do": [{"mod": {"hregen_inc": 15}}]}],
    ),
    "One Thought Withers, One Thought Blooms": _dao_eff(
        "kho_vinh",
        "Every tick you deal to a withered foe grants +4% soul damage (stacks up to 6 times) and heals you for 1.2% max vitality.",
        [
            {"id": "eff:One Thought Withers stack", "on": "tick_dealt",
             "do": [{"counter": {"id": "kho_vinh_wither_stacks", "add": 1}},
                    {"heal": {"share_max": 0.012}}]},
            {"id": "eff:One Thought Withers scale", "on": "always",
             "scale": {"read": "own.counter.kho_vinh_wither_stacks", "per": 1, "cap": 6},
             "do": [{"mod": {"x_soul": 4}}]},
            {"id": "eff:One Thought Withers penalty", "on": "always",
             "do": [{"mod": {"dmg_more": -12}}]},
        ],
        counters=[{"id": "kho_vinh_wither_stacks", "cap": 6, "growing": True}],
    ),
    "Endless Seasonal Cycle": _dao_eff(
        "kho_vinh",
        "Each time you heal above full vitality, convert overflow into a ward shield and gain +15% soul damage for 4 s.",
        [
            {"id": "eff:Endless Seasonal Cycle overflow", "on": "heal_overflow",
             "do": [{"shield": {"share_max": 0.04}},
                    {"mod": {"x_soul": 15, "for": 4}}]},
            {"id": "eff:Endless Seasonal Cycle penalty", "on": "always",
             "do": [{"mod": {"regen": -15}}]},
        ],
    ),
    "Withered Tree Greets the Sun": _dao_eff(
        "kho_vinh",
        "When falling below 30% vitality once per fight, refuse defeat at 8% vitality, cleanse 2 ailments, and inflict 3 Withering stacks.",
        [
            {"id": "eff:Withered Tree Greets Sun save", "on": "was_hit",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.3}],
             "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"heal_share": 0.08}},
                    {"cleanse": {"count": 2}},
                    {"status": {"target": "foe", "id": "withering", "stacks": 3, "dur": 6}}]},
            {"id": "eff:Withered Tree Greets Sun penalty", "on": "always",
             "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),

    # === 240. than_niem ===
    "Illusion-Piercing Gaze": _dao_eff(
        "than_niem",
        "On fight start, gain +25% accuracy and inflict Exposed for 5 s on the foe.",
        [{"id": "eff:Illusion-Piercing Gaze", "on": "fight_start",
          "do": [{"mod": {"acc": 25, "for": 5}},
                 {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 5}}]}],
    ),
    "Keen Eye": _dao_eff(
        "than_niem",
        "+14% accuracy.",
        [{"id": "eff:Keen Eye", "on": "always", "do": [{"mod": {"acc": 14}}]}],
    ),
    "Read Intent": _dao_eff(
        "than_niem",
        "When your attack is evaded, gain +18% accuracy for 4 s.",
        [{"id": "eff:Read Intent", "on": "was_evaded",
          "do": [{"mod": {"acc": 18, "for": 4}}]}],
    ),
    "First-Thought Strike": _dao_eff(
        "than_niem",
        "Gain +30% opening haste for the first 4 s of battle and +18% soul damage on your opening hit.",
        [
            {"id": "eff:First-Thought Strike haste", "on": "fight_start",
             "do": [{"mod": {"opening_haste": 30, "for": 4}}]},
            {"id": "eff:First-Thought Strike hit", "on": "fight_start",
             "do": [{"mod": {"x_soul": 18, "for": 1}}]},
        ],
    ),
    "Mental Cadence": _dao_eff(
        "than_niem",
        "+10% art speed.",
        [{"id": "eff:Mental Cadence", "on": "always", "do": [{"mod": {"art_speed": 10}}]}],
    ),
    "Spark of Thought": _dao_eff(
        "than_niem",
        "On fight start, gain +12% critical chance for 5 s.",
        [{"id": "eff:Spark of Thought", "on": "fight_start",
          "do": [{"mod": {"crit": 12, "for": 5}}]}],
    ),
    "Sense-Piercing Lance": _dao_eff(
        "than_niem",
        "Your soul hits gain +20% pierce and inflict 1 Off-Guard stack on critical hits (once per 2 s).",
        [
            {"id": "eff:Sense-Piercing Lance mod", "on": "always",
             "do": [{"mod": {"pierce": 20}}]},
            {"id": "eff:Sense-Piercing Lance crit", "on": "crit", "limit": {"cooldown": 2.0},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 4}}]},
        ],
    ),
    "Hairline Crack": _dao_eff(
        "than_niem",
        "+10% pierce.",
        [{"id": "eff:Hairline Crack", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Razor Intuition": _dao_eff(
        "than_niem",
        "+8% critical chance.",
        [{"id": "eff:Razor Intuition", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Hundred-Thought Volley": _dao_eff(
        "than_niem",
        "Every 3 arts you fire unleash a free soul probe hit (0.45x power) and reduce your next art's cost by 15%.",
        [
            {"id": "eff:Hundred-Thought Volley cnt", "on": "art_fired",
             "do": [{"counter": {"id": "than_niem_art_cnt", "add": 1}}]},
            {"id": "eff:Hundred-Thought Volley proc", "on": "art_fired",
             "if": [{"read": "own.counter.than_niem_art_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "than_niem_art_cnt", "set": 0}},
                    {"free_hit": {"coef": 0.45, "dtype": "soul"}},
                    {"mod": {"next_art_cost": -15}}]},
        ],
        counters=[{"id": "than_niem_art_cnt", "cap": 3}],
    ),
    "Effortless Focus": _dao_eff(
        "than_niem",
        "-10% divine sense cost.",
        [{"id": "eff:Effortless Focus", "on": "always", "do": [{"mod": {"cost_red": 0.10}}]}],
    ),
    "Far-Wandering Sense": _world_eff(
        "than_niem",
        "+12% escape chance and +10% travel speed in the world.",
        "travel",
    ),
    "Thought-Forged Blade": _dao_eff(
        "than_niem",
        "Your soul hits deal +15% more damage against targets with Exposed or Off-Guard.",
        [{"id": "eff:Thought-Forged Blade", "on": "soul_hit",
          "if": [{"read": "foe.status.exposed", "op": ">", "value": 0}],
          "do": [{"mod": {"dmg_more": 15, "for": 1}}]}],
    ),
    "Thought Gleam": _dao_eff(
        "than_niem",
        "+10% soul damage.",
        [{"id": "eff:Thought Gleam", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Silent Observation": _world_eff(
        "than_niem",
        "Increases comprehension by +3 when studying techniques.",
        "technique_learn",
    ),
    "One Thought Decides Heaven and Earth": _dao_eff(
        "than_niem",
        "Your opening art is guaranteed to crit, deals +30% more damage, and pierces 25% of enemy wards.",
        [
            {"id": "eff:One Thought Decides opener", "on": "art_fired",
             "limit": {"per_fight": 1},
             "do": [{"mod": {"sure_crit": 1, "dmg_more": 30, "bypass": 25, "for": 1}}]},
            {"id": "eff:One Thought Decides cnt", "on": "pulse",
             "do": [{"counter": {"id": "than_niem_elapsed_pulses", "add": 1}}]},
            {"id": "eff:One Thought Decides penalty", "on": "always",
             "if": [{"read": "own.counter.than_niem_elapsed_pulses", "op": ">=", "value": 3}],
             "do": [{"mod": {"art_speed": -10}}]},
        ],
        counters=[{"id": "than_niem_elapsed_pulses", "cap": 3}],
    ),
    "Unobstructed Divine Sense": _dao_eff(
        "than_niem",
        "Your soul hits ignore block and deal +18% more damage to enemies with any active ward.",
        [
            {"id": "eff:Unobstructed Divine Sense hit", "on": "soul_hit",
             "do": [{"mod": {"ignore_block": 1, "dmg_more": 18, "for": 1}}]},
            {"id": "eff:Unobstructed Divine Sense penalty", "on": "always",
             "do": [{"mod": {"L1": -10}}]},
        ],
    ),
    "Ten Thousand Thoughts as One": _dao_eff(
        "than_niem",
        "Every 4 arts fired grant +12% art speed and +10% soul damage for the rest of the fight (stacks up to 3 times).",
        [
            {"id": "eff:Ten Thousand Thoughts cnt", "on": "art_fired",
             "do": [{"counter": {"id": "than_niem_omni_cnt", "add": 1}}]},
            {"id": "eff:Ten Thousand Thoughts tier", "on": "art_fired",
             "if": [{"read": "own.counter.than_niem_omni_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "than_niem_omni_cnt", "set": 0}},
                    {"counter": {"id": "than_niem_omni_tier", "add": 1}}]},
            {"id": "eff:Ten Thousand Thoughts scale", "on": "always",
             "scale": {"read": "own.counter.than_niem_omni_tier", "per": 1, "cap": 3},
             "do": [{"mod": {"art_speed": 12, "x_soul": 10}}]},
            {"id": "eff:Ten Thousand Thoughts penalty", "on": "always",
             "do": [{"mod": {"basic_coef": -20}}]},
        ],
        counters=[{"id": "than_niem_omni_cnt", "cap": 4}, {"id": "than_niem_omni_tier", "cap": 3}],
    ),

    # === 241. tinh_than ===
    "Astral-Sea Tide": _dao_eff(
        "tinh_than",
        "On every pulse, restore 2.5% of max spirit qi; while above 70% spirit qi, gain +14% soul damage.",
        [
            {"id": "eff:Astral-Sea Tide pulse", "on": "pulse",
             "do": [{"gain_qi": {"share_max": 0.025}}]},
            {"id": "eff:Astral-Sea Tide mod", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.7}],
             "do": [{"mod": {"x_soul": 14}}]},
        ],
    ),
    "Starlight Stream": _dao_eff(
        "tinh_than",
        "+15% spirit qi regeneration rate.",
        [{"id": "eff:Starlight Stream", "on": "always", "do": [{"mod": {"regen": 15}}]}],
    ),
    "Gathered Starlight": _dao_eff(
        "tinh_than",
        "+12% max spirit qi.",
        [{"id": "eff:Gathered Starlight", "on": "always", "do": [{"mod": {"L2": 12}}]}],
    ),
    "Astral Decoy": _dao_eff(
        "tinh_than",
        "On fight start, conjure an astral decoy absorbing 15% of your max vitality; when it breaks, restore 12% max spirit qi.",
        [
            {"id": "eff:Astral Decoy start", "on": "fight_start",
             "do": [{"decoy": {"hp_share": 0.15}}]},
            {"id": "eff:Astral Decoy break", "on": "decoy_struck",
             "limit": {"per_fight": 1},
             "do": [{"gain_qi": {"share_max": 0.12}}]},
        ],
    ),
    "Steadfast Spirit": _dao_eff(
        "tinh_than",
        "+10% soul resistance.",
        [{"id": "eff:Steadfast Spirit", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Starry Screen": _dao_eff(
        "tinh_than",
        "+10% ward efficiency.",
        [{"id": "eff:Starry Screen", "on": "always", "do": [{"mod": {"ward_pct": 10}}]}],
    ),
    "Starlight Soul-Flare": _dao_eff(
        "tinh_than",
        "Critical hits restore 4% max spirit qi and deal +15% soul damage for 3 s (once per 2 s).",
        [{"id": "eff:Starlight Soul-Flare", "on": "crit", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share_max": 0.04}},
                 {"mod": {"x_soul": 15, "for": 3}}]}],
    ),
    "Starlet": _dao_eff(
        "tinh_than",
        "+10% soul damage.",
        [{"id": "eff:Starlet", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Astral Intake": _dao_eff(
        "tinh_than",
        "Restore 2% max spirit qi when you land a critical hit (once per 1.5 s).",
        [{"id": "eff:Astral Intake", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share_max": 0.02}}]}],
    ),
    "Astral Soul-Guard": _dao_eff(
        "tinh_than",
        "When taking a soul hit, gain +18% soul resistance for 4 s and restore 3% max spirit qi (once per 3 s).",
        [{"id": "eff:Astral Soul-Guard", "on": "soul_taken", "limit": {"cooldown": 3.0},
          "do": [{"mod": {"soul_res": 18, "for": 4}},
                 {"gain_qi": {"share_max": 0.03}}]}],
    ),
    "Calm the Soul": _dao_eff(
        "tinh_than",
        "+12% soul resistance.",
        [{"id": "eff:Calm the Soul", "on": "always", "do": [{"mod": {"soul_res": 12}}]}],
    ),
    "Nourish the Spirit": _world_eff(
        "tinh_than",
        "+10% spirit qi recovery during seclusion.",
        "seclusion",
    ),
    "Myriad Stars Return": _dao_eff(
        "tinh_than",
        "Spending spirit qi on arts grants 1 Astral stack (cap 5); at 5 stacks, consume them to restore 15% max spirit qi and gain +20% soul damage for 4 s.",
        [
            {"id": "eff:Myriad Stars Return add", "on": "art_fired",
             "do": [{"counter": {"id": "tinh_than_star_cnt", "add": 1}}]},
            {"id": "eff:Myriad Stars Return burst", "on": "art_fired",
             "if": [{"read": "own.counter.tinh_than_star_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "tinh_than_star_cnt", "set": 0}},
                    {"gain_qi": {"share_max": 0.15}},
                    {"mod": {"x_soul": 20, "for": 4}}]},
        ],
        counters=[{"id": "tinh_than_star_cnt", "cap": 5}],
    ),
    "Residual Starlight": _dao_eff(
        "tinh_than",
        "Reduce art spirit qi cost by 8%.",
        [{"id": "eff:Residual Starlight", "on": "always", "do": [{"mod": {"cost_red": 0.08}}]}],
    ),
    "Astral Terrace": _world_eff(
        "tinh_than",
        "+10% cultivation speed during breakthroughs.",
        "breakthrough",
    ),
    "Boundless Astral Sea": _dao_eff(
        "tinh_than",
        "Your spirit qi regeneration cannot be halted and increases by 30%; gain +20% soul damage while above 50% spirit qi.",
        [
            {"id": "eff:Boundless Astral Sea regen", "on": "always",
             "do": [{"mod": {"regen": 30}}]},
            {"id": "eff:Boundless Astral Sea dmg", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"x_soul": 20}}]},
            {"id": "eff:Boundless Astral Sea penalty", "on": "always",
             "do": [{"mod": {"basic_coef": -15}}]},
        ],
    ),
    "Undying Astral Spirit": _dao_eff(
        "tinh_than",
        "When you take lethal damage once per fight, project an astral remnant at 10% vitality and 50% spirit qi, gaining +25% soul resistance for 5 s.",
        [
            {"id": "eff:Undying Astral Spirit save", "on": "was_hit",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.2}],
             "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"heal_share": 0.1}},
                    {"gain_qi": {"share_max": 0.5}},
                    {"mod": {"soul_res": 25, "for": 5}}]},
            {"id": "eff:Undying Astral Spirit penalty", "on": "always",
             "do": [{"mod": {"L1": -12}}]},
        ],
    ),
    "Nine-Heavens Astral Avatar": _dao_eff(
        "tinh_than",
        "Every art fired gains +15% soul damage and grants a ward equal to 4% max spirit qi (once per 2 s).",
        [
            {"id": "eff:Nine-Heavens Astral Avatar art", "on": "art_fired", "limit": {"cooldown": 2.0},
             "do": [{"mod": {"x_soul": 15, "for": 2}},
                    {"shield": {"share_max": 0.04}}]},
            {"id": "eff:Nine-Heavens Astral Avatar penalty", "on": "always",
             "do": [{"mod": {"evade": -10}}]},
        ],
    ),

    # === 242. giac_ngo ===
    "Instant Epiphany": _dao_eff(
        "giac_ngo",
        "Evading, blocking, or landing a crit adds 1 Epiphany stack (cap 5); at 5 stacks, enter Enlightened for 4 s (+25% soul damage and +15% art speed).",
        [
            {"id": "eff:Instant Epiphany evade", "on": "evaded",
             "do": [{"counter": {"id": "giac_ngo_epiphany", "add": 1}}]},
            {"id": "eff:Instant Epiphany block", "on": "blocked",
             "do": [{"counter": {"id": "giac_ngo_epiphany", "add": 1}}]},
            {"id": "eff:Instant Epiphany decay", "on": "pulse",
             "if": [{"read": "own.counter.giac_ngo_enlightened", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "giac_ngo_enlightened", "add": -1}}]},
            {"id": "eff:Instant Epiphany crit", "on": "crit",
             "do": [{"counter": {"id": "giac_ngo_epiphany", "add": 1}}]},
            {"id": "eff:Instant Epiphany proc", "on": "pulse",
             "if": [{"read": "own.counter.giac_ngo_epiphany", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "giac_ngo_epiphany", "set": 0}},
                    {"counter": {"id": "giac_ngo_enlightened", "set": 4}},
                    {"mod": {"x_soul": 25, "art_speed": 15, "for": 4}}]},
        ],
        counters=[{"id": "giac_ngo_epiphany", "cap": 5}, {"id": "giac_ngo_enlightened", "cap": 4}],
    ),
    "Enlightening Flash": _dao_eff(
        "giac_ngo",
        "+8% critical chance.",
        [{"id": "eff:Enlightening Flash", "on": "always", "do": [{"mod": {"crit": 8}}]}],
    ),
    "Opened Eye": _dao_eff(
        "giac_ngo",
        "+18% critical damage.",
        [{"id": "eff:Opened Eye", "on": "always", "do": [{"mod": {"crit_mult": 18}}]}],
    ),
    "Insight Through Evasion": _dao_eff(
        "giac_ngo",
        "When you evade an attack, gain +15% critical chance and +12% art speed for 3 s (once per 1.5 s).",
        [{"id": "eff:Insight Through Evasion", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"mod": {"crit": 15, "art_speed": 12, "for": 3}}]}],
    ),
    "Weightless Step": _dao_eff(
        "giac_ngo",
        "+6% evade.",
        [{"id": "eff:Weightless Step", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Quick Wit": _dao_eff(
        "giac_ngo",
        "+8% art speed.",
        [{"id": "eff:Quick Wit", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Parry Awakening": _dao_eff(
        "giac_ngo",
        "When you block an attack, restore 3% max spirit qi and gain +15% soul damage on your next hit (once per 1.5 s).",
        [{"id": "eff:Parry Awakening", "on": "blocked", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share_max": 0.03}},
                 {"mod": {"x_soul": 15, "for": 1}}]}],
    ),
    "Steady Guard": _dao_eff(
        "giac_ngo",
        "+12% block rating.",
        [{"id": "eff:Steady Guard", "on": "always", "do": [{"mod": {"block": 12}}]}],
    ),
    "Unstartled": _dao_eff(
        "giac_ngo",
        "+10% soul resistance.",
        [{"id": "eff:Unstartled", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Heavenly Flash": _dao_eff(
        "giac_ngo",
        "Every 4th critical hit triggers a guaranteed critical follow-up soul burst (0.5x power).",
        [
            {"id": "eff:Heavenly Flash cnt", "on": "crit",
             "do": [{"counter": {"id": "giac_ngo_crit_cnt", "add": 1}}]},
            {"id": "eff:Heavenly Flash proc", "on": "crit",
             "if": [{"read": "own.counter.giac_ngo_crit_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "giac_ngo_crit_cnt", "set": 0}},
                    {"free_hit": {"coef": 0.5, "dtype": "soul"}}]},
        ],
        counters=[{"id": "giac_ngo_crit_cnt", "cap": 4}],
    ),
    "Lucid Spark": _dao_eff(
        "giac_ngo",
        "+10% soul damage.",
        [{"id": "eff:Lucid Spark", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Flash of Comprehension": _world_eff(
        "giac_ngo",
        "+12% breakthrough insight bonus.",
        "breakthrough",
    ),
    "Grand Awakening Burst": _dao_eff(
        "giac_ngo",
        "When you enter Enlightened or land a critical hit while Enlightened, cleanse 1 ailment and gain +20% critical damage for 3 s (once per 3 s).",
        [{"id": "eff:Grand Awakening Burst", "on": "crit",
          "if": [{"read": "own.counter.giac_ngo_enlightened", "op": ">", "value": 0}],
          "limit": {"cooldown": 3.0},
          "do": [{"cleanse": {"count": 1}},
                 {"mod": {"crit_mult": 20, "for": 3}}]}],
    ),
    "True Intent": _dao_eff(
        "giac_ngo",
        "+15% critical damage.",
        [{"id": "eff:True Intent", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Quiet Contemplation": _world_eff(
        "giac_ngo",
        "Gain +10% mission and sect insight rewards.",
        "missions",
    ),
    "One-Morning Awakening": _dao_eff(
        "giac_ngo",
        "While Enlightened, your hits are guaranteed to crit and deal +25% more soul damage.",
        [
            {"id": "eff:One-Morning Awakening active", "on": "always",
             "if": [{"read": "own.counter.giac_ngo_enlightened", "op": ">", "value": 0}],
             "do": [{"mod": {"sure_crit": 1, "x_soul": 25}}]},
            {"id": "eff:One-Morning Awakening penalty", "on": "always",
             "if": [{"read": "own.counter.giac_ngo_enlightened", "op": "==", "value": 0}],
             "do": [{"mod": {"crit_mult": -25}}]},
        ],
    ),
    "Shatter Illusion, See Truth": _dao_eff(
        "giac_ngo",
        "Evading or blocking immediately resets your art cooldown to the next pulse and grants +20% soul damage for 2 s (once per 3 s).",
        [
            {"id": "eff:Shatter Illusion evade", "on": "evaded", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"snap_cd_to_pulse": 1, "x_soul": 20, "for": 2}}]},
            {"id": "eff:Shatter Illusion block", "on": "blocked", "limit": {"cooldown": 3.0},
             "do": [{"mod": {"snap_cd_to_pulse": 1, "x_soul": 20, "for": 2}}]},
            {"id": "eff:Shatter Illusion penalty", "on": "always",
             "do": [{"mod": {"ward_pct": -15}}]},
        ],
    ),
    "Enlightenment Perfected": _dao_eff(
        "giac_ngo",
        "Epiphany triggers at 3 stacks instead of 5 and lasts 6 s, granting +15% evade and +15% block while active.",
        [
            {"id": "eff:Enlightenment Perfected evade", "on": "evaded",
             "do": [{"counter": {"id": "giac_ngo_perf_cnt", "add": 1}}]},
            {"id": "eff:Enlightenment Perfected block", "on": "blocked",
             "do": [{"counter": {"id": "giac_ngo_perf_cnt", "add": 1}}]},
            {"id": "eff:Enlightenment Perfected crit", "on": "crit",
             "do": [{"counter": {"id": "giac_ngo_perf_cnt", "add": 1}}]},
            {"id": "eff:Enlightenment Perfected trigger", "on": "pulse",
             "if": [{"read": "own.counter.giac_ngo_perf_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "giac_ngo_perf_cnt", "set": 0}},
                    {"mod": {"evade": 15, "block": 15, "for": 6}}]},
            {"id": "eff:Enlightenment Perfected penalty", "on": "always",
             "do": [{"mod": {"L1": -12}}]},
        ],
        counters=[{"id": "giac_ngo_perf_cnt", "cap": 3}],
    ),

    # === 243. thanh_tinh ===
    "Pure-Heart Cleansing": _dao_eff(
        "thanh_tinh",
        "Every 2 pulses, cleanse 1 ailment from yourself; if an ailment is cleansed, restore 2% max vitality.",
        [
            {"id": "eff:Pure-Heart Cleansing cnt", "on": "pulse",
             "do": [{"counter": {"id": "thanh_tinh_cleanse_cnt", "add": 1}}]},
            {"id": "eff:Pure-Heart Cleansing proc", "on": "pulse",
             "if": [{"read": "own.counter.thanh_tinh_cleanse_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "thanh_tinh_cleanse_cnt", "set": 0}},
                    {"cleanse": {"count": 1}}]},
            {"id": "eff:Pure-Heart Cleansing heal", "on": "cleansed",
             "do": [{"heal": {"share_max": 0.02}}]},
        ],
        counters=[{"id": "thanh_tinh_cleanse_cnt", "cap": 2}],
    ),
    "Spotless Robe": _dao_eff(
        "thanh_tinh",
        "+14% status resistance.",
        [{"id": "eff:Spotless Robe", "on": "always", "do": [{"mod": {"status_resist": 14}}]}],
    ),
    "Still the Spirit": _world_eff(
        "thanh_tinh",
        "+15% heart-demon resistance.",
        "tam_ma",
    ),
    "Unshaken Pure Lotus": _dao_eff(
        "thanh_tinh",
        "Gain +25% resistance to charm, fear, and possession; whenever you resist or cleanse an ailment, gain +15% soul resistance for 4 s.",
        [
            {"id": "eff:Unshaken Pure Lotus passive", "on": "always",
             "do": [{"mod": {"status_resist": 25}}]},
            {"id": "eff:Unshaken Pure Lotus cleanse", "on": "cleansed",
             "do": [{"mod": {"soul_res": 15, "for": 4}}]},
        ],
    ),
    "Fearless Calm": _dao_eff(
        "thanh_tinh",
        "+12% timer resistance.",
        [{"id": "eff:Fearless Calm", "on": "always", "do": [{"mod": {"timer_resist": 12}}]}],
    ),
    "Pure Soul": _dao_eff(
        "thanh_tinh",
        "+10% soul resistance.",
        [{"id": "eff:Pure Soul", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Sweet-Dew Purification": _dao_eff(
        "thanh_tinh",
        "When you cleanse an ailment, restore 3% max spirit qi and 3% max vitality (once per 3 s).",
        [{"id": "eff:Sweet-Dew Purification", "on": "cleansed", "limit": {"cooldown": 3.0},
          "do": [{"gain_qi": {"share_max": 0.03}},
                 {"heal": {"share_max": 0.03}}]}],
    ),
    "Lustral Dewdrop": _dao_eff(
        "thanh_tinh",
        "+10% healing power.",
        [{"id": "eff:Lustral Dewdrop", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Wash the Dust": _world_eff(
        "thanh_tinh",
        "Reduce heart demon accumulation by 20% during world events.",
        "events",
    ),
    "Pure-Light Exorcism": _dao_eff(
        "thanh_tinh",
        "Your soul hits deal +16% more damage while you have no active ailments, and strip 1 buff on crit (once per 3 s).",
        [
            {"id": "eff:Pure-Light Exorcism mod", "on": "soul_hit",
             "do": [{"mod": {"dmg_more": 16, "for": 1}}]},
            {"id": "eff:Pure-Light Exorcism strip", "on": "crit", "limit": {"cooldown": 3.0},
             "do": [{"strip": {"target": "foe", "count": 1}}]},
        ],
    ),
    "Reveal Malice": _dao_eff(
        "thanh_tinh",
        "+10% soul damage.",
        [{"id": "eff:Reveal Malice", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Serene Poise": _dao_eff(
        "thanh_tinh",
        "+10% spirit qi regeneration rate.",
        [{"id": "eff:Serene Poise", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Dustless Serenity": _dao_eff(
        "thanh_tinh",
        "On fight start, cleanse 2 ailments and gain +15% soul resistance and +15% status resistance for 6 s.",
        [{"id": "eff:Dustless Serenity", "on": "fight_start",
          "do": [{"cleanse": {"count": 2}},
                 {"mod": {"soul_res": 15, "status_resist": 15, "for": 6}}]}],
    ),
    "Still Meditation": _world_eff(
        "thanh_tinh",
        "+12% pill toxin resistance.",
        "alchemy",
    ),
    "Unclouded Serenity": _world_eff(
        "thanh_tinh",
        "+10% cultivation speed during tribulations.",
        "tribulation",
    ),
    "White Lotus Untainted by Mud": _dao_eff(
        "thanh_tinh",
        "You are immune to charm, fear, and possession, and gain +20% soul damage whenever you have zero ailments.",
        [
            {"id": "eff:White Lotus immune", "on": "always",
             "do": [{"mod": {"status_immune": 1, "x_soul": 20}}]},
            {"id": "eff:White Lotus penalty", "on": "always",
             "do": [{"mod": {"status_dur": -30}}]},
        ],
    ),
    "Immaculate Light Shatters Malice": _dao_eff(
        "thanh_tinh",
        "Every cleanse triggers a pure soul pulse dealing 0.6x soul damage and applying 1 Exposed stack to the enemy.",
        [
            {"id": "eff:Immaculate Light proc", "on": "cleansed",
             "do": [{"free_hit": {"coef": 0.6, "dtype": "soul"}},
                    {"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 4}}]},
            {"id": "eff:Immaculate Light penalty", "on": "always",
             "do": [{"mod": {"crit_mult": -20}}]},
        ],
    ),
    "Eternal Stillness": _dao_eff(
        "thanh_tinh",
        "On every pulse, gain +4% soul resistance and +4% status resistance (stacks up to 5 times) until you take a critical hit.",
        [
            {"id": "eff:Eternal Stillness add", "on": "pulse",
             "do": [{"counter": {"id": "thanh_tinh_still_cnt", "add": 1}}]},
            {"id": "eff:Eternal Stillness reset", "on": "was_hit",
             "filter": {"is_crit": True},
             "do": [{"counter": {"id": "thanh_tinh_still_cnt", "set": 0}}]},
            {"id": "eff:Eternal Stillness scale", "on": "always",
             "scale": {"read": "own.counter.thanh_tinh_still_cnt", "per": 1, "cap": 5},
             "do": [{"mod": {"soul_res": 4, "status_resist": 4}}]},
            {"id": "eff:Eternal Stillness penalty", "on": "always",
             "do": [{"mod": {"art_speed": -10}}]},
        ],
        counters=[{"id": "thanh_tinh_still_cnt", "cap": 5}],
    ),

    # === 244. bi_minh ===
    "Mirror-Heart Reflection": _dao_eff(
        "bi_minh",
        "Each hit you take or evade adds 1 Read stack (cap 6), granting +4% accuracy and +3% evade per stack.",
        [
            {"id": "eff:Mirror-Heart hit", "on": "was_hit",
             "do": [{"counter": {"id": "bi_minh_read_cnt", "add": 1}}]},
            {"id": "eff:Mirror-Heart evade", "on": "evaded",
             "do": [{"counter": {"id": "bi_minh_read_cnt", "add": 1}}]},
            {"id": "eff:Mirror-Heart scale", "on": "always",
             "scale": {"read": "own.counter.bi_minh_read_cnt", "per": 1, "cap": 6},
             "do": [{"mod": {"acc": 4, "evade": 3}}]},
        ],
        counters=[{"id": "bi_minh_read_cnt", "cap": 6}],
    ),
    "Wipe the Mirror": _dao_eff(
        "bi_minh",
        "+12% accuracy.",
        [{"id": "eff:Wipe the Mirror", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Read the Form": _dao_eff(
        "bi_minh",
        "+8% evade against repeated hits.",
        [{"id": "eff:Read the Form", "on": "always", "do": [{"mod": {"evade": 8}}]}],
    ),
    "Mirror Dampening": _dao_eff(
        "bi_minh",
        "Incoming hits lose 10% damage per consecutive hit in a batch and incoming critical damage is dampened by 15%.",
        [{"id": "eff:Mirror Dampening", "on": "always",
          "do": [{"mod": {"batch_decay_share": 10, "dampen_taken": 15}}]}],
    ),
    "Level Mirrorface": _dao_eff(
        "bi_minh",
        "+10% physical resistance.",
        [{"id": "eff:Level Mirrorface", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Check Momentum": _dao_eff(
        "bi_minh",
        "+10% block rating.",
        [{"id": "eff:Check Momentum", "on": "always", "do": [{"mod": {"block": 10}}]}],
    ),
    "Moon-in-Water Reflection": _dao_eff(
        "bi_minh",
        "Reflects the first enemy hit each fight and returns 12% of soul damage taken back to the attacker.",
        [{"id": "eff:Moon-in-Water Reflection", "on": "always",
          "do": [{"mod": {"reflect_first": 1, "soul_reflect": 12}}]}],
    ),
    "Mirror Glint": _dao_eff(
        "bi_minh",
        "+10% soul damage.",
        [{"id": "eff:Mirror Glint", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Spirit Glass": _dao_eff(
        "bi_minh",
        "+10% soul resistance.",
        [{"id": "eff:Spirit Glass", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Mirror-Mind Foresight": _dao_eff(
        "bi_minh",
        "When the enemy fires an art, gain +15% evade and +15% accuracy for 3 s (once per 2 s).",
        [{"id": "eff:Mirror-Mind Foresight", "on": "foe_art_fired", "limit": {"cooldown": 2.0},
          "do": [{"mod": {"evade": 15, "acc": 15, "for": 3}}]}],
    ),
    "Clear Edge": _dao_eff(
        "bi_minh",
        "+10% soul damage against enemies with buffs.",
        [{"id": "eff:Clear Edge", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Swift Study": _world_eff(
        "bi_minh",
        "+12% technique mastery gain rate.",
        "technique_mastery",
    ),
    "Unclouded Mirror": _dao_eff(
        "bi_minh",
        "When you are hit by a critical strike, gain +25% damage dampening and +15% soul resistance for 3 s (once per 3 s).",
        [{"id": "eff:Unclouded Mirror", "on": "was_hit",
          "filter": {"is_crit": True}, "limit": {"cooldown": 3.0},
          "do": [{"mod": {"dampen_taken": 25, "soul_res": 15, "for": 3}}]}],
    ),
    "Poised Mirror": _dao_eff(
        "bi_minh",
        "+8% evade.",
        [{"id": "eff:Poised Mirror", "on": "always", "do": [{"mod": {"evade": 8}}]}],
    ),
    "Self-Reflection": _world_eff(
        "bi_minh",
        "+10% spirit qi recovery during travel.",
        "travel",
    ),
    "Clear Mirror Reveals True Nature": _dao_eff(
        "bi_minh",
        "At 6 Read stacks, your hits ignore evade and gain +22% soul damage.",
        [
            {"id": "eff:Clear Mirror active", "on": "always",
             "if": [{"read": "own.counter.bi_minh_read_cnt", "op": ">=", "value": 6}],
             "do": [{"mod": {"no_evade": 1, "x_soul": 22}}]},
            {"id": "eff:Clear Mirror penalty", "on": "fight_start",
             "do": [{"mod": {"opening_haste": -20, "for": 3}}]},
        ],
    ),
    "Still Water Knows No Waves": _dao_eff(
        "bi_minh",
        "Enemy critical strikes against you cannot exceed 140% critical multiplier and grant you +15% soul resistance for 4 s.",
        [
            {"id": "eff:Still Water cap", "on": "was_hit",
             "filter": {"is_crit": True},
             "do": [{"mod": {"crit_cap_to": 140, "soul_res": 15, "for": 4}}]},
            {"id": "eff:Still Water penalty", "on": "always",
             "do": [{"mod": {"crit": -12}}]},
        ],
    ),
    "Absolute Mirror Reflection": _dao_eff(
        "bi_minh",
        "Whenever you evade or block an enemy art, immediately fire a free soul counter-hit (0.55x power, once per 2 s).",
        [
            {"id": "eff:Absolute Mirror evade", "on": "evaded", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"coef": 0.55, "dtype": "soul"}}]},
            {"id": "eff:Absolute Mirror block", "on": "blocked", "limit": {"cooldown": 2.0},
             "do": [{"free_hit": {"coef": 0.55, "dtype": "soul"}}]},
            {"id": "eff:Absolute Mirror penalty", "on": "always",
             "do": [{"mod": {"L1": -10}}]},
        ],
    ),

    # === 245. quyet_tam ===
    "Burn Blood, Drive Soul": _dao_eff(
        "quyet_tam",
        "When you fire an art above 45% vitality, burn 3% current vitality to deal +22% soul damage on that art.",
        [{"id": "eff:Burn Blood, Drive Soul", "on": "art_fired",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.45}],
          "do": [{"burn_life": {"pct_cur": 3}},
                 {"mod": {"x_soul": 22, "for": 1}}]}],
    ),
    "Reckless Grit": _dao_eff(
        "quyet_tam",
        "+10% soul damage.",
        [{"id": "eff:Reckless Grit", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Full-Blooded": _dao_eff(
        "quyet_tam",
        "+12% max vitality.",
        [{"id": "eff:Full-Blooded", "on": "always", "do": [{"mod": {"L1": 12}}]}],
    ),
    "Iron-Will Breach": _dao_eff(
        "quyet_tam",
        "Your soul hits gain +20% pierce and +15% resistance penetration against blocking foes.",
        [{"id": "eff:Iron-Will Breach", "on": "always",
          "do": [{"mod": {"pierce": 20, "pen": 15}}]}],
    ),
    "Pointed Will": _dao_eff(
        "quyet_tam",
        "+10% pierce.",
        [{"id": "eff:Pointed Will", "on": "always", "do": [{"mod": {"pierce": 10}}]}],
    ),
    "Straight Through": _dao_eff(
        "quyet_tam",
        "+12% resistance penetration.",
        [{"id": "eff:Straight Through", "on": "always", "do": [{"mod": {"pen": 12}}]}],
    ),
    "Last-Stand Soul Burst": _dao_eff(
        "quyet_tam",
        "While below 50% vitality, gain +25% soul damage and +18% critical damage.",
        [{"id": "eff:Last-Stand Soul Burst", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<", "value": 0.5}],
          "do": [{"mod": {"x_soul": 25, "crit_mult": 18}}]}],
    ),
    "Unbending Grit": _dao_eff(
        "quyet_tam",
        "+12% attack power.",
        [{"id": "eff:Unbending Grit", "on": "always", "do": [{"mod": {"dmg_more": 12}}]}],
    ),
    "Fierce Will": _dao_eff(
        "quyet_tam",
        "+15% critical damage.",
        [{"id": "eff:Fierce Will", "on": "always", "do": [{"mod": {"crit_mult": 15}}]}],
    ),
    "Unbroken Battle-Soul": _dao_eff(
        "quyet_tam",
        "You cannot be pushed or interrupted easily (+20% soul resistance), and taking a heavy hit grants +15% soul damage for 3 s.",
        [
            {"id": "eff:Unbroken Battle-Soul res", "on": "always",
             "do": [{"mod": {"soul_res": 20, "unmoved": 1}}]},
            {"id": "eff:Unbroken Battle-Soul hit", "on": "was_hit",
             "do": [{"mod": {"x_soul": 15, "for": 3}}]},
        ],
    ),
    "Steel Intent": _dao_eff(
        "quyet_tam",
        "+10% soul resistance.",
        [{"id": "eff:Steel Intent", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Trial Grit": _world_eff(
        "quyet_tam",
        "+10% mission combat rewards.",
        "missions",
    ),
    "Do-or-Die Soul Strike": _dao_eff(
        "quyet_tam",
        "Every 4th hit burns 2% current vitality to gain +30% soul damage and +20% bypass on that hit.",
        [
            {"id": "eff:Do-or-Die Soul Strike cnt", "on": "hit_landed",
             "do": [{"counter": {"id": "quyet_tam_hit_cnt", "add": 1}}]},
            {"id": "eff:Do-or-Die Soul Strike proc", "on": "hit_landed",
             "if": [{"read": "own.counter.quyet_tam_hit_cnt", "op": ">=", "value": 4}],
             "do": [{"counter": {"id": "quyet_tam_hit_cnt", "set": 0}},
                    {"burn_life": {"pct_cur": 2}},
                    {"mod": {"x_soul": 30, "bypass": 20, "for": 1}}]},
        ],
        counters=[{"id": "quyet_tam_hit_cnt", "cap": 4}],
    ),
    "Swallow the Pain": _dao_eff(
        "quyet_tam",
        "Reduce self-inflicted vitality burn cost by 15%.",
        [{"id": "eff:Swallow the Pain", "on": "always", "do": [{"mod": {"hp_cost_red": 15}}]}],
    ),
    "Ember of Resolve": _world_eff(
        "quyet_tam",
        "+12% tribulation survival resilience.",
        "tribulation",
    ),
    "Burn Flesh to Temper Soul": _dao_eff(
        "quyet_tam",
        "You may cast arts using vitality instead of spirit qi when low on qi, and burning vitality grants +35% soul damage for 3 s.",
        [
            {"id": "eff:Burn Flesh cast", "on": "always",
             "do": [{"mod": {"blood_cast": 1, "heal_taken": -25}}]},
            {"id": "eff:Burn Flesh boost", "on": "art_fired",
             "do": [{"mod": {"x_soul": 35, "for": 3}}]},
        ],
    ),
    "One Resolve Breaks Ten Thousand Laws": _dao_eff(
        "quyet_tam",
        "Your soul hits ignore enemy block and deal +20% more damage when you are below 60% vitality.",
        [
            {"id": "eff:One Resolve hit", "on": "soul_hit",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.6}],
             "do": [{"mod": {"ignore_block": 1, "dmg_more": 20, "for": 1}}]},
            {"id": "eff:One Resolve penalty", "on": "always",
             "do": [{"mod": {"no_evade": 1}}]},
        ],
    ),
    "Resolve Outlasts Death": _dao_eff(
        "quyet_tam",
        "Once per fight when taking lethal damage, survive at 1% vitality and immediately fire a free soul burst (0.8x power) with +30% soul damage.",
        [
            {"id": "eff:Resolve Outlasts Death save", "on": "was_hit",
             "if": [{"read": "own.hp_share", "op": "<", "value": 0.15}],
             "limit": {"per_fight": 1},
             "do": [{"refuse_down": {"heal_share": 0.01}},
                    {"mod": {"x_soul": 30, "for": 2}},
                    {"free_hit": {"coef": 0.8, "dtype": "soul"}}]},
            {"id": "eff:Resolve Outlasts Death penalty", "on": "always",
             "do": [{"mod": {"ward_pct": -25}}]},
        ],
    ),

    # === 246. hon_phach ===
    "Three Hun Converge": _dao_eff(
        "hon_phach",
        "Every 3rd pulse enters Hun Ascendant for 3 s, granting +22% soul damage and restoring 3% max spirit qi.",
        [
            {"id": "eff:Three Hun Converge decay", "on": "pulse",
             "if": [{"read": "own.counter.hon_phach_hun_asc", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "hon_phach_hun_asc", "add": -1}}]},
            {"id": "eff:Three Hun Converge cnt", "on": "pulse",
             "do": [{"counter": {"id": "hon_phach_pulse_cnt", "add": 1}}]},
            {"id": "eff:Three Hun Converge proc", "on": "pulse",
             "if": [{"read": "own.counter.hon_phach_pulse_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "hon_phach_pulse_cnt", "set": 0}},
                    {"counter": {"id": "hon_phach_hun_asc", "set": 3}},
                    {"mod": {"x_soul": 22, "for": 3}},
                    {"gain_qi": {"share_max": 0.03}}]},
        ],
        counters=[{"id": "hon_phach_pulse_cnt", "cap": 3}, {"id": "hon_phach_hun_asc", "cap": 3}],
    ),
    "Nourish the Three Hun": _dao_eff(
        "hon_phach",
        "+10% soul damage.",
        [{"id": "eff:Nourish the Three Hun", "on": "always", "do": [{"mod": {"x_soul": 10}}]}],
    ),
    "Soul Pillar": _dao_eff(
        "hon_phach",
        "+12% max spirit qi.",
        [{"id": "eff:Soul Pillar", "on": "always", "do": [{"mod": {"L2": 12}}]}],
    ),
    "Seven Po Anchor the Body": _dao_eff(
        "hon_phach",
        "On odd pulses, gain +18% soul resistance and +12% physical defense for 3 s.",
        [
            {"id": "eff:Seven Po Anchor cnt", "on": "pulse",
             "do": [{"counter": {"id": "hon_phach_po_cnt", "add": 1}}]},
            {"id": "eff:Seven Po Anchor proc", "on": "pulse",
             "if": [{"read": "own.counter.hon_phach_po_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "hon_phach_po_cnt", "set": 0}},
                    {"mod": {"soul_res": 18, "L3": 12, "for": 3}}]},
        ],
        counters=[{"id": "hon_phach_po_cnt", "cap": 2}],
    ),
    "Firm Po": _dao_eff(
        "hon_phach",
        "+10% defense.",
        [{"id": "eff:Firm Po", "on": "always", "do": [{"mod": {"L3": 10}}]}],
    ),
    "Guard Po": _dao_eff(
        "hon_phach",
        "+10% max vitality.",
        [{"id": "eff:Guard Po", "on": "always", "do": [{"mod": {"L1": 10}}]}],
    ),
    "Hun-Po Cycle": _dao_eff(
        "hon_phach",
        "Each hit landed while Hun Ascendant is active adds 1 Resonance stack (cap 5), granting +4% soul resistance and +4% soul damage per stack.",
        [
            {"id": "eff:Hun-Po Cycle add", "on": "hit_landed",
             "if": [{"read": "own.counter.hon_phach_hun_asc", "op": ">", "value": 0}],
             "do": [{"counter": {"id": "hon_phach_res_cnt", "add": 1}}]},
            {"id": "eff:Hun-Po Cycle scale", "on": "always",
             "scale": {"read": "own.counter.hon_phach_res_cnt", "per": 1, "cap": 5},
             "do": [{"mod": {"soul_res": 4, "x_soul": 4}}]},
        ],
        counters=[{"id": "hon_phach_res_cnt", "cap": 5}],
    ),
    "Spirit-Body Harmony": _dao_eff(
        "hon_phach",
        "+10% soul resistance.",
        [{"id": "eff:Spirit-Body Harmony", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Twin Channels": _dao_eff(
        "hon_phach",
        "+8% attack power.",
        [{"id": "eff:Twin Channels", "on": "always", "do": [{"mod": {"dmg_more": 8}}]}],
    ),
    "Anchor Root, Nurture Origin": _dao_eff(
        "hon_phach",
        "When taking a soul hit, gain a ward equal to 3% max vitality and +12% soul resistance for 3 s (once per 3 s).",
        [{"id": "eff:Anchor Root, Nurture Origin", "on": "soul_taken", "limit": {"cooldown": 3.0},
          "do": [{"shield": {"share_max": 0.03}},
                 {"mod": {"soul_res": 12, "for": 3}}]}],
    ),
    "Enduring Hun": _world_eff(
        "hon_phach",
        "+10% lifespan.",
        "lifespan",
    ),
    "Calm Hun and Po": _world_eff(
        "hon_phach",
        "+10% spirit qi and vitality recovery after battles.",
        "post_fight",
    ),
    "Three Hun, Seven Po as One": _dao_eff(
        "hon_phach",
        "When Hun Ascendant activates, fire a free soul pulse (0.5x power) and cleanse 1 ailment.",
        [{"id": "eff:Three Hun Seven Po as One", "on": "pulse",
          "if": [{"read": "own.counter.hon_phach_hun_asc", "op": ">", "value": 0}],
          "limit": {"cooldown": 3.0},
          "do": [{"free_hit": {"coef": 0.5, "dtype": "soul"}},
                 {"cleanse": {"count": 1}}]}],
    ),
    "Po Force": _dao_eff(
        "hon_phach",
        "+10% attack power.",
        [{"id": "eff:Po Force", "on": "always", "do": [{"mod": {"dmg_more": 10}}]}],
    ),
    "Extended Years": _world_eff(
        "hon_phach",
        "+8% cultivation speed.",
        "cultivation",
    ),
    "Three Hun Never Scatter": _dao_eff(
        "hon_phach",
        "Hun Ascendant triggers every 2nd pulse and grants +30% soul damage and +15% art speed.",
        [
            {"id": "eff:Three Hun Never Scatter cnt", "on": "pulse",
             "do": [{"counter": {"id": "hon_phach_scatter_cnt", "add": 1}}]},
            {"id": "eff:Three Hun Never Scatter proc", "on": "pulse",
             "if": [{"read": "own.counter.hon_phach_scatter_cnt", "op": ">=", "value": 2}],
             "do": [{"counter": {"id": "hon_phach_scatter_cnt", "set": 0}},
                    {"mod": {"x_soul": 30, "art_speed": 15, "for": 3}}]},
            {"id": "eff:Three Hun Never Scatter penalty", "on": "always",
             "do": [{"mod": {"L3": -15}}]},
        ],
        counters=[{"id": "hon_phach_scatter_cnt", "cap": 2}],
    ),
    "Seven Po Uncorrupted": _dao_eff(
        "hon_phach",
        "Your physical body shields against 20% of incoming soul damage and grants +25% soul resistance.",
        [{"id": "eff:Seven Po Uncorrupted", "on": "always",
          "do": [{"mod": {"body_stops_soul": 20, "soul_res": 25, "cost_red": -0.12}}]}],
    ),
    "Dual Cultivation of Hun and Po": _dao_eff(
        "hon_phach",
        "Whenever you gain a Resonance stack, restore 2% max vitality and 2% max spirit qi.",
        [
            {"id": "eff:Dual Cultivation heal", "on": "hit_landed",
             "if": [{"read": "own.counter.hon_phach_hun_asc", "op": ">", "value": 0}],
             "limit": {"cooldown": 1.5},
             "do": [{"heal": {"share_max": 0.02}},
                    {"gain_qi": {"share_max": 0.02}}]},
            {"id": "eff:Dual Cultivation penalty", "on": "always",
             "do": [{"mod": {"evade": -10}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization (VI & EN)
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "kho_vinh": {
        "name": "Khô Vinh Đạo",
        "title": "Khô Vinh Luân Chuyển",
        "gloss": "Đạo của Khô Vinh",
        "summary": "Luân chuyển giữa Khô rút cạn sinh cơ địch theo nhịp và Vinh hồi phục sinh mệnh bản thân.",
    },
    "than_niem": {
        "name": "Thần Niệm Đạo",
        "title": "Thần Niệm Vô Tướng",
        "gloss": "Đạo của Thần Niệm",
        "summary": "Thần thức sắc bén như điện chớp, xuyên phá ẩn thân và tăng tốc đòn thần hồn mở màn.",
    },
    "tinh_than": {
        "name": "Tinh Thần Đạo",
        "title": "Tinh Thần Bất Diệt",
        "gloss": "Đạo của Tinh Thần",
        "summary": "Phóng chiếu tinh thần chịu đựng công kích thần hồn và hồi phục linh lực bền bỉ.",
    },
    "giac_ngo": {
        "name": "Giác Ngộ Đạo",
        "title": "Đốn Ngộ Huyền Cơ",
        "gloss": "Đạo của Đốn Ngộ",
        "summary": "Tích lũy cơ duyên ngộ đạo qua né tránh, bạo kích và đỡ gạt để bùng nổ trạng thái đốn ngộ.",
    },
    "thanh_tinh": {
        "name": "Thanh Tịnh Đạo",
        "title": "Thanh Tịnh Bất Nhiễm",
        "gloss": "Đạo của Thanh Tịnh",
        "summary": "Thanh tẩy mê hoặc, sợ hãi và tà niệm, giữ tâm thần thanh sáng trước tâm ma và nguyền rủa.",
    },
    "bi_minh": {
        "name": "Minh Tâm Đạo",
        "title": "Minh Tâm Chiếu Ảnh",
        "gloss": "Đạo của Minh Tâm",
        "summary": "Tâm như mặt kính lặng, đọc thấu đòn đánh lặp lại của địch để tăng chính xác và triệt tiêu lực bạo kích.",
    },
    "quyet_tam": {
        "name": "Quyết Tâm Đạo",
        "title": "Thiết Chí Phần Hồn",
        "gloss": "Đạo của Quyết Tâm",
        "summary": "Chủ động thiêu đốt khí huyết dư thừa vào thời khắc then chốt để tung đòn thần hồn bất khả đỡ gạt.",
    },
    "hon_phach": {
        "name": "Hồn Phách Đạo",
        "title": "Tam Hồn Thất Phách",
        "gloss": "Đạo của Hồn Phách",
        "summary": "Nhịp luân chuyển giữa Tam Hồn và Thất Phách, vừa củng cố kháng thần hồn vừa khuếch đại đòn đánh hồn phách.",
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
    # 239. kho_vinh
    "Withered-Root Sap Drain": {"name": "Khô Mộc Hút Sinh", "summary": "Đòn đánh gây 1 tầng Héo Úa trong 5 giây (tối đa mỗi 2 giây); khi địch chịu sát thương theo nhịp, tăng 8% sát thương thần hồn trong 3 giây."},
    "Blighted Bark": {"name": "Héo Tàn", "summary": "Tăng 10% thời gian duy trì bất lợi gây lên địch."},
    "Parched Husk": {"name": "Vỏ Khô", "summary": "Tăng 8% sát thương thần hồn."},
    "Spring-Breeze Revival": {"name": "Xuân Phong Hồi Vinh", "summary": "Mỗi 3 lần gây sát thương theo nhịp lên địch sẽ hồi phục 2,5% khí huyết tối đa."},
    "Verdant Bud": {"name": "Nụ Xanh", "summary": "Tăng 12% hiệu lực hồi phục."},
    "Root Nourishment": {"name": "Dưỡng Căn", "summary": "Tăng 15% tốc độ sinh trưởng linh thảo trong vườn dược."},
    "At Wither's End, Bloom": {"name": "Khô Tận Vinh Lai", "summary": "Luân phiên thế Khô và Vinh mỗi 2 nhịp: thế Khô tăng 18% sát thương thần hồn; thế Vinh tăng 20% hồi phục và hồi 3% khí huyết tối đa khi chuyển thế."},
    "Seasonal Breath": {"name": "Hơi Thở Mùa", "summary": "Mỗi nhịp hồi 1,5% khí huyết tối đa khi khí huyết dưới 50%."},
    "Fade Then Blossom": {"name": "Tàn Rồi Nở", "summary": "Tăng 10% lượng hồi phục nhận vào."},
    "Verdant Spirit-Root": {"name": "Thanh Mộc Dưỡng Hồn", "summary": "Khi hồi phục khí huyết, tăng 10% kháng thần hồn và 10% sát thương thần hồn trong 4 giây (tối đa mỗi 4 giây)."},
    "Deep Taproot": {"name": "Rễ Sâu", "summary": "Tăng 10% khí huyết tối đa."},
    "Spirit-Herb Affinity": {"name": "Linh Dược Thụ", "summary": "Tăng 10% tỷ lệ luyện đan thành công."},
    "Vitality-Siphoning Blight": {"name": "Vĩnh Dạ Thực Sinh", "summary": "Sát thương theo nhịp hút 12% thành khí huyết và gây 1 tầng Ăn Mòn khi bạo kích (tối đa mỗi 2 giây)."},
    "Leech Sprout": {"name": "Mầm Ký Sinh", "summary": "Sát thương theo nhịp hút 6% thành khí huyết."},
    "Self-Mending Sap": {"name": "Sinh Khí Tự Hồi", "summary": "Tăng 15% tốc độ hồi phục khí huyết."},
    "One Thought Withers, One Thought Blooms": {"name": "Nhất Niệm Khô Vinh", "summary": "Mỗi nhịp sát thương gây lên địch héo úa tăng 4% sát thương thần hồn (tối đa 6 tầng) và hồi 1,2% khí huyết tối đa."},
    "Endless Seasonal Cycle": {"name": "Tứ Quý Trường Xuân", "summary": "Khi hồi phục vượt quá khí huyết tối đa, phần dư hóa thành hộ thuẫn và tăng 15% sát thương thần hồn trong 4 giây."},
    "Withered Tree Greets the Sun": {"name": "Khô Mộc Phùng Dương", "summary": "Khi xuống dưới 30% khí huyết (một lần mỗi trận), giữ lại 8% khí huyết, thanh tẩy 2 bất lợi và gây 3 tầng Héo Úa."},

    # 240. than_niem
    "Illusion-Piercing Gaze": {"name": "Phá Huyễn Chân Nhãn", "summary": "Khi vào trận, tăng 25% độ chính xác và gây trạng thái Lộ Sơ Hở trong 5 giây."},
    "Keen Eye": {"name": "Nhãn Lực", "summary": "Tăng 14% độ chính xác."},
    "Read Intent": {"name": "Đọc Ý", "summary": "Khi đòn đánh bị né tránh, tăng 18% độ chính xác trong 4 giây."},
    "First-Thought Strike": {"name": "Nhất Niệm Tiên Phát", "summary": "Tăng 30% tốc độ khởi đầu trong 4 giây đầu trận và tăng 18% sát thương thần hồn cho đòn mở màn."},
    "Mental Cadence": {"name": "Niệm Tốc", "summary": "Tăng 10% tốc độ thi triển."},
    "Spark of Thought": {"name": "Khởi Niệm", "summary": "Khi vào trận, tăng 12% tỷ lệ bạo kích trong 5 giây."},
    "Sense-Piercing Lance": {"name": "Thần Thức Xuyên Giáp", "summary": "Đòn thần hồn tăng 20% xuyên thủng và gây 1 tầng Mất Thế khi bạo kích (tối đa mỗi 2 giây)."},
    "Hairline Crack": {"name": "Khe Niệm", "summary": "Tăng 10% xuyên thủng."},
    "Razor Intuition": {"name": "Trực Giác Bén", "summary": "Tăng 8% tỷ lệ bạo kích."},
    "Hundred-Thought Volley": {"name": "Bách Niệm Tề Phát", "summary": "Mỗi 3 lần thi triển pháp quyết sẽ tung thêm một đòn thần thức phụ và giảm 15% tiêu hao cho pháp quyết kế tiếp."},
    "Effortless Focus": {"name": "Nhẹ Thức", "summary": "Giảm 10% tiêu hao thần thức."},
    "Far-Wandering Sense": {"name": "Thần Du Vạn Lý", "summary": "Tăng 12% tỷ lệ thoát thân và 10% tốc độ du hành."},
    "Thought-Forged Blade": {"name": "Thần Niệm Hóa Kiếm", "summary": "Đòn thần hồn gây thêm 15% sát thương lên mục tiêu đang Lộ Sơ Hở."},
    "Thought Gleam": {"name": "Ánh Niệm", "summary": "Tăng 10% sát thương thần hồn."},
    "Silent Observation": {"name": "Tĩnh Quán", "summary": "Tăng 3 điểm ngộ tính khi tham ngộ công pháp."},
    "One Thought Decides Heaven and Earth": {"name": "Nhất Niệm Định Càn Khôn", "summary": "Pháp quyết mở màn chắc chắn bạo kích, gây thêm 30% sát thương và bỏ qua 25% hộ thuẫn địch."},
    "Unobstructed Divine Sense": {"name": "Thần Thức Vô Ngại", "summary": "Đòn thần hồn bỏ qua đỡ gạt và gây thêm 18% sát thương."},
    "Ten Thousand Thoughts as One": {"name": "Vạn Niệm Quy Nhất", "summary": "Mỗi 4 pháp quyết thi triển tăng 12% tốc độ thi triển và 10% sát thương thần hồn đến hết trận (tối đa 3 tầng)."},

    # 241. tinh_than
    "Astral-Sea Tide": {"name": "Tinh Hải Hồi Triều", "summary": "Mỗi nhịp hồi 2,5% linh lực tối đa; khi linh lực trên 70%, tăng 14% sát thương thần hồn."},
    "Starlight Stream": {"name": "Dòng Sao", "summary": "Tăng 15% tốc độ hồi phục linh lực."},
    "Gathered Starlight": {"name": "Tụ Tinh", "summary": "Tăng 12% linh lực tối đa."},
    "Astral Decoy": {"name": "Tinh Thần Phân Ảnh", "summary": "Khi vào trận, tạo phân thân tinh thần chịu thay 15% khí huyết tối đa; khi phân thân vỡ, hồi 12% linh lực tối đa."},
    "Steadfast Spirit": {"name": "Hồn Kiên", "summary": "Tăng 10% kháng thần hồn."},
    "Starry Screen": {"name": "Màn Sao", "summary": "Tăng 10% hiệu quả hộ tráo."},
    "Starlight Soul-Flare": {"name": "Tinh Huy Chiếu Hồn", "summary": "Đòn bạo kích hồi 4% linh lực tối đa và tăng 15% sát thương thần hồn trong 3 giây (tối đa mỗi 2 giây)."},
    "Starlet": {"name": "Tia Sao", "summary": "Tăng 10% sát thương thần hồn."},
    "Astral Intake": {"name": "Tinh Nạp", "summary": "Hồi 2% linh lực tối đa khi đánh bạo kích (tối đa mỗi 1,5 giây)."},
    "Astral Soul-Guard": {"name": "Tinh Thần Thủ Hộ", "summary": "Khi chịu đòn thần hồn, tăng 18% kháng thần hồn trong 4 giây và hồi 3% linh lực tối đa (tối đa mỗi 3 giây)."},
    "Calm the Soul": {"name": "Trấn Hồn", "summary": "Tăng 12% kháng thần hồn."},
    "Nourish the Spirit": {"name": "Dưỡng Tinh", "summary": "Tăng 10% hồi phục linh lực khi bế quan."},
    "Myriad Stars Return": {"name": "Vạn Tinh Quy Nguyên", "summary": "Thi triển pháp quyết tích 1 tầng Tinh Tú (tối đa 5); đủ 5 tầng sẽ tiêu hao để hồi 15% linh lực tối đa và tăng 20% sát thương thần hồn trong 4 giây."},
    "Residual Starlight": {"name": "Tàn Tinh", "summary": "Giảm 8% tiêu hao linh lực của pháp quyết."},
    "Astral Terrace": {"name": "Tinh Đài", "summary": "Tăng 10% tốc độ tu luyện khi đột phá."},
    "Boundless Astral Sea": {"name": "Tinh Hải Vô Tận", "summary": "Tăng 30% hồi phục linh lực và tăng 20% sát thương thần hồn khi linh lực trên 50%."},
    "Undying Astral Spirit": {"name": "Tinh Thần Bất Diệt", "summary": "Khi chịu sát thương chí tử (một lần mỗi trận), giữ lại 10% khí huyết và hồi 50% linh lực tối đa, tăng 25% kháng thần hồn trong 5 giây."},
    "Nine-Heavens Astral Avatar": {"name": "Cửu Thiên Tinh Tướng", "summary": "Mỗi pháp quyết thi triển tăng 15% sát thương thần hồn và tạo hộ thuẫn bằng 4% linh lực tối đa (tối đa mỗi 2 giây)."},

    # 242. giac_ngo
    "Instant Epiphany": {"name": "Tức Khắc Đốn Ngộ", "summary": "Né tránh, đỡ gạt hoặc bạo kích tích 1 tầng Ngộ Đạo (tối đa 5); đủ 5 tầng sẽ vào trạng thái Đốn Ngộ trong 4 giây (+25% sát thương thần hồn và +15% tốc độ thi triển)."},
    "Enlightening Flash": {"name": "Tia Sáng", "summary": "Tăng 8% tỷ lệ bạo kích."},
    "Opened Eye": {"name": "Mở Mắt", "summary": "Tăng 18% sát thương bạo kích."},
    "Insight Through Evasion": {"name": "Né Đòn Sinh Ngộ", "summary": "Khi né tránh thành công, tăng 15% tỷ lệ bạo kích và 12% tốc độ thi triển trong 3 giây (tối đa mỗi 1,5 giây)."},
    "Weightless Step": {"name": "Thân Nhẹ", "summary": "Tăng 6% né tránh."},
    "Quick Wit": {"name": "Nhanh Trí", "summary": "Tăng 8% tốc độ thi triển."},
    "Parry Awakening": {"name": "Định Tâm Phản Ngộ", "summary": "Khi đỡ gạt thành công, hồi 3% linh lực tối đa và tăng 15% sát thương thần hồn cho đòn kế tiếp (tối đa mỗi 1,5 giây)."},
    "Steady Guard": {"name": "Vững Tay", "summary": "Tăng 12% khả năng đỡ gạt."},
    "Unstartled": {"name": "Bất Kinh", "summary": "Tăng 10% kháng thần hồn."},
    "Heavenly Flash": {"name": "Thiên Cơ Nhất Thiểm", "summary": "Mỗi đòn bạo kích thứ 4 kích hoạt thêm một đòn bùng nổ thần hồn phụ."},
    "Lucid Spark": {"name": "Tâm Linh Tương Thông", "summary": "Tăng 10% sát thương thần hồn."},
    "Flash of Comprehension": {"name": "Đốn Ngộ Tu Hành", "summary": "Tăng 12% lĩnh ngộ khi đột phá cảnh giới."},
    "Grand Awakening Burst": {"name": "Đại Ngộ Bộc Phát", "summary": "Khi đánh bạo kích trong trạng thái Đốn Ngộ, thanh tẩy 1 bất lợi và tăng 20% sát thương bạo kích trong 3 giây (tối đa mỗi 3 giây)."},
    "True Intent": {"name": "Chân Ý", "summary": "Tăng 15% sát thương bạo kích."},
    "Quiet Contemplation": {"name": "Tĩnh Tư", "summary": "Tăng 10% phần thưởng tâm đắc từ nhiệm vụ và tông môn."},
    "One-Morning Awakening": {"name": "Nhất Triêu Đốn Ngộ", "summary": "Trong trạng thái Đốn Ngộ, đòn đánh chắc chắn bạo kích và tăng 25% sát thương thần hồn."},
    "Shatter Illusion, See Truth": {"name": "Phá Vọng Kiến Chân", "summary": "Né tránh hoặc đỡ gạt lập tức kéo thời gian hồi pháp quyết về nhịp kế tiếp và tăng 20% sát thương thần hồn trong 2 giây (tối đa mỗi 3 giây)."},
    "Enlightenment Perfected": {"name": "Đốn Ngộ Thành Đạo", "summary": "Đốn Ngộ kích hoạt ở 3 tầng thay vì 5 và kéo dài 6 giây, tăng 15% né tránh và 15% đỡ gạt khi hiệu lực."},

    # 243. thanh_tinh
    "Pure-Heart Cleansing": {"name": "Thanh Tâm Tẩy Trược", "summary": "Mỗi 2 nhịp thanh tẩy 1 bất lợi trên bản thân; khi thanh tẩy thành công, hồi 2% khí huyết tối đa."},
    "Spotless Robe": {"name": "Áo Trắng", "summary": "Tăng 14% kháng trạng thái bất lợi."},
    "Still the Spirit": {"name": "Định Thần", "summary": "Tăng 15% kháng tâm ma."},
    "Unshaken Pure Lotus": {"name": "Bất Động Thanh Liên", "summary": "Tăng 25% kháng mê hoặc, sợ hãi và đoạt xá; mỗi khi thanh tẩy bất lợi, tăng 15% kháng thần hồn trong 4 giây."},
    "Fearless Calm": {"name": "Vô Úy", "summary": "Tăng 12% kháng phong ấn thời gian."},
    "Pure Soul": {"name": "Tịnh Hồn", "summary": "Tăng 10% kháng thần hồn."},
    "Sweet-Dew Purification": {"name": "Cam Lộ Tẩy Trần", "summary": "Khi thanh tẩy bất lợi, hồi 3% linh lực tối đa và 3% khí huyết tối đa (tối đa mỗi 3 giây)."},
    "Lustral Dewdrop": {"name": "Giọt Sương", "summary": "Tăng 10% hiệu lực hồi phục."},
    "Wash the Dust": {"name": "Tẩy Trần", "summary": "Giảm 20% tích tụ tâm ma trong các sự kiện thế giới."},
    "Pure-Light Exorcism": {"name": "Tịnh Quang Trục Ám", "summary": "Đòn thần hồn gây thêm 16% sát thương và tước 1 tầng tăng cường của địch khi bạo kích (tối đa mỗi 3 giây)."},
    "Reveal Malice": {"name": "Chiếu Tà", "summary": "Tăng 10% sát thương thần hồn."},
    "Serene Poise": {"name": "Định Tĩnh", "summary": "Tăng 10% tốc độ hồi phục linh lực."},
    "Dustless Serenity": {"name": "Tâm Tịnh Vô Trần", "summary": "Khi vào trận, thanh tẩy 2 bất lợi và tăng 15% kháng thần hồn, 15% kháng trạng thái trong 6 giây."},
    "Still Meditation": {"name": "Tịnh Tọa", "summary": "Tăng 12% kháng đan độc."},
    "Unclouded Serenity": {"name": "An Tâm", "summary": "Tăng 10% tốc độ tu luyện khi vượt kiếp."},
    "White Lotus Untainted by Mud": {"name": "Bạch Liên Bất Nhiễm", "summary": "Miễn nhiễm khống chế tâm trí và tăng 20% sát thương thần hồn."},
    "Immaculate Light Shatters Malice": {"name": "Thanh Tịnh Phá Tà", "summary": "Mỗi lần thanh tẩy kích hoạt một luồng tịnh quang gây sát thương thần hồn và khiến địch Lộ Sơ Hở."},
    "Eternal Stillness": {"name": "Thường Lạc Ngã Tịnh", "summary": "Mỗi nhịp tăng 4% kháng thần hồn và 4% kháng trạng thái (tối đa 5 tầng) cho đến khi chịu đòn bạo kích."},

    # 244. bi_minh
    "Mirror-Heart Reflection": {"name": "Tâm Kính Chiếu Hình", "summary": "Mỗi lần chịu đòn hoặc né tránh tích 1 tầng Soi Chiếu (tối đa 6), tăng 4% độ chính xác và 3% né tránh mỗi tầng."},
    "Wipe the Mirror": {"name": "Lau Bụi Kính", "summary": "Tăng 12% độ chính xác."},
    "Read the Form": {"name": "Đọc Chiêu", "summary": "Tăng 8% né tránh trước các đòn liên tiếp."},
    "Mirror Dampening": {"name": "Minh Kính Tiêu Lực", "summary": "Các đòn liên tiếp đánh trúng bạn bị giảm 10% sát thương mỗi đòn và giảm 15% sát thương gánh chịu."},
    "Level Mirrorface": {"name": "Gương Phẳng", "summary": "Tăng 10% kháng vật lý."},
    "Check Momentum": {"name": "Hãm Thế", "summary": "Tăng 10% khả năng đỡ gạt."},
    "Moon-in-Water Reflection": {"name": "Kính Hoa Thủy Nguyệt", "summary": "Phản lại đòn đầu tiên của địch mỗi trận và phản hồi 12% sát thương thần hồn nhận vào."},
    "Mirror Glint": {"name": "Ánh Kính", "summary": "Tăng 10% sát thương thần hồn."},
    "Spirit Glass": {"name": "Linh Kính", "summary": "Tăng 10% kháng thần hồn."},
    "Mirror-Mind Foresight": {"name": "Minh Tâm Đọc Chiêu", "summary": "Khi địch thi triển pháp quyết, tăng 15% né tránh và 15% độ chính xác trong 3 giây (tối đa mỗi 2 giây)."},
    "Clear Edge": {"name": "Sắc Bén", "summary": "Tăng 10% sát thương thần hồn."},
    "Swift Study": {"name": "Học Nhanh", "summary": "Tăng 12% tốc độ thuần thục công pháp."},
    "Unclouded Mirror": {"name": "Tâm Kính Bất Loạn", "summary": "Khi chịu đòn bạo kích, giảm 25% sát thương gánh chịu và tăng 15% kháng thần hồn trong 3 giây (tối đa mỗi 3 giây)."},
    "Poised Mirror": {"name": "Vững Như Kính", "summary": "Tăng 8% né tránh."},
    "Self-Reflection": {"name": "Tự Tỉnh", "summary": "Tăng 10% hồi phục linh lực khi du hành."},
    "Clear Mirror Reveals True Nature": {"name": "Minh Tâm Kiến Tánh", "summary": "Khi đạt 6 tầng Soi Chiếu, đòn đánh không thể bị né tránh và tăng 22% sát thương thần hồn."},
    "Still Water Knows No Waves": {"name": "Thủy Kính Vô Ba", "summary": "Đòn bạo kích của địch đánh trúng bạn bị giới hạn ở mức 140% và tăng 15% kháng thần hồn cho bạn trong 4 giây."},
    "Absolute Mirror Reflection": {"name": "Tâm Kính Phản Chiếu", "summary": "Mỗi khi né tránh hoặc đỡ gạt thành công, phóng ngay một đòn thần hồn phản kích (tối đa mỗi 2 giây)."},

    # 245. quyet_tam
    "Burn Blood, Drive Soul": {"name": "Phần Huyết Thúc Hồn", "summary": "Khi thi triển pháp quyết lúc khí huyết trên 45%, tiêu hao 3% khí huyết hiện tại để tăng 22% sát thương thần hồn cho pháp quyết đó."},
    "Reckless Grit": {"name": "Liều Mình", "summary": "Tăng 10% sát thương thần hồn."},
    "Full-Blooded": {"name": "Khí Huyết Dồi Dào", "summary": "Tăng 12% khí huyết tối đa."},
    "Iron-Will Breach": {"name": "Thiết Chí Phá Giáp", "summary": "Đòn thần hồn tăng 20% xuyên thủng và 15% xuyên kháng."},
    "Pointed Will": {"name": "Mũi Nhọn Ý Chí", "summary": "Tăng 10% xuyên thủng."},
    "Straight Through": {"name": "Đâm Thẳng", "summary": "Tăng 12% xuyên kháng."},
    "Last-Stand Soul Burst": {"name": "Tuyệt Cảnh Phản Kích", "summary": "Khi khí huyết dưới 50%, tăng 25% sát thương thần hồn và 18% sát thương bạo kích."},
    "Unbending Grit": {"name": "Hận Chí", "summary": "Tăng 12% sức mạnh công kích."},
    "Fierce Will": {"name": "Bạo Chí", "summary": "Tăng 15% sát thương bạo kích."},
    "Unbroken Battle-Soul": {"name": "Bất Khuất Chiến Hồn", "summary": "Tăng 20% kháng thần hồn và giữ vững thế đứng; khi chịu đòn nặng, tăng 15% sát thương thần hồn trong 3 giây."},
    "Steel Intent": {"name": "Ý Chí Thép", "summary": "Tăng 10% kháng thần hồn."},
    "Trial Grit": {"name": "Thắng Cảnh", "summary": "Tăng 10% phần thưởng chiến đấu từ nhiệm vụ."},
    "Do-or-Die Soul Strike": {"name": "Quyết Tử Nhất Kích", "summary": "Mỗi đòn đánh thứ 4 tiêu hao 2% khí huyết hiện tại để tăng 30% sát thương thần hồn và 20% bỏ qua hộ thuẫn."},
    "Swallow the Pain": {"name": "Nén Đau", "summary": "Giảm 15% lượng khí huyết tự tiêu hao."},
    "Ember of Resolve": {"name": "Lửa Quyết Tâm", "summary": "Tăng 12% sức bền khi vượt thiên kiếp."},
    "Burn Flesh to Temper Soul": {"name": "Phần Thân Độ Hồn", "summary": "Có thể dùng khí huyết thay linh lực để thi triển pháp quyết, và mỗi lần thi triển tăng 35% sát thương thần hồn trong 3 giây."},
    "One Resolve Breaks Ten Thousand Laws": {"name": "Nhất Quyết Phá Vạn Pháp", "summary": "Đòn thần hồn bỏ qua đỡ gạt và gây thêm 20% sát thương khi khí huyết dưới 60%."},
    "Resolve Outlasts Death": {"name": "Chí Tồn Bất Diệt", "summary": "Một lần mỗi trận khi chịu sát thương chí tử, trụ lại ở 1% khí huyết và lập tức tung một đòn bùng nổ thần hồn phản kích."},

    # 246. hon_phach
    "Three Hun Converge": {"name": "Tam Hồn Tụ Đỉnh", "summary": "Mỗi 3 nhịp vào trạng thái Tam Hồn Thăng Hoa trong 3 giây, tăng 22% sát thương thần hồn và hồi 3% linh lực tối đa."},
    "Nourish the Three Hun": {"name": "Dưỡng Tam Hồn", "summary": "Tăng 10% sát thương thần hồn."},
    "Soul Pillar": {"name": "Hồn Trụ", "summary": "Tăng 12% linh lực tối đa."},
    "Seven Po Anchor the Body": {"name": "Thất Phách Trấn Thân", "summary": "Mỗi nhịp lẻ tăng 18% kháng thần hồn và 12% phòng ngự vật lý trong 3 giây."},
    "Firm Po": {"name": "Cố Phách", "summary": "Tăng 10% phòng ngự."},
    "Guard Po": {"name": "Hộ Phách", "summary": "Tăng 10% khí huyết tối đa."},
    "Hun-Po Cycle": {"name": "Hồn Phách Luân Chuyển", "summary": "Mỗi đòn trúng khi Tam Hồn Thăng Hoa tích 1 tầng Cộng Hưởng (tối đa 5), tăng 4% kháng thần hồn và 4% sát thương thần hồn mỗi tầng."},
    "Spirit-Body Harmony": {"name": "Khí Hồn Tương Sinh", "summary": "Tăng 10% kháng thần hồn."},
    "Twin Channels": {"name": "Song Mạch", "summary": "Tăng 8% sức mạnh công kích."},
    "Anchor Root, Nurture Origin": {"name": "Cố Bản Bồi Nguyên", "summary": "Khi chịu đòn thần hồn, tạo hộ thuẫn bằng 3% khí huyết tối đa và tăng 12% kháng thần hồn trong 3 giây (tối đa mỗi 3 giây)."},
    "Enduring Hun": {"name": "Trường Thọ Hồn", "summary": "Tăng 10% thọ nguyên."},
    "Calm Hun and Po": {"name": "Hòa Hồn Dưỡng Phách", "summary": "Tăng 10% hồi phục linh lực và khí huyết sau trận đấu."},
    "Three Hun, Seven Po as One": {"name": "Tam Hồn Thất Phách Quy Nhất", "summary": "Khi Tam Hồn Thăng Hoa hiệu lực, phóng một nhịp thần hồn phụ và thanh tẩy 1 bất lợi."},
    "Po Force": {"name": "Phách Lực", "summary": "Tăng 10% sức mạnh công kích."},
    "Extended Years": {"name": "Diên Niên", "summary": "Tăng 8% tốc độ tu luyện."},
    "Three Hun Never Scatter": {"name": "Tam Hồn Bất Tán", "summary": "Tam Hồn Thăng Hoa kích hoạt mỗi 2 nhịp, tăng 30% sát thương thần hồn và 15% tốc độ thi triển."},
    "Seven Po Uncorrupted": {"name": "Thất Phách Bất Hoại", "summary": "Thân thể đỡ thay 20% sát thương thần hồn và tăng 25% kháng thần hồn."},
    "Dual Cultivation of Hun and Po": {"name": "Hồn Phách Song Tu", "summary": "Mỗi khi tích tầng Cộng Hưởng, hồi 2% khí huyết tối đa và 2% linh lực tối đa."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
