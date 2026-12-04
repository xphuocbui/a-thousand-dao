#!/usr/bin/env python3
"""Wave 10b modular Dao Way definitions (8 Open Ways: 2 Arts + 6 Soul, Docs 151-158).

Ways:
  151. khat_seal     — Khắc Ấn Đạo (Way of Engraved Seals) [arts]
  152. ngam_chant    — Ngâm Vịnh Đạo (Way of Sacred Mantras) [arts]
  153. chan_nga      — Chân Ngã Đạo (Way of the True Self) [soul]
  154. vo_nga        — Vô Ngã Đạo (Way of Selflessness) [soul]
  155. tin           — Tín Đạo (Way of Unbroken Conviction) [soul]
  156. nghi          — Nghi Đạo (Way of Creative Doubt) [soul]
  157. bi_ai         — Bi Ai Đạo (Way of Sorrowful Mercy) [soul]
  158. vong_delusion — Vọng Đạo (Way of Waking Dream & Delusion) [soul]
"""
from __future__ import annotations

from typing import Any

from export_dao import cap, eff
from patterns.p_wave10b import SILHOUETTES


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
    # 151. Khắc Ấn Đạo — Way of Engraved Seals (arts)
    # ------------------------------------------------------------------
    {
        "id": "khat_seal",
        "name": "Khắc Ấn Đạo",
        "title": "Linh Ấn Khắc Hồn",
        "gloss": "Way of Engraved Seals",
        "summary": "Carve cumulative rune seals onto foes with every art and strike, then detonate them into binding burst damage.",
        "category": "arts",
        "accent": "#D4AF37",
        "req": {},
        "silhouette": "sil_khat_seal",
        "road_name": "Ngọc Ấn Lộ",
        "road_spec": [("art_speed_pct", [], 2.0)],
        "start_name": "Ngộ Ấn (First Glimpse of Engraved Seals)",
        "theme_stats": [
            "art_speed_pct", "art_cost_pct", "status_duration_pct", "resist_pen_pct",
            "stack_effect_pct", "accuracy_pct", "linh_luc_pct", "talisman_power_pct",
        ],
        "facets": [
            {
                "id": "lac_an", "name": "Lạc Ấn", "gloss": "Engraving Stroke",
                "small_name": "Ấn Khí", "small": [("art_speed_pct", [], 1.5), ("accuracy_pct", [], 1.0)],
                "notables": [
                    ("Khắc Nét (Chisel Stroke)", [("art_speed_pct", [], 2.5)]),
                    ("Định Văn (Steady Glyph)", [("accuracy_pct", [], 2.5)]),
                    ("Bút Khắc (Carving Brush)", [("art_speed_pct", [], 1.5), ("linh_luc_pct", [], 1.5)]),
                ],
                "major": eff("Khắc Phù Tích Ấn (Cumulative Seal Carving)", "Cumulative Seal Carving", "major",
                             "Each art you fire engraves 1 Rune Seal stack (cap 5); at 5 stacks, detonate them for a bonus burst hit (c_trig 0.55) and apply Bound for 2 s."),
                "minors": [
                    eff("Nét Khắc Nhanh (Swift Inscription)", "Swift Inscription", "minor", "+8% art speed."),
                    eff("Ấn Đường Sắc (Sharp Glyph Edge)", "Sharp Glyph Edge", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "toa_an", "name": "Tỏa Ấn", "gloss": "Binding Seal",
                "small_name": "Tỏa Khí", "small": [("status_duration_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Khóa Mạch (Lock the Vein)", [("status_duration_pct", [], 2.5)]),
                    ("Phá Kháng (Break Resistance)", [("resist_pen_pct", [], 2.5)]),
                    ("Ấn Trói (Binding Mark)", [("status_duration_pct", [], 1.5), ("accuracy_pct", [], 1.5)]),
                ],
                "major": eff("Cấm Chế Cổ Ấn (Ancient Binding Seal)", "Ancient Binding Seal", "major",
                             "Whenever you apply Bound or Snared to a foe, also apply Sealed Qi for 2.5 s (once per 4 s)."),
                "minors": [
                    eff("Dây Ấn Trói (Seal Tether)", "Seal Tether", "minor", "Your hits apply 1 Snared stack for 3 s (once per 2 s)."),
                    eff("Giữ Ấn Lâu (Enduring Glyph)", "Enduring Glyph", "minor", "+12% status duration."),
                ],
            },
            {
                "id": "no_an", "name": "Nổ Ấn", "gloss": "Seal Detonation",
                "small_name": "Bạo Ấn", "small": [("stack_effect_pct", [], 1.5), ("resist_pen_pct", [], 1.5)],
                "notables": [
                    ("Khắc Sâu (Deep Etch)", [("stack_effect_pct", [], 2.5)]),
                    ("Xuyên Ấn (Piercing Seal)", [("resist_pen_pct", [], 2.5)]),
                    ("Ấn Vỡ (Shatter Glyph)", [("stack_effect_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Ấn Bạo Phá Trận (Seal Detonation Burst)", "Seal Detonation Burst", "major",
                             "Against foes afflicted with Bound or Sealed Qi, your arts deal +18% more damage and gain +15% resist penetration."),
                "minors": [
                    eff("Dư Chấn Ấn (Aftershock Glyph)", "Aftershock Glyph", "minor", "+10% resist penetration."),
                    eff("Phá Hộ Ấn (Ward-Breaking Seal)", "Ward-Breaking Seal", "minor", "+12% bypass against ward shields."),
                ],
            },
            {
                "id": "hoan_an", "name": "Hoàn Ấn", "gloss": "Seal Circulation",
                "small_name": "Hoàn Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Tiết Khí (Spare the Qi)", [("art_cost_pct", [], 2.5)]),
                    ("Ấn Tàng Khí (Seal Reservoir)", [("linh_luc_pct", [], 2.5)]),
                    ("Lưu Chuyển (Circulating Ink)", [("art_cost_pct", [], 1.5), ("talisman_power_pct", [], 2.0)]),
                ],
                "major": eff("Ấn Hoàn Linh Nguyên (Seal Qi Return)", "Seal Qi Return", "major",
                             "When you apply a status to a foe, restore 2% max linh lực (once per 2 s)."),
                "minors": [
                    eff("Mực Linh Tiết Kiệm (Frugal Spirit Ink)", "Frugal Spirit Ink", "minor", "+6% art cost reduction."),
                    eff("Khắc Bùa Tinh Xảo (Fine Talisman Carving)", "Fine Talisman Carving", "minor", "+12% talisman crafting success."),
                ],
            },
            {
                "id": "van_an", "name": "Vạn Ấn", "gloss": "Myriad Seals",
                "small_name": "Vạn Khí", "small": [("talisman_power_pct", [], 2.0), ("status_duration_pct", [], 1.0)],
                "notables": [
                    ("Bách Ấn Đồ (Hundred-Seal Scroll)", [("talisman_power_pct", [], 3.0)]),
                    ("Ấn Khí Trường Tồn (Lasting Seal Qi)", [("status_duration_pct", [], 2.0), ("linh_luc_pct", [], 1.5)]),
                    ("Tế Khắc (Fine Engraving)", [("art_speed_pct", [], 1.5), ("resist_pen_pct", [], 1.5)]),
                ],
                "major": eff("Liên Hoàn Bách Ấn (Chain of a Hundred Seals)", "Chain of a Hundred Seals", "major",
                             "Your crits engrave 1 extra Rune Seal stack (once per 1.5 s) and apply 1 Eroded stack for 4 s."),
                "minors": [
                    eff("Thần Ấn Tàng Thân (Hidden Seal Ward)", "Hidden Seal Ward", "minor", "+8% ward shield power."),
                    eff("Ấn Ký Cổ (Ancient Inscription)", "Ancient Inscription", "minor", "+10% stack effect."),
                ],
            },
        ],
        "capstones": [
            cap("lac_an", "Ngũ Ấn Quy Nhất (Five Seals Become One)", "Five Seals Become One", "keystone",
                "When Cumulative Seal Carving detonates at 5 stacks, also apply 2 Sundered stacks for 4 s and restore 6% max linh lực.",
                "Art speed cannot exceed +40% from this Way"),
            cap("toa_an", "Thiên Địa Phong Ấn (Heaven-and-Earth Seal)", "Heaven-and-Earth Seal", "keystone",
                "Your Bound applications last +35% longer and reduce foe evasion by 15% while active.",
                "You deal 12% less basic attack damage"),
            cap("no_an", "Vạn Ấn Đồng Bạo (Myriad Seals Detonate Together)", "Myriad Seals Detonate Together", "keystone",
                "Every 3rd art you fire triggers an automatic seal pulse hit (c_trig 0.45) that ignores block.",
                "Art linh lực cost is increased by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 152. Ngâm Vịnh Đạo — Way of Sacred Mantras (arts)
    # ------------------------------------------------------------------
    {
        "id": "ngam_chant",
        "name": "Ngâm Vịnh Đạo",
        "title": "Phạn Âm Tịnh Khí",
        "gloss": "Way of Sacred Mantras",
        "summary": "Rhythmic sacred chanting that lowers art costs, steadies qi circulation, and quiets enemy casting tempo.",
        "category": "arts",
        "accent": "#F3D299",
        "req": {},
        "silhouette": "sil_ngam_chant",
        "road_name": "Phạn Âm Lộ",
        "road_spec": [("art_cost_pct", [], 2.0)],
        "start_name": "Ngộ Vịnh (First Glimpse of Sacred Mantras)",
        "theme_stats": [
            "art_cost_pct", "linh_luc_regen_pct", "linh_luc_pct", "art_speed_pct",
            "status_resist_pct", "soul_res_pct", "tam_ma_resist_pct", "cast_ward_duration_pct",
        ],
        "facets": [
            {
                "id": "thanh_ngam", "name": "Thanh Ngâm", "gloss": "Clear Cadence",
                "small_name": "Ngâm Khí", "small": [("art_cost_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Điều Tức (Steady Breath)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Tĩnh Khẩu (Measured Chant)", [("art_cost_pct", [], 2.5)]),
                    ("Hòa Vận (Harmonic Meter)", [("art_cost_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Liên Thanh Tụng Chú (Continuous Mantra Cadence)", "Continuous Mantra Cadence", "major",
                             "Each art fired adds 1 Cadence stack (cap 5), granting +3% art cost reduction and +4% linh lực regen per stack."),
                "minors": [
                    eff("Nhịp Chú Nhẹ (Light Chant)", "Light Chant", "minor", "+6% art cost reduction."),
                    eff("Hơi Thở Dài (Long Breath)", "Long Breath", "minor", "+8% linh lực regeneration."),
                ],
            },
            {
                "id": "tinh_am", "name": "Tĩnh Âm", "gloss": "Quieting Tone",
                "small_name": "Tĩnh Khí", "small": [("status_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Trầm Âm (Deep Resonance)", [("soul_res_pct", [], 2.5)]),
                    ("Át Tạp Âm (Silence Noise)", [("status_resist_pct", [], 2.5)]),
                    ("Định Thần Khúc (Mind-Settling Verse)", [("soul_res_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Phạn Âm Tức Nộ (Quieting Mantra)", "Quieting Mantra", "major",
                             "When the foe fires an art, apply 1 Heavy Breath stack for 4 s and reduce incoming damage for 1.5 s (once per 3 s)."),
                "minors": [
                    eff("Kháng Nhiễu (Resist Disruption)", "Resist Disruption", "minor", "+10% status resistance."),
                    eff("Tâm Tĩnh Tu Hành (Chanted Seclusion)", "Chanted Seclusion", "minor", "+10% heart demon resistance."),
                ],
            },
            {
                "id": "huyen_vinh", "name": "Huyền Vịnh", "gloss": "Mystic Recitation",
                "small_name": "Vịnh Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_pct", [], 1.5)],
                "notables": [
                    ("Khẩu Quyết (Spoken Formula)", [("art_speed_pct", [], 2.5)]),
                    ("Âm Tụ Khí (Sound Gathers Qi)", [("linh_luc_pct", [], 2.5)]),
                    ("Ngâm Vang (Echoing Verse)", [("art_speed_pct", [], 1.5), ("cast_ward_duration_pct", [], 2.0)]),
                ],
                "major": eff("Dư Âm Bất Tuyệt (Unending Echo)", "Unending Echo", "major",
                             "Every 4 s pulse restores 2.5% max linh lực and cleanses 1 debuff if you have at least 2 Cadence stacks."),
                "minors": [
                    eff("Đọc Nhanh (Swift Verse)", "Swift Verse", "minor", "+7% art speed."),
                    eff("Hộ Tráo Khúc (Chanted Ward)", "Chanted Ward", "minor", "+15% cast ward duration."),
                ],
            },
            {
                "id": "ho_chu", "name": "Hộ Chú", "gloss": "Protective Incantation",
                "small_name": "Chú Khí", "small": [("cast_ward_duration_pct", [], 2.0), ("soul_res_pct", [], 1.0)],
                "notables": [
                    ("Kim Chung Chú (Golden Bell Verse)", [("cast_ward_duration_pct", [], 3.0)]),
                    ("Tịnh Tâm Âm (Pure Mind Tone)", [("soul_res_pct", [], 2.5)]),
                    ("Hộ Pháp Ngâm (Guardian Chant)", [("status_resist_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)]),
                ],
                "major": eff("Chú Hộ Linh Đài (Mantra Ward)", "Mantra Ward", "major",
                             "Every 3rd art you fire grants a ward shield equal to 6% max health for 4 s."),
                "minors": [
                    eff("Tịnh Hồn Âm (Soul-Calming Note)", "Soul-Calming Note", "minor", "+10% soul resistance."),
                    eff("Tụng Kinh Dưỡng Thần (Scripture Vigour)", "Scripture Vigour", "minor", "+3% breakthrough success chance."),
                ],
            },
            {
                "id": "cong_minh", "name": "Cộng Minh", "gloss": "Harmonic Resonance",
                "small_name": "Minh Khí", "small": [("linh_luc_pct", [], 1.5), ("art_cost_pct", [], 1.5)],
                "notables": [
                    ("Đại Hồng Chung (Great Bell)", [("linh_luc_pct", [], 2.5)]),
                    ("Vô Tận Vịnh (Endless Stanza)", [("art_cost_pct", [], 2.0), ("linh_luc_regen_pct", [], 1.5)]),
                    ("Tâm Âm Hợp Nhất (Mind-Voice Unity)", [("tam_ma_resist_pct", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Chuông Vang Chấn Hồn (Resonant Bell Strike)", "Resonant Bell Strike", "major",
                             "Your arts deal +12% more damage while above 50% linh lực and apply 1 Silence stack for 1.5 s (once per 6 s)."),
                "minors": [
                    eff("Đầy Khí Đạo (Full Reservoir)", "Full Reservoir", "minor", "+8% max linh lực."),
                    eff("Âm Khí Thông Suốt (Clear Qi Flow)", "Clear Qi Flow", "minor", "+10% incoming linh lực regeneration."),
                ],
            },
        ],
        "capstones": [
            cap("thanh_ngam", "Vạn Chú Quy Nguyên (Ten Thousand Mantras Return)", "Ten Thousand Mantras Return", "keystone",
                "At 5 Cadence stacks, your next art costs 35% less linh lực and restores 4% max health.",
                "Basic attack damage is reduced by 15%"),
            cap("tinh_am", "Tĩnh Âm Trấn Ma (Quieting Tone Subdues Demons)", "Quieting Tone Subdues Demons", "keystone",
                "Foes afflicted by Heavy Breath or Silence deal 14% less art damage to you.",
                "Your crit multiplier is reduced by 20%"),
            cap("ho_chu", "Bất Diệt Phạn Luân (Undying Mantra Wheel)", "Undying Mantra Wheel", "keystone",
                "While protected by a ward shield, gain +15% art speed and +12% status resistance.",
                "Evade chance is reduced by 10%"),
        ],
    },

    # ------------------------------------------------------------------
    # 153. Chân Ngã Đạo — Way of the True Self (soul)
    # ------------------------------------------------------------------
    {
        "id": "chan_nga",
        "name": "Chân Ngã Đạo",
        "title": "Bản Tâm Bất Động",
        "gloss": "Way of the True Self",
        "summary": "Unshakeable sovereign identity immune to charm, possession, and fear, amplifying pure self-born power.",
        "category": "soul",
        "accent": "#FFE082",
        "req": {},
        "silhouette": "sil_chan_nga",
        "road_name": "Chân Ngã Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Ngộ Chân Ngã (First Glimpse of the True Self)",
        "theme_stats": [
            "dao_tam", "soul_res_pct", "tam_ma_resist_pct", "status_resist_pct",
            "x_soul", "attack_pct", "khi_huyet_pct", "defense_pct",
        ],
        "facets": [
            {
                "id": "ban_tam", "name": "Bản Tâm", "gloss": "Original Mind",
                "small_name": "Tâm Khí", "small": [("dao_tam", [], 1.5), ("tam_ma_resist_pct", [], 1.5)],
                "notables": [
                    ("Thủ Nhất (Hold the One)", [("dao_tam", [], 2.5)]),
                    ("Bất Hoặc (Unconfused)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Chân Ý (True Intent)", [("dao_tam", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Chân Ngã Bất Mê (Unclouded True Self)", "Unclouded True Self", "major",
                             "Immune to Charmed, Possessed, and Afraid; gain +12% soul resistance."),
                "minors": [
                    eff("Định Tâm Quyết (Mind-Anchor Formula)", "Mind-Anchor Formula", "minor", "+12% status resistance."),
                    eff("Trấn Tâm Ma (Subdue Inner Demon)", "Subdue Inner Demon", "minor", "+12% heart demon resistance."),
                ],
            },
            {
                "id": "doc_ton", "name": "Độc Tôn", "gloss": "Sovereign Poise",
                "small_name": "Tôn Khí", "small": [("attack_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Ngã Ý Độc Hành (Solitary Will)", [("attack_pct", [], 2.5)]),
                    ("Thần Hồn Độc Lập (Sovereign Spirit)", [("x_soul", [], 2.5)]),
                    ("Bất Khuất (Unyielding)", [("attack_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Duy Ngã Độc Tôn (Sovereign Self)", "Sovereign Self", "major",
                             "While above 60% health, deal +16% more damage and +10% soul damage."),
                "minors": [
                    eff("Ý Chí Thép (Sovereign Will)", "Sovereign Will", "minor", "+8% attack."),
                    eff("Hồn Lực Thuần Tịnh (Pure Soul Force)", "Pure Soul Force", "minor", "+8% soul damage."),
                ],
            },
            {
                "id": "bat_di", "name": "Bất Di", "gloss": "Immovable Core",
                "small_name": "Định Khí", "small": [("defense_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)],
                "notables": [
                    ("Sơn Nhạc Tâm (Mountain Mind)", [("defense_pct", [], 2.5)]),
                    ("Khí Huyết Sung Mãn (Full Vitality)", [("khi_huyet_pct", [], 2.5)]),
                    ("Bất Động Như Sơn (Still as Stone)", [("defense_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Bản Nguyên Bất Động (Immovable Origin)", "Immovable Origin", "major",
                             "Gain Unmoved stance (+10% defense and +10% damage dampening while above 50% health)."),
                "minors": [
                    eff("Cốt Cách Cứng (Firm Frame)", "Firm Frame", "minor", "+8% defense."),
                    eff("Thân Tâm Hợp Nhất (Body-Mind Unity)", "Body-Mind Unity", "minor", "+6% max health."),
                ],
            },
            {
                "id": "phan_chieu", "name": "Phản Chiếu", "gloss": "Inward Clarity",
                "small_name": "Chiếu Khí", "small": [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Minh Kính (Bright Mirror)", [("soul_res_pct", [], 2.5)]),
                    ("Tẩy Trần (Wash the Dust)", [("status_resist_pct", [], 2.5)]),
                    ("Tâm Quang (Inner Light)", [("dao_tam", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Chân Tâm Phản Chiếu (True-Self Reflection)", "True-Self Reflection", "major",
                             "Every 4 s pulse cleanses 1 debuff from you and grants +8% soul resistance for 3 s."),
                "minors": [
                    eff("Kháng Hồn Nhiễu (Soul Ward)", "Soul Ward", "minor", "+10% soul resistance."),
                    eff("Tự Tỉnh Trong Mộng (Lucid Seclusion)", "Lucid Seclusion", "minor", "+5% cultivation speed in seclusion."),
                ],
            },
            {
                "id": "thuan_nhat", "name": "Thuần Nhất", "gloss": "Pure Singularity",
                "small_name": "Thuần Khí", "small": [("x_soul", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Quy Chân (Return to Truth)", [("x_soul", [], 2.5)]),
                    ("Đạo Tâm Kiên Định (Steadfast Dao Heart)", [("dao_tam", [], 2.5)]),
                    ("Hồn Khí Sung Túc (Abundant Spirit)", [("khi_huyet_pct", [], 1.5), ("attack_pct", [], 1.5)]),
                ],
                "major": eff("Thuần Nhất Chân Hồn (Pure True Soul)", "Pure True Soul", "major",
                             "When you take soul damage, reflect 25% back as soul retribution (once per 1.5 s)."),
                "minors": [
                    eff("Hồn Không Dao Động (Steady Soul)", "Steady Soul", "minor", "+10% soul reflection."),
                    eff("Bản Ngã Kiên Cố (Steadfast Identity)", "Steadfast Identity", "minor", "+4 Dao Heart."),
                ],
            },
        ],
        "capstones": [
            cap("ban_tam", "Vạn Kiếp Bất Ma (Unstained Through Myriad Kalpas)", "Unstained Through Myriad Kalpas", "keystone",
                "Gain +25% status resistance and +20% soul resistance; cleansing a debuff heals 3% max health.",
                "Your evasion chance is reduced by 12%"),
            cap("doc_ton", "Ngã Tức Thiên Địa (I Am Heaven and Earth)", "I Am Heaven and Earth", "keystone",
                "Gain +22% attack and +18% soul damage while above 70% health.",
                "Companion power is reduced by 30%"),
            cap("thuan_nhat", "Chân Ngã Vô Song (Peerless True Self)", "Peerless True Self", "keystone",
                "Your hits deal +15% more damage against foes afflicted by any soul or mental status.",
                "Healing received from pills is reduced by 20%"),
        ],
    },

    # ------------------------------------------------------------------
    # 154. Vô Ngã Đạo — Way of Selflessness (soul)
    # ------------------------------------------------------------------
    {
        "id": "vo_nga",
        "name": "Vô Ngã Đạo",
        "title": "Vô Ngã Tùy Phong",
        "gloss": "Way of Selflessness",
        "summary": "Shedding the ego so incoming strikes glance harmlessly off emptiness, flowing into effortless evasion counters.",
        "category": "soul",
        "accent": "#B2EBF2",
        "req": {},
        "silhouette": "sil_vo_nga",
        "road_name": "Vô Ngã Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Vô Ngã (First Glimpse of Selflessness)",
        "theme_stats": [
            "evade_pct", "basic_speed_pct", "art_speed_pct", "soul_res_pct",
            "status_resist_pct", "escape_pct", "stealth", "linh_luc_regen_pct",
        ],
        "facets": [
            {
                "id": "khong_than", "name": "Không Thân", "gloss": "Empty Vessel",
                "small_name": "Không Khí", "small": [("evade_pct", [], 1.5), ("basic_speed_pct", [], 1.0)],
                "notables": [
                    ("Thân Như Không (Body Like Void)", [("evade_pct", [], 2.5)]),
                    ("Khinh Linh (Weightless Step)", [("basic_speed_pct", [], 2.5)]),
                    ("Thoát Xác (Shed the Shell)", [("evade_pct", [], 1.5), ("escape_pct", [], 2.0)]),
                ],
                "major": eff("Vô Ngã Tị Thế (Selfless Evasion)", "Selfless Evasion", "major",
                             "When you evade an attack, gain 1 Flow stack (cap 5) granting +4% evade and +4% speed per stack for 4 s."),
                "minors": [
                    eff("Lướt Gió (Wind Slip)", "Wind Slip", "minor", "+6% evade."),
                    eff("Bước Không Dấu (Traceless Step)", "Traceless Step", "minor", "+10% escape chance."),
                ],
            },
            {
                "id": "tuy_thuan", "name": "Tùy Thuận", "gloss": "Effortless Flow",
                "small_name": "Thuận Khí", "small": [("art_speed_pct", [], 1.5), ("linh_luc_regen_pct", [], 1.5)],
                "notables": [
                    ("Thuận Dòng (Follow the Current)", [("art_speed_pct", [], 2.5)]),
                    ("Vô Trở Ngại (Unobstructed)", [("linh_luc_regen_pct", [], 2.5)]),
                    ("Lưu Thủy Tâm (Flowing Water Mind)", [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Thuận Thế Phản Lưu (Effortless Counter-Flow)", "Effortless Counter-Flow", "major",
                             "When you evade an attack, immediately return a glancing counter hit (c_trig 0.35, once per 1 s)."),
                "minors": [
                    eff("Xuôi Thế (Yielding Motion)", "Yielding Motion", "minor", "+8% art speed."),
                    eff("Khí Tự Lưu (Self-Flowing Qi)", "Self-Flowing Qi", "minor", "+8% linh lực regeneration."),
                ],
            },
            {
                "id": "hoa_giai", "name": "Hóa Giải", "gloss": "Dissolving Impact",
                "small_name": "Giải Khí", "small": [("soul_res_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Tan Lực (Disperse Force)", [("soul_res_pct", [], 2.5)]),
                    ("Không Chấp (Non-Attachment)", [("status_resist_pct", [], 2.5)]),
                    ("Nhẹ Tựa Lông (Feather Light)", [("evade_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Không Tâm Hóa Kình (Empty Heart Dissolves Force)", "Empty Heart Dissolves Force", "major",
                             "Hits you take deal 12% less damage and grant +10% evade against tick effects."),
                "minors": [
                    eff("Tâm Không Vướng (Untethered Mind)", "Untethered Mind", "minor", "+10% status resistance."),
                    eff("Giảm Chấn (Soften the Blow)", "Soften the Blow", "minor", "+8% soul resistance."),
                ],
            },
            {
                "id": "an_hinh", "name": "Ẩn Hình", "gloss": "Fading Presence",
                "small_name": "Ẩn Khí", "small": [("stealth", [], 2.0), ("evade_pct", [], 1.0)],
                "notables": [
                    ("Phai Dấu (Fade the Trace)", [("stealth", [], 3.0)]),
                    ("Vô Ảnh Bộ (Shadowless Stride)", [("evade_pct", [], 2.5)]),
                    ("Hòa Vào Gió (Merge with Wind)", [("stealth", [], 1.5), ("escape_pct", [], 2.0)]),
                ],
                "major": eff("Vô Hình Vô Tướng (Formless and Unseen)", "Formless and Unseen", "major",
                             "At fight start and every 10 s, gain Veiled for 2.5 s (+18% evade)."),
                "minors": [
                    eff("Thu Liễm Khí Tức (Veil Aura)", "Veil Aura", "minor", "+12 stealth."),
                    eff("Tĩnh Lặng Đạo Đồ (Quiet Wanderer)", "Quiet Wanderer", "minor", "+8% travel speed."),
                ],
            },
            {
                "id": "giai_thoat", "name": "Giải Thoát", "gloss": "Utter Release",
                "small_name": "Thoát Khí", "small": [("basic_speed_pct", [], 1.5), ("status_resist_pct", [], 1.5)],
                "notables": [
                    ("Rũ Bỏ (Cast Off)", [("status_resist_pct", [], 2.5)]),
                    ("Nhanh Như Chớp (Swift Release)", [("basic_speed_pct", [], 2.5)]),
                    ("Tự Tại (Free and Easy)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Vô Ngã Giải Thoát (Selfless Liberation)", "Selfless Liberation", "major",
                             "When you evade an attack, restore 2% max linh lực (once per 1.5 s)."),
                "minors": [
                    eff("Thân Nhẹ Tâm An (Weightless Body)", "Weightless Body", "minor", "+8% basic speed."),
                    eff("Không Bị Trói (Unbound by Time)", "Unbound by Time", "minor", "+10% timer resistance."),
                ],
            },
        ],
        "capstones": [
            cap("khong_than", "Thân Hóa Hư Vô (Body Becomes Emptiness)", "Body Becomes Emptiness", "keystone",
                "Gain +15% evade; evading an attack grants a 25% chance to cleanse 1 debuff.",
                "Block rating is reduced to 0 (no_block)"),
            cap("tuy_thuan", "Vô Chiêu Thắng Hữu Chiêu (Formless Beats Form)", "Formless Beats Form", "keystone",
                "Effortless Counter-Flow has no cooldown reduction penalty and deals +25% counter damage.",
                "Your max health is reduced by 10%"),
            cap("hoa_giai", "Vạn Pháp Bất Xâm (Myriad Arts Cannot Touch)", "Myriad Arts Cannot Touch", "keystone",
                "While you have no ward shield, gain +18% evade and +15% incoming damage dampening.",
                "Cannot benefit from cast ward shields (ward_pct -50%)"),
        ],
    },

    # ------------------------------------------------------------------
    # 155. Tín Đạo — Way of Unbroken Conviction (soul)
    # ------------------------------------------------------------------
    {
        "id": "tin",
        "name": "Tín Đạo",
        "title": "Thệ Nguyện Bất Hồi",
        "gloss": "Way of Unbroken Conviction",
        "summary": "Vow-forged resolve that refuses defeat and escalates fiercely under adversity and low health.",
        "category": "soul",
        "accent": "#FF8A65",
        "req": {},
        "silhouette": "sil_tin",
        "road_name": "Kiên Tín Lộ",
        "road_spec": [("dao_tam", [], 2.0)],
        "start_name": "Ngộ Tín (First Glimpse of Unbroken Conviction)",
        "theme_stats": [
            "dao_tam", "khi_huyet_pct", "attack_pct", "defense_pct",
            "healing_taken_pct", "tam_ma_resist_pct", "soul_res_pct", "crit_chance_pct",
        ],
        "facets": [
            {
                "id": "lap_the", "name": "Lập Thệ", "gloss": "Forged Vow",
                "small_name": "Thệ Khí", "small": [("dao_tam", [], 1.5), ("attack_pct", [], 1.5)],
                "notables": [
                    ("Lời Thề Sắt (Iron Oath)", [("dao_tam", [], 2.5)]),
                    ("Quyết Tiến (Resolute Advance)", [("attack_pct", [], 2.5)]),
                    ("Tín Niệm (Steadfast Belief)", [("dao_tam", [], 1.5), ("crit_chance_pct", [], 1.5)]),
                ],
                "major": eff("Thệ Nguyện Bất Di (Unbroken Vow)", "Unbroken Vow", "major",
                             "At fight start, gain 3 Conviction stacks; each time you are hit, gain 1 Conviction stack (cap 8), granting +2.5% attack and +2% defense per stack."),
                "minors": [
                    eff("Tâm Không Hối (No Regret)", "No Regret", "minor", "+4 Dao Heart."),
                    eff("Khí Thế Kiên Định (Resolute Aura)", "Resolute Aura", "minor", "+8% attack."),
                ],
            },
            {
                "id": "bat_khuat", "name": "Bất Khuất", "gloss": "Unyielding Stand",
                "small_name": "Khuất Khí", "small": [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Xương Thép (Steel Spine)", [("defense_pct", [], 2.5)]),
                    ("Huyết Mạch Bền (Enduring Blood)", [("khi_huyet_pct", [], 2.5)]),
                    ("Đứng Vững (Hold the Line)", [("defense_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Thà Gãy Chẳng Cong (Break Before Bending)", "Break Before Bending", "major",
                             "While below 50% health, gain +20% incoming damage dampening and +12% defense."),
                "minors": [
                    eff("Giáp Tín (Shield of Faith)", "Shield of Faith", "minor", "+8% defense."),
                    eff("Sinh Khí Ngoan Cường (Tenacious Vitality)", "Tenacious Vitality", "minor", "+6% max health."),
                ],
            },
            {
                "id": "nguy_nan", "name": "Nguy Nan", "gloss": "Adversity's Forge",
                "small_name": "Nan Khí", "small": [("attack_pct", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Trong Nguy Hóa Mạnh (Strength in Peril)", [("attack_pct", [], 2.5)]),
                    ("Chí Mạng Quyết Tử (Desperate Edge)", [("crit_chance_pct", [], 2.5)]),
                    ("Lửa Thử Vàng (Trial by Fire)", [("attack_pct", [], 1.5), ("healing_taken_pct", [], 1.5)]),
                ],
                "major": eff("Càng Nguy Càng Mạnh (Fiercer in Peril)", "Fiercer in Peril", "major",
                             "While below 45% health, deal +22% more damage and gain +10% crit chance."),
                "minors": [
                    eff("Dưỡng Thương Nhanh (Resilient Recovery)", "Resilient Recovery", "minor", "+10% healing received."),
                    eff("Nhát Đánh Quyết Tâm (Determined Strike)", "Determined Strike", "minor", "+5% crit chance."),
                ],
            },
            {
                "id": "ho_tam", "name": "Hộ Tâm", "gloss": "Guarded Heart",
                "small_name": "Hộ Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Ánh Sáng Tín Tâm (Beacon of Faith)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Hồn Bất Động (Steady Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Dưỡng Lực (Recovering Breath)", [("healing_taken_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Tín Tâm Hồi Sinh (Conviction Mends)", "Conviction Mends", "major",
                             "Once per 8 s when below 40% health, heal 6% max health and cleanse 1 debuff."),
                "minors": [
                    eff("Kháng Ma Chướng (Ward Off Demons)", "Ward Off Demons", "minor", "+12% heart demon resistance."),
                    eff("Kiên Trì Đột Phá (Steadfast Breakthrough)", "Steadfast Breakthrough", "minor", "+3% breakthrough success chance."),
                ],
            },
            {
                "id": "tu_nghia", "name": "Tử Nghĩa", "gloss": "Defying Fate",
                "small_name": "Nghĩa Khí", "small": [("khi_huyet_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Bất Tử Chí (Undying Resolve)", [("khi_huyet_pct", [], 2.5)]),
                    ("Nghĩa Khí Ngút Trời (Sky-High Resolve)", [("dao_tam", [], 2.5)]),
                    ("Khí Phách (Heroic Bearing)", [("attack_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Nghĩa Bất Dung Từ (Refuse the Fall)", "Refuse the Fall", "major",
                             "Once per fight, refuse a lethal blow and survive at 12% health with +20% defense for 4 s."),
                "minors": [
                    eff("Kháng Hồn Kích (Soul Bastion)", "Soul Bastion", "minor", "+10% soul resistance."),
                    eff("Vững Như Bàn Thạch (Solid as Bedrock)", "Solid as Bedrock", "minor", "+5% incoming damage dampening."),
                ],
            },
        ],
        "capstones": [
            cap("lap_the", "Thệ Tử Bất Thối (Vow Unto Death)", "Vow Unto Death", "keystone",
                "Conviction stacks can climb to 12; at 8+ stacks, your hits gain +15% lifesteal.",
                "Escape chance is set to 0 (cannot flee)"),
            cap("bat_khuat", "Bất Tử Kim Thân Chí (Undying Will-Body)", "Undying Will-Body", "keystone",
                "While below 35% health, gain +30% incoming damage dampening and +25% healing received.",
                "Your evasion chance is reduced by 15%"),
            cap("nguy_nan", "Nhất Niệm Phá Thương Khung (One Vow Shatters the Sky)", "One Vow Shatters the Sky", "keystone",
                "While below 50% health, your crits deal +35% crit damage and apply 1 Pressed stack for 3 s.",
                "Art linh lực cost is increased by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 156. Nghi Đạo — Way of Creative Doubt (soul)
    # ------------------------------------------------------------------
    {
        "id": "nghi",
        "name": "Nghi Đạo",
        "title": "Nghi Hoặc Phá Vọng",
        "gloss": "Way of Creative Doubt",
        "summary": "Skeptical scrutiny that probes illusions, punishes predictable enemy art repeats, and blunts enemy crits.",
        "category": "soul",
        "accent": "#90CAF9",
        "req": {},
        "silhouette": "sil_nghi",
        "road_name": "Biện Nghi Lộ",
        "road_spec": [("ngo_tinh", [], 2.0)],
        "start_name": "Ngộ Nghi (First Glimpse of Creative Doubt)",
        "theme_stats": [
            "ngo_tinh", "accuracy_pct", "resist_pct", "soul_res_pct",
            "status_resist_pct", "pierce_pct", "defense_pct", "tam_ma_resist_pct",
        ],
        "facets": [
            {
                "id": "tham_van", "name": "Thẩm Vấn", "gloss": "Keen Scrutiny",
                "small_name": "Thẩm Khí", "small": [("accuracy_pct", [], 1.5), ("ngo_tinh", [], 1.5)],
                "notables": [
                    ("Nhìn Thấu (See Through)", [("accuracy_pct", [], 2.5)]),
                    ("Suy Xét (Measure Twice)", [("ngo_tinh", [], 2.5)]),
                    ("Soi Khe Hở (Probe the Seam)", [("accuracy_pct", [], 1.5), ("pierce_pct", [], 1.5)]),
                ],
                "major": eff("Nghi Nhãn Phá Huyễn (Doubtful Eye)", "Doubtful Eye", "major",
                             "Your hits gain +15% accuracy and apply Exposed for 3 s (once per 5 s), stripping 1 buff on hit."),
                "minors": [
                    eff("Không Tin Mắt (Question the Image)", "Question the Image", "minor", "+12% accuracy."),
                    eff("Tư Duy Sắc Bén (Sharp Inquiry)", "Sharp Inquiry", "minor", "+4 Comprehension."),
                ],
            },
            {
                "id": "phan_bien", "name": "Phản Biện", "gloss": "Counter-Inquiry",
                "small_name": "Biện Khí", "small": [("resist_pct", [], 1.5), ("defense_pct", [], 1.5)],
                "notables": [
                    ("Bắt Nhịp Địch (Read the Cadence)", [("resist_pct", [], 2.5)]),
                    ("Phòng Bị Kín (Guarded Stance)", [("defense_pct", [], 2.5)]),
                    ("Đoán Chiêu (Anticipate)", [("resist_pct", [], 1.5), ("status_resist_pct", [], 1.5)]),
                ],
                "major": eff("Thức Phá Trùng Chiêu (Punish Predictability)", "Punish Predictability", "major",
                             "When the foe fires an art, gain 1 Scrutiny stack (cap 4); at 3+ stacks, your next hit deals +25% damage and applies Off-Guard for 2.5 s."),
                "minors": [
                    eff("Đề Phòng (Wary Guard)", "Wary Guard", "minor", "+8% defense."),
                    eff("Kháng Pháp Môn (Spell Skeptic)", "Spell Skeptic", "minor", "+10% resist."),
                ],
            },
            {
                "id": "tiet_che", "name": "Tiết Chế", "gloss": "Blunting Extremes",
                "small_name": "Tiết Khí", "small": [("defense_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Át Bạo Kích (Blunt the Spike)", [("defense_pct", [], 2.5)]),
                    ("Hoài Nghi Hồn Lực (Doubt the Spirit)", [("soul_res_pct", [], 2.5)]),
                    ("Chặn Thế Mạnh (Dampen the Surge)", [("defense_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Nghi Tâm Át Bạo (Skeptical Dampening)", "Skeptical Dampening", "major",
                             "Cap incoming crit damage and reduce incoming damage by 10% while you have at least 1 Scrutiny stack."),
                "minors": [
                    eff("Không Bị Mê Hoặc (Uncharmed)", "Uncharmed", "minor", "+10% soul resistance."),
                    eff("Lọc Nhiễu (Filter Noise)", "Filter Noise", "minor", "+10% status resistance."),
                ],
            },
            {
                "id": "xuyen_thau", "name": "Xuyên Thấu", "gloss": "Piercing Pretense",
                "small_name": "Thấu Khí", "small": [("pierce_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Phá Ngụy Trang (Strip Pretense)", [("pierce_pct", [], 2.5)]),
                    ("Mũi Nhọn Hoài Nghi (Pointed Doubt)", [("accuracy_pct", [], 2.0), ("pierce_pct", [], 1.5)]),
                    ("Xé Màn Sương (Part the Fog)", [("status_resist_pct", [], 1.5), ("tam_ma_resist_pct", [], 1.5)]),
                ],
                "major": eff("Vạch Trần Chân Tướng (Expose the Truth)", "Expose the Truth", "major",
                             "Against foes with Exposed or Off-Guard, your hits gain +20% pierce and +15% ward bypass."),
                "minors": [
                    eff("Đâm Thẳng (Direct Probe)", "Direct Probe", "minor", "+8% pierce."),
                    eff("Biện Chứng Đạo Kinh (Critical Study)", "Critical Study", "minor", "+6% technique mastery speed."),
                ],
            },
            {
                "id": "tinh_ngo", "name": "Tỉnh Ngộ", "gloss": "Awakened Clarity",
                "small_name": "Ngộ Khí", "small": [("tam_ma_resist_pct", [], 1.5), ("ngo_tinh", [], 1.5)],
                "notables": [
                    ("Phá Mê Chướng (Break Delusion)", [("tam_ma_resist_pct", [], 2.5)]),
                    ("Sáng Suốt (Lucid Mind)", [("ngo_tinh", [], 2.5)]),
                    ("Vững Lý Trí (Firm Reason)", [("soul_res_pct", [], 1.5), ("resist_pct", [], 1.5)]),
                ],
                "major": eff("Nghi Sinh Đại Ngộ (Doubt Breeds Insight)", "Doubt Breeds Insight", "major",
                             "When you resist or cleanse a status, restore 2.5% max linh lực and gain +10% accuracy for 4 s."),
                "minors": [
                    eff("Kháng Huyễn Cảnh (Resist Illusion)", "Resist Illusion", "minor", "+12% heart demon resistance."),
                    eff("Khám Phá Bí Ẩn (Scrutinize Ruins)", "Scrutinize Ruins", "minor", "+8% encounter luck."),
                ],
            },
        ],
        "capstones": [
            cap("tham_van", "Vạn Tượng Giai Hư (All Appearances Are Hollow)", "All Appearances Are Hollow", "keystone",
                "Your hits ignore 30% of foe ward shields and strip 1 buff on crit (once per 1.5 s).",
                "Your own ward shield strength is reduced by 20%"),
            cap("phan_bien", "Dĩ Nghi Phá Chiêu (Break Form Through Doubt)", "Break Form Through Doubt", "keystone",
                "Each time the foe fires an art, fire a sharp counter-probe hit (c_trig 0.4, once per 2.5 s) and apply 1 Slackened Soul stack.",
                "Your art speed is reduced by 10%"),
            cap("tiet_che", "Bất Tín Vạn Pháp (Disbelieve All Spells)", "Disbelieve All Spells", "keystone",
                "Reduce incoming spell and soul damage by 18% while above 40% linh lực.",
                "Your elemental affinity bonus is halved"),
        ],
    },

    # ------------------------------------------------------------------
    # 157. Bi Ai Đạo — Way of Sorrowful Mercy (soul)
    # ------------------------------------------------------------------
    {
        "id": "bi_ai",
        "name": "Bi Ai Đạo",
        "title": "Ai Sầu Tĩnh Thế",
        "gloss": "Way of Sorrowful Mercy",
        "summary": "Solemn mourning weight that slows reckless violence, turning suffered wounds into quiet soul retribution.",
        "category": "soul",
        "accent": "#B0BEC5",
        "req": {},
        "silhouette": "sil_bi_ai",
        "road_name": "Bi Ai Lộ",
        "road_spec": [("khi_huyet_pct", [], 2.0)],
        "start_name": "Ngộ Bi Ai (First Glimpse of Sorrowful Mercy)",
        "theme_stats": [
            "khi_huyet_pct", "soul_res_pct", "x_soul", "healing_pct",
            "healing_taken_pct", "defense_pct", "status_duration_pct", "dao_tam",
        ],
        "facets": [
            {
                "id": "ai_trong", "name": "Ai Trọng", "gloss": "Weight of Grief",
                "small_name": "Trọng Khí", "small": [("defense_pct", [], 1.5), ("status_duration_pct", [], 1.5)],
                "notables": [
                    ("Nặng Lòng (Heavy Heart)", [("status_duration_pct", [], 2.5)]),
                    ("Trầm Mặc (Solemn Stillness)", [("defense_pct", [], 2.5)]),
                    ("Áp Lực Bi Ai (Mourning Weight)", [("defense_pct", [], 1.5), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Bi Ai Trầm Trọng (Weight of Mourning)", "Weight of Mourning", "major",
                             "When hit, apply 1 Weighed stack to the attacker for 4 s (once per 1.5 s), slowing their tempo."),
                "minors": [
                    eff("Trầm Tĩnh (Heavy Calm)", "Heavy Calm", "minor", "+8% defense."),
                    eff("Dư Âm Buồn (Lingering Sorrow)", "Lingering Sorrow", "minor", "+12% status duration."),
                ],
            },
            {
                "id": "tu_bi", "name": "Từ Bi", "gloss": "Merciful Grace",
                "small_name": "Từ Khí", "small": [("healing_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Xoa Dịu (Gentle Balm)", [("healing_pct", [], 2.5)]),
                    ("Dưỡng Thương (Quiet Mending)", [("healing_taken_pct", [], 2.5)]),
                    ("Lòng Thương Xót (Merciful Heart)", [("healing_pct", [], 1.5), ("khi_huyet_pct", [], 1.5)]),
                ],
                "major": eff("Từ Bi Hóa Lệ (Mercy Mends the Wound)", "Mercy Mends the Wound", "major",
                             "Every 5 s pulse heals 2.5% max health and grants +10% incoming healing for 3 s."),
                "minors": [
                    eff("Nước Mắt Hồi Sinh (Tears of Renewal)", "Tears of Renewal", "minor", "+10% healing power."),
                    eff("Thuốc Đắng Dịu Lòng (Gentle Draught)", "Gentle Draught", "minor", "+10% healing received."),
                ],
            },
            {
                "id": "oan_hon", "name": "Oán Hồn", "gloss": "Sorrowful Retribution",
                "small_name": "Oán Khí", "small": [("x_soul", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Khóc Than (Lamentation)", [("x_soul", [], 2.5)]),
                    ("Thấu Hiểu Đau Thương (Share the Ache)", [("soul_res_pct", [], 2.5)]),
                    ("Hồn Ca (Dirge)", [("x_soul", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Bi Thương Phản Chấn (Sorrowful Retribution)", "Sorrowful Retribution", "major",
                             "When you take damage, return 20% of it as soul damage and apply 1 Slackened Soul stack for 3 s (once per 1.2 s)."),
                "minors": [
                    eff("Tiếng Thở Dài (Heavy Sigh)", "Heavy Sigh", "minor", "+8% soul damage."),
                    eff("Hồn Kiên Nhẫn (Enduring Spirit)", "Enduring Spirit", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "le_huyet", "name": "Lệ Huyết", "gloss": "Blood and Tears",
                "small_name": "Lệ Khí", "small": [("khi_huyet_pct", [], 1.5), ("healing_taken_pct", [], 1.5)],
                "notables": [
                    ("Huyết Lệ (Crimson Tears)", [("khi_huyet_pct", [], 2.5)]),
                    ("Chịu Đựng (Bear the Burden)", [("defense_pct", [], 2.0), ("khi_huyet_pct", [], 1.5)]),
                    ("Tâm Bất Oán (Unbitter Heart)", [("dao_tam", [], 2.0), ("soul_res_pct", [], 1.5)]),
                ],
                "major": eff("Khóc Huyết Thành Hồn (Tears Forged Into Soul)", "Tears Forged Into Soul", "major",
                             "For every 15% health missing, gain +8% soul damage and +6% incoming damage dampening."),
                "minors": [
                    eff("Sinh Mệnh Bền Bỉ (Enduring Life)", "Enduring Life", "minor", "+6% max health."),
                    eff("Cầu Siêu Tĩnh Lặng (Quiet Vigil)", "Quiet Vigil", "minor", "+4 Dao Heart."),
                ],
            },
            {
                "id": "tinh_the", "name": "Tĩnh Thế", "gloss": "Quieting the Strife",
                "small_name": "Thế Khí", "small": [("soul_res_pct", [], 1.5), ("dao_tam", [], 1.5)],
                "notables": [
                    ("Dứt Tranh Chấp (End the Strife)", [("soul_res_pct", [], 2.5)]),
                    ("Bi Mẫn (Compassion)", [("dao_tam", [], 2.0), ("healing_pct", [], 1.5)]),
                    ("Ánh Đèn Khuya (Night Vigil)", [("khi_huyet_pct", [], 1.5), ("defense_pct", [], 1.5)]),
                ],
                "major": eff("Vãn Ca Tĩnh Chiến (Dirge Quiets the Clash)", "Dirge Quiets the Clash", "major",
                             "Against foes with Weighed or Slackened Soul, you take 12% less damage and heal 1.5% max health on art fired (once per 3 s)."),
                "minors": [
                    eff("Tâm Từ Thiện (Merciful Aura)", "Merciful Aura", "minor", "+8% healing power."),
                    eff("An Ủi Vong Linh (Restless Peace)", "Restless Peace", "minor", "+8% shrine & world event fortune."),
                ],
            },
        ],
        "capstones": [
            cap("ai_trong", "Thiên Địa Đồng Bi (Heaven and Earth Mourn)", "Heaven and Earth Mourn", "keystone",
                "Weighed stacks on foes reduce their attack speed by an extra 6% per stack and grant you +10% dampening.",
                "Your basic attack speed is reduced by 12%"),
            cap("tu_bi", "Đại Bi Độ Thế (Great Mercy Saves the World)", "Great Mercy Saves the World", "keystone",
                "Overhealing converts 40% of the excess into a ward shield (up to 15% max health).",
                "Your crit chance is reduced by 10%"),
            cap("oan_hon", "Vạn Cổ Bi Ca (Eternal Dirge)", "Eternal Dirge", "keystone",
                "Sorrowful Retribution triggers at +35% strength and also burns 2% of the attacker's linh lực.",
                "Your direct attack damage is reduced by 12%"),
        ],
    },

    # ------------------------------------------------------------------
    # 158. Vọng Đạo — Way of Waking Dream & Delusion (soul)
    # ------------------------------------------------------------------
    {
        "id": "vong_delusion",
        "name": "Vọng Đạo",
        "title": "Huyễn Mộng Điên Đảo",
        "gloss": "Way of Waking Dream & Delusion",
        "summary": "Phantom mirrors, decoy feints, and dream-fog that leave enemies striking shadows and exposing off-guard stances.",
        "category": "soul",
        "accent": "#CE93D8",
        "req": {},
        "silhouette": "sil_vong_delusion",
        "road_name": "Mộng Vọng Lộ",
        "road_spec": [("evade_pct", [], 2.0)],
        "start_name": "Ngộ Vọng (First Glimpse of Waking Delusion)",
        "theme_stats": [
            "evade_pct", "x_soul", "crit_chance_pct", "status_duration_pct",
            "stealth", "accuracy_pct", "soul_res_pct", "art_speed_pct",
        ],
        "facets": [
            {
                "id": "huyen_anh", "name": "Huyễn Ảnh", "gloss": "Phantom Mirror",
                "small_name": "Huyễn Khí", "small": [("evade_pct", [], 1.5), ("stealth", [], 1.5)],
                "notables": [
                    ("Kính Hoa (Mirror Flower)", [("evade_pct", [], 2.5)]),
                    ("Thủy Nguyệt (Water Moon)", [("stealth", [], 2.5)]),
                    ("Ảnh Phân Thân (Shadow Split)", [("evade_pct", [], 1.5), ("art_speed_pct", [], 1.5)]),
                ],
                "major": eff("Huyễn Ảnh Thế Thân (Phantom Decoy)", "Phantom Decoy", "major",
                             "At fight start and every 12 s, conjure a phantom decoy (12% max health) that absorbs an incoming hit."),
                "minors": [
                    eff("Bóng Mờ (Faint Mirage)", "Faint Mirage", "minor", "+6% evade."),
                    eff("Ẩn Mình Trong Mộng (Dream Veil)", "Dream Veil", "minor", "+10 stealth."),
                ],
            },
            {
                "id": "hu_thuc", "name": "Hư Thực", "gloss": "Feint and Truth",
                "small_name": "Thực Khí", "small": [("crit_chance_pct", [], 1.5), ("accuracy_pct", [], 1.5)],
                "notables": [
                    ("Giả Công Chân Kích (Feint Strike)", [("crit_chance_pct", [], 2.5)]),
                    ("Điểm Sơ Hở (Spot the Flaw)", [("accuracy_pct", [], 2.5)]),
                    ("Đảo Ngược Hư Thực (Invert Reality)", [("crit_chance_pct", [], 1.5), ("x_soul", [], 1.5)]),
                ],
                "major": eff("Hư Thực Tương Sinh (Feint Exposes Flaw)", "Feint Exposes Flaw", "major",
                             "When your decoy is struck or you evade, apply Off-Guard to the foe for 3 s (once per 3 s) and gain +12% crit chance for 3 s."),
                "minors": [
                    eff("Đòn Hư (False Swing)", "False Swing", "minor", "+5% crit chance."),
                    eff("Nhìn Khe (Find the Opening)", "Find the Opening", "minor", "+10% accuracy."),
                ],
            },
            {
                "id": "me_suong", "name": "Mê Sương", "gloss": "Dream Mist",
                "small_name": "Sương Khí", "small": [("status_duration_pct", [], 1.5), ("x_soul", [], 1.5)],
                "notables": [
                    ("Sương Mộng (Dream Haze)", [("status_duration_pct", [], 2.5)]),
                    ("Mê Hồn Khí (Bewildering Qi)", [("x_soul", [], 2.5)]),
                    ("Mù Mịt (Veiled Horizon)", [("status_duration_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Mê Vụ Tỏa Hồn (Bewildering Dream Fog)", "Bewildering Dream Fog", "major",
                             "Your arts apply Fogged for 3 s (once per 5 s), reducing enemy accuracy."),
                "minors": [
                    eff("Khói Mộng Dài (Lingering Dream)", "Lingering Dream", "minor", "+12% status duration."),
                    eff("Hồn Ảnh (Dream Soul)", "Dream Soul", "minor", "+8% soul damage."),
                ],
            },
            {
                "id": "mong_diep", "name": "Mộng Điệp", "gloss": "Butterfly Dream",
                "small_name": "Điệp Khí", "small": [("art_speed_pct", [], 1.5), ("soul_res_pct", [], 1.5)],
                "notables": [
                    ("Cánh Bướm (Butterfly Wing)", [("art_speed_pct", [], 2.5)]),
                    ("Mộng Trong Mộng (Dream Within Dream)", [("soul_res_pct", [], 2.5)]),
                    ("Phiêu Diêu (Drifting Reverie)", [("art_speed_pct", [], 1.5), ("evade_pct", [], 1.5)]),
                ],
                "major": eff("Trang Chu Mộng Điệp (Butterfly Dream Shift)", "Butterfly Dream Shift", "major",
                             "When your decoy is struck, immediately loose a counter soul-hit (c_trig 0.4, once per 2 s)."),
                "minors": [
                    eff("Thi Triển Nhanh (Dream Swiftness)", "Dream Swiftness", "minor", "+8% art speed."),
                    eff("Kháng Ác Mộng (Lucid Resistance)", "Lucid Resistance", "minor", "+10% soul resistance."),
                ],
            },
            {
                "id": "hoang_tuong", "name": "Hoang Tưởng", "gloss": "Waking Phantasm",
                "small_name": "Tưởng Khí", "small": [("x_soul", [], 1.5), ("crit_chance_pct", [], 1.5)],
                "notables": [
                    ("Ảo Giác Điên Đảo (Inverted Mirage)", [("x_soul", [], 2.5)]),
                    ("Mộng Kích (Dream-Edge)", [("crit_chance_pct", [], 2.0), ("accuracy_pct", [], 1.5)]),
                    ("Vọng Tưởng (Phantasm)", [("stealth", [], 1.5), ("status_duration_pct", [], 1.5)]),
                ],
                "major": eff("Vọng Cảnh Phá Tâm (Phantasm Shatters Mind)", "Phantasm Shatters Mind", "major",
                             "Against foes with Off-Guard or Fogged, your hits deal +18% more damage and apply 1 Charmed stack for 2 s (once per 6 s)."),
                "minors": [
                    eff("Đâm Bóng (Strike the Shadow)", "Strike the Shadow", "minor", "+8% soul damage."),
                    eff("Mộng Du Tầm Bảo (Dream-Walk)", "Dream-Walk", "minor", "+8% encounter luck."),
                ],
            },
        ],
        "capstones": [
            cap("huyen_anh", "Thiên Huyễn Bách Ảnh (Hundred Phantom Mirrors)", "Hundred Phantom Mirrors", "keystone",
                "Phantom Decoy refreshes every 8 s instead of 12 s and grants Veiled for 2 s when shattered.",
                "Your max health is reduced by 12%"),
            cap("hu_thuc", "Chân Giả Nan Biện (Truth and Illusion Indistinguishable)", "Truth and Illusion Indistinguishable", "keystone",
                "Your crits against Off-Guard foes ignore block and deal +25% crit damage.",
                "Your defense is reduced by 12%"),
            cap("me_suong", "Đại Mộng Thiên Thu (Great Dream of a Thousand Autumns)", "Great Dream of a Thousand Autumns", "keystone",
                "Foes afflicted by Fogged or Charmed deal 15% less damage to you and suffer +15% status duration.",
                "Your healing received is reduced by 15%"),
        ],
    },
]


# ------------------------------------------------------------------
# Rival Pairs & Capstone Tags
# ------------------------------------------------------------------
RIVAL_PAIRS: list[tuple[tuple[str, str], tuple[str, str]]] = [
    (("khat_seal", "Five Seals Become One"), ("ngam_chant", "Ten Thousand Mantras Return")),
    (("chan_nga", "Unstained Through Myriad Kalpas"), ("vo_nga", "Body Becomes Emptiness")),
    (("tin", "Vow Unto Death"), ("bi_ai", "Great Mercy Saves the World")),
    (("nghi", "All Appearances Are Hollow"), ("vong_delusion", "Truth and Illusion Indistinguishable")),
]

CAPSTONE_TAGS: dict[tuple[str, str], tuple[list[str], list[str]]] = {
    ("vo_nga", "Body Becomes Emptiness"): (["evade"], ["block"]),
}


# ----------------------------------------------------------------------
# Combat & World Effects
# ----------------------------------------------------------------------
EFFECTS: dict[str, dict[str, Any]] = {
    # === 151. khat_seal ===
    "Cumulative Seal Carving": _dao_eff(
        "khat_seal",
        "Each art you fire engraves 1 Rune Seal stack (cap 5); at 5 stacks, detonate them for a bonus burst hit (c_trig 0.55) and apply Bound for 2 s.",
        [
            {"id": "eff:Cumulative Seal Carving add", "on": "art_fired",
             "do": [{"counter": {"id": "khat_seal_rune_cnt", "add": 1}}]},
            {"id": "eff:Cumulative Seal Carving detonate", "on": "art_fired",
             "if": [{"read": "own.counter.khat_seal_rune_cnt", "op": ">=", "value": 5}],
             "do": [{"counter": {"id": "khat_seal_rune_cnt", "set": 0}},
                    {"free_hit": {"c_trig": 0.55, "tags": ["arts"]}},
                    {"status": {"target": "foe", "id": "bound", "stacks": 1, "dur": 2}}]},
        ],
        counters=[{"id": "khat_seal_rune_cnt", "cap": 5, "growing": True}],
    ),
    "Swift Inscription": _dao_eff(
        "khat_seal",
        "+8% art speed.",
        [{"id": "eff:Swift Inscription", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Sharp Glyph Edge": _dao_eff(
        "khat_seal",
        "+10% accuracy.",
        [{"id": "eff:Sharp Glyph Edge", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Ancient Binding Seal": _dao_eff(
        "khat_seal",
        "Whenever you apply Bound or Snared to a foe, also apply Sealed Qi for 2.5 s (once per 4 s).",
        [{"id": "eff:Ancient Binding Seal", "on": "status_applied", "limit": {"cooldown": 4.0},
          "if": [{"any": [{"read": "foe.status.bound", "op": ">=", "value": 1},
                          {"read": "foe.status.snared", "op": ">=", "value": 1}]}],
          "do": [{"status": {"target": "foe", "id": "sealed_qi", "stacks": 1, "dur": 2.5}}]}],
    ),
    "Seal Tether": _dao_eff(
        "khat_seal",
        "Your hits apply 1 Snared stack for 3 s (once per 2 s).",
        [{"id": "eff:Seal Tether", "on": "hit_landed", "limit": {"cooldown": 2.0},
          "do": [{"status": {"target": "foe", "id": "snared", "stacks": 1, "dur": 3}}]}],
    ),
    "Enduring Glyph": _dao_eff(
        "khat_seal",
        "+12% status duration.",
        [{"id": "eff:Enduring Glyph", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Seal Detonation Burst": _dao_eff(
        "khat_seal",
        "Against foes afflicted with Bound or Sealed Qi, your arts deal +18% more damage and gain +15% resist penetration.",
        [{"id": "eff:Seal Detonation Burst", "on": "always",
          "if": [{"any": [{"read": "foe.status.bound", "op": ">=", "value": 1},
                          {"read": "foe.status.sealed_qi", "op": ">=", "value": 1}]}],
          "do": [{"mod": {"dmg_more": 18, "pen": 15, "tags": ["arts"]}}]}],
    ),
    "Aftershock Glyph": _dao_eff(
        "khat_seal",
        "+10% resist penetration.",
        [{"id": "eff:Aftershock Glyph", "on": "always", "do": [{"mod": {"pen": 10}}]}],
    ),
    "Ward-Breaking Seal": _dao_eff(
        "khat_seal",
        "+12% bypass against ward shields.",
        [{"id": "eff:Ward-Breaking Seal", "on": "always", "do": [{"mod": {"bypass": 12}}]}],
    ),
    "Seal Qi Return": _dao_eff(
        "khat_seal",
        "When you apply a status to a foe, restore 2% max linh lực (once per 2 s).",
        [{"id": "eff:Seal Qi Return", "on": "status_applied", "limit": {"cooldown": 2.0},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Frugal Spirit Ink": _dao_eff(
        "khat_seal",
        "+6% art cost reduction.",
        [{"id": "eff:Frugal Spirit Ink", "on": "always", "do": [{"mod": {"cost_red": 0.06}}]}],
    ),
    "Fine Talisman Carving": _world_eff(
        "khat_seal",
        "+12% talisman crafting success.",
        "talisman_craft",
    ),
    "Chain of a Hundred Seals": _dao_eff(
        "khat_seal",
        "Your crits engrave 1 extra Rune Seal stack (once per 1.5 s) and apply 1 Eroded stack for 4 s.",
        [{"id": "eff:Chain of a Hundred Seals", "on": "crit", "limit": {"cooldown": 1.5},
          "do": [{"counter": {"id": "khat_seal_rune_cnt", "add": 1}},
                 {"status": {"target": "foe", "id": "eroded", "stacks": 1, "dur": 4}}]}],
        counters=[{"id": "khat_seal_rune_cnt", "cap": 5, "growing": True}],
    ),
    "Hidden Seal Ward": _dao_eff(
        "khat_seal",
        "+8% ward shield power.",
        [{"id": "eff:Hidden Seal Ward", "on": "always", "do": [{"mod": {"ward_pct": 8}}]}],
    ),
    "Ancient Inscription": _dao_eff(
        "khat_seal",
        "+10% stack effect.",
        [{"id": "eff:Ancient Inscription", "on": "always", "do": [{"mod": {"stack_more": 10}}]}],
    ),
    "Five Seals Become One": _dao_eff(
        "khat_seal",
        "When Cumulative Seal Carving detonates at 5 stacks, also apply 2 Sundered stacks for 4 s and restore 6% max linh lực.",
        [{"id": "eff:Five Seals Become One", "on": "art_fired",
          "if": [{"read": "own.counter.khat_seal_rune_cnt", "op": ">=", "value": 4}],
          "do": [{"status": {"target": "foe", "id": "sundered", "stacks": 2, "dur": 4}},
                 {"gain_qi": {"share": 0.06}}]}],
    ),
    "Heaven-and-Earth Seal": _dao_eff(
        "khat_seal",
        "Your Bound applications last +35% longer and reduce foe evasion by 15% while active.",
        [
            {"id": "eff:Heaven-and-Earth Seal dur", "on": "always", "do": [{"mod": {"status_dur": 35}}]},
            {"id": "eff:Heaven-and-Earth Seal acc", "on": "always",
             "if": [{"read": "foe.status.bound", "op": ">=", "value": 1}],
             "do": [{"mod": {"acc": 15, "dmg_more": -12, "tags": ["basic"]}}]},
        ],
    ),
    "Myriad Seals Detonate Together": _dao_eff(
        "khat_seal",
        "Every 3rd art you fire triggers an automatic seal pulse hit (c_trig 0.45) that ignores block.",
        [
            {"id": "eff:Myriad Seals Detonate Together cnt", "on": "art_fired",
             "do": [{"counter": {"id": "khat_seal_tri_art", "add": 1}}]},
            {"id": "eff:Myriad Seals Detonate Together fire", "on": "art_fired",
             "if": [{"read": "own.counter.khat_seal_tri_art", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "khat_seal_tri_art", "set": 0}},
                    {"free_hit": {"c_trig": 0.45, "tags": ["arts"]}},
                    {"mod": {"ignore_block": 1, "for": 1}}]},
            {"id": "eff:Myriad Seals Detonate Together cost", "on": "always",
             "do": [{"mod": {"cost_red": -0.10}}]},
        ],
        counters=[{"id": "khat_seal_tri_art", "cap": 3}],
    ),

    # === 152. ngam_chant ===
    "Continuous Mantra Cadence": _dao_eff(
        "ngam_chant",
        "Each art fired adds 1 Cadence stack (cap 5), granting +3% art cost reduction and +4% linh lực regen per stack.",
        [
            {"id": "eff:Continuous Mantra Cadence add", "on": "art_fired",
             "do": [{"counter": {"id": "ngam_chant_cadence", "add": 1}}]},
            {"id": "eff:Continuous Mantra Cadence mod", "on": "always",
             "scale": {"read": "own.counter.ngam_chant_cadence", "per": 1, "cap": 5},
             "do": [{"mod": {"cost_red": 0.03, "regen": 4}}]},
        ],
        counters=[{"id": "ngam_chant_cadence", "cap": 5, "growing": True}],
    ),
    "Light Chant": _dao_eff(
        "ngam_chant",
        "+6% art cost reduction.",
        [{"id": "eff:Light Chant", "on": "always", "do": [{"mod": {"cost_red": 0.06}}]}],
    ),
    "Long Breath": _dao_eff(
        "ngam_chant",
        "+8% linh lực regeneration.",
        [{"id": "eff:Long Breath", "on": "always", "do": [{"mod": {"regen": 8}}]}],
    ),
    "Quieting Mantra": _dao_eff(
        "ngam_chant",
        "When the foe fires an art, apply 1 Heavy Breath stack for 4 s and reduce incoming damage for 1.5 s (once per 3 s).",
        [{"id": "eff:Quieting Mantra", "on": "foe_art_fired", "limit": {"cooldown": 3.0},
          "do": [{"status": {"target": "foe", "id": "heavy_breath", "stacks": 1, "dur": 4}},
                 {"mod": {"dampen_taken": 10, "for": 1}}]}],
    ),
    "Resist Disruption": _dao_eff(
        "ngam_chant",
        "+10% status resistance.",
        [{"id": "eff:Resist Disruption", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Chanted Seclusion": _world_eff(
        "ngam_chant",
        "+10% heart demon resistance.",
        "tam_ma",
    ),
    "Unending Echo": _dao_eff(
        "ngam_chant",
        "Every 4 s pulse restores 2.5% max linh lực and cleanses 1 debuff if you have at least 2 Cadence stacks.",
        [{"id": "eff:Unending Echo", "on": "pulse", "limit": {"cooldown": 4.0},
          "if": [{"read": "own.counter.ngam_chant_cadence", "op": ">=", "value": 2}],
          "do": [{"gain_qi": {"share": 0.025}},
                 {"cleanse": {"count": 1}}]}],
    ),
    "Swift Verse": _dao_eff(
        "ngam_chant",
        "+7% art speed.",
        [{"id": "eff:Swift Verse", "on": "always", "do": [{"mod": {"art_speed": 7}}]}],
    ),
    "Chanted Ward": _dao_eff(
        "ngam_chant",
        "+15% cast ward duration.",
        [{"id": "eff:Chanted Ward", "on": "always", "do": [{"mod": {"cast_ward_dur": 15}}]}],
    ),
    "Mantra Ward": _dao_eff(
        "ngam_chant",
        "Every 3rd art you fire grants a ward shield equal to 6% max health for 4 s.",
        [
            {"id": "eff:Mantra Ward cnt", "on": "art_fired",
             "do": [{"counter": {"id": "ngam_chant_ward_cnt", "add": 1}}]},
            {"id": "eff:Mantra Ward proc", "on": "art_fired",
             "if": [{"read": "own.counter.ngam_chant_ward_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "ngam_chant_ward_cnt", "set": 0}},
                    {"shield": {"hp_share": 0.06, "dur": 4}}]},
        ],
        counters=[{"id": "ngam_chant_ward_cnt", "cap": 3}],
    ),
    "Soul-Calming Note": _dao_eff(
        "ngam_chant",
        "+10% soul resistance.",
        [{"id": "ngam_chant_note", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Scripture Vigour": _world_eff(
        "ngam_chant",
        "+3% breakthrough success chance.",
        "breakthrough",
    ),
    "Resonant Bell Strike": _dao_eff(
        "ngam_chant",
        "Your arts deal +12% more damage while above 50% linh lực and apply 1 Silence stack for 1.5 s (once per 6 s).",
        [
            {"id": "eff:Resonant Bell Strike dmg", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"mod": {"dmg_more": 12, "tags": ["arts"]}}]},
            {"id": "eff:Resonant Bell Strike sil", "on": "art_fired", "limit": {"cooldown": 6.0},
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.5}],
             "do": [{"status": {"target": "foe", "id": "silence", "stacks": 1, "dur": 1.5}}]},
        ],
    ),
    "Full Reservoir": _dao_eff(
        "ngam_chant",
        "+8% max linh lực.",
        [{"id": "eff:Full Reservoir", "on": "always", "do": [{"mod": {"L2": 8}}]}],
    ),
    "Clear Qi Flow": _dao_eff(
        "ngam_chant",
        "+10% incoming linh lực regeneration.",
        [{"id": "eff:Clear Qi Flow", "on": "always", "do": [{"mod": {"regen": 10}}]}],
    ),
    "Ten Thousand Mantras Return": _dao_eff(
        "ngam_chant",
        "At 5 Cadence stacks, your next art costs 35% less linh lực and restores 4% max health.",
        [
            {"id": "eff:Ten Thousand Mantras Return art", "on": "art_fired",
             "if": [{"read": "own.counter.ngam_chant_cadence", "op": ">=", "value": 5}],
             "do": [{"mod": {"cost_red": 0.35, "for": 1}},
                    {"heal": {"hp_share": 0.04}}]},
            {"id": "eff:Ten Thousand Mantras Return draw", "on": "always",
             "do": [{"mod": {"dmg_more": -15, "tags": ["basic"]}}]},
        ],
    ),
    "Quieting Tone Subdues Demons": _dao_eff(
        "ngam_chant",
        "Foes afflicted by Heavy Breath or Silence deal 14% less art damage to you.",
        [
            {"id": "eff:Quieting Tone Subdues Demons def", "on": "always",
             "if": [{"any": [{"read": "foe.status.heavy_breath", "op": ">=", "value": 1},
                             {"read": "foe.status.silence", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dampen_taken": 14}}]},
            {"id": "eff:Quieting Tone Subdues Demons crit", "on": "always",
             "do": [{"mod": {"crit_mult": -20}}]},
        ],
    ),
    "Undying Mantra Wheel": _dao_eff(
        "ngam_chant",
        "While protected by a ward shield, gain +15% art speed and +12% status resistance.",
        [
            {"id": "eff:Undying Mantra Wheel buff", "on": "always",
             "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
             "do": [{"mod": {"art_speed": 15, "status_resist": 12}}]},
            {"id": "eff:Undying Mantra Wheel draw", "on": "always",
             "do": [{"mod": {"evade": -10}}]},
        ],
    ),

    # === 153. chan_nga ===
    "Unclouded True Self": _dao_eff(
        "chan_nga",
        "Immune to Charmed, Possessed, and Afraid; gain +12% soul resistance.",
        [{"id": "eff:Unclouded True Self", "on": "always",
          "do": [{"mod": {"status_immune": ["charmed", "possessed", "afraid"], "soul_res": 12}}]}],
    ),
    "Mind-Anchor Formula": _dao_eff(
        "chan_nga",
        "+12% status resistance.",
        [{"id": "eff:Mind-Anchor Formula", "on": "always", "do": [{"mod": {"status_resist": 12}}]}],
    ),
    "Subdue Inner Demon": _world_eff(
        "chan_nga",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Sovereign Self": _dao_eff(
        "chan_nga",
        "While above 60% health, deal +16% more damage and +10% soul damage.",
        [{"id": "eff:Sovereign Self", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.6}],
          "do": [{"mod": {"dmg_more": 16, "x_soul": 10}}]}],
    ),
    "Sovereign Will": _dao_eff(
        "chan_nga",
        "+8% attack.",
        [{"id": "eff:Sovereign Will", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Pure Soul Force": _dao_eff(
        "chan_nga",
        "+8% soul damage.",
        [{"id": "eff:Pure Soul Force", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Immovable Origin": _dao_eff(
        "chan_nga",
        "Gain Unmoved stance (+10% defense and +10% damage dampening while above 50% health).",
        [{"id": "eff:Immovable Origin", "on": "always",
          "if": [{"read": "own.hp_share", "op": ">=", "value": 0.5}],
          "do": [{"mod": {"unmoved": 1, "resist": 10, "dampen_taken": 10}}]}],
    ),
    "Firm Frame": _dao_eff(
        "chan_nga",
        "+8% defense.",
        [{"id": "eff:Firm Frame", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Body-Mind Unity": _dao_eff(
        "chan_nga",
        "+6% max health.",
        [{"id": "eff:Body-Mind Unity", "on": "always", "do": [{"mod": {"L3": 6}}]}],
    ),
    "True-Self Reflection": _dao_eff(
        "chan_nga",
        "Every 4 s pulse cleanses 1 debuff from you and grants +8% soul resistance for 3 s.",
        [{"id": "eff:True-Self Reflection", "on": "pulse", "limit": {"cooldown": 4.0},
          "do": [{"cleanse": {"count": 1}},
                 {"mod": {"soul_res": 8, "for": 3}}]}],
    ),
    "Soul Ward": _dao_eff(
        "chan_nga",
        "+10% soul resistance.",
        [{"id": "eff:Soul Ward", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Lucid Seclusion": _world_eff(
        "chan_nga",
        "+5% cultivation speed in seclusion.",
        "seclusion",
    ),
    "Pure True Soul": _dao_eff(
        "chan_nga",
        "When you take soul damage, reflect 25% back as soul retribution (once per 1.5 s).",
        [{"id": "eff:Pure True Soul", "on": "soul_taken", "limit": {"cooldown": 1.5},
          "do": [{"return_damage": {"share": 0.25, "dtype": "soul"}}]}],
    ),
    "Steady Soul": _dao_eff(
        "chan_nga",
        "+10% soul reflection.",
        [{"id": "eff:Steady Soul", "on": "always", "do": [{"mod": {"soul_reflect": 10}}]}],
    ),
    "Steadfast Identity": _world_eff(
        "chan_nga",
        "+4 Dao Heart.",
        "dao_sheet",
    ),
    "Unstained Through Myriad Kalpas": _dao_eff(
        "chan_nga",
        "Gain +25% status resistance and +20% soul resistance; cleansing a debuff heals 3% max health.",
        [
            {"id": "eff:Unstained Through Myriad Kalpas res", "on": "always",
             "do": [{"mod": {"status_resist": 25, "soul_res": 20, "evade": -12}}]},
            {"id": "eff:Unstained Through Myriad Kalpas heal", "on": "cleansed", "limit": {"cooldown": 2.0},
             "do": [{"heal": {"hp_share": 0.03}}]},
        ],
    ),
    "I Am Heaven and Earth": _dao_eff(
        "chan_nga",
        "Gain +22% attack and +18% soul damage while above 70% health.",
        [
            {"id": "eff:I Am Heaven and Earth buff", "on": "always",
             "if": [{"read": "own.hp_share", "op": ">=", "value": 0.7}],
             "do": [{"mod": {"L1": 22, "x_soul": 18}}]},
            {"id": "eff:I Am Heaven and Earth draw", "on": "always",
             "do": [{"mod": {"companion_power": -30}}]},
        ],
    ),
    "Peerless True Self": _dao_eff(
        "chan_nga",
        "Your hits deal +15% more damage against foes afflicted by any soul or mental status.",
        [
            {"id": "eff:Peerless True Self dmg", "on": "always",
             "if": [{"any": [{"read": "foe.status.charmed", "op": ">=", "value": 1},
                             {"read": "foe.status.afraid", "op": ">=", "value": 1},
                             {"read": "foe.status.slackened_soul", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dmg_more": 15}}]},
            {"id": "eff:Peerless True Self draw", "on": "always",
             "do": [{"mod": {"heal_taken": -20}}]},
        ],
    ),

    # === 154. vo_nga ===
    "Selfless Evasion": _dao_eff(
        "vo_nga",
        "When you evade an attack, gain 1 Flow stack (cap 5) granting +4% evade and +4% speed per stack for 4 s.",
        [
            {"id": "eff:Selfless Evasion add", "on": "evaded",
             "do": [{"counter": {"id": "vo_nga_flow_cnt", "add": 1}}]},
            {"id": "eff:Selfless Evasion mod", "on": "always",
             "scale": {"read": "own.counter.vo_nga_flow_cnt", "per": 1, "cap": 5},
             "do": [{"mod": {"evade": 4, "basic_speed": 4, "art_speed": 4}}]},
        ],
        counters=[{"id": "vo_nga_flow_cnt", "cap": 5, "decay": 4.0}],
    ),
    "Wind Slip": _dao_eff(
        "vo_nga",
        "+6% evade.",
        [{"id": "eff:Wind Slip", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Traceless Step": _dao_eff(
        "vo_nga",
        "+10% escape chance.",
        [{"id": "eff:Traceless Step", "on": "always", "do": [{"mod": {"escape": 10}}]}],
    ),
    "Effortless Counter-Flow": _dao_eff(
        "vo_nga",
        "When you evade an attack, immediately return a glancing counter hit (c_trig 0.35, once per 1 s).",
        [{"id": "eff:Effortless Counter-Flow", "on": "evaded", "limit": {"cooldown": 1.0},
          "do": [{"free_hit": {"c_trig": 0.35, "tags": ["soul"]}}]}],
    ),
    "Yielding Motion": _dao_eff(
        "vo_nga",
        "+8% art speed.",
        [{"id": "eff:Yielding Motion", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Self-Flowing Qi": _dao_eff(
        "vo_nga",
        "+8% linh lực regeneration.",
        [{"id": "eff:Self-Flowing Qi", "on": "always", "do": [{"mod": {"regen": 8}}]}],
    ),
    "Empty Heart Dissolves Force": _dao_eff(
        "vo_nga",
        "Hits you take deal 12% less damage and grant +10% evade against tick effects.",
        [{"id": "eff:Empty Heart Dissolves Force", "on": "always",
          "do": [{"mod": {"dampen_taken": 12, "tick_evade": 10}}]}],
    ),
    "Untethered Mind": _dao_eff(
        "vo_nga",
        "+10% status resistance.",
        [{"id": "eff:Untethered Mind", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Soften the Blow": _dao_eff(
        "vo_nga",
        "+8% soul resistance.",
        [{"id": "eff:Soften the Blow", "on": "always", "do": [{"mod": {"soul_res": 8}}]}],
    ),
    "Formless and Unseen": _dao_eff(
        "vo_nga",
        "At fight start and every 10 s, gain Veiled for 2.5 s (+18% evade).",
        [
            {"id": "eff:Formless and Unseen start", "on": "fight_start",
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2.5}}]},
            {"id": "eff:Formless and Unseen pulse", "on": "pulse", "limit": {"cooldown": 10.0},
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2.5}}]},
        ],
    ),
    "Veil Aura": _world_eff(
        "vo_nga",
        "+12 stealth.",
        "world",
    ),
    "Quiet Wanderer": _world_eff(
        "vo_nga",
        "+8% travel speed.",
        "travel",
    ),
    "Selfless Liberation": _dao_eff(
        "vo_nga",
        "When you evade an attack, restore 2% max linh lực (once per 1.5 s).",
        [{"id": "eff:Selfless Liberation", "on": "evaded", "limit": {"cooldown": 1.5},
          "do": [{"gain_qi": {"share": 0.02}}]}],
    ),
    "Weightless Body": _dao_eff(
        "vo_nga",
        "+8% basic speed.",
        [{"id": "eff:Weightless Body", "on": "always", "do": [{"mod": {"basic_speed": 8}}]}],
    ),
    "Unbound by Time": _dao_eff(
        "vo_nga",
        "+10% timer resistance.",
        [{"id": "eff:Unbound by Time", "on": "always", "do": [{"mod": {"timer_resist": 10}}]}],
    ),
    "Body Becomes Emptiness": _dao_eff(
        "vo_nga",
        "Gain +15% evade; evading an attack grants a 25% chance to cleanse 1 debuff.",
        [
            {"id": "eff:Body Becomes Emptiness mod", "on": "always",
             "do": [{"mod": {"evade": 15, "no_block": 1}}]},
            {"id": "eff:Body Becomes Emptiness cln", "on": "evaded", "chance": 0.25, "limit": {"cooldown": 1.5},
             "do": [{"cleanse": {"count": 1}}]},
        ],
    ),
    "Formless Beats Form": _dao_eff(
        "vo_nga",
        "Effortless Counter-Flow has no cooldown reduction penalty and deals +25% counter damage.",
        [
            {"id": "eff:Formless Beats Form ctr", "on": "evaded", "limit": {"cooldown": 1.0},
             "do": [{"free_hit": {"c_trig": 0.45, "tags": ["soul"]}}]},
            {"id": "eff:Formless Beats Form draw", "on": "always",
             "do": [{"mod": {"L3": -10}}]},
        ],
    ),
    "Myriad Arts Cannot Touch": _dao_eff(
        "vo_nga",
        "While you have no ward shield, gain +18% evade and +15% incoming damage dampening.",
        [
            {"id": "eff:Myriad Arts Cannot Touch buff", "on": "always",
             "if": [{"read": "own.ward_share", "op": "==", "value": 0}],
             "do": [{"mod": {"evade": 18, "dampen_taken": 15}}]},
            {"id": "eff:Myriad Arts Cannot Touch draw", "on": "always",
             "do": [{"mod": {"ward_pct": -50}}]},
        ],
    ),

    # === 155. tin ===
    "Unbroken Vow": _dao_eff(
        "tin",
        "At fight start, gain 3 Conviction stacks; each time you are hit, gain 1 Conviction stack (cap 8), granting +2.5% attack and +2% defense per stack.",
        [
            {"id": "eff:Unbroken Vow start", "on": "fight_start",
             "do": [{"counter": {"id": "tin_vow_cnt", "set": 3}}]},
            {"id": "eff:Unbroken Vow hit", "on": "was_hit", "limit": {"cooldown": 0.8},
             "do": [{"counter": {"id": "tin_vow_cnt", "add": 1}}]},
            {"id": "eff:Unbroken Vow mod", "on": "always",
             "scale": {"read": "own.counter.tin_vow_cnt", "per": 1, "cap": 8},
             "do": [{"mod": {"L1": 2.5, "resist": 2}}]},
        ],
        counters=[{"id": "tin_vow_cnt", "cap": 12, "growing": True}],
    ),
    "No Regret": _world_eff(
        "tin",
        "+4 Dao Heart.",
        "dao_sheet",
    ),
    "Resolute Aura": _dao_eff(
        "tin",
        "+8% attack.",
        [{"id": "eff:Resolute Aura", "on": "always", "do": [{"mod": {"L1": 8}}]}],
    ),
    "Break Before Bending": _dao_eff(
        "tin",
        "While below 50% health, gain +20% incoming damage dampening and +12% defense.",
        [{"id": "eff:Break Before Bending", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
          "do": [{"mod": {"dampen_taken": 20, "resist": 12}}]}],
    ),
    "Shield of Faith": _dao_eff(
        "tin",
        "+8% defense.",
        [{"id": "eff:Shield of Faith", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Tenacious Vitality": _dao_eff(
        "tin",
        "+6% max health.",
        [{"id": "eff:Tenacious Vitality", "on": "always", "do": [{"mod": {"L3": 6}}]}],
    ),
    "Fiercer in Peril": _dao_eff(
        "tin",
        "While below 45% health, deal +22% more damage and gain +10% crit chance.",
        [{"id": "eff:Fiercer in Peril", "on": "always",
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.45}],
          "do": [{"mod": {"dmg_more": 22, "crit": 10}}]}],
    ),
    "Resilient Recovery": _dao_eff(
        "tin",
        "+10% healing received.",
        [{"id": "eff:Resilient Recovery", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Determined Strike": _dao_eff(
        "tin",
        "+5% crit chance.",
        [{"id": "eff:Determined Strike", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Conviction Mends": _dao_eff(
        "tin",
        "Once per 8 s when below 40% health, heal 6% max health and cleanse 1 debuff.",
        [{"id": "eff:Conviction Mends", "on": "pulse", "limit": {"cooldown": 8.0},
          "if": [{"read": "own.hp_share", "op": "<=", "value": 0.4}],
          "do": [{"heal": {"hp_share": 0.06}},
                 {"cleanse": {"count": 1}}]}],
    ),
    "Ward Off Demons": _world_eff(
        "tin",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Steadfast Breakthrough": _world_eff(
        "tin",
        "+3% breakthrough success chance.",
        "breakthrough",
    ),
    "Refuse the Fall": _dao_eff(
        "tin",
        "Once per fight, refuse a lethal blow and survive at 12% health with +20% defense for 4 s.",
        [{"id": "eff:Refuse the Fall", "on": "down", "limit": {"once": True},
          "do": [{"refuse_down": {"hp_share": 0.12}},
                 {"mod": {"resist": 20, "for": 4}}]}],
    ),
    "Soul Bastion": _dao_eff(
        "tin",
        "+10% soul resistance.",
        [{"id": "eff:Soul Bastion", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Solid as Bedrock": _dao_eff(
        "tin",
        "+5% incoming damage dampening.",
        [{"id": "eff:Solid as Bedrock", "on": "always", "do": [{"mod": {"dampen_taken": 5}}]}],
    ),
    "Vow Unto Death": _dao_eff(
        "tin",
        "Conviction stacks can climb to 12; at 8+ stacks, your hits gain +15% lifesteal.",
        [
            {"id": "eff:Vow Unto Death leech", "on": "always",
             "if": [{"read": "own.counter.tin_vow_cnt", "op": ">=", "value": 8}],
             "do": [{"mod": {"leech_hp": 15}}]},
            {"id": "eff:Vow Unto Death draw", "on": "always",
             "do": [{"mod": {"escape": -100}}]},
        ],
    ),
    "Undying Will-Body": _dao_eff(
        "tin",
        "While below 35% health, gain +30% incoming damage dampening and +25% healing received.",
        [
            {"id": "eff:Undying Will-Body buff", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.35}],
             "do": [{"mod": {"dampen_taken": 30, "heal_taken": 25}}]},
            {"id": "eff:Undying Will-Body draw", "on": "always",
             "do": [{"mod": {"evade": -15}}]},
        ],
    ),
    "One Vow Shatters the Sky": _dao_eff(
        "tin",
        "While below 50% health, your crits deal +35% crit damage and apply 1 Pressed stack for 3 s.",
        [
            {"id": "eff:One Vow Shatters the Sky crit", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"mod": {"crit_mult": 35}}]},
            {"id": "eff:One Vow Shatters the Sky press", "on": "crit", "limit": {"cooldown": 2.0},
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.5}],
             "do": [{"status": {"target": "foe", "id": "pressed", "stacks": 1, "dur": 3}}]},
            {"id": "eff:One Vow Shatters the Sky draw", "on": "always",
             "do": [{"mod": {"cost_red": -0.12}}]},
        ],
    ),

    # === 156. nghi ===
    "Doubtful Eye": _dao_eff(
        "nghi",
        "Your hits gain +15% accuracy and apply Exposed for 3 s (once per 5 s), stripping 1 buff on hit.",
        [
            {"id": "eff:Doubtful Eye acc", "on": "always", "do": [{"mod": {"acc": 15}}]},
            {"id": "eff:Doubtful Eye hit", "on": "hit_landed", "limit": {"cooldown": 5.0},
             "do": [{"status": {"target": "foe", "id": "exposed", "stacks": 1, "dur": 3}},
                    {"strip": {"count": 1}}]},
        ],
    ),
    "Question the Image": _dao_eff(
        "nghi",
        "+12% accuracy.",
        [{"id": "eff:Question the Image", "on": "always", "do": [{"mod": {"acc": 12}}]}],
    ),
    "Sharp Inquiry": _world_eff(
        "nghi",
        "+4 Comprehension.",
        "character_sheet",
    ),
    "Punish Predictability": _dao_eff(
        "nghi",
        "When the foe fires an art, gain 1 Scrutiny stack (cap 4); at 3+ stacks, your next hit deals +25% damage and applies Off-Guard for 2.5 s.",
        [
            {"id": "eff:Punish Predictability add", "on": "foe_art_fired",
             "do": [{"counter": {"id": "nghi_scrutiny_cnt", "add": 1}}]},
            {"id": "eff:Punish Predictability burst", "on": "hit_landed",
             "if": [{"read": "own.counter.nghi_scrutiny_cnt", "op": ">=", "value": 3}],
             "do": [{"counter": {"id": "nghi_scrutiny_cnt", "set": 0}},
                    {"mod": {"dmg_more": 25, "for": 1}},
                    {"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 2.5}}]},
        ],
        counters=[{"id": "nghi_scrutiny_cnt", "cap": 4, "growing": True}],
    ),
    "Wary Guard": _dao_eff(
        "nghi",
        "+8% defense.",
        [{"id": "eff:Wary Guard", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Spell Skeptic": _dao_eff(
        "nghi",
        "+10% resist.",
        [{"id": "eff:Spell Skeptic", "on": "always", "do": [{"mod": {"resist": 10}}]}],
    ),
    "Skeptical Dampening": _dao_eff(
        "nghi",
        "Cap incoming crit damage and reduce incoming damage by 10% while you have at least 1 Scrutiny stack.",
        [{"id": "eff:Skeptical Dampening", "on": "always",
          "if": [{"read": "own.counter.nghi_scrutiny_cnt", "op": ">=", "value": 1}],
          "do": [{"mod": {"crit_cap_to": 1.35, "dampen_taken": 10}}]}],
    ),
    "Uncharmed": _dao_eff(
        "nghi",
        "+10% soul resistance.",
        [{"id": "eff:Uncharmed", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Filter Noise": _dao_eff(
        "nghi",
        "+10% status resistance.",
        [{"id": "eff:Filter Noise", "on": "always", "do": [{"mod": {"status_resist": 10}}]}],
    ),
    "Expose the Truth": _dao_eff(
        "nghi",
        "Against foes with Exposed or Off-Guard, your hits gain +20% pierce and +15% ward bypass.",
        [{"id": "eff:Expose the Truth", "on": "always",
          "if": [{"any": [{"read": "foe.status.exposed", "op": ">=", "value": 1},
                          {"read": "foe.status.off_guard", "op": ">=", "value": 1}]}],
          "do": [{"mod": {"pierce": 20, "bypass": 15}}]}],
    ),
    "Direct Probe": _dao_eff(
        "nghi",
        "+8% pierce.",
        [{"id": "eff:Direct Probe", "on": "always", "do": [{"mod": {"pierce": 8}}]}],
    ),
    "Critical Study": _world_eff(
        "nghi",
        "+6% technique mastery speed.",
        "technique_mastery",
    ),
    "Doubt Breeds Insight": _dao_eff(
        "nghi",
        "When you resist or cleanse a status, restore 2.5% max linh lực and gain +10% accuracy for 4 s.",
        [{"id": "eff:Doubt Breeds Insight", "on": "cleansed", "limit": {"cooldown": 3.0},
          "do": [{"gain_qi": {"share": 0.025}},
                 {"mod": {"acc": 10, "for": 4}}]}],
    ),
    "Resist Illusion": _world_eff(
        "nghi",
        "+12% heart demon resistance.",
        "tam_ma",
    ),
    "Scrutinize Ruins": _world_eff(
        "nghi",
        "+8% encounter luck.",
        "world_events",
    ),
    "All Appearances Are Hollow": _dao_eff(
        "nghi",
        "Your hits ignore 30% of foe ward shields and strip 1 buff on crit (once per 1.5 s).",
        [
            {"id": "eff:All Appearances Are Hollow mod", "on": "always",
             "do": [{"mod": {"bypass": 30, "ward_pct": -20}}]},
            {"id": "eff:All Appearances Are Hollow strip", "on": "crit", "limit": {"cooldown": 1.5},
             "do": [{"strip": {"count": 1}}]},
        ],
    ),
    "Break Form Through Doubt": _dao_eff(
        "nghi",
        "Each time the foe fires an art, fire a sharp counter-probe hit (c_trig 0.4, once per 2.5 s) and apply 1 Slackened Soul stack.",
        [
            {"id": "eff:Break Form Through Doubt ctr", "on": "foe_art_fired", "limit": {"cooldown": 2.5},
             "do": [{"free_hit": {"c_trig": 0.4, "tags": ["soul"]}},
                    {"status": {"target": "foe", "id": "slackened_soul", "stacks": 1, "dur": 3}}]},
            {"id": "eff:Break Form Through Doubt draw", "on": "always",
             "do": [{"mod": {"art_speed": -10}}]},
        ],
    ),
    "Disbelieve All Spells": _dao_eff(
        "nghi",
        "Reduce incoming spell and soul damage by 18% while above 40% linh lực.",
        [
            {"id": "eff:Disbelieve All Spells def", "on": "always",
             "if": [{"read": "own.qi_share", "op": ">=", "value": 0.4}],
             "do": [{"mod": {"dampen_taken": 18, "soul_res": 12}}]},
        ],
    ),

    # === 157. bi_ai ===
    "Weight of Mourning": _dao_eff(
        "bi_ai",
        "When hit, apply 1 Weighed stack to the attacker for 4 s (once per 1.5 s), slowing their tempo.",
        [{"id": "eff:Weight of Mourning", "on": "was_hit", "limit": {"cooldown": 1.5},
          "do": [{"status": {"target": "foe", "id": "weighed", "stacks": 1, "dur": 4}}]}],
    ),
    "Heavy Calm": _dao_eff(
        "bi_ai",
        "+8% defense.",
        [{"id": "eff:Heavy Calm", "on": "always", "do": [{"mod": {"resist": 8}}]}],
    ),
    "Lingering Sorrow": _dao_eff(
        "bi_ai",
        "+12% status duration.",
        [{"id": "eff:Lingering Sorrow", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Mercy Mends the Wound": _dao_eff(
        "bi_ai",
        "Every 5 s pulse heals 2.5% max health and grants +10% incoming healing for 3 s.",
        [{"id": "eff:Mercy Mends the Wound", "on": "pulse", "limit": {"cooldown": 5.0},
          "do": [{"heal": {"hp_share": 0.025}},
                 {"mod": {"heal_taken": 10, "for": 3}}]}],
    ),
    "Tears of Renewal": _dao_eff(
        "bi_ai",
        "+10% healing power.",
        [{"id": "eff:Tears of Renewal", "on": "always", "do": [{"mod": {"healing": 10}}]}],
    ),
    "Gentle Draught": _dao_eff(
        "bi_ai",
        "+10% healing received.",
        [{"id": "eff:Gentle Draught", "on": "always", "do": [{"mod": {"heal_taken": 10}}]}],
    ),
    "Sorrowful Retribution": _dao_eff(
        "bi_ai",
        "When you take damage, return 20% of it as soul damage and apply 1 Slackened Soul stack for 3 s (once per 1.2 s).",
        [{"id": "eff:Sorrowful Retribution", "on": "was_hit", "limit": {"cooldown": 1.2},
          "do": [{"return_damage": {"share": 0.2, "dtype": "soul"}},
                 {"status": {"target": "foe", "id": "slackened_soul", "stacks": 1, "dur": 3}}]}],
    ),
    "Heavy Sigh": _dao_eff(
        "bi_ai",
        "+8% soul damage.",
        [{"id": "eff:Heavy Sigh", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Enduring Spirit": _dao_eff(
        "bi_ai",
        "+10% soul resistance.",
        [{"id": "eff:Enduring Spirit", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Tears Forged Into Soul": _dao_eff(
        "bi_ai",
        "For every 15% health missing, gain +8% soul damage and +6% incoming damage dampening.",
        [
            {"id": "eff:Tears Forged Into Soul low1", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.85}],
             "do": [{"mod": {"x_soul": 8, "dampen_taken": 6}}]},
            {"id": "eff:Tears Forged Into Soul low2", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.65}],
             "do": [{"mod": {"x_soul": 8, "dampen_taken": 6}}]},
            {"id": "eff:Tears Forged Into Soul low3", "on": "always",
             "if": [{"read": "own.hp_share", "op": "<=", "value": 0.40}],
             "do": [{"mod": {"x_soul": 10, "dampen_taken": 8}}]},
        ],
    ),
    "Enduring Life": _dao_eff(
        "bi_ai",
        "+6% max health.",
        [{"id": "eff:Enduring Life", "on": "always", "do": [{"mod": {"L3": 6}}]}],
    ),
    "Quiet Vigil": _world_eff(
        "bi_ai",
        "+4 Dao Heart.",
        "dao_sheet",
    ),
    "Dirge Quiets the Clash": _dao_eff(
        "bi_ai",
        "Against foes with Weighed or Slackened Soul, you take 12% less damage and heal 1.5% max health on art fired (once per 3 s).",
        [
            {"id": "eff:Dirge Quiets the Clash def", "on": "always",
             "if": [{"any": [{"read": "foe.status.weighed", "op": ">=", "value": 1},
                             {"read": "foe.status.slackened_soul", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dampen_taken": 12}}]},
            {"id": "eff:Dirge Quiets the Clash heal", "on": "art_fired", "limit": {"cooldown": 3.0},
             "if": [{"any": [{"read": "foe.status.weighed", "op": ">=", "value": 1},
                             {"read": "foe.status.slackened_soul", "op": ">=", "value": 1}]}],
             "do": [{"heal": {"hp_share": 0.015}}]},
        ],
    ),
    "Merciful Aura": _dao_eff(
        "bi_ai",
        "+8% healing power.",
        [{"id": "eff:Merciful Aura", "on": "always", "do": [{"mod": {"healing": 8}}]}],
    ),
    "Restless Peace": _world_eff(
        "bi_ai",
        "+8% shrine & world event fortune.",
        "world_shrine",
    ),
    "Heaven and Earth Mourn": _dao_eff(
        "bi_ai",
        "Weighed stacks on foes reduce their attack speed by an extra 6% per stack and grant you +10% dampening.",
        [
            {"id": "eff:Heaven and Earth Mourn mod", "on": "always",
             "if": [{"read": "foe.status.weighed", "op": ">=", "value": 1}],
             "do": [{"mod": {"dampen_taken": 10}}]},
            {"id": "eff:Heaven and Earth Mourn draw", "on": "always",
             "do": [{"mod": {"basic_speed": -12}}]},
        ],
    ),
    "Great Mercy Saves the World": _dao_eff(
        "bi_ai",
        "Overhealing converts 40% of the excess into a ward shield (up to 15% max health).",
        [
            {"id": "eff:Great Mercy Saves the World shield", "on": "heal_overflow", "limit": {"cooldown": 1.0},
             "do": [{"shield": {"hp_share": 0.05, "dur": 5}}]},
            {"id": "eff:Great Mercy Saves the World draw", "on": "always",
             "do": [{"mod": {"crit": -10}}]},
        ],
    ),
    "Eternal Dirge": _dao_eff(
        "bi_ai",
        "Sorrowful Retribution triggers at +35% strength and also burns 2% of the attacker's linh lực.",
        [
            {"id": "eff:Eternal Dirge ret", "on": "was_hit", "limit": {"cooldown": 1.2},
             "do": [{"return_damage": {"share": 0.08, "dtype": "soul"}},
                    {"burn_qi": {"target": "foe", "share": 0.02}}]},
            {"id": "eff:Eternal Dirge draw", "on": "always",
             "do": [{"mod": {"dmg_more": -12, "tags": ["arms"]}}]},
        ],
    ),

    # === 158. vong_delusion ===
    "Phantom Decoy": _dao_eff(
        "vong_delusion",
        "At fight start and every 12 s, conjure a phantom decoy (12% max health) that absorbs an incoming hit.",
        [
            {"id": "eff:Phantom Decoy start", "on": "fight_start",
             "do": [{"decoy": {"hp_share": 0.12}}]},
            {"id": "eff:Phantom Decoy pulse", "on": "pulse", "limit": {"cooldown": 12.0},
             "do": [{"decoy": {"hp_share": 0.12}}]},
        ],
    ),
    "Faint Mirage": _dao_eff(
        "vong_delusion",
        "+6% evade.",
        [{"id": "eff:Faint Mirage", "on": "always", "do": [{"mod": {"evade": 6}}]}],
    ),
    "Dream Veil": _world_eff(
        "vong_delusion",
        "+10 stealth.",
        "world",
    ),
    "Feint Exposes Flaw": _dao_eff(
        "vong_delusion",
        "When your decoy is struck or you evade, apply Off-Guard to the foe for 3 s (once per 3 s) and gain +12% crit chance for 3 s.",
        [
            {"id": "eff:Feint Exposes Flaw decoy", "on": "decoy_struck", "limit": {"cooldown": 3.0},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                    {"mod": {"crit": 12, "for": 3}}]},
            {"id": "eff:Feint Exposes Flaw evade", "on": "evaded", "limit": {"cooldown": 3.0},
             "do": [{"status": {"target": "foe", "id": "off_guard", "stacks": 1, "dur": 3}},
                    {"mod": {"crit": 12, "for": 3}}]},
        ],
    ),
    "False Swing": _dao_eff(
        "vong_delusion",
        "+5% crit chance.",
        [{"id": "eff:False Swing", "on": "always", "do": [{"mod": {"crit": 5}}]}],
    ),
    "Find the Opening": _dao_eff(
        "vong_delusion",
        "+10% accuracy.",
        [{"id": "eff:Find the Opening", "on": "always", "do": [{"mod": {"acc": 10}}]}],
    ),
    "Bewildering Dream Fog": _dao_eff(
        "vong_delusion",
        "Your arts apply Fogged for 3 s (once per 5 s), reducing enemy accuracy.",
        [{"id": "eff:Bewildering Dream Fog", "on": "art_fired", "limit": {"cooldown": 5.0},
          "do": [{"status": {"target": "foe", "id": "fogged", "stacks": 1, "dur": 3}}]}],
    ),
    "Lingering Dream": _dao_eff(
        "vong_delusion",
        "+12% status duration.",
        [{"id": "eff:Lingering Dream", "on": "always", "do": [{"mod": {"status_dur": 12}}]}],
    ),
    "Dream Soul": _dao_eff(
        "vong_delusion",
        "+8% soul damage.",
        [{"id": "eff:Dream Soul", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Butterfly Dream Shift": _dao_eff(
        "vong_delusion",
        "When your decoy is struck, immediately loose a counter soul-hit (c_trig 0.4, once per 2 s).",
        [{"id": "eff:Butterfly Dream Shift", "on": "decoy_struck", "limit": {"cooldown": 2.0},
          "do": [{"free_hit": {"c_trig": 0.4, "tags": ["soul"]}}]}],
    ),
    "Dream Swiftness": _dao_eff(
        "vong_delusion",
        "+8% art speed.",
        [{"id": "eff:Dream Swiftness", "on": "always", "do": [{"mod": {"art_speed": 8}}]}],
    ),
    "Lucid Resistance": _dao_eff(
        "vong_delusion",
        "+10% soul resistance.",
        [{"id": "eff:Lucid Resistance", "on": "always", "do": [{"mod": {"soul_res": 10}}]}],
    ),
    "Phantasm Shatters Mind": _dao_eff(
        "vong_delusion",
        "Against foes with Off-Guard or Fogged, your hits deal +18% more damage and apply 1 Charmed stack for 2 s (once per 6 s).",
        [
            {"id": "eff:Phantasm Shatters Mind dmg", "on": "always",
             "if": [{"any": [{"read": "foe.status.off_guard", "op": ">=", "value": 1},
                             {"read": "foe.status.fogged", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dmg_more": 18}}]},
            {"id": "eff:Phantasm Shatters Mind charm", "on": "hit_landed", "limit": {"cooldown": 6.0},
             "if": [{"any": [{"read": "foe.status.off_guard", "op": ">=", "value": 1},
                             {"read": "foe.status.fogged", "op": ">=", "value": 1}]}],
             "do": [{"status": {"target": "foe", "id": "charmed", "stacks": 1, "dur": 2}}]},
        ],
    ),
    "Strike the Shadow": _dao_eff(
        "vong_delusion",
        "+8% soul damage.",
        [{"id": "eff:Strike the Shadow", "on": "always", "do": [{"mod": {"x_soul": 8}}]}],
    ),
    "Dream-Walk": _world_eff(
        "vong_delusion",
        "+8% encounter luck.",
        "world_events",
    ),
    "Hundred Phantom Mirrors": _dao_eff(
        "vong_delusion",
        "Phantom Decoy refreshes every 8 s instead of 12 s and grants Veiled for 2 s when shattered.",
        [
            {"id": "eff:Hundred Phantom Mirrors pulse", "on": "pulse", "limit": {"cooldown": 8.0},
             "do": [{"decoy": {"hp_share": 0.12}}]},
            {"id": "eff:Hundred Phantom Mirrors veil", "on": "decoy_struck", "limit": {"cooldown": 3.0},
             "do": [{"status": {"target": "own", "id": "veiled", "stacks": 1, "dur": 2}}]},
            {"id": "eff:Hundred Phantom Mirrors draw", "on": "always",
             "do": [{"mod": {"L3": -12}}]},
        ],
    ),
    "Truth and Illusion Indistinguishable": _dao_eff(
        "vong_delusion",
        "Your crits against Off-Guard foes ignore block and deal +25% crit damage.",
        [
            {"id": "eff:Truth and Illusion Indistinguishable mod", "on": "always",
             "if": [{"read": "foe.status.off_guard", "op": ">=", "value": 1}],
             "do": [{"mod": {"ignore_block": 1, "crit_mult": 25}}]},
            {"id": "eff:Truth and Illusion Indistinguishable draw", "on": "always",
             "do": [{"mod": {"resist": -12}}]},
        ],
    ),
    "Great Dream of a Thousand Autumns": _dao_eff(
        "vong_delusion",
        "Foes afflicted by Fogged or Charmed deal 15% less damage to you and suffer +15% status duration.",
        [
            {"id": "eff:Great Dream of a Thousand Autumns def", "on": "always",
             "if": [{"any": [{"read": "foe.status.fogged", "op": ">=", "value": 1},
                             {"read": "foe.status.charmed", "op": ">=", "value": 1}]}],
             "do": [{"mod": {"dampen_taken": 15, "status_dur": 15}}]},
            {"id": "eff:Great Dream of a Thousand Autumns draw", "on": "always",
             "do": [{"mod": {"heal_taken": -15}}]},
        ],
    ),
}


# ----------------------------------------------------------------------
# Localization
# ----------------------------------------------------------------------
L10N_VI_DAO: dict[str, dict[str, str]] = {
    "khat_seal": {
        "name": "Khắc Ấn Đạo",
        "title": "Linh Ấn Khắc Hồn",
        "gloss": "Đạo của Khắc Ấn",
        "summary": "Khắc từng tầng linh ấn lên mục tiêu qua mỗi chiêu thức, đủ ngưỡng sẽ kích nổ gây sát thương bùng phát và trói buộc.",
    },
    "ngam_chant": {
        "name": "Ngâm Vịnh Đạo",
        "title": "Phạn Âm Tịnh Khí",
        "gloss": "Đạo của Ngâm Vịnh",
        "summary": "Ngâm tụng nhịp nhàng giúp giảm tiêu hao pháp quyết, điều hòa linh lực và làm chậm nhịp thi triển của địch.",
    },
    "chan_nga": {
        "name": "Chân Ngã Đạo",
        "title": "Bản Tâm Bất Động",
        "gloss": "Đạo của Chân Ngã",
        "summary": "Bản tâm kiên cố miễn nhiễm mê hoặc, đoạt xá và khiếp sợ, khuếch đại sức mạnh thuần túy từ chính mình.",
    },
    "vo_nga": {
        "name": "Vô Ngã Đạo",
        "title": "Vô Ngã Tùy Phong",
        "gloss": "Đạo của Vô Ngã",
        "summary": "Buông bỏ chấp niệm để đòn đánh lướt qua hư không, né tránh tự nhiên rồi thuận thế phản kích.",
    },
    "tin": {
        "name": "Tín Đạo",
        "title": "Thệ Nguyện Bất Hồi",
        "gloss": "Đạo của Tín Niệm",
        "summary": "Ý chí rèn từ lời thề không lay chuyển, càng lâm nguy và cạn sinh lực càng bùng phát mãnh liệt.",
    },
    "nghi": {
        "name": "Nghi Đạo",
        "title": "Nghi Hoặc Phá Vọng",
        "gloss": "Đạo của Hoài Nghi",
        "summary": "Thẩm vấn soi thấu huyễn ảnh, trừng phạt địch lặp chiêu dễ đoán và làm suy yếu đòn bạo kích.",
    },
    "bi_ai": {
        "name": "Bi Ai Đạo",
        "title": "Ai Sầu Tĩnh Thế",
        "gloss": "Đạo của Bi Ai",
        "summary": "Nỗi bi thương trầm nặng làm chậm bạo lực, chuyển hóa thương tổn chịu đựng thành phản chấn thần hồn.",
    },
    "vong_delusion": {
        "name": "Vọng Đạo",
        "title": "Huyễn Mộng Điên Đảo",
        "gloss": "Đạo của Ảo Vọng",
        "summary": "Gương ảnh hư huyễn, thế thân đánh lạc hướng và sương mù mộng cảnh khiến địch lộ sơ hở.",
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
    # khat_seal
    "Cumulative Seal Carving": {"name": "Khắc Phù Tích Ấn", "summary": "Mỗi pháp quyết thi triển khắc 1 tầng Linh Ấn (tối đa 5); đủ 5 tầng sẽ kích nổ gây một đòn phụ và trói buộc địch 2 giây."},
    "Swift Inscription": {"name": "Nét Khắc Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Sharp Glyph Edge": {"name": "Ấn Đường Sắc", "summary": "Tăng 10% độ chính xác."},
    "Ancient Binding Seal": {"name": "Cấm Chế Cổ Ấn", "summary": "Khi gây Trói Buộc hoặc Trói Chân lên địch, đồng thời gây Phong Khí trong 2,5 giây (tối đa mỗi 4 giây)."},
    "Seal Tether": {"name": "Dây Ấn Trói", "summary": "Đòn đánh gây 1 tầng Trói Chân trong 3 giây (tối đa mỗi 2 giây)."},
    "Enduring Glyph": {"name": "Giữ Ấn Lâu", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Seal Detonation Burst": {"name": "Ấn Bạo Phá Trận", "summary": "Pháp quyết gây thêm 18% sát thương và tăng 15% xuyên kháng lên mục tiêu đang bị Trói Buộc hoặc Phong Khí."},
    "Aftershock Glyph": {"name": "Dư Chấn Ấn", "summary": "Tăng 10% xuyên kháng."},
    "Ward-Breaking Seal": {"name": "Phá Hộ Ấn", "summary": "Bỏ qua thêm 12% hộ thuẫn."},
    "Seal Qi Return": {"name": "Ấn Hoàn Linh Nguyên", "summary": "Khi gây trạng thái lên địch, hồi phục 2% linh lực tối đa (tối đa mỗi 2 giây)."},
    "Frugal Spirit Ink": {"name": "Mực Linh Tiết Kiệm", "summary": "Giảm 6% tiêu hao pháp quyết."},
    "Fine Talisman Carving": {"name": "Khắc Bùa Tinh Xảo", "summary": "Tăng 12% tỷ lệ chế tác phù lục thành công."},
    "Chain of a Hundred Seals": {"name": "Liên Hoàn Bách Ấn", "summary": "Bạo kích khắc thêm 1 tầng Linh Ấn (tối đa mỗi 1,5 giây) và gây 1 tầng Xói Mòn trong 4 giây."},
    "Hidden Seal Ward": {"name": "Thần Ấn Tàng Thân", "summary": "Tăng 8% sức mạnh hộ thuẫn."},
    "Ancient Inscription": {"name": "Ấn Ký Cổ", "summary": "Tăng 10% hiệu lực tầng trạng thái."},
    "Five Seals Become One": {"name": "Ngũ Ấn Quy Nhất", "summary": "Khi Khắc Phù Tích Ấn kích nổ, gây thêm 2 tầng Phá Giáp trong 4 giây và hồi phục 6% linh lực tối đa."},
    "Heaven-and-Earth Seal": {"name": "Thiên Địa Phong Ấn", "summary": "Trạng thái Trói Buộc kéo dài thêm 35% và giảm 15% né tránh của địch khi còn hiệu lực."},
    "Myriad Seals Detonate Together": {"name": "Vạn Ấn Đồng Bạo", "summary": "Mỗi pháp quyết thứ 3 kích hoạt thêm một xung ấn bỏ qua đỡ gạt."},

    # ngam_chant
    "Continuous Mantra Cadence": {"name": "Liên Thanh Tụng Chú", "summary": "Mỗi pháp quyết thi triển tích 1 tầng Nhịp Chú (tối đa 5), giảm 3% tiêu hao và tăng 4% hồi linh lực mỗi tầng."},
    "Light Chant": {"name": "Nhịp Chú Nhẹ", "summary": "Giảm 6% tiêu hao pháp quyết."},
    "Long Breath": {"name": "Hơi Thở Dài", "summary": "Tăng 8% tốc độ hồi phục linh lực."},
    "Quieting Mantra": {"name": "Phạn Âm Tức Nộ", "summary": "Khi địch thi triển pháp quyết, gây 1 tầng Hụt Hơi trong 4 giây và giảm sát thương nhận vào trong 1,5 giây (tối đa mỗi 3 giây)."},
    "Resist Disruption": {"name": "Kháng Nhiễu", "summary": "Tăng 10% kháng trạng thái."},
    "Chanted Seclusion": {"name": "Tâm Tĩnh Tu Hành", "summary": "Tăng 10% kháng tâm ma."},
    "Unending Echo": {"name": "Dư Âm Bất Tuyệt", "summary": "Mỗi 4 giây hồi phục 2,5% linh lực tối đa và thanh tẩy 1 bất lợi nếu có ít nhất 2 tầng Nhịp Chú."},
    "Swift Verse": {"name": "Đọc Nhanh", "summary": "Tăng 7% tốc độ thi triển."},
    "Chanted Ward": {"name": "Hộ Tráo Khúc", "summary": "Tăng 15% thời hạn hộ thuẫn thi triển."},
    "Mantra Ward": {"name": "Chú Hộ Linh Đài", "summary": "Mỗi pháp quyết thứ 3 tạo hộ thuẫn bằng 6% sinh lực tối đa trong 4 giây."},
    "Soul-Calming Note": {"name": "Tịnh Hồn Âm", "summary": "Tăng 10% kháng thần hồn."},
    "Scripture Vigour": {"name": "Tụng Kinh Dưỡng Thần", "summary": "Tăng 3% tỷ lệ đột phá thành công."},
    "Resonant Bell Strike": {"name": "Chuông Vang Chấn Hồn", "summary": "Pháp quyết gây thêm 12% sát thương khi linh lực trên 50% và gây 1 tầng Câm Lặng trong 1,5 giây (tối đa mỗi 6 giây)."},
    "Full Reservoir": {"name": "Đầy Khí Đạo", "summary": "Tăng 8% linh lực tối đa."},
    "Clear Qi Flow": {"name": "Âm Khí Thông Suốt", "summary": "Tăng 10% tốc độ hồi phục linh lực."},
    "Ten Thousand Mantras Return": {"name": "Vạn Chú Quy Nguyên", "summary": "Khi đủ 5 tầng Nhịp Chú, pháp quyết kế tiếp giảm 35% tiêu hao và hồi phục 4% sinh lực tối đa."},
    "Quieting Tone Subdues Demons": {"name": "Tĩnh Âm Trấn Ma", "summary": "Địch đang chịu Hụt Hơi hoặc Câm Lặng gây ít hơn 14% sát thương lên ngươi."},
    "Undying Mantra Wheel": {"name": "Bất Diệt Phạn Luân", "summary": "Khi có hộ thuẫn, tăng 15% tốc độ thi triển và 12% kháng trạng thái."},

    # chan_nga
    "Unclouded True Self": {"name": "Chân Ngã Bất Mê", "summary": "Miễn nhiễm Mê Hoặc, Đoạt Xá và Khiếp Sợ; tăng 12% kháng thần hồn."},
    "Mind-Anchor Formula": {"name": "Định Tâm Quyết", "summary": "Tăng 12% kháng trạng thái."},
    "Subdue Inner Demon": {"name": "Trấn Tâm Ma", "summary": "Tăng 12% kháng tâm ma."},
    "Sovereign Self": {"name": "Duy Ngã Độc Tôn", "summary": "Khi sinh lực trên 60%, gây thêm 16% sát thương và tăng 10% sát thương thần hồn."},
    "Sovereign Will": {"name": "Ý Chí Thép", "summary": "Tăng 8% công kích."},
    "Pure Soul Force": {"name": "Hồn Lực Thuần Tịnh", "summary": "Tăng 8% sát thương thần hồn."},
    "Immovable Origin": {"name": "Bản Nguyên Bất Động", "summary": "Giữ thế Bất Động, tăng 10% phòng ngự và giảm 10% sát thương nhận vào khi sinh lực trên 50%."},
    "Firm Frame": {"name": "Cốt Cách Cứng", "summary": "Tăng 8% phòng ngự."},
    "Body-Mind Unity": {"name": "Thân Tâm Hợp Nhất", "summary": "Tăng 6% sinh lực tối đa."},
    "True-Self Reflection": {"name": "Chân Tâm Phản Chiếu", "summary": "Mỗi 4 giây thanh tẩy 1 bất lợi và tăng 8% kháng thần hồn trong 3 giây."},
    "Soul Ward": {"name": "Kháng Hồn Nhiễu", "summary": "Tăng 10% kháng thần hồn."},
    "Lucid Seclusion": {"name": "Tự Tỉnh Trong Mộng", "summary": "Tăng 5% tốc độ tu luyện khi bế quan."},
    "Pure True Soul": {"name": "Thuần Nhất Chân Hồn", "summary": "Khi chịu sát thương thần hồn, phản lại 25% thành sát thương thần hồn (tối đa mỗi 1,5 giây)."},
    "Steady Soul": {"name": "Hồn Không Dao Động", "summary": "Tăng 10% phản sát thương thần hồn."},
    "Steadfast Identity": {"name": "Bản Ngã Kiên Cố", "summary": "Tăng 4 điểm Đạo Tâm."},
    "Unstained Through Myriad Kalpas": {"name": "Vạn Kiếp Bất Ma", "summary": "Tăng 25% kháng trạng thái và 20% kháng thần hồn; mỗi lần thanh tẩy bất lợi hồi phục 3% sinh lực tối đa."},
    "I Am Heaven and Earth": {"name": "Ngã Tức Thiên Địa", "summary": "Tăng 22% công kích và 18% sát thương thần hồn khi sinh lực trên 70%."},
    "Peerless True Self": {"name": "Chân Ngã Vô Song", "summary": "Gây thêm 15% sát thương lên mục tiêu đang chịu bất lợi thần hồn hoặc tâm trí."},

    # vo_nga
    "Selfless Evasion": {"name": "Vô Ngã Tị Thế", "summary": "Khi né tránh thành công, nhận 1 tầng Thuận Lưu (tối đa 5), tăng 4% né tránh và 4% tốc độ mỗi tầng trong 4 giây."},
    "Wind Slip": {"name": "Lướt Gió", "summary": "Tăng 6% né tránh."},
    "Traceless Step": {"name": "Bước Không Dấu", "summary": "Tăng 10% tỷ lệ thoát thân."},
    "Effortless Counter-Flow": {"name": "Thuận Thế Phản Lưu", "summary": "Khi né tránh thành công, tung ngay một đòn phản kích nhẹ (tối đa mỗi 1 giây)."},
    "Yielding Motion": {"name": "Xuôi Thế", "summary": "Tăng 8% tốc độ thi triển."},
    "Self-Flowing Qi": {"name": "Khí Tự Lưu", "summary": "Tăng 8% tốc độ hồi phục linh lực."},
    "Empty Heart Dissolves Force": {"name": "Không Tâm Hóa Kình", "summary": "Giảm 12% sát thương nhận vào và tăng 10% né tránh sát thương duy trì."},
    "Untethered Mind": {"name": "Tâm Không Vướng", "summary": "Tăng 10% kháng trạng thái."},
    "Soften the Blow": {"name": "Giảm Chấn", "summary": "Tăng 8% kháng thần hồn."},
    "Formless and Unseen": {"name": "Vô Hình Vô Tướng", "summary": "Đầu trận và mỗi 10 giây nhận trạng thái Ẩn Mình trong 2,5 giây (tăng 18% né tránh)."},
    "Veil Aura": {"name": "Thu Liễm Khí Tức", "summary": "Tăng 12 điểm ẩn thân."},
    "Quiet Wanderer": {"name": "Tĩnh Lặng Đạo Đồ", "summary": "Tăng 8% tốc độ hành trình."},
    "Selfless Liberation": {"name": "Vô Ngã Giải Thoát", "summary": "Khi né tránh thành công, hồi phục 2% linh lực tối đa (tối đa mỗi 1,5 giây)."},
    "Weightless Body": {"name": "Thân Nhẹ Tâm An", "summary": "Tăng 8% tốc độ đánh thường."},
    "Unbound by Time": {"name": "Không Bị Trói", "summary": "Tăng 10% kháng hiệu ứng định giờ."},
    "Body Becomes Emptiness": {"name": "Thân Hóa Hư Vô", "summary": "Tăng 15% né tránh; khi né tránh có 25% xác suất thanh tẩy 1 bất lợi."},
    "Formless Beats Form": {"name": "Vô Chiêu Thắng Hữu Chiêu", "summary": "Thuận Thế Phản Lưu gây thêm 25% sát thương phản kích."},
    "Myriad Arts Cannot Touch": {"name": "Vạn Pháp Bất Xâm", "summary": "Khi không có hộ thuẫn, tăng 18% né tránh và giảm 15% sát thương nhận vào."},

    # tin
    "Unbroken Vow": {"name": "Thệ Nguyện Bất Di", "summary": "Đầu trận nhận 3 tầng Tín Niệm; mỗi lần trúng đòn nhận thêm 1 tầng (tối đa 8), tăng 2,5% công kích và 2% phòng ngự mỗi tầng."},
    "No Regret": {"name": "Tâm Không Hối", "summary": "Tăng 4 điểm Đạo Tâm."},
    "Resolute Aura": {"name": "Khí Thế Kiên Định", "summary": "Tăng 8% công kích."},
    "Break Before Bending": {"name": "Thà Gãy Chẳng Cong", "summary": "Khi sinh lực dưới 50%, giảm 20% sát thương nhận vào và tăng 12% phòng ngự."},
    "Shield of Faith": {"name": "Giáp Tín", "summary": "Tăng 8% phòng ngự."},
    "Tenacious Vitality": {"name": "Sinh Khí Ngoan Cường", "summary": "Tăng 6% sinh lực tối đa."},
    "Fiercer in Peril": {"name": "Càng Nguy Càng Mạnh", "summary": "Khi sinh lực dưới 45%, gây thêm 22% sát thương và tăng 10% tỷ lệ bạo kích."},
    "Resilient Recovery": {"name": "Dưỡng Thương Nhanh", "summary": "Tăng 10% hồi phục nhận được."},
    "Determined Strike": {"name": "Nhát Đánh Quyết Tâm", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Conviction Mends": {"name": "Tín Tâm Hồi Sinh", "summary": "Mỗi 8 giây khi sinh lực dưới 40%, hồi phục 6% sinh lực tối đa và thanh tẩy 1 bất lợi."},
    "Ward Off Demons": {"name": "Kháng Ma Chướng", "summary": "Tăng 12% kháng tâm ma."},
    "Steadfast Breakthrough": {"name": "Kiên Trì Đột Phá", "summary": "Tăng 3% tỷ lệ đột phá thành công."},
    "Refuse the Fall": {"name": "Nghĩa Bất Dung Từ", "summary": "Một lần mỗi trận chống lại đòn chí tử, giữ lại 12% sinh lực và tăng 20% phòng ngự trong 4 giây."},
    "Soul Bastion": {"name": "Kháng Hồn Kích", "summary": "Tăng 10% kháng thần hồn."},
    "Solid as Bedrock": {"name": "Vững Như Bàn Thạch", "summary": "Giảm 5% sát thương nhận vào."},
    "Vow Unto Death": {"name": "Thệ Tử Bất Thối", "summary": "Tín Niệm có thể tích đến 12 tầng; từ 8 tầng trở lên nhận thêm 15% hút sinh lực."},
    "Undying Will-Body": {"name": "Bất Tử Kim Thân Chí", "summary": "Khi sinh lực dưới 35%, giảm 30% sát thương nhận vào và tăng 25% hồi phục nhận được."},
    "One Vow Shatters the Sky": {"name": "Nhất Niệm Phá Thương Khung", "summary": "Khi sinh lực dưới 50%, bạo kích tăng 35% sát thương bạo kích và gây 1 tầng Áp Bức trong 3 giây."},

    # nghi
    "Doubtful Eye": {"name": "Nghi Nhãn Phá Huyễn", "summary": "Tăng 15% độ chính xác; đòn đánh gây Lộ Điểm Yếu trong 3 giây (tối đa mỗi 5 giây) và tước 1 tầng tăng cường."},
    "Question the Image": {"name": "Không Tin Mắt", "summary": "Tăng 12% độ chính xác."},
    "Sharp Inquiry": {"name": "Tư Duy Sắc Bén", "summary": "Tăng 4 điểm Ngộ Tính."},
    "Punish Predictability": {"name": "Thức Phá Trùng Chiêu", "summary": "Khi địch thi triển pháp quyết, nhận 1 tầng Thẩm Vấn (tối đa 4); đủ 3 tầng khiến đòn đánh kế tiếp gây thêm 25% sát thương và trạng thái Mất Thế trong 2,5 giây."},
    "Wary Guard": {"name": "Đề Phòng", "summary": "Tăng 8% phòng ngự."},
    "Spell Skeptic": {"name": "Kháng Pháp Môn", "summary": "Tăng 10% kháng phép."},
    "Skeptical Dampening": {"name": "Nghi Tâm Át Bạo", "summary": "Giới hạn sát thương bạo kích nhận vào và giảm 10% sát thương khi có ít nhất 1 tầng Thẩm Vấn."},
    "Uncharmed": {"name": "Không Bị Mê Hoặc", "summary": "Tăng 10% kháng thần hồn."},
    "Filter Noise": {"name": "Lọc Nhiễu", "summary": "Tăng 10% kháng trạng thái."},
    "Expose the Truth": {"name": "Vạch Trần Chân Tướng", "summary": "Gây thêm 20% xuyên thủng và 15% xuyên hộ thuẫn lên địch đang chịu Lộ Điểm Yếu hoặc Mất Thế."},
    "Direct Probe": {"name": "Đâm Thẳng", "summary": "Tăng 8% xuyên thủng."},
    "Critical Study": {"name": "Biện Chứng Đạo Kinh", "summary": "Tăng 6% tốc độ lĩnh hội công pháp."},
    "Doubt Breeds Insight": {"name": "Nghi Sinh Đại Ngộ", "summary": "Khi thanh tẩy trạng thái, hồi phục 2,5% linh lực tối đa và tăng 10% độ chính xác trong 4 giây."},
    "Resist Illusion": {"name": "Kháng Huyễn Cảnh", "summary": "Tăng 12% kháng tâm ma."},
    "Scrutinize Ruins": {"name": "Khám Phá Bí Ẩn", "summary": "Tăng 8% cơ duyên kỳ ngộ."},
    "All Appearances Are Hollow": {"name": "Vạn Tượng Giai Hư", "summary": "Bỏ qua 30% hộ thuẫn của địch và tước 1 tầng tăng cường khi bạo kích (tối đa mỗi 1,5 giây)."},
    "Break Form Through Doubt": {"name": "Dĩ Nghi Phá Chiêu", "summary": "Mỗi khi địch thi triển pháp quyết, tung một đòn phản kích thăm dò (tối đa mỗi 2,5 giây) và gây 1 tầng Hồn Trễ."},
    "Disbelieve All Spells": {"name": "Bất Tín Vạn Pháp", "summary": "Giảm 18% sát thương nhận vào và tăng 12% kháng thần hồn khi linh lực trên 40%."},

    # bi_ai
    "Weight of Mourning": {"name": "Bi Ai Trầm Trọng", "summary": "Khi trúng đòn, gây 1 tầng Trầm Trọng lên kẻ tấn công trong 4 giây (tối đa mỗi 1,5 giây), làm chậm nhịp đánh của địch."},
    "Heavy Calm": {"name": "Trầm Tĩnh", "summary": "Tăng 8% phòng ngự."},
    "Lingering Sorrow": {"name": "Dư Âm Buồn", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Mercy Mends the Wound": {"name": "Từ Bi Hóa Lệ", "summary": "Mỗi 5 giây hồi phục 2,5% sinh lực tối đa và tăng 10% hồi phục nhận được trong 3 giây."},
    "Tears of Renewal": {"name": "Nước Mắt Hồi Sinh", "summary": "Tăng 10% hiệu lực trị thương."},
    "Gentle Draught": {"name": "Thuốc Đắng Dịu Lòng", "summary": "Tăng 10% hồi phục nhận được."},
    "Sorrowful Retribution": {"name": "Bi Thương Phản Chấn", "summary": "Khi chịu sát thương, phản lại 20% thành sát thương thần hồn và gây 1 tầng Hồn Trễ trong 3 giây (tối đa mỗi 1,2 giây)."},
    "Heavy Sigh": {"name": "Tiếng Thở Dài", "summary": "Tăng 8% sát thương thần hồn."},
    "Enduring Spirit": {"name": "Hồn Kiên Nhẫn", "summary": "Tăng 10% kháng thần hồn."},
    "Tears Forged Into Soul": {"name": "Khóc Huyết Thành Hồn", "summary": "Mất càng nhiều sinh lực, sát thương thần hồn và giảm sát thương nhận vào càng tăng."},
    "Enduring Life": {"name": "Sinh Mệnh Bền Bỉ", "summary": "Tăng 6% sinh lực tối đa."},
    "Quiet Vigil": {"name": "Cầu Siêu Tĩnh Lặng", "summary": "Tăng 4 điểm Đạo Tâm."},
    "Dirge Quiets the Clash": {"name": "Vãn Ca Tĩnh Chiến", "summary": "Giảm 12% sát thương từ địch đang chịu Trầm Trọng hoặc Hồn Trễ và hồi 1,5% sinh lực khi thi triển pháp quyết."},
    "Merciful Aura": {"name": "Tâm Từ Thiện", "summary": "Tăng 8% hiệu lực trị thương."},
    "Restless Peace": {"name": "An Ủi Vong Linh", "summary": "Tăng 8% phúc duyên tại đền miếu và sự kiện thế giới."},
    "Heaven and Earth Mourn": {"name": "Thiên Địa Đồng Bi", "summary": "Giảm thêm 10% sát thương nhận vào từ địch đang chịu Trầm Trọng."},
    "Great Mercy Saves the World": {"name": "Đại Bi Độ Thế", "summary": "Lượng trị thương dư thừa chuyển hóa thành hộ thuẫn bảo vệ."},
    "Eternal Dirge": {"name": "Vạn Cổ Bi Ca", "summary": "Tăng cường phản chấn thần hồn và thiêu đốt 2% linh lực của kẻ tấn công."},

    # vong_delusion
    "Phantom Decoy": {"name": "Huyễn Ảnh Thế Thân", "summary": "Đầu trận và mỗi 12 giây triệu hồi một huyễn ảnh thế thân (12% sinh lực tối đa) đỡ thay đòn đánh."},
    "Faint Mirage": {"name": "Bóng Mờ", "summary": "Tăng 6% né tránh."},
    "Dream Veil": {"name": "Ẩn Mình Trong Mộng", "summary": "Tăng 10 điểm ẩn thân."},
    "Feint Exposes Flaw": {"name": "Hư Thực Tương Sinh", "summary": "Khi thế thân bị đánh trúng hoặc ngươi né tránh, gây Mất Thế lên địch 3 giây và tăng 12% tỷ lệ bạo kích."},
    "False Swing": {"name": "Đòn Hư", "summary": "Tăng 5% tỷ lệ bạo kích."},
    "Find the Opening": {"name": "Nhìn Khe", "summary": "Tăng 10% độ chính xác."},
    "Bewildering Dream Fog": {"name": "Mê Vụ Tỏa Hồn", "summary": "Pháp quyết gây Mù Sương lên địch trong 3 giây (tối đa mỗi 5 giây), làm giảm độ chính xác của địch."},
    "Lingering Dream": {"name": "Khói Mộng Dài", "summary": "Tăng 12% thời gian duy trì trạng thái."},
    "Dream Soul": {"name": "Hồn Ảnh", "summary": "Tăng 8% sát thương thần hồn."},
    "Butterfly Dream Shift": {"name": "Trang Chu Mộng Điệp", "summary": "Khi thế thân bị đánh trúng, phóng ngay một đòn phản kích thần hồn (tối đa mỗi 2 giây)."},
    "Dream Swiftness": {"name": "Thi Triển Nhanh", "summary": "Tăng 8% tốc độ thi triển."},
    "Lucid Resistance": {"name": "Kháng Ác Mộng", "summary": "Tăng 10% kháng thần hồn."},
    "Phantasm Shatters Mind": {"name": "Vọng Cảnh Phá Tâm", "summary": "Gây thêm 18% sát thương lên địch đang chịu Mất Thế hoặc Mù Sương và gây 1 tầng Mê Hoặc trong 2 giây (tối đa mỗi 6 giây)."},
    "Strike the Shadow": {"name": "Đâm Bóng", "summary": "Tăng 8% sát thương thần hồn."},
    "Dream-Walk": {"name": "Mộng Du Tầm Bảo", "summary": "Tăng 8% cơ duyên kỳ ngộ."},
    "Hundred Phantom Mirrors": {"name": "Thiên Huyễn Bách Ảnh", "summary": "Huyễn Ảnh Thế Thân hồi lại mỗi 8 giây và ban trạng thái Ẩn Mình trong 2 giây khi vỡ."},
    "Truth and Illusion Indistinguishable": {"name": "Chân Giả Nan Biện", "summary": "Đòn bạo kích lên địch đang Mất Thế bỏ qua đỡ gạt và tăng 25% sát thương bạo kích."},
    "Great Dream of a Thousand Autumns": {"name": "Đại Mộng Thiên Thu", "summary": "Địch đang chịu Mù Sương hoặc Mê Hoặc gây ít hơn 15% sát thương lên ngươi."},
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    k: {"name": k, "summary": v["rule"]}
    for k, v in EFFECTS.items()
}
